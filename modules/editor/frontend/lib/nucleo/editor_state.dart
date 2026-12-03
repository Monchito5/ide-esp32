// Archivo: modules/editor/frontend/lib/nucleo/editor_state.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import '../servicios/api_editor.dart';
import 'edit_manager.dart';
import 'search_manager.dart';
import 'syntax_highlighter.dart';

/// Estado global del editor sincronizado con [EstadoEspacioTrabajoIde].
class EditorState extends ChangeNotifier {
  EditorState({
    String? codigoInicial,
    this.espacioTrabajo,
  }) {
    final String inicial = codigoInicial ??
        espacioTrabajo?.codigoActual ??
        EstadoEspacioTrabajoIde.plantillaEspIdfPredeterminada;

    controller = CppSyntaxHighlighterController(text: inicial);
    editManager = EditManager(controller: controller);
    searchManager = SearchManager(
      controller: controller,
      onAntesDeModificar: editManager.registrarCambio,
      onDespuesDeModificar: editManager.sincronizarEstadoActual,
    );

    _recalcularMetricas();
    controller.addListener(_alCambiarTexto);
    searchManager.addListener(_alCambiarBusqueda);

    if (espacioTrabajo != null) {
      _ultimaRevisionSincronizada = espacioTrabajo!.revisionDocumento;
      espacioTrabajo!.addListener(_alCambiarWorkspace);
      espacioTrabajo!.accionesEditor = AccionesEditorIde(
        deshacer: editManager.undo,
        rehacer: editManager.redo,
        cortar: editManager.cut,
        copiar: editManager.copy,
        pegar: editManager.paste,
        seleccionarTodo: editManager.selectAll,
        alternarComentario: editManager.toggleComment,
        aumentarSangria: editManager.increaseIndent,
        disminuirSangria: editManager.decreaseIndent,
        autoFormato: editManager.autoFormatLocal,
        abrirBuscarReemplazar: () => searchManager.setBarraVisible(true),
        irALinea: (linea) {
          editManager.goToLine(linea);
          notifyListeners();
        },
      );
    }
  }

  final EstadoEspacioTrabajoIde? espacioTrabajo;
  late final CppSyntaxHighlighterController controller;
  late final EditManager editManager;
  late final SearchManager searchManager;

  bool _sincronizando = false;
  int _ultimaRevisionSincronizada = -1;

  // REQ-018 y REQ-019: Ajuste visual de tamano de fuente acotado (evita texto ilegible o desbordes)
  double _tamanioFuente = 14.0;
  static const double tamanioMinimo = 10.0;
  static const double tamanioMaximo = 28.0;
  static const double incrementoPaso = 2.0;

  double get tamanioFuente => _tamanioFuente;

  int _lineaActual = 1;
  int _columnaActual = 1;
  int _totalLineas = 1;

  int get lineaActual => _lineaActual;
  int get columnaActual => _columnaActual;
  int get totalLineas => _totalLineas;
  int get totalCaracteres => controller.text.length;

  Map<int, DiagnosticoCompilacionIde> get diagnosticosPorLinea {
    final lista = espacioTrabajo?.diagnosticos ?? const [];
    final mapa = <int, DiagnosticoCompilacionIde>{};
    for (final d in lista) {
      mapa.putIfAbsent(d.linea, () => d);
    }
    return mapa;
  }

  /// Notifica un cambio originado por escritura manual en el TextField.
  void notificarEscrituraUsuario(String nuevoTexto) {
    editManager.registrarEscrituraUsuario(nuevoTexto);
  }

  void _alCambiarWorkspace() {
    final ws = espacioTrabajo;
    if (ws == null || _sincronizando) return;
    if (ws.revisionDocumento != _ultimaRevisionSincronizada &&
        ws.codigoActual != controller.text) {
      _ultimaRevisionSincronizada = ws.revisionDocumento;
      _sincronizando = true;
      editManager.registrarCambio();
      controller.value = TextEditingValue(
        text: ws.codigoActual,
        selection: const TextSelection.collapsed(offset: 0),
      );
      editManager.sincronizarEstadoActual();
      _sincronizando = false;
      _recalcularMetricas();
    }
    notifyListeners();
  }

  void _alCambiarTexto() {
    _recalcularMetricas();
    if (!_sincronizando && espacioTrabajo != null) {
      _sincronizando = true;
      espacioTrabajo!.actualizarCodigo(controller.text, desdeEditor: true);
      _sincronizando = false;
    }
    notifyListeners();
  }

  void _alCambiarBusqueda() {
    notifyListeners();
  }

  void _recalcularMetricas() {
    final String texto = controller.text;
    _totalLineas = '\n'.allMatches(texto).length + 1;

    final seleccion = controller.selection;
    final int offset =
        seleccion.isValid ? seleccion.extentOffset.clamp(0, texto.length) : 0;

    final String textoHastaCursor = texto.substring(0, offset);
    final int saltos = '\n'.allMatches(textoHastaCursor).length;
    final int ultimoSalto = textoHastaCursor.lastIndexOf('\n');

    _lineaActual = saltos + 1;
    _columnaActual = ultimoSalto == -1 ? offset + 1 : offset - ultimoSalto;
  }

  /// Carga la configuracion persistida en el backend SQLite si esta disponible.
  Future<void> cargarConfiguracion(ApiEditor api) async {
    final datos = await api.obtenerConfiguracion();
    if (datos.isEmpty) return;

    bool cambio = false;
    final dynamic fuente = datos['tamanio_fuente'];
    if (fuente is num) {
      final double clamped =
          fuente.toDouble().clamp(tamanioMinimo, tamanioMaximo);
      if (clamped != _tamanioFuente) {
        _tamanioFuente = clamped;
        cambio = true;
      }
    }
    final dynamic tab = datos['tamanio_tabulacion'];
    if (tab is num) {
      final int clampedTab = tab.toInt().clamp(1, 8);
      if (clampedTab != editManager.tamanoTabulacion) {
        editManager.tamanoTabulacion = clampedTab;
        cambio = true;
      }
    }
    if (cambio) {
      notifyListeners();
    }
  }

  /// Persiste la configuracion visual actual en el backend SQLite.
  Future<void> guardarConfiguracion(ApiEditor api) async {
    await api.actualizarConfiguracion({
      'tamanio_fuente': _tamanioFuente.toInt(),
      'tamanio_tabulacion': editManager.tamanoTabulacion,
    });
  }

  /// REQ-018: Increase Font Size
  void increaseFontSize({ApiEditor? api}) {
    if (_tamanioFuente + incrementoPaso <= tamanioMaximo) {
      _tamanioFuente += incrementoPaso;
      notifyListeners();
      if (api != null) {
        guardarConfiguracion(api);
      }
    }
  }

  /// REQ-019: Decrease Font Size
  void decreaseFontSize({ApiEditor? api}) {
    if (_tamanioFuente - incrementoPaso >= tamanioMinimo) {
      _tamanioFuente -= incrementoPaso;
      notifyListeners();
      if (api != null) {
        guardarConfiguracion(api);
      }
    }
  }

  /// Restablece el tamano de fuente al valor predeterminado (14px)
  void resetFontSize({ApiEditor? api}) {
    _tamanioFuente = 14.0;
    notifyListeners();
    if (api != null) {
      guardarConfiguracion(api);
    }
  }

  @override
  void dispose() {
    espacioTrabajo?.removeListener(_alCambiarWorkspace);
    controller.removeListener(_alCambiarTexto);
    searchManager.removeListener(_alCambiarBusqueda);
    controller.dispose();
    searchManager.dispose();
    super.dispose();
  }
}

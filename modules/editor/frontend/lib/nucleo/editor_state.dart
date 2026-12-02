// Archivo: modules/editor/frontend/lib/nucleo/editor_state.dart
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import 'edit_manager.dart';
import 'search_manager.dart';
import 'syntax_highlighter.dart';

/// Estado global del editor de código sincronizado con [EstadoEspacioTrabajoIde].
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
    searchManager = SearchManager(controller: controller);

    controller.addListener(_alCambiarTexto);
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

  // REQ-018 y REQ-019: Ajuste visual de tamaño de fuente
  double _tamanioFuente = 14.0;
  static const double tamanioMinimo = 8.0;
  static const double tamanioMaximo = 36.0;
  static const double incrementoPaso = 2.0;

  double get tamanioFuente => _tamanioFuente;

  int _lineaActual = 1;
  int _columnaActual = 1;

  int get lineaActual => _lineaActual;
  int get columnaActual => _columnaActual;
  int get totalLineas => controller.text.split('\n').length;
  int get totalCaracteres => controller.text.length;

  Map<int, DiagnosticoCompilacionIde> get diagnosticosPorLinea {
    final lista = espacioTrabajo?.diagnosticos ?? const [];
    final mapa = <int, DiagnosticoCompilacionIde>{};
    for (final d in lista) {
      mapa.putIfAbsent(d.linea, () => d);
    }
    return mapa;
  }

  void _alCambiarWorkspace() {
    final ws = espacioTrabajo;
    if (ws == null || _sincronizando) return;
    if (ws.revisionDocumento != _ultimaRevisionSincronizada &&
        ws.codigoActual != controller.text) {
      _ultimaRevisionSincronizada = ws.revisionDocumento;
      _sincronizando = true;
      controller.value = TextEditingValue(
        text: ws.codigoActual,
        selection: const TextSelection.collapsed(offset: 0),
      );
      editManager.registrarCambio();
      _sincronizando = false;
      _actualizarPosicionCursor();
    }
    notifyListeners();
  }

  void _alCambiarTexto() {
    _actualizarPosicionCursor();
    if (!_sincronizando && espacioTrabajo != null) {
      _sincronizando = true;
      espacioTrabajo!.actualizarCodigo(controller.text, desdeEditor: true);
      _sincronizando = false;
    }
    notifyListeners();
  }

  void _actualizarPosicionCursor() {
    final seleccion = controller.selection;
    final int offset = max(0, seleccion.baseOffset);
    final String texto = controller.text;

    if (offset > texto.length) return;

    final String textoHastaCursor = texto.substring(0, offset);
    final lineas = textoHastaCursor.split('\n');

    _lineaActual = lineas.length;
    _columnaActual = lineas.isEmpty ? 1 : lineas.last.length + 1;
  }

  /// REQ-018: Increase Font Size
  void increaseFontSize() {
    if (_tamanioFuente + incrementoPaso <= tamanioMaximo) {
      _tamanioFuente += incrementoPaso;
      notifyListeners();
    }
  }

  /// REQ-019: Decrease Font Size
  void decreaseFontSize() {
    if (_tamanioFuente - incrementoPaso >= tamanioMinimo) {
      _tamanioFuente -= incrementoPaso;
      notifyListeners();
    }
  }

  /// Restablece el tamaño de fuente al valor predeterminado (14px)
  void resetFontSize() {
    _tamanioFuente = 14.0;
    notifyListeners();
  }

  @override
  void dispose() {
    espacioTrabajo?.removeListener(_alCambiarWorkspace);
    controller.removeListener(_alCambiarTexto);
    controller.dispose();
    searchManager.dispose();
    super.dispose();
  }
}

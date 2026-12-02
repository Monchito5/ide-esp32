// Archivo: modules/editor/frontend/lib/nucleo/editor_state.dart
import 'package:flutter/material.dart';
import '../servicios/api_editor.dart';
import 'edit_manager.dart';
import 'search_manager.dart';
import 'syntax_highlighter.dart';

/// Estado global del editor de codigo (Editor View Settings y Core).
///
/// Responsabilidad compartida: Dev A (Editor Core), Dev C (View Settings).
class EditorState extends ChangeNotifier {
  EditorState({String? codigoInicial}) {
    controller = CppSyntaxHighlighterController(
      text: codigoInicial ??
          '// IDE ESP32 - Sketch\n'
              '#include <Arduino.h>\n\n'
              'const int LED_PIN = 2;\n\n'
              'void setup() {\n'
              '  Serial.begin(115200);\n'
              '  pinMode(LED_PIN, OUTPUT);\n'
              '  Serial.println("ESP32-S3 Iniciado correctamente.");\n'
              '}\n\n'
              'void loop() {\n'
              '  digitalWrite(LED_PIN, HIGH);\n'
              '  delay(500);\n'
              '  digitalWrite(LED_PIN, LOW);\n'
              '  delay(500);\n'
              '}\n',
    );

    editManager = EditManager(controller: controller);
    searchManager = SearchManager(
      controller: controller,
      onAntesDeModificar: editManager.registrarCambio,
      onDespuesDeModificar: editManager.sincronizarEstadoActual,
    );

    _recalcularMetricas();
    controller.addListener(_alCambiarTexto);
    searchManager.addListener(_alCambiarBusqueda);
  }

  late final CppSyntaxHighlighterController controller;
  late final EditManager editManager;
  late final SearchManager searchManager;

  // REQ-018 y REQ-019: Ajuste visual de tamano de fuente
  double _tamanioFuente = 14.0;
  static const double tamanioMinimo = 8.0;
  static const double tamanioMaximo = 36.0;
  static const double incrementoPaso = 2.0;

  double get tamanioFuente => _tamanioFuente;

  int _lineaActual = 1;
  int _columnaActual = 1;
  int _totalLineas = 1;

  int get lineaActual => _lineaActual;
  int get columnaActual => _columnaActual;
  int get totalLineas => _totalLineas;
  int get totalCaracteres => controller.text.length;

  /// Notifica un cambio originado por escritura manual en el TextField.
  void notificarEscrituraUsuario(String nuevoTexto) {
    editManager.registrarEscrituraUsuario(nuevoTexto);
  }

  void _alCambiarTexto() {
    _recalcularMetricas();
    notifyListeners();
  }

  void _alCambiarBusqueda() {
    notifyListeners();
  }

  void _recalcularMetricas() {
    final String texto = controller.text;
    _totalLineas = '\n'.allMatches(texto).length + 1;

    final seleccion = controller.selection;
    final int offset = seleccion.isValid
        ? seleccion.extentOffset.clamp(0, texto.length)
        : 0;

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
    controller.removeListener(_alCambiarTexto);
    searchManager.removeListener(_alCambiarBusqueda);
    controller.dispose();
    searchManager.dispose();
    super.dispose();
  }
}

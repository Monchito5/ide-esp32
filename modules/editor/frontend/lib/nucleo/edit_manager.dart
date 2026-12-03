// Archivo: modules/editor/frontend/lib/nucleo/edit_manager.dart
import 'dart:math';
import 'package:flutter/services.dart';
import 'syntax_highlighter.dart';

/// Snapshot de estado para el historial de Undo / Redo.
class SnapshotEdicion {
  const SnapshotEdicion({
    required this.texto,
    required this.seleccion,
  });

  final String texto;
  final TextSelection seleccion;
}

/// Gestor de comandos de edicion (Edit Manager).
///
/// Responsabilidad asignada a Dev A (Victor) con funciones compartidas
/// con Dev B y Dev C. Centraliza la logica comun para el menu y los atajos.
class EditManager {
  EditManager({
    required this.controller,
    this.tamanoTabulacion = 2,
  }) {
    _guardarSnapshotInicial();
  }

  final CppSyntaxHighlighterController controller;
  int tamanoTabulacion;

  final List<SnapshotEdicion> _historialUndo = [];
  final List<SnapshotEdicion> _historialRedo = [];
  static const int _maxHistorial = 100;
  static final RegExp _separadorPalabraRegex = RegExp(r'[\s;{}(),\[\]]');

  bool _enOperacionHistorial = false;
  bool _coalesciendoPalabra = false;
  String _textoPrevioUsuario = '';
  TextSelection _seleccionPreviaUsuario = const TextSelection.collapsed(
    offset: 0,
  );

  void _guardarSnapshotInicial() {
    _textoPrevioUsuario = controller.text;
    _seleccionPreviaUsuario = controller.selection;
    _historialUndo.add(
      SnapshotEdicion(
        texto: controller.text,
        seleccion: controller.selection,
      ),
    );
  }

  void _insertarSnapshot(SnapshotEdicion snapshot) {
    if (_historialUndo.isNotEmpty &&
        _historialUndo.last.texto == snapshot.texto) {
      return;
    }
    _historialUndo.add(snapshot);
    if (_historialUndo.length > _maxHistorial) {
      _historialUndo.removeAt(0);
    }
  }

  /// Sincroniza el puntero interno tras modificaciones externas controladas.
  void sincronizarEstadoActual() {
    _textoPrevioUsuario = controller.text;
    _seleccionPreviaUsuario = controller.selection;
    _coalesciendoPalabra = false;
  }

  /// Registra el estado actual antes de aplicar una modificacion programatica.
  void registrarCambio() {
    if (_enOperacionHistorial) return;

    _coalesciendoPalabra = false;
    _insertarSnapshot(
      SnapshotEdicion(
        texto: controller.text,
        seleccion: controller.selection,
      ),
    );
    _textoPrevioUsuario = controller.text;
    _seleccionPreviaUsuario = controller.selection;
    _historialRedo.clear();
  }

  /// Registra cambios provenientes de escritura manual agrupando por palabra.
  void registrarEscrituraUsuario(String nuevoTexto) {
    if (_enOperacionHistorial) {
      _textoPrevioUsuario = nuevoTexto;
      _seleccionPreviaUsuario = controller.selection;
      return;
    }
    if (nuevoTexto == _textoPrevioUsuario) {
      _seleccionPreviaUsuario = controller.selection;
      return;
    }

    _historialRedo.clear();
    final int delta = (nuevoTexto.length - _textoPrevioUsuario.length).abs();

    if (delta > 1) {
      _insertarSnapshot(
        SnapshotEdicion(
          texto: _textoPrevioUsuario,
          seleccion: _seleccionPreviaUsuario,
        ),
      );
      _coalesciendoPalabra = false;
    } else {
      final int cursor = controller.selection.baseOffset;
      final bool esSeparador = nuevoTexto.length > _textoPrevioUsuario.length &&
          cursor > 0 &&
          cursor <= nuevoTexto.length &&
          _separadorPalabraRegex.hasMatch(nuevoTexto[cursor - 1]);

      if (esSeparador) {
        _coalesciendoPalabra = false;
      } else if (!_coalesciendoPalabra) {
        _insertarSnapshot(
          SnapshotEdicion(
            texto: _textoPrevioUsuario,
            seleccion: _seleccionPreviaUsuario,
          ),
        );
        _coalesciendoPalabra = true;
      }
    }

    _textoPrevioUsuario = nuevoTexto;
    _seleccionPreviaUsuario = controller.selection;
  }

  // --- REQ-001: Undo ---
  bool canUndo() =>
      _historialUndo.length > 1 ||
      (_historialUndo.isNotEmpty &&
          _historialUndo.last.texto != controller.text);

  void undo() {
    if (!canUndo()) return;
    _enOperacionHistorial = true;
    _coalesciendoPalabra = false;

    _historialRedo.add(
      SnapshotEdicion(
        texto: controller.text,
        seleccion: controller.selection,
      ),
    );

    if (_historialUndo.last.texto == controller.text &&
        _historialUndo.length > 1) {
      _historialUndo.removeLast();
    }
    final SnapshotEdicion anterior = _historialUndo.last;

    controller.value = TextEditingValue(
      text: anterior.texto,
      selection: anterior.seleccion,
    );
    _textoPrevioUsuario = anterior.texto;
    _seleccionPreviaUsuario = anterior.seleccion;

    _enOperacionHistorial = false;
  }

  // --- REQ-002: Redo ---
  bool canRedo() => _historialRedo.isNotEmpty;

  void redo() {
    if (!canRedo()) return;
    _enOperacionHistorial = true;
    _coalesciendoPalabra = false;

    final SnapshotEdicion siguiente = _historialRedo.removeLast();
    _insertarSnapshot(
      SnapshotEdicion(
        texto: siguiente.texto,
        seleccion: siguiente.seleccion,
      ),
    );

    controller.value = TextEditingValue(
      text: siguiente.texto,
      selection: siguiente.seleccion,
    );
    _textoPrevioUsuario = siguiente.texto;
    _seleccionPreviaUsuario = siguiente.seleccion;

    _enOperacionHistorial = false;
  }

  // --- REQ-003: Copy ---
  Future<void> copy() async {
    final seleccion = controller.selection;
    if (!seleccion.isValid || seleccion.isCollapsed) return;

    final textoSeleccionado = seleccion.textInside(controller.text);
    await Clipboard.setData(ClipboardData(text: textoSeleccionado));
  }

  // --- REQ-005: Cut (actualizacion sincronica antes de await Clipboard) ---
  Future<void> cut() async {
    final seleccion = controller.selection;
    if (!seleccion.isValid || seleccion.isCollapsed) return;

    registrarCambio();
    final String textoActual = controller.text;
    final String textoSeleccionado = seleccion.textInside(textoActual);
    final String antes = seleccion.textBefore(textoActual);
    final String despues = seleccion.textAfter(textoActual);
    final String nuevoTexto = '$antes$despues';
    final nuevaSeleccion = TextSelection.collapsed(offset: antes.length);

    controller.value = TextEditingValue(
      text: nuevoTexto,
      selection: nuevaSeleccion,
    );
    _textoPrevioUsuario = nuevoTexto;
    _seleccionPreviaUsuario = nuevaSeleccion;

    await Clipboard.setData(ClipboardData(text: textoSeleccionado));
  }

  // --- REQ-006: Paste (sin foco previo inserta al final sin borrar nada) ---
  Future<void> paste() async {
    final datos = await Clipboard.getData(Clipboard.kTextPlain);
    final textoPegar = datos?.text ?? '';
    if (textoPegar.isEmpty) return;

    registrarCambio();
    final String textoActual = controller.text;
    final seleccion = controller.selection;

    final int start;
    final int end;
    if (!seleccion.isValid || seleccion.start < 0 || seleccion.end < 0) {
      start = textoActual.length;
      end = textoActual.length;
    } else {
      start = min(seleccion.start, seleccion.end).clamp(0, textoActual.length);
      end = max(seleccion.start, seleccion.end).clamp(0, textoActual.length);
    }

    final String antes = textoActual.substring(0, start);
    final String despues = textoActual.substring(end);

    final nuevoTexto = '$antes$textoPegar$despues';
    final nuevoCursor = antes.length + textoPegar.length;
    final nuevaSeleccion = TextSelection.collapsed(offset: nuevoCursor);

    controller.value = TextEditingValue(
      text: nuevoTexto,
      selection: nuevaSeleccion,
    );
    _textoPrevioUsuario = nuevoTexto;
    _seleccionPreviaUsuario = nuevaSeleccion;
  }

  // --- REQ-007: Select All ---
  void selectAll() {
    controller.selection = TextSelection(
      baseOffset: 0,
      extentOffset: controller.text.length,
    );
  }

  // --- REQ-008 / REQ-022: Go to Line (1-indexed con validacion) ---
  bool goToLine(int numeroLinea) {
    final lineas = controller.text.split('\n');
    final totalLineas = lineas.length;

    if (numeroLinea < 1 || numeroLinea > totalLineas) {
      return false;
    }

    int offset = 0;
    for (int i = 0; i < numeroLinea - 1; i++) {
      offset += lineas[i].length + 1;
    }

    final longitudLinea = lineas[numeroLinea - 1].length;
    controller.selection = TextSelection(
      baseOffset: offset,
      extentOffset: offset + longitudLinea,
    );
    return true;
  }

  // --- REQ-009: Copy for Forum (Markdown) ---
  Future<void> copyForForum() async {
    final seleccion = controller.selection;
    final String codigo = (!seleccion.isValid || seleccion.isCollapsed)
        ? controller.text
        : seleccion.textInside(controller.text);

    final String formatoMarkdown = '```cpp\n$codigo\n```';
    await Clipboard.setData(ClipboardData(text: formatoMarkdown));
  }

  // --- REQ-010: Comment / Uncomment (Toggle // con fronteras exactas) ---
  void toggleComment() {
    registrarCambio();
    final String texto = controller.text;
    final TextSelection seleccion = controller.selection;

    final int start = seleccion.isValid
        ? min(seleccion.start, seleccion.end).clamp(0, texto.length)
        : 0;
    final int end = seleccion.isValid
        ? max(seleccion.start, seleccion.end).clamp(0, texto.length)
        : 0;

    final lineas = texto.split('\n');
    int acumulado = 0;
    int inicioLineaIndex = 0;
    int finLineaIndex = 0;
    bool inicioHallado = false;

    for (int i = 0; i < lineas.length; i++) {
      final int finLineaActual = acumulado + lineas[i].length;
      if (!inicioHallado && start >= acumulado && start <= finLineaActual) {
        inicioLineaIndex = i;
        inicioHallado = true;
      }
      if (end >= acumulado && end <= finLineaActual) {
        finLineaIndex = i;
        break;
      }
      acumulado = finLineaActual + 1;
    }

    bool todasComentadas = true;
    for (int i = inicioLineaIndex; i <= finLineaIndex; i++) {
      if (lineas[i].trim().isNotEmpty &&
          !lineas[i].trimLeft().startsWith('//')) {
        todasComentadas = false;
        break;
      }
    }

    int deltaTotal = 0;
    int deltaPrimera = 0;
    for (int i = inicioLineaIndex; i <= finLineaIndex; i++) {
      final int lenAntes = lineas[i].length;
      if (todasComentadas) {
        final primerComentario = lineas[i].indexOf('//');
        if (primerComentario != -1) {
          final antes = lineas[i].substring(0, primerComentario);
          var despues = lineas[i].substring(primerComentario + 2);
          if (despues.startsWith(' ')) despues = despues.substring(1);
          lineas[i] = '$antes$despues';
        }
      } else {
        if (lineas[i].trim().isNotEmpty) {
          lineas[i] = '// ${lineas[i]}';
        }
      }
      final int diff = lineas[i].length - lenAntes;
      if (i == inicioLineaIndex) {
        deltaPrimera = diff;
      }
      deltaTotal += diff;
    }

    final String nuevoTexto = lineas.join('\n');
    final TextSelection nuevaSeleccion;
    if (start == end) {
      final int nuevoCursor =
          (start + deltaPrimera).clamp(0, nuevoTexto.length);
      nuevaSeleccion = TextSelection.collapsed(offset: nuevoCursor);
    } else {
      final int nuevoBase = start.clamp(0, nuevoTexto.length);
      final int nuevoExtent = (end + deltaTotal).clamp(0, nuevoTexto.length);
      nuevaSeleccion = TextSelection(
        baseOffset: nuevoBase,
        extentOffset: nuevoExtent,
      );
    }

    controller.value = TextEditingValue(
      text: nuevoTexto,
      selection: nuevaSeleccion,
    );
    _textoPrevioUsuario = nuevoTexto;
    _seleccionPreviaUsuario = nuevaSeleccion;
  }

  // --- REQ-011: Increase Indent ---
  void increaseIndent() {
    registrarCambio();
    final String unit = ' ' * tamanoTabulacion;
    final lineas = controller.text.split('\n');
    final seleccion = controller.selection;

    final int start = seleccion.isValid
        ? min(seleccion.start, seleccion.end).clamp(0, controller.text.length)
        : 0;
    final int end = seleccion.isValid
        ? max(seleccion.start, seleccion.end).clamp(0, controller.text.length)
        : 0;

    int acumulado = 0;
    int deltaTotal = 0;
    int deltaInicio = 0;
    bool primeraTocada = false;
    for (int i = 0; i < lineas.length; i++) {
      final int finLinea = acumulado + lineas[i].length;
      if (finLinea >= start && acumulado <= end) {
        lineas[i] = '$unit${lineas[i]}';
        deltaTotal += unit.length;
        if (!primeraTocada) {
          deltaInicio = unit.length;
          primeraTocada = true;
        }
      }
      acumulado = finLinea + 1;
    }

    final nuevoTexto = lineas.join('\n');
    final TextSelection nuevaSeleccion;
    if (start == end) {
      nuevaSeleccion = TextSelection.collapsed(
        offset: min(start + deltaInicio, nuevoTexto.length),
      );
    } else {
      nuevaSeleccion = TextSelection(
        baseOffset: min(start, nuevoTexto.length),
        extentOffset: min(end + deltaTotal, nuevoTexto.length),
      );
    }
    controller.value = TextEditingValue(
      text: nuevoTexto,
      selection: nuevaSeleccion,
    );
    _textoPrevioUsuario = nuevoTexto;
    _seleccionPreviaUsuario = nuevaSeleccion;
  }

  // --- REQ-012: Decrease Indent (soporta espacios y tabulaciones \t) ---
  void decreaseIndent() {
    registrarCambio();
    final String unit = ' ' * tamanoTabulacion;
    final lineas = controller.text.split('\n');
    final seleccion = controller.selection;

    final int start = seleccion.isValid
        ? min(seleccion.start, seleccion.end).clamp(0, controller.text.length)
        : 0;
    final int end = seleccion.isValid
        ? max(seleccion.start, seleccion.end).clamp(0, controller.text.length)
        : 0;

    int acumulado = 0;
    int removidosTotal = 0;
    int removidosInicio = 0;
    bool primeraTocada = false;
    for (int i = 0; i < lineas.length; i++) {
      final int finLinea = acumulado + lineas[i].length;
      if (finLinea >= start && acumulado <= end) {
        final antesLen = lineas[i].length;
        if (lineas[i].startsWith('\t')) {
          lineas[i] = lineas[i].substring(1);
        } else if (lineas[i].startsWith(unit)) {
          lineas[i] = lineas[i].substring(unit.length);
        } else if (lineas[i].startsWith(' ')) {
          lineas[i] = lineas[i].replaceFirst(RegExp(r'^ +'), '');
        }
        final diff = antesLen - lineas[i].length;
        removidosTotal += diff;
        if (!primeraTocada) {
          removidosInicio = diff;
          primeraTocada = true;
        }
      }
      acumulado = finLinea + 1;
    }

    final nuevoTexto = lineas.join('\n');
    final TextSelection nuevaSeleccion;
    if (start == end) {
      nuevaSeleccion = TextSelection.collapsed(
        offset: max(0, start - removidosInicio),
      );
    } else {
      nuevaSeleccion = TextSelection(
        baseOffset: max(0, min(start, nuevoTexto.length)),
        extentOffset: max(0, min(end - removidosTotal, nuevoTexto.length)),
      );
    }
    controller.value = TextEditingValue(
      text: nuevoTexto,
      selection: nuevaSeleccion,
    );
    _textoPrevioUsuario = nuevoTexto;
    _seleccionPreviaUsuario = nuevaSeleccion;
  }

  (String, bool) _limpiarComentariosYCadenas(String linea, bool enBloque) {
    final buffer = StringBuffer();
    String? enComilla;
    int i = 0;
    final int n = linea.length;

    while (i < n) {
      final String ch = linea[i];
      final String nxt = i + 1 < n ? linea[i + 1] : '';

      if (enBloque) {
        if (ch == '*' && nxt == '/') {
          enBloque = false;
          i += 2;
          continue;
        }
        i += 1;
        continue;
      }

      if (enComilla != null) {
        if (ch == r'\' && i + 1 < n) {
          i += 2;
          continue;
        }
        if (ch == enComilla) {
          enComilla = null;
        }
        i += 1;
        continue;
      }

      if (ch == '/' && nxt == '/') {
        break;
      }
      if (ch == '/' && nxt == '*') {
        enBloque = true;
        i += 2;
        continue;
      }
      if (ch == '"' || ch == "'") {
        enComilla = ch;
        i += 1;
        continue;
      }

      buffer.write(ch);
      i += 1;
    }

    return (buffer.toString(), enBloque);
  }

  // --- REQ-013: Auto Format local (respeta /* */, // y cadenas) ---
  void autoFormatLocal() {
    registrarCambio();
    final String codigo = controller.text;
    final lineas = codigo.split('\n');
    final String unit = ' ' * tamanoTabulacion;

    int nivel = 0;
    bool enBloque = false;
    final List<String> resultado = [];

    for (final linea in lineas) {
      final trimmed = linea.trim();

      if (trimmed.isEmpty) {
        resultado.add('');
        continue;
      }

      if (!enBloque && trimmed.startsWith('#')) {
        resultado.add(trimmed);
        continue;
      }

      final bool estabaEnBloque = enBloque;
      final (String efectivo, bool nuevoEnBloque) =
          _limpiarComentariosYCadenas(trimmed, enBloque);
      enBloque = nuevoEnBloque;

      if (estabaEnBloque && efectivo.trim().isEmpty) {
        resultado.add('${unit * nivel}$trimmed');
        continue;
      }

      final String efTrim = efectivo.trim();
      final int aperturas = '{'.allMatches(efTrim).length;
      final int cierres = '}'.allMatches(efTrim).length;

      if (efTrim.startsWith('}')) {
        nivel = max(0, nivel - 1);
        resultado.add('${unit * nivel}$trimmed');
        nivel = max(0, nivel + aperturas - (cierres - 1));
      } else {
        resultado.add('${unit * nivel}$trimmed');
        nivel = max(0, nivel + aperturas - cierres);
      }
    }

    final nuevoTexto = resultado.join('\n');
    controller.value = TextEditingValue(
      text: nuevoTexto,
      selection: const TextSelection.collapsed(offset: 0),
    );
    _textoPrevioUsuario = nuevoTexto;
    _seleccionPreviaUsuario = const TextSelection.collapsed(offset: 0);
  }
}

// Archivo: modules/editor/frontend/lib/nucleo/search_manager.dart
import 'package:flutter/material.dart';
import 'syntax_highlighter.dart';

/// Coincidencia individual de busqueda en el documento activo.
class CoincidenciaBusqueda {
  const CoincidenciaBusqueda({
    required this.inicio,
    required this.fin,
    required this.texto,
  });

  final int inicio;
  final int fin;
  final String texto;
}

/// Gestor de busqueda y reemplazo en el archivo activo.
///
/// Responsabilidad asignada a Dev B (Cesar) y Dev C (Nathaniel).
class SearchManager extends ChangeNotifier {
  SearchManager({
    required this.controller,
    this.onAntesDeModificar,
    this.onDespuesDeModificar,
  });

  final CppSyntaxHighlighterController controller;
  final VoidCallback? onAntesDeModificar;
  final VoidCallback? onDespuesDeModificar;

  String _terminoBusqueda = '';
  String _terminoReemplazo = '';
  String _textoIndexado = '';
  bool _sensibleMayusculas = false;
  bool _palabraCompleta = false;
  bool _barraVisible = false;

  final List<CoincidenciaBusqueda> _coincidencias = [];
  int _indiceActual = -1;

  String get terminoBusqueda => _terminoBusqueda;
  String get terminoReemplazo => _terminoReemplazo;
  bool get sensibleMayusculas => _sensibleMayusculas;
  bool get palabraCompleta => _palabraCompleta;
  bool get barraVisible => _barraVisible;
  int get totalCoincidencias => _coincidencias.length;
  int get indiceActual => _indiceActual;
  List<CoincidenciaBusqueda> get coincidencias =>
      List.unmodifiable(_coincidencias);

  void setBarraVisible(bool visible) {
    _barraVisible = visible;
    if (!visible) {
      _limpiarBusqueda();
    } else if (_terminoBusqueda.isNotEmpty) {
      _recalcularCoincidencias(seleccionar: true);
    }
    notifyListeners();
  }

  void setSensibleMayusculas(bool valor) {
    _sensibleMayusculas = valor;
    buscar(_terminoBusqueda);
  }

  void setPalabraCompleta(bool valor) {
    _palabraCompleta = valor;
    buscar(_terminoBusqueda);
  }

  void setTerminoReemplazo(String valor) {
    _terminoReemplazo = valor;
    notifyListeners();
  }

  RegExp _construirRegex(String termino) {
    String patron = RegExp.escape(termino);
    if (_palabraCompleta && termino.isNotEmpty) {
      final bool iniPalabra = RegExp(r'\w').hasMatch(termino[0]);
      final bool finPalabra =
          RegExp(r'\w').hasMatch(termino[termino.length - 1]);
      final String prefijo = iniPalabra ? r'(?<!\w)' : '';
      final String sufijo = finPalabra ? r'(?!\w)' : '';
      patron = '$prefijo$patron$sufijo';
    }
    return RegExp(
      patron,
      caseSensitive: _sensibleMayusculas,
      multiLine: true,
    );
  }

  void _asegurarIndiceActualizado() {
    if (_textoIndexado != controller.text && _terminoBusqueda.isNotEmpty) {
      _recalcularCoincidencias(seleccionar: false);
    }
  }

  void _recalcularCoincidencias({required bool seleccionar}) {
    _coincidencias.clear();
    _indiceActual = -1;
    _textoIndexado = controller.text;

    if (_terminoBusqueda.isEmpty) {
      return;
    }

    final RegExp regex = _construirRegex(_terminoBusqueda);
    for (final Match match in regex.allMatches(_textoIndexado)) {
      _coincidencias.add(
        CoincidenciaBusqueda(
          inicio: match.start,
          fin: match.end,
          texto: match.group(0)!,
        ),
      );
    }

    if (_coincidencias.isNotEmpty) {
      final int cursor =
          controller.selection.isValid ? controller.selection.baseOffset : 0;
      int proximo = 0;
      for (int i = 0; i < _coincidencias.length; i++) {
        if (_coincidencias[i].inicio >= cursor) {
          proximo = i;
          break;
        }
      }
      _indiceActual = proximo;
      if (seleccionar) {
        _seleccionarCoincidencia(proximo);
      }
    }
  }

  /// REQ-016: Use Selection for Find
  void useSelectionForFind() {
    final seleccion = controller.selection;
    if (seleccion.isValid && !seleccion.isCollapsed) {
      final texto = seleccion.textInside(controller.text);
      if (texto.isNotEmpty) {
        _terminoBusqueda = texto;
        _barraVisible = true;
        buscar(texto);
        return;
      }
    }
    _barraVisible = true;
    notifyListeners();
  }

  /// REQ-004 / REQ-022: Find
  void buscar(String termino) {
    _terminoBusqueda = termino;
    _recalcularCoincidencias(seleccionar: true);
    notifyListeners();
  }

  void _seleccionarCoincidencia(int indice) {
    if (indice < 0 || indice >= _coincidencias.length) return;
    _indiceActual = indice;
    final c = _coincidencias[indice];
    if (c.inicio < 0 || c.fin > controller.text.length) return;

    controller.selection = TextSelection(
      baseOffset: c.inicio,
      extentOffset: c.fin,
    );
  }

  /// REQ-014: Find Next (circular)
  void findNext() {
    _asegurarIndiceActualizado();
    if (_coincidencias.isEmpty) {
      notifyListeners();
      return;
    }
    final int siguiente = (_indiceActual + 1) % _coincidencias.length;
    _seleccionarCoincidencia(siguiente);
    notifyListeners();
  }

  /// REQ-015: Find Previous (circular)
  void findPrevious() {
    _asegurarIndiceActualizado();
    if (_coincidencias.isEmpty) {
      notifyListeners();
      return;
    }
    final int anterior =
        (_indiceActual - 1 + _coincidencias.length) % _coincidencias.length;
    _seleccionarCoincidencia(anterior);
    notifyListeners();
  }

  /// Reemplaza la coincidencia activa actual integrando Undo/Redo.
  void replace(String reemplazo) {
    _asegurarIndiceActualizado();
    if (_indiceActual < 0 || _indiceActual >= _coincidencias.length) {
      notifyListeners();
      return;
    }

    final c = _coincidencias[_indiceActual];
    final String actual = controller.text;
    if (c.inicio < 0 || c.fin > actual.length) {
      buscar(_terminoBusqueda);
      return;
    }

    onAntesDeModificar?.call();
    final String antes = actual.substring(0, c.inicio);
    final String despues = actual.substring(c.fin);
    final String nuevoTexto = '$antes$reemplazo$despues';
    final int nuevoOffset = c.inicio + reemplazo.length;

    controller.value = TextEditingValue(
      text: nuevoTexto,
      selection: TextSelection.collapsed(offset: nuevoOffset),
    );
    onDespuesDeModificar?.call();
    buscar(_terminoBusqueda);
  }

  /// Reemplaza todas las coincidencias en el documento integrando Undo/Redo.
  void replaceAll(String reemplazo) {
    _asegurarIndiceActualizado();
    if (_coincidencias.isEmpty || _terminoBusqueda.isEmpty) {
      notifyListeners();
      return;
    }

    onAntesDeModificar?.call();
    final RegExp regex = _construirRegex(_terminoBusqueda);
    final String nuevoTexto = controller.text.replaceAllMapped(
      regex,
      (_) => reemplazo,
    );

    controller.value = TextEditingValue(
      text: nuevoTexto,
      selection: const TextSelection.collapsed(offset: 0),
    );
    onDespuesDeModificar?.call();
    buscar(_terminoBusqueda);
  }

  void _limpiarBusqueda() {
    _coincidencias.clear();
    _indiceActual = -1;
    _textoIndexado = '';
  }
}

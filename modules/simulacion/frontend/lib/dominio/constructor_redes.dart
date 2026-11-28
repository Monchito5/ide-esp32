// Archivo: modules/simulacion/frontend/lib/dominio/constructor_redes.dart
// Capa de dominio puro: PROHIBIDO importar dart:ui, dart:io o package:flutter.

import 'diagrama.dart';

/// Agrupa pines conectados en redes electricas mediante Union-Find (Seccion 6.3).
class ConstructorRedes {
  final Map<String, String> _padres = <String, String>{};

  String _raizDe(String pin) {
    final padre = _padres.putIfAbsent(pin, () => pin);
    if (padre == pin) return pin;
    final raiz = _raizDe(padre);
    _padres[pin] = raiz;
    return raiz;
  }

  /// Declara que dos pines (formato "idParte:pin") estan conectados.
  void unir(String pinA, String pinB) {
    _padres[_raizDe(pinA)] = _raizDe(pinB);
  }

  /// Devuelve las redes como conjuntos de pines.
  List<Set<String>> construir() {
    final grupos = <String, Set<String>>{};
    for (final pin in _padres.keys.toList()) {
      grupos.putIfAbsent(_raizDe(pin), () => <String>{}).add(pin);
    }
    return grupos.values.toList();
  }

  /// Construye todas las redes electricas de un [Diagrama] a partir de sus cables.
  static List<Set<String>> desdeDiagrama(Diagrama diagrama) {
    final constructor = ConstructorRedes();
    for (final cable in diagrama.cables) {
      if (cable.desde.isNotEmpty && cable.hasta.isNotEmpty) {
        constructor.unir(cable.desde, cable.hasta);
      }
    }
    return constructor.construir();
  }

  /// Obtiene el conjunto de pines que comparten red con [pinObjetivo].
  static Set<String> redDePin(String pinObjetivo, List<Set<String>> redes) {
    for (final red in redes) {
      if (red.contains(pinObjetivo)) {
        return red;
      }
    }
    return <String>{pinObjetivo};
  }
}

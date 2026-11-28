// Archivo: modules/simulacion/frontend/lib/dominio/diagrama.dart
// Capa de dominio puro: PROHIBIDO importar dart:ui, dart:io o package:flutter.

/// Representa un pin perteneciente a una parte del circuito.
class PinCircuito {
  const PinCircuito({
    required this.nombre,
    required this.dx,
    required this.dy,
    this.funcion = 'digital',
  });

  final String nombre;
  final double dx;
  final double dy;
  final String funcion;
}

/// Instancia colocada de un componente electronico en el diagrama.
class Parte {
  const Parte({
    required this.id,
    required this.tipo,
    required this.left,
    required this.top,
    this.rotate = 0,
    this.hide = false,
    this.attrs = const <String, String>{},
  });

  final String id;
  final String tipo;
  final double left;
  final double top;
  final int rotate;
  final bool hide;
  final Map<String, String> attrs;

  Parte copyWith({
    String? id,
    String? tipo,
    double? left,
    double? top,
    int? rotate,
    bool? hide,
    Map<String, String>? attrs,
  }) {
    return Parte(
      id: id ?? this.id,
      tipo: tipo ?? this.tipo,
      left: left ?? this.left,
      top: top ?? this.top,
      rotate: rotate ?? this.rotate,
      hide: hide ?? this.hide,
      attrs: attrs ?? Map<String, String>.unmodifiable(this.attrs),
    );
  }
}

/// Conexion electrica entre dos pines ("idParte:pin").
class Cable {
  const Cable({
    required this.id,
    required this.desde,
    required this.hasta,
    this.color = 'green',
    this.trazado = const <String>[],
  });

  final String id;
  final String desde;
  final String hasta;
  final String color;
  final List<String> trazado;

  bool conectaParte(String idParte) {
    return desde.startsWith('$idParte:') || hasta.startsWith('$idParte:');
  }

  Cable copyWith({
    String? id,
    String? desde,
    String? hasta,
    String? color,
    List<String>? trazado,
  }) {
    return Cable(
      id: id ?? this.id,
      desde: desde ?? this.desde,
      hasta: hasta ?? this.hasta,
      color: color ?? this.color,
      trazado: trazado ?? List<String>.unmodifiable(this.trazado),
    );
  }
}

/// Estado estructural inmutable del diagrama de circuito (Seccion 6.2).
class Diagrama {
  const Diagrama({
    this.version = 1,
    this.autor = 'Equipo IDE ESP32',
    this.editor = 'ide-esp32',
    this.partes = const <Parte>[],
    this.cables = const <Cable>[],
    this.firmware = 'blink.bin',
    this.velocidad = 1.0,
  });

  final int version;
  final String autor;
  final String editor;
  final List<Parte> partes;
  final List<Cable> cables;
  final String firmware;
  final double velocidad;

  Parte? buscarParte(String id) {
    for (final p in partes) {
      if (p.id == id) return p;
    }
    return null;
  }

  Cable? buscarCable(String id) {
    for (final c in cables) {
      if (c.id == id) return c;
    }
    return null;
  }

  Diagrama copyWith({
    int? version,
    String? autor,
    String? editor,
    List<Parte>? partes,
    List<Cable>? cables,
    String? firmware,
    double? velocidad,
  }) {
    return Diagrama(
      version: version ?? this.version,
      autor: autor ?? this.autor,
      editor: editor ?? this.editor,
      partes: partes ?? List<Parte>.unmodifiable(this.partes),
      cables: cables ?? List<Cable>.unmodifiable(this.cables),
      firmware: firmware ?? this.firmware,
      velocidad: velocidad ?? this.velocidad,
    );
  }
}

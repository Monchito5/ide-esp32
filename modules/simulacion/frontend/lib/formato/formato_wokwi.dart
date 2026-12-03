// Archivo: modules/simulacion/frontend/lib/formato/formato_wokwi.dart
// Capa de formato pura: solo dart:convert y dominio (sin dart:ui, dart:io ni Flutter).

import 'dart:convert';

import '../dominio/diagrama.dart';

/// Equivalencias bidireccionales entre tipos Wokwi y tipos propios del IDE (Seccion 6.4).
class CompatibilidadWokwi {
  static const Map<String, String> _wokwiAIde = <String, String>{
    'wokwi-esp32-devkit-v1': 'ide-esp32-devkit',
    'board-esp32-devkit-c-v4': 'ide-esp32-devkit',
    'board-esp32-s3-devkitc-1': 'ide-esp32-devkit',
    'wokwi-led': 'ide-led',
    'wokwi-resistor': 'ide-resistor',
    'wokwi-pushbutton': 'ide-pushbutton',
    'wokwi-potentiometer': 'ide-potentiometer',
    'wokwi-slide-potentiometer': 'ide-potentiometer',
    'wokwi-rgb-led': 'ide-rgb-led',
    'wokwi-buzzer': 'ide-buzzer',
    'wokwi-hc-sr04': 'ide-hc-sr04',
    'wokwi-dht22': 'ide-dht22',
  };

  static const Map<String, String> _ideAWokwi = <String, String>{
    'ide-esp32-devkit': 'wokwi-esp32-devkit-v1',
    'ide-led': 'wokwi-led',
    'ide-resistor': 'wokwi-resistor',
    'ide-pushbutton': 'wokwi-pushbutton',
    'ide-potentiometer': 'wokwi-potentiometer',
    'ide-rgb-led': 'wokwi-rgb-led',
    'ide-buzzer': 'wokwi-buzzer',
    'ide-hc-sr04': 'wokwi-hc-sr04',
    'ide-dht22': 'wokwi-dht22',
  };

  static String normalizarAlImportar(String tipoExterno) {
    return _wokwiAIde[tipoExterno.trim()] ?? tipoExterno.trim();
  }

  static String exportarComoWokwi(String tipoIde) {
    return _ideAWokwi[tipoIde.trim()] ?? tipoIde.trim();
  }
}

/// Lector y escritor de proyectos en formato compatible con diagram.json de Wokwi (Seccion 6.4).
class FormatoDiagramaWokwi {
  static Diagrama desdeJsonString(String contenidoJson) {
    final decoded = jsonDecode(contenidoJson);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException(
          'El archivo de circuito debe ser un objeto JSON.');
    }
    return desdeMapa(decoded);
  }

  static Diagrama desdeMapa(Map<String, dynamic> json) {
    final version = (json['version'] as num?)?.toInt() ?? 1;
    final autor = json['author']?.toString() ?? 'Equipo IDE ESP32';
    final editor = json['editor']?.toString() ?? 'ide-esp32';

    final partesRaw = (json['parts'] as List?) ?? const <dynamic>[];
    final partes = <Parte>[];
    for (final item in partesRaw) {
      if (item is Map) {
        final id = item['id']?.toString() ?? 'parte_${partes.length + 1}';
        final rawType = item['type']?.toString() ?? 'desconocido';
        final left = (item['left'] as num?)?.toDouble() ?? 0.0;
        final top = (item['top'] as num?)?.toDouble() ?? 0.0;
        final rotate = (item['rotate'] as num?)?.toInt() ?? 0;
        final hide = item['hide'] == true;
        final rawAttrs = item['attrs'];
        final attrs = <String, String>{};
        if (rawAttrs is Map) {
          rawAttrs.forEach((k, v) {
            attrs[k.toString()] = v?.toString() ?? '';
          });
        }
        if (!_esTipoNativoIde(rawType) &&
            CompatibilidadWokwi.normalizarAlImportar(rawType) != rawType) {
          attrs.putIfAbsent('_wokwi_type', () => rawType);
        }
        partes.add(
          Parte(
            id: id,
            tipo: CompatibilidadWokwi.normalizarAlImportar(rawType),
            left: left,
            top: top,
            rotate: rotate,
            hide: hide,
            attrs: attrs,
          ),
        );
      }
    }

    final connRaw = (json['connections'] as List?) ?? const <dynamic>[];
    final cables = <Cable>[];
    for (int i = 0; i < connRaw.length; i++) {
      final item = connRaw[i];
      if (item is List && item.length >= 3) {
        final desde = item[0]?.toString() ?? '';
        final hasta = item[1]?.toString() ?? '';
        final color = item[2]?.toString() ?? 'green';
        final instrucciones = <String>[];
        if (item.length >= 4 && item[3] is List) {
          for (final paso in item[3] as List) {
            instrucciones.add(paso.toString());
          }
        }
        if (desde.contains(':') && hasta.contains(':')) {
          cables.add(
            Cable(
              id: 'w_${i + 1}',
              desde: desde,
              hasta: hasta,
              color: color.isEmpty ? 'green' : color,
              trazado: instrucciones,
            ),
          );
        }
      }
    }

    String firmware = 'blink.bin';
    double velocidad = 1.0;
    final ideBlock = json['ide'];
    if (ideBlock is Map) {
      firmware = ideBlock['firmware']?.toString() ?? firmware;
      velocidad = (ideBlock['velocidad'] as num?)?.toDouble() ?? velocidad;
    }

    return Diagrama(
      version: version,
      autor: autor,
      editor: editor,
      partes: partes,
      cables: cables,
      firmware: firmware,
      velocidad: velocidad,
    );
  }

  static bool _esTipoNativoIde(String tipo) => tipo.startsWith('ide-');

  static Map<String, dynamic> aMapa(
    Diagrama diagrama, {
    bool usarTiposWokwi = false,
  }) {
    return <String, dynamic>{
      'version': diagrama.version,
      'author': diagrama.autor,
      'editor': diagrama.editor,
      'parts': diagrama.partes.map((p) {
        final attrsLimpios = Map<String, String>.of(p.attrs)
          ..remove('_wokwi_type');
        final tipoSalida = usarTiposWokwi
            ? CompatibilidadWokwi.exportarComoWokwi(p.tipo)
            : p.tipo;
        return <String, dynamic>{
          'id': p.id,
          'type': tipoSalida,
          'left': p.left,
          'top': p.top,
          if (p.rotate != 0) 'rotate': p.rotate,
          if (p.hide) 'hide': true,
          'attrs': attrsLimpios,
        };
      }).toList(),
      'connections': diagrama.cables
          .map(
            (c) => <dynamic>[
              c.desde,
              c.hasta,
              c.color,
              c.trazado,
            ],
          )
          .toList(),
      'ide': <String, dynamic>{
        'firmware': diagrama.firmware,
        'velocidad': diagrama.velocidad,
      },
    };
  }

  static String aJsonString(
    Diagrama diagrama, {
    bool usarTiposWokwi = false,
  }) {
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(aMapa(diagrama, usarTiposWokwi: usarTiposWokwi));
  }
}

/// Plantillas listas para usar desde el menu Simulacion y el estado vacio (Seccion 6.14).
class PlantillasCircuito {
  /// Plantilla 1: Parpadeo de LED con resistencia de 220 ohmios en GPIO2.
  static Diagrama parpadeoLed() {
    return const Diagrama(
      partes: <Parte>[
        Parte(
          id: 'esp',
          tipo: 'ide-esp32-devkit',
          left: 48.0,
          top: 48.0,
          attrs: <String, String>{'variante': 'ESP32-S3'},
        ),
        Parte(
          id: 'r1',
          tipo: 'ide-resistor',
          left: 240.0,
          top: 67.2,
          attrs: <String, String>{'value': '220'},
        ),
        Parte(
          id: 'led1',
          tipo: 'ide-led',
          left: 355.2,
          top: 38.4,
          attrs: <String, String>{'color': 'red', 'label': 'LED_GPIO2'},
        ),
      ],
      cables: <Cable>[
        Cable(id: 'w1', desde: 'esp:GPIO2', hasta: 'r1:1', color: 'green'),
        Cable(id: 'w2', desde: 'r1:2', hasta: 'led1:A', color: 'green'),
        Cable(id: 'w3', desde: 'led1:C', hasta: 'esp:GND', color: 'black'),
      ],
      firmware: 'blink_esp32s3.bin',
    );
  }

  /// Plantilla 2: Pulsador en GPIO4 controlando LED en GPIO2 con resistencia en serie.
  static Diagrama botonYLed() {
    final base = parpadeoLed();
    return base.copyWith(
      partes: <Parte>[
        ...base.partes,
        const Parte(
          id: 'btn1',
          tipo: 'ide-pushbutton',
          left: 240.0,
          top: 144.0,
          attrs: <String, String>{'color': 'blue'},
        ),
      ],
      cables: <Cable>[
        ...base.cables,
        const Cable(
            id: 'w4', desde: 'esp:3V3', hasta: 'btn1:1.l', color: 'red'),
        const Cable(
            id: 'w5', desde: 'btn1:2.r', hasta: 'esp:GPIO4', color: 'blue'),
      ],
      firmware: 'button_led_esp32s3.bin',
    );
  }

  /// Plantilla 3: Doble canal de salida LED (GPIO2 y GPIO4) para pruebas de PWM.
  static Diagrama salidaPwm() {
    final base = parpadeoLed();
    return base.copyWith(
      partes: <Parte>[
        ...base.partes,
        const Parte(
          id: 'r2',
          tipo: 'ide-resistor',
          left: 240.0,
          top: 134.4,
          attrs: <String, String>{'value': '330'},
        ),
        const Parte(
          id: 'led2',
          tipo: 'ide-led',
          left: 355.2,
          top: 115.2,
          attrs: <String, String>{'color': 'blue', 'label': 'PWM_GPIO4'},
        ),
      ],
      cables: <Cable>[
        ...base.cables,
        const Cable(
            id: 'w4', desde: 'esp:GPIO4', hasta: 'r2:1', color: 'orange'),
        const Cable(id: 'w5', desde: 'r2:2', hasta: 'led2:A', color: 'orange'),
        const Cable(
            id: 'w6', desde: 'led2:C', hasta: 'esp:GND', color: 'black'),
      ],
      firmware: 'pwm_fade_esp32s3.bin',
    );
  }

  /// Plantilla 4: Potenciometro analógico en GPIO4 modulando LED en GPIO2 y Buzzer en GPIO5.
  static Diagrama potenciometroYLed() {
    final base = parpadeoLed();
    return base.copyWith(
      partes: <Parte>[
        ...base.partes,
        const Parte(
          id: 'pot1',
          tipo: 'ide-potentiometer',
          left: 240.0,
          top: 144.0,
          attrs: <String, String>{'value': '10000', 'posicion': '75'},
        ),
        const Parte(
          id: 'bz1',
          tipo: 'ide-buzzer',
          left: 355.2,
          top: 144.0,
          attrs: <String, String>{'tono_hz': '1000'},
        ),
      ],
      cables: <Cable>[
        ...base.cables,
        const Cable(
            id: 'w4', desde: 'pot1:GND', hasta: 'esp:GND', color: 'black'),
        const Cable(
            id: 'w5', desde: 'pot1:SIG', hasta: 'esp:GPIO4', color: 'yellow'),
        const Cable(
            id: 'w6', desde: 'pot1:VCC', hasta: 'esp:3V3', color: 'red'),
        const Cable(
            id: 'w7', desde: 'bz1:1', hasta: 'esp:GPIO5', color: 'purple'),
        const Cable(id: 'w8', desde: 'bz1:2', hasta: 'esp:GND', color: 'black'),
      ],
      firmware: 'adc_pot_esp32s3.bin',
    );
  }
}

// Archivo: modules/simulacion/frontend/lib/dominio/validacion/reglas_electricas.dart
// Capa de dominio puro: PROHIBIDO importar dart:ui, dart:io o package:flutter.

import '../constructor_redes.dart';
import '../diagrama.dart';

/// Nivel de severidad de un hallazgo electrico (Seccion 6.7).
enum GravedadDiagnostico {
  error,
  advertencia,
  informacion,
}

/// Diagnostico electrico individual con causa, solucion y elementos implicados.
class DiagnosticoElectrico {
  const DiagnosticoElectrico({
    required this.codigo,
    required this.gravedad,
    required this.mensaje,
    this.pinesImplicados = const <String>{},
    this.idParteImplicada,
  });

  final String codigo;
  final GravedadDiagnostico gravedad;
  final String mensaje;
  final Set<String> pinesImplicados;
  final String? idParteImplicada;
}

/// Motor puro de validacion electrica del circuito (Seccion 6.7).
class ValidadorElectrico {
  static const Set<String> _pinesAlimentacion = <String>{
    '3V3',
    '5V',
    'VCC',
    'VIN',
  };
  static const Set<String> _pinesTierra = <String>{'GND', 'GND.1', 'GND.2'};
  static const Set<String> _pinesFlashReservados = <String>{
    'GPIO6',
    'GPIO7',
    'GPIO8',
    'GPIO9',
    'GPIO10',
    'GPIO11',
  };

  static bool _esPinAlimentacion(String endpoint) {
    final partes = endpoint.split(':');
    return partes.length == 2 &&
        _pinesAlimentacion.contains(partes[1].toUpperCase());
  }

  static bool _esPinTierra(String endpoint) {
    final partes = endpoint.split(':');
    return partes.length == 2 && _pinesTierra.contains(partes[1].toUpperCase());
  }

  /// Evalua las 5 reglas electricas de la Seccion 6.7 sobre el [Diagrama].
  static List<DiagnosticoElectrico> evaluar(Diagrama diagrama) {
    final hallazgos = <DiagnosticoElectrico>[];
    final redes = ConstructorRedes.desdeDiagrama(diagrama);
    final partesPorId = <String, Parte>{
      for (final p in diagrama.partes) p.id: p,
    };

    // 1. Cortocircuito: VCC y GND en la misma red
    // 2. Conflicto de salidas digitales o uso de GPIO6..11 reservados por flash
    for (final red in redes) {
      final tieneVcc = red.any(_esPinAlimentacion);
      final tieneGnd = red.any(_esPinTierra);
      if (tieneVcc && tieneGnd) {
        hallazgos.add(
          DiagnosticoElectrico(
            codigo: 'CORTOCIRCUITO_VCC_GND',
            gravedad: GravedadDiagnostico.error,
            mensaje:
                'Cortocircuito: VCC y GND están en la misma red. Revise los cables resaltados',
            pinesImplicados: red,
          ),
        );
      }

      // Pines GPIO reservados por la memoria flash SPI
      for (final ep in red) {
        final segs = ep.split(':');
        if (segs.length == 2 &&
            _pinesFlashReservados.contains(segs[1].toUpperCase())) {
          hallazgos.add(
            DiagnosticoElectrico(
              codigo: 'PIN_FLASH_RESERVADO',
              gravedad: GravedadDiagnostico.advertencia,
              mensaje:
                  '${segs[1].toUpperCase()} está reservado por la memoria flash',
              pinesImplicados: <String>{ep},
              idParteImplicada: segs[0],
            ),
          );
        }
      }

      // Dos o mas pines GPIO de placa conduciendo la misma red sin resistencia intermedia
      final gpiosEnRed = red.where((ep) {
        final segs = ep.split(':');
        if (segs.length != 2) return false;
        final parte = partesPorId[segs[0]];
        if (parte == null) return false;
        return parte.tipo.contains('esp32') &&
            segs[1].toUpperCase().startsWith('GPIO');
      }).toList();
      if (gpiosEnRed.length >= 2) {
        hallazgos.add(
          DiagnosticoElectrico(
            codigo: 'CONFLICTO_SALIDAS',
            gravedad: GravedadDiagnostico.advertencia,
            mensaje:
                'Dos salidas comparten red y podrían entrar en conflicto. Deje solo una',
            pinesImplicados: gpiosEnRed.toSet(),
          ),
        );
      }
    }

    // 3. LED sin resistencia en serie
    final idsResistencias = diagrama.partes
        .where((p) => p.tipo.contains('resistor'))
        .map((p) => p.id)
        .toSet();

    for (final parte in diagrama.partes) {
      if (parte.tipo == 'ide-led') {
        final redAnodo = ConstructorRedes.redDePin('${parte.id}:A', redes);
        final redCatodo = ConstructorRedes.redDePin('${parte.id}:C', redes);
        final conectado = redAnodo.length > 1 || redCatodo.length > 1;
        if (conectado) {
          final tieneResistencia = <String>{...redAnodo, ...redCatodo}.any(
            (ep) => idsResistencias.contains(ep.split(':').first),
          );
          if (!tieneResistencia) {
            hallazgos.add(
              DiagnosticoElectrico(
                codigo: 'LED_SIN_RESISTENCIA',
                gravedad: GravedadDiagnostico.advertencia,
                mensaje:
                    'El LED (${parte.id}) no tiene resistencia en serie y podría dañarse. Agregue una resistencia',
                pinesImplicados: <String>{'${parte.id}:A', '${parte.id}:C'},
                idParteImplicada: parte.id,
              ),
            );
          }
        }
      } else if (parte.tipo == 'ide-rgb-led') {
        final redCom = ConstructorRedes.redDePin('${parte.id}:COM', redes);
        final redR = ConstructorRedes.redDePin('${parte.id}:R', redes);
        final redG = ConstructorRedes.redDePin('${parte.id}:G', redes);
        final redB = ConstructorRedes.redDePin('${parte.id}:B', redes);
        final conectado = redR.length > 1 || redG.length > 1 || redB.length > 1;
        if (conectado) {
          final tieneResistencia = <String>{
            ...redCom,
            ...redR,
            ...redG,
            ...redB,
          }.any((ep) => idsResistencias.contains(ep.split(':').first));
          if (!tieneResistencia) {
            hallazgos.add(
              DiagnosticoElectrico(
                codigo: 'LED_SIN_RESISTENCIA',
                gravedad: GravedadDiagnostico.advertencia,
                mensaje:
                    'El LED RGB (${parte.id}) no tiene resistencia en serie y podría dañarse. Agregue una resistencia',
                pinesImplicados: <String>{
                  '${parte.id}:R',
                  '${parte.id}:G',
                  '${parte.id}:B',
                },
                idParteImplicada: parte.id,
              ),
            );
          }
        }
      }

      // 4. Entrada (pulsador) sin conexion o sin referencia de pull/tierra
      if (parte.tipo.contains('pushbutton')) {
        final red1 = ConstructorRedes.redDePin('${parte.id}:1.l', redes);
        final red2 = ConstructorRedes.redDePin('${parte.id}:2.r', redes);
        if (red1.length <= 1 || red2.length <= 1) {
          hallazgos.add(
            DiagnosticoElectrico(
              codigo: 'ENTRADA_FLOTANTE',
              gravedad: GravedadDiagnostico.informacion,
              mensaje:
                  'La entrada (${parte.id}) puede leer valores aleatorios. Use una resistencia o INPUT_PULLUP',
              pinesImplicados: <String>{'${parte.id}:1.l', '${parte.id}:2.r'},
              idParteImplicada: parte.id,
            ),
          );
        }
      }
    }

    return hallazgos;
  }
}

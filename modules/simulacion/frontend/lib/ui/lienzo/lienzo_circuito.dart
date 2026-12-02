// Archivo: modules/simulacion/frontend/lib/ui/lienzo/lienzo_circuito.dart
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import '../../catalogo/catalogo_partes.dart';
import '../../dominio/diagrama.dart';
import '../../sesion/estado_senales.dart';
import 'semantica_parte.dart';

/// Paso estandar de cuadricula de 0.1 pulgadas a 96 ppp (Seccion 6.6).
const double kPasoCuadriculaPx = 9.6;

/// Ajusta una coordenada al paso de cuadricula de 9.6 px.
double ajustarACuadricula(double valor, {bool activo = true}) {
  if (!activo) return valor;
  return (valor / kPasoCuadriculaPx).round() * kPasoCuadriculaPx;
}

/// Calcula la posicion absoluta de un pin en coordenadas del lienzo.
Offset posicionAbsolutaPin(Parte parte, PinCircuito pin) {
  return Offset(parte.left + pin.dx, parte.top + pin.dy);
}

/// Pintor de fondo y cuadricula de 9.6 px del lienzo (Capa 1 — Seccion 6.6).
class PintorCuadriculaCircuito extends CustomPainter {
  const PintorCuadriculaCircuito({
    required this.colorLienzo,
    required this.colorCuadricula,
    this.paso = kPasoCuadriculaPx,
  });

  final Color colorLienzo;
  final Color colorCuadricula;
  final double paso;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = colorLienzo,
    );

    final paintMenor = Paint()
      ..color = colorCuadricula.withOpacity(0.55)
      ..strokeWidth = 1.0;
    final paintMayor = Paint()
      ..color = colorCuadricula
      ..strokeWidth = 1.2;

    int idxX = 0;
    for (double x = 0; x <= size.width; x += paso) {
      canvas.drawLine(
        Offset(x, 0),
        Offset(x, size.height),
        (idxX % 5 == 0) ? paintMayor : paintMenor,
      );
      idxX++;
    }
    int idxY = 0;
    for (double y = 0; y <= size.height; y += paso) {
      canvas.drawLine(
        Offset(0, y),
        Offset(size.width, y),
        (idxY % 5 == 0) ? paintMayor : paintMenor,
      );
      idxY++;
    }
  }

  @override
  bool shouldRepaint(covariant PintorCuadriculaCircuito oldDelegate) {
    return oldDelegate.colorLienzo != colorLienzo ||
        oldDelegate.colorCuadricula != colorCuadricula ||
        oldDelegate.paso != paso;
  }
}

/// Pintor de cables ortogonales con colores Wokwi y resaltado de red (Capa 3 — Seccion 6.6 y 6.7).
class PintorCablesCircuito extends CustomPainter {
  const PintorCablesCircuito({
    required this.diagrama,
    required this.tokens,
    this.idCableSeleccionado,
    this.redResaltada = const <String>{},
    this.pinesEnCorto = const <String>{},
  });

  final Diagrama diagrama;
  final TokensIde tokens;
  final String? idCableSeleccionado;
  final Set<String> redResaltada;
  final Set<String> pinesEnCorto;

  Offset? _resolverEndpoint(String endpoint) {
    final segs = endpoint.split(':');
    if (segs.length != 2) return null;
    final parte = diagrama.buscarParte(segs[0]);
    if (parte == null) return null;
    final def = CatalogoPartes.obtener(parte.tipo);
    for (final pin in def.pines) {
      if (pin.nombre == segs[1]) {
        return posicionAbsolutaPin(parte, pin);
      }
    }
    return Offset(parte.left + def.ancho / 2, parte.top + def.alto / 2);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final trazoPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    for (final cable in diagrama.cables) {
      final p1 = _resolverEndpoint(cable.desde);
      final p2 = _resolverEndpoint(cable.hasta);
      if (p1 == null || p2 == null) continue;

      final enCorto = pinesEnCorto.contains(cable.desde) ||
          pinesEnCorto.contains(cable.hasta);
      final enRedActiva = redResaltada.contains(cable.desde) ||
          redResaltada.contains(cable.hasta) ||
          cable.id == idCableSeleccionado;

      final colorBase = enCorto
          ? tokens.senalConflicto
          : (enRedActiva ? tokens.seleccion : tokens.colorCable(cable.color));

      final midX = ajustarACuadricula((p1.dx + p2.dx) / 2);
      final path = Path()
        ..moveTo(p1.dx, p1.dy)
        ..lineTo(midX, p1.dy)
        ..lineTo(midX, p2.dy)
        ..lineTo(p2.dx, p2.dy);

      if (enRedActiva || enCorto) {
        trazoPaint
          ..color = colorBase.withOpacity(0.28)
          ..strokeWidth = 7.0;
        canvas.drawPath(path, trazoPaint);
      }

      // Borde de 1 px para cable negro sobre lienzo oscuro (Seccion 4.3)
      if (tokens.esOscuro &&
          (cable.color.toLowerCase() == 'black' ||
              cable.color.toLowerCase() == 'negro')) {
        trazoPaint
          ..color = const Color(0xFF9FB0C0)
          ..strokeWidth = 4.2;
        canvas.drawPath(path, trazoPaint);
      }

      trazoPaint
        ..color = colorBase
        ..strokeWidth = enRedActiva ? 3.4 : 2.6;
      canvas.drawPath(path, trazoPaint);
    }
  }

  @override
  bool shouldRepaint(covariant PintorCablesCircuito oldDelegate) {
    return oldDelegate.diagrama != diagrama ||
        oldDelegate.tokens != tokens ||
        oldDelegate.idCableSeleccionado != idCableSeleccionado ||
        oldDelegate.redResaltada.length != redResaltada.length ||
        oldDelegate.pinesEnCorto.length != pinesEnCorto.length;
  }
}

/// Representacion visual interactiva de una parte del circuito con RepaintBoundary y SemanticaParte.
class WidgetParteCircuito extends StatelessWidget {
  const WidgetParteCircuito({
    super.key,
    required this.parte,
    required this.definicion,
    required this.seleccionada,
    required this.enSimulacion,
    required this.estadoSenales,
    required this.pulsadorPresionado,
    required this.pinOrigenCable,
    required this.alSeleccionarParte,
    required this.alMoverParte,
    required this.alTocarPin,
    required this.alAlternarPulsador,
  });

  final Parte parte;
  final DefinicionParte definicion;
  final bool seleccionada;
  final bool enSimulacion;
  final EstadoSenales estadoSenales;
  final bool pulsadorPresionado;
  final String? pinOrigenCable;
  final VoidCallback alSeleccionarParte;
  final void Function(double deltaX, double deltaY, bool finalizado)
      alMoverParte;
  final void Function(String endpointPin) alTocarPin;
  final VoidCallback alAlternarPulsador;

  Color _colorLenteLed(String nombreColor) {
    switch (nombreColor.toLowerCase()) {
      case 'green':
        return const Color(0xFF3FB950);
      case 'blue':
        return const Color(0xFF38BDF8);
      case 'yellow':
        return const Color(0xFFFACC15);
      case 'orange':
        return const Color(0xFFFB923C);
      case 'white':
        return const Color(0xFFE6EDF3);
      case 'red':
      default:
        return const Color(0xFFFF5252);
    }
  }

  Color _colorParaNivel(TokensIde tokens, NivelSenal nivel) {
    switch (nivel) {
      case NivelSenal.alto:
        return tokens.senalAlta;
      case NivelSenal.bajo:
        return tokens.senalBaja;
      case NivelSenal.flotante:
        return tokens.senalFlotante;
      case NivelSenal.conflicto:
        return tokens.senalConflicto;
    }
  }

  String _descripcionSemantica() {
    if (parte.tipo == 'ide-led') {
      final encendido = estadoSenales.ledEncendido(parte.id);
      final color = parte.attrs['color'] ?? 'red';
      return 'LED $color (${parte.id}), estado ${encendido ? "encendido (1)" : "apagado (0)"}';
    }
    if (parte.tipo == 'ide-resistor') {
      final ohms = parte.attrs['value'] ?? '220';
      return 'Resistencia ${parte.id} de $ohms ohmios';
    }
    if (parte.tipo == 'ide-pushbutton') {
      return 'Pulsador ${parte.id}, ${pulsadorPresionado ? "presionado" : "liberado"}';
    }
    return '${definicion.nombre} (${parte.id})';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    final esLed = parte.tipo == 'ide-led';
    final esResistencia = parte.tipo == 'ide-resistor';
    final esPulsador = parte.tipo == 'ide-pushbutton';
    final esPlaca = parte.tipo == 'ide-esp32-devkit';

    return RepaintBoundary(
      child: SemanticaParte(
        descripcion: _descripcionSemantica(),
        seleccionada: seleccionada,
        alSeleccionar: alSeleccionarParte,
        hijo: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            alSeleccionarParte();
            if (enSimulacion && esPulsador) {
              alAlternarPulsador();
            }
          },
          onPanUpdate: enSimulacion
              ? null
              : (details) =>
                  alMoverParte(details.delta.dx, details.delta.dy, false),
          onPanEnd: enSimulacion ? null : (_) => alMoverParte(0.0, 0.0, true),
          child: SizedBox(
            width: definicion.ancho + 28,
            height: definicion.alto + 28,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Cuerpo de la parte
                Positioned(
                  left: 0,
                  top: 0,
                  width: definicion.ancho,
                  height: definicion.alto,
                  child: AnimatedBuilder(
                    animation: Listenable.merge([
                      for (final p in definicion.pines)
                        estadoSenales.nivelDe('${parte.id}:${p.nombre}'),
                    ]),
                    builder: (context, _) {
                      final ledOn =
                          esLed && estadoSenales.ledEncendido(parte.id);
                      final duty = esLed
                          ? estadoSenales.cicloTrabajoDe('${parte.id}:A')
                          : 1.0;
                      final colorLed =
                          _colorLenteLed(parte.attrs['color'] ?? 'red');

                      return Container(
                        decoration: BoxDecoration(
                          color: esPlaca
                              ? const Color(0xFF132A1E)
                              : (esResistencia
                                  ? const Color(0xFFD7B377)
                                  : tokens.superficieElevada),
                          borderRadius: BorderRadius.circular(esLed ? 18 : 6),
                          border: Border.all(
                            color: seleccionada
                                ? tokens.seleccion
                                : tokens.bordeControl,
                            width: seleccionada ? tokens.grosorAnilloFoco : 1.2,
                          ),
                          boxShadow: (esLed && ledOn)
                              ? [
                                  BoxShadow(
                                    color: colorLed.withOpacity(0.55 * duty),
                                    blurRadius: 14,
                                    spreadRadius: 3,
                                  ),
                                ]
                              : null,
                        ),
                        padding: const EdgeInsets.all(4),
                        child: _construirInteriorParte(
                          tokens: tokens,
                          esPlaca: esPlaca,
                          esLed: esLed,
                          ledOn: ledOn,
                          duty: duty,
                          colorLed: colorLed,
                          esResistencia: esResistencia,
                          esPulsador: esPulsador,
                        ),
                      );
                    },
                  ),
                ),
                // Pines con objetivo tactil >= 24x24 px (WCAG 2.5.8) y simbolo 1/0/Z/!
                for (final pin in definicion.pines)
                  Positioned(
                    left: pin.dx - 12,
                    top: pin.dy - 12,
                    width: 24,
                    height: 24,
                    child: ValueListenableBuilder<NivelSenal>(
                      valueListenable:
                          estadoSenales.nivelDe('${parte.id}:${pin.nombre}'),
                      builder: (context, nivel, _) {
                        final endpoint = '${parte.id}:${pin.nombre}';
                        final esOrigen = pinOrigenCable == endpoint;
                        final colorPin = esOrigen
                            ? tokens.seleccion
                            : _colorParaNivel(tokens, nivel);
                        return Tooltip(
                          message:
                              '$endpoint (${pin.funcion}) — Nivel: ${nivel.etiqueta}',
                          child: InkWell(
                            key: Key('pin_$endpoint'),
                            onTap: () => alTocarPin(endpoint),
                            borderRadius: BorderRadius.circular(12),
                            child: Center(
                              child: Container(
                                width: 15,
                                height: 15,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: colorPin,
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: tokens.fondo,
                                    width: 1.4,
                                  ),
                                ),
                                child: Text(
                                  nivel.simbolo,
                                  style: TextStyle(
                                    fontSize: 8.5,
                                    fontWeight: FontWeight.bold,
                                    color: tokens.sobrePrimario,
                                    height: 1.0,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _construirInteriorParte({
    required TokensIde tokens,
    required bool esPlaca,
    required bool esLed,
    required bool ledOn,
    required double duty,
    required Color colorLed,
    required bool esResistencia,
    required bool esPulsador,
  }) {
    if (definicion.esMarcadorNoSoportado) {
      return Center(
        child: Text(
          'No soportado:\n${parte.tipo}',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 9,
            color: tokens.advertencia,
            fontWeight: FontWeight.w600,
          ),
        ),
      );
    }

    if (esPlaca) {
      final variante = parte.attrs['variante'] ?? 'ESP32-S3';
      return Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: const Color(0xFF9EA7B0),
              borderRadius: BorderRadius.circular(3),
            ),
            child: Text(
              variante,
              style: const TextStyle(
                color: Color(0xFF0F1419),
                fontSize: 10,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            parte.id.toUpperCase(),
            style: const TextStyle(
              color: Color(0xFFE6EDF3),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          const Text(
            '3V3/GND   GPIO2..22',
            style: TextStyle(
              color: Color(0xFF9FB0C0),
              fontSize: 8.5,
            ),
          ),
        ],
      );
    }

    if (esLed) {
      final pct = (duty * 100).round();
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: ledOn
                  ? colorLed.withOpacity(math.max(0.35, duty))
                  : colorLed.withOpacity(0.22),
              border: Border.all(color: tokens.bordeControl, width: 1.2),
            ),
            alignment: Alignment.center,
            child: Text(
              ledOn ? '1' : '0',
              style: TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                color: ledOn ? tokens.sobrePrimario : tokens.textoPrimario,
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            ledOn ? 'ON $pct%' : 'OFF',
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.bold,
              color: ledOn ? tokens.exito : tokens.textoSecundario,
            ),
          ),
        ],
      );
    }

    if (esResistencia) {
      final ohms = parte.attrs['value'] ?? '220';
      return Center(
        child: Text(
          '$ohms Ω',
          style: const TextStyle(
            fontSize: 10,
            fontWeight: FontWeight.bold,
            color: Color(0xFF1B2430),
          ),
        ),
      );
    }

    if (esPulsador) {
      return Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            pulsadorPresionado
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
            size: 18,
            color: pulsadorPresionado ? tokens.senalAlta : tokens.primario,
          ),
          Text(
            pulsadorPresionado ? 'CERRADO (1)' : 'BTN (${parte.id})',
            style: TextStyle(
              fontSize: 8.5,
              fontWeight: FontWeight.w600,
              color: tokens.textoPrimario,
            ),
          ),
        ],
      );
    }

    return Center(
      child: Text(
        parte.id,
        style: TextStyle(fontSize: 10, color: tokens.textoPrimario),
      ),
    );
  }
}

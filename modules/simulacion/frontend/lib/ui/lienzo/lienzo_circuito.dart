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
class WidgetParteCircuito extends StatefulWidget {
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
    this.alAjustarAnalogico,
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
  final void Function(double nuevoValor, bool finalizado)? alAjustarAnalogico;

  @override
  State<WidgetParteCircuito> createState() => _WidgetParteCircuitoState();
}

class _WidgetParteCircuitoState extends State<WidgetParteCircuito> {
  late Listenable _escuchaParte;

  @override
  void initState() {
    super.initState();
    _escuchaParte = _construirEscucha();
  }

  @override
  void didUpdateWidget(covariant WidgetParteCircuito oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.parte.id != widget.parte.id ||
        oldWidget.definicion.tipo != widget.definicion.tipo ||
        oldWidget.estadoSenales != widget.estadoSenales) {
      _escuchaParte = _construirEscucha();
    }
  }

  Listenable _construirEscucha() {
    return Listenable.merge(<Listenable>[
      for (final p in widget.definicion.pines) ...<Listenable>[
        widget.estadoSenales.nivelDe('${widget.parte.id}:${p.nombre}'),
        widget.estadoSenales
            .cicloListenableDe('${widget.parte.id}:${p.nombre}'),
      ],
      if (widget.parte.tipo == 'ide-potentiometer')
        widget.estadoSenales.analogicoDe(
          widget.parte.id,
          inicial: _valorInicialPotenciometro(),
        ),
    ]);
  }

  double _valorInicialPotenciometro() {
    return ((double.tryParse(widget.parte.attrs['posicion'] ?? '50') ?? 50.0) /
            100.0)
        .clamp(0.0, 1.0);
  }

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
    final parte = widget.parte;
    if (parte.tipo == 'ide-led') {
      final encendido = widget.estadoSenales.ledEncendido(parte.id);
      final color = parte.attrs['color'] ?? 'red';
      return 'LED $color (${parte.id}), estado ${encendido ? "encendido (1)" : "apagado (0)"}';
    }
    if (parte.tipo == 'ide-rgb-led') {
      final canales = widget.estadoSenales.canalesLedRgb(
        parte.id,
        catodoComun: (parte.attrs['common'] ?? 'cathode') != 'anode',
      );
      return 'LED RGB (${parte.id}), R:${canales.r ? 1 : 0} G:${canales.g ? 1 : 0} B:${canales.b ? 1 : 0}';
    }
    if (parte.tipo == 'ide-resistor') {
      final ohms = parte.attrs['value'] ?? '220';
      return 'Resistencia ${parte.id} de $ohms ohmios';
    }
    if (parte.tipo == 'ide-pushbutton') {
      return 'Pulsador ${parte.id}, ${widget.pulsadorPresionado ? "presionado" : "liberado"}';
    }
    if (parte.tipo == 'ide-potentiometer') {
      final pct = (widget.estadoSenales.valorAnalogico(
                parte.id,
                defecto: _valorInicialPotenciometro(),
              ) *
              100)
          .round();
      return 'Potenciómetro ${parte.id} al $pct por ciento';
    }
    if (parte.tipo == 'ide-buzzer') {
      final activo = widget.estadoSenales.buzzerEncendido(parte.id);
      return 'Buzzer ${parte.id}, ${activo ? "sonando" : "silencio"}';
    }
    return '${widget.definicion.nombre} (${parte.id})';
  }

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    final parte = widget.parte;
    final definicion = widget.definicion;
    final esLed = parte.tipo == 'ide-led';
    final esLedRgb = parte.tipo == 'ide-rgb-led';
    final esResistencia = parte.tipo == 'ide-resistor';
    final esPulsador = parte.tipo == 'ide-pushbutton';
    final esPotenciometro = parte.tipo == 'ide-potentiometer';
    final esBuzzer = parte.tipo == 'ide-buzzer';
    final esHcSr04 = parte.tipo == 'ide-hc-sr04';
    final esDht22 = parte.tipo == 'ide-dht22';
    final esPlaca = parte.tipo == 'ide-esp32-devkit';

    return RepaintBoundary(
      child: SemanticaParte(
        descripcion: _descripcionSemantica(),
        seleccionada: widget.seleccionada,
        alSeleccionar: widget.alSeleccionarParte,
        hijo: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () {
            widget.alSeleccionarParte();
            if (widget.enSimulacion && esPulsador) {
              widget.alAlternarPulsador();
            } else if (esPotenciometro && widget.alAjustarAnalogico != null) {
              final actual = widget.estadoSenales.valorAnalogico(
                parte.id,
                defecto: _valorInicialPotenciometro(),
              );
              final pasos = <double>[0.0, 0.25, 0.5, 0.75, 1.0];
              final idx = pasos.indexWhere((v) => v > actual + 0.05);
              final siguiente = idx == -1 ? 0.0 : pasos[idx];
              widget.alAjustarAnalogico!(siguiente, true);
            }
          },
          onPanUpdate: (details) {
            if (!widget.enSimulacion) {
              widget.alMoverParte(details.delta.dx, details.delta.dy, false);
            } else if (esPotenciometro && widget.alAjustarAnalogico != null) {
              final actual = widget.estadoSenales.valorAnalogico(
                parte.id,
                defecto: _valorInicialPotenciometro(),
              );
              final delta = details.delta.dx / definicion.ancho;
              widget.alAjustarAnalogico!(
                (actual + delta).clamp(0.0, 1.0),
                false,
              );
            }
          },
          onPanEnd: (_) {
            if (!widget.enSimulacion) {
              widget.alMoverParte(0.0, 0.0, true);
            } else if (esPotenciometro && widget.alAjustarAnalogico != null) {
              final actual = widget.estadoSenales.valorAnalogico(
                parte.id,
                defecto: _valorInicialPotenciometro(),
              );
              widget.alAjustarAnalogico!(actual, true);
            }
          },
          child: SizedBox(
            width: definicion.ancho + 28,
            height: definicion.alto + 28,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Cuerpo de la parte sin mutar el padding/ancho del borde durante animacion o seleccion
                Positioned(
                  left: 0,
                  top: 0,
                  width: definicion.ancho,
                  height: definicion.alto,
                  child: AnimatedBuilder(
                    animation: _escuchaParte,
                    builder: (context, _) {
                      final ledOn =
                          esLed && widget.estadoSenales.ledEncendido(parte.id);
                      final duty = esLed
                          ? widget.estadoSenales.cicloTrabajoDe('${parte.id}:A')
                          : 1.0;
                      final colorLed =
                          _colorLenteLed(parte.attrs['color'] ?? 'red');
                      final radioBorde = BorderRadius.circular(
                        (esLed || esBuzzer) ? 16 : 6,
                      );

                      return Container(
                        decoration: BoxDecoration(
                          color: esPlaca
                              ? const Color(0xFF132A1E)
                              : (esResistencia
                                  ? const Color(0xFFD7B377)
                                  : (esHcSr04
                                      ? const Color(0xFF0E4A7B)
                                      : tokens.superficieElevada)),
                          borderRadius: radioBorde,
                          border: Border.all(
                            color: tokens.bordeControl,
                            width: 1.2,
                          ),
                        ),
                        foregroundDecoration: widget.seleccionada
                            ? BoxDecoration(
                                borderRadius: radioBorde,
                                border: Border.all(
                                  color: tokens.seleccion,
                                  width: tokens.grosorAnilloFoco,
                                ),
                              )
                            : null,
                        padding: const EdgeInsets.all(4),
                        child: _construirInteriorParte(
                          tokens: tokens,
                          esPlaca: esPlaca,
                          esLed: esLed,
                          esLedRgb: esLedRgb,
                          ledOn: ledOn,
                          duty: duty,
                          colorLed: colorLed,
                          esResistencia: esResistencia,
                          esPulsador: esPulsador,
                          esPotenciometro: esPotenciometro,
                          esBuzzer: esBuzzer,
                          esHcSr04: esHcSr04,
                          esDht22: esDht22,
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
                      valueListenable: widget.estadoSenales
                          .nivelDe('${parte.id}:${pin.nombre}'),
                      builder: (context, nivel, _) {
                        final endpoint = '${parte.id}:${pin.nombre}';
                        final esOrigen = widget.pinOrigenCable == endpoint;
                        final colorPin = esOrigen
                            ? tokens.seleccion
                            : _colorParaNivel(tokens, nivel);
                        return Tooltip(
                          message:
                              '$endpoint (${pin.funcion}) — Nivel: ${nivel.etiqueta}',
                          child: InkWell(
                            key: Key('pin_$endpoint'),
                            onTap: () => widget.alTocarPin(endpoint),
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
    required bool esLedRgb,
    required bool ledOn,
    required double duty,
    required Color colorLed,
    required bool esResistencia,
    required bool esPulsador,
    required bool esPotenciometro,
    required bool esBuzzer,
    required bool esHcSr04,
    required bool esDht22,
  }) {
    final parte = widget.parte;
    final definicion = widget.definicion;

    if (definicion.esMarcadorNoSoportado) {
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            'No soportado:\n${parte.tipo}',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 9,
              color: tokens.advertencia,
              fontWeight: FontWeight.w600,
            ),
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
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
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
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFFE6EDF3),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
          const Spacer(),
          const Text(
            '3V3/GND   GPIO2..22',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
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
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 40,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CustomPaint(
                size: const Size(24, 24),
                painter: _PintorLedAnimado(
                  encendido: ledOn,
                  intensidad: duty,
                  colorLente: colorLed,
                  colorBorde: tokens.bordeControl,
                  colorTexto:
                      ledOn ? tokens.sobrePrimario : tokens.textoPrimario,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                ledOn ? 'ON $pct%' : 'OFF',
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.clip,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.bold,
                  color: ledOn ? tokens.exito : tokens.textoSecundario,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (esLedRgb) {
      final catodoComun = (parte.attrs['common'] ?? 'cathode') != 'anode';
      final canales = widget.estadoSenales
          .canalesLedRgb(parte.id, catodoComun: catodoComun);
      final mezcla = Color.fromARGB(
        255,
        canales.r ? 255 : 48,
        canales.g ? 235 : 54,
        canales.b ? 255 : 64,
      );
      final activos = <String>[
        if (canales.r) 'R',
        if (canales.g) 'G',
        if (canales.b) 'B',
      ];
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: const Size(28, 28),
              painter: _PintorLedAnimado(
                encendido: activos.isNotEmpty,
                intensidad: activos.isNotEmpty ? 1.0 : 0.25,
                colorLente: mezcla,
                colorBorde: tokens.bordeControl,
                colorTexto: activos.isNotEmpty
                    ? const Color(0xFF0F1419)
                    : tokens.textoSecundario,
                etiquetaCentro: activos.isEmpty ? '0' : activos.join(),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              activos.isEmpty ? 'RGB OFF' : 'RGB ${activos.join("+")}',
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.bold,
                color:
                    activos.isNotEmpty ? tokens.exito : tokens.textoSecundario,
              ),
            ),
          ],
        ),
      );
    }

    if (esResistencia) {
      final ohms = parte.attrs['value'] ?? '220';
      return Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$ohms Ω',
            maxLines: 1,
            style: const TextStyle(
              fontSize: 10,
              fontWeight: FontWeight.bold,
              color: Color(0xFF1B2430),
            ),
          ),
        ),
      );
    }

    if (esPulsador) {
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 48,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CustomPaint(
                size: const Size(22, 22),
                painter: _PintorPulsadorAnimado(
                  presionado: widget.pulsadorPresionado,
                  colorBase: tokens.bordeControl,
                  colorActivo: tokens.senalAlta,
                  colorReposado: tokens.primario,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                widget.pulsadorPresionado ? '1 · ON' : '0 · BTN',
                maxLines: 1,
                softWrap: false,
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 8.5,
                  fontWeight: FontWeight.w600,
                  color: widget.pulsadorPresionado
                      ? tokens.senalAlta
                      : tokens.textoPrimario,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (esPotenciometro) {
      final pos = widget.estadoSenales.valorAnalogico(
        parte.id,
        defecto: _valorInicialPotenciometro(),
      );
      final pct = (pos * 100).round();
      final volt = (pos * 3.3).toStringAsFixed(1);
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 68,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CustomPaint(
                size: const Size(38, 36),
                painter: _PintorPotenciometro(
                  valorNormalizado: pos,
                  colorPista: tokens.bordeControl,
                  colorArco: tokens.primario,
                  colorPerilla: tokens.superficie,
                  colorAguja: tokens.acento,
                ),
              ),
              Text(
                '$pct% · ${volt}V',
                maxLines: 1,
                softWrap: false,
                style: TemaIde.estiloTabular(
                  fontSize: 8.5,
                  fontWeight: FontWeight.bold,
                  color: tokens.textoPrimario,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (esBuzzer) {
      final sonando = widget.estadoSenales.buzzerEncendido(parte.id);
      final hz = parte.attrs['tono_hz'] ?? '1000';
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: const Size(26, 26),
              painter: _PintorBuzzerAnimado(
                activo: sonando,
                colorFondo: tokens.fondo,
                colorOnda: tokens.advertencia,
                colorBorde: tokens.bordeControl,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              sonando ? '${hz}Hz' : 'MUTE',
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.bold,
                color: sonando ? tokens.advertencia : tokens.textoSecundario,
              ),
            ),
          ],
        ),
      );
    }

    if (esHcSr04) {
      final energizado = widget.estadoSenales.valorActual('${parte.id}:VCC') ==
              NivelSenal.alto &&
          widget.estadoSenales.valorActual('${parte.id}:GND') ==
              NivelSenal.bajo;
      final dist = parte.attrs['distancia_cm'] ?? '50';
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            CustomPaint(
              size: const Size(74, 28),
              painter: _PintorHcSr04(
                energizado: energizado,
                colorOnda: tokens.senalAlta,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'HC-SR04 · $dist cm',
              maxLines: 1,
              softWrap: false,
              style: const TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.bold,
                color: Color(0xFFE6EDF3),
              ),
            ),
          ],
        ),
      );
    }

    if (esDht22) {
      final temp = parte.attrs['temperatura_c'] ?? '24';
      final hum = parte.attrs['humedad_pct'] ?? '55';
      return FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.thermostat, size: 18, color: tokens.primario),
            Text(
              'DHT22',
              maxLines: 1,
              style: TextStyle(
                fontSize: 8.5,
                fontWeight: FontWeight.bold,
                color: tokens.textoPrimario,
              ),
            ),
            Text(
              '$temp°C · $hum%',
              maxLines: 1,
              style: TemaIde.estiloTabular(
                fontSize: 8.5,
                color: tokens.textoSecundario,
              ),
            ),
          ],
        ),
      );
    }

    return Center(
      child: Text(
        parte.id,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: 10, color: tokens.textoPrimario),
      ),
    );
  }
}

class _PintorLedAnimado extends CustomPainter {
  const _PintorLedAnimado({
    required this.encendido,
    required this.intensidad,
    required this.colorLente,
    required this.colorBorde,
    required this.colorTexto,
    this.etiquetaCentro,
  });

  final bool encendido;
  final double intensidad;
  final Color colorLente;
  final Color colorBorde;
  final Color colorTexto;
  final String? etiquetaCentro;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = math.min(size.width, size.height) * 0.38;

    if (encendido) {
      canvas.drawCircle(
        center,
        radius * 1.28,
        Paint()
          ..color = colorLente.withOpacity(0.28 * intensidad.clamp(0.2, 1.0)),
      );
    }

    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = encendido
            ? colorLente.withOpacity(0.45 + 0.55 * intensidad.clamp(0.0, 1.0))
            : colorLente.withOpacity(0.22),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = colorBorde,
    );

    final tp = TextPainter(
      text: TextSpan(
        text: etiquetaCentro ?? (encendido ? '1' : '0'),
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.bold,
          color: colorTexto,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
    tp.dispose();
  }

  @override
  bool shouldRepaint(covariant _PintorLedAnimado oldDelegate) {
    return oldDelegate.encendido != encendido ||
        (oldDelegate.intensidad - intensidad).abs() > 0.01 ||
        oldDelegate.colorLente != colorLente ||
        oldDelegate.etiquetaCentro != etiquetaCentro;
  }
}

class _PintorPulsadorAnimado extends CustomPainter {
  const _PintorPulsadorAnimado({
    required this.presionado,
    required this.colorBase,
    required this.colorActivo,
    required this.colorReposado,
  });

  final bool presionado;
  final Color colorBase;
  final Color colorActivo;
  final Color colorReposado;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final rBase = math.min(size.width, size.height) * 0.44;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCircle(center: center, radius: rBase),
        const Radius.circular(4),
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = colorBase,
    );
    canvas.drawCircle(
      center,
      presionado ? rBase * 0.62 : rBase * 0.72,
      Paint()..color = presionado ? colorActivo : colorReposado,
    );
  }

  @override
  bool shouldRepaint(covariant _PintorPulsadorAnimado oldDelegate) {
    return oldDelegate.presionado != presionado ||
        oldDelegate.colorActivo != colorActivo ||
        oldDelegate.colorReposado != colorReposado;
  }
}

class _PintorPotenciometro extends CustomPainter {
  const _PintorPotenciometro({
    required this.valorNormalizado,
    required this.colorPista,
    required this.colorArco,
    required this.colorPerilla,
    required this.colorAguja,
  });

  final double valorNormalizado;
  final Color colorPista;
  final Color colorArco;
  final Color colorPerilla;
  final Color colorAguja;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final rPista = math.min(size.width, size.height) * 0.42;
    const startAngle = 0.75 * math.pi;
    const totalSweep = 1.5 * math.pi;

    canvas.drawArc(
      Rect.fromCircle(center: center, radius: rPista),
      startAngle,
      totalSweep,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.0
        ..strokeCap = StrokeCap.round
        ..color = colorPista.withOpacity(0.45),
    );
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: rPista),
      startAngle,
      totalSweep * valorNormalizado.clamp(0.0, 1.0),
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3.2
        ..strokeCap = StrokeCap.round
        ..color = colorArco,
    );

    final rPerilla = rPista * 0.68;
    canvas.drawCircle(center, rPerilla, Paint()..color = colorPerilla);
    canvas.drawCircle(
      center,
      rPerilla,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2
        ..color = colorPista,
    );

    final angle = startAngle + totalSweep * valorNormalizado.clamp(0.0, 1.0);
    final tip = Offset(
      center.dx + math.cos(angle) * (rPerilla * 0.85),
      center.dy + math.sin(angle) * (rPerilla * 0.85),
    );
    canvas.drawLine(
      center,
      tip,
      Paint()
        ..strokeWidth = 2.2
        ..strokeCap = StrokeCap.round
        ..color = colorAguja,
    );
  }

  @override
  bool shouldRepaint(covariant _PintorPotenciometro oldDelegate) {
    return (oldDelegate.valorNormalizado - valorNormalizado).abs() > 0.005 ||
        oldDelegate.colorArco != colorArco ||
        oldDelegate.colorAguja != colorAguja;
  }
}

class _PintorBuzzerAnimado extends CustomPainter {
  const _PintorBuzzerAnimado({
    required this.activo,
    required this.colorFondo,
    required this.colorOnda,
    required this.colorBorde,
  });

  final bool activo;
  final Color colorFondo;
  final Color colorOnda;
  final Color colorBorde;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final r = math.min(size.width, size.height) * 0.36;
    canvas.drawCircle(center, r, Paint()..color = colorFondo);
    canvas.drawCircle(
      center,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4
        ..color = activo ? colorOnda : colorBorde,
    );
    canvas.drawCircle(
      center,
      r * 0.25,
      Paint()..color = activo ? colorOnda : colorBorde,
    );
    if (activo) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r * 1.22),
        -0.6,
        1.2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = colorOnda,
      );
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: r * 1.22),
        math.pi - 0.6,
        1.2,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.4
          ..color = colorOnda,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PintorBuzzerAnimado oldDelegate) {
    return oldDelegate.activo != activo || oldDelegate.colorOnda != colorOnda;
  }
}

class _PintorHcSr04 extends CustomPainter {
  const _PintorHcSr04({required this.energizado, required this.colorOnda});

  final bool energizado;
  final Color colorOnda;

  @override
  void paint(Canvas canvas, Size size) {
    final leftEye = Offset(size.width * 0.27, size.height * 0.52);
    final rightEye = Offset(size.width * 0.73, size.height * 0.52);
    final r = math.min(size.width, size.height) * 0.36;
    final metal = Paint()..color = const Color(0xFFB8C2CC);
    final inner = Paint()..color = const Color(0xFF1F2933);
    for (final c in <Offset>[leftEye, rightEye]) {
      canvas.drawCircle(c, r, metal);
      canvas.drawCircle(c, r * 0.65, inner);
    }
    if (energizado) {
      canvas.drawCircle(
        Offset(size.width * 0.5, size.height * 0.24),
        3.0,
        Paint()..color = colorOnda,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _PintorHcSr04 oldDelegate) {
    return oldDelegate.energizado != energizado ||
        oldDelegate.colorOnda != colorOnda;
  }
}

// Archivo: core/frontend/lib/ui/componentes/panel_plotter_serie.dart
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../temas/tema_ide.dart';
import '../temas/tokens_ide.dart';
import '../../nucleo/estado_espacio_trabajo.dart';

/// Muestra individual multicanal para el Plotter Serie.
class MuestraPlotter {
  const MuestraPlotter({
    required this.seq,
    required this.canales,
  });

  final int seq;
  final Map<String, double> canales;
}

/// Visualizador grafico multicanal en tiempo real para datos seriales (Sprint 5).
class PanelPlotterSerie extends StatefulWidget {
  const PanelPlotterSerie({
    super.key,
    required this.apiBase,
    this.muestrasIniciales = const [],
    this.onLogIde,
    this.puertoFisico,
    this.modoSimulacion = false,
    this.espacioTrabajo,
    this.iniciarEnVivo = false,
  });

  final String apiBase;
  final List<MuestraPlotter> muestrasIniciales;
  final void Function(String mensaje)? onLogIde;
  final String? puertoFisico;
  final bool modoSimulacion;
  final EstadoEspacioTrabajoIde? espacioTrabajo;
  final bool iniciarEnVivo;

  @override
  State<PanelPlotterSerie> createState() => _PanelPlotterSerieState();
}

class _PanelPlotterSerieState extends State<PanelPlotterSerie> {
  final TextEditingController _yMinCtrl = TextEditingController(text: '0');
  final TextEditingController _yMaxCtrl = TextEditingController(text: '100');

  late List<MuestraPlotter> _muestras;
  final Set<String> _canalesOcultos = <String>{};
  final List<String> _canalesDetectados = <String>[];
  int _ventanaMuestras = 60;
  bool _escalaAuto = true;
  bool _enVivo = false;
  bool _sincronizando = false;
  bool _intentandoConexionFisica = false;
  int _ultimoSeq = 0;
  int _ultimoSeqSim = 0;
  int _pasoDemo = 0;
  Timer? _timerEnVivo;

  static bool _esPuertoFisicoValido(String? puerto) {
    final limpio = puerto?.trim() ?? '';
    return limpio.isNotEmpty && limpio.toUpperCase() != 'EMU0';
  }

  bool get _hayPlacaFisicaConectada =>
      !widget.modoSimulacion && _esPuertoFisicoValido(widget.puertoFisico);

  bool get _simulacionActiva =>
      widget.espacioTrabajo?.simulacionEnEjecucion ?? false;

  String get _etiquetaFuente {
    if (_hayPlacaFisicaConectada) {
      return 'Placa física (${widget.puertoFisico!.trim()})';
    }
    if (_simulacionActiva ||
        (widget.espacioTrabajo?.muestrasSimulacion.isNotEmpty ?? false)) {
      return 'Modo Simulación';
    }
    return widget.modoSimulacion ? 'Simulación en espera' : 'Sin placa / Demo';
  }

  @override
  void initState() {
    super.initState();
    _muestras = List<MuestraPlotter>.of(widget.muestrasIniciales);
    for (final m in _muestras) {
      if (m.seq > _ultimoSeq) _ultimoSeq = m.seq;
      for (final c in m.canales.keys) {
        if (!_canalesDetectados.contains(c)) {
          _canalesDetectados.add(c);
        }
      }
    }
    widget.espacioTrabajo?.addListener(_alCambiarEspacioTrabajo);
    if (widget.iniciarEnVivo && _muestras.isEmpty) {
      _alternarEnVivo(true);
    } else if (_muestras.isEmpty) {
      if (_hayPlacaFisicaConectada) {
        _sincronizarDesdeBackend();
      } else {
        _sincronizarDesdeSimulacion();
      }
    }
  }

  @override
  void didUpdateWidget(covariant PanelPlotterSerie oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.espacioTrabajo != widget.espacioTrabajo) {
      oldWidget.espacioTrabajo?.removeListener(_alCambiarEspacioTrabajo);
      widget.espacioTrabajo?.addListener(_alCambiarEspacioTrabajo);
    }
    if (oldWidget.puertoFisico != widget.puertoFisico ||
        oldWidget.modoSimulacion != widget.modoSimulacion) {
      if (_hayPlacaFisicaConectada) {
        _sincronizarDesdeBackend();
      } else {
        _sincronizarDesdeSimulacion();
      }
    }
  }

  @override
  void dispose() {
    widget.espacioTrabajo?.removeListener(_alCambiarEspacioTrabajo);
    _timerEnVivo?.cancel();
    _yMinCtrl.dispose();
    _yMaxCtrl.dispose();
    super.dispose();
  }

  void _alCambiarEspacioTrabajo() {
    if (!mounted || _hayPlacaFisicaConectada) return;
    _sincronizarDesdeSimulacion();
  }

  void _alternarEnVivo(bool activo) {
    _timerEnVivo?.cancel();
    setState(() => _enVivo = activo);
    if (activo) {
      _sincronizarFuenteActiva();
      _timerEnVivo = Timer.periodic(const Duration(milliseconds: 400), (_) {
        if (!_enVivo) return;
        _sincronizarFuenteActiva();
      });
    }
  }

  Future<void> _sincronizarFuenteActiva() async {
    if (_hayPlacaFisicaConectada) {
      await _sincronizarDesdeBackend();
    } else {
      _sincronizarDesdeSimulacion();
    }
  }

  void _sincronizarDesdeSimulacion() {
    final simMuestras = widget.espacioTrabajo?.muestrasSimulacion;
    if (simMuestras == null || simMuestras.isEmpty || !mounted) return;
    if (_ultimoSeqSim > simMuestras.last.seq) {
      _ultimoSeqSim = 0;
    }
    final nuevas =
        simMuestras.where((m) => m.seq > _ultimoSeqSim && m.canales.isNotEmpty);
    if (nuevas.isEmpty) return;

    setState(() {
      for (final m in nuevas) {
        _ultimoSeqSim = m.seq;
        for (final c in m.canales.keys) {
          if (!_canalesDetectados.contains(c)) {
            _canalesDetectados.add(c);
          }
        }
        _muestras.add(MuestraPlotter(seq: m.seq, canales: m.canales));
      }
      if (_muestras.length > 500) {
        _muestras.removeRange(0, _muestras.length - 500);
      }
    });
  }

  Future<void> _asegurarConexionFisicaPlotter() async {
    if (!_hayPlacaFisicaConectada || _intentandoConexionFisica) return;
    _intentandoConexionFisica = true;
    try {
      final estadoResp = await http
          .get(Uri.parse('${widget.apiBase}/herramientas/monitor-serie/estado'))
          .timeout(const Duration(seconds: 1));
      if (estadoResp.statusCode != 200) return;
      final est = jsonDecode(estadoResp.body) as Map<String, dynamic>;
      final conectado = est['conectado'] == true;
      final puertoActual = est['puerto']?.toString().trim() ?? '';
      final puertoObjetivo = widget.puertoFisico!.trim();
      if (conectado &&
          puertoActual.toUpperCase() == puertoObjetivo.toUpperCase()) {
        return;
      }
      await http
          .post(
            Uri.parse('${widget.apiBase}/herramientas/monitor-serie/conectar'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'puerto': puertoObjetivo,
              'baudrate': 115200,
              'modo': 'fisico',
            }),
          )
          .timeout(const Duration(seconds: 2));
    } catch (_) {
      // Silencioso si el backend o puerto está ocupado temporalmente (ej. flasheando).
    } finally {
      _intentandoConexionFisica = false;
    }
  }

  Future<void> _sincronizarDesdeBackend() async {
    if (_sincronizando) return;
    _sincronizando = true;
    try {
      if (_hayPlacaFisicaConectada) {
        await _asegurarConexionFisicaPlotter();
      }
      final uri =
          Uri.parse('${widget.apiBase}/herramientas/plotter/muestras').replace(
        queryParameters: {
          'desde_seq': '$_ultimoSeq',
          'ventana': '$_ventanaMuestras',
        },
      );
      final resp = await http.get(uri).timeout(const Duration(seconds: 2));
      if (!mounted || resp.statusCode != 200) return;
      final data = jsonDecode(resp.body) as Map<String, dynamic>;
      final recibidas = (data['muestras'] as List?) ?? const [];
      if (recibidas.isEmpty) return;

      setState(() {
        for (final raw in recibidas) {
          if (raw is Map<String, dynamic>) {
            final seq = (raw['seq'] as num?)?.toInt() ?? (_ultimoSeq + 1);
            final mapaRaw = raw['canales'];
            final mapa = <String, double>{};
            if (mapaRaw is Map) {
              mapaRaw.forEach((k, v) {
                if (v is num) mapa[k.toString()] = v.toDouble();
              });
            }
            if (seq > _ultimoSeq && mapa.isNotEmpty) {
              _ultimoSeq = seq;
              for (final c in mapa.keys) {
                if (!_canalesDetectados.contains(c)) {
                  _canalesDetectados.add(c);
                }
              }
              _muestras.add(MuestraPlotter(seq: seq, canales: mapa));
            }
          }
        }
        if (_muestras.length > 500) {
          _muestras.removeRange(0, _muestras.length - 500);
        }
      });
    } catch (_) {
      // Silencioso si el backend aun no tiene muestras activas.
    } finally {
      _sincronizando = false;
    }
  }

  Future<void> _generarRafagaMuestras() async {
    if (!_hayPlacaFisicaConectada &&
        (widget.espacioTrabajo?.muestrasSimulacion.isNotEmpty ?? false)) {
      _sincronizarDesdeSimulacion();
      return;
    }
    try {
      final estadoResp = await http
          .get(Uri.parse('${widget.apiBase}/herramientas/monitor-serie/estado'))
          .timeout(const Duration(seconds: 1));
      if (estadoResp.statusCode == 200) {
        final est = jsonDecode(estadoResp.body) as Map<String, dynamic>;
        final conectado = est['conectado'] == true;
        final modo = est['modo']?.toString() ?? 'fisico';
        if (conectado && modo == 'emulado') {
          final resp = await http
              .post(
                Uri.parse(
                    '${widget.apiBase}/herramientas/monitor-serie/enviar'),
                headers: {'Content-Type': 'application/json'},
                body:
                    jsonEncode({'datos': 'PLOT', 'agregar_salto_linea': true}),
              )
              .timeout(const Duration(seconds: 2));
          if (resp.statusCode == 200) {
            await _sincronizarDesdeBackend();
            return;
          }
        } else if (conectado) {
          await _sincronizarDesdeBackend();
          if (_muestras.isNotEmpty) return;
        }
      }
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      for (int i = 0; i < 6; i++) {
        _pasoDemo += 1;
        _ultimoSeq += 1;
        final ang = _pasoDemo * 0.4;
        final muestra = <String, double>{
          'temp': double.parse((26.0 + 3.5 * math.sin(ang)).toStringAsFixed(2)),
          'hum': double.parse(
              (58.0 + 7.0 * math.cos(ang * 0.8)).toStringAsFixed(2)),
          'volt': double.parse(
              (3.30 + 0.05 * math.sin(ang * 1.4)).toStringAsFixed(3)),
        };
        for (final c in muestra.keys) {
          if (!_canalesDetectados.contains(c)) {
            _canalesDetectados.add(c);
          }
        }
        _muestras.add(MuestraPlotter(seq: _ultimoSeq, canales: muestra));
      }
      if (_muestras.length > 500) {
        _muestras.removeRange(0, _muestras.length - 500);
      }
    });
    widget.onLogIde?.call('Muestras multicanal añadidas al Plotter Serie.');
  }

  Color _colorCanal(TokensIde tokens, int idx) {
    final paleta = tokens.paletaCanalesPlotter;
    return paleta[idx % paleta.length];
  }

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    final paleta = tokens.paletaCanalesPlotter;
    final ventanaVisible = _muestras.length > _ventanaMuestras
        ? _muestras.sublist(_muestras.length - _ventanaMuestras)
        : _muestras;

    final yMinManual = double.tryParse(_yMinCtrl.text.trim()) ?? 0.0;
    final yMaxManual = double.tryParse(_yMaxCtrl.text.trim()) ?? 100.0;

    return Container(
      color: tokens.fondo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            color: tokens.superficie,
            child: Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(Icons.show_chart, size: 18, color: tokens.primario),
                Text(
                  'Plotter Serie Multicanal',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                    color: tokens.textoPrimario,
                  ),
                ),
                Container(
                  key: const Key('plotter_badge_fuente'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: tokens.fondo,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: (_hayPlacaFisicaConectada || _simulacionActiva)
                          ? tokens.primario
                          : tokens.borde,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _hayPlacaFisicaConectada
                            ? Icons.usb
                            : (_simulacionActiva
                                ? Icons.memory
                                : Icons.sensors_off),
                        size: 13,
                        color: (_hayPlacaFisicaConectada || _simulacionActiva)
                            ? tokens.primario
                            : tokens.textoSecundario,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        _etiquetaFuente,
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: tokens.textoPrimario,
                        ),
                      ),
                    ],
                  ),
                ),
                FilterChip(
                  key: const Key('plotter_chip_en_vivo'),
                  label: const Text('En vivo', style: TextStyle(fontSize: 11)),
                  selected: _enVivo,
                  visualDensity: VisualDensity.compact,
                  onSelected: _alternarEnVivo,
                ),
                FilledButton.tonalIcon(
                  key: const Key('plotter_btn_muestra'),
                  onPressed: _generarRafagaMuestras,
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  icon: const Icon(Icons.bolt, size: 15),
                  label: const Text('Capturar / Demo',
                      style: TextStyle(fontSize: 12)),
                ),
                DropdownButton<int>(
                  key: const Key('plotter_ventana_dropdown'),
                  value: _ventanaMuestras,
                  isDense: true,
                  items: const [30, 60, 120, 240]
                      .map(
                        (n) => DropdownMenuItem<int>(
                          value: n,
                          child: Text('Ventana: $n',
                              style: const TextStyle(fontSize: 12)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _ventanaMuestras = v);
                  },
                ),
                FilterChip(
                  key: const Key('plotter_chip_escala_auto'),
                  label: const Text('Escala Y Auto',
                      style: TextStyle(fontSize: 11)),
                  selected: _escalaAuto,
                  visualDensity: VisualDensity.compact,
                  onSelected: (v) => setState(() => _escalaAuto = v),
                ),
                if (!_escalaAuto) ...[
                  SizedBox(
                    width: 72,
                    height: 30,
                    child: TextField(
                      controller: _yMinCtrl,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 11),
                      decoration: const InputDecoration(
                        labelText: 'Y mín',
                        isDense: true,
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 72,
                    height: 30,
                    child: TextField(
                      controller: _yMaxCtrl,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(fontSize: 11),
                      decoration: const InputDecoration(
                        labelText: 'Y máx',
                        isDense: true,
                        border: OutlineInputBorder(),
                        contentPadding:
                            EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                      ),
                    ),
                  ),
                ],
                IconButton(
                  tooltip: 'Limpiar gráfica',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => setState(() {
                    _muestras.clear();
                    _canalesDetectados.clear();
                    _canalesOcultos.clear();
                  }),
                  icon: const Icon(Icons.delete_outline, size: 18),
                ),
              ],
            ),
          ),
          if (_canalesDetectados.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              color: tokens.superficieElevada,
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  for (int i = 0; i < _canalesDetectados.length; i++)
                    Builder(
                      builder: (context) {
                        final nombre = _canalesDetectados[i];
                        final visible = !_canalesOcultos.contains(nombre);
                        final ultimoValor = ventanaVisible.isNotEmpty
                            ? ventanaVisible.last.canales[nombre]
                            : null;
                        final etiqueta = ultimoValor != null
                            ? '$nombre: ${ultimoValor.toStringAsFixed(2)}'
                            : nombre;
                        return FilterChip(
                          key: Key('plotter_canal_$nombre'),
                          avatar: CircleAvatar(
                            backgroundColor: _colorCanal(tokens, i),
                            radius: 5,
                          ),
                          label: Text(etiqueta,
                              style: TemaIde.estiloTabular(
                                fontSize: 11,
                                color: tokens.textoPrimario,
                              )),
                          selected: visible,
                          visualDensity: VisualDensity.compact,
                          onSelected: (sel) {
                            setState(() {
                              if (sel) {
                                _canalesOcultos.remove(nombre);
                              } else {
                                _canalesOcultos.add(nombre);
                              }
                            });
                          },
                        );
                      },
                    ),
                ],
              ),
            ),
          Divider(height: 1, color: tokens.bordeControl),
          Expanded(
            child: Container(
              margin: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: tokens.lienzo,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: tokens.bordeControl),
              ),
              child: ventanaVisible.isEmpty
                  ? Center(
                      child: Text(
                        'Sin muestras numéricas aún.\nEnvía tramas tipo "temp:25.4,hum:60.1" o pulsa "Capturar / Demo".',
                        textAlign: TextAlign.center,
                        style: TemaIde.estiloTabular(
                          color: tokens.textoSecundario,
                          fontSize: 12,
                        ),
                      ),
                    )
                  : ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: RepaintBoundary(
                        child: CustomPaint(
                          key: const Key('plotter_canvas'),
                          painter: _PlotterMultiCanalPainter(
                            muestras: ventanaVisible,
                            canalesOrdenados:
                                List<String>.of(_canalesDetectados),
                            canalesOcultos: Set<String>.of(_canalesOcultos),
                            paleta: paleta,
                            tokens: tokens,
                            escalaAuto: _escalaAuto,
                            yMinManual: yMinManual,
                            yMaxManual: yMaxManual,
                          ),
                          child: const SizedBox.expand(),
                        ),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlotterMultiCanalPainter extends CustomPainter {
  _PlotterMultiCanalPainter({
    required this.muestras,
    required this.canalesOrdenados,
    required this.canalesOcultos,
    required this.paleta,
    required this.tokens,
    required this.escalaAuto,
    required this.yMinManual,
    required this.yMaxManual,
  });

  final List<MuestraPlotter> muestras;
  final List<String> canalesOrdenados;
  final Set<String> canalesOcultos;
  final List<Color> paleta;
  final TokensIde tokens;
  final bool escalaAuto;
  final double yMinManual;
  final double yMaxManual;

  @override
  void paint(Canvas canvas, Size size) {
    const double padIzq = 48;
    const double padDer = 14;
    const double padArr = 14;
    const double padAba = 22;

    final anchoUtil = math.max(1.0, size.width - padIzq - padDer);
    final altoUtil = math.max(1.0, size.height - padArr - padAba);

    double yMin = yMinManual;
    double yMax = yMaxManual;
    if (escalaAuto) {
      double? minDetectado;
      double? maxDetectado;
      for (final m in muestras) {
        for (final entry in m.canales.entries) {
          if (canalesOcultos.contains(entry.key)) continue;
          minDetectado = minDetectado == null
              ? entry.value
              : math.min(minDetectado, entry.value);
          maxDetectado = maxDetectado == null
              ? entry.value
              : math.max(maxDetectado, entry.value);
        }
      }
      yMin = minDetectado ?? 0.0;
      yMax = maxDetectado ?? 1.0;
      if ((yMax - yMin).abs() < 1e-6) {
        yMin -= 1.0;
        yMax += 1.0;
      } else {
        final margen = (yMax - yMin) * 0.1;
        yMin -= margen;
        yMax += margen;
      }
    } else if (yMax <= yMin) {
      yMax = yMin + 1.0;
    }

    final gridPaint = Paint()
      ..color = tokens.cuadricula
      ..strokeWidth = 1.0;

    const int divisionesY = 4;
    for (int i = 0; i <= divisionesY; i++) {
      final frac = i / divisionesY;
      final y = padArr + altoUtil * (1.0 - frac);
      canvas.drawLine(
          Offset(padIzq, y), Offset(padIzq + anchoUtil, y), gridPaint);

      final valorEtiqueta = yMin + (yMax - yMin) * frac;
      final tp = TextPainter(
        text: TextSpan(
          text: valorEtiqueta.toStringAsFixed(1),
          style: TemaIde.estiloTabular(
            color: tokens.textoSecundario,
            fontSize: 10,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: padIzq - 4);
      tp.paint(canvas, Offset(padIzq - tp.width - 4, y - tp.height / 2));
      tp.dispose();
    }

    final trazoPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..isAntiAlias = true;
    final puntoPaint = Paint()..style = PaintingStyle.fill;

    final total = muestras.length;
    for (int cIdx = 0; cIdx < canalesOrdenados.length; cIdx++) {
      final canal = canalesOrdenados[cIdx];
      if (canalesOcultos.contains(canal)) continue;

      final color = paleta[cIdx % paleta.length];
      trazoPaint.color = color;
      puntoPaint.color = color;

      final path = Path();
      bool iniciado = false;
      Offset? ultimoPunto;

      for (int i = 0; i < total; i++) {
        final valor = muestras[i].canales[canal];
        if (valor == null) continue;
        final x = total <= 1
            ? padIzq + anchoUtil / 2
            : padIzq + (i / (total - 1)) * anchoUtil;
        final normY = ((valor - yMin) / (yMax - yMin)).clamp(0.0, 1.0);
        final y = padArr + altoUtil * (1.0 - normY);
        final pt = Offset(x, y);
        if (!iniciado) {
          path.moveTo(pt.dx, pt.dy);
          iniciado = true;
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
        ultimoPunto = pt;
      }

      if (iniciado) {
        canvas.drawPath(path, trazoPaint);
        if (ultimoPunto != null) {
          canvas.drawCircle(ultimoPunto, 3.2, puntoPaint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _PlotterMultiCanalPainter oldDelegate) {
    final int ultimoSeqNuevo = muestras.isNotEmpty ? muestras.last.seq : 0;
    final int ultimoSeqAnterior =
        oldDelegate.muestras.isNotEmpty ? oldDelegate.muestras.last.seq : 0;
    return oldDelegate.muestras.length != muestras.length ||
        ultimoSeqAnterior != ultimoSeqNuevo ||
        oldDelegate.canalesOcultos.length != canalesOcultos.length ||
        oldDelegate.canalesOrdenados.length != canalesOrdenados.length ||
        oldDelegate.escalaAuto != escalaAuto ||
        oldDelegate.yMinManual != yMinManual ||
        oldDelegate.yMaxManual != yMaxManual ||
        oldDelegate.tokens != tokens;
  }
}

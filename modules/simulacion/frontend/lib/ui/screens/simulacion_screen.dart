// Archivo: modules/simulacion/frontend/lib/ui/screens/simulacion_screen.dart
import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:ide_core/ide_core.dart';

import '../../api_simulacion.dart';
import '../../catalogo/catalogo_partes.dart';
import '../../dominio/analizador_codigo_simulador.dart';
import '../../dominio/comandos/historial_edicion.dart';
import '../../dominio/constructor_redes.dart';
import '../../dominio/diagrama.dart';
import '../../dominio/validacion/reglas_electricas.dart';
import '../../formato/formato_wokwi.dart';
import '../../sesion/estado_senales.dart';
import '../lienzo/lienzo_circuito.dart';

const String kFirmwareCodigoEditor = 'sketch_editor';

enum HerramientaLienzo {
  seleccionar,
  cable,
  mano,
}

enum EstadoEjecucionSimulador {
  sinFirmware,
  listo,
  ejecutando,
  pausado,
  detenido,
}

/// Pantalla principal del Simulador de Circuitos ESP32.
class SimulacionScreen extends StatefulWidget {
  const SimulacionScreen({
    super.key,
    required this.api,
    this.diagramaInicial,
    this.apiBaseUrl = 'http://127.0.0.1:8765/api/v1',
    this.espacioTrabajo,
    this.usarCodigoEditorPorDefecto = false,
  });

  final ApiSimulacion api;
  final Diagrama? diagramaInicial;
  final String apiBaseUrl;
  final EstadoEspacioTrabajoIde? espacioTrabajo;
  final bool usarCodigoEditorPorDefecto;

  @override
  State<SimulacionScreen> createState() => _SimulacionScreenState();
}

class _SimulacionScreenState extends State<SimulacionScreen> {
  static const double kZoomMinimo = 0.5;
  static const double kZoomMaximo = 2.5;
  static const List<String> _coloresCable = <String>[
    'green',
    'red',
    'blue',
    'yellow',
    'orange',
    'purple',
    'black',
    'white',
  ];

  late Diagrama _diagrama;
  final HistorialEdicion _historial = HistorialEdicion();
  final EstadoSenales _estadoSenales = EstadoSenales();
  final TransformationController _vistaCtrl = TransformationController();
  final TextEditingController _buscarParteCtrl = TextEditingController();
  late final EstadoEspacioTrabajoIde _workspace;
  late final TextEditingController _codigoSketchCtrl;
  late PerfilCodigoSimulador _perfilCodigo;

  HerramientaLienzo _herramienta = HerramientaLienzo.seleccionar;
  EstadoEjecucionSimulador _estadoEjecucion = EstadoEjecucionSimulador.listo;
  String? _idParteSeleccionada;
  String? _idCableSeleccionado;
  String? _pinOrigenCable;
  String _colorCableActivo = 'green';
  double _zoom = 1.0;
  final bool _ajustarCuadricula = true;

  bool _mostrarPaleta = true;
  bool _mostrarInspector = true;
  bool _mostrarDockInferior = true;
  bool _mostrarCodigoVivo = false;
  int _tabInspector = 0;
  int _tabDockInferior = 0;

  double _tiempoSimuladoSeg = 0.0;
  final ValueNotifier<double> _tiempoSimuladoNotifier =
      ValueNotifier<double>(0.0);
  Timer? _timerRelojSimulacion;
  int _contadorIdParte = 10;
  int _contadorIdCable = 20;

  // Estado dinamico de pines MCU y pulsadores
  final Map<String, NivelSenal> _pinesMcuActivos = <String, NivelSenal>{
    for (final pin in CatalogoPartes.placaEsp32DevKit.pines)
      if (pin.nombre.startsWith('GPIO')) 'esp:${pin.nombre}': NivelSenal.bajo,
  };
  final Set<String> _pulsadoresPresionados = <String>{};
  final List<String> _registroEventos = <String>[
    'Simulador listo.',
  ];

  double _dragStartLeft = 0.0;
  double _dragStartTop = 0.0;
  bool _arrastrando = false;

  @override
  void initState() {
    super.initState();
    _workspace = widget.espacioTrabajo ?? estadoEspacioTrabajoGlobal;
    _codigoSketchCtrl = TextEditingController(text: _workspace.codigoActual);
    _perfilCodigo = AnalizadorCodigoSimulador.analizar(_workspace.codigoActual);
    _workspace.addListener(_alCambiarCodigoWorkspace);

    if (widget.diagramaInicial != null) {
      _diagrama = widget.diagramaInicial!;
    } else if (widget.usarCodigoEditorPorDefecto) {
      _diagrama = PlantillasCircuito.parpadeoLed().copyWith(
        firmware: kFirmwareCodigoEditor,
      );
    } else {
      _diagrama = PlantillasCircuito.parpadeoLed();
    }
    _estadoEjecucion = _diagrama.firmware.trim().isEmpty
        ? EstadoEjecucionSimulador.sinFirmware
        : EstadoEjecucionSimulador.listo;
    _inicializarAnalogicosDesdeDiagrama();
    _recalcularSenales();
  }

  void _alCambiarCodigoWorkspace() {
    if (!mounted) return;
    final codigo = _workspace.codigoActual;
    if (_codigoSketchCtrl.text != codigo) {
      _codigoSketchCtrl.value = TextEditingValue(
        text: codigo,
        selection: TextSelection.collapsed(offset: codigo.length),
      );
    }
    _perfilCodigo = AnalizadorCodigoSimulador.analizar(codigo);
    if (_diagrama.firmware == kFirmwareCodigoEditor &&
        _estadoEjecucion == EstadoEjecucionSimulador.ejecutando) {
      _aplicarPerfilCodigoAPines(inicializar: true);
      _recalcularSenales();
    }
  }

  void _aplicarPerfilCodigoAPines({bool inicializar = false}) {
    for (final entry in _perfilCodigo.nivelesFijos.entries) {
      final clave = 'esp:GPIO${entry.key}';
      _pinesMcuActivos[clave] = entry.value ? NivelSenal.alto : NivelSenal.bajo;
    }
    for (final pin in _perfilCodigo.pwmPorPin.keys) {
      _pinesMcuActivos['esp:GPIO$pin'] = NivelSenal.alto;
    }
    if (inicializar) {
      if (_perfilCodigo.pinesParpadeo.isNotEmpty) {
        for (final pin in _perfilCodigo.pinesParpadeo) {
          _pinesMcuActivos['esp:GPIO$pin'] = NivelSenal.alto;
        }
      } else if (_perfilCodigo.nivelesFijos.isEmpty &&
          _perfilCodigo.pwmPorPin.isEmpty &&
          !_perfilCodigo.usaCondicionEntrada) {
        _pinesMcuActivos['esp:GPIO2'] = NivelSenal.alto;
      }
    }
  }

  void _inicializarAnalogicosDesdeDiagrama() {
    for (final p in _diagrama.partes) {
      if (p.tipo == 'ide-potentiometer') {
        final pct = double.tryParse(p.attrs['posicion'] ?? '50') ?? 50.0;
        _estadoSenales.fijarValorAnalogico(p.id, (pct / 100.0).clamp(0.0, 1.0));
      }
    }
  }

  @override
  void dispose() {
    _timerRelojSimulacion?.cancel();
    _workspace.actualizarEstadoSimulacion(false, notificar: false);
    _workspace.removeListener(_alCambiarCodigoWorkspace);
    _tiempoSimuladoNotifier.dispose();
    _estadoSenales.dispose();
    _vistaCtrl.dispose();
    _buscarParteCtrl.dispose();
    _codigoSketchCtrl.dispose();
    super.dispose();
  }

  void _registrarLog(String msg) {
    setState(() {
      _registroEventos.add(
        '[t=${_tiempoSimuladoSeg.toStringAsFixed(1)}s] $msg',
      );
      if (_registroEventos.length > 300) {
        _registroEventos.removeAt(0);
      }
    });
  }

  void _aplicarComando(ComandoEdicion cmd, {String? log}) {
    setState(() {
      _diagrama = _historial.ejecutar(cmd, _diagrama);
    });
    _recalcularSenales();
    if (log != null) _registrarLog(log);
  }

  void _deshacer() {
    if (!_historial.puedeDeshacer) return;
    setState(() {
      _diagrama = _historial.deshacer(_diagrama);
    });
    _recalcularSenales();
    _registrarLog('Deshacer.');
  }

  void _rehacer() {
    if (!_historial.puedeRehacer) return;
    setState(() {
      _diagrama = _historial.rehacer(_diagrama);
    });
    _recalcularSenales();
    _registrarLog('Rehacer.');
  }

  void _recalcularSenales() {
    final clavesActivas = <String>{};
    final idsPartesActivas = <String>{};
    for (final p in _diagrama.partes) {
      idsPartesActivas.add(p.id);
      for (final pin in CatalogoPartes.obtener(p.tipo).pines) {
        clavesActivas.add('${p.id}:${pin.nombre}');
      }
    }
    for (final c in _diagrama.cables) {
      clavesActivas.add(c.desde);
      clavesActivas.add(c.hasta);
    }
    _estadoSenales.sincronizarClaves(
      clavesActivas,
      idsPartesActivas: idsPartesActivas,
    );

    final ciclosMcu = <String, double>{};
    if (_estadoEjecucion == EstadoEjecucionSimulador.ejecutando) {
      if (_diagrama.firmware == kFirmwareCodigoEditor) {
        for (final entry in _perfilCodigo.pwmPorPin.entries) {
          ciclosMcu['esp:GPIO${entry.key}'] = entry.value;
        }
        if (_perfilCodigo.usaCondicionEntrada) {
          final activo = _pulsadoresPresionados.isNotEmpty;
          final objetivos = _perfilCodigo.pinesSalida.isNotEmpty
              ? _perfilCodigo.pinesSalida
              : const <int>{2};
          for (final pin in objetivos) {
            _pinesMcuActivos['esp:GPIO$pin'] =
                activo ? NivelSenal.alto : NivelSenal.bajo;
          }
        }
        final pots = _diagrama.partes
            .where((p) => p.tipo == 'ide-potentiometer')
            .toList();
        if (pots.isNotEmpty && _perfilCodigo.usaAdc) {
          final pot = pots.first;
          final defPct = double.tryParse(pot.attrs['posicion'] ?? '50') ?? 50.0;
          final pos =
              _estadoSenales.valorAnalogico(pot.id, defecto: defPct / 100.0);
          final objetivos = _perfilCodigo.pinesSalida.isNotEmpty
              ? _perfilCodigo.pinesSalida
              : const <int>{2, 5};
          for (final pin in objetivos) {
            ciclosMcu['esp:GPIO$pin'] = pos;
            _pinesMcuActivos['esp:GPIO$pin'] =
                pos >= 0.2 ? NivelSenal.alto : NivelSenal.bajo;
          }
        }
      } else {
        final pots = _diagrama.partes
            .where((p) => p.tipo == 'ide-potentiometer')
            .toList();
        if (pots.isNotEmpty) {
          final pot = pots.first;
          final defPct = double.tryParse(pot.attrs['posicion'] ?? '50') ?? 50.0;
          final pos =
              _estadoSenales.valorAnalogico(pot.id, defecto: defPct / 100.0);
          ciclosMcu['esp:GPIO2'] = pos;
          ciclosMcu['esp:GPIO4'] = pos;
          ciclosMcu['esp:GPIO5'] = pos;
          if (_diagrama.firmware == 'adc_pot_esp32s3.bin') {
            _pinesMcuActivos['esp:GPIO2'] =
                pos >= 0.15 ? NivelSenal.alto : NivelSenal.bajo;
            _pinesMcuActivos['esp:GPIO5'] =
                pos >= 0.5 ? NivelSenal.alto : NivelSenal.bajo;
          }
        } else if (_diagrama.firmware == 'pwm_fade_esp32s3.bin') {
          final fase = ((_tiempoSimuladoSeg * 2).round() % 4 + 1) * 0.25;
          ciclosMcu['esp:GPIO2'] = fase;
          ciclosMcu['esp:GPIO4'] = (1.25 - fase).clamp(0.25, 1.0);
        }
      }
    }

    _estadoSenales.propagarDesdeDiagrama(
      diagrama: _diagrama,
      pinesMcuActivos: _pinesMcuActivos,
      pulsadoresPresionados: _pulsadoresPresionados,
      ciclosMcu: ciclosMcu,
    );
  }

  void _iniciarSimulacion() {
    if (_diagrama.firmware.trim().isEmpty) return;
    _timerRelojSimulacion?.cancel();
    _perfilCodigo = AnalizadorCodigoSimulador.analizar(_workspace.codigoActual);
    setState(() {
      _estadoEjecucion = EstadoEjecucionSimulador.ejecutando;
      _pinesMcuActivos.updateAll((_, __) => NivelSenal.bajo);
      if (_diagrama.firmware == kFirmwareCodigoEditor) {
        _aplicarPerfilCodigoAPines(inicializar: true);
      } else {
        _pinesMcuActivos['esp:GPIO2'] = NivelSenal.alto;
        if (_diagrama.firmware == 'pwm_fade_esp32s3.bin') {
          _pinesMcuActivos['esp:GPIO4'] = NivelSenal.alto;
        }
      }
    });
    _recalcularSenales();
    _workspace.actualizarEstadoSimulacion(true);
    _publicarTelemetriaSimulacion();
    _registrarLog('Simulación iniciada.');
    if (_diagrama.firmware == kFirmwareCodigoEditor) {
      for (final msg in _perfilCodigo.mensajesInicio) {
        _registrarLog('Serial: $msg');
        _workspace.registrarLog(msg);
      }
    }

    // Sincronizar sesion en backend de forma no bloqueante
    unawaited(
      widget.api.crearSesion(<String, dynamic>{
        'chip': 'ESP32-S3',
        'motor': 'esp_emulator',
        'nombre': 'Circuito-Activo',
      }),
    );

    final pasoMs = _diagrama.firmware == kFirmwareCodigoEditor
        ? (_perfilCodigo.intervaloMs / _diagrama.velocidad)
            .round()
            .clamp(100, 5000)
        : 500;
    final pasoSeg = pasoMs / 1000.0;

    _timerRelojSimulacion = Timer.periodic(Duration(milliseconds: pasoMs), (_) {
      if (!mounted || _estadoEjecucion != EstadoEjecucionSimulador.ejecutando) {
        return;
      }
      _tiempoSimuladoSeg += pasoSeg * _diagrama.velocidad;
      if (_diagrama.firmware == kFirmwareCodigoEditor) {
        _aplicarPerfilCodigoAPines();
        for (final pin in _perfilCodigo.pinesParpadeo) {
          final ep = 'esp:GPIO$pin';
          final actual = _pinesMcuActivos[ep] ?? NivelSenal.bajo;
          _pinesMcuActivos[ep] =
              actual == NivelSenal.alto ? NivelSenal.bajo : NivelSenal.alto;
        }
        for (final msg in _perfilCodigo.mensajesCiclo) {
          _registrarLog('Serial: $msg');
        }
      } else if (_diagrama.firmware == 'pwm_fade_esp32s3.bin' ||
          _diagrama.firmware == 'adc_pot_esp32s3.bin') {
        if (_diagrama.firmware == 'pwm_fade_esp32s3.bin') {
          _pinesMcuActivos['esp:GPIO2'] = NivelSenal.alto;
          _pinesMcuActivos['esp:GPIO4'] = NivelSenal.alto;
        }
      } else {
        final actual = _pinesMcuActivos['esp:GPIO2'] ?? NivelSenal.bajo;
        _pinesMcuActivos['esp:GPIO2'] =
            actual == NivelSenal.alto ? NivelSenal.bajo : NivelSenal.alto;
      }
      _tiempoSimuladoNotifier.value = _tiempoSimuladoSeg;
      _recalcularSenales();
      _publicarTelemetriaSimulacion();
    });
  }

  void _publicarTelemetriaSimulacion() {
    final canales = <String, double>{};
    final gpio2 =
        _estadoSenales.valorActual('esp:GPIO2') == NivelSenal.alto ? 1.0 : 0.0;
    canales['gpio2'] = double.parse(
      (gpio2 * _estadoSenales.cicloTrabajoDe('esp:GPIO2')).toStringAsFixed(2),
    );
    if (_diagrama.firmware == kFirmwareCodigoEditor) {
      for (final pin in _perfilCodigo.pinesSalida) {
        final ep = 'esp:GPIO$pin';
        final activo =
            _estadoSenales.valorActual(ep) == NivelSenal.alto ? 1.0 : 0.0;
        canales['gpio$pin'] = double.parse(
          (activo * _estadoSenales.cicloTrabajoDe(ep)).toStringAsFixed(2),
        );
      }
      for (final linea in _perfilCodigo.mensajesCiclo) {
        for (final m in RegExp(r'\b([A-Za-z_]\w*)\s*[:=]\s*(-?\d+(?:\.\d+)?)')
            .allMatches(linea)) {
          final v = double.tryParse(m.group(2)!);
          if (v != null && v.isFinite) canales[m.group(1)!] = v;
        }
      }
    }
    for (final parte in _diagrama.partes) {
      if (parte.tipo == 'ide-potentiometer') {
        final defPct = double.tryParse(parte.attrs['posicion'] ?? '50') ?? 50.0;
        final pos =
            _estadoSenales.valorAnalogico(parte.id, defecto: defPct / 100.0);
        canales['pot_v'] = double.parse((pos * 3.3).toStringAsFixed(2));
      } else if (parte.tipo == 'ide-dht22') {
        canales['temp'] = double.parse(
          (25.0 + 2.5 * math.sin(_tiempoSimuladoSeg * 0.8)).toStringAsFixed(2),
        );
        canales['hum'] = double.parse(
          (55.0 + 5.0 * math.cos(_tiempoSimuladoSeg * 0.6)).toStringAsFixed(2),
        );
      } else if (parte.tipo == 'ide-hc-sr04') {
        canales['dist_cm'] = double.parse(
          (40.0 + 25.0 * math.sin(_tiempoSimuladoSeg * 1.1))
              .abs()
              .toStringAsFixed(1),
        );
      }
    }
    _workspace.publicarMuestraSimulacion(canales);
  }

  void _pausarSimulacion() {
    _timerRelojSimulacion?.cancel();
    _workspace.actualizarEstadoSimulacion(false);
    setState(() => _estadoEjecucion = EstadoEjecucionSimulador.pausado);
    _registrarLog('Simulación en pausa.');
  }

  void _detenerSimulacion() {
    _timerRelojSimulacion?.cancel();
    _workspace.actualizarEstadoSimulacion(false);
    setState(() {
      _estadoEjecucion = _diagrama.firmware.trim().isEmpty
          ? EstadoEjecucionSimulador.sinFirmware
          : EstadoEjecucionSimulador.detenido;
      _tiempoSimuladoSeg = 0.0;
      _tiempoSimuladoNotifier.value = 0.0;
      _pinesMcuActivos.updateAll((_, __) => NivelSenal.bajo);
      _pulsadoresPresionados.clear();
    });
    _estadoSenales.reiniciarTodo();
    _registrarLog('Simulación detenida.');
  }

  void _reiniciarSimulacion() {
    _detenerSimulacion();
    _iniciarSimulacion();
  }

  void _cargarPlantilla(Diagrama plantilla, String nombre) {
    _detenerSimulacion();
    _historial.limpiar();
    setState(() {
      _diagrama = plantilla;
      _idParteSeleccionada = null;
      _idCableSeleccionado = null;
      _pinOrigenCable = null;
      _estadoEjecucion = plantilla.firmware.trim().isEmpty
          ? EstadoEjecucionSimulador.sinFirmware
          : EstadoEjecucionSimulador.listo;
    });
    _inicializarAnalogicosDesdeDiagrama();
    _recalcularSenales();
    _registrarLog('Plantilla cargada: $nombre.');
  }

  void _agregarParteDesdeCatalogo(DefinicionParte def) {
    _contadorIdParte++;
    final prefijo = def.tipo.replaceFirst('ide-', '').split('-').first;
    final nuevoId = '$prefijo$_contadorIdParte';
    final attrsIniciales = <String, String>{
      for (final a in def.atributos) a.clave: a.valorPredeterminado,
    };
    if (def.tipo == 'ide-potentiometer') {
      final pct = double.tryParse(attrsIniciales['posicion'] ?? '50') ?? 50.0;
      _estadoSenales.fijarValorAnalogico(
          nuevoId, (pct / 100.0).clamp(0.0, 1.0));
    }
    final offset = (_diagrama.partes.length % 5) * 28.8;
    final nuevaParte = Parte(
      id: nuevoId,
      tipo: def.tipo,
      left: ajustarACuadricula(144.0 + offset),
      top: ajustarACuadricula(67.2 + offset),
      attrs: attrsIniciales,
    );
    _aplicarComando(
      ComandoAgregarParte(nuevaParte),
      log: 'Parte agregada: ${def.nombre} ($nuevoId).',
    );
    setState(() => _idParteSeleccionada = nuevoId);
  }

  void _rotarSeleccionada() {
    final id = _idParteSeleccionada;
    if (id == null) return;
    final parte = _diagrama.buscarParte(id);
    if (parte == null) return;
    final nuevoGiro = (parte.rotate + 90) % 360;
    _aplicarComando(
      ComandoRotarParte(
        idParte: id,
        rotacionAnterior: parte.rotate,
        rotacionNueva: nuevoGiro,
      ),
      log: 'Parte $id rotada a $nuevoGiro°.',
    );
  }

  void _eliminarSeleccion() {
    final idParte = _idParteSeleccionada;
    if (idParte != null) {
      final parte = _diagrama.buscarParte(idParte);
      if (parte != null) {
        final cablesAsociados =
            _diagrama.cables.where((c) => c.conectaParte(idParte)).toList();
        _aplicarComando(
          ComandoEliminarParte(
            parteEliminada: parte,
            cablesEliminados: cablesAsociados,
          ),
          log:
              'Parte $idParte eliminada (${cablesAsociados.length} cable(s) retirados).',
        );
        setState(() => _idParteSeleccionada = null);
        return;
      }
    }
    final idCable = _idCableSeleccionado;
    if (idCable != null) {
      final cable = _diagrama.buscarCable(idCable);
      if (cable != null) {
        _aplicarComando(
          ComandoEliminarCable(cable),
          log: 'Cable $idCable (${cable.desde} -> ${cable.hasta}) eliminado.',
        );
        setState(() => _idCableSeleccionado = null);
      }
    }
  }

  void _manejarToquePin(String endpoint) {
    if (_pinOrigenCable == null) {
      setState(() {
        _pinOrigenCable = endpoint;
        _herramienta = HerramientaLienzo.cable;
      });
      _registrarLog('Origen de cable seleccionado: $endpoint.');
      return;
    }
    if (_pinOrigenCable == endpoint) {
      setState(() => _pinOrigenCable = null);
      return;
    }
    _contadorIdCable++;
    final nuevoCable = Cable(
      id: 'w$_contadorIdCable',
      desde: _pinOrigenCable!,
      hasta: endpoint,
      color: _colorCableActivo,
    );
    final origen = _pinOrigenCable!;
    setState(() => _pinOrigenCable = null);
    _aplicarComando(
      ComandoConectarCable(nuevoCable),
      log: 'Cable conectado: $origen -> $endpoint ($_colorCableActivo).',
    );
  }

  void _ajustarZoom(double nuevoZoom) {
    final z = nuevoZoom.clamp(kZoomMinimo, kZoomMaximo).toDouble();
    setState(() {
      _zoom = z;
      _vistaCtrl.value = Matrix4.identity()..scale(z);
    });
  }

  Future<void> _mostrarDialogoWokwiJson() async {
    final jsonInicial =
        FormatoDiagramaWokwi.aJsonString(_diagrama, usarTiposWokwi: true);
    final ctrl = TextEditingController(text: jsonInicial);
    String? errorImportacion;

    try {
      await showDialog<void>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setModalState) => AlertDialog(
            title: const Text('Proyecto diagram.json (Compatible con Wokwi)'),
            content: SizedBox(
              width: 560,
              height: 340,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Puedes copiar este diagram.json para Wokwi o pegar un proyecto externo para importarlo:',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: TextField(
                      controller: ctrl,
                      maxLines: null,
                      expands: true,
                      style: TemaIde.estiloTabular(fontSize: 12),
                      decoration: const InputDecoration(
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  if (errorImportacion != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      errorImportacion!,
                      style: TextStyle(
                        color: TokensIde.of(ctx).error,
                        fontSize: 12,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: ctrl.text));
                  Navigator.of(ctx).pop();
                },
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('Copiar JSON'),
              ),
              FilledButton.icon(
                onPressed: () {
                  try {
                    final importado =
                        FormatoDiagramaWokwi.desdeJsonString(ctrl.text);
                    Navigator.of(ctx).pop();
                    _cargarPlantilla(importado, 'diagram.json importado');
                  } catch (e) {
                    setModalState(() {
                      errorImportacion =
                          'JSON inválido: verifique la estructura de parts y connections ($e)';
                    });
                  }
                },
                icon: const Icon(Icons.file_upload, size: 16),
                label: const Text('Importar Circuito'),
              ),
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Cerrar'),
              ),
            ],
          ),
        ),
      );
    } finally {
      ctrl.dispose();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    final diagnosticos = ValidadorElectrico.evaluar(_diagrama);
    final redes = ConstructorRedes.desdeDiagrama(_diagrama);
    final enEjecucion = _estadoEjecucion == EstadoEjecucionSimulador.ejecutando;
    final sinFirmware = _diagrama.firmware.trim().isEmpty;

    final Set<String> redSeleccionada = <String>{};
    if (_idParteSeleccionada != null) {
      for (final red in redes) {
        if (red.any((ep) => ep.startsWith('$_idParteSeleccionada:'))) {
          redSeleccionada.addAll(red);
        }
      }
    }
    final Set<String> pinesCorto = <String>{
      for (final d in diagnosticos)
        if (d.codigo == 'CORTOCIRCUITO_VCC_GND') ...d.pinesImplicados,
    };

    return Focus(
      autofocus: false,
      onKeyEvent: (_, event) {
        if (event is! KeyDownEvent) return KeyEventResult.ignored;
        final key = event.logicalKey;
        if (key == LogicalKeyboardKey.keyV) {
          setState(() => _herramienta = HerramientaLienzo.seleccionar);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.keyW) {
          setState(() => _herramienta = HerramientaLienzo.cable);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.keyH) {
          setState(() => _herramienta = HerramientaLienzo.mano);
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.keyR && !enEjecucion) {
          _rotarSeleccionada();
          return KeyEventResult.handled;
        }
        if ((key == LogicalKeyboardKey.delete ||
                key == LogicalKeyboardKey.backspace) &&
            !enEjecucion) {
          _eliminarSeleccion();
          return KeyEventResult.handled;
        }
        if (key == LogicalKeyboardKey.escape) {
          setState(() {
            _pinOrigenCable = null;
            _idParteSeleccionada = null;
            _idCableSeleccionado = null;
          });
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: Container(
        color: tokens.fondo,
        child: LayoutBuilder(
          builder: (context, outerConstraints) {
            final double altoDock = math.min(
              225.0,
              math.max(96.0, outerConstraints.maxHeight * 0.28),
            );
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _construirBarraControlSuperior(
                  tokens: tokens,
                  enEjecucion: enEjecucion,
                  sinFirmware: sinFirmware,
                  totalDiagnosticos: diagnosticos.length,
                ),
                Divider(height: 1, color: tokens.bordeControl.withOpacity(0.4)),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final mostrarInspectorFijo =
                          _mostrarInspector && constraints.maxWidth >= 900;
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_mostrarPaleta)
                            SizedBox(
                              width: 210,
                              child: _construirPaletaPartes(tokens),
                            ),
                          if (_mostrarPaleta)
                            VerticalDivider(
                              width: 1,
                              color: tokens.bordeControl.withOpacity(0.4),
                            ),
                          Expanded(
                            child: _construirAreaLienzo(
                              tokens: tokens,
                              enEjecucion: enEjecucion,
                              redSeleccionada: redSeleccionada,
                              pinesCorto: pinesCorto,
                            ),
                          ),
                          if (_mostrarCodigoVivo && constraints.maxWidth >= 680)
                            SizedBox(
                              width: 260,
                              child: _construirPanelCodigoVivo(
                                tokens,
                                enEjecucion: enEjecucion,
                              ),
                            ),
                          if (_mostrarCodigoVivo && constraints.maxWidth >= 680)
                            VerticalDivider(
                              width: 1,
                              color: tokens.bordeControl.withOpacity(0.4),
                            ),
                          if (mostrarInspectorFijo)
                            VerticalDivider(
                              width: 1,
                              color: tokens.bordeControl.withOpacity(0.4),
                            ),
                          if (mostrarInspectorFijo)
                            SizedBox(
                              width: 270,
                              child: _construirPanelInspector(
                                tokens: tokens,
                                diagnosticos: diagnosticos,
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
                if (_mostrarDockInferior &&
                    outerConstraints.maxHeight >= 220) ...[
                  Divider(
                    height: 1,
                    color: tokens.bordeControl.withOpacity(0.4),
                  ),
                  SizedBox(
                    height: altoDock,
                    child: _construirDockInferior(
                      tokens: tokens,
                      diagnosticos: diagnosticos,
                    ),
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _construirBarraControlSuperior({
    required TokensIde tokens,
    required bool enEjecucion,
    required bool sinFirmware,
    required int totalDiagnosticos,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      color: tokens.superficie,
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Wrap(
          spacing: 8,
          runSpacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Tooltip(
              message: sinFirmware
                  ? 'Falta firmware: compile en Sketch o elija un archivo'
                  : 'Iniciar simulación (F5)',
              child: FilledButton.icon(
                key: const Key('sim_btn_iniciar'),
                onPressed:
                    (sinFirmware || enEjecucion) ? null : _iniciarSimulacion,
                style: FilledButton.styleFrom(
                  backgroundColor: tokens.exito,
                  foregroundColor: tokens.sobrePrimario,
                  visualDensity: VisualDensity.compact,
                ),
                icon: const Icon(Icons.play_arrow, size: 16),
                label: const Text('Iniciar', style: TextStyle(fontSize: 12)),
              ),
            ),
            OutlinedButton.icon(
              key: const Key('sim_btn_pausa'),
              onPressed: enEjecucion ? _pausarSimulacion : null,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.pause, size: 15),
              label: const Text('Pausa', style: TextStyle(fontSize: 12)),
            ),
            OutlinedButton.icon(
              key: const Key('sim_btn_detener'),
              onPressed:
                  (_estadoEjecucion == EstadoEjecucionSimulador.ejecutando ||
                          _estadoEjecucion == EstadoEjecucionSimulador.pausado)
                      ? _detenerSimulacion
                      : null,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.stop, size: 15),
              label: const Text('Detener', style: TextStyle(fontSize: 12)),
            ),
            IconButton(
              tooltip: 'Reiniciar simulación (Ctrl+F5)',
              visualDensity: VisualDensity.compact,
              onPressed: sinFirmware ? null : _reiniciarSimulacion,
              icon: const Icon(Icons.restart_alt, size: 18),
            ),
            DropdownButton<String>(
              key: const Key('sim_dropdown_firmware'),
              value: <String>[
                kFirmwareCodigoEditor,
                'blink_esp32s3.bin',
                'button_led_esp32s3.bin',
                'pwm_fade_esp32s3.bin',
                'adc_pot_esp32s3.bin',
                '',
              ].contains(_diagrama.firmware)
                  ? _diagrama.firmware
                  : kFirmwareCodigoEditor,
              isDense: true,
              dropdownColor: tokens.superficieElevada,
              style: TextStyle(color: tokens.textoPrimario, fontSize: 12),
              items: const [
                DropdownMenuItem(
                  value: kFirmwareCodigoEditor,
                  child: Text('Firmware: Código del Sketch'),
                ),
                DropdownMenuItem(
                  value: 'blink_esp32s3.bin',
                  child: Text('Firmware: blink_esp32s3.bin'),
                ),
                DropdownMenuItem(
                  value: 'button_led_esp32s3.bin',
                  child: Text('Firmware: button_led_esp32s3.bin'),
                ),
                DropdownMenuItem(
                  value: 'pwm_fade_esp32s3.bin',
                  child: Text('Firmware: pwm_fade_esp32s3.bin'),
                ),
                DropdownMenuItem(
                  value: 'adc_pot_esp32s3.bin',
                  child: Text('Firmware: adc_pot_esp32s3.bin'),
                ),
                DropdownMenuItem(
                  value: '',
                  child: Text('Firmware: (Sin firmware)'),
                ),
              ],
              onChanged: (val) {
                if (val == null) return;
                setState(() {
                  _diagrama = _diagrama.copyWith(firmware: val);
                  if (val.isEmpty) {
                    _detenerSimulacion();
                    _estadoEjecucion = EstadoEjecucionSimulador.sinFirmware;
                  } else if (_estadoEjecucion ==
                      EstadoEjecucionSimulador.sinFirmware) {
                    _estadoEjecucion = EstadoEjecucionSimulador.listo;
                  }
                });
              },
            ),
            PopupMenuButton<String>(
              key: const Key('sim_menu_plantillas'),
              tooltip: 'Cargar plantilla de circuito',
              onSelected: (opcion) {
                if (opcion == 'blink') {
                  _cargarPlantilla(
                    PlantillasCircuito.parpadeoLed(),
                    'Parpadeo de LED',
                  );
                } else if (opcion == 'boton') {
                  _cargarPlantilla(
                    PlantillasCircuito.botonYLed(),
                    'Botón y LED',
                  );
                } else if (opcion == 'pwm') {
                  _cargarPlantilla(
                    PlantillasCircuito.salidaPwm(),
                    'Salida PWM',
                  );
                } else if (opcion == 'adc_pot') {
                  _cargarPlantilla(
                    PlantillasCircuito.potenciometroYLed(),
                    'Potenciómetro ADC + LED + Buzzer',
                  );
                } else if (opcion == 'vacio') {
                  _cargarPlantilla(
                    const Diagrama(partes: <Parte>[], cables: <Cable>[]),
                    'Circuito vacío',
                  );
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'blink',
                  child: Text('Plantilla: Parpadeo de LED'),
                ),
                PopupMenuItem(
                  value: 'boton',
                  child: Text('Plantilla: Botón y LED'),
                ),
                PopupMenuItem(
                  value: 'pwm',
                  child: Text('Plantilla: Salida PWM'),
                ),
                PopupMenuItem(
                  value: 'adc_pot',
                  child: Text('Plantilla: Potenciómetro ADC + LED + Buzzer'),
                ),
                PopupMenuDivider(),
                PopupMenuItem(
                  value: 'vacio',
                  child: Text('Circuito vacío'),
                ),
              ],
              child: Chip(
                avatar: Icon(Icons.schema, size: 15, color: tokens.primario),
                label: const Text('Plantillas', style: TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
              ),
            ),
            OutlinedButton.icon(
              key: const Key('sim_btn_codigo_vivo'),
              onPressed: () =>
                  setState(() => _mostrarCodigoVivo = !_mostrarCodigoVivo),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                side: BorderSide(
                  color: _mostrarCodigoVivo
                      ? tokens.primario
                      : tokens.bordeControl,
                ),
              ),
              icon: Icon(
                Icons.edit_note,
                size: 16,
                color: _mostrarCodigoVivo
                    ? tokens.primario
                    : tokens.textoSecundario,
              ),
              label: const Text('Código', style: TextStyle(fontSize: 12)),
            ),
            OutlinedButton.icon(
              key: const Key('sim_btn_wokwi_json'),
              onPressed: _mostrarDialogoWokwiJson,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.code, size: 15),
              label: const Text('diagram.json', style: TextStyle(fontSize: 12)),
            ),
            Semantics(
              liveRegion: true,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: enEjecucion
                      ? tokens.exito.withOpacity(0.18)
                      : (sinFirmware
                          ? tokens.advertencia.withOpacity(0.18)
                          : tokens.superficieElevada),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: enEjecucion
                        ? tokens.exito
                        : (sinFirmware
                            ? tokens.advertencia
                            : tokens.bordeControl),
                  ),
                ),
                child: ValueListenableBuilder<double>(
                  valueListenable: _tiempoSimuladoNotifier,
                  builder: (context, tiempoSeg, _) {
                    return Text(
                      enEjecucion
                          ? 'SIMULANDO · t=${tiempoSeg.toStringAsFixed(1)}s'
                          : (sinFirmware
                              ? 'Falta firmware: compile en Sketch o elija un archivo'
                              : 'MODO EDICIÓN · ${_diagrama.partes.length} partes, ${_diagrama.cables.length} cables'),
                      style: TemaIde.estiloTabular(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: enEjecucion
                            ? tokens.exito
                            : (sinFirmware
                                ? tokens.advertencia
                                : tokens.textoPrimario),
                      ),
                    );
                  },
                ),
              ),
            ),
            IconButton(
              tooltip: _mostrarPaleta ? 'Ocultar Partes' : 'Mostrar Partes',
              visualDensity: VisualDensity.compact,
              onPressed: () => setState(() => _mostrarPaleta = !_mostrarPaleta),
              icon: Icon(
                Icons.view_sidebar_outlined,
                size: 18,
                color:
                    _mostrarPaleta ? tokens.primario : tokens.textoSecundario,
              ),
            ),
            IconButton(
              tooltip:
                  _mostrarInspector ? 'Ocultar Inspector' : 'Mostrar Inspector',
              visualDensity: VisualDensity.compact,
              onPressed: () =>
                  setState(() => _mostrarInspector = !_mostrarInspector),
              icon: Icon(
                Icons.tune,
                size: 18,
                color: _mostrarInspector
                    ? tokens.primario
                    : tokens.textoSecundario,
              ),
            ),
            IconButton(
              tooltip: _mostrarDockInferior
                  ? 'Ocultar Dock Inferior'
                  : 'Mostrar Dock Inferior',
              visualDensity: VisualDensity.compact,
              onPressed: () =>
                  setState(() => _mostrarDockInferior = !_mostrarDockInferior),
              icon: Icon(
                Icons.dock_outlined,
                size: 18,
                color: _mostrarDockInferior
                    ? tokens.primario
                    : tokens.textoSecundario,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirPaletaPartes(TokensIde tokens) {
    final filtro = _buscarParteCtrl.text.trim().toLowerCase();
    final partesCatalogo = CatalogoPartes.todas.where((p) {
      if (filtro.isEmpty) return true;
      return p.nombre.toLowerCase().contains(filtro) ||
          p.tipo.toLowerCase().contains(filtro);
    }).toList();

    return Container(
      color: tokens.superficie,
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'PARTES (CORTE A)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: tokens.textoSecundario,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            height: 32,
            child: TextField(
              key: const Key('sim_buscar_parte_input'),
              controller: _buscarParteCtrl,
              onChanged: (_) => setState(() {}),
              style: TextStyle(fontSize: 12, color: tokens.textoPrimario),
              decoration: const InputDecoration(
                hintText: 'Buscar parte...',
                prefixIcon: Icon(Icons.search, size: 15),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ListView(
              children: [
                for (final def in partesCatalogo)
                  Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      key: Key('paleta_agregar_${def.tipo}'),
                      dense: true,
                      visualDensity: VisualDensity.compact,
                      leading: Icon(
                        def.tipo.contains('esp32')
                            ? Icons.developer_board
                            : (def.tipo.contains('rgb-led')
                                ? Icons.palette_outlined
                                : (def.tipo.contains('led')
                                    ? Icons.lightbulb_outline
                                    : (def.tipo.contains('resistor')
                                        ? Icons.linear_scale
                                        : (def.tipo.contains('potentiometer')
                                            ? Icons.tune
                                            : (def.tipo.contains('buzzer')
                                                ? Icons.volume_up_outlined
                                                : (def.tipo.contains('hc-sr04')
                                                    ? Icons.sensors
                                                    : (def.tipo
                                                            .contains('dht22')
                                                        ? Icons.thermostat
                                                        : Icons
                                                            .touch_app))))))),
                        color: tokens.primario,
                        size: 18,
                      ),
                      title: Text(
                        def.nombre,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: tokens.textoPrimario,
                        ),
                      ),
                      subtitle: Text(
                        '${def.pines.length} pines',
                        style: TextStyle(
                          fontSize: 11,
                          color: tokens.textoSecundario,
                        ),
                      ),
                      trailing: Icon(
                        Icons.add_circle_outline,
                        size: 17,
                        color: tokens.secundario,
                      ),
                      onTap: () => _agregarParteDesdeCatalogo(def),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirAreaLienzo({
    required TokensIde tokens,
    required bool enEjecucion,
    required Set<String> redSeleccionada,
    required Set<String> pinesCorto,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Barra de herramientas del lienzo
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          color: tokens.superficieElevada,
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Wrap(
              spacing: 6,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                ChoiceChip(
                  label: const Text('Seleccionar (V)',
                      style: TextStyle(fontSize: 11)),
                  selected: _herramienta == HerramientaLienzo.seleccionar,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => setState(
                    () => _herramienta = HerramientaLienzo.seleccionar,
                  ),
                ),
                ChoiceChip(
                  label:
                      const Text('Cable (W)', style: TextStyle(fontSize: 11)),
                  selected: _herramienta == HerramientaLienzo.cable,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) =>
                      setState(() => _herramienta = HerramientaLienzo.cable),
                ),
                ChoiceChip(
                  label: const Text('Mano (H)', style: TextStyle(fontSize: 11)),
                  selected: _herramienta == HerramientaLienzo.mano,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) =>
                      setState(() => _herramienta = HerramientaLienzo.mano),
                ),
                IconButton(
                  key: const Key('sim_btn_deshacer'),
                  tooltip: 'Deshacer (Ctrl+Z)',
                  visualDensity: VisualDensity.compact,
                  onPressed: _historial.puedeDeshacer ? _deshacer : null,
                  icon: const Icon(Icons.undo, size: 17),
                ),
                IconButton(
                  key: const Key('sim_btn_rehacer'),
                  tooltip: 'Rehacer (Ctrl+Y)',
                  visualDensity: VisualDensity.compact,
                  onPressed: _historial.puedeRehacer ? _rehacer : null,
                  icon: const Icon(Icons.redo, size: 17),
                ),
                IconButton(
                  key: const Key('sim_btn_rotar'),
                  tooltip: 'Rotar 90° (R)',
                  visualDensity: VisualDensity.compact,
                  onPressed: (!enEjecucion && _idParteSeleccionada != null)
                      ? _rotarSeleccionada
                      : null,
                  icon: const Icon(Icons.rotate_right, size: 17),
                ),
                IconButton(
                  key: const Key('sim_btn_eliminar'),
                  tooltip: 'Eliminar selección (Supr)',
                  visualDensity: VisualDensity.compact,
                  onPressed: (!enEjecucion &&
                          (_idParteSeleccionada != null ||
                              _idCableSeleccionado != null))
                      ? _eliminarSeleccion
                      : null,
                  icon:
                      Icon(Icons.delete_outline, size: 17, color: tokens.error),
                ),
                DropdownButton<String>(
                  value: _colorCableActivo,
                  isDense: true,
                  dropdownColor: tokens.superficieElevada,
                  items: _coloresCable
                      .map(
                        (c) => DropdownMenuItem<String>(
                          value: c,
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 10,
                                height: 10,
                                decoration: BoxDecoration(
                                  color: tokens.colorCable(c),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Text(
                                'Cable: $c',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: tokens.textoPrimario,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setState(() => _colorCableActivo = v);
                  },
                ),
                IconButton(
                  tooltip: 'Alejar (-)',
                  visualDensity: VisualDensity.compact,
                  onPressed: _zoom > kZoomMinimo + 0.01
                      ? () => _ajustarZoom(_zoom - 0.2)
                      : null,
                  icon: const Icon(Icons.zoom_out, size: 17),
                ),
                Text(
                  '${(_zoom * 100).round()}%',
                  style: TemaIde.estiloTabular(
                    fontSize: 11,
                    color: tokens.textoPrimario,
                  ),
                ),
                IconButton(
                  tooltip: 'Acercar (+)',
                  visualDensity: VisualDensity.compact,
                  onPressed: _zoom < kZoomMaximo - 0.01
                      ? () => _ajustarZoom(_zoom + 0.2)
                      : null,
                  icon: const Icon(Icons.zoom_in, size: 17),
                ),
                TextButton(
                  onPressed: () => _ajustarZoom(1.0),
                  child: const Text('Ajustar', style: TextStyle(fontSize: 11)),
                ),
              ],
            ),
          ),
        ),
        // Lienzo interactivo con capas
        Expanded(
          child: Stack(
            children: [
              InteractiveViewer(
                key: const Key('sim_lienzo_interactivo'),
                transformationController: _vistaCtrl,
                panEnabled: _herramienta == HerramientaLienzo.mano,
                minScale: kZoomMinimo,
                maxScale: kZoomMaximo,
                boundaryMargin: const EdgeInsets.all(200),
                onInteractionEnd: (_) {
                  final escala = _vistaCtrl.value
                      .getMaxScaleOnAxis()
                      .clamp(kZoomMinimo, kZoomMaximo)
                      .toDouble();
                  if ((escala - _zoom).abs() > 0.01) {
                    setState(() => _zoom = escala);
                  }
                },
                child: SizedBox(
                  width: 1200,
                  height: 720,
                  child: Stack(
                    children: [
                      // Capa 1: Fondo y cuadricula de 9.6 px
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(
                            key: const Key('sim_lienzo_cuadricula'),
                            painter: PintorCuadriculaCircuito(
                              colorLienzo: tokens.lienzo,
                              colorCuadricula: tokens.cuadricula,
                            ),
                          ),
                        ),
                      ),
                      // Capa 3: Cables ortogonales
                      Positioned.fill(
                        child: IgnorePointer(
                          child: RepaintBoundary(
                            child: CustomPaint(
                              key: const Key('sim_lienzo_cables'),
                              painter: PintorCablesCircuito(
                                diagrama: _diagrama,
                                tokens: tokens,
                                idCableSeleccionado: _idCableSeleccionado,
                                redResaltada: redSeleccionada,
                                pinesEnCorto: pinesCorto,
                              ),
                            ),
                          ),
                        ),
                      ),
                      // Capa 2 y 5: Partes con RepaintBoundary y pines reactivos
                      for (final parte in _diagrama.partes)
                        Positioned(
                          left: parte.left,
                          top: parte.top,
                          child: WidgetParteCircuito(
                            key: Key('parte_widget_${parte.id}'),
                            parte: parte,
                            definicion: CatalogoPartes.obtener(parte.tipo),
                            seleccionada: _idParteSeleccionada == parte.id,
                            enSimulacion: enEjecucion,
                            estadoSenales: _estadoSenales,
                            pulsadorPresionado:
                                _pulsadoresPresionados.contains(parte.id),
                            pinOrigenCable: _pinOrigenCable,
                            alSeleccionarParte: () {
                              setState(() {
                                _idParteSeleccionada = parte.id;
                                _idCableSeleccionado = null;
                              });
                            },
                            alMoverParte: (dx, dy, finalizado) {
                              final actual = _diagrama.buscarParte(parte.id);
                              if (actual == null) return;
                              if (!_arrastrando) {
                                _arrastrando = true;
                                _dragStartLeft = actual.left;
                                _dragStartTop = actual.top;
                              }
                              if (!finalizado) {
                                final nuevoLeft =
                                    (actual.left + dx).clamp(0.0, 1050.0);
                                final nuevoTop =
                                    (actual.top + dy).clamp(0.0, 620.0);
                                setState(() {
                                  _diagrama = _diagrama.copyWith(
                                    partes: _diagrama.partes
                                        .map(
                                          (p) => p.id == parte.id
                                              ? p.copyWith(
                                                  left: nuevoLeft,
                                                  top: nuevoTop,
                                                )
                                              : p,
                                        )
                                        .toList(),
                                  );
                                });
                              } else {
                                _arrastrando = false;
                                final snapLeft = ajustarACuadricula(
                                  actual.left,
                                  activo: _ajustarCuadricula,
                                );
                                final snapTop = ajustarACuadricula(
                                  actual.top,
                                  activo: _ajustarCuadricula,
                                );
                                _aplicarComando(
                                  ComandoMoverParte(
                                    idParte: parte.id,
                                    leftAnterior: _dragStartLeft,
                                    topAnterior: _dragStartTop,
                                    leftNuevo: snapLeft,
                                    topNuevo: snapTop,
                                  ),
                                );
                              }
                            },
                            alTocarPin: _manejarToquePin,
                            alAlternarPulsador: () {
                              final bool activo;
                              if (_pulsadoresPresionados.contains(parte.id)) {
                                _pulsadoresPresionados.remove(parte.id);
                                activo = false;
                              } else {
                                _pulsadoresPresionados.add(parte.id);
                                activo = true;
                              }
                              setState(() {
                                if (_diagrama.firmware ==
                                    'button_led_esp32s3.bin') {
                                  _pinesMcuActivos['esp:GPIO2'] = activo
                                      ? NivelSenal.alto
                                      : NivelSenal.bajo;
                                } else if (_diagrama.firmware ==
                                        kFirmwareCodigoEditor &&
                                    _perfilCodigo.usaCondicionEntrada) {
                                  final objetivos =
                                      _perfilCodigo.pinesSalida.isNotEmpty
                                          ? _perfilCodigo.pinesSalida
                                          : const <int>{2};
                                  for (final pin in objetivos) {
                                    _pinesMcuActivos['esp:GPIO$pin'] = activo
                                        ? NivelSenal.alto
                                        : NivelSenal.bajo;
                                  }
                                }
                                _registroEventos.add(
                                  '[t=${_tiempoSimuladoSeg.toStringAsFixed(1)}s] Pulsador ${parte.id}: ${activo ? "PRESIONADO (1)" : "LIBERADO (0)"}',
                                );
                                if (_registroEventos.length > 300) {
                                  _registroEventos.removeAt(0);
                                }
                              });
                              _recalcularSenales();
                            },
                            alAjustarAnalogico: (valor, finalizado) {
                              _estadoSenales.fijarValorAnalogico(
                                parte.id,
                                valor,
                              );
                              _recalcularSenales();
                              if (finalizado) {
                                _registrarLog(
                                  'Potenciómetro ${parte.id}: ${(valor * 100).round()}% (${(valor * 3.3).toStringAsFixed(1)}V).',
                                );
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              // Estado vacio guiado (Seccion 6.15)
              if (_diagrama.partes.isEmpty)
                Center(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.schema, size: 36, color: tokens.primario),
                          const SizedBox(height: 8),
                          Text(
                            'Arrastre una placa desde la lista de partes o empiece con una plantilla',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: tokens.textoPrimario,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            children: [
                              FilledButton.tonal(
                                onPressed: () => _cargarPlantilla(
                                  PlantillasCircuito.parpadeoLed(),
                                  'Parpadeo de LED',
                                ),
                                child: const Text('Parpadeo de LED'),
                              ),
                              FilledButton.tonal(
                                onPressed: () => _cargarPlantilla(
                                  PlantillasCircuito.botonYLed(),
                                  'Botón y LED',
                                ),
                                child: const Text('Botón y LED'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _construirPanelCodigoVivo(
    TokensIde tokens, {
    required bool enEjecucion,
  }) {
    return Container(
      key: const Key('sim_panel_codigo_vivo'),
      color: tokens.superficie,
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.code, size: 15, color: tokens.primario),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Código del Sketch',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: tokens.textoPrimario,
                  ),
                ),
              ),
              FilledButton(
                key: const Key('sim_btn_aplicar_codigo'),
                onPressed: () {
                  _workspace.actualizarCodigo(_codigoSketchCtrl.text);
                  setState(() {
                    _diagrama =
                        _diagrama.copyWith(firmware: kFirmwareCodigoEditor);
                    _perfilCodigo = AnalizadorCodigoSimulador.analizar(
                      _codigoSketchCtrl.text,
                    );
                    if (_estadoEjecucion ==
                        EstadoEjecucionSimulador.sinFirmware) {
                      _estadoEjecucion = EstadoEjecucionSimulador.listo;
                    }
                  });
                  if (enEjecucion) {
                    _iniciarSimulacion();
                  } else {
                    _registrarLog('Código aplicado al simulador.');
                  }
                },
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                ),
                child: const Text('Aplicar', style: TextStyle(fontSize: 11)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: tokens.fondo,
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: tokens.bordeControl),
              ),
              padding: const EdgeInsets.all(6),
              child: TextField(
                key: const Key('sim_editor_codigo_input'),
                controller: _codigoSketchCtrl,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: TemaIde.estiloTabular(
                  fontSize: 11.5,
                  color: tokens.textoPrimario,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                onChanged: (valor) {
                  _workspace.actualizarCodigo(valor);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirPanelInspector({
    required TokensIde tokens,
    required List<DiagnosticoElectrico> diagnosticos,
  }) {
    final parteSeleccionada = _idParteSeleccionada != null
        ? _diagrama.buscarParte(_idParteSeleccionada!)
        : null;
    final def = parteSeleccionada != null
        ? CatalogoPartes.obtener(parteSeleccionada.tipo)
        : null;

    return Container(
      color: tokens.superficie,
      padding: const EdgeInsets.all(8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [
              ChoiceChip(
                label:
                    const Text('Propiedades', style: TextStyle(fontSize: 11)),
                selected: _tabInspector == 0,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() => _tabInspector = 0),
              ),
              ChoiceChip(
                key: const Key('sim_tab_diagnostico'),
                label: Text(
                  'Diagnóstico (${diagnosticos.length})',
                  style: const TextStyle(fontSize: 11),
                ),
                selected: _tabInspector == 1,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() => _tabInspector = 1),
              ),
              ChoiceChip(
                key: const Key('sim_tab_vista_textual'),
                label:
                    const Text('Texto (A11y)', style: TextStyle(fontSize: 11)),
                selected: _tabInspector == 2,
                visualDensity: VisualDensity.compact,
                onSelected: (_) => setState(() => _tabInspector = 2),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Expanded(
            child: _tabInspector == 0
                ? _construirTabPropiedades(tokens, parteSeleccionada, def)
                : (_tabInspector == 1
                    ? _construirTabDiagnostico(tokens, diagnosticos)
                    : _construirTabVistaTextualAccesible(tokens)),
          ),
        ],
      ),
    );
  }

  Widget _construirTabPropiedades(
    TokensIde tokens,
    Parte? parte,
    DefinicionParte? def,
  ) {
    if (parte == null || def == null) {
      return Center(
        child: Text(
          'Seleccione una parte en el lienzo para editar sus propiedades y ver sus pines.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: tokens.textoSecundario),
        ),
      );
    }

    return ListView(
      children: [
        Text(
          '${def.nombre} (${parte.id})',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: tokens.textoPrimario,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Posición: (${parte.left.toStringAsFixed(1)}, ${parte.top.toStringAsFixed(1)}) · Giro: ${parte.rotate}°',
          style: TemaIde.estiloTabular(
            fontSize: 11,
            color: tokens.textoSecundario,
          ),
        ),
        const SizedBox(height: 10),
        for (final attr in def.atributos)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: attr.tipo == TipoAtributo.enumerado
                ? DropdownButtonFormField<String>(
                    value: attr.opciones.contains(parte.attrs[attr.clave])
                        ? parte.attrs[attr.clave]
                        : attr.valorPredeterminado,
                    isExpanded: true,
                    decoration: InputDecoration(labelText: attr.etiqueta),
                    items: attr.opciones
                        .map(
                          (op) => DropdownMenuItem<String>(
                            value: op,
                            child:
                                Text(op, style: const TextStyle(fontSize: 12)),
                          ),
                        )
                        .toList(),
                    onChanged: (nuevo) {
                      if (nuevo == null) return;
                      if (parte.tipo == 'ide-potentiometer' &&
                          attr.clave == 'posicion') {
                        final pct = double.tryParse(nuevo) ?? 50.0;
                        _estadoSenales.fijarValorAnalogico(
                          parte.id,
                          (pct / 100.0).clamp(0.0, 1.0),
                        );
                      }
                      _aplicarComando(
                        ComandoActualizarAtributoParte(
                          idParte: parte.id,
                          clave: attr.clave,
                          valorAnterior: parte.attrs[attr.clave],
                          valorNuevo: nuevo,
                        ),
                        log:
                            'Atributo ${attr.clave} de ${parte.id} cambiado a "$nuevo".',
                      );
                    },
                  )
                : TextFormField(
                    key: ValueKey('${parte.id}_${attr.clave}'),
                    initialValue:
                        parte.attrs[attr.clave] ?? attr.valorPredeterminado,
                    decoration: InputDecoration(labelText: attr.etiqueta),
                    onFieldSubmitted: (nuevo) {
                      _aplicarComando(
                        ComandoActualizarAtributoParte(
                          idParte: parte.id,
                          clave: attr.clave,
                          valorAnterior: parte.attrs[attr.clave],
                          valorNuevo: nuevo,
                        ),
                      );
                    },
                  ),
          ),
        if (parte.tipo == 'ide-potentiometer') ...[
          const SizedBox(height: 6),
          ValueListenableBuilder<double>(
            valueListenable: _estadoSenales.analogicoDe(parte.id),
            builder: (context, valorPot, _) {
              final pct = (valorPot * 100).round();
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Cursor del potenciómetro: $pct% (${(valorPot * 3.3).toStringAsFixed(2)} V)',
                    style: TemaIde.estiloTabular(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: tokens.textoPrimario,
                    ),
                  ),
                  Semantics(
                    label: 'Cursor del potenciómetro',
                    child: Slider(
                      key: Key('sim_slider_pot_${parte.id}'),
                      value: valorPot.clamp(0.0, 1.0),
                      min: 0.0,
                      max: 1.0,
                      divisions: 20,
                      onChanged: (v) {
                        _estadoSenales.fijarValorAnalogico(parte.id, v);
                        _recalcularSenales();
                      },
                      onChangeEnd: (v) {
                        _registrarLog(
                          'Potenciómetro ${parte.id}: ${(v * 100).round()}%.',
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        ],
        const Divider(),
        Text(
          'PINES DE ${parte.id.toUpperCase()}',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: tokens.textoSecundario,
          ),
        ),
        const SizedBox(height: 4),
        for (final pin in def.pines)
          Builder(
            builder: (context) {
              final ep = '${parte.id}:${pin.nombre}';
              final niv = _estadoSenales.valorActual(ep);
              final esGpioPlaca = parte.tipo == 'ide-esp32-devkit' &&
                  pin.nombre.startsWith('GPIO');
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${pin.nombre} (${pin.funcion})',
                  style: TemaIde.estiloTabular(
                      fontSize: 12, color: tokens.textoPrimario),
                ),
                subtitle: Text(
                  'Nivel: ${niv.etiqueta}',
                  style: TemaIde.estiloTabular(
                    fontSize: 11,
                    color: tokens.textoSecundario,
                  ),
                ),
                trailing: esGpioPlaca
                    ? Switch(
                        value: _pinesMcuActivos[ep] == NivelSenal.alto,
                        onChanged: (encendido) {
                          setState(() {
                            _pinesMcuActivos[ep] =
                                encendido ? NivelSenal.alto : NivelSenal.bajo;
                          });
                          _recalcularSenales();
                        },
                      )
                    : Text(
                        '[${niv.simbolo}]',
                        style: TemaIde.estiloTabular(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: tokens.primario,
                        ),
                      ),
              );
            },
          ),
      ],
    );
  }

  Widget _construirTabDiagnostico(
    TokensIde tokens,
    List<DiagnosticoElectrico> diagnosticos,
  ) {
    if (diagnosticos.isEmpty) {
      return Center(
        child: Text(
          'Sin advertencias eléctricas.\nTodas las redes del circuito cumplen las reglas de validación.',
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: 12, color: tokens.exito),
        ),
      );
    }
    return ListView.builder(
      itemCount: diagnosticos.length,
      itemBuilder: (context, idx) {
        final d = diagnosticos[idx];
        final color = d.gravedad == GravedadDiagnostico.error
            ? tokens.error
            : (d.gravedad == GravedadDiagnostico.advertencia
                ? tokens.advertencia
                : tokens.primario);
        return Card(
          margin: const EdgeInsets.only(bottom: 6),
          child: ListTile(
            dense: true,
            leading: Icon(
              d.gravedad == GravedadDiagnostico.error
                  ? Icons.error_outline
                  : Icons.warning_amber_rounded,
              color: color,
              size: 18,
            ),
            title: Text(
              d.mensaje,
              style: TextStyle(fontSize: 11.5, color: tokens.textoPrimario),
            ),
            subtitle: Text(
              'Pines: ${d.pinesImplicados.join(", ")}',
              style: TemaIde.estiloTabular(
                fontSize: 10.5,
                color: tokens.textoSecundario,
              ),
            ),
            onTap: () {
              if (d.idParteImplicada != null) {
                setState(() {
                  _idParteSeleccionada = d.idParteImplicada;
                  _tabInspector = 0;
                });
              }
            },
          ),
        );
      },
    );
  }

  Widget _construirTabVistaTextualAccesible(TokensIde tokens) {
    return ListView(
      children: [
        Text(
          'VISTA TEXTUAL DEL CIRCUITO (Sección 6.11)',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: tokens.textoSecundario,
          ),
        ),
        const SizedBox(height: 6),
        for (final p in _diagrama.partes)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: SelectableText(
              '• Parte ${p.id} (${p.tipo}) en (${p.left.round()}, ${p.top.round()})',
              style: TemaIde.estiloTabular(
                fontSize: 11.5,
                color: tokens.textoPrimario,
              ),
            ),
          ),
        const Divider(),
        for (final c in _diagrama.cables)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: SelectableText(
              '• Conexión ${c.id}: ${c.desde} conectado a ${c.hasta} (cable ${c.color})',
              style: TemaIde.estiloTabular(
                fontSize: 11.5,
                color: tokens.textoPrimario,
              ),
            ),
          ),
      ],
    );
  }

  Widget _construirDockInferior({
    required TokensIde tokens,
    required List<DiagnosticoElectrico> diagnosticos,
  }) {
    return Container(
      color: tokens.superficie,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            color: tokens.superficieElevada,
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    key: const Key('sim_dock_tab_gpio'),
                    label: const Text('Tabla GPIO',
                        style: TextStyle(fontSize: 11)),
                    selected: _tabDockInferior == 0,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _tabDockInferior = 0),
                  ),
                  ChoiceChip(
                    key: const Key('sim_dock_tab_serial'),
                    label: const Text('Terminal serie',
                        style: TextStyle(fontSize: 11)),
                    selected: _tabDockInferior == 1,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _tabDockInferior = 1),
                  ),
                  ChoiceChip(
                    key: const Key('sim_dock_tab_registro'),
                    label: Text(
                      'Registro (${_registroEventos.length})',
                      style: const TextStyle(fontSize: 11),
                    ),
                    selected: _tabDockInferior == 2,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => setState(() => _tabDockInferior = 2),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _tabDockInferior == 0
                ? _construirTablaGpioTabular(tokens)
                : (_tabDockInferior == 1
                    ? PanelMonitorSerie(
                        apiBase: widget.apiBaseUrl,
                        puertoSugerido: 'VIRTUAL',
                        modoSimulacion: true,
                        compacto: true,
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.all(8),
                        itemCount: _registroEventos.length,
                        itemBuilder: (_, idx) => SelectableText(
                          _registroEventos[idx],
                          style: TemaIde.estiloTabular(
                            fontSize: 11.5,
                            color: tokens.textoPrimario,
                          ),
                        ),
                      )),
          ),
        ],
      ),
    );
  }

  Widget _construirTablaGpioTabular(TokensIde tokens) {
    final pinesEsp = CatalogoPartes.placaEsp32DevKit.pines;
    return SingleChildScrollView(
      key: const Key('sim_tabla_gpio'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        children: [
          for (final pin in pinesEsp)
            Builder(
              builder: (context) {
                final ep = 'esp:${pin.nombre}';
                return AnimatedBuilder(
                  animation: Listenable.merge(<Listenable>[
                    _estadoSenales.nivelDe(ep),
                    _estadoSenales.cicloListenableDe(ep),
                  ]),
                  builder: (context, _) {
                    final niv = _estadoSenales.valorActual(ep);
                    final duty =
                        (_estadoSenales.cicloTrabajoDe(ep) * 100).round();
                    return InkWell(
                      onTap: () {
                        setState(() => _idParteSeleccionada = 'esp');
                      },
                      child: Container(
                        width: 210,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: tokens.fondo,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(
                            color: tokens.bordeControl.withOpacity(0.6),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                pin.nombre,
                                overflow: TextOverflow.ellipsis,
                                style: TemaIde.estiloTabular(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.bold,
                                  color: tokens.textoPrimario,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${niv.simbolo} · $duty%',
                              style: TemaIde.estiloTabular(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: niv == NivelSenal.alto
                                    ? tokens.senalAlta
                                    : (niv == NivelSenal.bajo
                                        ? tokens.senalBaja
                                        : tokens.textoSecundario),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
        ],
      ),
    );
  }
}

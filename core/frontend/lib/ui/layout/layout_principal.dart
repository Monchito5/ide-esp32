// Archivo: core/frontend/lib/ui/layout/layout_principal.dart
import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;

import '../../nucleo/acciones_ayuda.dart';
import '../../nucleo/estado_espacio_trabajo.dart';
import '../../nucleo/registro_modulos.dart';
import '../../servicios/servicio_explorador_nativo.dart';
import '../componentes/dialogos_flasheo.dart';
import '../componentes/panel_monitor_serie.dart';
import '../componentes/panel_plotter_serie.dart';
import '../temas/tema_ide.dart';
import '../temas/tokens_ide.dart';

const int _limiteLineasConsola = 500;
const Duration _timeoutPeticionArchivo = Duration(seconds: 10);

const List<Map<String, dynamic>> _perfilesEspressifLocales = [
  {
    'nombre': 'ESP32-S3 DevKitC-1',
    'target_idf': 'esp32s3',
    'chip': 'ESP32-S3',
    'arquitectura': 'Xtensa dual-core 32-bit LX7',
    'frecuencia_mhz': 240,
    'flash_mb': 8,
    'bootloader_offset': '0x0',
  },
  {
    'nombre': 'ESP32-C3 DevKitM-1',
    'target_idf': 'esp32c3',
    'chip': 'ESP32-C3',
    'arquitectura': 'RISC-V single-core 32-bit',
    'frecuencia_mhz': 160,
    'flash_mb': 4,
    'bootloader_offset': '0x0',
  },
  {
    'nombre': 'ESP32 DevKitC V4',
    'target_idf': 'esp32',
    'chip': 'ESP32',
    'arquitectura': 'Xtensa dual-core 32-bit LX6',
    'frecuencia_mhz': 240,
    'flash_mb': 4,
    'bootloader_offset': '0x1000',
  },
  {
    'nombre': 'ESP32-S2 Saola-1',
    'target_idf': 'esp32s2',
    'chip': 'ESP32-S2',
    'arquitectura': 'Xtensa single-core 32-bit LX7',
    'frecuencia_mhz': 240,
    'flash_mb': 4,
    'bootloader_offset': '0x1000',
  },
  {
    'nombre': 'ESP32-C6 DevKitC-1',
    'target_idf': 'esp32c6',
    'chip': 'ESP32-C6',
    'arquitectura': 'RISC-V 32-bit (Wi-Fi 6 / BLE / 802.15.4)',
    'frecuencia_mhz': 160,
    'flash_mb': 8,
    'bootloader_offset': '0x0',
  },
];

/// Layout maestro del IDE orientado al flujo nativo Espressif ESP-IDF.
class LayoutPrincipal extends StatefulWidget {
  const LayoutPrincipal({
    super.key,
    required this.registro,
    this.titulo = 'IDE ESP32 — Proyecto ESP-IDF',
    this.accionesAyuda,
  });

  final RegistroModulos registro;
  final String titulo;

  /// Acciones del modulo de Ayuda; si es null el menu solo registra el evento.
  final AccionesAyuda? accionesAyuda;

  @override
  State<LayoutPrincipal> createState() => _LayoutPrincipalState();
}

class _LayoutPrincipalState extends State<LayoutPrincipal> {
  static const String _apiBase = 'http://127.0.0.1:8765/api/v1';

  int _indiceNavRail = 0;
  String? _vistaExtraId;
  List<Map<String, dynamic>> _perfilesPlacas =
      List.of(_perfilesEspressifLocales);
  String _placaSeleccionada = 'ESP32-S3 DevKitC-1';
  String _targetIdfSeleccionado = 'esp32s3';
  String _puertoSeleccionado = 'Buscando...';
  String? _macDetectada;
  String _modoOperacion = 'Modo Físico';
  String _estadoIde = 'Listo';
  bool _compilando = false;
  bool _flasheandoMenu = false;
  bool _consultandoFlashShell = false;
  bool _consolaExpandida = false;
  Timer? _timerFlashShell;
  String? _ultimoBootloaderBin;
  String? _ultimoPartitionsBin;
  String? _ultimoNvsSslBin;
  String? _ultimoAppBin;
  int _ultimaRevisionWorkspace = -1;

  late final TextEditingController _codigoFallbackController;

  final List<String> _logsConsola = [
    'Salida:',
    'Entorno IDE ESP32 inicializado (Toolchain objetivo: Espressif ESP-IDF).',
  ];

  @override
  void initState() {
    super.initState();
    final ws = estadoEspacioTrabajoGlobal;
    _ultimaRevisionWorkspace = ws.revisionDocumento;
    _codigoFallbackController = TextEditingController(text: ws.codigoActual);
    ws.actualizarHardware(
      placa: _placaSeleccionada,
      target: _targetIdfSeleccionado,
      puerto: _puertoSeleccionado,
    );
    ws.onSolicitarDestino = _navegarADestinoPorId;
    ws.onRegistrarLog = _agregarLog;
    ws.addListener(_alCambiarWorkspace);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _inicializarConexionHardware();
    });
  }

  @override
  void dispose() {
    _timerFlashShell?.cancel();
    final ws = estadoEspacioTrabajoGlobal;
    ws.removeListener(_alCambiarWorkspace);
    if (ws.onSolicitarDestino == _navegarADestinoPorId) {
      ws.onSolicitarDestino = null;
    }
    if (ws.onRegistrarLog == _agregarLog) {
      ws.onRegistrarLog = null;
    }
    _codigoFallbackController.dispose();
    super.dispose();
  }

  void _alCambiarWorkspace() {
    if (!mounted) return;
    final ws = estadoEspacioTrabajoGlobal;
    if (ws.revisionDocumento != _ultimaRevisionWorkspace ||
        _codigoFallbackController.text != ws.codigoActual) {
      _ultimaRevisionWorkspace = ws.revisionDocumento;
      _codigoFallbackController.value = TextEditingValue(
        text: ws.codigoActual,
        selection: TextSelection.collapsed(
          offset: ws.codigoActual.length,
        ),
      );
    }
    setState(() {
      if (ws.diagnosticos.isNotEmpty) {
        _consolaExpandida = true;
      }
    });
  }

  void _navegarADestinoPorId(String idDestino) {
    if (!mounted) return;
    setState(() {
      switch (idDestino) {
        case 'editor':
          _vistaExtraId = null;
          _indiceNavRail = 0;
          break;
        case 'archivo':
          _vistaExtraId = null;
          _indiceNavRail = 1;
          break;
        case 'compilador':
          _vistaExtraId = null;
          _indiceNavRail = 2;
          break;
        case 'monitor':
          _vistaExtraId = null;
          _indiceNavRail = 3;
          break;
        case 'plotter':
          _vistaExtraId = null;
          _indiceNavRail = 4;
          break;
        case 'simulacion':
          _vistaExtraId = null;
          _modoOperacion = 'Modo Simulación';
          _indiceNavRail = 5;
          break;
        default:
          _vistaExtraId = idDestino;
          break;
      }
    });
  }

  Map<String, dynamic> _perfilActual() {
    for (final perfil in _perfilesPlacas) {
      if (perfil['nombre'] == _placaSeleccionada) {
        return perfil;
      }
    }
    return _perfilesPlacas.first;
  }

  void _seleccionarPlacaPorNombre(String nombrePlaca) {
    Map<String, dynamic>? encontrado;
    for (final perfil in _perfilesPlacas) {
      if (perfil['nombre'] == nombrePlaca) {
        encontrado = perfil;
        break;
      }
    }
    setState(() {
      _placaSeleccionada = nombrePlaca;
      if (encontrado != null && encontrado['target_idf'] != null) {
        _targetIdfSeleccionado = encontrado['target_idf'].toString();
      }
    });
    estadoEspacioTrabajoGlobal.actualizarHardware(
      placa: _placaSeleccionada,
      target: _targetIdfSeleccionado,
    );
  }

  void _agregarLog(String mensaje) {
    if (!mounted) return;
    setState(() {
      _logsConsola.add(mensaje);
      if (_logsConsola.length > _limiteLineasConsola) {
        _logsConsola.removeRange(
          0,
          _logsConsola.length - _limiteLineasConsola,
        );
      }
      _estadoIde = mensaje.replaceAll('...', '').trim();
      if (_estadoIde.isEmpty) _estadoIde = 'Listo';
    });
  }

  Future<void> _inicializarConexionHardware() async {
    await _cargarCatalogoPlacas();
    await _detectarPlacaYPuertoFisico();
  }

  Future<void> _cargarCatalogoPlacas() async {
    try {
      final resp = await http
          .get(Uri.parse('$_apiBase/herramientas/placas-soportadas'))
          .timeout(const Duration(seconds: 2));
      if (resp.statusCode == 200) {
        final datos = jsonDecode(resp.body) as Map<String, dynamic>;
        final lista =
            (datos['placas'] as List?)?.cast<Map<String, dynamic>>() ?? [];
        if (lista.isNotEmpty && mounted) {
          setState(() {
            _perfilesPlacas = lista;
          });
        }
      }
    } catch (_) {
      // Mantiene el catalogo local de perfiles Espressif si el backend esta offline.
    }
  }

  Future<void> _detectarPlacaYPuertoFisico(
      {bool sondearEsptool = false}) async {
    _agregarLog(
      sondearEsptool
          ? 'Sondeando placa ESP32 con Espressif esptool...'
          : 'Detectando placas Espressif ESP32 en puertos USB...',
    );
    try {
      final uri = Uri.parse(
        '$_apiBase/herramientas/detectar-placa?sondear=${sondearEsptool ? "true" : "false"}',
      );
      final response = await http.get(uri).timeout(
            Duration(seconds: sondearEsptool ? 6 : 2),
          );
      if (response.statusCode == 200) {
        final datos = jsonDecode(response.body) as Map<String, dynamic>;
        final recomendada = datos['recomendada'] as Map<String, dynamic>?;
        if (datos['detectada'] == true && recomendada != null) {
          final puerto = recomendada['dispositivo']?.toString() ?? 'COM3';
          final placa =
              recomendada['placa_sugerida']?.toString() ?? _placaSeleccionada;
          final target =
              recomendada['target_idf']?.toString() ?? _targetIdfSeleccionado;
          final mac = recomendada['mac']?.toString();
          if (mounted) {
            setState(() {
              _puertoSeleccionado = puerto;
              _placaSeleccionada = placa;
              _targetIdfSeleccionado = target;
              _macDetectada = mac;
            });
            estadoEspacioTrabajoGlobal.actualizarHardware(
              placa: placa,
              target: target,
              puerto: puerto,
            );
          }
          final detalleMac = mac != null ? ' | MAC: $mac' : '';
          _agregarLog(
            'Placa detectada: $placa (target ESP-IDF: $target) en $puerto$detalleMac.',
          );
          return;
        }
      }

      if (mounted) {
        setState(() {
          _puertoSeleccionado = 'No detectado';
          _macDetectada = null;
        });
      }
      _agregarLog(
        'AVISO: No se detecto placa ESP32 en USB. Puedes compilar con ESP-IDF o usar Modo Simulacion.',
      );
    } catch (_) {
      if (mounted) {
        setState(() {
          _puertoSeleccionado = 'No detectado';
          _macDetectada = null;
        });
      }
      _agregarLog(
        'AVISO: Backend local no disponible en 127.0.0.1:8765 (deteccion USB offline).',
      );
    }
  }

  Future<void> _verificarEstadoEspIdf() async {
    _agregarLog('Consultando estado de Espressif ESP-IDF y esptool...');
    try {
      final resp = await http
          .get(Uri.parse('$_apiBase/herramientas/esp-idf/estado'))
          .timeout(const Duration(seconds: 4));
      if (resp.statusCode == 200) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        final idfOk = d['esp_idf_disponible'] == true;
        final esptoolOk = d['esptool_disponible'] == true;
        final version = d['version'] ?? 'No detectada';
        final ruta = d['idf_path'] ?? d['idf_py_en_path'] ?? 'No configurada';
        _agregarLog(
          'ESP-IDF: ${idfOk ? "Disponible ($version) en $ruta" : "No instalado (configure IDF_PATH)"} | '
          'esptool: ${esptoolOk ? "Disponible" : "No encontrado"}',
        );
      } else {
        _agregarLog(
            'Error HTTP ${resp.statusCode} al consultar estado ESP-IDF.');
      }
    } catch (e) {
      _agregarLog('No se pudo consultar el backend para ESP-IDF: $e');
    }
  }

  Future<bool> _compilarConEspIdf({bool mostrarRutasBinarios = false}) async {
    if (_compilando) return false;
    setState(() {
      _compilando = true;
      _consolaExpandida = true;
    });
    final ws = estadoEspacioTrabajoGlobal;
    final String codigo = ws.codigoActual;
    final String nombreProyecto = ws.nombreProyecto;
    final String nombreArchivo = ws.nombreArchivoActual;
    _agregarLog(
      'Iniciando compilación nativa Espressif ESP-IDF para $_placaSeleccionada (target: $_targetIdfSeleccionado)...',
    );
    bool exito = false;

    try {
      http.Response resp = await http
          .post(
            Uri.parse('$_apiBase/compilador/compile'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'code': codigo,
              'target': _targetIdfSeleccionado,
              'filename': nombreArchivo,
              'projectName': nombreProyecto,
              if (ws.rutaProyecto != null) 'projectPath': ws.rutaProyecto,
            }),
          )
          .timeout(const Duration(minutes: 10));

      if (resp.statusCode == 404 || resp.statusCode == 405) {
        resp = await http
            .post(
              Uri.parse('$_apiBase/sketch/compilar-codigo'),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'codigo': codigo,
                'nombre_proyecto': nombreProyecto,
                'nombre_archivo': nombreArchivo,
                'target': _targetIdfSeleccionado,
                'incluir_base64': false,
              }),
            )
            .timeout(const Duration(minutes: 10));
      }

      if (resp.statusCode == 200) {
        final datos = jsonDecode(resp.body) as Map<String, dynamic>;
        final advertencias =
            (datos['warnings'] as List?)?.map((e) => e.toString()).toList() ??
                const [];
        for (final adv in advertencias) {
          _agregarLog(adv);
        }

        final logs = datos['stdout']?.toString() ??
            datos['compilation_logs']?.toString() ??
            '';
        if (logs.trim().isNotEmpty) {
          final lineas = logs.trim().split('\n');
          final ultimas =
              lineas.length > 8 ? lineas.sublist(lineas.length - 8) : lineas;
          for (final l in ultimas) {
            if (l.trim().isNotEmpty) _agregarLog('[idf.py] $l');
          }
        }

        final diagnosticosRaw = (datos['diagnostics'] as List?) ?? const [];
        final diagnosticos = diagnosticosRaw
            .whereType<Map>()
            .map(
              (m) => DiagnosticoCompilacionIde.fromJson(
                Map<String, dynamic>.from(m),
              ),
            )
            .toList();
        ws.actualizarDiagnosticos(diagnosticos);

        if (datos['success'] == true) {
          exito = true;
          final binarios =
              (datos['binaries'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          _agregarLog(
            datos['result_summary']?.toString() ??
                'Compilación ESP-IDF completada exitosamente.',
          );
          final String? binaryPathUnico = datos['binaryPath']?.toString();
          if (binaryPathUnico != null && binaryPathUnico.isNotEmpty) {
            _ultimoAppBin = binaryPathUnico;
          }
          for (final bin in binarios) {
            final nombre = bin['filename']?.toString() ?? '';
            final offset = bin['flash_offset'];
            final bytes = bin['size_bytes'];
            final absPath = bin['absolute_path']?.toString();
            if (absPath != null && absPath.isNotEmpty) {
              if (nombre.toLowerCase().contains('bootloader')) {
                _ultimoBootloaderBin = absPath;
              } else if (nombre.toLowerCase().contains('partition')) {
                _ultimoPartitionsBin = absPath;
              } else if (nombre.toLowerCase().endsWith('.bin')) {
                _ultimoAppBin = absPath;
              }
            }
            final extra = mostrarRutasBinarios ? ' -> $absPath' : '';
            _agregarLog('  Artefacto: $nombre @ $offset ($bytes bytes)$extra');
          }
        } else {
          final errores =
              (datos['errors'] as List?)?.map((e) => e.toString()).toList() ??
                  const [];
          _agregarLog(
            datos['result_summary']?.toString() ??
                'Fallo en la compilación ESP-IDF.',
          );
          for (final err in errores) {
            _agregarLog('ERROR ESP-IDF: $err');
          }
          for (final d in diagnosticos) {
            _agregarLog(
              '${d.archivo}:${d.linea}:${d.columna} [${d.severidad}] ${d.mensaje}',
            );
          }
          final stderrTexto = datos['stderr']?.toString().trim() ?? '';
          if (stderrTexto.isNotEmpty &&
              errores.isEmpty &&
              diagnosticos.isEmpty) {
            _agregarLog('ERROR ESP-IDF: $stderrTexto');
          }
        }
      } else {
        _agregarLog(
          'Error del servidor al compilar (HTTP ${resp.statusCode}): ${resp.body}',
        );
      }
    } catch (e) {
      _agregarLog(
        'No se pudo conectar al motor de compilación ESP-IDF en el backend: $e',
      );
    } finally {
      if (mounted) {
        setState(() => _compilando = false);
      }
    }
    return exito;
  }

  Future<void> _compilarYSubirConEspIdf() async {
    if (_compilando || _flasheandoMenu) return;
    if (_puertoSeleccionado == 'No detectado' ||
        _puertoSeleccionado == 'Buscando...') {
      setState(() => _consolaExpandida = true);
      _agregarLog(
        'ERROR: Conecte y seleccione un puerto válido antes de subir al ESP32.',
      );
      return;
    }
    final bool compilado = await _compilarConEspIdf(mostrarRutasBinarios: true);
    if (!compilado || !mounted) return;

    final nombreProyecto = estadoEspacioTrabajoGlobal.nombreProyecto;
    setState(() {
      _flasheandoMenu = true;
      _consolaExpandida = true;
    });
    _agregarLog(
      'Iniciando subida a ESP32 ($nombreProyecto) en $_puertoSeleccionado...',
    );

    try {
      final resp = await http
          .post(
            Uri.parse('$_apiBase/compilador/flash'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'port': _puertoSeleccionado,
              'projectName': nombreProyecto,
              'baudrate': 460800,
            }),
          )
          .timeout(const Duration(seconds: 12));
      if (resp.statusCode == 202 || resp.statusCode == 200) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        final jobId = d['job_id']?.toString();
        if (jobId != null && jobId.isNotEmpty) {
          _timerFlashShell?.cancel();
          _timerFlashShell =
              Timer.periodic(const Duration(milliseconds: 500), (_) {
            _sondearFlashShell(jobId);
          });
          return;
        }
      }
      _agregarLog(
        'No se pudo iniciar el flasheo directo (HTTP ${resp.statusCode}); usa el asistente Flasheo Completo en Herramientas.',
      );
      if (mounted) setState(() => _flasheandoMenu = false);
    } catch (e) {
      _agregarLog('ERROR al iniciar flasheo ESP-IDF: $e');
      if (mounted) setState(() => _flasheandoMenu = false);
    }
  }

  Future<void> _sondearFlashShell(String jobId) async {
    if (_consultandoFlashShell || !mounted) return;
    _consultandoFlashShell = true;
    try {
      final resp = await http
          .get(Uri.parse('$_apiBase/compilador/flash/$jobId'))
          .timeout(const Duration(seconds: 6));
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        final prog = d['progress'];
        final stage = d['stage']?.toString() ?? 'FLASHING';
        if (d['done'] == true) {
          _timerFlashShell?.cancel();
          _timerFlashShell = null;
          setState(() => _flasheandoMenu = false);
          _agregarLog(
            d['message']?.toString() ??
                (d['success'] == true
                    ? 'Firmware subido al ESP32.'
                    : 'Error durante la carga en el ESP32.'),
          );
        } else {
          setState(() {
            _estadoIde = 'Flasheando ($stage${prog != null ? " $prog%" : ""})';
          });
        }
      }
    } catch (_) {
      _timerFlashShell?.cancel();
      _timerFlashShell = null;
      if (mounted) setState(() => _flasheandoMenu = false);
    } finally {
      _consultandoFlashShell = false;
    }
  }

  Future<void> _ejecutarSimulacionCircuito() async {
    _agregarLog(
      'Iniciando sesion virtual para $_placaSeleccionada ($_targetIdfSeleccionado)...',
    );
    try {
      final resp = await http
          .post(
            Uri.parse('$_apiBase/simulacion/sesiones'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'chip': _perfilActual()['chip'] ?? 'ESP32-S3',
              'motor': 'esp_emulator',
              'nombre': 'Sesion $_placaSeleccionada',
            }),
          )
          .timeout(const Duration(seconds: 3));
      if (resp.statusCode == 200 || resp.statusCode == 201) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        _agregarLog(
          'Sesion de simulacion activa (ID: ${d['sesion_id'] ?? 'virtual'}) para $_placaSeleccionada.',
        );
        return;
      }
    } catch (_) {
      // Fallback informativo local si el backend no responde.
    }
    _agregarLog(
      'Modo Simulacion preparado localmente para $_placaSeleccionada ($_targetIdfSeleccionado).',
    );
  }

  Widget _construirEditorFallback(TokensIde tokens) {
    final lineasCodigo = _codigoFallbackController.text.split('\n').length;
    final totalLineas = lineasCodigo < 15 ? 15 : lineasCodigo;
    return Container(
      color: tokens.lienzo,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            color: tokens.superficiePrimaria,
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: ListView.builder(
              physics: const NeverScrollableScrollPhysics(),
              itemCount: totalLineas,
              itemBuilder: (context, index) => Text(
                '${index + 1}',
                textAlign: TextAlign.center,
                style: TemaIde.estiloTabular(
                  color: tokens.textoSecundario,
                  fontSize: 11,
                  monospace: true,
                ),
              ),
            ),
          ),
          VerticalDivider(width: 1, color: tokens.borde),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(8.0),
              child: TextField(
                controller: _codigoFallbackController,
                onChanged: (valor) {
                  estadoEspacioTrabajoGlobal.actualizarCodigo(
                    valor,
                    desdeEditor: true,
                  );
                },
                maxLines: null,
                keyboardType: TextInputType.multiline,
                style: TextStyle(
                  color: tokens.textoPrimario,
                  fontFamily: 'monospace',
                  fontSize: 13,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirPanelCentral(BuildContext context, TokensIde tokens) {
    final bool esSimulacion = _modoOperacion == 'Modo Simulación';
    if (_vistaExtraId != null) {
      final modExtra = widget.registro.obtenerPorId(_vistaExtraId!);
      if (modExtra != null) {
        return modExtra.construirVista(context);
      }
    }
    switch (_indiceNavRail) {
      case 1:
        final modArchivo = widget.registro.obtenerPorId('archivo');
        if (modArchivo != null) return modArchivo.construirVista(context);
        break;
      case 2:
        final modCompilador = widget.registro.obtenerPorId('compilador');
        if (modCompilador != null) return modCompilador.construirVista(context);
        return _construirFallbackModulo(
          tokens,
          titulo: 'Módulo Compilador ESP-IDF',
          descripcion:
              'El módulo compilador no está registrado en esta instancia.',
        );
      case 3:
        return PanelMonitorSerie(
          apiBase: _apiBase,
          puertoSugerido: _puertoSeleccionado,
          modoSimulacion: esSimulacion,
          onLogIde: _agregarLog,
          onAbrirPlotter: () => setState(() {
            _vistaExtraId = null;
            _indiceNavRail = 4;
          }),
        );
      case 4:
        return PanelPlotterSerie(
          apiBase: _apiBase,
          onLogIde: _agregarLog,
        );
      case 5:
        final modSim = widget.registro.obtenerPorId('simulacion');
        if (modSim != null) return modSim.construirVista(context);
        break;
      default:
        break;
    }
    final modEditor = widget.registro.obtenerPorId('editor');
    if (modEditor != null) {
      return modEditor.construirVista(context);
    }
    return _construirEditorFallback(tokens);
  }

  Widget _construirFallbackModulo(
    TokensIde tokens, {
    required String titulo,
    required String descripcion,
  }) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.extension_off, size: 42, color: tokens.textoSecundario),
            const SizedBox(height: 12),
            Text(
              titulo,
              style: TextStyle(
                color: tokens.textoPrimario,
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              descripcion,
              textAlign: TextAlign.center,
              style: TextStyle(color: tokens.textoSecundario, fontSize: 13),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    final ws = estadoEspacioTrabajoGlobal;
    final bool esSimulacion = _modoOperacion == 'Modo Simulación';
    final moduloSimulacion = widget.registro.obtenerPorId('simulacion');

    return Scaffold(
      backgroundColor: tokens.lienzo,
      appBar: AppBar(
        toolbarHeight: 48,
        title: Text(
          '${ws.nombreArchivoActual}${ws.tieneCambiosSinGuardar ? " •" : ""} — $_placaSeleccionada',
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 14),
        ),
        backgroundColor: tokens.superficiePrimaria,
        foregroundColor: tokens.textoPrimario,
        actions: [
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              child: TextButton.icon(
                onPressed: () => _mostrarDialogoPlaca(context),
                icon: Icon(Icons.memory, size: 15, color: tokens.acento),
                label: Text(
                  'Placas',
                  style: TextStyle(
                    color: tokens.textoPrimario,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                style: TextButton.styleFrom(
                  backgroundColor: tokens.superficieSecundaria,
                  side: BorderSide(color: tokens.borde),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  minimumSize: const Size(0, 28),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                decoration: BoxDecoration(
                  color: esSimulacion
                      ? tokens.advertencia
                      : tokens.superficieSecundaria,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(
                    color: esSimulacion ? tokens.advertencia : tokens.borde,
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _modoOperacion,
                    isDense: true,
                    dropdownColor: tokens.superficieSecundaria,
                    iconEnabledColor: esSimulacion
                        ? tokens.sobrePrimario
                        : tokens.textoPrimario,
                    style: TextStyle(
                      color: tokens.textoPrimario,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                    selectedItemBuilder: (context) {
                      return <String>['Modo Físico', 'Modo Simulación']
                          .map((v) {
                        return Align(
                          alignment: Alignment.centerLeft,
                          child: Text(
                            v,
                            style: TextStyle(
                              color: esSimulacion
                                  ? tokens.sobrePrimario
                                  : tokens.textoPrimario,
                              fontSize: 11,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        );
                      }).toList();
                    },
                    items: <String>[
                      'Modo Físico',
                      'Modo Simulación',
                    ].map<DropdownMenuItem<String>>((String value) {
                      return DropdownMenuItem<String>(
                        value: value,
                        child: Text(
                          value,
                          style: TextStyle(
                            color: tokens.textoPrimario,
                            fontSize: 11,
                          ),
                        ),
                      );
                    }).toList(),
                    onChanged: (String? newValue) {
                      if (newValue != null) {
                        setState(() {
                          _modoOperacion = newValue;
                          if (newValue == 'Modo Simulación' &&
                              moduloSimulacion != null) {
                            _vistaExtraId = null;
                            _indiceNavRail = 5;
                          }
                        });
                        if (newValue == 'Modo Simulación') {
                          _agregarLog('Cambiado a Modo Simulación.');
                          _ejecutarSimulacionCircuito();
                        } else {
                          _agregarLog('Cambiado a Modo Físico (Hardware USB).');
                          _detectarPlacaYPuertoFisico();
                        }
                      }
                    },
                  ),
                ),
              ),
            ),
          ),
          if (!esSimulacion)
            Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 4),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                  decoration: BoxDecoration(
                    color: tokens.superficieSecundaria,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: tokens.borde),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: _puertoSeleccionado,
                      isDense: true,
                      dropdownColor: tokens.superficieSecundaria,
                      iconEnabledColor: tokens.textoPrimario,
                      style:
                          TextStyle(color: tokens.textoPrimario, fontSize: 11),
                      items: <String>[
                        _puertoSeleccionado,
                        'COM3',
                        'COM4',
                        '/dev/ttyUSB0',
                        '/dev/ttyACM0',
                        'No detectado',
                      ]
                          .toSet()
                          .toList()
                          .map<DropdownMenuItem<String>>((String value) {
                        return DropdownMenuItem<String>(
                          value: value,
                          child: Text(
                            value,
                            style: TextStyle(
                              color: tokens.textoPrimario,
                              fontSize: 11,
                            ),
                          ),
                        );
                      }).toList(),
                      onChanged: (String? newValue) {
                        if (newValue != null) {
                          setState(() => _puertoSeleccionado = newValue);
                          estadoEspacioTrabajoGlobal.actualizarHardware(
                            puerto: newValue,
                          );
                          _agregarLog('Puerto físico seleccionado: $newValue');
                        }
                      },
                    ),
                  ),
                ),
              ),
            ),
          IconButton(
            key: const Key('ide_btn_tema'),
            icon: Icon(
              controladorTemaIdeGlobal.value == ModoTemaIde.claro
                  ? Icons.light_mode
                  : controladorTemaIdeGlobal.value == ModoTemaIde.altoContraste
                      ? Icons.contrast
                      : Icons.dark_mode,
              color: tokens.acento,
              size: 18,
            ),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: const EdgeInsets.all(4),
            tooltip:
                'Cambiar tema (${controladorTemaIdeGlobal.etiquetaActual})',
            onPressed: () {
              controladorTemaIdeGlobal.alternarCiclo();
              setState(() {});
              _agregarLog(
                'Tema visual cambiado a: ${controladorTemaIdeGlobal.etiquetaActual}',
              );
            },
          ),
          IconButton(
            icon: _compilando
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: tokens.exito,
                    ),
                  )
                : Icon(
                    Icons.check_circle_outline,
                    color: tokens.exito,
                    size: 19,
                  ),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: const EdgeInsets.all(4),
            tooltip: 'Compilar con ESP-IDF',
            onPressed: _compilando ? null : () => _compilarConEspIdf(),
          ),
          IconButton(
            icon: _flasheandoMenu
                ? SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: tokens.acento,
                    ),
                  )
                : Icon(
                    esSimulacion ? Icons.play_arrow : Icons.arrow_forward_ios,
                    color: esSimulacion ? tokens.advertencia : tokens.acento,
                    size: 18,
                  ),
            constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
            padding: const EdgeInsets.all(4),
            tooltip: esSimulacion
                ? 'Iniciar Simulación de Placa'
                : 'Compilar y subir a ESP32',
            onPressed: () async {
              if (esSimulacion) {
                if (moduloSimulacion != null) {
                  setState(() {
                    _vistaExtraId = null;
                    _indiceNavRail = 5;
                  });
                }
                await _ejecutarSimulacionCircuito();
              } else {
                await _compilarYSubirConEspIdf();
              }
            },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          Container(
            width: double.infinity,
            color: tokens.superficiePrimaria,
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildMenuButton(
                    context,
                    'Archivo',
                    [
                      'Nuevo',
                      'Abrir...',
                      'Guardar',
                      'Guardar como...',
                      'Gestor de Archivos',
                      'Cerrar documento',
                      'Cerrar aplicación',
                    ],
                  ),
                  _buildMenuButton(
                    context,
                    'Editar',
                    [
                      'Deshacer',
                      'Rehacer',
                      'Cortar',
                      'Copiar',
                      'Pegar',
                      'Seleccionar todo',
                      'Comentar / Descomentar',
                      'Buscar y Reemplazar',
                      'Ir a línea...',
                      'Auto Formato',
                    ],
                  ),
                  _buildMenuButton(
                    context,
                    'Ver',
                    [
                      'Editor de Código (ESP-IDF)',
                      'Gestor de Archivos',
                      'Compilador ESP-IDF',
                      'Gestor de Proyectos Sketch',
                      'Simulador de Circuitos',
                      'Monitor Serie',
                      'Plotter Serie',
                      'Registro de Logs (Menu-Log)',
                      'Mostrar / Ocultar Consola ESP-IDF',
                      'Tema: Oscuro (Circuito)',
                      'Tema: Claro',
                      'Tema: Alto Contraste',
                    ],
                  ),
                  _buildMenuButton(
                    context,
                    'Sketch',
                    [
                      'Verificar / Compilar',
                      'Subir',
                      'Flasheo Completo (esptool)',
                      'Exportar binario',
                      'Abrir Gestor Sketch',
                      'Abrir Compilador ESP-IDF',
                    ],
                  ),
                  _buildMenuButton(context, 'Herramientas', [
                    'Placa',
                    'Puerto',
                    'Detectar placa ESP32',
                    'Estado ESP-IDF',
                    'Grabar Bootloader',
                    'Tabla de Particiones',
                    'Certificados SSL (NVS)',
                    'Flasheo Completo',
                    'Auto Formato',
                    'Monitor Serie',
                    'Panel de Herramientas Avanzado',
                    'Recargar datos',
                  ]),
                  _buildMenuButton(context, 'Ayuda', [
                    'Documentación',
                    'Preguntas frecuentes',
                    'Créditos',
                    'Acerca de',
                    'Enlaces rápidos',
                  ]),
                ],
              ),
            ),
          ),
          Divider(height: 1, color: tokens.borde),
          Expanded(
            child: Row(
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    const int totalDestinos = 6;
                    final double minHeight = math.max(
                      constraints.maxHeight,
                      totalDestinos * 80.0 + 32.0,
                    );
                    return SingleChildScrollView(
                      child: SizedBox(
                        height: minHeight,
                        child: NavigationRail(
                          selectedIndex: _indiceNavRail,
                          onDestinationSelected: (index) {
                            setState(() {
                              _vistaExtraId = null;
                              _indiceNavRail = index;
                              if (index == 5) {
                                _modoOperacion = 'Modo Simulación';
                              }
                            });
                          },
                          labelType: NavigationRailLabelType.all,
                          backgroundColor: tokens.superficiePrimaria,
                          selectedIconTheme: IconThemeData(
                            color: tokens.acento,
                          ),
                          unselectedIconTheme: IconThemeData(
                            color: tokens.textoSecundario,
                          ),
                          selectedLabelTextStyle: TextStyle(
                            color: tokens.acento,
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                          ),
                          unselectedLabelTextStyle: TextStyle(
                            color: tokens.textoSecundario,
                            fontSize: 11,
                          ),
                          destinations: const [
                            NavigationRailDestination(
                              icon: Tooltip(
                                message: 'Editor de código ESP-IDF',
                                child: Icon(Icons.code),
                              ),
                              label: Text('Sketch'),
                            ),
                            NavigationRailDestination(
                              icon: Tooltip(
                                message: 'Explorador y archivos',
                                child: Icon(Icons.folder_open),
                              ),
                              label: Text('Archivo'),
                            ),
                            NavigationRailDestination(
                              icon: Tooltip(
                                message: 'Compilador y flasheo ESP-IDF',
                                child: Icon(Icons.precision_manufacturing),
                              ),
                              label: Text('Compilador'),
                            ),
                            NavigationRailDestination(
                              icon: Tooltip(
                                message: 'Monitor Serie',
                                child: Icon(Icons.computer),
                              ),
                              label: Text('Monitor'),
                            ),
                            NavigationRailDestination(
                              icon: Tooltip(
                                message: 'Plotter Serie',
                                child: Icon(Icons.show_chart),
                              ),
                              label: Text('Plotter'),
                            ),
                            NavigationRailDestination(
                              icon: Tooltip(
                                message: 'Simulador de circuitos',
                                child: Icon(Icons.developer_board),
                              ),
                              label: Text('Simulador'),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                VerticalDivider(width: 1, thickness: 1, color: tokens.borde),
                Expanded(
                  flex: 1,
                  child: Column(
                    children: [
                      Expanded(
                        child: _construirPanelCentral(context, tokens),
                      ),
                      if (_vistaExtraId != null || _indiceNavRail != 5) ...[
                        Divider(height: 1, color: tokens.borde),
                        Container(
                          height: _consolaExpandida
                              ? math.min(
                                  130.0,
                                  MediaQuery.sizeOf(context).height * 0.24,
                                )
                              : 28,
                          color: tokens.superficiePrimaria,
                          padding: EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: _consolaExpandida ? 6 : 2,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              InkWell(
                                key: const Key('ide_toggle_consola'),
                                onTap: () => setState(
                                  () => _consolaExpandida = !_consolaExpandida,
                                ),
                                child: Row(
                                  children: [
                                    Text(
                                      'SALIDA ESP-IDF (${_targetIdfSeleccionado.toUpperCase()})',
                                      style: TextStyle(
                                        color: tokens.textoSecundario,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    if (!_consolaExpandida) ...[
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          _logsConsola.isNotEmpty
                                              ? _logsConsola.last
                                              : '',
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: tokens.textoSecundario,
                                            fontFamily: 'monospace',
                                            fontSize: 10,
                                          ),
                                        ),
                                      ),
                                    ] else
                                      const Spacer(),
                                    if (ws.diagnosticos.isNotEmpty)
                                      TextButton.icon(
                                        onPressed: () {
                                          ws.irADiagnostico(
                                              ws.diagnosticos.first);
                                        },
                                        icon: Icon(
                                          Icons.error_outline,
                                          size: 13,
                                          color: tokens.error,
                                        ),
                                        label: Text(
                                          '${ws.diagnosticos.length} diagnóstico(s)',
                                          style: TextStyle(
                                            color: tokens.error,
                                            fontSize: 10,
                                          ),
                                        ),
                                        style: TextButton.styleFrom(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 0,
                                          ),
                                          minimumSize: Size.zero,
                                          tapTargetSize:
                                              MaterialTapTargetSize.shrinkWrap,
                                        ),
                                      ),
                                    if (_consolaExpandida)
                                      IconButton(
                                        onPressed: () => setState(() {
                                          _logsConsola
                                            ..clear()
                                            ..add('Salida limpiada.');
                                        }),
                                        icon: Icon(
                                          Icons.delete_sweep_outlined,
                                          size: 14,
                                          color: tokens.textoSecundario,
                                        ),
                                        tooltip: 'Limpiar salida',
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(
                                          minWidth: 22,
                                          minHeight: 22,
                                        ),
                                      ),
                                    Icon(
                                      _consolaExpandida
                                          ? Icons.expand_more
                                          : Icons.expand_less,
                                      size: 16,
                                      color: tokens.textoSecundario,
                                    ),
                                  ],
                                ),
                              ),
                              if (_consolaExpandida) ...[
                                const SizedBox(height: 4),
                                Expanded(
                                  child: ListView.builder(
                                    itemCount: _logsConsola.length,
                                    itemBuilder: (context, index) {
                                      final linea = _logsConsola[index];
                                      final esError = linea
                                              .toUpperCase()
                                              .contains('ERROR') ||
                                          linea.toUpperCase().contains('FALL');
                                      final esAviso = linea
                                              .toUpperCase()
                                              .contains('AVISO') ||
                                          linea.toUpperCase().contains('WARN');
                                      return Text(
                                        linea,
                                        style: TextStyle(
                                          color: esError
                                              ? tokens.error
                                              : esAviso
                                                  ? tokens.advertencia
                                                  : tokens.exito,
                                          fontFamily: 'monospace',
                                          fontSize: 11,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 26,
            color: tokens.superficiePrimaria,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Flexible(
                  flex: 2,
                  child: InkWell(
                    onTap: () => _mostrarModalInformacionPlaca(context),
                    child: Tooltip(
                      message: 'Ver especificaciones de la placa',
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.info_outline,
                              size: 12, color: tokens.acento),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              '$_placaSeleccionada ($_targetIdfSeleccionado)',
                              style: TextStyle(
                                color: tokens.textoPrimario,
                                fontSize: 11,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Text(' | ', style: TextStyle(color: tokens.textoSecundario)),
                Flexible(
                  flex: 2,
                  child: Text(
                    esSimulacion
                        ? 'Simulación'
                        : 'Físico: $_puertoSeleccionado',
                    style: TextStyle(
                      color: esSimulacion
                          ? tokens.advertencia
                          : tokens.textoPrimario,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(' | ', style: TextStyle(color: tokens.textoSecundario)),
                Expanded(
                  flex: 4,
                  child: Text(
                    _estadoIde,
                    style: TextStyle(
                      color: tokens.exito,
                      fontSize: 11,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'ESP-IDF | v1.0.0',
                  style: TextStyle(color: tokens.textoSecundario, fontSize: 11),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuButton(
    BuildContext context,
    String titulo,
    List<String> opciones,
  ) {
    final tokens = TokensIde.of(context);
    return PopupMenuButton<String>(
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        child: Text(
          titulo,
          style: TextStyle(fontSize: 13, color: tokens.textoPrimario),
        ),
      ),
      itemBuilder: (BuildContext context) {
        return opciones.map((String opcion) {
          final bool tieneSubmenu = opcion == 'Placa' || opcion == 'Puerto';
          return PopupMenuItem<String>(
            value: opcion,
            child: SizedBox(
              width: 195,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      opcion,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  if (tieneSubmenu)
                    Icon(
                      Icons.chevron_right,
                      size: 14,
                      color: tokens.textoSecundario,
                    ),
                ],
              ),
            ),
          );
        }).toList();
      },
      onSelected: (String valor) {
        _manejarMenuAccion(context, titulo, valor);
      },
    );
  }

  void _mostrarModalInformacionPlaca(BuildContext context) {
    final perfil = _perfilActual();
    showDialog(
      context: context,
      builder: (BuildContext ctx) {
        final tokens = TokensIde.of(ctx);
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.memory, color: tokens.acento),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Información: $_placaSeleccionada',
                  style: const TextStyle(fontSize: 15),
                ),
              ),
            ],
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Modelo: $_placaSeleccionada'),
              const SizedBox(height: 6),
              Text(
                'Target ESP-IDF: $_targetIdfSeleccionado | Chip: ${perfil['chip'] ?? 'ESP32-S3'}',
              ),
              const SizedBox(height: 6),
              Text(
                'Arquitectura: ${perfil['arquitectura'] ?? 'Xtensa 32-bit'}',
              ),
              const SizedBox(height: 6),
              Text(
                'Frecuencia: ${perfil['frecuencia_mhz'] ?? 240} MHz | Flash: ${perfil['flash_mb'] ?? 8} MB | Bootloader: ${perfil['bootloader_offset'] ?? '0x0'}',
              ),
              const SizedBox(height: 6),
              Text('Modo Actual: $_modoOperacion'),
              const SizedBox(height: 6),
              Text('Puerto Físico: $_puertoSeleccionado'),
              if (_macDetectada != null) ...[
                const SizedBox(height: 6),
                Text('MAC (esptool): $_macDetectada'),
              ],
            ],
          ),
          actions: [
            ElevatedButton.icon(
              onPressed: () {
                Navigator.of(ctx).pop();
                _detectarPlacaYPuertoFisico(sondearEsptool: true);
              },
              icon: const Icon(Icons.usb, size: 14),
              label: const Text(
                'Sondear con esptool',
                style: TextStyle(fontSize: 12),
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: tokens.acento,
                foregroundColor: tokens.sobrePrimario,
              ),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Regresar', style: TextStyle(fontSize: 12)),
            ),
          ],
        );
      },
    );
  }

  void _mostrarDialogoPlaca(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext ctx) {
        final tokens = TokensIde.of(ctx);
        final nombresPlacas = _perfilesPlacas
            .map((p) => p['nombre']?.toString() ?? '')
            .where((n) => n.isNotEmpty)
            .toList();
        final opciones = [...nombresPlacas, 'Información de la placa'];

        return AlertDialog(
          title: const Text(
            'Herramientas -> Placa (Espressif ESP-IDF)',
            style: TextStyle(fontSize: 15),
          ),
          content: SizedBox(
            width: 330,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: opciones.length,
              itemBuilder: (context, index) {
                final opcion = opciones[index];
                if (opcion == 'Información de la placa') {
                  return ListTile(
                    leading: Icon(
                      Icons.info_outline,
                      color: tokens.acento,
                      size: 20,
                    ),
                    title: Text(
                      opcion,
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: tokens.acento,
                        fontSize: 13,
                      ),
                    ),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _mostrarModalInformacionPlaca(context);
                    },
                  );
                }
                final perfil = _perfilesPlacas[index];
                final target = perfil['target_idf']?.toString() ?? '';
                return ListTile(
                  leading: Radio<String>(
                    value: opcion,
                    groupValue: _placaSeleccionada,
                    onChanged: (val) {
                      if (val != null) {
                        _seleccionarPlacaPorNombre(val);
                        _agregarLog(
                          'Placa seleccionada: $val (target ESP-IDF: $_targetIdfSeleccionado)',
                        );
                        Navigator.of(ctx).pop();
                      }
                    },
                  ),
                  title: Text(opcion, style: const TextStyle(fontSize: 13)),
                  subtitle: Text(
                    'idf.py set-target $target',
                    style: const TextStyle(fontSize: 11),
                  ),
                  onTap: () {
                    _seleccionarPlacaPorNombre(opcion);
                    _agregarLog(
                      'Placa seleccionada: $opcion (target ESP-IDF: $_targetIdfSeleccionado)',
                    );
                    Navigator.of(ctx).pop();
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _detectarPlacaYPuertoFisico(sondearEsptool: true);
              },
              child: const Text('Autodetectar', style: TextStyle(fontSize: 12)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cerrar', style: TextStyle(fontSize: 12)),
            ),
          ],
        );
      },
    );
  }

  void _mostrarDialogoPuerto(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext ctx) {
        final List<String> puertos = [
          _puertoSeleccionado,
          'COM3',
          'COM4',
          '/dev/ttyUSB0',
          '/dev/ttyACM0',
          'No detectado',
        ].toSet().toList();
        return AlertDialog(
          title: const Text(
            'Herramientas -> Puerto',
            style: TextStyle(fontSize: 15),
          ),
          content: SizedBox(
            width: 280,
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: puertos.length,
              itemBuilder: (context, index) {
                final puerto = puertos[index];
                return ListTile(
                  leading: Radio<String>(
                    value: puerto,
                    groupValue: _puertoSeleccionado,
                    onChanged: (val) {
                      if (val != null) {
                        setState(() => _puertoSeleccionado = val);
                        estadoEspacioTrabajoGlobal.actualizarHardware(
                          puerto: val,
                        );
                        _agregarLog('Puerto físico configurado: $val');
                        Navigator.of(ctx).pop();
                      }
                    },
                  ),
                  title: Text(puerto, style: const TextStyle(fontSize: 13)),
                  onTap: () {
                    setState(() => _puertoSeleccionado = puerto);
                    estadoEspacioTrabajoGlobal.actualizarHardware(
                      puerto: puerto,
                    );
                    _agregarLog('Puerto físico configurado: $puerto');
                    Navigator.of(ctx).pop();
                  },
                );
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                _detectarPlacaYPuertoFisico();
              },
              child: const Text('Redetectar', style: TextStyle(fontSize: 12)),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cerrar', style: TextStyle(fontSize: 12)),
            ),
          ],
        );
      },
    );
  }

  void _autoFormatoCodigo() {
    final acciones = estadoEspacioTrabajoGlobal.accionesEditor;
    if (acciones?.autoFormato != null) {
      acciones!.autoFormato!.call();
      _agregarLog('Auto Formato aplicado en el editor activo.');
      return;
    }
    final texto = estadoEspacioTrabajoGlobal.codigoActual;
    final lineas = texto.split('\n');
    final buffer = StringBuffer();
    int indentacion = 0;
    for (var linea in lineas) {
      final limpia = linea.trim();
      if (limpia.isEmpty) {
        buffer.writeln();
        continue;
      }
      if (limpia.startsWith('}')) {
        indentacion = indentacion > 2 ? indentacion - 2 : 0;
      }
      buffer.writeln('${' ' * indentacion}$limpia');
      if (limpia.endsWith('{')) {
        indentacion += 2;
      }
    }
    estadoEspacioTrabajoGlobal.actualizarCodigo(buffer.toString().trim());
    _agregarLog('Auto Formato aplicado al código fuente.');
  }

  Future<String?> _pedirRutaDialogo({
    required String titulo,
    required String etiquetaCampo,
    required String textoInicial,
    required String etiquetaBoton,
  }) async {
    final controlador = TextEditingController(text: textoInicial);
    try {
      return await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(titulo, style: const TextStyle(fontSize: 15)),
          content: TextField(
            controller: controlador,
            autofocus: true,
            decoration: InputDecoration(
              labelText: etiquetaCampo,
              hintText: 'ej. proyectos/blink/main/main.c',
            ),
            onSubmitted: (val) => Navigator.of(ctx).pop(val.trim()),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(controlador.text.trim()),
              child: Text(etiquetaBoton),
            ),
          ],
        ),
      );
    } finally {
      controlador.dispose();
    }
  }

  Future<void> _accionNuevoArchivo() async {
    try {
      final resp = await http
          .post(Uri.parse('$_apiBase/archivo/nuevo'))
          .timeout(_timeoutPeticionArchivo);
      if (resp.statusCode == 200) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        final contenido = d['content']?.toString() ?? '';
        estadoEspacioTrabajoGlobal.nuevoDocumento(
          contenido: contenido.contains('app_main')
              ? contenido
              : EstadoEspacioTrabajoIde.plantillaEspIdfPredeterminada,
        );
      } else {
        estadoEspacioTrabajoGlobal.nuevoDocumento();
      }
    } catch (_) {
      estadoEspacioTrabajoGlobal.nuevoDocumento();
    }
    _navegarADestinoPorId('editor');
    _agregarLog('Nuevo archivo ESP-IDF (main.c) listo en el editor.');
  }

  Future<void> _accionAbrirArchivo() async {
    final ruta = await ServicioExploradorNativo.seleccionarArchivoAbrir(
      context: context,
      titulo: 'Abrir archivo fuente ESP32',
      directorioInicial: estadoEspacioTrabajoGlobal.rutaProyecto,
      dialogoRespaldo: () => _pedirRutaDialogo(
        titulo: 'Abrir archivo o sketch',
        etiquetaCampo: 'Ruta del archivo en el servidor',
        textoInicial: estadoEspacioTrabajoGlobal.rutaArchivoActual ??
            'sketchbook/blink/main/main.c',
        etiquetaBoton: 'Abrir',
      ),
    );
    if (ruta == null || ruta.trim().isEmpty) return;
    final rutaLimpia = ruta.trim();

    try {
      final resp = await http
          .post(
            Uri.parse('$_apiBase/archivo/abrir'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'filepath': rutaLimpia}),
          )
          .timeout(_timeoutPeticionArchivo);
      if (resp.statusCode == 200) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        if (d['success'] == true) {
          final archivos =
              (d['files'] as List?)?.map((e) => e.toString()).toList() ?? [];
          final rutaFinal = archivos.isNotEmpty ? archivos.first : rutaLimpia;
          estadoEspacioTrabajoGlobal.abrirDocumento(
            ruta: rutaFinal,
            contenido: d['content']?.toString() ?? '',
          );
          _navegarADestinoPorId('editor');
          _agregarLog(d['result']?.toString() ?? 'Archivo abierto: $rutaFinal');
          return;
        }
      }
    } catch (_) {
      // Intento de lectura local directa debajo si el backend no responde.
    }

    final contenidoLocal =
        await ServicioExploradorNativo.leerContenidoRespaldoLocal(rutaLimpia);
    if (contenidoLocal != null) {
      estadoEspacioTrabajoGlobal.abrirDocumento(
        ruta: rutaLimpia,
        contenido: contenidoLocal,
      );
      _navegarADestinoPorId('editor');
      _agregarLog('Archivo local abierto: $rutaLimpia');
      return;
    }

    _agregarLog('ERROR: No se pudo abrir el archivo $rutaLimpia');
  }

  Future<bool> _accionGuardarArchivo({bool forzarGuardarComo = false}) async {
    final ws = estadoEspacioTrabajoGlobal;
    String? ruta = ws.rutaArchivoActual;
    if (forzarGuardarComo || ruta == null || ruta.trim().isEmpty) {
      ruta = await ServicioExploradorNativo.seleccionarRutaGuardarComo(
        context: context,
        titulo:
            forzarGuardarComo ? 'Guardar archivo como...' : 'Guardar archivo',
        nombreSugerido: ws.nombreArchivoActual,
        directorioInicial: ws.rutaProyecto,
        dialogoRespaldo: () => _pedirRutaDialogo(
          titulo:
              forzarGuardarComo ? 'Guardar archivo como...' : 'Guardar archivo',
          etiquetaCampo: 'Ruta destino',
          textoInicial: ws.rutaArchivoActual ??
              '${ws.nombreProyecto}/${ws.nombreArchivoActual}',
          etiquetaBoton: 'Guardar',
        ),
      );
      if (ruta == null || ruta.trim().isEmpty) return false;
    }

    final rutaLimpia = ruta.trim();
    final endpoint = forzarGuardarComo ? 'guardar-como' : 'guardar';
    try {
      final resp = await http
          .post(
            Uri.parse('$_apiBase/archivo/$endpoint'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'filepath': rutaLimpia,
              'content': ws.codigoActual,
              'create_project_folder': !forzarGuardarComo,
            }),
          )
          .timeout(_timeoutPeticionArchivo);
      if (resp.statusCode == 200) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        if (d['success'] == true) {
          final archivos =
              (d['files'] as List?)?.map((e) => e.toString()).toList() ?? [];
          ws.marcarGuardado(archivos.isNotEmpty ? archivos.first : rutaLimpia);
          _agregarLog(
              d['result']?.toString() ?? 'Archivo guardado en $rutaLimpia');
          return true;
        }
      }
    } catch (_) {
      // Intento de escritura local directa debajo si el backend no responde.
    }

    final guardadoLocal =
        await ServicioExploradorNativo.escribirContenidoRespaldoLocal(
      rutaLimpia,
      ws.codigoActual,
    );
    if (guardadoLocal) {
      ws.marcarGuardado(rutaLimpia);
      _agregarLog('Archivo guardado localmente en $rutaLimpia');
      return true;
    }

    _agregarLog('ERROR: No se pudo guardar el archivo en $rutaLimpia');
    return false;
  }

  Future<void> _accionCerrarArchivo() async {
    final ruta = estadoEspacioTrabajoGlobal.rutaArchivoActual;
    try {
      await http
          .post(
            Uri.parse('$_apiBase/archivo/cerrar'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({if (ruta != null) 'filepath': ruta}),
          )
          .timeout(_timeoutPeticionArchivo);
    } catch (_) {
      // Aun sin backend, cerramos el buffer activo limpiamente.
    }
    estadoEspacioTrabajoGlobal.nuevoDocumento();
    _agregarLog('Documento cerrado; plantilla limpia restaurada en editor.');
  }

  Future<void> _accionSalirArchivo() async {
    final cerrado = await ServicioExploradorNativo.confirmarYCerrarAplicacion(
      context,
      workspace: estadoEspacioTrabajoGlobal,
      guardarCambios: () => _accionGuardarArchivo(),
      antesDeCerrar: _accionCerrarArchivo,
    );
    if (cerrado && mounted) {
      _agregarLog('Cierre de aplicación solicitado.');
    }
  }

  void _despacharAccionEditor(void Function(AccionesEditorIde) accion) {
    final bool necesitaNavegar = _indiceNavRail != 0 || _vistaExtraId != null;
    if (necesitaNavegar) {
      _navegarADestinoPorId('editor');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final acciones = estadoEspacioTrabajoGlobal.accionesEditor;
        if (acciones != null) accion(acciones);
      });
      return;
    }
    final acciones = estadoEspacioTrabajoGlobal.accionesEditor;
    if (acciones != null) {
      accion(acciones);
    }
  }

  void _manejarMenuAccion(BuildContext context, String titulo, String valor) {
    if (titulo == 'Ver') {
      if (valor == 'Simulador de Circuitos') {
        setState(() {
          _vistaExtraId = null;
          _modoOperacion = 'Modo Simulación';
          _indiceNavRail = 5;
        });
        _agregarLog('Simulador de circuitos ESP32 abierto.');
        return;
      }
      if (valor == 'Editor de Código (ESP-IDF)') {
        _navegarADestinoPorId('editor');
        return;
      }
      if (valor == 'Gestor de Archivos') {
        _navegarADestinoPorId('archivo');
        return;
      }
      if (valor == 'Compilador ESP-IDF') {
        _navegarADestinoPorId('compilador');
        return;
      }
      if (valor == 'Gestor de Proyectos Sketch') {
        _navegarADestinoPorId('sketch');
        return;
      }
      if (valor == 'Monitor Serie') {
        _navegarADestinoPorId('monitor');
        return;
      }
      if (valor == 'Plotter Serie') {
        _navegarADestinoPorId('plotter');
        return;
      }
      if (valor == 'Registro de Logs (Menu-Log)') {
        _navegarADestinoPorId('menu-log');
        return;
      }
      if (valor == 'Mostrar / Ocultar Consola ESP-IDF') {
        setState(() => _consolaExpandida = !_consolaExpandida);
        return;
      }
      if (valor == 'Tema: Oscuro (Circuito)') {
        controladorTemaIdeGlobal.cambiarModo(ModoTemaIde.oscuro);
        setState(() {});
        return;
      }
      if (valor == 'Tema: Claro') {
        controladorTemaIdeGlobal.cambiarModo(ModoTemaIde.claro);
        setState(() {});
        return;
      }
      if (valor == 'Tema: Alto Contraste') {
        controladorTemaIdeGlobal.cambiarModo(ModoTemaIde.altoContraste);
        setState(() {});
        return;
      }
    }
    if (titulo == 'Editar') {
      if (valor == 'Auto Formato') {
        _autoFormatoCodigo();
        return;
      }
      _despacharAccionEditor((acciones) {
        switch (valor) {
          case 'Deshacer':
            acciones.deshacer?.call();
            break;
          case 'Rehacer':
            acciones.rehacer?.call();
            break;
          case 'Cortar':
            acciones.cortar?.call();
            break;
          case 'Copiar':
            acciones.copiar?.call();
            break;
          case 'Pegar':
            acciones.pegar?.call();
            break;
          case 'Seleccionar todo':
            acciones.seleccionarTodo?.call();
            break;
          case 'Comentar / Descomentar':
            acciones.alternarComentario?.call();
            break;
          case 'Buscar y Reemplazar':
            acciones.abrirBuscarReemplazar?.call();
            break;
          case 'Ir a línea...':
            acciones.abrirIrALinea?.call();
            break;
        }
      });
      return;
    }
    if (titulo == 'Ayuda') {
      final AccionesAyuda? acciones = widget.accionesAyuda;
      if (acciones == null) {
        _agregarLog('Módulo de Ayuda no disponible.');
        return;
      }
      if (valor == 'Documentación') {
        acciones.abrirDocumentacion?.call(context);
      } else if (valor == 'Preguntas frecuentes') {
        acciones.abrirPreguntasFrecuentes?.call(context);
      } else if (valor == 'Créditos') {
        acciones.abrirCreditos?.call(context);
      } else if (valor == 'Acerca de') {
        acciones.abrirAcercaDe?.call(context);
      } else if (valor == 'Enlaces rápidos') {
        acciones.abrirEnlacesRapidos?.call(context);
      }
      return;
    }
    if (titulo == 'Sketch') {
      if (valor == 'Verificar / Compilar') {
        _compilarConEspIdf();
        return;
      }
      if (valor == 'Exportar binario') {
        _compilarConEspIdf(mostrarRutasBinarios: true);
        return;
      }
      if (valor == 'Abrir Gestor Sketch') {
        _navegarADestinoPorId('sketch');
        return;
      }
      if (valor == 'Abrir Compilador ESP-IDF') {
        _navegarADestinoPorId('compilador');
        return;
      }
      if (valor == 'Flasheo Completo (esptool)') {
        mostrarWizardFlasheoCompleto(
          context: context,
          apiBase: _apiBase,
          placaNombre: _placaSeleccionada,
          targetIdf: _targetIdfSeleccionado,
          puertoActual: _puertoSeleccionado,
          offsetBootloader:
              _perfilActual()['bootloader_offset']?.toString() ?? '0x0',
          bootloaderInicial: _ultimoBootloaderBin,
          partitionsInicial: _ultimoPartitionsBin,
          nvsSslInicial: _ultimoNvsSslBin,
          appInicial: _ultimoAppBin,
          onLog: _agregarLog,
        );
        return;
      }
      if (valor == 'Subir') {
        _compilarYSubirConEspIdf();
        return;
      }
    }
    if (titulo == 'Herramientas') {
      if (valor == 'Placa') {
        _mostrarDialogoPlaca(context);
        return;
      }
      if (valor == 'Puerto') {
        _mostrarDialogoPuerto(context);
        return;
      }
      if (valor == 'Detectar placa ESP32') {
        _detectarPlacaYPuertoFisico(sondearEsptool: true);
        return;
      }
      if (valor == 'Estado ESP-IDF') {
        _verificarEstadoEspIdf();
        return;
      }
      if (valor == 'Grabar Bootloader') {
        mostrarDialogoGrabarBootloader(
          context: context,
          apiBase: _apiBase,
          placaNombre: _placaSeleccionada,
          targetIdf: _targetIdfSeleccionado,
          puertoActual: _puertoSeleccionado,
          offsetBootloader:
              _perfilActual()['bootloader_offset']?.toString() ?? '0x0',
          rutaBootloaderInicial: _ultimoBootloaderBin,
          onLog: _agregarLog,
        );
        return;
      }
      if (valor == 'Tabla de Particiones') {
        mostrarDialogoParticiones(
          context: context,
          apiBase: _apiBase,
          onParticionGenerada: (path) =>
              setState(() => _ultimoPartitionsBin = path),
          onLog: _agregarLog,
        );
        return;
      }
      if (valor == 'Certificados SSL (NVS)') {
        mostrarDialogoCertificadosSsl(
          context: context,
          apiBase: _apiBase,
          onNvsGenerado: (path) => setState(() => _ultimoNvsSslBin = path),
          onLog: _agregarLog,
        );
        return;
      }
      if (valor == 'Flasheo Completo') {
        mostrarWizardFlasheoCompleto(
          context: context,
          apiBase: _apiBase,
          placaNombre: _placaSeleccionada,
          targetIdf: _targetIdfSeleccionado,
          puertoActual: _puertoSeleccionado,
          offsetBootloader:
              _perfilActual()['bootloader_offset']?.toString() ?? '0x0',
          bootloaderInicial: _ultimoBootloaderBin,
          partitionsInicial: _ultimoPartitionsBin,
          nvsSslInicial: _ultimoNvsSslBin,
          appInicial: _ultimoAppBin,
          onLog: _agregarLog,
        );
        return;
      }
      if (valor == 'Auto Formato') {
        _autoFormatoCodigo();
        return;
      }
      if (valor == 'Monitor Serie') {
        _navegarADestinoPorId('monitor');
        _agregarLog(
          'Monitor Serie abierto para $_puertoSeleccionado.',
        );
        return;
      }
      if (valor == 'Panel de Herramientas Avanzado') {
        _navegarADestinoPorId('herramientas');
        return;
      }
      if (valor == 'Recargar datos') {
        _inicializarConexionHardware();
        return;
      }
      _agregarLog('Menú [Herramientas] -> $valor');
      return;
    }
    if (titulo == 'Archivo') {
      switch (valor) {
        case 'Nuevo':
          _accionNuevoArchivo();
          break;
        case 'Abrir...':
          _accionAbrirArchivo();
          break;
        case 'Guardar':
          _accionGuardarArchivo();
          break;
        case 'Guardar como...':
          _accionGuardarArchivo(forzarGuardarComo: true);
          break;
        case 'Gestor de Archivos':
          _navegarADestinoPorId('archivo');
          break;
        case 'Cerrar':
        case 'Cerrar documento':
          _accionCerrarArchivo();
          break;
        case 'Salir':
        case 'Cerrar aplicación':
          _accionSalirArchivo();
          break;
        default:
          _agregarLog('Menú [Archivo] -> $valor');
      }
      return;
    }
    _agregarLog('Menú [$titulo] -> $valor');
  }
}

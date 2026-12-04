// Archivo: modules/compilador/frontend/lib/ui/vistas/vista_compilador.dart
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import '../../servicios/api_compilador.dart';

const int _maxLineasLogCompilador = 500;

/// Vista integrada del modulo Compilador ESP-IDF:
/// Compilacion con idf.py build, diagnosticos GCC/ld navegables al editor,
/// verificacion fisica esptool read_mac, flasheo progresivo y Component Registry.
class VistaCompilador extends StatefulWidget {
  const VistaCompilador({
    super.key,
    this.api,
    this.espacioTrabajo,
    this.cargarAlIniciar = true,
  });

  final ApiCompilador? api;
  final EstadoEspacioTrabajoIde? espacioTrabajo;
  final bool cargarAlIniciar;

  @override
  State<VistaCompilador> createState() => _VistaCompiladorState();
}

class _VistaCompiladorState extends State<VistaCompilador>
    with SingleTickerProviderStateMixin {
  late final ApiCompilador _api;
  late final EstadoEspacioTrabajoIde _ws;
  late final TabController _tabController;
  late final TextEditingController _proyectoCtrl;
  final TextEditingController _buscarCompCtrl = TextEditingController();

  List<Map<String, dynamic>> _placas = const [
    {'id': 'esp32', 'name': 'ESP32'},
    {'id': 'esp32s2', 'name': 'ESP32-S2'},
    {'id': 'esp32s3', 'name': 'ESP32-S3'},
    {'id': 'esp32c3', 'name': 'ESP32-C3'},
    {'id': 'esp32c6', 'name': 'ESP32-C6'},
    {'id': 'esp32h2', 'name': 'ESP32-H2'},
  ];
  List<Map<String, dynamic>> _puertos = const [];
  List<Map<String, dynamic>> _componentes = const [];
  List<Map<String, dynamic>> _proyectos = const [];
  final List<String> _logs = <String>[];

  String _target = 'esp32s3';
  String _puertoSeleccionado = '';
  int _baudrate = 460800;

  bool _compilando = false;
  bool _verificandoChip = false;
  bool _flasheando = false;
  bool _buscandoComponentes = false;
  bool _consultandoFlash = false;
  bool _mostrarAvanzadas = false;

  String _estadoSalud = 'Consultando toolchain ESP-IDF...';
  bool _idfDisponible = false;
  Map<String, dynamic>? _infoChip;
  int _progresoFlash = 0;
  String _etapaFlash = '';
  String? _jobIdFlash;
  Timer? _timerFlash;

  @override
  void initState() {
    super.initState();
    _api = widget.api ?? ApiCompilador();
    _ws = widget.espacioTrabajo ?? estadoEspacioTrabajoGlobal;
    _tabController = TabController(length: 3, vsync: this);
    _proyectoCtrl = TextEditingController(text: _ws.nombreProyecto);
    _target = _normalizarTarget(_ws.targetIdfSeleccionado);
    if (_ws.puertoSeleccionado != 'Buscando...' &&
        _ws.puertoSeleccionado != 'No detectado') {
      _puertoSeleccionado = _ws.puertoSeleccionado;
    }
    _ws.addListener(_sincronizarDesdeWorkspace);

    if (widget.cargarAlIniciar) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _refrescarTodo();
      });
    }
  }

  @override
  void dispose() {
    _timerFlash?.cancel();
    _ws.removeListener(_sincronizarDesdeWorkspace);
    _tabController.dispose();
    _proyectoCtrl.dispose();
    _buscarCompCtrl.dispose();
    super.dispose();
  }

  String _normalizarTarget(String t) {
    final limpio = t.trim().toLowerCase();
    for (final p in _placas) {
      if (p['id'] == limpio) return limpio;
    }
    return 'esp32s3';
  }

  void _sincronizarDesdeWorkspace() {
    if (!mounted) return;
    final nuevoTarget = _normalizarTarget(_ws.targetIdfSeleccionado);
    setState(() {
      _target = nuevoTarget;
      if (_proyectoCtrl.text.trim().isEmpty) {
        _proyectoCtrl.text = _ws.nombreProyecto;
      }
      if (_ws.puertoSeleccionado != 'Buscando...' &&
          _ws.puertoSeleccionado != 'No detectado' &&
          _puertoSeleccionado.isEmpty) {
        _puertoSeleccionado = _ws.puertoSeleccionado;
      }
    });
  }

  void _agregarLog(String linea) {
    if (!mounted) return;
    setState(() {
      _logs.add(linea);
      if (_logs.length > _maxLineasLogCompilador) {
        _logs.removeRange(0, _logs.length - _maxLineasLogCompilador);
      }
    });
    _ws.registrarLog('[Compilador] $linea');
  }

  Future<void> _refrescarTodo() async {
    final salud = await _api.obtenerSalud();
    final placas = await _api.obtenerPlacas();
    final puertos = await _api.listarPuertos();
    final proyectos = await _api.listarProyectos();
    if (!mounted) return;
    setState(() {
      _placas = placas;
      _puertos = puertos;
      _proyectos = proyectos;
      final idf = salud['idf']?.toString();
      _idfDisponible = idf != null && idf.isNotEmpty;
      _estadoSalud = _idfDisponible
          ? 'Toolchain: $idf'
          : (salud['idfError']?.toString() ?? 'Compilador local');
      if (_puertoSeleccionado.isEmpty && _puertos.isNotEmpty) {
        _puertoSeleccionado = _puertos.first['path']?.toString() ?? '';
      }
    });
  }

  Future<void> _compilarCodigoActivo() async {
    if (_compilando) return;
    final nombreProj = _proyectoCtrl.text.trim().isEmpty
        ? _ws.nombreProyecto
        : _proyectoCtrl.text.trim();
    final nombreArchivo = _ws.nombreArchivoActual;
    setState(() {
      _compilando = true;
      _tabController.index = 0;
    });
    _agregarLog('Compilando "$nombreProj" ($nombreArchivo) para $_target...');

    try {
      final res = await _api.compilar(
        projectName: nombreProj,
        target: _target,
        files: [
          {'name': nombreArchivo, 'content': _ws.codigoActual},
        ],
        cancelPrevious: true,
      );
      if (!mounted) return;
      final rawDiags =
          (res['diagnostics'] as List?) ?? (res['errors'] as List?) ?? const [];
      final diags = rawDiags
          .whereType<Map>()
          .map(
            (e) => DiagnosticoCompilacionIde.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .toList();
      _ws.actualizarDiagnosticos(diags);
      _ws.actualizarNombreProyecto(nombreProj);

      final logTexto = res['log']?.toString() ?? '';
      if (logTexto.trim().isNotEmpty) {
        final lineas = logTexto.trim().split('\n');
        final recorte =
            lineas.length > 40 ? lineas.sublist(lineas.length - 40) : lineas;
        for (final l in recorte) {
          if (l.trim().isNotEmpty) _agregarLog(l);
        }
      }
      final salidaPrograma =
          (res['program_output'] as List?)?.map((e) => e.toString()).toList() ??
              const <String>[];
      for (final linea in salidaPrograma) {
        _agregarLog(linea);
      }
      _agregarLog(
        res['message']?.toString() ??
            (res['success'] == true ? 'Compilado.' : 'Error de compilación.'),
      );
      final proyectos = await _api.listarProyectos();
      if (mounted) setState(() => _proyectos = proyectos);
    } on TimeoutException catch (e) {
      unawaited(_api.cancelarCompilacion(projectName: nombreProj));
      _agregarLog(
        'Tiempo de espera agotado al compilar ($nombreProj): ${e.message ?? 'Future not completed'}. Compilación cancelada.',
      );
    } catch (e) {
      _agregarLog('Error de compilación: $e');
    } finally {
      if (mounted) setState(() => _compilando = false);
    }
  }

  Future<void> _verificarChipEsptool() async {
    if (_verificandoChip) return;
    if (_puertoSeleccionado.isEmpty) {
      _agregarLog('Selecciona o escribe un puerto USB antes de verificar.');
      return;
    }
    setState(() => _verificandoChip = true);
    _agregarLog('Sondeando ESP32 en $_puertoSeleccionado con esptool...');
    try {
      final info = await _api.verificarConexion(_puertoSeleccionado);
      if (!mounted) return;
      setState(() => _infoChip = info);
      _agregarLog(info['message']?.toString() ?? 'Verificación finalizada.');
      if (info['connected'] == true && info['target'] != null) {
        final detected = info['target'].toString();
        setState(() => _target = _normalizarTarget(detected));
        _ws.actualizarHardware(
          target: _target,
          puerto: _puertoSeleccionado,
        );
      }
    } catch (e) {
      _agregarLog('Error sondeando placa: $e');
    } finally {
      if (mounted) setState(() => _verificandoChip = false);
    }
  }

  Future<void> _iniciarFlasheo() async {
    if (_flasheando) return;
    if (_puertoSeleccionado.isEmpty) {
      _agregarLog('Selecciona un puerto USB válido antes de flashear.');
      return;
    }
    final nombreProj = _proyectoCtrl.text.trim().isEmpty
        ? _ws.nombreProyecto
        : _proyectoCtrl.text.trim();
    setState(() {
      _flasheando = true;
      _progresoFlash = 0;
      _etapaFlash = 'CONNECTING';
      _tabController.index = 0;
    });
    _agregarLog(
      'Iniciando flasheo de "$nombreProj" en $_puertoSeleccionado ($_baudrate baud)...',
    );
    final res = await _api.iniciarFlasheo(
      port: _puertoSeleccionado,
      projectName: nombreProj,
      baudrate: _baudrate,
    );
    if (!mounted) return;
    if (res['success'] == true && res['job_id'] != null) {
      _jobIdFlash = res['job_id'].toString();
      _timerFlash?.cancel();
      _timerFlash = Timer.periodic(const Duration(milliseconds: 450), (_) {
        _sondearProgresoFlash();
      });
    } else {
      setState(() => _flasheando = false);
      _agregarLog(res['message']?.toString() ?? 'No se pudo iniciar flasheo.');
    }
  }

  Future<void> _sondearProgresoFlash() async {
    if (_consultandoFlash || _jobIdFlash == null || !mounted) return;
    _consultandoFlash = true;
    try {
      final estado = await _api.consultarFlasheo(_jobIdFlash!);
      if (!mounted) return;
      final prog = (estado['progress'] as num?)?.toInt();
      setState(() {
        if (prog != null) _progresoFlash = prog;
        _etapaFlash = estado['stage']?.toString() ?? _etapaFlash;
      });
      if (estado['done'] == true) {
        _timerFlash?.cancel();
        _timerFlash = null;
        setState(() => _flasheando = false);
        _agregarLog(
          estado['message']?.toString() ??
              (estado['success'] == true
                  ? 'Flasheo terminado.'
                  : 'Flasheo fallido.'),
        );
      }
    } finally {
      _consultandoFlash = false;
    }
  }

  Future<void> _buscarComponentes() async {
    if (_buscandoComponentes) return;
    setState(() => _buscandoComponentes = true);
    try {
      final res = await _api.buscarComponentes(_buscarCompCtrl.text.trim());
      if (!mounted) return;
      if (res['success'] == true) {
        final lista = ((res['components'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        setState(() => _componentes = lista);
      } else {
        _agregarLog(res['error']?.toString() ?? 'Error al buscar componentes.');
      }
    } finally {
      if (mounted) setState(() => _buscandoComponentes = false);
    }
  }

  Future<void> _agregarComponenteAlProyecto(String component) async {
    final nombreProj = _proyectoCtrl.text.trim().isEmpty
        ? _ws.nombreProyecto
        : _proyectoCtrl.text.trim();
    final res = await _api.agregarComponente(
      projectName: nombreProj,
      component: component,
    );
    _agregarLog(
      res['message']?.toString() ??
          res['error']?.toString() ??
          'Operación completada.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    final diags = _ws.diagnosticos;

    return Container(
      color: tokens.lienzo,
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: tokens.superficiePrimaria,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tokens.borde),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.precision_manufacturing,
                      color: tokens.acento,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Configuración de compilación',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: tokens.textoPrimario,
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color:
                            (_idfDisponible ? tokens.exito : tokens.advertencia)
                                .withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: _idfDisponible
                              ? tokens.exito
                              : tokens.advertencia,
                        ),
                      ),
                      child: Text(
                        _estadoSalud,
                        style: TextStyle(
                          color: tokens.textoPrimario,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: _refrescarTodo,
                      tooltip: 'Actualizar estado, puertos y proyectos',
                      icon: Icon(Icons.refresh, color: tokens.acento, size: 18),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 170,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Target',
                            isDense: true,
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isDense: true,
                              isExpanded: true,
                              value: _placas.any((p) => p['id'] == _target)
                                  ? _target
                                  : null,
                              dropdownColor: tokens.superficieSecundaria,
                              style: TextStyle(
                                color: tokens.textoPrimario,
                                fontSize: 12,
                              ),
                              items: _placas
                                  .map(
                                    (p) => DropdownMenuItem<String>(
                                      value: p['id'].toString(),
                                      child: Text(
                                        '${p['name']} (${p['id']})',
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _target = val);
                                  _ws.actualizarHardware(target: val);
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 175,
                        child: InputDecorator(
                          decoration: const InputDecoration(
                            labelText: 'Puerto',
                            isDense: true,
                          ),
                          child: DropdownButtonHideUnderline(
                            child: DropdownButton<String>(
                              isDense: true,
                              isExpanded: true,
                              value: _puertos.any(
                                (p) => p['path'] == _puertoSeleccionado,
                              )
                                  ? _puertoSeleccionado
                                  : null,
                              hint: Text(
                                _puertoSeleccionado.isEmpty
                                    ? 'Puerto USB'
                                    : _puertoSeleccionado,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: tokens.textoSecundario,
                                  fontSize: 12,
                                ),
                              ),
                              dropdownColor: tokens.superficieSecundaria,
                              style: TextStyle(
                                color: tokens.textoPrimario,
                                fontSize: 12,
                              ),
                              items: _puertos
                                  .map(
                                    (p) => DropdownMenuItem<String>(
                                      value: p['path'].toString(),
                                      child: Text(
                                        p['path'].toString(),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  )
                                  .toList(),
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _puertoSeleccionado = val);
                                  _ws.actualizarHardware(puerto: val);
                                }
                              },
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        key: const Key('compilador_btn_compilar'),
                        onPressed: _compilando ? null : _compilarCodigoActivo,
                        icon: _compilando
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.build, size: 16),
                        label: const Text('Compilar Editor'),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        key: const Key('compilador_btn_flashear'),
                        onPressed: _flasheando ? null : _iniciarFlasheo,
                        icon: const Icon(Icons.flash_on, size: 16),
                        label: const Text('Flashear'),
                      ),
                      const SizedBox(width: 8),
                      FilterChip(
                        key: const Key('compilador_chip_avanzadas'),
                        selected: _mostrarAvanzadas,
                        visualDensity: VisualDensity.compact,
                        avatar: Icon(
                          Icons.tune,
                          size: 15,
                          color: _mostrarAvanzadas
                              ? tokens.sobrePrimario
                              : tokens.textoSecundario,
                        ),
                        label: const Text('Opciones avanzadas'),
                        onSelected: (v) =>
                            setState(() => _mostrarAvanzadas = v),
                      ),
                    ],
                  ),
                ),
                if (_mostrarAvanzadas) ...[
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        SizedBox(
                          width: 170,
                          child: TextField(
                            controller: _proyectoCtrl,
                            style: TextStyle(
                              color: tokens.textoPrimario,
                              fontSize: 12,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Proyecto workspace',
                              isDense: true,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 130,
                          child: InputDecorator(
                            decoration: const InputDecoration(
                              labelText: 'Baudios',
                              isDense: true,
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<int>(
                                isDense: true,
                                isExpanded: true,
                                value: _baudrate,
                                dropdownColor: tokens.superficieSecundaria,
                                style: TextStyle(
                                  color: tokens.textoPrimario,
                                  fontSize: 12,
                                ),
                                items: const [115200, 460800, 921600]
                                    .map(
                                      (b) => DropdownMenuItem<int>(
                                        value: b,
                                        child: Text('$b'),
                                      ),
                                    )
                                    .toList(),
                                onChanged: (val) {
                                  if (val != null) {
                                    setState(() => _baudrate = val);
                                  }
                                },
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        OutlinedButton.icon(
                          key: const Key('compilador_btn_verificar_chip'),
                          onPressed:
                              _verificandoChip ? null : _verificarChipEsptool,
                          icon: _verificandoChip
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(Icons.usb, size: 16),
                          label: const Text('Verificar Chip'),
                        ),
                      ],
                    ),
                  ),
                ],
                if (_infoChip != null) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: tokens.superficieSecundaria,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: _infoChip!['connected'] == true
                            ? tokens.exito
                            : tokens.error,
                      ),
                    ),
                    child: Text(
                      _infoChip!['connected'] == true
                          ? 'Chip: ${_infoChip!['chip']} | MAC: ${_infoChip!['mac']} | Target: ${_infoChip!['target']}'
                          : (_infoChip!['message']?.toString() ??
                              'Chip no detectado'),
                      style: TextStyle(
                        color: tokens.textoPrimario,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
                if (_flasheando || _progresoFlash > 0) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: LinearProgressIndicator(
                          value: _progresoFlash / 100.0,
                          color: tokens.acento,
                          backgroundColor: tokens.superficieSecundaria,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '$_etapaFlash $_progresoFlash%',
                        style: TemaIde.estiloTabular(
                          fontSize: 11,
                          color: tokens.textoSecundario,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: tokens.superficiePrimaria,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: tokens.borde),
            ),
            child: TabBar(
              controller: _tabController,
              tabs: [
                Tab(text: 'Diagnósticos (${diags.length}) y Salida'),
                const Tab(text: 'Componentes ESP-IDF'),
                Tab(text: 'Workspace (${_proyectos.length})'),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                _construirTabDiagnosticosYSalida(tokens, diags),
                _construirTabComponentes(tokens),
                _construirTabProyectos(tokens),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _construirTabDiagnosticosYSalida(
    TokensIde tokens,
    List<DiagnosticoCompilacionIde> diags,
  ) {
    final panelDiagnosticos = Material(
      color: tokens.superficiePrimaria,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: tokens.borde),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: diags.isEmpty
            ? Center(
                child: Text(
                  'Sin errores ni advertencias de compilación.',
                  style: TextStyle(
                    color: tokens.textoSecundario,
                    fontSize: 12,
                  ),
                ),
              )
            : ListView.separated(
                itemCount: diags.length,
                separatorBuilder: (_, __) => Divider(color: tokens.borde),
                itemBuilder: (context, index) {
                  final d = diags[index];
                  final color = d.severidad == 'warning'
                      ? tokens.advertencia
                      : d.severidad == 'info'
                          ? tokens.acento
                          : tokens.error;
                  return ListTile(
                    dense: true,
                    leading: Icon(
                      d.severidad == 'warning'
                          ? Icons.warning_amber
                          : Icons.error_outline,
                      color: color,
                      size: 18,
                    ),
                    title: Text(
                      '${d.archivo}:${d.linea}:${d.columna}',
                      style: TextStyle(
                        color: tokens.textoPrimario,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                    ),
                    subtitle: Text(
                      d.mensaje,
                      style: TextStyle(
                        color: tokens.textoSecundario,
                        fontSize: 12,
                      ),
                    ),
                    trailing: const Icon(Icons.open_in_new, size: 16),
                    onTap: () => _ws.irADiagnostico(d),
                  );
                },
              ),
      ),
    );
    final panelLogs = Material(
      color: tokens.superficiePrimaria,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: tokens.borde),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: ListView.builder(
          itemCount: _logs.length,
          itemBuilder: (context, index) {
            return Text(
              _logs[index],
              style: TextStyle(
                color: tokens.textoPrimario,
                fontFamily: 'monospace',
                fontSize: 11,
              ),
            );
          },
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 760) {
          return Row(
            children: [
              Expanded(flex: 2, child: panelDiagnosticos),
              const SizedBox(width: 8),
              Expanded(flex: 3, child: panelLogs),
            ],
          );
        }
        return Column(
          children: [
            Expanded(flex: 2, child: panelDiagnosticos),
            const SizedBox(height: 8),
            Expanded(flex: 3, child: panelLogs),
          ],
        );
      },
    );
  }

  Widget _construirTabComponentes(TokensIde tokens) {
    return Material(
      color: tokens.superficiePrimaria,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: tokens.borde),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _buscarCompCtrl,
                    style: TextStyle(color: tokens.textoPrimario, fontSize: 12),
                    decoration: const InputDecoration(
                      labelText:
                          'Buscar en ESP Component Registry (ej. led_strip, mqtt)',
                      isDense: true,
                    ),
                    onSubmitted: (_) => _buscarComponentes(),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: _buscandoComponentes ? null : _buscarComponentes,
                  icon: const Icon(Icons.search, size: 16),
                  label: const Text('Buscar'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Expanded(
              child: _componentes.isEmpty
                  ? Center(
                      child: Text(
                        'Busca componentes oficiales de Espressif para agregarlos con idf.py add-dependency.',
                        style: TextStyle(
                          color: tokens.textoSecundario,
                          fontSize: 12,
                        ),
                      ),
                    )
                  : ListView.separated(
                      itemCount: _componentes.length,
                      separatorBuilder: (_, __) => Divider(color: tokens.borde),
                      itemBuilder: (context, index) {
                        final comp = _componentes[index];
                        final name = comp['name']?.toString() ?? '';
                        final version = comp['version']?.toString() ?? '';
                        final desc = comp['description']?.toString() ?? '';
                        return ListTile(
                          dense: true,
                          title: Text(
                            version.isNotEmpty ? '$name ($version)' : name,
                            style: TextStyle(
                              color: tokens.textoPrimario,
                              fontWeight: FontWeight.w600,
                              fontSize: 12,
                            ),
                          ),
                          subtitle: Text(
                            desc,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tokens.textoSecundario,
                              fontSize: 11,
                            ),
                          ),
                          trailing: OutlinedButton(
                            onPressed: () => _agregarComponenteAlProyecto(name),
                            child: const Text('Agregar'),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _construirTabProyectos(TokensIde tokens) {
    return Material(
      color: tokens.superficiePrimaria,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: tokens.borde),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: _proyectos.isEmpty
            ? Center(
                child: Text(
                  'Aún no hay proyectos compilados en el workspace.',
                  style: TextStyle(color: tokens.textoSecundario, fontSize: 12),
                ),
              )
            : ListView.separated(
                itemCount: _proyectos.length,
                separatorBuilder: (_, __) => Divider(color: tokens.borde),
                itemBuilder: (context, index) {
                  final proj = _proyectos[index];
                  final nombre = proj['name']?.toString() ?? 'proyecto';
                  final target = proj['target']?.toString() ?? 'sin configurar';
                  final compilado = proj['compiled'] == true;
                  final files = ((proj['files'] as List?) ?? const [])
                      .whereType<Map>()
                      .toList();
                  return ExpansionTile(
                    title: Text(
                      '$nombre ($target)',
                      style: TextStyle(
                        color: tokens.textoPrimario,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    subtitle: Text(
                      compilado
                          ? 'Compilado listo para flashear'
                          : 'Sin build/',
                      style: TextStyle(
                        color:
                            compilado ? tokens.exito : tokens.textoSecundario,
                        fontSize: 11,
                      ),
                    ),
                    children: files.map((f) {
                      final fname = f['name']?.toString() ?? 'main.c';
                      final fcontent = f['content']?.toString() ?? '';
                      return ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.description_outlined,
                          color: tokens.acento,
                          size: 16,
                        ),
                        title: Text(
                          fname,
                          style: TextStyle(
                            color: tokens.textoPrimario,
                            fontSize: 12,
                          ),
                        ),
                        trailing: TextButton(
                          onPressed: () {
                            _ws.abrirDocumento(
                              ruta: '${proj['path']}/main/$fname',
                              contenido: fcontent,
                              nombreProyecto: nombre,
                              rutaProyecto: proj['path']?.toString(),
                            );
                            _ws.navegarA('editor');
                          },
                          child: const Text('Abrir en Editor'),
                        ),
                      );
                    }).toList(),
                  );
                },
              ),
      ),
    );
  }
}

import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:ide_core/ide_core.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../servicios/api_sketch.dart';

class VistaPrincipal extends StatefulWidget {
  const VistaPrincipal({
    super.key,
    required this.api,
    this.espacioTrabajo,
  });

  final ApiSketch api;
  final EstadoEspacioTrabajoIde? espacioTrabajo;

  @override
  State<VistaPrincipal> createState() => _VistaPrincipalState();
}

class _VistaPrincipalState extends State<VistaPrincipal> {
  final TextEditingController _rutaController = TextEditingController();

  Timer? _temporizador;
  bool _ocupado = false;
  bool _consultandoTarea = false;

  String _estado = 'Sin compilaciones';
  String? _taskId;
  String? _error;

  Map<String, dynamic>? _resultado;

  bool _cargandoArchivos = false;
  String? _errorArchivos;
  List<Map<String, dynamic>> _archivosProyecto = [];

  EstadoEspacioTrabajoIde get _workspace =>
      widget.espacioTrabajo ?? estadoEspacioTrabajoGlobal;

  @override
  void initState() {
    super.initState();
    final rutaInicial = _workspace.rutaProyecto;
    if (rutaInicial != null && rutaInicial.isNotEmpty) {
      _rutaController.text = rutaInicial;
    }
  }

  Future<void> _explorarArchivos() async {
    final ruta = _rutaController.text.trim();

    if (ruta.isEmpty) {
      _mostrarMensaje('Introduce la ruta del proyecto ESP-IDF.');
      return;
    }

    setState(() {
      _cargandoArchivos = true;
      _errorArchivos = null;
      _archivosProyecto = [];
    });

    try {
      final respuesta = await widget.api.consultarArchivos(projectPath: ruta);
      final items = respuesta['items'];

      if (!mounted) return;

      setState(() {
        _archivosProyecto = items is List
            ? items
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
        _cargandoArchivos = false;
      });
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _cargandoArchivos = false;
        _errorArchivos = e.toString();
      });
    }
  }

  Future<void> _abrirArchivoEnEditor(String rutaArchivo) async {
    try {
      final resp = await http
          .post(
            Uri.parse('${widget.api.baseUrl}/archivo/abrir'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'filepath': rutaArchivo}),
          )
          .timeout(const Duration(seconds: 10));
      if (!mounted) return;
      if (resp.statusCode == 200) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        if (d['success'] == true) {
          _workspace.abrirDocumento(
            ruta: rutaArchivo,
            contenido: d['content']?.toString() ?? '',
            rutaProyecto: _rutaController.text.trim(),
          );
          _workspace.navegarA('editor');
          _mostrarMensaje(
              'Archivo abierto en el Editor: ${rutaArchivo.split(RegExp(r'[\\/]')).last}');
          return;
        }
      }
      _mostrarMensaje('No se pudo abrir el archivo $rutaArchivo');
    } catch (e) {
      if (mounted) {
        _mostrarMensaje('Error al abrir archivo: $e');
      }
    }
  }

  Future<void> _compilarEditorActual() async {
    if (_ocupado) return;
    setState(() {
      _ocupado = true;
      _estado = 'Compilando código del Editor...';
      _error = null;
      _resultado = null;
    });
    try {
      final d = await widget.api.compilarCodigo(
        codigo: _workspace.codigoActual,
        nombreProyecto: _workspace.nombreProyecto,
        nombreArchivo: _workspace.nombreArchivoActual,
        target: _workspace.targetIdfSeleccionado,
      );
      if (!mounted) return;
      final ok = d['success'] == true;
      setState(() {
        _ocupado = false;
        _estado = ok ? 'completed' : 'failed';
        _resultado = d;
        _error = ok ? null : d['result_summary']?.toString();
      });
      _workspace.registrarLog(
        d['result_summary']?.toString() ?? 'Compilación Sketch finalizada.',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _ocupado = false;
        _estado = 'Error';
        _error = e.toString();
      });
    }
  }

  @override
  void dispose() {
    _temporizador?.cancel();
    _rutaController.dispose();
    super.dispose();
  }

  Future<void> _iniciarCompilacion() async {
    final ruta = _rutaController.text.trim();

    if (ruta.isEmpty) {
      _mostrarMensaje('Introduce la ruta del proyecto ESP-IDF.');
      return;
    }

    _temporizador?.cancel();

    setState(() {
      _ocupado = true;
      _estado = 'Iniciando compilacion...';
      _taskId = null;
      _error = null;
      _resultado = null;
    });

    try {
      final respuesta = await widget.api.iniciarCompilacion(
        projectPath: ruta,
        target: _workspace.targetIdfSeleccionado,
      );

      if (!mounted) return;

      final id = respuesta['task_id']?.toString();

      if (id == null || id.isEmpty) {
        throw Exception('El backend no devolvio el identificador de tarea.');
      }

      setState(() {
        _taskId = id;
        _estado = respuesta['status']?.toString() ?? 'pending';
      });

      await _consultarTarea();

      if (mounted && _ocupado) {
        _temporizador = Timer.periodic(
          const Duration(seconds: 2),
          (_) => _consultarTarea(),
        );
      }
    } catch (e) {
      if (!mounted) return;

      setState(() {
        _ocupado = false;
        _estado = 'Error';
        _error = e.toString();
      });
    }
  }

  Future<void> _consultarTarea() async {
    final id = _taskId;
    if (id == null || _consultandoTarea) return;
    _consultandoTarea = true;

    try {
      final respuesta = await widget.api.consultarTarea(id);

      if (!mounted) return;

      final estado = respuesta['status']?.toString() ?? 'desconocido';
      final resultado = respuesta['result'];

      setState(() {
        _estado = estado;
        _error = respuesta['error']?.toString();
        _resultado =
            resultado is Map ? Map<String, dynamic>.from(resultado) : null;
      });

      if (estado == 'completed' || estado == 'failed') {
        _temporizador?.cancel();

        setState(() {
          _ocupado = false;
        });
      }
    } catch (e) {
      if (!mounted) return;

      _temporizador?.cancel();

      setState(() {
        _ocupado = false;
        _estado = 'Error de consulta';
        _error = e.toString();
      });
    } finally {
      _consultandoTarea = false;
    }
  }

  Future<void> _descargarBinario(String nombreArchivo) async {
    final id = _taskId;

    if (id == null) {
      _mostrarMensaje('No hay una tarea de compilacion disponible.');
      return;
    }

    final uri = Uri.parse(
      '${widget.api.baseUrl}/sketch/tareas/'
      '${Uri.encodeComponent(id)}/binarios/'
      '${Uri.encodeComponent(nombreArchivo)}',
    );

    try {
      final abierto = await launchUrl(uri, mode: LaunchMode.platformDefault);

      if (!abierto && mounted) {
        _mostrarMensaje('No se pudo abrir la descarga.');
      }
    } catch (e) {
      if (mounted) {
        _mostrarMensaje('Error al descargar: $e');
      }
    }
  }

  void _mostrarMensaje(String mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(mensaje)));
  }

  Color _colorEstado(TokensIde tokens) {
    switch (_estado) {
      case 'completed':
        return tokens.exito;
      case 'failed':
      case 'Error':
      case 'Error de consulta':
        return tokens.error;
      case 'running':
      case 'pending':
      case 'Iniciando compilacion...':
      case 'Compilando código del Editor...':
        return tokens.advertencia;
      default:
        return tokens.textoSecundario;
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    final color = _colorEstado(tokens);
    final archivosBinarios = _resultado?['bin_files'] is List
        ? (_resultado!['bin_files'] as List)
            .map((archivo) => archivo.toString())
            .toList()
        : <String>[];

    return Container(
      color: tokens.fondo,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 950),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.code, size: 30, color: tokens.primario),
                    const SizedBox(width: 12),
                    Text(
                      'Sketch y Proyectos ESP-IDF',
                      style: Theme.of(context).textTheme.headlineMedium,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Gestion de proyectos, exploracion y compilacion con ESP-IDF (${_workspace.targetIdfSeleccionado})',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Proyecto ESP-IDF',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Introduce la ruta local del proyecto o compila directamente el código activo del Editor.',
                          style: TextStyle(color: tokens.textoSecundario),
                        ),
                        const SizedBox(height: 16),
                        TextField(
                          controller: _rutaController,
                          enabled: !_ocupado,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                            prefixIcon: Icon(Icons.folder_open),
                            hintText: r'C:\proyectos\mi_proyecto',
                          ),
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 10,
                          children: [
                            FilledButton.icon(
                              onPressed: _ocupado ? null : _iniciarCompilacion,
                              icon: const Icon(Icons.build),
                              label: const Text('Compilar carpeta ESP-IDF'),
                            ),
                            ElevatedButton.icon(
                              onPressed:
                                  _ocupado ? null : _compilarEditorActual,
                              icon: const Icon(Icons.play_arrow),
                              label: const Text(
                                  'Compilar código activo del Editor'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Explorador del proyecto',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed:
                                _cargandoArchivos ? null : _explorarArchivos,
                            icon: _cargandoArchivos
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.folder_open),
                            label: Text(
                              _cargandoArchivos
                                  ? 'Explorando proyecto...'
                                  : 'Explorar archivos',
                            ),
                          ),
                        ),
                        if (_errorArchivos != null) ...[
                          const SizedBox(height: 12),
                          Text(
                            _errorArchivos!,
                            style: TextStyle(color: tokens.error),
                          ),
                        ],
                        if (_archivosProyecto.isNotEmpty) ...[
                          const Divider(height: 24),
                          Text(
                            '${_archivosProyecto.length} elementos encontrados (clic en un archivo fuente para abrirlo en el Editor)',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 8),
                          ListView.builder(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: _archivosProyecto.length,
                            itemBuilder: (context, i) {
                              final archivo = _archivosProyecto[i];
                              final esDir = archivo['type'] == 'directory';
                              final nombre = archivo['name']?.toString() ?? '';
                              final ruta = archivo['path']?.toString() ?? '';
                              final abrible = !esDir &&
                                  (nombre.endsWith('.c') ||
                                      nombre.endsWith('.cpp') ||
                                      nombre.endsWith('.h') ||
                                      nombre.endsWith('.hpp') ||
                                      nombre.endsWith('.txt') ||
                                      nombre.endsWith('.json'));
                              return ListTile(
                                dense: true,
                                leading: Icon(
                                  esDir
                                      ? Icons.folder
                                      : Icons.insert_drive_file_outlined,
                                  color: esDir
                                      ? tokens.advertencia
                                      : tokens.primario,
                                ),
                                title: Text(nombre),
                                subtitle: Text(ruta),
                                trailing: archivo['type'] == 'file'
                                    ? Text(
                                        '${((archivo['size'] as num?) ?? 0) ~/ 1024} KB',
                                        style: TemaIde.estiloTabular(
                                          fontSize: 11,
                                          color: tokens.textoSecundario,
                                        ),
                                      )
                                    : null,
                                onTap: abrible && ruta.isNotEmpty
                                    ? () => _abrirArchivoEnEditor(ruta)
                                    : null,
                              );
                            },
                          ),
                        ],
                        if (!_cargandoArchivos &&
                            _errorArchivos == null &&
                            _archivosProyecto.isEmpty)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'Introduce un proyecto y pulsa Explorar archivos.',
                              style: TextStyle(color: tokens.textoSecundario),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Estado de compilacion',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Icon(
                              _ocupado
                                  ? Icons.sync
                                  : _estado == 'completed'
                                      ? Icons.check_circle
                                      : _estado == 'failed'
                                          ? Icons.error
                                          : Icons.info_outline,
                              color: color,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _estado,
                                style: TextStyle(
                                  color: color,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            if (_ocupado)
                              const SizedBox(
                                width: 20,
                                height: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              ),
                          ],
                        ),
                        if (_taskId != null) ...[
                          const SizedBox(height: 12),
                          SelectableText('ID de tarea: $_taskId'),
                        ],
                        if (_error != null && _error!.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          Text(
                            'Error',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: tokens.error,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SelectableText(_error!),
                        ],
                      ],
                    ),
                  ),
                ),
                if (_resultado != null) ...[
                  if (archivosBinarios.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Archivos generados',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                            const SizedBox(height: 12),
                            for (final ruta in archivosBinarios)
                              ListTile(
                                leading: Icon(
                                  Icons.insert_drive_file_outlined,
                                  color: tokens.primario,
                                ),
                                title: Text(ruta.split(RegExp(r'[\\/]')).last),
                                subtitle: SelectableText(ruta),
                                trailing: IconButton(
                                  tooltip: 'Descargar binario',
                                  icon: const Icon(Icons.download),
                                  onPressed: () => _descargarBinario(
                                    ruta.split(RegExp(r'[\\/]')).last,
                                  ),
                                ),
                                dense: true,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Resultado de compilacion',
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                          const SizedBox(height: 12),
                          SelectableText(
                            const JsonEncoder.withIndent('  ')
                                .convert(_resultado),
                            style: TemaIde.estiloTabular(
                              fontSize: 12,
                              color: tokens.textoPrimario,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

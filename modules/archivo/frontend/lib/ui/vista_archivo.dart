// Archivo: modules/archivo/frontend/lib/ui/vista_archivo.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import '../api_archivo.dart';

/// Vista del modulo Archivo: gestion de documentos reales, recientes y sketchbook sincronizados con el Editor.
class VistaArchivo extends StatefulWidget {
  const VistaArchivo({
    super.key,
    required this.api,
    this.espacioTrabajo,
  });

  final ApiArchivo api;
  final EstadoEspacioTrabajoIde? espacioTrabajo;

  @override
  State<VistaArchivo> createState() => _VistaArchivoState();
}

class _VistaArchivoState extends State<VistaArchivo> {
  List<String> _recientes = const [];
  List<Map<String, dynamic>> _proyectosSketchbook = const [];
  bool _cargando = false;

  EstadoEspacioTrabajoIde get _workspace =>
      widget.espacioTrabajo ?? estadoEspacioTrabajoGlobal;

  @override
  void initState() {
    super.initState();
    _cargarSubmenus();
  }

  Future<void> _cargarSubmenus() async {
    setState(() => _cargando = true);
    final r = await widget.api.obtenerSubmenus();
    if (!mounted) return;
    setState(() => _cargando = false);
    if (!r.ok) {
      _mostrarSnack('Recientes/Sketchbook (offline): ${r.error}',
          esError: false);
      return;
    }
    final data = r.data ?? const <String, dynamic>{};
    final meta = data['metadata'] as Map<String, dynamic>? ?? const {};
    final recientesRaw = (meta['recent_files'] as List?) ??
        (data['files'] as List?) ??
        const <dynamic>[];
    final proyectosRaw =
        (meta['sketchbook_projects'] as List?) ?? const <dynamic>[];
    setState(() {
      _recientes = recientesRaw.map((e) => e.toString()).toList();
      _proyectosSketchbook = proyectosRaw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    });
  }

  void _mostrarSnack(String mensaje, {bool esError = false}) {
    if (!mounted) return;
    final tokens = TokensIde.of(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          mensaje,
          style: TextStyle(color: tokens.sobrePrimario),
        ),
        backgroundColor: esError ? tokens.error : tokens.exito,
      ),
    );
  }

  Future<String?> _pedirTexto({
    required String titulo,
    required String etiqueta,
    required String sugerencia,
    String valorInicial = '',
  }) async {
    final ctrl = TextEditingController(text: valorInicial);
    try {
      return await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(titulo, style: const TextStyle(fontSize: 15)),
          content: SizedBox(
            width: 440,
            child: TextField(
              controller: ctrl,
              autofocus: true,
              decoration: InputDecoration(
                labelText: etiqueta,
                hintText: sugerencia,
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              onSubmitted: (_) {
                final v = ctrl.text.trim();
                if (v.isNotEmpty) Navigator.of(ctx).pop(v);
              },
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () {
                final v = ctrl.text.trim();
                if (v.isNotEmpty) Navigator.of(ctx).pop(v);
              },
              child: const Text('Aceptar'),
            ),
          ],
        ),
      );
    } finally {
      ctrl.dispose();
    }
  }

  Future<void> _accionNuevoSketch() async {
    final r = await widget.api.nuevoSketch();
    if (!mounted) return;
    final contenido = r.ok
        ? (r.data?['content']?.toString() ??
            EstadoEspacioTrabajoIde.plantillaEspIdfPredeterminada)
        : EstadoEspacioTrabajoIde.plantillaEspIdfPredeterminada;
    _workspace.nuevoDocumento(contenido: contenido);
    _workspace
        .registrarLog('Nuevo proyecto ESP-IDF inicializado en el Editor.');
    _workspace.navegarA('editor');
    _mostrarSnack('Nuevo sketch creado y cargado en el Editor.');
  }

  Future<void> _accionAbrirArchivo([String? rutaDirecta]) async {
    final ruta = rutaDirecta ??
        await ServicioExploradorNativo.seleccionarArchivoAbrir(
          context: context,
          titulo: 'Abrir archivo fuente',
          directorioInicial: _workspace.rutaProyecto,
          dialogoRespaldo: () => _pedirTexto(
            titulo: 'Abrir archivo fuente',
            etiqueta: 'Ruta del archivo (.c, .cpp, .h, .ino)',
            sugerencia: r'C:\proyectos\mi_sketch\main\main.c',
            valorInicial: _workspace.rutaArchivoActual ?? '',
          ),
        );
    if (ruta == null || ruta.trim().isEmpty) return;

    final rutaLimpia = ruta.trim();
    final r = await widget.api.abrirArchivo(filepath: rutaLimpia);
    if (!mounted) return;
    if (r.ok && r.data?['success'] != false) {
      final contenido = r.data?['content']?.toString() ?? '';
      final archivos = (r.data?['files'] as List?) ?? const [];
      final rutaResuelta =
          archivos.isNotEmpty ? archivos.first.toString() : rutaLimpia;

      _workspace.abrirDocumento(ruta: rutaResuelta, contenido: contenido);
      _workspace.registrarLog('Archivo cargado en Editor: $rutaResuelta');
      await _cargarSubmenus();
      if (!mounted) return;
      _workspace.navegarA('editor');
      _mostrarSnack('Archivo cargado en el Editor.');
      return;
    }

    final contenidoLocal =
        await ServicioExploradorNativo.leerContenidoRespaldoLocal(rutaLimpia);
    if (!mounted) return;
    if (contenidoLocal != null) {
      _workspace.abrirDocumento(ruta: rutaLimpia, contenido: contenidoLocal);
      _workspace.registrarLog('Archivo local cargado en Editor: $rutaLimpia');
      _workspace.navegarA('editor');
      _mostrarSnack('Archivo local cargado en el Editor.');
      return;
    }

    final err =
        r.data?['errors'] is List && (r.data!['errors'] as List).isNotEmpty
            ? (r.data!['errors'] as List).join(', ')
            : (r.error ?? r.data?['result'] ?? 'No se pudo abrir el archivo');
    _mostrarSnack('Abrir archivo: $err', esError: true);
  }

  Future<bool> _accionGuardar({bool forzarGuardarComo = false}) async {
    String? ruta = _workspace.rutaArchivoActual;
    if (forzarGuardarComo || ruta == null || ruta.trim().isEmpty) {
      ruta = await ServicioExploradorNativo.seleccionarRutaGuardarComo(
        context: context,
        titulo: forzarGuardarComo ? 'Guardar como' : 'Guardar archivo',
        nombreSugerido: _workspace.nombreArchivoActual,
        directorioInicial: _workspace.rutaProyecto,
        dialogoRespaldo: () => _pedirTexto(
          titulo: forzarGuardarComo ? 'Guardar como' : 'Guardar archivo',
          etiqueta: 'Ruta destino del archivo',
          sugerencia: r'datos\sketchbook\mi_proyecto\main.c',
          valorInicial: _workspace.rutaArchivoActual ??
              'datos/sketchbook/${_workspace.nombreProyecto}/${_workspace.nombreArchivoActual}',
        ),
      );
      if (ruta == null || ruta.trim().isEmpty) return false;
    }

    final rutaLimpia = ruta.trim();
    final r = forzarGuardarComo
        ? await widget.api.guardarComo(
            filepath: rutaLimpia,
            content: _workspace.codigoActual,
            createProjectFolder: false,
          )
        : await widget.api.guardarArchivo(
            filepath: rutaLimpia,
            content: _workspace.codigoActual,
          );
    if (!mounted) return false;
    if (r.ok && r.data?['success'] != false) {
      final files = (r.data?['files'] as List?) ?? const [];
      final rutaFinal = files.isNotEmpty ? files.first.toString() : rutaLimpia;
      _workspace.marcarGuardado(rutaFinal);
      _workspace.registrarLog('Archivo guardado en: $rutaFinal');
      _mostrarSnack('Guardado: ${rutaFinal.split(RegExp(r'[\\/]')).last}');
      await _cargarSubmenus();
      return true;
    }

    final guardadoLocal =
        await ServicioExploradorNativo.escribirContenidoRespaldoLocal(
      rutaLimpia,
      _workspace.codigoActual,
    );
    if (!mounted) return false;
    if (guardadoLocal) {
      _workspace.marcarGuardado(rutaLimpia);
      _workspace.registrarLog('Archivo guardado localmente en: $rutaLimpia');
      _mostrarSnack('Guardado: ${rutaLimpia.split(RegExp(r'[\\/]')).last}');
      return true;
    }

    _mostrarSnack(
      'Error al guardar: ${r.error ?? r.data?['result'] ?? 'desconocido'}',
      esError: true,
    );
    return false;
  }

  Future<void> _accionCerrarAplicacion() async {
    await ServicioExploradorNativo.confirmarYCerrarAplicacion(
      context,
      workspace: _workspace,
      guardarCambios: () => _accionGuardar(),
      antesDeCerrar: _accionCerrar,
    );
  }

  Future<void> _accionNuevoArchivoEnProyecto() async {
    final nombre = await _pedirTexto(
      titulo: 'Nuevo archivo en proyecto',
      etiqueta: 'Nombre de archivo (ej. sensor.c, sensor.h)',
      sugerencia: 'sensor.c',
    );
    if (nombre == null || nombre.trim().isEmpty) return;

    final r = await widget.api.crearArchivoEnProyecto(
      filename: nombre.trim(),
      projectDir: _workspace.rutaProyecto,
      content: '// Archivo ${nombre.trim()}\n',
    );
    if (!mounted) return;
    if (!r.ok || r.data?['success'] == false) {
      _mostrarSnack(
        'No se pudo crear archivo: ${r.data?['errors'] ?? r.error}',
        esError: true,
      );
      return;
    }
    final files = (r.data?['files'] as List?) ?? const [];
    final rutaCreada =
        files.isNotEmpty ? files.first.toString() : nombre.trim();
    _workspace.abrirDocumento(
      ruta: rutaCreada,
      contenido: r.data?['content']?.toString() ?? '// ${nombre.trim()}\n',
    );
    _workspace.navegarA('editor');
    _mostrarSnack('Archivo ${nombre.trim()} creado y abierto en Editor.');
  }

  Future<void> _accionRecargar() async {
    final ruta = _workspace.rutaArchivoActual;
    if (ruta == null || ruta.isEmpty) {
      _mostrarSnack('Guarda o abre un archivo antes de recargar.',
          esError: true);
      return;
    }
    final r = await widget.api.recargarSketch(filepath: ruta);
    if (!mounted) return;
    if (!r.ok || r.data?['success'] == false) {
      _mostrarSnack('Recargar: ${r.error ?? r.data?['result']}', esError: true);
      return;
    }
    _workspace.abrirDocumento(
      ruta: ruta,
      contenido: r.data?['content']?.toString() ?? _workspace.codigoActual,
    );
    _mostrarSnack('Archivo recargado desde disco.');
  }

  Future<void> _accionCerrar() async {
    final ruta = _workspace.rutaArchivoActual ?? '';
    await widget.api.cerrarSketch(filepath: ruta);
    if (!mounted) return;
    _workspace.nuevoDocumento();
    _mostrarSnack('Documento cerrado; editor reiniciado a plantilla base.');
  }

  Future<void> _accionInfoSketch() async {
    final ruta = _workspace.rutaArchivoActual;
    if (ruta == null || ruta.isEmpty) {
      _mostrarSnack(
        'Documento en memoria (${_workspace.nombreArchivoActual}, '
        '${_workspace.codigoActual.length} caracteres).',
      );
      return;
    }
    final r = await widget.api.obtenerInfoSketch(filepath: ruta);
    if (!mounted) return;
    if (!r.ok) {
      _mostrarSnack('Info sketch: ${r.error}', esError: true);
      return;
    }
    _mostrarSnack(
      'Archivo: $ruta (${r.data?['size_bytes'] ?? r.data?['lines'] ?? 'OK'})',
    );
  }

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    return AnimatedBuilder(
      animation: _workspace,
      builder: (context, _) {
        return Container(
          color: tokens.fondo,
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.folder_open, color: tokens.primario),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Gestor de Archivos y Proyectos',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: _cargarSubmenus,
                            icon: const Icon(Icons.refresh, size: 16),
                            label: const Text('Actualizar'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'Documento activo: ${_workspace.nombreArchivoActual}'
                        '${_workspace.tieneCambiosSinGuardar ? " (sin guardar)" : ""}'
                        '${_workspace.rutaArchivoActual != null ? " — ${_workspace.rutaArchivoActual}" : " (en memoria)"}',
                        style: TemaIde.estiloTabular(
                          fontSize: 12,
                          color: tokens.textoSecundario,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          FilledButton.icon(
                            key: const Key('archivo_btn_nuevo'),
                            onPressed: _accionNuevoSketch,
                            icon: const Icon(Icons.description, size: 16),
                            label: const Text('Nuevo sketch'),
                          ),
                          ElevatedButton.icon(
                            key: const Key('archivo_btn_abrir'),
                            onPressed: () => _accionAbrirArchivo(),
                            icon: const Icon(Icons.folder_open, size: 16),
                            label: const Text('Abrir archivo'),
                          ),
                          ElevatedButton.icon(
                            key: const Key('archivo_btn_guardar'),
                            onPressed: () => _accionGuardar(),
                            icon: const Icon(Icons.save, size: 16),
                            label: const Text('Guardar'),
                          ),
                          ElevatedButton.icon(
                            key: const Key('archivo_btn_guardar_como'),
                            onPressed: () =>
                                _accionGuardar(forzarGuardarComo: true),
                            icon: const Icon(Icons.save_as, size: 16),
                            label: const Text('Guardar como...'),
                          ),
                          PopupMenuButton<String>(
                            key: const Key('archivo_menu_mas'),
                            tooltip: 'Más acciones sobre el archivo',
                            onSelected: (accion) async {
                              switch (accion) {
                                case 'nuevo_en_proyecto':
                                  await _accionNuevoArchivoEnProyecto();
                                  break;
                                case 'guardar_como':
                                  await _accionGuardar(forzarGuardarComo: true);
                                  break;
                                case 'recargar':
                                  await _accionRecargar();
                                  break;
                                case 'info':
                                  await _accionInfoSketch();
                                  break;
                                case 'limpiar_recientes':
                                  final r = await widget.api.limpiarRecientes();
                                  if (!mounted) return;
                                  if (r.ok) {
                                    setState(() => _recientes = const []);
                                    _mostrarSnack(
                                        'Lista de recientes limpiada.');
                                  }
                                  break;
                                case 'cerrar':
                                  await _accionCerrar();
                                  break;
                                case 'cerrar_app':
                                  await _accionCerrarAplicacion();
                                  break;
                              }
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(
                                value: 'nuevo_en_proyecto',
                                child: Text('Nuevo archivo en proyecto'),
                              ),
                              PopupMenuItem(
                                value: 'guardar_como',
                                child: Text('Guardar como...'),
                              ),
                              PopupMenuItem(
                                value: 'recargar',
                                child: Text('Recargar desde disco'),
                              ),
                              PopupMenuItem(
                                value: 'info',
                                child: Text('Información del sketch'),
                              ),
                              PopupMenuItem(
                                value: 'limpiar_recientes',
                                child: Text('Limpiar recientes'),
                              ),
                              PopupMenuDivider(),
                              PopupMenuItem(
                                value: 'cerrar',
                                child: Text('Cerrar documento'),
                              ),
                              PopupMenuItem(
                                value: 'cerrar_app',
                                child: Text('Cerrar aplicación'),
                              ),
                            ],
                            child: IgnorePointer(
                              child: OutlinedButton.icon(
                                onPressed: () {},
                                icon: const Icon(Icons.more_horiz, size: 16),
                                label: const Text('Más acciones'),
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const Key('archivo_btn_cerrar_app'),
                            onPressed: _accionCerrarAplicacion,
                            icon: const Icon(Icons.exit_to_app, size: 16),
                            label: const Text('Cerrar aplicación'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final cardRecientes = Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Archivos recientes (${_recientes.length})',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: _cargando
                                  ? const Center(
                                      child: CircularProgressIndicator())
                                  : _recientes.isEmpty
                                      ? Center(
                                          child: Text(
                                            'Sin archivos recientes.\nUsa "Abrir archivo" o "Guardar como".',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: tokens.textoSecundario,
                                            ),
                                          ),
                                        )
                                      : ListView.builder(
                                          itemCount: _recientes.length,
                                          itemBuilder: (context, i) {
                                            final ruta = _recientes[i];
                                            return ListTile(
                                              dense: true,
                                              leading: Icon(
                                                Icons.description,
                                                color: tokens.primario,
                                              ),
                                              title: Text(
                                                ruta
                                                    .split(RegExp(r'[\\/]'))
                                                    .last,
                                              ),
                                              subtitle: Text(
                                                ruta,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              trailing: const Icon(
                                                Icons.open_in_new,
                                                size: 16,
                                              ),
                                              onTap: () =>
                                                  _accionAbrirArchivo(ruta),
                                            );
                                          },
                                        ),
                            ),
                          ],
                        ),
                      ),
                    );
                    final cardSketchbook = Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Proyectos en Sketchbook (${_proyectosSketchbook.length})',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 8),
                            Expanded(
                              child: _proyectosSketchbook.isEmpty
                                  ? Center(
                                      child: Text(
                                        'Sin proyectos guardados en sketchbook aún.',
                                        textAlign: TextAlign.center,
                                        style: TextStyle(
                                          color: tokens.textoSecundario,
                                        ),
                                      ),
                                    )
                                  : ListView.builder(
                                      itemCount: _proyectosSketchbook.length,
                                      itemBuilder: (context, i) {
                                        final p = _proyectosSketchbook[i];
                                        final nombre =
                                            p['name']?.toString() ?? 'Proyecto';
                                        final ruta =
                                            p['main_file']?.toString() ??
                                                p['path']?.toString() ??
                                                '';
                                        return ListTile(
                                          dense: true,
                                          leading: Icon(
                                            Icons.folder,
                                            color: tokens.secundario,
                                          ),
                                          title: Text(nombre),
                                          subtitle: Text(
                                            ruta,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                          onTap: ruta.isNotEmpty
                                              ? () => _accionAbrirArchivo(ruta)
                                              : null,
                                        );
                                      },
                                    ),
                            ),
                          ],
                        ),
                      ),
                    );
                    if (constraints.maxWidth >= 720) {
                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: cardRecientes),
                          const SizedBox(width: 12),
                          Expanded(child: cardSketchbook),
                        ],
                      );
                    }
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: cardRecientes),
                        const SizedBox(height: 10),
                        Expanded(child: cardSketchbook),
                      ],
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

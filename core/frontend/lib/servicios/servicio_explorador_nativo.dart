// Archivo: core/frontend/lib/servicios/servicio_explorador_nativo.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../nucleo/estado_espacio_trabajo.dart';
import 'explorador_plataforma_stub.dart'
    if (dart.library.io) 'explorador_plataforma_io.dart' as impl;

/// Servicio puente hacia el explorador de archivos y cierre de ventana del SO anfitrion.
class ServicioExploradorNativo {
  static const MethodChannel canal =
      MethodChannel('ide_esp32/sistema_anfitrion');

  /// Bloqueo anti-reentrancia para evitar dialogos modales nativos concurrentes.
  static bool _dialogoActivo = false;

  /// Hooks opcionales para pruebas automatizadas de UI.
  static Future<String?> Function()? selectorAbrirPrueba;
  static Future<String?> Function(String nombreSugerido)? selectorGuardarPrueba;
  static Future<bool> Function()? interceptorCerrarAppPrueba;

  static void limpiarHooksPrueba() {
    selectorAbrirPrueba = null;
    selectorGuardarPrueba = null;
    interceptorCerrarAppPrueba = null;
    _dialogoActivo = false;
  }

  /// Abre el selector nativo de archivos o cae al respaldo multiplataforma si no hay runner nativo.
  static Future<String?> seleccionarArchivoAbrir({
    required BuildContext context,
    String titulo = 'Abrir archivo',
    String? directorioInicial,
    Future<String?> Function()? dialogoRespaldo,
  }) async {
    if (_dialogoActivo) return null;
    _dialogoActivo = true;
    try {
      if (selectorAbrirPrueba != null) {
        return await selectorAbrirPrueba!();
      }
      try {
        final dynamic resp = await canal.invokeMethod<dynamic>(
          'abrirArchivo',
          <String, dynamic>{
            'titulo': titulo,
            if (directorioInicial != null &&
                directorioInicial.trim().isNotEmpty)
              'directorioInicial': directorioInicial.trim(),
          },
        );
        if (resp is Map) {
          if (resp['cancelado'] == true) return null;
          final ruta = resp['ruta']?.toString().trim();
          return (ruta != null && ruta.isNotEmpty) ? ruta : null;
        }
      } on MissingPluginException {
        final cli = await impl.seleccionarAbrirCli(
          titulo: titulo,
          directorioInicial: directorioInicial,
        );
        if (cli != null) return cli;
      } on PlatformException {
        final cli = await impl.seleccionarAbrirCli(
          titulo: titulo,
          directorioInicial: directorioInicial,
        );
        if (cli != null) return cli;
      }
      if (!context.mounted) return null;
      return await dialogoRespaldo?.call();
    } finally {
      _dialogoActivo = false;
    }
  }

  /// Abre el selector nativo "Guardar como" permitiendo definir carpeta y nombre del archivo.
  static Future<String?> seleccionarRutaGuardarComo({
    required BuildContext context,
    String titulo = 'Guardar como',
    required String nombreSugerido,
    String? directorioInicial,
    Future<String?> Function()? dialogoRespaldo,
  }) async {
    if (_dialogoActivo) return null;
    _dialogoActivo = true;
    try {
      if (selectorGuardarPrueba != null) {
        return await selectorGuardarPrueba!(nombreSugerido);
      }
      try {
        final dynamic resp = await canal.invokeMethod<dynamic>(
          'guardarArchivoComo',
          <String, dynamic>{
            'titulo': titulo,
            'nombreSugerido': nombreSugerido,
            if (directorioInicial != null &&
                directorioInicial.trim().isNotEmpty)
              'directorioInicial': directorioInicial.trim(),
          },
        );
        if (resp is Map) {
          if (resp['cancelado'] == true) return null;
          final ruta = resp['ruta']?.toString().trim();
          return (ruta != null && ruta.isNotEmpty) ? ruta : null;
        }
      } on MissingPluginException {
        final cli = await impl.seleccionarGuardarCli(
          titulo: titulo,
          nombreSugerido: nombreSugerido,
          directorioInicial: directorioInicial,
        );
        if (cli != null) return cli;
      } on PlatformException {
        final cli = await impl.seleccionarGuardarCli(
          titulo: titulo,
          nombreSugerido: nombreSugerido,
          directorioInicial: directorioInicial,
        );
        if (cli != null) return cli;
      }
      if (!context.mounted) return null;
      return await dialogoRespaldo?.call();
    } finally {
      _dialogoActivo = false;
    }
  }

  static Future<String?> leerContenidoRespaldoLocal(String ruta) =>
      impl.leerArchivoLocal(ruta);

  static Future<bool> escribirContenidoRespaldoLocal(
    String ruta,
    String contenido,
  ) =>
      impl.escribirArchivoLocal(ruta, contenido);

  /// Cierra la ventana nativa de escritorio (Win32 WM_CLOSE o SystemNavigator.pop/exit).
  static Future<bool> cerrarAplicacion() async {
    if (interceptorCerrarAppPrueba != null) {
      return await interceptorCerrarAppPrueba!();
    }
    try {
      final bool? ok = await canal.invokeMethod<bool>('cerrarAplicacion');
      if (ok == true) return true;
    } on MissingPluginException {
      // Sigue al respaldo de cierre nativo/navegador.
    } on PlatformException {
      // Sigue al respaldo de cierre nativo/navegador.
    }
    await SystemNavigator.pop();
    return impl.cerrarProcesoEscritorio();
  }

  /// Valida cambios sin guardar antes de cerrar definitivamente la aplicacion.
  static Future<bool> confirmarYCerrarAplicacion(
    BuildContext context, {
    required EstadoEspacioTrabajoIde workspace,
    required Future<bool> Function() guardarCambios,
    Future<void> Function()? antesDeCerrar,
  }) async {
    if (workspace.tieneCambiosSinGuardar) {
      final String? opcion = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text(
            'Cambios sin guardar antes de salir',
            style: TextStyle(fontSize: 15),
          ),
          content: Text(
            'El archivo "${workspace.nombreArchivoActual}" tiene cambios sin guardar. ¿Qué deseas hacer?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('cancelar'),
              child: const Text('Cancelar'),
            ),
            TextButton(
              onPressed: () => Navigator.of(ctx).pop('descartar'),
              child: const Text('Descartar y cerrar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop('guardar'),
              child: const Text('Guardar y cerrar'),
            ),
          ],
        ),
      );
      if (!context.mounted || opcion == null || opcion == 'cancelar') {
        return false;
      }
      if (opcion == 'guardar') {
        final bool guardado = await guardarCambios();
        if (!guardado) {
          return false;
        }
      }
    }
    await antesDeCerrar?.call();
    return cerrarAplicacion();
  }
}

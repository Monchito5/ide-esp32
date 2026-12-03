// Archivo: core/frontend/lib/servicios/explorador_plataforma_io.dart
import 'dart:convert';
import 'dart:io';

bool get esEntornoPruebaFlutter =>
    Platform.environment.containsKey('FLUTTER_TEST');

Future<String?> leerArchivoLocal(String ruta) async {
  try {
    final archivo = File(ruta);
    if (esEntornoPruebaFlutter) {
      if (!archivo.existsSync()) return null;
      try {
        return archivo.readAsStringSync(encoding: utf8);
      } on FormatException {
        return latin1.decode(archivo.readAsBytesSync());
      }
    }
    if (!await archivo.exists()) return null;
    try {
      return await archivo.readAsString(encoding: utf8);
    } on FormatException {
      final bytes = await archivo.readAsBytes();
      return latin1.decode(bytes);
    }
  } catch (_) {
    return null;
  }
}

Future<bool> escribirArchivoLocal(String ruta, String contenido) async {
  try {
    final archivo = File(ruta);
    if (esEntornoPruebaFlutter) {
      archivo.parent.createSync(recursive: true);
      archivo.writeAsStringSync(contenido, encoding: utf8, flush: true);
      return true;
    }
    await archivo.parent.create(recursive: true);
    await archivo.writeAsString(contenido, encoding: utf8, flush: true);
    return true;
  } catch (_) {
    return false;
  }
}

Future<String?> seleccionarAbrirCli({
  String? titulo,
  String? directorioInicial,
}) async {
  if (esEntornoPruebaFlutter) return null;
  try {
    if (Platform.isLinux) {
      final res = await Process.run('zenity', <String>[
        '--file-selection',
        '--title=${titulo ?? 'Abrir archivo'}',
        if (directorioInicial != null && directorioInicial.isNotEmpty)
          '--filename=$directorioInicial/',
      ]);
      if (res.exitCode == 0) {
        final salida = res.stdout.toString().trim();
        return salida.isEmpty ? null : salida;
      }
      return null;
    }
    if (Platform.isMacOS) {
      final t = (titulo ?? 'Abrir archivo').replaceAll('"', '\\"');
      final res = await Process.run('osascript', <String>[
        '-e',
        'POSIX path of (choose file with prompt "$t")',
      ]);
      if (res.exitCode == 0) {
        final salida = res.stdout.toString().trim();
        return salida.isEmpty ? null : salida;
      }
      return null;
    }
  } catch (_) {
    return null;
  }
  return null;
}

Future<String?> seleccionarGuardarCli({
  String? titulo,
  required String nombreSugerido,
  String? directorioInicial,
}) async {
  if (esEntornoPruebaFlutter) return null;
  try {
    if (Platform.isLinux) {
      final inicial =
          (directorioInicial != null && directorioInicial.isNotEmpty)
              ? '$directorioInicial/$nombreSugerido'
              : nombreSugerido;
      final res = await Process.run('zenity', <String>[
        '--file-selection',
        '--save',
        '--confirm-overwrite',
        '--title=${titulo ?? 'Guardar como'}',
        '--filename=$inicial',
      ]);
      if (res.exitCode == 0) {
        final salida = res.stdout.toString().trim();
        return salida.isEmpty ? null : salida;
      }
      return null;
    }
    if (Platform.isMacOS) {
      final t = (titulo ?? 'Guardar como').replaceAll('"', '\\"');
      final n = nombreSugerido.replaceAll('"', '\\"');
      final res = await Process.run('osascript', <String>[
        '-e',
        'POSIX path of (choose file name with prompt "$t" default name "$n")',
      ]);
      if (res.exitCode == 0) {
        final salida = res.stdout.toString().trim();
        return salida.isEmpty ? null : salida;
      }
      return null;
    }
  } catch (_) {
    return null;
  }
  return null;
}

Future<bool> cerrarProcesoEscritorio() async {
  if (esEntornoPruebaFlutter) return false;
  Future<void>.delayed(const Duration(milliseconds: 60), () => exit(0));
  return true;
}

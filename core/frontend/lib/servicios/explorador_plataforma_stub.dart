// Archivo: core/frontend/lib/servicios/explorador_plataforma_stub.dart

bool get esEntornoPruebaFlutter => false;

Future<String?> leerArchivoLocal(String ruta) async => null;

Future<bool> escribirArchivoLocal(String ruta, String contenido) async => false;

Future<String?> seleccionarAbrirCli({
  String? titulo,
  String? directorioInicial,
}) async =>
    null;

Future<String?> seleccionarGuardarCli({
  String? titulo,
  required String nombreSugerido,
  String? directorioInicial,
}) async =>
    null;

Future<bool> cerrarProcesoEscritorio() async => false;

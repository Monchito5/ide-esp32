// Archivo: modules/archivo/frontend/test/vista_archivo_nativo_test.dart
import 'dart:io';

import 'package:archivo_ui/archivo_ui.dart';
import 'package:archivo_ui/ui/vista_archivo.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ide_core/ide_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
      'Abrir, Guardar como y Cerrar aplicacion usan el explorador nativo y MethodChannel',
      (WidgetTester tester) async {
    final dirTemp = Directory.systemTemp.createTempSync('ide_esp32_archivo_');
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(ServicioExploradorNativo.canal, null);
      ServicioExploradorNativo.limpiarHooksPrueba();
      if (dirTemp.existsSync()) {
        dirTemp.deleteSync(recursive: true);
      }
    });

    final archivoAbrir = File('${dirTemp.path}${Platform.pathSeparator}demo.c');
    archivoAbrir.writeAsStringSync('void app_main(void) { /* nativo */ }\n');
    final archivoGuardarComo =
        File('${dirTemp.path}${Platform.pathSeparator}mi_exportado.c');

    bool cancelarSiguiente = false;
    bool cerrarInvocado = false;
    final List<String> llamadasCanal = <String>[];

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(ServicioExploradorNativo.canal,
            (MethodCall call) async {
      llamadasCanal.add(call.method);
      if (cancelarSiguiente) {
        return <String, dynamic>{'cancelado': true};
      }
      if (call.method == 'abrirArchivo') {
        return <String, dynamic>{
          'cancelado': false,
          'ruta': archivoAbrir.path,
        };
      }
      if (call.method == 'guardarArchivoComo') {
        return <String, dynamic>{
          'cancelado': false,
          'ruta': archivoGuardarComo.path,
        };
      }
      if (call.method == 'cerrarAplicacion') {
        cerrarInvocado = true;
        return true;
      }
      return null;
    });

    final ws = EstadoEspacioTrabajoIde();
    final api = ApiArchivo(baseUrl: 'http://127.0.0.1:9/api/v1/archivo');

    await tester.pumpWidget(
      MaterialApp(
        theme: TemaIde.oscuro(),
        home: Scaffold(
          body: VistaArchivo(api: api, espacioTrabajo: ws),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // 1. Cancelar en explorador nativo no abre respaldo ni modifica codigo
    cancelarSiguiente = true;
    await tester.tap(find.byKey(const Key('archivo_btn_abrir')));
    await tester.pumpAndSettle();
    expect(find.text('Abrir archivo fuente'), findsNothing);
    expect(ws.rutaArchivoActual, isNull);

    // 2. Abrir archivo seleccionado mediante explorador nativo
    cancelarSiguiente = false;
    await tester.tap(find.byKey(const Key('archivo_btn_abrir')));
    await tester.pumpAndSettle();
    expect(ws.rutaArchivoActual, archivoAbrir.path);
    expect(ws.codigoActual, contains('/* nativo */'));

    // 3. Modificar contenido y usar Guardar como... con explorador nativo
    ws.actualizarCodigo('void app_main(void) { /* guardado_como */ }\n');
    expect(ws.tieneCambiosSinGuardar, isTrue);

    await tester.tap(find.byKey(const Key('archivo_btn_guardar_como')));
    await tester.pumpAndSettle();
    expect(ws.tieneCambiosSinGuardar, isFalse);
    expect(ws.rutaArchivoActual, archivoGuardarComo.path);
    expect(archivoGuardarComo.existsSync(), isTrue);
    expect(
      archivoGuardarComo.readAsStringSync(),
      contains('/* guardado_como */'),
    );

    // 4. Con cambios sin guardar: cancelar cierre si el usuario aborta Guardar como
    ws.actualizarCodigo('// sin guardar');
    await tester.tap(find.byKey(const Key('archivo_btn_cerrar_app')));
    await tester.pumpAndSettle();
    expect(find.text('Cambios sin guardar antes de salir'), findsOneWidget);
    await tester.tap(find.text('Cancelar'));
    await tester.pumpAndSettle();
    expect(cerrarInvocado, isFalse);

    // 5. Descartar cambios e invocar cierre nativo de aplicacion
    await tester.tap(find.byKey(const Key('archivo_btn_cerrar_app')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Descartar y cerrar'));
    await tester.pumpAndSettle();
    expect(cerrarInvocado, isTrue);
    expect(
      llamadasCanal,
      containsAll(<String>[
        'abrirArchivo',
        'guardarArchivoComo',
        'cerrarAplicacion',
      ]),
    );
  });
}

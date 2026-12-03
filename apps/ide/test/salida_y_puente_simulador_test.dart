import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ide_app/main.dart';
import 'package:ide_app/nucleo/registro_modulos.dart';
import 'package:ide_core/ide_core.dart';

void main() {
  testWidgets(
      'Terminal SALIDA muestra printf al compilar, placa única y puente Código->Simulador',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1440, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ws = estadoEspacioTrabajoGlobal;
    final codigoOriginal = ws.codigoActual;
    addTearDown(() {
      ws.nuevoDocumento(contenido: codigoOriginal);
    });

    ws.actualizarCodigo('''
#include <stdio.h>
void app_main(void) {
  int n = 42;
  printf("Lectura=%d\\n", n);
}
''');

    final registro = RegistroModulos(construirModulos());
    await tester.pumpWidget(IdeApp(registro: registro));
    await tester.pump(const Duration(milliseconds: 150));

    // La placa aparece exactamente una vez en la interfaz (en la barra inferior)
    expect(find.textContaining('ESP32-S3 DevKitC-1'), findsOneWidget);
    expect(find.text('SALIDA'), findsOneWidget);

    // Compilar imprime la salida del printf en SALIDA
    await tester.tap(find.byTooltip('Compilar'));
    await tester.pumpAndSettle();
    expect(find.text('Lectura=42'), findsOneWidget);

    // Cambiar al Simulador y editar el código en vivo desde el panel Código
    await tester.tap(find.byIcon(Icons.developer_board).first);
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const Key('sim_btn_codigo_vivo')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('sim_editor_codigo_input')), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('sim_editor_codigo_input')),
      '''
#define LED_PIN 5
void app_main(void) {
  gpio_set_level(LED_PIN, 1);
  printf("LED 5 activo\\n");
}
''',
    );
    await tester.tap(find.byKey(const Key('sim_btn_aplicar_codigo')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sim_btn_iniciar')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));

    expect(ws.codigoActual, contains('LED_PIN 5'));

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

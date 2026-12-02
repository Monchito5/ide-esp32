// Archivo: modules/compilador/frontend/test/compilador_ui_test.dart
import 'package:compilador_ui/compilador_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ide_core/ide_core.dart';

void main() {
  testWidgets(
      'VistaCompilador renderiza correctamente en todos los temas y salta a diagnosticos',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1400, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final ws = EstadoEspacioTrabajoIde();
    String? destinoSolicitado;
    int? lineaSolicitada;
    ws.onSolicitarDestino = (d) => destinoSolicitado = d;
    ws.accionesEditor = AccionesEditorIde(
      irALinea: (l) => lineaSolicitada = l,
    );
    ws.actualizarDiagnosticos(const [
      DiagnosticoCompilacionIde(
        archivo: 'main.c',
        linea: 12,
        columna: 3,
        severidad: 'error',
        mensaje: "expected ';' before '}' token",
      ),
    ]);

    for (final modo in ModoTemaIde.values) {
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaIde.desdeModo(modo),
          home: Scaffold(
            body: VistaCompilador(
              espacioTrabajo: ws,
              cargarAlIniciar: false,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Compilador ESP-IDF & Flasheo Integrado'),
        findsOneWidget,
      );
      expect(find.text('main.c:12:3'), findsOneWidget);
      expect(tester.takeException(), isNull);
    }

    await tester.tap(find.text('main.c:12:3'));
    await tester.pumpAndSettle();
    expect(destinoSolicitado, 'editor');
    expect(lineaSolicitada, 12);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

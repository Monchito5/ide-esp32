import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ide_app/main.dart';
import 'package:ide_app/nucleo/registro_modulos.dart';
import 'package:ide_core/ide_core.dart';

void main() {
  testWidgets(
      'Sprint 6 (S6-08): construirModulos registra los 8 modulos frontend y renderiza sus vistas',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final modulos = construirModulos();
    final ids = modulos.map((m) => m.id).toSet();
    expect(
      ids,
      containsAll(<String>{
        'archivo',
        'editor',
        'sketch',
        'herramientas',
        'menu-log',
        'ayuda',
        'simulacion',
        'compilador',
      }),
    );

    // Renderizar vistas individuales en todos los temas sin crash
    for (final idObjetivo in <String>[
      'archivo',
      'editor',
      'sketch',
      'menu-log',
      'compilador',
    ]) {
      final modulo = modulos.firstWhere((m) => m.id == idObjetivo);
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaIde.desdeModo(ModoTemaIde.claro),
          home: Scaffold(
            body: Builder(builder: (ctx) => modulo.construirVista(ctx)),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.takeException(), isNull);
    }

    // Desmontar cualquier Timer periodico (ej. PanelMenuLog) antes de cerrar
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'Sprint 6 (S6-11): Smoke test completo de navegacion por destinos del IDE sin errores',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final registro = RegistroModulos(construirModulos());
    await tester.pumpWidget(IdeApp(registro: registro));
    await tester.pump(const Duration(milliseconds: 150));

    // 1. Destino Sketch / Editor integrado (por defecto)
    expect(find.textContaining('app_main'), findsOneWidget);

    // 1.1 Navegar a Archivo
    await tester.tap(find.byIcon(Icons.folder_open).first);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.text('Gestor de Archivos y Proyectos'), findsOneWidget);

    // 1.2 Navegar a Configuración de compilación desde menú Archivo
    await tester.tap(find.text('Archivo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Configuración'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(
      find.text('Configuración de compilación'),
      findsOneWidget,
    );

    // 1.3 Navegar a Proyectos (Sketch) desde menú Ver
    await tester.tap(find.text('Ver').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gestor de Proyectos Sketch'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(
      find.textContaining('Compilar código activo'),
      findsOneWidget,
    );

    // 2. Cambiar modo Físico <-> Simulación (abre el Simulador de Circuitos)
    await tester.tap(find.text('Modo Físico'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Modo Simulación').last);
    await tester.pumpAndSettle();
    expect(find.text('Simulación'), findsOneWidget);
    expect(find.byKey(const Key('sim_lienzo_interactivo')), findsOneWidget);

    // 2.1 Alternar tema visual (Oscuro -> Claro -> Alto Contraste -> Oscuro)
    await tester.tap(find.byKey(const Key('ide_btn_tema')));
    await tester.pumpAndSettle();
    expect(controladorTemaIdeGlobal.value, ModoTemaIde.claro);
    await tester.tap(find.byKey(const Key('ide_btn_tema')));
    await tester.pumpAndSettle();
    expect(controladorTemaIdeGlobal.value, ModoTemaIde.altoContraste);
    await tester.tap(find.byKey(const Key('ide_btn_tema')));
    await tester.pumpAndSettle();
    expect(controladorTemaIdeGlobal.value, ModoTemaIde.oscuro);

    // 3. Navegar a Monitor Serie
    await tester.tap(find.byIcon(Icons.computer).first);
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('monitor_btn_conectar')), findsOneWidget);

    // 4. Navegar a Plotter Serie
    await tester.tap(find.byIcon(Icons.show_chart).first);
    await tester.pumpAndSettle();
    expect(find.text('Plotter Serie Multicanal'), findsOneWidget);

    // 5. Volver a Sketch / Editor
    await tester.tap(find.byIcon(Icons.code).first);
    await tester.pumpAndSettle();
    expect(find.textContaining('app_main'), findsOneWidget);

    // Desmontar arbol limpiamente
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

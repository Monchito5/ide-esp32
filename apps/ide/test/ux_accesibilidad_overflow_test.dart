import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ide_app/main.dart';
import 'package:ide_app/nucleo/registro_modulos.dart';
import 'package:ide_core/ide_core.dart';

void main() {
  testWidgets(
      'Sin desbordes RenderFlex en resoluciones Windows 1280x720, 1024x600 y 900x560',
      (WidgetTester tester) async {
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(() => controladorTemaIdeGlobal.cambiarModo(ModoTemaIde.oscuro));

    const resoluciones = <Size>[
      Size(1280, 720),
      Size(1024, 600),
      Size(900, 560),
    ];

    for (final tam in resoluciones) {
      tester.view.physicalSize = tam;
      tester.view.devicePixelRatio = 1.0;

      final registro = RegistroModulos(construirModulos());
      await tester.pumpWidget(IdeApp(registro: registro));
      await tester.pump(const Duration(milliseconds: 120));
      expect(tester.takeException(), isNull, reason: 'Arranque en $tam');

      // Navegar por los 6 destinos del NavigationRail
      for (final icono in const <IconData>[
        Icons.folder_open,
        Icons.precision_manufacturing,
        Icons.computer,
        Icons.show_chart,
        Icons.developer_board,
        Icons.code,
      ]) {
        await tester.tap(find.byIcon(icono).first);
        await tester.pump(const Duration(milliseconds: 120));
        expect(tester.takeException(), isNull,
            reason: 'Navegacion $icono en $tam');
      }

      // Alternar los 3 temas y verificar ausencia de overflow / excepciones
      for (int i = 0; i < 3; i++) {
        await tester.tap(find.byKey(const Key('ide_btn_tema')));
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull, reason: 'Tema #$i en $tam');
      }

      // Desmontar limpiamente antes de la siguiente resolucion
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    }

    // Probar FindReplaceBar y consola colapsable en tamano ajustado (900x560)
    tester.view.physicalSize = const Size(900, 560);
    tester.view.devicePixelRatio = 1.0;
    final registro = RegistroModulos(construirModulos());
    await tester.pumpWidget(IdeApp(registro: registro));
    await tester.pump(const Duration(milliseconds: 120));

    // Ir a Monitor y abrir Buscar y Reemplazar desde menu Editar
    await tester.tap(find.byIcon(Icons.computer).first);
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Editar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Buscar y Reemplazar'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('editor_campo_buscar')), findsOneWidget);
    expect(tester.takeException(), isNull);

    // Expandir y colapsar consola SALIDA ESP-IDF
    await tester.tap(find.byKey(const Key('ide_toggle_consola')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byTooltip('Limpiar salida'), findsOneWidget);
    await tester.tap(find.byKey(const Key('ide_toggle_consola')));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byTooltip('Limpiar salida'), findsNothing);
    expect(tester.takeException(), isNull);

    // Probar viewport inferior al minimo (480x320) con escudo de tamano minimo 800x540
    tester.view.physicalSize = const Size(480, 320);
    tester.view.devicePixelRatio = 1.0;
    final registroCompacto = RegistroModulos(construirModulos());
    await tester.pumpWidget(IdeApp(registro: registroCompacto));
    await tester.pump(const Duration(milliseconds: 120));
    expect(tester.takeException(), isNull, reason: 'Escudo minimo en 480x320');

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets(
      'Funcionalidad real de menus principales Archivo, Editar, Ver y Placas',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 720);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final registro = RegistroModulos(construirModulos());
    await tester.pumpWidget(IdeApp(registro: registro));
    await tester.pump(const Duration(milliseconds: 150));

    // Ver -> Registro de Logs (Menu-Log)
    await tester.tap(find.text('Ver').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Registro de Logs (Menu-Log)'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('Compilar'), findsWidgets);

    // Ver -> Gestor de Proyectos Sketch
    await tester.tap(find.text('Ver').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gestor de Proyectos Sketch'));
    await tester.pump(const Duration(milliseconds: 120));
    expect(find.textContaining('Compilar código activo'), findsOneWidget);

    // Archivo -> Nuevo restaura Editor con app_main
    await tester.tap(find.text('Archivo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Nuevo'));
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.textContaining('app_main'), findsOneWidget);

    // Ver -> Mostrar / Ocultar Consola ESP-IDF
    await tester.tap(find.text('Ver').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mostrar / Ocultar Consola ESP-IDF'));
    await tester.pump(const Duration(milliseconds: 80));
    expect(find.byTooltip('Limpiar salida'), findsOneWidget);

    // Editar -> Auto Formato
    await tester.tap(find.text('Editar').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Auto Formato'));
    await tester.pump(const Duration(milliseconds: 80));
    expect(tester.takeException(), isNull);

    // Archivo -> Cerrar aplicacion muestra confirmacion si Auto Formato dejo cambios sin guardar y luego cierra
    bool cierreSolicitado = false;
    ServicioExploradorNativo.interceptorCerrarAppPrueba = () async {
      cierreSolicitado = true;
      return true;
    };
    addTearDown(ServicioExploradorNativo.limpiarHooksPrueba);
    await tester.tap(find.text('Archivo').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cerrar aplicación'));
    await tester.pumpAndSettle();
    if (find.text('Descartar y cerrar').evaluate().isNotEmpty) {
      await tester.tap(find.text('Descartar y cerrar'));
      await tester.pumpAndSettle();
    }
    expect(cierreSolicitado, isTrue);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}

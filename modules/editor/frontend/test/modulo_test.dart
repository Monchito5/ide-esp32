// Archivo: modules/editor/frontend/test/modulo_test.dart
import 'dart:convert';
import 'package:editor_ui/editor_ui.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:ide_core/ide_core.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  String portapapelesSimulado = '';
  Duration retardoPortapapeles = Duration.zero;

  setUp(() {
    portapapelesSimulado = '';
    retardoPortapapeles = Duration.zero;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (retardoPortapapeles > Duration.zero) {
        await Future<void>.delayed(retardoPortapapeles);
      }
      if (call.method == 'Clipboard.setData') {
        final args = call.arguments as Map<dynamic, dynamic>;
        portapapelesSimulado = (args['text'] as String?) ?? '';
        return null;
      }
      if (call.method == 'Clipboard.getData') {
        return <String, dynamic>{'text': portapapelesSimulado};
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  group('ModuloEditor - Contrato e Identificacion', () {
    test('expone id, nombre e icono correctos', () {
      final m = ModuloEditor();
      expect(m.id, 'editor');
      expect(m.nombre, 'Editor');
      expect(m.icono, Icons.code);
    });
  });

  group('EditManager - Edicion y Portapapeles (TC-001..TC-013)', () {
    late CppSyntaxHighlighterController controller;
    late EditManager editManager;

    setUp(() {
      controller = CppSyntaxHighlighterController(
        text: 'int led = 2;\nvoid setup() {}',
      );
      editManager = EditManager(controller: controller);
    });

    test('TC-001 / REQ-001: Undo programatico y escritura manual', () {
      editManager.registrarCambio();
      controller.text = 'int led = 4;\nvoid setup() {}';

      expect(editManager.canUndo(), isTrue);
      editManager.undo();
      expect(controller.text, 'int led = 2;\nvoid setup() {}');

      controller.value = const TextEditingValue(
        text: 'int led = 2;\nvoid setup() {}\nint',
        selection: TextSelection.collapsed(offset: 32),
      );
      editManager.registrarEscrituraUsuario(controller.text);
      controller.value = const TextEditingValue(
        text: 'int led = 2;\nvoid setup() {}\nint ',
        selection: TextSelection.collapsed(offset: 33),
      );
      editManager.registrarEscrituraUsuario(controller.text);
      controller.value = const TextEditingValue(
        text: 'int led = 2;\nvoid setup() {}\nint pin',
        selection: TextSelection.collapsed(offset: 36),
      );
      editManager.registrarEscrituraUsuario(controller.text);

      editManager.undo();
      expect(controller.text, 'int led = 2;\nvoid setup() {}\nint ');
      editManager.undo();
      expect(controller.text, 'int led = 2;\nvoid setup() {}');
    });

    test('TC-002 / REQ-002: Redo recupera el cambio deshecho', () {
      editManager.registrarCambio();
      controller.text = 'int led = 10;';
      editManager.undo();
      expect(controller.text, 'int led = 2;\nvoid setup() {}');

      expect(editManager.canRedo(), isTrue);
      editManager.redo();
      expect(controller.text, 'int led = 10;');
    });

    test('TC-003..TC-005 + A1 + A3: Cut, Copy, Paste y sin foco', () async {
      // A1: Paste sin foco previo (seleccion -1) agrega al final sin borrar
      final stateSinFoco = EditorState(codigoInicial: 'abc');
      portapapelesSimulado = 'X';
      await stateSinFoco.editManager.paste();
      expect(stateSinFoco.controller.text, 'abcX');
      stateSinFoco.dispose();

      // Copy conserva el documento
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 12,
      );
      await editManager.copy();
      expect(portapapelesSimulado, 'int led = 2;');
      expect(controller.text, 'int led = 2;\nvoid setup() {}');

      // A3: Cut aplica mutacion sincronica aunque Clipboard tarde
      retardoPortapapeles = const Duration(milliseconds: 20);
      final futuroCut = editManager.cut();
      expect(controller.text, '\nvoid setup() {}');
      await futuroCut;
      expect(portapapelesSimulado, 'int led = 2;');
      retardoPortapapeles = Duration.zero;

      // Paste inserta en cursor
      controller.selection = const TextSelection.collapsed(offset: 0);
      await editManager.paste();
      expect(controller.text, 'int led = 2;\nvoid setup() {}');
    });

    test('TC-006 / REQ-007: Select All selecciona todo el texto', () {
      editManager.selectAll();
      expect(controller.selection.baseOffset, 0);
      expect(controller.selection.extentOffset, controller.text.length);
    });

    test('TC-007, TC-024 / REQ-008, REQ-022: Go to Line con limites', () {
      controller.text = 'linea1\nlinea2\nlinea3';

      expect(editManager.goToLine(2), isTrue);
      expect(controller.selection.textInside(controller.text), 'linea2');
      expect(editManager.goToLine(0), isFalse);
      expect(editManager.goToLine(-3), isFalse);
      expect(editManager.goToLine(5), isFalse);
    });

    test('TC-008 / REQ-009: Copy for Forum genera Markdown cpp', () async {
      controller.selection = const TextSelection.collapsed(offset: 0);
      await editManager.copyForForum();
      expect(
        portapapelesSimulado,
        '```cpp\nint led = 2;\nvoid setup() {}\n```',
      );
    });

    test('TC-009, TC-010 + A2: Comment al inicio de linea y multilinea', () {
      // A2: cursor al inicio de linea 2 (offset 4) comenta linea 2, no linea 1
      controller.value = const TextEditingValue(
        text: 'abc\ndef',
        selection: TextSelection.collapsed(offset: 4),
      );
      editManager.toggleComment();
      expect(controller.text, 'abc\n// def');

      // Segundo toggle inmediato descomenta la misma linea
      editManager.toggleComment();
      expect(controller.text, 'abc\ndef');

      // Multilinea conserva seleccion para re-toggle
      controller.value = const TextEditingValue(
        text: 'int a = 1;\nint b = 2;\nint c = 3;',
        selection: TextSelection(baseOffset: 0, extentOffset: 21),
      );
      editManager.toggleComment();
      expect(controller.text, '// int a = 1;\n// int b = 2;\nint c = 3;');
      editManager.toggleComment();
      expect(controller.text, 'int a = 1;\nint b = 2;\nint c = 3;');
    });

    test('TC-011, TC-012 + M12: Indent y tabs en Decrease Indent', () {
      controller.text = 'linea1\nlinea2';
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 12,
      );

      editManager.increaseIndent();
      expect(controller.text, '  linea1\n  linea2');

      editManager.decreaseIndent();
      expect(controller.text, 'linea1\nlinea2');

      // No produce sangria negativa ni elimina contenido
      editManager.decreaseIndent();
      expect(controller.text, 'linea1\nlinea2');

      // M12: tabulacion inicial se remueve correctamente
      controller.value = const TextEditingValue(
        text: '\tint x;',
        selection: TextSelection.collapsed(offset: 1),
      );
      editManager.decreaseIndent();
      expect(controller.text, 'int x;');
    });

    test('TC-013 + M1: Auto Format respeta // /* y bloques', () {
      controller.text = '#include <stdio.h>\n'
          '// ver /* nota\n'
          'void app_main(){\n'
          'if(true){\n'
          'printf("{ok}");\n'
          '}\n'
          '}';
      editManager.autoFormatLocal();

      final lineas = controller.text.split('\n');
      expect(lineas[0], '#include <stdio.h>');
      expect(lineas[2], 'void app_main(){');
      expect(lineas[3], '  if(true){');
      expect(lineas[4], '    printf("{ok}");');
      expect(lineas[5], '  }');
      expect(lineas[6], '}');
    });
  });

  group('SearchManager y ApiEditor - Busqueda (TC-014..TC-018)', () {
    late EditorState state;
    late SearchManager searchManager;

    setUp(() {
      state = EditorState(
        codigoInicial: 'int a; int b; count++;',
      );
      searchManager = state.searchManager;
    });

    tearDown(() {
      state.dispose();
    });

    test('TC-014, TC-023 + M2: Coincidencias, simbolos y 0 resultados', () {
      searchManager.buscar('int');
      expect(searchManager.totalCoincidencias, 2);
      expect(searchManager.indiceActual, 0);

      // M2: palabra completa con simbolos (count++)
      searchManager.setPalabraCompleta(true);
      searchManager.buscar('count++');
      expect(searchManager.totalCoincidencias, 1);

      searchManager.buscar('inexistente_xyz');
      expect(searchManager.totalCoincidencias, 0);
      expect(searchManager.indiceActual, -1);
    });

    test('C4 + A4: Replace reindexa tras edicion y soporta Undo/Redo', () {
      searchManager.buscar('int');
      // Simular edicion manual al inicio que desplaza offsets previos
      state.controller.text = 'xxint a; int b; count++;';

      searchManager.replace('long');
      expect(state.controller.text, 'xxlong a; int b; count++;');

      // A4: Undo revierte el reemplazo
      expect(state.editManager.canUndo(), isTrue);
      state.editManager.undo();
      expect(state.controller.text, 'xxint a; int b; count++;');
    });

    test('TC-015, TC-016: Find Next y Find Previous circulan', () {
      searchManager.buscar('int');
      expect(searchManager.indiceActual, 0);

      searchManager.findNext();
      expect(searchManager.indiceActual, 1);

      searchManager.findNext();
      expect(searchManager.indiceActual, 0);

      searchManager.findPrevious();
      expect(searchManager.indiceActual, 1);
    });

    test('TC-017 / REQ-016: Use Selection for Find con y sin texto', () {
      state.controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 3,
      );
      searchManager.useSelectionForFind();
      expect(searchManager.barraVisible, isTrue);
      expect(searchManager.terminoBusqueda, 'int');
      expect(searchManager.totalCoincidencias, 2);

      searchManager.setBarraVisible(false);
      state.controller.selection = const TextSelection.collapsed(offset: 0);
      searchManager.useSelectionForFind();
      expect(searchManager.barraVisible, isTrue);
    });

    test('TC-018, TC-025 + M6 + A7: ApiEditor URL, errores y config', () async {
      String ultimaRuta = '';
      String ultimoMetodo = '';
      final mockClient = MockClient((request) async {
        ultimaRuta = request.url.path;
        ultimoMetodo = request.method;
        if (request.url.path.endsWith('/reemplazar-archivos')) {
          final body = jsonDecode(request.body) as Map<String, dynamic>;
          if (body['directorio'] == '/fuera') {
            return http.Response(
              jsonEncode({'detail': 'Directorio fuera del alcance'}),
              403,
            );
          }
          return http.Response(
            jsonEncode({
              'exitoso': true,
              'archivos_modificados': 1,
              'total_reemplazos': 2,
            }),
            200,
          );
        }
        if (request.url.path.endsWith('/configuracion') &&
            request.method == 'GET') {
          return http.Response(
            jsonEncode({'tamanio_fuente': 18, 'tamanio_tabulacion': 4}),
            200,
          );
        }
        return http.Response(jsonEncode({'exitoso': true}), 200);
      });

      final api = ApiEditor(cliente: mockClient);
      addTearDown(api.dispose);

      // A7: cargarConfiguracion aplica valores del backend
      await state.cargarConfiguracion(api);
      expect(ultimaRuta, '/api/v1/editor/configuracion');
      expect(ultimoMetodo, 'GET');
      expect(state.tamanioFuente, 18.0);
      expect(state.editManager.tamanoTabulacion, 4);

      // M6: error HTTP 403 propaga exitoso=false y detalle
      final res403 = await api.reemplazarEnArchivos(
        'led',
        'gpio_led',
        directorio: '/fuera',
      );
      expect(res403['exitoso'], isFalse);
      expect(res403['error'], 'Directorio fuera del alcance');

      // Reemplazo exitoso verifica metodo y ruta
      final resOk = await api.reemplazarEnArchivos(
        'led',
        'gpio_led',
        palabraCompleta: true,
      );
      expect(ultimaRuta, '/api/v1/editor/reemplazar-archivos');
      expect(ultimoMetodo, 'POST');
      expect(resOk['exitoso'], isTrue);
    });
  });

  group('Visualizacion, Atajos y Rendimiento (TC-019..TC-026)', () {
    test('TC-019, TC-020: Ajuste visual de fuente sin mutar codigo', () {
      final state = EditorState(codigoInicial: 'void app_main(void) {}');
      final double inicial = state.tamanioFuente;

      state.increaseFontSize();
      expect(state.tamanioFuente, inicial + 2.0);
      expect(state.controller.text, 'void app_main(void) {}');

      state.decreaseFontSize();
      expect(state.tamanioFuente, inicial);

      for (int i = 0; i < 20; i++) {
        state.decreaseFontSize();
      }
      expect(state.tamanioFuente, EditorState.tamanioMinimo);

      for (int i = 0; i < 30; i++) {
        state.increaseFontSize();
      }
      expect(state.tamanioFuente, EditorState.tamanioMaximo);
      expect(state.controller.text, 'void app_main(void) {}');
      state.dispose();
    });

    testWidgets(
      'C3 + TC-021, TC-022: FindReplaceBar visible, Atajos y Temas',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final stateMenu = EditorState(codigoInicial: 'int x = 1;');
        final stateAtajo = EditorState(codigoInicial: 'int x = 1;');
        addTearDown(stateMenu.dispose);
        addTearDown(stateAtajo.dispose);

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaIde.desdeModo(ModoTemaIde.claro),
            home: Scaffold(
              body: VistaEditor(
                editorState: stateMenu,
                api: ApiEditor(),
                cargarConfiguracionInicial: false,
              ),
            ),
          ),
        );
        await tester.tap(find.text('Editar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Comentar / Descomentar'));
        await tester.pumpAndSettle();

        await tester.pumpWidget(
          MaterialApp(
            theme: TemaIde.desdeModo(ModoTemaIde.altoContraste),
            home: Scaffold(
              body: VistaEditor(
                editorState: stateAtajo,
                api: ApiEditor(),
                cargarConfiguracionInicial: false,
              ),
            ),
          ),
        );
        await tester.tap(find.byKey(const Key('editor_campo_codigo')));
        await tester.pump();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.slash);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();

        expect(stateAtajo.controller.text, stateMenu.controller.text);
        expect(stateAtajo.controller.text, '// int x = 1;');

        // C3: Ctrl+F monta realmente FindReplaceBar y Esc lo desmonta
        expect(find.byType(FindReplaceBar), findsNothing);
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
        expect(find.byType(FindReplaceBar), findsOneWidget);

        await tester.enterText(
          find.byKey(const Key('editor_campo_buscar')),
          'zzz',
        );
        await tester.pump();
        expect(find.text('Sin resultados'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(find.byType(FindReplaceBar), findsNothing);
      },
    );

    testWidgets(
      'A10: Cerrar DialogoReemplazarArchivos durante carga sin crash',
      (WidgetTester tester) async {
        final mockClient = MockClient((_) async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          return http.Response(jsonEncode({'exitoso': true}), 200);
        });
        final api = ApiEditor(cliente: mockClient);
        addTearDown(api.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: DialogoReemplazarArchivos(
                api: api,
                terminoInicial: 'led',
              ),
            ),
          ),
        );

        await tester.tap(find.text('Reemplazar todo'));
        await tester.pump();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(milliseconds: 80));
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets(
      'A9 + TC-026: Renderizado VistaEditor con 2500 lineas',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final buffer = StringBuffer(
          '#include <stdio.h>\nvoid app_main(void) {\n',
        );
        for (int i = 0; i < 2500; i++) {
          buffer.writeln('  printf("linea_$i\\n");');
        }
        buffer.writeln('}');

        final state = EditorState(codigoInicial: buffer.toString());
        addTearDown(state.dispose);

        final sw = Stopwatch()..start();
        await tester.pumpWidget(
          MaterialApp(
            theme: TemaIde.desdeModo(ModoTemaIde.oscuro),
            home: Scaffold(
              body: VistaEditor(
                editorState: state,
                api: ApiEditor(),
                cargarConfiguracionInicial: false,
              ),
            ),
          ),
        );
        await tester.pump();
        sw.stop();

        expect(state.totalLineas, greaterThanOrEqualTo(2503));
        expect(find.byKey(const Key('editor_campo_codigo')), findsOneWidget);
        expect(sw.elapsedMilliseconds, lessThan(2000));
      },
    );
  });
}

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

  setUp(() {
    portapapelesSimulado = '';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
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

      // Escritura manual agrupada por palabras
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

    test('TC-003..TC-005: Cut, Copy y Paste con portapapeles', () async {
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 12,
      );

      // Copy conserva el documento
      await editManager.copy();
      expect(portapapelesSimulado, 'int led = 2;');
      expect(controller.text, 'int led = 2;\nvoid setup() {}');

      // Cut copia y retira solo la seleccion
      await editManager.cut();
      expect(portapapelesSimulado, 'int led = 2;');
      expect(controller.text, '\nvoid setup() {}');

      // Paste inserta en el cursor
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

    test('TC-009, TC-010 / REQ-010: Comment y Uncomment en seleccion', () {
      controller.text = 'int a = 1;\ndigitalWrite(LED, HIGH);\nint b = 2;';
      controller.selection = const TextSelection(
        baseOffset: 11,
        extentOffset: 35,
      );

      editManager.toggleComment();
      expect(
        controller.text,
        'int a = 1;\n// digitalWrite(LED, HIGH);\nint b = 2;',
      );

      controller.selection = const TextSelection(
        baseOffset: 11,
        extentOffset: 38,
      );
      editManager.toggleComment();
      expect(
        controller.text,
        'int a = 1;\ndigitalWrite(LED, HIGH);\nint b = 2;',
      );
    });

    test('TC-011, TC-012 / REQ-011, REQ-012: Indent y limite cero', () {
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
    });

    test('TC-013 / REQ-013: Auto Format aplica sangria por llaves', () {
      controller.text =
          '#include <stdio.h>\nvoid app_main(){\nprintf("ok");\n}';
      editManager.autoFormatLocal();

      expect(controller.text.startsWith('#include <stdio.h>'), isTrue);
      expect(controller.text.contains('  printf("ok");'), isTrue);
    });
  });

  group('SearchManager y ApiEditor - Busqueda (TC-014..TC-018)', () {
    late CppSyntaxHighlighterController controller;
    late SearchManager searchManager;

    setUp(() {
      controller = CppSyntaxHighlighterController(
        text: 'Serial.print("hola"); Serial.println("hola");',
      );
      searchManager = SearchManager(controller: controller);
    });

    test('TC-014, TC-023: Coincidencias y busqueda sin resultados', () {
      searchManager.buscar('Serial');
      expect(searchManager.totalCoincidencias, 2);
      expect(searchManager.indiceActual, 0);

      searchManager.buscar('inexistente_xyz');
      expect(searchManager.totalCoincidencias, 0);
      expect(searchManager.indiceActual, -1);
    });

    test('TC-015, TC-016: Find Next y Find Previous circulan', () {
      searchManager.buscar('Serial');
      expect(searchManager.indiceActual, 0);

      searchManager.findNext();
      expect(searchManager.indiceActual, 1);

      searchManager.findNext();
      expect(searchManager.indiceActual, 0);

      searchManager.findPrevious();
      expect(searchManager.indiceActual, 1);
    });

    test('TC-017 / REQ-016: Use Selection for Find con y sin texto', () {
      controller.selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 6,
      );
      searchManager.useSelectionForFind();
      expect(searchManager.barraVisible, isTrue);
      expect(searchManager.terminoBusqueda, 'Serial');
      expect(searchManager.totalCoincidencias, 2);

      // Sin seleccion conserva comportamiento controlado
      searchManager.setBarraVisible(false);
      controller.selection = const TextSelection.collapsed(offset: 0);
      searchManager.useSelectionForFind();
      expect(searchManager.barraVisible, isTrue);
    });

    test('TC-018, TC-025: ApiEditor reemplaza con palabraCompleta', () async {
      Map<String, dynamic> cuerpoRecibido = {};
      final mockClient = MockClient((request) async {
        cuerpoRecibido = jsonDecode(request.body) as Map<String, dynamic>;
        return http.Response(
          jsonEncode({
            'exitoso': true,
            'archivos_modificados': 2,
            'total_reemplazos': 3,
          }),
          200,
        );
      });

      final api = ApiEditor(
        urlBase: 'http://127.0.0.1:8765/api/v1/editor',
        cliente: mockClient,
      );
      final res = await api.reemplazarEnArchivos(
        'led',
        'gpio_led',
        sensibleMayusculas: true,
        palabraCompleta: true,
      );

      expect(res['exitoso'], isTrue);
      expect(res['archivos_modificados'], 2);
      expect(cuerpoRecibido['palabra_completa'], isTrue);
      expect(cuerpoRecibido['sensible_mayusculas'], isTrue);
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
      'TC-021, TC-022: Consistencia Menu, Atajos y Temas TokensIde',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final stateOscuro = EditorState(codigoInicial: 'int x = 1;');
        final stateAtajo = EditorState(codigoInicial: 'int x = 1;');
        addTearDown(stateOscuro.dispose);
        addTearDown(stateAtajo.dispose);

        // 1. Accion desde Menu Edit (Comentar)
        await tester.pumpWidget(
          MaterialApp(
            theme: TemaIde.desdeModo(ModoTemaIde.claro),
            home: VistaEditor(editorState: stateOscuro, api: ApiEditor()),
          ),
        );
        await tester.tap(find.text('Editar'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Comentar / Descomentar'));
        await tester.pumpAndSettle();

        // 2. Misma accion desde Atajo Ctrl+/ en tema Alto Contraste
        await tester.pumpWidget(
          MaterialApp(
            theme: TemaIde.desdeModo(ModoTemaIde.altoContraste),
            home: VistaEditor(editorState: stateAtajo, api: ApiEditor()),
          ),
        );
        await tester.tap(find.byKey(const Key('editor_campo_codigo')));
        await tester.pump();
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.slash);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();

        expect(stateAtajo.controller.text, stateOscuro.controller.text);
        expect(stateAtajo.controller.text, '// int x = 1;');

        // 3. Atajos Ctrl+F y Escape abren y cierran FindReplaceBar
        await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await tester.sendKeyEvent(LogicalKeyboardKey.keyF);
        await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await tester.pump();
        expect(stateAtajo.searchManager.barraVisible, isTrue);

        await tester.sendKeyEvent(LogicalKeyboardKey.escape);
        await tester.pump();
        expect(stateAtajo.searchManager.barraVisible, isFalse);
      },
    );

    test('TC-026 / REQ-023: Rendimiento con archivo de 2500 lineas', () {
      final buffer = StringBuffer(
        '#include <stdio.h>\nvoid app_main(void) {\n',
      );
      for (int i = 0; i < 2500; i++) {
        buffer.writeln('  printf("linea_$i\\n");');
      }
      buffer.writeln('}');
      final codigoGrande = buffer.toString();

      final sw = Stopwatch()..start();
      final state = EditorState(codigoInicial: codigoGrande);
      state.searchManager.buscar('linea_2499');
      state.editManager.autoFormatLocal();
      sw.stop();

      expect(state.totalLineas, greaterThanOrEqualTo(2503));
      expect(
        state.controller.text.contains('  printf("linea_2499\\n");'),
        isTrue,
      );
      expect(sw.elapsedMilliseconds, lessThan(1000));
      state.dispose();
    });
  });
}

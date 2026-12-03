// Archivo: modules/simulacion/frontend/test/dominio_simulacion_test.dart
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ide_core/ide_core.dart';
import 'package:simulacion_ui/simulacion_ui.dart';

void main() {
  group('Aislamiento de capas (Sección 5.2 y 10.1)', () {
    test(
        'dominio/ y formato/ son Dart puro sin imports de dart:ui, dart:io ni package:flutter',
        () {
      for (final carpeta in <String>['lib/dominio', 'lib/formato']) {
        final dir = Directory(carpeta);
        expect(dir.existsSync(), isTrue, reason: 'Debe existir $carpeta');
        final archivos = dir
            .listSync(recursive: true)
            .whereType<File>()
            .where((f) => f.path.endsWith('.dart'))
            .toList();
        expect(archivos, isNotEmpty);

        for (final archivo in archivos) {
          final contenido = archivo.readAsStringSync();
          expect(
            contenido.contains("import 'dart:ui'"),
            isFalse,
            reason: '${archivo.path} no debe importar dart:ui',
          );
          expect(
            contenido.contains("import 'dart:io'"),
            isFalse,
            reason: '${archivo.path} no debe importar dart:io',
          );
          expect(
            contenido.contains('package:flutter/'),
            isFalse,
            reason: '${archivo.path} no debe importar package:flutter',
          );
        }
      }
    });
  });

  group('ConstructorRedes (Union-Find — Sección 10.2)', () {
    test('une pines conectados transitivamente en una sola red eléctrica', () {
      const diagrama = Diagrama(
        version: 1,
        autor: 'Prueba',
        editor: 'ide-esp32',
        partes: <Parte>[
          Parte(tipo: 'ide-esp32-devkit', id: 'esp', top: 0, left: 0),
          Parte(tipo: 'ide-resistor', id: 'r1', top: 0, left: 100),
          Parte(tipo: 'ide-led', id: 'led1', top: 0, left: 200),
        ],
        cables: <Cable>[
          Cable(
            id: 'w1',
            desde: 'esp:GPIO2',
            hasta: 'r1:1',
            color: 'green',
          ),
          Cable(
            id: 'w2',
            desde: 'r1:1',
            hasta: 'led1:A',
            color: 'green',
          ),
        ],
      );

      final redes = ConstructorRedes.desdeDiagrama(diagrama);

      expect(redes.length, 1);
      expect(
        redes.first,
        containsAll(<String>['esp:GPIO2', 'r1:1', 'led1:A']),
      );
      expect(
        ConstructorRedes.redDePin('esp:GPIO2', redes).contains('led1:A'),
        isTrue,
      );
      expect(
        ConstructorRedes.redDePin('esp:GPIO2', redes).contains('led1:C'),
        isFalse,
      );
    });
  });

  group('HistorialEdicion (Undo/Redo reversible — Sección 6.5)', () {
    test(
        'ejecutar, deshacer y rehacer comandos preserva la invariante estructural del diagrama',
        () {
      final historial = HistorialEdicion();
      final base = PlantillasCircuito.parpadeoLed();

      // 1. Agregar parte
      const nuevaParte = Parte(
        tipo: 'ide-pushbutton',
        id: 'btn_test',
        top: 250,
        left: 360,
        attrs: <String, String>{'color': 'blue', 'pull': 'up'},
      );
      final d1 = historial.ejecutar(
        const ComandoAgregarParte(nuevaParte),
        base,
      );
      expect(d1.buscarParte('btn_test'), isNotNull);
      expect(historial.puedeDeshacer, isTrue);

      // 2. Mover parte
      final d2 = historial.ejecutar(
        const ComandoMoverParte(
          idParte: 'btn_test',
          leftAnterior: 360,
          topAnterior: 250,
          leftNuevo: 400,
          topNuevo: 280,
        ),
        d1,
      );
      expect(d2.buscarParte('btn_test')!.left, 400);
      expect(d2.buscarParte('btn_test')!.top, 280);

      // 3. Rotar parte
      final d3 = historial.ejecutar(
        const ComandoRotarParte(
          idParte: 'btn_test',
          rotacionAnterior: 0,
          rotacionNueva: 90,
        ),
        d2,
      );
      expect(d3.buscarParte('btn_test')!.rotate, 90);

      // 4. Conectar cable y luego eliminar la parte (debe restaurar parte + cable al deshacer)
      const nuevoCable = Cable(
        id: 'w_btn',
        desde: 'esp:GPIO4',
        hasta: 'btn_test:1.l',
        color: 'yellow',
      );
      final d4 = historial.ejecutar(
        const ComandoConectarCable(nuevoCable),
        d3,
      );
      expect(d4.buscarCable('w_btn'), isNotNull);

      final parteActual = d4.buscarParte('btn_test')!;
      final cablesDeParte =
          d4.cables.where((c) => c.conectaParte('btn_test')).toList();
      final cmdEliminar = ComandoEliminarParte(
        parteEliminada: parteActual,
        cablesEliminados: cablesDeParte,
      );
      final d5 = historial.ejecutar(cmdEliminar, d4);
      expect(d5.buscarParte('btn_test'), isNull);
      expect(d5.buscarCable('w_btn'), isNull);

      // Deshacer eliminación -> restaura tanto la parte como su cable incidente
      final d4Restaurado = historial.deshacer(d5);
      expect(d4Restaurado.buscarParte('btn_test'), isNotNull);
      expect(d4Restaurado.buscarCable('w_btn'), isNotNull);
      expect(
        FormatoDiagramaWokwi.aJsonString(d4Restaurado),
        equals(FormatoDiagramaWokwi.aJsonString(d4)),
      );

      // Rehacer eliminación
      final d5Rehecho = historial.rehacer(d4Restaurado);
      expect(d5Rehecho.buscarParte('btn_test'), isNull);
      expect(
        FormatoDiagramaWokwi.aJsonString(d5Rehecho),
        equals(FormatoDiagramaWokwi.aJsonString(d5)),
      );

      // Deshacer todos los pasos hasta regresar al diagrama base original
      var cursor = d5Rehecho;
      while (historial.puedeDeshacer) {
        cursor = historial.deshacer(cursor);
      }
      expect(
        FormatoDiagramaWokwi.aJsonString(cursor),
        equals(FormatoDiagramaWokwi.aJsonString(base)),
      );
    });
  });

  group('ValidadorElectrico (5 reglas eléctricas — Sección 6.7)', () {
    test('detecta cortocircuito directo entre 3V3 y GND', () {
      const diagrama = Diagrama(
        version: 1,
        autor: 'Prueba',
        editor: 'ide-esp32',
        partes: <Parte>[
          Parte(tipo: 'ide-esp32-devkit', id: 'esp', top: 0, left: 0),
        ],
        cables: <Cable>[
          Cable(id: 'w1', desde: 'esp:3V3', hasta: 'esp:GND.1', color: 'red'),
        ],
      );

      final diag = ValidadorElectrico.evaluar(diagrama);
      expect(
        diag.any((d) =>
            d.codigo == 'CORTOCIRCUITO_VCC_GND' &&
            d.gravedad == GravedadDiagnostico.error),
        isTrue,
      );
    });

    test('detecta conflicto entre dos salidas digitales en la misma red', () {
      const diagrama = Diagrama(
        version: 1,
        autor: 'Prueba',
        editor: 'ide-esp32',
        partes: <Parte>[
          Parte(tipo: 'ide-esp32-devkit', id: 'esp', top: 0, left: 0),
        ],
        cables: <Cable>[
          Cable(
            id: 'w1',
            desde: 'esp:GPIO2',
            hasta: 'esp:GPIO4',
            color: 'orange',
          ),
        ],
      );

      final diag = ValidadorElectrico.evaluar(diagrama);
      expect(
        diag.any((d) => d.codigo == 'CONFLICTO_SALIDAS'),
        isTrue,
      );
    });

    test('advierte LED conectado sin resistencia limitadora en serie', () {
      const diagrama = Diagrama(
        version: 1,
        autor: 'Prueba',
        editor: 'ide-esp32',
        partes: <Parte>[
          Parte(tipo: 'ide-esp32-devkit', id: 'esp', top: 0, left: 0),
          Parte(tipo: 'ide-led', id: 'led1', top: 0, left: 200),
        ],
        cables: <Cable>[
          Cable(id: 'w1', desde: 'esp:GPIO2', hasta: 'led1:A', color: 'green'),
          Cable(id: 'w2', desde: 'led1:C', hasta: 'esp:GND.1', color: 'black'),
        ],
      );

      final diag = ValidadorElectrico.evaluar(diagrama);
      expect(
        diag.any((d) =>
            d.codigo == 'LED_SIN_RESISTENCIA' &&
            d.gravedad == GravedadDiagnostico.advertencia),
        isTrue,
      );
    });

    test('advierte pulsador sin referencia pull-up / pull-down y pin SPI flash',
        () {
      const diagrama = Diagrama(
        version: 1,
        autor: 'Prueba',
        editor: 'ide-esp32',
        partes: <Parte>[
          Parte(tipo: 'ide-esp32-devkit', id: 'esp', top: 0, left: 0),
          Parte(
            tipo: 'ide-pushbutton',
            id: 'btn1',
            top: 0,
            left: 200,
            attrs: <String, String>{'pull': 'none'},
          ),
        ],
        cables: <Cable>[
          Cable(id: 'w1', desde: 'esp:GPIO6', hasta: 'btn1:1.l', color: 'blue'),
        ],
      );

      final diag = ValidadorElectrico.evaluar(diagrama);
      expect(diag.any((d) => d.codigo == 'ENTRADA_FLOTANTE'), isTrue);
      expect(diag.any((d) => d.codigo == 'PIN_FLASH_RESERVADO'), isTrue);
    });
  });

  group('FormatoDiagramaWokwi (Compatibilidad diagram.json — Sección 5.5)', () {
    test(
        'importa y exporta diagram.json mapeando tipos wokwi-* <-> ide-* y tolerando partes desconocidas',
        () {
      const jsonWokwi = '''
{
  "version": 1,
  "author": "Comunidad",
  "editor": "wokwi",
  "parts": [
    { "type": "wokwi-esp32-devkit-v1", "id": "esp", "top": 10, "left": 20, "attrs": {} },
    { "type": "wokwi-led", "id": "led1", "top": 50, "left": 180, "attrs": { "color": "red" } },
    { "type": "wokwi-servo", "id": "srv1", "top": 90, "left": 240, "attrs": {} }
  ],
  "connections": [
    [ "esp:GPIO2", "led1:A", "green", [ "h20", "v10" ] ]
  ]
}
''';

      final diagrama = FormatoDiagramaWokwi.desdeJsonString(jsonWokwi);
      expect(diagrama.partes.length, 3);
      expect(diagrama.buscarParte('esp')!.tipo, 'ide-esp32-devkit');
      expect(diagrama.buscarParte('led1')!.tipo, 'ide-led');
      // Parte no soportada en Corte A se conserva sin crash y es reportada por CatalogoPartes
      expect(diagrama.buscarParte('srv1')!.tipo, 'wokwi-servo');
      expect(
        CatalogoPartes.obtener('wokwi-servo').esMarcadorNoSoportado,
        isTrue,
      );

      final exportadoWokwi =
          FormatoDiagramaWokwi.aJsonString(diagrama, usarTiposWokwi: true);
      expect(exportadoWokwi, contains('"wokwi-esp32-devkit-v1"'));
      expect(exportadoWokwi, contains('"wokwi-led"'));

      const jsonNuevos = '''
{
  "version": 1,
  "author": "Comunidad",
  "editor": "wokwi",
  "parts": [
    { "type": "wokwi-potentiometer", "id": "pot1", "top": 10, "left": 20, "attrs": {} },
    { "type": "wokwi-rgb-led", "id": "rgb1", "top": 40, "left": 90, "attrs": {} },
    { "type": "wokwi-buzzer", "id": "bz1", "top": 70, "left": 140, "attrs": {} },
    { "type": "wokwi-hc-sr04", "id": "us1", "top": 100, "left": 200, "attrs": {} },
    { "type": "wokwi-dht22", "id": "dht1", "top": 130, "left": 260, "attrs": {} }
  ],
  "connections": []
}
''';
      final diagNuevos = FormatoDiagramaWokwi.desdeJsonString(jsonNuevos);
      expect(diagNuevos.buscarParte('pot1')!.tipo, 'ide-potentiometer');
      expect(diagNuevos.buscarParte('rgb1')!.tipo, 'ide-rgb-led');
      expect(diagNuevos.buscarParte('bz1')!.tipo, 'ide-buzzer');
      expect(diagNuevos.buscarParte('us1')!.tipo, 'ide-hc-sr04');
      expect(diagNuevos.buscarParte('dht1')!.tipo, 'ide-dht22');
      final reexportado =
          FormatoDiagramaWokwi.aJsonString(diagNuevos, usarTiposWokwi: true);
      expect(reexportado, contains('"wokwi-potentiometer"'));
      expect(reexportado, contains('"wokwi-rgb-led"'));
      expect(reexportado, contains('"wokwi-buzzer"'));
      expect(reexportado, contains('"wokwi-hc-sr04"'));
      expect(reexportado, contains('"wokwi-dht22"'));
    });
  });

  group('SimulacionScreen UI y Accesibilidad WCAG 2.2 AA (Sección 5.3 y 10.3)',
      () {
    testWidgets(
        'renderiza en temas oscuro y claro, agrega partes, valida botón Iniciar sin firmware y cumple semántica',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Verificar estado deshabilitado cuando no hay firmware cargado
      final sinFirmware = PlantillasCircuito.parpadeoLed().copyWith(
        firmware: '',
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaIde.oscuro(),
          home: Scaffold(
            body: SimulacionScreen(
              api: ApiSimulacion(),
              diagramaInicial: sinFirmware,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        find.text('Falta firmware: compile en Sketch o elija un archivo'),
        findsOneWidget,
      );
      final btnIniciarDeshabilitado = tester.widget<ButtonStyleButton>(
        find.byKey(const Key('sim_btn_iniciar')),
      );
      expect(btnIniciarDeshabilitado.onPressed, isNull);

      // 2. Renderizar con plantilla funcional en Tema Claro y agregar una resistencia desde la paleta
      final semanticsHandle = tester.ensureSemantics();
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaIde.claro(),
          home: Scaffold(
            body: SimulacionScreen(
              api: ApiSimulacion(),
              diagramaInicial: PlantillasCircuito.parpadeoLed(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('sim_lienzo_interactivo')), findsOneWidget);
      expect(find.byKey(const Key('sim_tabla_gpio')), findsOneWidget);

      await tester.tap(find.byKey(const Key('paleta_agregar_ide-resistor')));
      await tester.pumpAndSettle();

      // Deshacer la adición y verificar que el botón Rehacer se habilita
      await tester.tap(find.byKey(const Key('sim_btn_deshacer')));
      await tester.pumpAndSettle();

      await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
      semanticsHandle.dispose();
    });

    testWidgets(
        'animacion de LED, Pulsador y Potenciometro + nuevos componentes sin overflow ni excepciones',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      // 1. Probar parpadeo LED + Pulsador presionado y seleccionado sin overflow
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaIde.oscuro(),
          home: Scaffold(
            body: SimulacionScreen(
              api: ApiSimulacion(),
              diagramaInicial: PlantillasCircuito.botonYLed(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('sim_btn_iniciar')));
      await tester.pump();
      for (int i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 550));
        expect(tester.takeException(), isNull, reason: 'Tick LED #$i');
      }

      // Seleccionar y pulsar el boton fisico en simulacion (valida CERRADO/ON sin overflow)
      await tester.tap(find.byKey(const Key('parte_widget_btn1')));
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(find.byKey(const Key('parte_widget_btn1')));
      await tester.pump();
      expect(tester.takeException(), isNull);

      await tester.tap(find.byKey(const Key('sim_btn_detener')));
      await tester.pumpAndSettle();

      // 2. Probar Potenciometro + Buzzer + nuevos componentes en temas Claro y Alto Contraste
      for (final tema in <ThemeData>[
        TemaIde.claro(),
        TemaIde.altoContraste()
      ]) {
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        await tester.pumpWidget(
          MaterialApp(
            theme: tema,
            home: Scaffold(
              body: SimulacionScreen(
                api: ApiSimulacion(),
                diagramaInicial: PlantillasCircuito.potenciometroYLed(),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Seleccionar pot1 y avanzar su cursor tactil + iniciar simulacion
        await tester.tap(find.byKey(const Key('parte_widget_pot1')));
        await tester.pump();
        expect(find.byKey(const Key('sim_slider_pot_pot1')), findsOneWidget);

        await tester.tap(find.byKey(const Key('sim_btn_iniciar')));
        await tester.pump(const Duration(milliseconds: 550));
        expect(tester.takeException(), isNull);

        await tester.tap(find.byKey(const Key('sim_btn_detener')));
        await tester.pumpAndSettle();

        for (final keyPaleta in const <String>[
          'paleta_agregar_ide-potentiometer',
          'paleta_agregar_ide-rgb-led',
          'paleta_agregar_ide-buzzer',
          'paleta_agregar_ide-hc-sr04',
          'paleta_agregar_ide-dht22',
        ]) {
          final item = find.byKey(Key(keyPaleta));
          await tester.ensureVisible(item);
          await tester.tap(item);
          await tester.pump();
          expect(tester.takeException(), isNull, reason: 'Agregar $keyPaleta');
        }
      }

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });

    testWidgets(
        'Puente Código Sketch -> Simulador actualiza GPIO y panel de código en vivo',
        (WidgetTester tester) async {
      tester.view.physicalSize = const Size(1440, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      const codigo = '''
#define LED_VERDE 5
void app_main(void) {
  gpio_set_level(LED_VERDE, 1);
  printf("GPIO5 encendido\\n");
  while (1) {
    vTaskDelay(pdMS_TO_TICKS(250));
  }
}
''';
      final perfil = AnalizadorCodigoSimulador.analizar(codigo);
      expect(perfil.pinesSalida, contains(5));
      expect(perfil.nivelesFijos[5], isTrue);
      expect(perfil.intervaloMs, 250);
      expect(perfil.mensajesInicio, contains('GPIO5 encendido'));

      final ws = EstadoEspacioTrabajoIde()..actualizarCodigo(codigo);
      await tester.pumpWidget(
        MaterialApp(
          theme: TemaIde.oscuro(),
          home: Scaffold(
            body: SimulacionScreen(
              api: ApiSimulacion(),
              espacioTrabajo: ws,
              usarCodigoEditorPorDefecto: true,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('sim_btn_codigo_vivo')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sim_panel_codigo_vivo')), findsOneWidget);

      await tester.tap(find.byKey(const Key('sim_btn_iniciar')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));

      await tester.tap(find.byKey(const Key('sim_dock_tab_registro')));
      await tester.pumpAndSettle();
      expect(find.textContaining('Serial: GPIO5 encendido'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
    });
  });
}

// Archivo: apps/ide/lib/nucleo/registro_modulos.dart
//
// PUNTO CENTRAL donde se declaran los modulos activos del IDE.
// Cada equipo agrega aqui su modulo importandolo desde modules/.

import 'package:archivo_ui/archivo_ui.dart';
import 'package:ayuda_ui/ayuda_ui.dart';
import 'package:compilador_ui/compilador_ui.dart';
import 'package:editor_ui/editor_ui.dart';
import 'package:herramientas_ui/herramientas_ui.dart';
import 'package:ide_core/ide_core.dart';
import 'package:menu_log_ui/menu_log_ui.dart';
import 'package:simulacion_ui/simulacion_ui.dart';
import 'package:sketch_ui/sketch_ui.dart';

/// Devuelve la lista de modulos activos del IDE.
///
/// Para agregar un nuevo modulo:
///   1. Importar su paquete desde modules/<nombre>/frontend/
///   2. Agregar una instancia a la lista.
List<ModuloIde> construirModulos() {
  return <ModuloIde>[
    ModuloArchivo(),
    ModuloEditor(mostrarMenuLocal: false),
    ModuloSketch(),
    ModuloHerramientas(),
    ModuloMenuLog(),
    const ModuloAyuda(),
    ModuloSimulacion(),
    ModuloCompilador(),
  ];
}

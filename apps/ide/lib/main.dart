// Archivo: apps/ide/lib/main.dart
//
// PUNTO DE ENTRADA UNICO del IDE.
// Arranca el shell Flutter con la Paleta "Circuito" (TokensIde) y registra los modulos activos.

import 'package:ayuda_ui/ayuda_ui.dart';
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import 'nucleo/registro_modulos.dart';

void main() {
  final registro = RegistroModulos(construirModulos());
  runApp(IdeApp(registro: registro));
}

class IdeApp extends StatelessWidget {
  const IdeApp({super.key, required this.registro});

  final RegistroModulos registro;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ModoTemaIde>(
      valueListenable: controladorTemaIdeGlobal,
      builder: (context, modoTema, _) {
        return MaterialApp(
          title: 'IDE ESP32',
          debugShowCheckedModeBanner: false,
          theme: TemaIde.desdeModo(modoTema),
          darkTheme: TemaIde.desdeModo(modoTema),
          themeMode:
              modoTema == ModoTemaIde.claro ? ThemeMode.light : ThemeMode.dark,
          home: LayoutPrincipal(
            registro: registro,
            accionesAyuda: crearAccionesAyuda(),
          ),
        );
      },
    );
  }
}

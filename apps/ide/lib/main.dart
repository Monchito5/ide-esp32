// Archivo: apps/ide/lib/main.dart
//
// PUNTO DE ENTRADA UNICO del IDE.
// Arranca el shell Flutter con la Paleta "Circuito" (TokensIde) y registra los modulos activos.

import 'dart:math' as math;

import 'package:ayuda_ui/ayuda_ui.dart';
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import 'nucleo/registro_modulos.dart';

/// Tamano logico minimo garantizado para evitar compresion destructiva o desbordes de widgets.
const double kAnchoMinimoIde = 800.0;
const double kAltoMinimoIde = 540.0;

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
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final double escalaAcotada =
                mq.textScaler.scale(1.0).clamp(0.85, 1.35).toDouble();
            final Widget contenido = child ?? const SizedBox.shrink();
            return MediaQuery(
              data: mq.copyWith(
                textScaler: TextScaler.linear(escalaAcotada),
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final bool requiereScrollX =
                      constraints.maxWidth < kAnchoMinimoIde;
                  final bool requiereScrollY =
                      constraints.maxHeight < kAltoMinimoIde;
                  if (!requiereScrollX && !requiereScrollY) {
                    return contenido;
                  }
                  final double anchoSeguro =
                      math.max(constraints.maxWidth, kAnchoMinimoIde);
                  final double altoSeguro =
                      math.max(constraints.maxHeight, kAltoMinimoIde);
                  Widget vista = SizedBox(
                    width: anchoSeguro,
                    height: altoSeguro,
                    child: contenido,
                  );
                  if (requiereScrollY) {
                    vista = SingleChildScrollView(
                      scrollDirection: Axis.vertical,
                      child: vista,
                    );
                  }
                  if (requiereScrollX) {
                    vista = SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: vista,
                    );
                  }
                  return vista;
                },
              ),
            );
          },
          home: LayoutPrincipal(
            registro: registro,
            accionesAyuda: crearAccionesAyuda(),
          ),
        );
      },
    );
  }
}

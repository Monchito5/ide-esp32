// Archivo: core/frontend/lib/ui/temas/tema_ide.dart
import 'package:flutter/material.dart';

import 'tokens_ide.dart';

/// Controlador reactivo del modo de tema global del IDE (Oscuro "Circuito" por defecto).
class ControladorTemaIde extends ValueNotifier<ModoTemaIde> {
  ControladorTemaIde([super.value = ModoTemaIde.oscuro]);

  void cambiarModo(ModoTemaIde nuevo) {
    if (value != nuevo) {
      value = nuevo;
    }
  }

  void ciclarModo() {
    switch (value) {
      case ModoTemaIde.oscuro:
        value = ModoTemaIde.claro;
        break;
      case ModoTemaIde.claro:
        value = ModoTemaIde.altoContraste;
        break;
      case ModoTemaIde.altoContraste:
        value = ModoTemaIde.oscuro;
        break;
    }
  }

  void alternarCiclo() => ciclarModo();

  String get etiquetaActual {
    switch (value) {
      case ModoTemaIde.oscuro:
        return 'Oscuro (Circuito)';
      case ModoTemaIde.claro:
        return 'Claro';
      case ModoTemaIde.altoContraste:
        return 'Alto Contraste';
    }
  }
}

final ControladorTemaIde controladorTemaIdeGlobal = ControladorTemaIde();

/// Sistema de diseno y temas del IDE ESP32 (Paleta "Circuito" WCAG 2.2 AA).
class TemaIde {
  // Constantes de compatibilidad hacia atras
  static const Color colorPrimario = Color(0xFF161C24);
  static const Color colorSecundario = Color(0xFF3FB950);
  static const Color colorFondo = Color(0xFF0F1419);
  static const Color colorConsola = Color(0xFF0D1218);
  static const Color colorTextoConsola = Color(0xFF3FB950);

  /// Estilo monoespaciado con cifras tabulares (evita que los numeros "bailen").
  static TextStyle estiloTabular({
    double fontSize = 12,
    Color? color,
    FontWeight fontWeight = FontWeight.w400,
    bool monospace = true,
  }) {
    return TextStyle(
      fontFamily: monospace ? 'JetBrains Mono' : 'Inter',
      fontFamilyFallback: monospace
          ? const ['Consolas', 'Courier New', 'monospace']
          : const ['Segoe UI', 'Roboto', 'sans-serif'],
      fontSize: fontSize,
      color: color,
      fontWeight: fontWeight,
      fontFeatures: const [FontFeature.tabularFigures()],
    );
  }

  static ThemeData desdeModo(ModoTemaIde modo) {
    switch (modo) {
      case ModoTemaIde.claro:
        return claro();
      case ModoTemaIde.altoContraste:
        return altoContraste();
      case ModoTemaIde.oscuro:
        return oscuro();
    }
  }

  static ThemeData _construirDesdeTokens(TokensIde t) {
    final brightness = t.esOscuro ? Brightness.dark : Brightness.light;
    final scheme = ColorScheme(
      brightness: brightness,
      primary: t.primario,
      onPrimary: t.sobrePrimario,
      secondary: t.secundario,
      onSecondary: t.esOscuro ? const Color(0xFF06222E) : Colors.white,
      error: t.error,
      onError: t.esOscuro ? const Color(0xFF0F1419) : Colors.white,
      surface: t.superficie,
      onSurface: t.textoPrimario,
      outline: t.bordeControl,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: t.fondo,
      canvasColor: t.superficie,
      cardColor: t.superficie,
      dividerColor: t.bordeControl.withOpacity(0.5),
      focusColor: t.anilloFoco.withOpacity(0.28),
      fontFamily: 'Inter',
      fontFamilyFallback: const ['Segoe UI', 'Roboto', 'sans-serif'],
      visualDensity: VisualDensity.compact,
      extensions: <ThemeExtension<dynamic>>[t],
      iconTheme: IconThemeData(color: t.textoPrimario),
      appBarTheme: AppBarTheme(
        backgroundColor: t.superficie,
        foregroundColor: t.textoPrimario,
        iconTheme: IconThemeData(color: t.textoPrimario),
        elevation: 0,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: t.superficieElevada,
        surfaceTintColor: t.superficieElevada,
        textStyle: TextStyle(color: t.textoPrimario, fontSize: 13),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: t.bordeControl),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: t.superficieElevada,
        contentTextStyle: TextStyle(color: t.textoPrimario, fontSize: 12.5),
        actionTextColor: t.primario,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: t.superficieElevada,
        selectedColor: t.primario.withOpacity(0.22),
        side: BorderSide(color: t.bordeControl.withOpacity(0.7)),
        labelStyle: TextStyle(color: t.textoPrimario, fontSize: 11.5),
        secondaryLabelStyle: TextStyle(color: t.textoPrimario, fontSize: 11.5),
        checkmarkColor: t.primario,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: t.primario,
          foregroundColor: t.sobrePrimario,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: t.superficieElevada,
          foregroundColor: t.textoPrimario,
          side: BorderSide(color: t.bordeControl.withOpacity(0.7)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: t.textoPrimario,
          side: BorderSide(color: t.bordeControl),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: t.primario,
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: t.primario,
        unselectedLabelColor: t.textoSecundario,
        indicatorColor: t.primario,
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: t.superficieElevada,
        titleTextStyle: TextStyle(
          color: t.textoPrimario,
          fontSize: 16,
          fontWeight: FontWeight.w600,
        ),
        contentTextStyle: TextStyle(
          color: t.textoPrimario,
          fontSize: 13,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: t.bordeControl),
        ),
      ),
      cardTheme: CardThemeData(
        color: t.superficie,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(8),
          side: BorderSide(color: t.bordeControl.withOpacity(0.6)),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: t.fondo,
        labelStyle: TextStyle(color: t.textoSecundario, fontSize: 12),
        hintStyle: TextStyle(color: t.textoSecundario, fontSize: 12),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide: BorderSide(color: t.bordeControl),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(6),
          borderSide:
              BorderSide(color: t.anilloFoco, width: t.grosorAnilloFoco),
        ),
      ),
    );
  }

  static ThemeData oscuro() => _construirDesdeTokens(TokensIde.oscuro);

  static ThemeData claro() => _construirDesdeTokens(TokensIde.claro);

  static ThemeData altoContraste() =>
      _construirDesdeTokens(TokensIde.altoContraste);
}

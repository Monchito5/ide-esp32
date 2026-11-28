// Archivo: core/frontend/lib/ui/temas/tokens_ide.dart
import 'package:flutter/material.dart';

/// Modos de tema soportados por el sistema de diseno v2 ("Circuito").
enum ModoTemaIde {
  oscuro,
  claro,
  altoContraste,
}

/// Tokens visuales propios del IDE (Seccion 4 de ESTRATEGIA_FRONTEND_UIUX_V2_FLUTTER.md).
///
/// Provee los colores de superficie, texto, foco, estados, lienzo del simulador,
/// niveles logicos de senal y colores de cable compatibles con Wokwi.
@immutable
class TokensIde extends ThemeExtension<TokensIde> {
  const TokensIde({
    required this.fondo,
    required this.superficie,
    required this.superficieElevada,
    required this.bordeControl,
    required this.textoPrimario,
    required this.textoSecundario,
    required this.primario,
    required this.sobrePrimario,
    required this.secundario,
    required this.exito,
    required this.advertencia,
    required this.error,
    required this.anilloFoco,
    required this.lienzo,
    required this.cuadricula,
    required this.senalAlta,
    required this.senalBaja,
    required this.senalFlotante,
    required this.senalConflicto,
    required this.seleccion,
    required this.pinSinConectar,
    required this.esOscuro,
    this.grosorAnilloFoco = 2.0,
  });

  final Color fondo;
  final Color superficie;
  final Color superficieElevada;
  final Color bordeControl;
  final Color textoPrimario;
  final Color textoSecundario;
  final Color primario;
  final Color sobrePrimario;
  final Color secundario;
  final Color exito;
  final Color advertencia;
  final Color error;
  final Color anilloFoco;

  final Color lienzo;
  final Color cuadricula;
  final Color senalAlta;
  final Color senalBaja;
  final Color senalFlotante;
  final Color senalConflicto;
  final Color seleccion;
  final Color pinSinConectar;
  final bool esOscuro;
  final double grosorAnilloFoco;

  Color get superficiePrimaria => superficie;
  Color get superficieSecundaria => superficieElevada;
  Color get borde => bordeControl;
  Color get acento => primario;
  Color get acentoSecundario => secundario;

  /// Paleta "Circuito" oscura predeterminada (Seccion 4.1 y 4.3, contraste WCAG 2.2 AA).
  static const TokensIde oscuro = TokensIde(
    fondo: Color(0xFF0F1419),
    superficie: Color(0xFF161C24),
    superficieElevada: Color(0xFF1E2630),
    bordeControl: Color(0xFF5B6B7D),
    textoPrimario: Color(0xFFE6EDF3),
    textoSecundario: Color(0xFF9FB0C0),
    primario: Color(0xFF38BDF8),
    sobrePrimario: Color(0xFF06222E),
    secundario: Color(0xFFF5B942),
    exito: Color(0xFF3FB950),
    advertencia: Color(0xFFE3B341),
    error: Color(0xFFFF7B72),
    anilloFoco: Color(0xFFFFD166),
    lienzo: Color(0xFF0D1218),
    cuadricula: Color(0xFF1C2530),
    senalAlta: Color(0xFF3FB950),
    senalBaja: Color(0xFF38BDF8),
    senalFlotante: Color(0xFFE3B341),
    senalConflicto: Color(0xFFFF7B72),
    seleccion: Color(0xFFFFD166),
    pinSinConectar: Color(0xFF9FB0C0),
    esOscuro: true,
    grosorAnilloFoco: 2.0,
  );

  /// Paleta "Circuito" clara (Seccion 4.2 y 4.3, contraste WCAG 2.2 AA).
  static const TokensIde claro = TokensIde(
    fondo: Color(0xFFF7F9FB),
    superficie: Color(0xFFFFFFFF),
    superficieElevada: Color(0xFFEEF2F6),
    bordeControl: Color(0xFF7C8B9B),
    textoPrimario: Color(0xFF1B2430),
    textoSecundario: Color(0xFF4A5A6B),
    primario: Color(0xFF0B6FA4),
    sobrePrimario: Color(0xFFFFFFFF),
    secundario: Color(0xFF8A5A00),
    exito: Color(0xFF1A7F37),
    advertencia: Color(0xFF9A6700),
    error: Color(0xFFCF222E),
    anilloFoco: Color(0xFF7A4E00),
    lienzo: Color(0xFFEEF2F6),
    cuadricula: Color(0xFFD0D7DE),
    senalAlta: Color(0xFF1A7F37),
    senalBaja: Color(0xFF0B6FA4),
    senalFlotante: Color(0xFF9A6700),
    senalConflicto: Color(0xFFCF222E),
    seleccion: Color(0xFF7A4E00),
    pinSinConectar: Color(0xFF4A5A6B),
    esOscuro: false,
    grosorAnilloFoco: 2.0,
  );

  /// Variante de Alto Contraste (Seccion 8.5: bordes >= 7:1 y anillo de foco de 3 px).
  static const TokensIde altoContraste = TokensIde(
    fondo: Color(0xFF000000),
    superficie: Color(0xFF0A0E14),
    superficieElevada: Color(0xFF121820),
    bordeControl: Color(0xFFFFFFFF),
    textoPrimario: Color(0xFFFFFFFF),
    textoSecundario: Color(0xFFE6EDF3),
    primario: Color(0xFF58D5FF),
    sobrePrimario: Color(0xFF000000),
    secundario: Color(0xFFFFD166),
    exito: Color(0xFF56F06A),
    advertencia: Color(0xFFFFE066),
    error: Color(0xFFFF8E88),
    anilloFoco: Color(0xFFFFD166),
    lienzo: Color(0xFF000000),
    cuadricula: Color(0xFF263240),
    senalAlta: Color(0xFF56F06A),
    senalBaja: Color(0xFF58D5FF),
    senalFlotante: Color(0xFFFFE066),
    senalConflicto: Color(0xFFFF8E88),
    seleccion: Color(0xFFFFD166),
    pinSinConectar: Color(0xFFFFFFFF),
    esOscuro: true,
    grosorAnilloFoco: 3.0,
  );

  /// Obtiene la instancia activa de [TokensIde] desde el contexto, con fallback seguro.
  static TokensIde of(BuildContext context) {
    return Theme.of(context).extension<TokensIde>() ?? oscuro;
  }

  /// Devuelve el color de cable ajustado por tema (compatible con nombres de Wokwi).
  Color colorCable(String nombre) {
    final norm = nombre.trim().toLowerCase();
    if (esOscuro) {
      switch (norm) {
        case 'red':
        case 'rojo':
          return const Color(0xFFFF6B6B);
        case 'green':
        case 'verde':
          return const Color(0xFF4ADE80);
        case 'blue':
        case 'azul':
          return const Color(0xFF60A5FA);
        case 'yellow':
        case 'amarillo':
          return const Color(0xFFFACC15);
        case 'orange':
        case 'naranja':
          return const Color(0xFFFB923C);
        case 'purple':
        case 'morado':
          return const Color(0xFFC084FC);
        case 'black':
        case 'negro':
          return const Color(0xFF9FB0C0);
        case 'white':
        case 'blanco':
        case 'gray':
        case 'gris':
        default:
          return const Color(0xFFE2E8F0);
      }
    } else {
      switch (norm) {
        case 'red':
        case 'rojo':
          return const Color(0xFFC62828);
        case 'green':
        case 'verde':
          return const Color(0xFF1B7F3B);
        case 'blue':
        case 'azul':
          return const Color(0xFF1D4ED8);
        case 'yellow':
        case 'amarillo':
          return const Color(0xFF8A6D00);
        case 'orange':
        case 'naranja':
          return const Color(0xFFB45309);
        case 'purple':
        case 'morado':
          return const Color(0xFF7E22CE);
        case 'black':
        case 'negro':
          return const Color(0xFF1B2430);
        case 'white':
        case 'blanco':
        case 'gray':
        case 'gris':
        default:
          return const Color(0xFF64748B);
      }
    }
  }

  @override
  TokensIde copyWith({
    Color? fondo,
    Color? superficie,
    Color? superficieElevada,
    Color? bordeControl,
    Color? textoPrimario,
    Color? textoSecundario,
    Color? primario,
    Color? sobrePrimario,
    Color? secundario,
    Color? exito,
    Color? advertencia,
    Color? error,
    Color? anilloFoco,
    Color? lienzo,
    Color? cuadricula,
    Color? senalAlta,
    Color? senalBaja,
    Color? senalFlotante,
    Color? senalConflicto,
    Color? seleccion,
    Color? pinSinConectar,
    bool? esOscuro,
    double? grosorAnilloFoco,
  }) {
    return TokensIde(
      fondo: fondo ?? this.fondo,
      superficie: superficie ?? this.superficie,
      superficieElevada: superficieElevada ?? this.superficieElevada,
      bordeControl: bordeControl ?? this.bordeControl,
      textoPrimario: textoPrimario ?? this.textoPrimario,
      textoSecundario: textoSecundario ?? this.textoSecundario,
      primario: primario ?? this.primario,
      sobrePrimario: sobrePrimario ?? this.sobrePrimario,
      secundario: secundario ?? this.secundario,
      exito: exito ?? this.exito,
      advertencia: advertencia ?? this.advertencia,
      error: error ?? this.error,
      anilloFoco: anilloFoco ?? this.anilloFoco,
      lienzo: lienzo ?? this.lienzo,
      cuadricula: cuadricula ?? this.cuadricula,
      senalAlta: senalAlta ?? this.senalAlta,
      senalBaja: senalBaja ?? this.senalBaja,
      senalFlotante: senalFlotante ?? this.senalFlotante,
      senalConflicto: senalConflicto ?? this.senalConflicto,
      seleccion: seleccion ?? this.seleccion,
      pinSinConectar: pinSinConectar ?? this.pinSinConectar,
      esOscuro: esOscuro ?? this.esOscuro,
      grosorAnilloFoco: grosorAnilloFoco ?? this.grosorAnilloFoco,
    );
  }

  @override
  TokensIde lerp(ThemeExtension<TokensIde>? other, double t) {
    if (other is! TokensIde) return this;
    return TokensIde(
      fondo: Color.lerp(fondo, other.fondo, t)!,
      superficie: Color.lerp(superficie, other.superficie, t)!,
      superficieElevada:
          Color.lerp(superficieElevada, other.superficieElevada, t)!,
      bordeControl: Color.lerp(bordeControl, other.bordeControl, t)!,
      textoPrimario: Color.lerp(textoPrimario, other.textoPrimario, t)!,
      textoSecundario: Color.lerp(textoSecundario, other.textoSecundario, t)!,
      primario: Color.lerp(primario, other.primario, t)!,
      sobrePrimario: Color.lerp(sobrePrimario, other.sobrePrimario, t)!,
      secundario: Color.lerp(secundario, other.secundario, t)!,
      exito: Color.lerp(exito, other.exito, t)!,
      advertencia: Color.lerp(advertencia, other.advertencia, t)!,
      error: Color.lerp(error, other.error, t)!,
      anilloFoco: Color.lerp(anilloFoco, other.anilloFoco, t)!,
      lienzo: Color.lerp(lienzo, other.lienzo, t)!,
      cuadricula: Color.lerp(cuadricula, other.cuadricula, t)!,
      senalAlta: Color.lerp(senalAlta, other.senalAlta, t)!,
      senalBaja: Color.lerp(senalBaja, other.senalBaja, t)!,
      senalFlotante: Color.lerp(senalFlotante, other.senalFlotante, t)!,
      senalConflicto: Color.lerp(senalConflicto, other.senalConflicto, t)!,
      seleccion: Color.lerp(seleccion, other.seleccion, t)!,
      pinSinConectar: Color.lerp(pinSinConectar, other.pinSinConectar, t)!,
      esOscuro: t < 0.5 ? esOscuro : other.esOscuro,
      grosorAnilloFoco:
          grosorAnilloFoco + (other.grosorAnilloFoco - grosorAnilloFoco) * t,
    );
  }
}

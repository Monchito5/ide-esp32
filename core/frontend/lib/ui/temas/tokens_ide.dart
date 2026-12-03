// Archivo: core/frontend/lib/ui/temas/tokens_ide.dart
import 'package:flutter/material.dart';

/// Modos de tema soportados por el sistema de diseno v2 ("Circuito").
enum ModoTemaIde {
  oscuro,
  claro,
  altoContraste,
}

/// Tokens visuales propios del IDE (Paleta "Circuito" WCAG 2.2 AA).
///
/// Provee los colores de superficie, texto, foco, estados, lienzo del simulador,
/// niveles logicos de senal, colores de cable y sintaxis de codigo por tema.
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
    required this.sintaxisPalabraClave,
    required this.sintaxisTipo,
    required this.sintaxisBuiltin,
    required this.sintaxisCadena,
    required this.sintaxisNumero,
    required this.sintaxisComentario,
    required this.sintaxisDirectiva,
    required this.sintaxisTexto,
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

  final Color sintaxisPalabraClave;
  final Color sintaxisTipo;
  final Color sintaxisBuiltin;
  final Color sintaxisCadena;
  final Color sintaxisNumero;
  final Color sintaxisComentario;
  final Color sintaxisDirectiva;
  final Color sintaxisTexto;

  Color get superficiePrimaria => superficie;
  Color get superficieSecundaria => superficieElevada;
  Color get borde => bordeControl;
  Color get acento => primario;
  Color get acentoSecundario => secundario;

  /// Paleta "Circuito" oscura predeterminada (WCAG 2.2 AA).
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
    sintaxisPalabraClave: Color(0xFFD2A8FF),
    sintaxisTipo: Color(0xFF56D4DD),
    sintaxisBuiltin: Color(0xFFF2CC60),
    sintaxisCadena: Color(0xFFFFA657),
    sintaxisNumero: Color(0xFF7EE787),
    sintaxisComentario: Color(0xFF8B949E),
    sintaxisDirectiva: Color(0xFF79C0FF),
    sintaxisTexto: Color(0xFFE6EDF3),
  );

  /// Paleta "Circuito" clara (WCAG 2.2 AA).
  static const TokensIde claro = TokensIde(
    fondo: Color(0xFFF7F9FB),
    superficie: Color(0xFFFFFFFF),
    superficieElevada: Color(0xFFEEF2F6),
    bordeControl: Color(0xFF6B7B8C),
    textoPrimario: Color(0xFF1B2430),
    textoSecundario: Color(0xFF435364),
    primario: Color(0xFF0B6FA4),
    sobrePrimario: Color(0xFFFFFFFF),
    secundario: Color(0xFF8A5A00),
    exito: Color(0xFF1A7F37),
    advertencia: Color(0xFF8A5800),
    error: Color(0xFFCF222E),
    anilloFoco: Color(0xFF7A4E00),
    lienzo: Color(0xFFEEF2F6),
    cuadricula: Color(0xFFD0D7DE),
    senalAlta: Color(0xFF1A7F37),
    senalBaja: Color(0xFF0B6FA4),
    senalFlotante: Color(0xFF8A5800),
    senalConflicto: Color(0xFFCF222E),
    seleccion: Color(0xFF7A4E00),
    pinSinConectar: Color(0xFF435364),
    esOscuro: false,
    grosorAnilloFoco: 2.0,
    sintaxisPalabraClave: Color(0xFF8250DF),
    sintaxisTipo: Color(0xFF0550AE),
    sintaxisBuiltin: Color(0xFF953800),
    sintaxisCadena: Color(0xFF0A3069),
    sintaxisNumero: Color(0xFF116329),
    sintaxisComentario: Color(0xFF57606A),
    sintaxisDirectiva: Color(0xFF0B6FA4),
    sintaxisTexto: Color(0xFF1B2430),
  );

  /// Variante de Alto Contraste (bordes >= 7:1 y anillo de foco de 3 px).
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
    sintaxisPalabraClave: Color(0xFFFF94FF),
    sintaxisTipo: Color(0xFF7CEEFF),
    sintaxisBuiltin: Color(0xFFFFE066),
    sintaxisCadena: Color(0xFFFFB870),
    sintaxisNumero: Color(0xFF70FF85),
    sintaxisComentario: Color(0xFFC8D1DC),
    sintaxisDirectiva: Color(0xFF80D8FF),
    sintaxisTexto: Color(0xFFFFFFFF),
  );

  /// Obtiene la instancia activa de [TokensIde] desde el contexto, con fallback seguro.
  static TokensIde of(BuildContext context) {
    return Theme.of(context).extension<TokensIde>() ?? oscuro;
  }

  /// Colores de canales del Plotter Serie ajustados al contraste del fondo de grafica.
  List<Color> get paletaCanalesPlotter => esOscuro
      ? const <Color>[
          Color(0xFF38BDF8),
          Color(0xFFFFD166),
          Color(0xFF56F06A),
          Color(0xFFFF7B72),
          Color(0xFFE088FF),
          Color(0xFFFF9F43),
        ]
      : const <Color>[
          Color(0xFF0B6FA4),
          Color(0xFF9A6700),
          Color(0xFF1A7F37),
          Color(0xFFCF222E),
          Color(0xFF8250DF),
          Color(0xFFB45309),
        ];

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
          return const Color(0xFF475569);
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
    Color? sintaxisPalabraClave,
    Color? sintaxisTipo,
    Color? sintaxisBuiltin,
    Color? sintaxisCadena,
    Color? sintaxisNumero,
    Color? sintaxisComentario,
    Color? sintaxisDirectiva,
    Color? sintaxisTexto,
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
      sintaxisPalabraClave: sintaxisPalabraClave ?? this.sintaxisPalabraClave,
      sintaxisTipo: sintaxisTipo ?? this.sintaxisTipo,
      sintaxisBuiltin: sintaxisBuiltin ?? this.sintaxisBuiltin,
      sintaxisCadena: sintaxisCadena ?? this.sintaxisCadena,
      sintaxisNumero: sintaxisNumero ?? this.sintaxisNumero,
      sintaxisComentario: sintaxisComentario ?? this.sintaxisComentario,
      sintaxisDirectiva: sintaxisDirectiva ?? this.sintaxisDirectiva,
      sintaxisTexto: sintaxisTexto ?? this.sintaxisTexto,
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
      sintaxisPalabraClave:
          Color.lerp(sintaxisPalabraClave, other.sintaxisPalabraClave, t)!,
      sintaxisTipo: Color.lerp(sintaxisTipo, other.sintaxisTipo, t)!,
      sintaxisBuiltin: Color.lerp(sintaxisBuiltin, other.sintaxisBuiltin, t)!,
      sintaxisCadena: Color.lerp(sintaxisCadena, other.sintaxisCadena, t)!,
      sintaxisNumero: Color.lerp(sintaxisNumero, other.sintaxisNumero, t)!,
      sintaxisComentario:
          Color.lerp(sintaxisComentario, other.sintaxisComentario, t)!,
      sintaxisDirectiva:
          Color.lerp(sintaxisDirectiva, other.sintaxisDirectiva, t)!,
      sintaxisTexto: Color.lerp(sintaxisTexto, other.sintaxisTexto, t)!,
    );
  }
}

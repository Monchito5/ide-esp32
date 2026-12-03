// Archivo: modules/simulacion/frontend/lib/dominio/analizador_codigo_simulador.dart
// Dominio puro Dart (SIN dart:ui, dart:io ni package:flutter).

/// Perfil conductual extraido del codigo fuente del Sketch para el Simulador.
class PerfilCodigoSimulador {
  const PerfilCodigoSimulador({
    required this.pinesSalida,
    required this.pinesEntrada,
    required this.pinesParpadeo,
    required this.nivelesFijos,
    required this.pwmPorPin,
    required this.usaCondicionEntrada,
    required this.usaAdc,
    required this.intervaloMs,
    required this.mensajesInicio,
    required this.mensajesCiclo,
  });

  final Set<int> pinesSalida;
  final Set<int> pinesEntrada;
  final Set<int> pinesParpadeo;
  final Map<int, bool> nivelesFijos;
  final Map<int, double> pwmPorPin;
  final bool usaCondicionEntrada;
  final bool usaAdc;
  final int intervaloMs;
  final List<String> mensajesInicio;
  final List<String> mensajesCiclo;

  double get intervaloSegundos => intervaloMs / 1000.0;
}

/// Analizador estatico de codigo C/C++/ESP-IDF/Arduino para sincronizar el Simulador.
class AnalizadorCodigoSimulador {
  AnalizadorCodigoSimulador._();

  static PerfilCodigoSimulador analizar(String codigo) {
    final simbolos = _extraerSimbolosEnteros(codigo);
    final escriturasAlto = <int>{};
    final escriturasBajo = <int>{};
    final pinesSalida = <int>{};
    final pinesEntrada = <int>{};
    final pinesToggle = <int>{};
    final pwmPorPin = <int, double>{};

    for (final m in RegExp(
      r'\b(?:gpio_set_direction|pinMode)\s*\(\s*([^,]+)\s*,\s*([^)]+)\)',
    ).allMatches(codigo)) {
      final pin = _resolverPin(m.group(1)!, simbolos);
      if (pin == null) continue;
      final modo = m.group(2)!.toUpperCase();
      if (modo.contains('OUTPUT')) {
        pinesSalida.add(pin);
      } else if (modo.contains('INPUT')) {
        pinesEntrada.add(pin);
      }
    }

    for (final m in RegExp(
      r'\b(?:gpio_set_level|digitalWrite)\s*\(\s*([^,]+)\s*,\s*([^)]+)\)',
    ).allMatches(codigo)) {
      final pin = _resolverPin(m.group(1)!, simbolos);
      if (pin == null) continue;
      pinesSalida.add(pin);
      final expr = m.group(2)!.trim();
      final upper = expr.toUpperCase();
      if (expr.contains('!') || expr.contains('^') || expr.contains('estado')) {
        pinesToggle.add(pin);
      } else if (upper == '1' || upper == 'HIGH' || upper == 'TRUE') {
        escriturasAlto.add(pin);
      } else if (upper == '0' || upper == 'LOW' || upper == 'FALSE') {
        escriturasBajo.add(pin);
      } else {
        pinesToggle.add(pin);
      }
    }

    for (final m in RegExp(
      r'\b(?:analogWrite|ledc_set_duty|ledcWrite)\s*\(([^)]+)\)',
    ).allMatches(codigo)) {
      final partes = m.group(1)!.split(',');
      if (partes.length < 2) continue;
      final rawPin = partes.length >= 3 ? partes[1] : partes[0];
      final rawVal = partes.last;
      final pin = _resolverPin(rawPin, simbolos);
      final val = double.tryParse(rawVal.trim());
      if (pin != null) {
        pinesSalida.add(pin);
        if (val != null) {
          pwmPorPin[pin] = (val / 255.0).clamp(0.0, 1.0);
        }
      }
    }

    for (final m in RegExp(
      r'\b(?:gpio_get_level|digitalRead)\s*\(\s*([^)]+)\)',
    ).allMatches(codigo)) {
      final pin = _resolverPin(m.group(1)!, simbolos);
      if (pin != null) pinesEntrada.add(pin);
    }

    final usaAdc = RegExp(r'\b(analogRead|adc1_get_raw)\s*\(').hasMatch(codigo);
    for (final m
        in RegExp(r'\banalogRead\s*\(\s*([^)]+)\)').allMatches(codigo)) {
      final pin = _resolverPin(m.group(1)!, simbolos);
      if (pin != null) pinesEntrada.add(pin);
    }

    final usaCondicionEntrada = RegExp(
      r'if\s*\([^)]*(?:gpio_get_level|digitalRead)\s*\(',
    ).hasMatch(codigo);

    final pinesParpadeo = <int>{...pinesToggle};
    final nivelesFijos = <int, bool>{};
    for (final pin in pinesSalida) {
      final enAlto = escriturasAlto.contains(pin);
      final enBajo = escriturasBajo.contains(pin);
      if ((enAlto && enBajo) || pinesToggle.contains(pin)) {
        pinesParpadeo.add(pin);
      } else if (enAlto) {
        nivelesFijos[pin] = true;
      } else if (enBajo) {
        nivelesFijos[pin] = false;
      }
    }

    int intervaloMs = 500;
    final mTick = RegExp(r'pdMS_TO_TICKS\s*\(\s*(\d+)\s*\)').firstMatch(codigo);
    final mDelay = RegExp(r'\bdelay\s*\(\s*(\d+)\s*\)').firstMatch(codigo);
    final rawMs = int.tryParse(mTick?.group(1) ?? mDelay?.group(1) ?? '');
    if (rawMs != null) {
      intervaloMs = rawMs.clamp(100, 5000);
    }

    final mensajesInicio = <String>[];
    final mensajesCiclo = <String>[];
    final idxLoop = _indiceBuclePrincipal(codigo);
    for (final m in RegExp(
      r'\b(printf|puts|ESP_LOG[IWEDV]|Serial\.(?:println|print))\s*\(([^;]+)\)\s*;',
    ).allMatches(codigo)) {
      final linea = _formatearLiteralSimple(m.group(1)!, m.group(2)!);
      if (linea.isEmpty) continue;
      if (idxLoop != -1 && m.start >= idxLoop) {
        mensajesCiclo.add(linea);
      } else {
        mensajesInicio.add(linea);
      }
    }

    return PerfilCodigoSimulador(
      pinesSalida: pinesSalida,
      pinesEntrada: pinesEntrada,
      pinesParpadeo: pinesParpadeo,
      nivelesFijos: nivelesFijos,
      pwmPorPin: pwmPorPin,
      usaCondicionEntrada: usaCondicionEntrada,
      usaAdc: usaAdc,
      intervaloMs: intervaloMs,
      mensajesInicio: mensajesInicio,
      mensajesCiclo: mensajesCiclo,
    );
  }

  static Map<String, int> _extraerSimbolosEnteros(String codigo) {
    final mapa = <String, int>{};
    for (final m in RegExp(r'^\s*#define\s+([A-Za-z_]\w*)\s+([^\r\n/]+)',
            multiLine: true)
        .allMatches(codigo)) {
      final val = _resolverNumero(m.group(2)!.trim());
      if (val != null) mapa[m.group(1)!] = val;
    }
    for (final m in RegExp(
      r'\b(?:const\s+)?(?:int|uint8_t|gpio_num_t)\s+([A-Za-z_]\w*)\s*=\s*([^;]+);',
    ).allMatches(codigo)) {
      final val = _resolverNumero(m.group(2)!.trim());
      if (val != null) mapa[m.group(1)!] = val;
    }
    return mapa;
  }

  static int? _resolverNumero(String token) {
    final limpio = token.trim();
    final direct = int.tryParse(limpio);
    if (direct != null) return direct;
    final mGpio = RegExp(r'^GPIO_NUM_(\d+)$').firstMatch(limpio);
    if (mGpio != null) return int.tryParse(mGpio.group(1)!);
    final mDigital = RegExp(r'^(?:D|GPIO)(\d+)$').firstMatch(limpio);
    if (mDigital != null) return int.tryParse(mDigital.group(1)!);
    return null;
  }

  static int? _resolverPin(String expr, Map<String, int> simbolos) {
    final limpio = expr.trim().replaceAll(RegExp(r'\([^)]*\)'), '').trim();
    if (simbolos.containsKey(limpio)) return simbolos[limpio];
    return _resolverNumero(limpio);
  }

  static int _indiceBuclePrincipal(String codigo) {
    final mWhile = RegExp(r'\bwhile\s*\(\s*(?:1|true)\s*\)').firstMatch(codigo);
    if (mWhile != null) return mWhile.start;
    final mLoop = RegExp(r'\bvoid\s+loop\s*\(').firstMatch(codigo);
    return mLoop?.start ?? -1;
  }

  static String _formatearLiteralSimple(String fn, String rawArgs) {
    final cadenas = RegExp(r'"((?:[^"\\]|\\.)*)"')
        .allMatches(rawArgs)
        .map((m) => m
            .group(1)!
            .replaceAll(r'\n', '')
            .replaceAll(r'\r', '')
            .replaceAll(r'\"', '"'))
        .toList();
    if (cadenas.isEmpty) return '';
    if (fn.startsWith('ESP_LOG') && cadenas.length >= 2) {
      final lvl = fn.replaceFirst('ESP_LOG', '');
      return '$lvl (${cadenas[0]}): ${cadenas[1]}'.trim();
    }
    return cadenas.first.trim();
  }
}

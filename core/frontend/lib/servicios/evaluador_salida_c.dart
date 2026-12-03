// Archivo: core/frontend/lib/servicios/evaluador_salida_c.dart
import '../nucleo/estado_espacio_trabajo.dart';

/// Resultado de validacion local y evaluacion de salida estandar para SALIDA.
class ResultadoEvaluacionSalidaC {
  const ResultadoEvaluacionSalidaC({
    required this.exito,
    required this.diagnosticos,
    required this.lineasSalida,
  });

  final bool exito;
  final List<DiagnosticoCompilacionIde> diagnosticos;
  final List<String> lineasSalida;
}

class _InstruccionBloque {
  const _InstruccionBloque(this.encabezado, this.subBloque);

  final String encabezado;
  final String? subBloque;
}

/// Evaluador local C/C++/ESP-IDF/Arduino usado como respaldo offline en Compilar.
class EvaluadorSalidaC {
  EvaluadorSalidaC._();

  static const int _maxIteracionesBucle = 64;
  static const int _maxLineasSalida = 100;

  static ResultadoEvaluacionSalidaC evaluar(
    String codigo, {
    String archivo = 'main.c',
  }) {
    final diagnosticos = <DiagnosticoCompilacionIde>[];
    final limpiado = _limpiarComentariosYCadenas(codigo);

    if (limpiado.comentarioSinCerrar) {
      final totalLineas = '\n'.allMatches(codigo).length + 1;
      diagnosticos.add(
        DiagnosticoCompilacionIde(
          archivo: archivo,
          linea: totalLineas,
          columna: 1,
          severidad: 'error',
          mensaje: 'Comentario /* sin cerrar.',
        ),
      );
    }

    diagnosticos.addAll(_verificarBalance(limpiado.texto, archivo));
    diagnosticos.addAll(_verificarPuntoYComa(limpiado.texto, archivo));

    final tieneEntrada =
        RegExp(r'\b(app_main|setup)\s*\(').hasMatch(limpiado.texto);
    if (!tieneEntrada) {
      diagnosticos.add(
        DiagnosticoCompilacionIde(
          archivo: archivo,
          linea: 1,
          columna: 1,
          severidad: 'error',
          mensaje: 'Falta app_main() o setup().',
        ),
      );
    }

    final hayErrores = diagnosticos.any((d) => d.severidad == 'error');
    if (hayErrores) {
      return ResultadoEvaluacionSalidaC(
        exito: false,
        diagnosticos: diagnosticos,
        lineasSalida: const <String>[],
      );
    }

    final entorno = <String, dynamic>{};
    for (final m
        in RegExp(r'^\s*#define\s+([A-Za-z_]\w*)\s+(.+)$', multiLine: true)
            .allMatches(codigo)) {
      entorno[m.group(1)!] = _evaluarExpresion(m.group(2)!, entorno);
    }

    for (final m in RegExp(
      r'^(?:const\s+|static\s+)*(?:int|float|double|bool|char\s*\*|char|String|uint\d+_t)\s+'
      r'([A-Za-z_]\w*)(?:\s*\[\s*\])?\s*=\s*([^;\n]+);',
      multiLine: true,
    ).allMatches(codigo)) {
      entorno[m.group(1)!] = _evaluarExpresion(m.group(2)!, entorno);
    }

    final buffer = StringBuffer();
    final cuerpoMain = _extraerCuerpoFuncion(codigo, 'app_main');
    if (cuerpoMain != null) {
      _ejecutarBloque(cuerpoMain, entorno, buffer);
    } else {
      final setup = _extraerCuerpoFuncion(codigo, 'setup');
      final loop = _extraerCuerpoFuncion(codigo, 'loop');
      if (setup != null) _ejecutarBloque(setup, entorno, buffer);
      if (loop != null) _ejecutarBloque(loop, entorno, buffer);
    }

    final lineas = buffer
        .toString()
        .split('\n')
        .map((l) => l.replaceAll('\r', ''))
        .where((l) => l.isNotEmpty)
        .take(_maxLineasSalida)
        .toList();

    return ResultadoEvaluacionSalidaC(
      exito: true,
      diagnosticos: diagnosticos,
      lineasSalida: lineas,
    );
  }

  static ({String texto, bool comentarioSinCerrar}) _limpiarComentariosYCadenas(
    String src,
  ) {
    final sb = StringBuffer();
    int i = 0;
    bool unclosed = false;
    while (i < src.length) {
      final ch = src[i];
      final nxt = i + 1 < src.length ? src[i + 1] : '';
      if (ch == '/' && nxt == '/') {
        sb.write('  ');
        i += 2;
        while (i < src.length && src[i] != '\n') {
          sb.write(' ');
          i++;
        }
        continue;
      }
      if (ch == '/' && nxt == '*') {
        sb.write('  ');
        i += 2;
        bool closed = false;
        while (i < src.length) {
          if (src[i] == '*' && i + 1 < src.length && src[i + 1] == '/') {
            sb.write('  ');
            i += 2;
            closed = true;
            break;
          }
          sb.write(src[i] == '\n' ? '\n' : ' ');
          i++;
        }
        if (!closed) unclosed = true;
        continue;
      }
      if (ch == '"' || ch == "'") {
        final q = ch;
        sb.write(' ');
        i++;
        while (i < src.length) {
          if (src[i] == '\\') {
            sb.write(' ');
            if (i + 1 < src.length) {
              sb.write(src[i + 1] == '\n' ? '\n' : ' ');
            }
            i += 2;
            continue;
          }
          if (src[i] == q) {
            sb.write(' ');
            i++;
            break;
          }
          sb.write(src[i] == '\n' ? '\n' : ' ');
          i++;
        }
        continue;
      }
      sb.write(ch);
      i++;
    }
    return (texto: sb.toString(), comentarioSinCerrar: unclosed);
  }

  static List<DiagnosticoCompilacionIde> _verificarBalance(
    String masked,
    String archivo,
  ) {
    final diags = <DiagnosticoCompilacionIde>[];
    const pares = {'(': ')', '{': '}', '[': ']'};
    const cierres = {')': '(', '}': '{', ']': '['};
    final pila = <({String ch, int linea, int col})>[];
    int linea = 1;
    int col = 0;

    for (int i = 0; i < masked.length; i++) {
      final ch = masked[i];
      if (ch == '\n') {
        linea++;
        col = 0;
        continue;
      }
      col++;
      if (pares.containsKey(ch)) {
        pila.add((ch: ch, linea: linea, col: col));
      } else if (cierres.containsKey(ch)) {
        if (pila.isEmpty || pila.last.ch != cierres[ch]) {
          diags.add(
            DiagnosticoCompilacionIde(
              archivo: archivo,
              linea: linea,
              columna: col < 1 ? 1 : col,
              severidad: 'error',
              mensaje: "'$ch' inesperado sin apertura.",
            ),
          );
        } else {
          pila.removeLast();
        }
      }
    }

    for (final item in pila) {
      diags.add(
        DiagnosticoCompilacionIde(
          archivo: archivo,
          linea: item.linea,
          columna: item.col < 1 ? 1 : item.col,
          severidad: 'error',
          mensaje: "Falta cierre '${pares[item.ch]}' para '${item.ch}'.",
        ),
      );
    }
    return diags;
  }

  static List<DiagnosticoCompilacionIde> _verificarPuntoYComa(
    String masked,
    String archivo,
  ) {
    final diags = <DiagnosticoCompilacionIde>[];
    final lineas = masked.split('\n');
    int braceDepth = 0;
    int parenDepth = 0;

    for (int i = 0; i < lineas.length; i++) {
      final raw = lineas[i];
      final clean = raw.trim();
      if (clean.isEmpty) continue;

      final parenBefore = parenDepth;
      final braceBefore = braceDepth;
      parenDepth += '('.allMatches(raw).length - ')'.allMatches(raw).length;
      braceDepth += '{'.allMatches(raw).length - '}'.allMatches(raw).length;
      if (braceDepth < 0) braceDepth = 0;

      if (clean.startsWith('#')) continue;
      if (braceBefore == 0 && clean.contains('(')) continue;
      if (parenBefore != 0 || parenDepth != 0) continue;
      if (clean.endsWith(';') ||
          clean.endsWith('{') ||
          clean.endsWith('}') ||
          clean.endsWith(':') ||
          clean.endsWith(',') ||
          clean.endsWith(r'\')) {
        continue;
      }
      if (RegExp(r'^(if|else|for|while|switch|do)\b').hasMatch(clean)) {
        continue;
      }

      String siguiente = '';
      for (int j = i + 1; j < lineas.length; j++) {
        final cand = lineas[j].trim();
        if (cand.isNotEmpty) {
          siguiente = cand;
          break;
        }
      }
      if (RegExp(r'^(\{|\(|\[|\.|->|\+|-|\*|/|&|\||\?|:|,|;)')
          .hasMatch(siguiente)) {
        continue;
      }

      final col = raw.trimRight().length;
      diags.add(
        DiagnosticoCompilacionIde(
          archivo: archivo,
          linea: i + 1,
          columna: col < 1 ? 1 : col,
          severidad: 'error',
          mensaje: "Falta ';' al final de la instrucción.",
        ),
      );
    }
    return diags;
  }

  static int _buscarLlaveCierre(String code, int openIdx) {
    int depth = 0;
    String? quote;
    int i = openIdx;
    while (i < code.length) {
      final ch = code[i];
      if (quote != null) {
        if (ch == '\\' && i + 1 < code.length) {
          i += 2;
          continue;
        }
        if (ch == quote) quote = null;
        i++;
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
      } else if (ch == '{') {
        depth++;
      } else if (ch == '}') {
        depth--;
        if (depth == 0) return i;
      } else if (ch == '/' && i + 1 < code.length) {
        if (code[i + 1] == '/') {
          final nl = code.indexOf('\n', i);
          i = nl == -1 ? code.length : nl + 1;
          continue;
        }
        if (code[i + 1] == '*') {
          final end = code.indexOf('*/', i + 2);
          i = end == -1 ? code.length : end + 2;
          continue;
        }
      }
      i++;
    }
    return -1;
  }

  static String? _extraerCuerpoFuncion(String code, String nombre) {
    final m = RegExp(r'\b' + RegExp.escape(nombre) + r'\s*\([^)]*\)\s*\{')
        .firstMatch(code);
    if (m == null) return null;
    final openIdx = code.indexOf('{', m.start);
    final closeIdx = _buscarLlaveCierre(code, openIdx);
    if (openIdx == -1 || closeIdx == -1) return null;
    return code.substring(openIdx + 1, closeIdx);
  }

  static List<_InstruccionBloque> _extraerInstrucciones(String block) {
    final items = <_InstruccionBloque>[];
    final cur = StringBuffer();
    String? quote;
    int parenDepth = 0;
    int i = 0;
    while (i < block.length) {
      final ch = block[i];
      if (quote != null) {
        cur.write(ch);
        if (ch == '\\' && i + 1 < block.length) {
          cur.write(block[i + 1]);
          i += 2;
          continue;
        }
        if (ch == quote) quote = null;
        i++;
        continue;
      }
      if (ch == '/' && i + 1 < block.length) {
        if (block[i + 1] == '/') {
          final nl = block.indexOf('\n', i);
          i = nl == -1 ? block.length : nl + 1;
          continue;
        }
        if (block[i + 1] == '*') {
          final end = block.indexOf('*/', i + 2);
          i = end == -1 ? block.length : end + 2;
          continue;
        }
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
        cur.write(ch);
        i++;
        continue;
      }
      if (ch == '(') {
        parenDepth++;
        cur.write(ch);
        i++;
        continue;
      }
      if (ch == ')') {
        if (parenDepth > 0) parenDepth--;
        cur.write(ch);
        i++;
        continue;
      }
      if (ch == ';' && parenDepth == 0) {
        final s = cur.toString().trim();
        if (s.isNotEmpty) items.add(_InstruccionBloque(s, null));
        cur.clear();
        i++;
        continue;
      }
      if (ch == '{' && parenDepth == 0) {
        final hdr = cur.toString().trim();
        final end = _buscarLlaveCierre(block, i);
        if (end == -1) break;
        items.add(_InstruccionBloque(hdr, block.substring(i + 1, end)));
        cur.clear();
        i = end + 1;
        continue;
      }
      cur.write(ch);
      i++;
    }
    return items;
  }

  static void _ejecutarBloque(
    String block,
    Map<String, dynamic> env,
    StringBuffer buffer,
  ) {
    for (final inst in _extraerInstrucciones(block)) {
      if (buffer.toString().split('\n').length >= _maxLineasSalida) return;
      if (inst.subBloque != null) {
        final mFor = RegExp(
          r'^for\s*\(\s*(?:(?:int|size_t|uint\d+_t)\s+)?([A-Za-z_]\w*)\s*=\s*([A-Za-z_]\w*|-?\d+)\s*;\s*'
          r'([A-Za-z_]\w*)\s*(<=|<|>=|>)\s*([A-Za-z_]\w*|-?\d+)\s*;\s*([^)]+)\)$',
        ).firstMatch(inst.encabezado);
        if (mFor != null) {
          final varName = mFor.group(1)!;
          final startRaw = _evaluarExpresion(mFor.group(2)!, env);
          final endRaw = _evaluarExpresion(mFor.group(5)!, env);
          int val = startRaw is num ? startRaw.toInt() : 0;
          final op = mFor.group(4)!;
          final end = endRaw is num ? endRaw.toInt() : 0;
          final stepExpr = mFor.group(6)!;
          int step = 1;
          if (stepExpr.contains('--')) {
            step = -1;
          } else if (stepExpr.contains('+=')) {
            step = int.tryParse(stepExpr.split('+=').last.trim()) ?? 1;
          } else if (stepExpr.contains('-=')) {
            step = -(int.tryParse(stepExpr.split('-=').last.trim()) ?? 1);
          }
          int iters = 0;
          while (iters < _maxIteracionesBucle) {
            final cond = switch (op) {
              '<' => val < end,
              '<=' => val <= end,
              '>' => val > end,
              _ => val >= end,
            };
            if (!cond) break;
            env[varName] = val;
            _ejecutarBloque(inst.subBloque!, env, buffer);
            val += step;
            iters++;
          }
          continue;
        }
        _ejecutarBloque(inst.subBloque!, env, buffer);
        continue;
      }

      final stmt = inst.encabezado.trim();
      if (stmt.isEmpty) continue;

      final mDecl = RegExp(
        r'^(?:const\s+|static\s+|volatile\s+)*(?:unsigned\s+|signed\s+)?'
        r'(?:int|float|double|bool|char|long|short|uint8_t|uint16_t|uint32_t|int8_t|int16_t|int32_t|size_t|String)'
        r'(?:\s*\*|\s*\[\s*\])?\s+([A-Za-z_]\w*)(?:\s*\[\s*\])?\s*=\s*(.+)$',
      ).firstMatch(stmt);
      if (mDecl != null) {
        env[mDecl.group(1)!] = _evaluarExpresion(mDecl.group(2)!, env);
        continue;
      }

      final mCall = RegExp(
        r'^(printf|puts|ESP_LOG[IWEDV]|Serial\.(?:println|print|printf))\s*\((.*)\)$',
        dotAll: true,
      ).firstMatch(stmt);
      if (mCall != null) {
        final fn = mCall.group(1)!;
        final args = _dividirArgs(mCall.group(2)!)
            .map((a) => _evaluarExpresion(a, env))
            .toList();
        if (fn == 'printf' && args.isNotEmpty) {
          buffer.write(_formatearC('${args[0]}', args.sublist(1)));
        } else if (fn == 'puts' && args.isNotEmpty) {
          buffer.write('${args[0]}\n');
        } else if (fn.startsWith('ESP_LOG') && args.length >= 2) {
          final lvl = fn.replaceFirst('ESP_LOG', '');
          buffer.write(
              '$lvl (${args[0]}): ${_formatearC('${args[1]}', args.sublist(2))}\n');
        } else if (fn == 'Serial.println') {
          buffer.write('${args.isNotEmpty ? args[0] : ''}\n');
        } else if (fn == 'Serial.print' && args.isNotEmpty) {
          buffer.write('${args[0]}');
        } else if (fn == 'Serial.printf' && args.isNotEmpty) {
          buffer.write(_formatearC('${args[0]}', args.sublist(1)));
        }
        continue;
      }

      final mAssign = RegExp(r'^([A-Za-z_]\w*)\s*=\s*(.+)$').firstMatch(stmt);
      if (mAssign != null && !mAssign.group(1)!.contains('(')) {
        env[mAssign.group(1)!] = _evaluarExpresion(mAssign.group(2)!, env);
      }
    }
  }

  static List<String> _dividirArgs(String argStr) {
    final args = <String>[];
    final cur = StringBuffer();
    int depth = 0;
    String? quote;
    int i = 0;
    while (i < argStr.length) {
      final ch = argStr[i];
      if (quote != null) {
        cur.write(ch);
        if (ch == '\\' && i + 1 < argStr.length) {
          cur.write(argStr[i + 1]);
          i += 2;
          continue;
        }
        if (ch == quote) quote = null;
        i++;
        continue;
      }
      if (ch == '"' || ch == "'") {
        quote = ch;
        cur.write(ch);
      } else if (ch == '(' || ch == '[' || ch == '{') {
        depth++;
        cur.write(ch);
      } else if (ch == ')' || ch == ']' || ch == '}') {
        if (depth > 0) depth--;
        cur.write(ch);
      } else if (ch == ',' && depth == 0) {
        args.add(cur.toString().trim());
        cur.clear();
      } else {
        cur.write(ch);
      }
      i++;
    }
    final tail = cur.toString().trim();
    if (tail.isNotEmpty) args.add(tail);
    return args;
  }

  static String _desescaparC(String text) {
    return text
        .replaceAll(r'\n', '\n')
        .replaceAll(r'\t', '\t')
        .replaceAll(r'\r', '\r')
        .replaceAll(r'\"', '"')
        .replaceAll(r"\'", "'")
        .replaceAll(r'\\', r'\');
  }

  static dynamic _evaluarExpresion(String raw, Map<String, dynamic> env) {
    final expr = raw.trim();
    if (expr.isEmpty) return '';
    if (expr.length >= 2 &&
        ((expr.startsWith('"') && expr.endsWith('"')) ||
            (expr.startsWith("'") && expr.endsWith("'")))) {
      return _desescaparC(expr.substring(1, expr.length - 1));
    }
    if (env.containsKey(expr)) return env[expr];
    if (expr == 'true') return 1;
    if (expr == 'false') return 0;

    final entero = int.tryParse(expr.replaceAll(RegExp(r'[uUlL]+$'), ''));
    if (entero != null) return entero;
    final real = double.tryParse(expr.replaceAll(RegExp(r'[fFlL]+$'), ''));
    if (real != null) return real;

    final bin = RegExp(r'^(.+?)\s*([+\-*/%])\s*(.+)$').firstMatch(expr);
    if (bin != null) {
      final left = _evaluarExpresion(bin.group(1)!, env);
      final right = _evaluarExpresion(bin.group(3)!, env);
      if (left is num && right is num) {
        return switch (bin.group(2)!) {
          '+' => left + right,
          '-' => left - right,
          '*' => left * right,
          '/' => right == 0
              ? 0
              : (left is int && right is int ? left ~/ right : left / right),
          '%' => right == 0 ? 0 : left % right,
          _ => expr,
        };
      }
    }
    return expr;
  }

  static String _formatearC(String fmt, List<dynamic> args) {
    int idx = 0;
    return fmt.replaceAllMapped(
      RegExp(r'%(%|(?:\.\d+)?[diufsxXceg]|l[duix]|zu)'),
      (m) {
        final spec = m.group(1)!;
        if (spec == '%') return '%';
        if (idx >= args.length) return m.group(0)!;
        final val = args[idx++];
        if (const {'d', 'i', 'u', 'ld', 'lu', 'zu'}.contains(spec)) {
          if (val is num) return val.toInt().toString();
          return int.tryParse('$val')?.toString() ?? '$val';
        }
        if (spec.endsWith('f')) {
          final dot = spec.indexOf('.');
          final prec = dot == -1
              ? 2
              : int.parse(spec.substring(dot + 1, spec.length - 1));
          if (val is num) return val.toDouble().toStringAsFixed(prec);
          return double.tryParse('$val')?.toStringAsFixed(prec) ?? '$val';
        }
        if (spec == 'x' && val is num) return val.toInt().toRadixString(16);
        if (spec == 'X' && val is num) {
          return val.toInt().toRadixString(16).toUpperCase();
        }
        return '$val';
      },
    );
  }
}

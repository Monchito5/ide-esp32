// Archivo: modules/editor/frontend/lib/nucleo/syntax_highlighter.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

/// Controlador de texto con resaltado de sintaxis C/C++/Arduino/ESP-IDF.
///
/// Responsabilidad asignada a Dev B (Cesar).
class CppSyntaxHighlighterController extends TextEditingController {
  CppSyntaxHighlighterController({super.text});

  String? _ultimoCodigoCache;
  int? _ultimaVarianteCache;
  double? _ultimoFontSizeCache;
  TextSpan? _spanCacheado;

  // Palabras reservadas estandar de C/C++
  static final Set<String> _palabrasReservadas = {
    'auto',
    'break',
    'case',
    'catch',
    'class',
    'const',
    'continue',
    'default',
    'delete',
    'do',
    'else',
    'enum',
    'explicit',
    'export',
    'extern',
    'for',
    'friend',
    'goto',
    'if',
    'inline',
    'mutable',
    'namespace',
    'new',
    'noexcept',
    'nullptr',
    'operator',
    'private',
    'protected',
    'public',
    'register',
    'reinterpret_cast',
    'return',
    'sizeof',
    'static',
    'static_assert',
    'static_cast',
    'struct',
    'switch',
    'template',
    'this',
    'throw',
    'try',
    'typedef',
    'typeid',
    'typename',
    'union',
    'using',
    'virtual',
    'volatile',
    'while',
  };

  // Tipos de datos en C/C++, FreeRTOS y embebidos ESP32 / ESP-IDF
  static final Set<String> _tiposDatos = {
    'void',
    'bool',
    'char',
    'short',
    'int',
    'long',
    'float',
    'double',
    'signed',
    'unsigned',
    'size_t',
    'uint8_t',
    'uint16_t',
    'uint32_t',
    'uint64_t',
    'int8_t',
    'int16_t',
    'int32_t',
    'int64_t',
    'String',
    'esp_err_t',
    'gpio_num_t',
    'gpio_config_t',
    'uart_port_t',
    'i2c_port_t',
    'spi_host_device_t',
    'nvs_handle_t',
    'esp_chip_info_t',
    'TaskHandle_t',
    'QueueHandle_t',
    'SemaphoreHandle_t',
    'TimerHandle_t',
    'EventGroupHandle_t',
    'TickType_t',
    'BaseType_t',
    'UBaseType_t',
  };

  // Funciones, macros y constantes de Arduino, FreeRTOS y Espressif ESP-IDF
  static final Set<String> _builtinsArduinoEsp32 = {
    'setup',
    'loop',
    'app_main',
    'printf',
    'snprintf',
    'pinMode',
    'digitalWrite',
    'digitalRead',
    'analogRead',
    'analogWrite',
    'analogReadMilliVolts',
    'delay',
    'delayMicroseconds',
    'micros',
    'millis',
    'pulseIn',
    'pulseInLong',
    'shiftIn',
    'shiftOut',
    'tone',
    'noTone',
    'attachInterrupt',
    'detachInterrupt',
    'interrupts',
    'noInterrupts',
    'Serial',
    'Serial1',
    'Serial2',
    'Wire',
    'SPI',
    'WiFi',
    'BluetoothSerial',
    'EEPROM',
    'HIGH',
    'LOW',
    'INPUT',
    'OUTPUT',
    'INPUT_PULLUP',
    'INPUT_PULLDOWN',
    'LED_BUILTIN',
    'true',
    'false',
    'CHANGE',
    'FALLING',
    'RISING',
    'esp_restart',
    'esp_deep_sleep_start',
    'esp_chip_info',
    'nvs_flash_init',
    'gpio_set_direction',
    'gpio_set_level',
    'gpio_get_level',
    'gpio_reset_pin',
    'vTaskDelay',
    'vTaskDelete',
    'xTaskCreate',
    'pdMS_TO_TICKS',
    'pdTRUE',
    'pdFALSE',
    'portMAX_DELAY',
    'ESP_LOGI',
    'ESP_LOGW',
    'ESP_LOGE',
    'ESP_LOGD',
    'ESP_LOGV',
    'ESP_ERROR_CHECK',
    'ESP_OK',
    'ESP_FAIL',
  };

  // Paleta Oscuro (Circuito / VSCode)
  static const Color colorPalabraClave = Color(0xFFC586C0);
  static const Color colorTipoDato = Color(0xFF4EC9B0);
  static const Color colorBuiltin = Color(0xFFDCDCAA);
  static const Color colorString = Color(0xFFCE9178);
  static const Color colorNumero = Color(0xFFB5CEA8);
  static const Color colorComentario = Color(0xFF6A9955);
  static const Color colorDirectiva = Color(0xFF9CDCFE);
  static const Color colorOperador = Color(0xFFD4D4D4);
  static const Color colorTextoPorDefecto = Color(0xFFD4D4D4);

  // Paleta Claro (Contraste WCAG 2.2 AA sobre blanco)
  static const Color _claroPalabraClave = Color(0xFF7A1FA2);
  static const Color _claroTipoDato = Color(0xFF00695C);
  static const Color _claroBuiltin = Color(0xFF795E26);
  static const Color _claroString = Color(0xFFA31515);
  static const Color _claroNumero = Color(0xFF098658);
  static const Color _claroComentario = Color(0xFF007000);
  static const Color _claroDirectiva = Color(0xFF0B6FA4);

  // Paleta Alto Contraste (Contraste >= 7:1 sobre #000000)
  static const Color _hcPalabraClave = Color(0xFFFF80FF);
  static const Color _hcTipoDato = Color(0xFF56F06A);
  static const Color _hcBuiltin = Color(0xFFFFE066);
  static const Color _hcString = Color(0xFFFFA07A);
  static const Color _hcNumero = Color(0xFF80FFB0);
  static const Color _hcComentario = Color(0xFF98FB98);
  static const Color _hcDirectiva = Color(0xFF58D5FF);

  static final RegExp _numeroRegex = RegExp(
    r'^(0x[0-9a-fA-F]+|\d+(\.\d+)?)$',
  );

  static final RegExp _tokenRegex = RegExp(
    r'(/\*[\s\S]*?\*/|//[^\n]*)'
    r'|(#[a-zA-Z_]+[^\n]*)'
    r'|("([^"\\]|\\.)*"|'
    r"'([^'\\]|\\.)*')"
    r'|\b(0x[0-9a-fA-F]+|\d+(\.\d+)?)\b'
    r'|([a-zA-Z_][a-zA-Z0-9_]*)'
    r'|([{}()\[\],;.+\-*/%=!<>|&~^?:]+)',
    multiLine: true,
  );

  @override
  TextSpan buildTextSpan({
    required BuildContext context,
    TextStyle? style,
    required bool withComposing,
  }) {
    final String codigo = text;
    if (codigo.isEmpty) {
      return TextSpan(style: style, text: '');
    }

    final TokensIde tokens = TokensIde.of(context);
    final bool esAltoContraste = tokens.grosorAnilloFoco >= 3.0;
    final int variante = esAltoContraste ? 2 : (tokens.esOscuro ? 1 : 0);
    final double? fontSize = style?.fontSize;

    if (_spanCacheado != null &&
        _ultimoCodigoCache == codigo &&
        _ultimaVarianteCache == variante &&
        _ultimoFontSizeCache == fontSize) {
      return _spanCacheado!;
    }

    final Color cClave = esAltoContraste
        ? _hcPalabraClave
        : (tokens.esOscuro ? colorPalabraClave : _claroPalabraClave);
    final Color cTipo = esAltoContraste
        ? _hcTipoDato
        : (tokens.esOscuro ? colorTipoDato : _claroTipoDato);
    final Color cBuiltin = esAltoContraste
        ? _hcBuiltin
        : (tokens.esOscuro ? colorBuiltin : _claroBuiltin);
    final Color cString = esAltoContraste
        ? _hcString
        : (tokens.esOscuro ? colorString : _claroString);
    final Color cNumero = esAltoContraste
        ? _hcNumero
        : (tokens.esOscuro ? colorNumero : _claroNumero);
    final Color cComentario = esAltoContraste
        ? _hcComentario
        : (tokens.esOscuro ? colorComentario : _claroComentario);
    final Color cDirectiva = esAltoContraste
        ? _hcDirectiva
        : (tokens.esOscuro ? colorDirectiva : _claroDirectiva);
    final Color cBase = esAltoContraste
        ? Colors.white
        : (tokens.esOscuro ? colorTextoPorDefecto : tokens.textoPrimario);

    final TextStyle baseStyle = (style ?? const TextStyle()).copyWith(
      fontFamily: 'monospace',
      color: cBase,
    );

    final List<TextSpan> spans = [];
    int ultimoIndice = 0;

    for (final Match match in _tokenRegex.allMatches(codigo)) {
      if (match.start > ultimoIndice) {
        spans.add(
          TextSpan(
            text: codigo.substring(ultimoIndice, match.start),
            style: baseStyle,
          ),
        );
      }

      final String matchText = match.group(0)!;

      if (matchText.startsWith('//') || matchText.startsWith('/*')) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(
              color: cComentario,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (matchText.startsWith('#')) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(
              color: cDirectiva,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
      } else if (matchText.startsWith('"') || matchText.startsWith("'")) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(color: cString),
          ),
        );
      } else if (_numeroRegex.hasMatch(matchText)) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(color: cNumero),
          ),
        );
      } else if (_palabrasReservadas.contains(matchText)) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(
              color: cClave,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
      } else if (_tiposDatos.contains(matchText)) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(
              color: cTipo,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      } else if (_builtinsArduinoEsp32.contains(matchText)) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(color: cBuiltin),
          ),
        );
      } else {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle,
          ),
        );
      }

      ultimoIndice = match.end;
    }

    if (ultimoIndice < codigo.length) {
      spans.add(
        TextSpan(
          text: codigo.substring(ultimoIndice),
          style: baseStyle,
        ),
      );
    }

    final result = TextSpan(style: baseStyle, children: spans);
    _ultimoCodigoCache = codigo;
    _ultimaVarianteCache = variante;
    _ultimoFontSizeCache = fontSize;
    _spanCacheado = result;
    return result;
  }
}

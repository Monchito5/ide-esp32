// Archivo: modules/editor/frontend/lib/nucleo/syntax_highlighter.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

/// Controlador de texto con resaltado de sintaxis C/C++/ESP-IDF/Arduino.
class CppSyntaxHighlighterController extends TextEditingController {
  CppSyntaxHighlighterController({super.text});

  String? _ultimoCodigoCache;
  int? _ultimaFirmaTemaCache;
  double? _ultimoFontSizeCache;
  TextSpan? _spanCacheado;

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

  static final RegExp _numeroRegex = RegExp(
    r'^(0x[0-9a-fA-F]+|\d+(\.\d+)?)$',
  );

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

  static final Set<String> _builtinsArduinoEsp32 = {
    'app_main',
    'printf',
    'snprintf',
    'ESP_LOGI',
    'ESP_LOGW',
    'ESP_LOGE',
    'ESP_LOGD',
    'ESP_LOGV',
    'ESP_OK',
    'ESP_FAIL',
    'ESP_ERROR_CHECK',
    'gpio_reset_pin',
    'gpio_set_direction',
    'gpio_set_level',
    'gpio_get_level',
    'GPIO_MODE_OUTPUT',
    'GPIO_MODE_INPUT',
    'GPIO_NUM_2',
    'GPIO_NUM_4',
    'pdMS_TO_TICKS',
    'pdTRUE',
    'pdFALSE',
    'portMAX_DELAY',
    'nvs_flash_init',
    'esp_chip_info',
    'setup',
    'loop',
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
    'vTaskDelay',
    'vTaskDelete',
    'xTaskCreate',
  };

  // Constantes legadas para compatibilidad hacia atras
  static const Color colorPalabraClave = Color(0xFFC586C0);
  static const Color colorTipoDato = Color(0xFF4EC9B0);
  static const Color colorBuiltin = Color(0xFFDCDCAA);
  static const Color colorString = Color(0xFFCE9178);
  static const Color colorNumero = Color(0xFFB5CEA8);
  static const Color colorComentario = Color(0xFF6A9955);
  static const Color colorDirectiva = Color(0xFF9CDCFE);
  static const Color colorOperador = Color(0xFFD4D4D4);
  static const Color colorTextoPorDefecto = Color(0xFFD4D4D4);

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

    final tokens = TokensIde.of(context);
    final int firmaTema = Object.hash(
      tokens.sintaxisTexto,
      tokens.sintaxisPalabraClave,
      tokens.sintaxisComentario,
      tokens.grosorAnilloFoco,
    );
    final double? fontSize = style?.fontSize;

    if (_spanCacheado != null &&
        _ultimoCodigoCache == codigo &&
        _ultimaFirmaTemaCache == firmaTema &&
        _ultimoFontSizeCache == fontSize) {
      return _spanCacheado!;
    }

    final TextStyle baseStyle = (style ?? const TextStyle()).copyWith(
      fontFamily: 'JetBrains Mono',
      fontFamilyFallback: const ['Consolas', 'Courier New', 'monospace'],
      fontFeatures: const [FontFeature.tabularFigures()],
      color: tokens.sintaxisTexto,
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
              color: tokens.sintaxisComentario,
              fontStyle: FontStyle.italic,
            ),
          ),
        );
      } else if (matchText.startsWith('#')) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(
              color: tokens.sintaxisDirectiva,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
      } else if (matchText.startsWith('"') || matchText.startsWith("'")) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(color: tokens.sintaxisCadena),
          ),
        );
      } else if (_numeroRegex.hasMatch(matchText)) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(color: tokens.sintaxisNumero),
          ),
        );
      } else if (_palabrasReservadas.contains(matchText)) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(
              color: tokens.sintaxisPalabraClave,
              fontWeight: FontWeight.bold,
            ),
          ),
        );
      } else if (_tiposDatos.contains(matchText)) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(
              color: tokens.sintaxisTipo,
              fontWeight: FontWeight.w600,
            ),
          ),
        );
      } else if (_builtinsArduinoEsp32.contains(matchText)) {
        spans.add(
          TextSpan(
            text: matchText,
            style: baseStyle.copyWith(color: tokens.sintaxisBuiltin),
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
    _ultimaFirmaTemaCache = firmaTema;
    _ultimoFontSizeCache = fontSize;
    _spanCacheado = result;
    return result;
  }
}

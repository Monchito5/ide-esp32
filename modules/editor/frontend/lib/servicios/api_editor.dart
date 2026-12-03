// Archivo: modules/editor/frontend/lib/servicios/api_editor.dart
import 'dart:convert';
import 'package:http/http.dart' as http;

/// Cliente HTTP para el backend del modulo Editor con timeouts y cierre limpio.
class ApiEditor {
  ApiEditor({
    String? urlBase,
    http.Client? cliente,
    this.timeout = const Duration(seconds: 10),
  })  : urlBase = urlBase ?? 'http://127.0.0.1:8765/api/v1/editor',
        _cliente = cliente ?? http.Client();

  final String urlBase;
  final http.Client _cliente;
  final Duration timeout;

  String _extraerErrorHttp(http.Response respuesta) {
    try {
      final decoded = jsonDecode(respuesta.body);
      if (decoded is Map<String, dynamic>) {
        final detalle = decoded['detail'] ?? decoded['error'];
        if (detalle != null && detalle.toString().isNotEmpty) {
          return detalle.toString();
        }
      }
    } catch (_) {
      // Ignora cuerpos no JSON.
    }
    return 'Error HTTP ${respuesta.statusCode}';
  }

  /// Formatea codigo C/C++/Arduino/ESP-IDF mediante el backend.
  Future<Map<String, dynamic>> formatearCodigo(
    String codigo, {
    int tabSize = 2,
  }) async {
    try {
      final respuesta = await _cliente
          .post(
            Uri.parse('$urlBase/formato'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'codigo': codigo,
              'tab_size': tabSize,
            }),
          )
          .timeout(timeout);
      if (respuesta.statusCode == 200) {
        return jsonDecode(respuesta.body) as Map<String, dynamic>;
      }
      return {
        'exitoso': false,
        'codigo_formateado': codigo,
        'error': _extraerErrorHttp(respuesta),
      };
    } catch (e) {
      return {
        'exitoso': false,
        'codigo_formateado': codigo,
        'error': e.toString(),
      };
    }
  }

  /// Busca coincidencias en los archivos del proyecto.
  Future<Map<String, dynamic>> buscarEnArchivos(
    String termino, {
    String? directorio,
    bool sensibleMayusculas = false,
    bool palabraCompleta = false,
  }) async {
    try {
      final respuesta = await _cliente
          .post(
            Uri.parse('$urlBase/buscar-archivos'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'termino': termino,
              'directorio': directorio,
              'sensible_mayusculas': sensibleMayusculas,
              'palabra_completa': palabraCompleta,
            }),
          )
          .timeout(timeout);
      if (respuesta.statusCode == 200) {
        return jsonDecode(respuesta.body) as Map<String, dynamic>;
      }
      return {
        'exitoso': false,
        'total_coincidencias': 0,
        'archivos': [],
        'error': _extraerErrorHttp(respuesta),
      };
    } catch (e) {
      return {
        'exitoso': false,
        'total_coincidencias': 0,
        'archivos': [],
        'error': e.toString(),
      };
    }
  }

  /// Reemplaza texto en los archivos del proyecto.
  Future<Map<String, dynamic>> reemplazarEnArchivos(
    String termino,
    String reemplazo, {
    String? directorio,
    bool sensibleMayusculas = false,
    bool palabraCompleta = false,
  }) async {
    try {
      final respuesta = await _cliente
          .post(
            Uri.parse('$urlBase/reemplazar-archivos'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'termino': termino,
              'reemplazo': reemplazo,
              'directorio': directorio,
              'sensible_mayusculas': sensibleMayusculas,
              'palabra_completa': palabraCompleta,
            }),
          )
          .timeout(timeout);
      if (respuesta.statusCode == 200) {
        return jsonDecode(respuesta.body) as Map<String, dynamic>;
      }
      return {
        'exitoso': false,
        'archivos_modificados': 0,
        'total_reemplazos': 0,
        'error': _extraerErrorHttp(respuesta),
      };
    } catch (e) {
      return {
        'exitoso': false,
        'archivos_modificados': 0,
        'total_reemplazos': 0,
        'error': e.toString(),
      };
    }
  }

  /// Obtiene la configuracion guardada del editor.
  Future<Map<String, dynamic>> obtenerConfiguracion() async {
    try {
      final respuesta = await _cliente
          .get(Uri.parse('$urlBase/configuracion'))
          .timeout(timeout);
      if (respuesta.statusCode == 200) {
        return jsonDecode(respuesta.body) as Map<String, dynamic>;
      }
      return {};
    } catch (_) {
      return {};
    }
  }

  /// Actualiza la configuracion persistida del editor.
  Future<Map<String, dynamic>> actualizarConfiguracion(
    Map<String, dynamic> valores,
  ) async {
    try {
      final respuesta = await _cliente
          .put(
            Uri.parse('$urlBase/configuracion'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode(valores),
          )
          .timeout(timeout);
      if (respuesta.statusCode == 200) {
        return jsonDecode(respuesta.body) as Map<String, dynamic>;
      }
      return {
        'exitoso': false,
        'error': _extraerErrorHttp(respuesta),
      };
    } catch (e) {
      return {'exitoso': false, 'error': e.toString()};
    }
  }

  /// Libera los recursos del cliente HTTP subyacente.
  void dispose() {
    _cliente.close();
  }
}

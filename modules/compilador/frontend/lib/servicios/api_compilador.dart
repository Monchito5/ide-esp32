// Archivo: modules/compilador/frontend/lib/servicios/api_compilador.dart
import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;

/// Cliente HTTP para el backend del modulo Compilador (/api/v1/compilador).
class ApiCompilador {
  ApiCompilador({
    String? baseUrl,
    http.Client? client,
  })  : baseUrl = baseUrl ?? 'http://127.0.0.1:8765/api/v1/compilador',
        _client = client ?? http.Client();

  final String baseUrl;
  final http.Client _client;

  static const Duration _timeoutCorto = Duration(seconds: 12);
  static const Duration _timeoutLargo = Duration(minutes: 10);

  Future<Map<String, dynamic>> obtenerSalud() async {
    try {
      final resp = await _client
          .get(Uri.parse('$baseUrl/health'))
          .timeout(_timeoutCorto);
      if (resp.statusCode == 200) {
        return jsonDecode(resp.body) as Map<String, dynamic>;
      }
      return {'status': 'ERROR', 'idfError': 'HTTP ${resp.statusCode}'};
    } catch (e) {
      return {'status': 'OFFLINE', 'idfError': e.toString()};
    }
  }

  Future<List<Map<String, dynamic>>> obtenerPlacas() async {
    try {
      final resp = await _client
          .get(Uri.parse('$baseUrl/boards'))
          .timeout(_timeoutCorto);
      if (resp.statusCode == 200) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        return ((d['boards'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return const [
      {'id': 'esp32', 'name': 'ESP32'},
      {'id': 'esp32s2', 'name': 'ESP32-S2'},
      {'id': 'esp32s3', 'name': 'ESP32-S3'},
      {'id': 'esp32c3', 'name': 'ESP32-C3'},
      {'id': 'esp32c6', 'name': 'ESP32-C6'},
      {'id': 'esp32h2', 'name': 'ESP32-H2'},
    ];
  }

  Future<Map<String, dynamic>> compilar({
    required String projectName,
    required String target,
    required List<Map<String, String>> files,
    bool cancelPrevious = true,
  }) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('$baseUrl/compile'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'projectName': projectName,
              'target': target,
              'files': files,
              'cancelPrevious': cancelPrevious,
            }),
          )
          .timeout(_timeoutLargo);
      if (resp.body.trim().isEmpty) {
        return {
          'success': false,
          'message': 'Respuesta vacia del servidor (HTTP ${resp.statusCode}).',
          'errors': const [],
          'diagnostics': const [],
        };
      }
      final datos = jsonDecode(resp.body) as Map<String, dynamic>;
      return datos;
    } on TimeoutException {
      return {
        'success': false,
        'message': 'Tiempo de espera agotado al compilar.',
        'errors': const [],
        'diagnostics': const [],
      };
    } catch (e) {
      return {
        'success': false,
        'message': 'No se pudo conectar al compilador: $e',
        'errors': const [],
        'diagnostics': const [],
      };
    }
  }

  Future<void> cancelarCompilacion(
      {String projectName = 'esp32_sketch'}) async {
    try {
      await _client
          .post(
            Uri.parse('$baseUrl/compile/cancel'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'projectName': projectName}),
          )
          .timeout(const Duration(seconds: 4));
    } catch (_) {}
  }

  Future<List<Map<String, dynamic>>> listarProyectos() async {
    try {
      final resp = await _client
          .get(Uri.parse('$baseUrl/projects'))
          .timeout(_timeoutCorto);
      if (resp.statusCode == 200) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        return ((d['projects'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<List<Map<String, dynamic>>> listarPuertos() async {
    try {
      final resp =
          await _client.get(Uri.parse('$baseUrl/ports')).timeout(_timeoutCorto);
      if (resp.statusCode == 200) {
        final d = jsonDecode(resp.body) as Map<String, dynamic>;
        return ((d['ports'] as List?) ?? const [])
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (_) {}
    return const [];
  }

  Future<Map<String, dynamic>> verificarConexion(String port) async {
    try {
      final uri = Uri.parse(
        '$baseUrl/ports/check?port=${Uri.encodeQueryComponent(port)}',
      );
      final resp = await _client.get(uri).timeout(const Duration(seconds: 25));
      return jsonDecode(resp.body) as Map<String, dynamic>;
    } catch (e) {
      return {
        'success': false,
        'connected': false,
        'message': 'Error al sondear $port: $e',
      };
    }
  }

  Future<Map<String, dynamic>> buscarComponentes(String query) async {
    try {
      final uri = Uri.parse(
        '$baseUrl/components/search?q=${Uri.encodeQueryComponent(query)}',
      );
      final resp = await _client.get(uri).timeout(_timeoutCorto);
      return jsonDecode(resp.body) as Map<String, dynamic>;
    } catch (e) {
      return {
        'success': false,
        'error': 'Error al consultar componentes: $e',
        'components': const [],
      };
    }
  }

  Future<Map<String, dynamic>> agregarComponente({
    required String projectName,
    required String component,
  }) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('$baseUrl/components/add'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'projectName': projectName,
              'component': component,
            }),
          )
          .timeout(const Duration(seconds: 30));
      return jsonDecode(resp.body) as Map<String, dynamic>;
    } catch (e) {
      return {
        'success': false,
        'error': 'No se pudo agregar componente: $e',
      };
    }
  }

  Future<Map<String, dynamic>> iniciarFlasheo({
    required String port,
    required String projectName,
    int baudrate = 460800,
  }) async {
    try {
      final resp = await _client
          .post(
            Uri.parse('$baseUrl/flash'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'port': port,
              'projectName': projectName,
              'baudrate': baudrate,
            }),
          )
          .timeout(_timeoutCorto);
      return jsonDecode(resp.body) as Map<String, dynamic>;
    } catch (e) {
      return {
        'success': false,
        'message': 'Error al iniciar flasheo: $e',
      };
    }
  }

  Future<Map<String, dynamic>> consultarFlasheo(String jobId) async {
    try {
      final resp = await _client
          .get(Uri.parse('$baseUrl/flash/$jobId'))
          .timeout(_timeoutCorto);
      return jsonDecode(resp.body) as Map<String, dynamic>;
    } catch (e) {
      return {
        'success': false,
        'done': true,
        'message': 'Error al consultar progreso: $e',
      };
    }
  }
}

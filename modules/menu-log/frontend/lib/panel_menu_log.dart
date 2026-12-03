import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:ide_core/ide_core.dart';

/// Widget integrable en el shell Flutter existente para el modulo Menu-Log.
class PanelMenuLog extends StatefulWidget {
  final Uri apiBase;
  final ValueChanged<String>? onNavigate;
  const PanelMenuLog({super.key, required this.apiBase, this.onNavigate});
  @override
  State<PanelMenuLog> createState() => _PanelMenuLogState();
}

class _PanelMenuLogState extends State<PanelMenuLog> {
  static const sections = [
    'Archivo',
    'Editar',
    'Sketch',
    'Herramientas',
    'Ayuda',
  ];
  final projectPath = TextEditingController();
  final messages = <Map<String, dynamic>>[];
  Timer? timer;
  String selected = 'Sketch';
  String filter = 'TODOS';
  String? jobId;
  String jobStatus = '';
  int lastId = 0;
  bool busy = false;
  bool _actualizando = false;

  Uri endpoint(String path, [Map<String, String>? query]) => widget.apiBase
      .resolve('api/v1/menu-log/$path')
      .replace(queryParameters: query);

  @override
  void initState() {
    super.initState();
    refresh();
    timer = Timer.periodic(const Duration(seconds: 2), (_) => refresh());
  }

  @override
  void dispose() {
    timer?.cancel();
    projectPath.dispose();
    super.dispose();
  }

  Future<void> refresh() async {
    if (_actualizando) return;
    _actualizando = true;
    try {
      final response = await http
          .get(endpoint('logs', {'after_id': '$lastId'}))
          .timeout(const Duration(seconds: 4));
      if (!mounted || response.statusCode != 200) return;
      final body = jsonDecode(response.body) as Map<String, dynamic>;
      final items = (body['messages'] as List).cast<Map<String, dynamic>>();
      if (jobId != null) {
        final statusResponse = await http
            .get(endpoint('compile/$jobId'))
            .timeout(const Duration(seconds: 4));
        if (mounted && statusResponse.statusCode == 200) {
          final status = (jsonDecode(statusResponse.body)
              as Map<String, dynamic>)['status'] as String;
          setState(() {
            jobStatus = status;
            busy = status == 'queued' || status == 'running';
          });
          if (!busy) jobId = null;
        }
      }
      if (!mounted) return;
      setState(() {
        messages.addAll(items);
        if (messages.length > 1000) {
          messages.removeRange(0, messages.length - 1000);
        }
        if (items.isNotEmpty) lastId = items.last['id'] as int;
      });
    } catch (_) {
      // Se vuelve a intentar automaticamente; no bloquear la interfaz.
    } finally {
      _actualizando = false;
    }
  }

  Future<void> compile() async {
    if (busy || projectPath.text.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      final response = await http
          .post(
            endpoint('compile'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'project_path': projectPath.text.trim()}),
          )
          .timeout(const Duration(seconds: 8));
      if (!mounted) return;
      if (response.statusCode != 202) {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      setState(() {
        jobId = data['job_id'] as String;
        jobStatus = 'queued';
      });
    } catch (error) {
      if (mounted) {
        setState(() => busy = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('$error')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    final filtered = messages
        .where((m) => filter == 'TODOS' || m['level'] == filter)
        .toList();
    return Container(
      color: tokens.fondo,
      child: Row(
        children: [
          SizedBox(
            width: 180,
            child: Material(
              color: tokens.superficie,
              child: ListView(
                children: sections
                    .map(
                      (section) => ListTile(
                        title: Text(
                          section,
                          style: TextStyle(color: tokens.textoPrimario),
                        ),
                        selected: selected == section,
                        selectedColor: tokens.primario,
                        onTap: () {
                          setState(() => selected = section);
                          widget.onNavigate?.call(section);
                        },
                      ),
                    )
                    .toList(),
              ),
            ),
          ),
          VerticalDivider(width: 1, color: tokens.bordeControl),
          Expanded(
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: projectPath,
                          decoration: const InputDecoration(
                            labelText:
                                'Ruta del proyecto en el servidor ESP-IDF',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: busy ? null : compile,
                        child: Text(busy ? 'Compilando...' : 'Compilar'),
                      ),
                    ],
                  ),
                ),
                if (jobStatus.isNotEmpty)
                  Text(
                    'Estado: $jobStatus',
                    style: TextStyle(color: tokens.textoSecundario),
                  ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      Text('Log',
                          style: TextStyle(
                              fontWeight: FontWeight.bold,
                              color: tokens.textoPrimario)),
                      const SizedBox(width: 12),
                      DropdownButton<String>(
                        value: filter,
                        dropdownColor: tokens.superficieElevada,
                        style: TextStyle(
                            color: tokens.textoPrimario, fontSize: 12),
                        items: ['TODOS', 'INFO', 'SUCCESS', 'WARNING', 'ERROR']
                            .map((v) =>
                                DropdownMenuItem(value: v, child: Text(v)))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) setState(() => filter = v);
                        },
                      ),
                      IconButton(
                        onPressed: refresh,
                        icon: const Icon(Icons.refresh),
                        tooltip: 'Actualizar',
                      ),
                      TextButton(
                        onPressed: () => setState(() {
                          messages.clear();
                        }),
                        child: const Text('Limpiar vista'),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    color: tokens.lienzo,
                    child: ListView.builder(
                      itemCount: filtered.length,
                      itemBuilder: (_, i) {
                        final lvl =
                            filtered[i]['level']?.toString().toUpperCase() ??
                                'INFO';
                        final color = lvl == 'ERROR'
                            ? tokens.error
                            : (lvl == 'WARNING'
                                ? tokens.advertencia
                                : (lvl == 'SUCCESS'
                                    ? tokens.exito
                                    : tokens.textoPrimario));
                        return Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 3,
                          ),
                          child: SelectableText(
                            '[${filtered[i]['timestamp']}] [${filtered[i]['level']}] '
                            '${filtered[i]['source']}: ${filtered[i]['message']}',
                            style: TemaIde.estiloTabular(
                                fontSize: 12, color: color),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

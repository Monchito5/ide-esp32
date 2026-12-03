// Archivo: modules/simulacion/frontend/lib/widgets/simulation_controls.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import '../api_simulacion.dart';

/// Controles de simulacion: iniciar, detener, reiniciar, flashear.
class SimulationControls extends StatefulWidget {
  const SimulationControls({
    super.key,
    required this.api,
    required this.sesionId,
  });

  final ApiSimulacion api;
  final String sesionId;

  @override
  State<SimulationControls> createState() => _SimulationControlsState();
}

class _SimulationControlsState extends State<SimulationControls> {
  Map<String, dynamic> _estado = {};
  bool _cargando = false;

  @override
  void initState() {
    super.initState();
    _cargarEstado();
  }

  Future<void> _cargarEstado() async {
    final r = await widget.api.obtenerSesion(widget.sesionId);
    if (!mounted) return;
    if (r.ok) {
      setState(() => _estado = r.data ?? {});
    }
  }

  Future<void> _ejecutarAccion(
    String accion,
    Future<ResultadoApi<Map<String, dynamic>>> future,
  ) async {
    setState(() => _cargando = true);
    final r = await future;
    if (!mounted) return;
    setState(() => _cargando = false);
    final tokens = TokensIde.of(context);
    if (!r.ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error: ${r.error}',
              style: TextStyle(color: tokens.sobrePrimario)),
          backgroundColor: tokens.error,
        ),
      );
    } else {
      setState(() => _estado = r.data ?? {});
    }
  }

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    final estado = (_estado['estado'] ?? 'desconocido').toString();
    final estaActiva = estado == 'iniciada';
    final colorEstado = estaActiva ? tokens.exito : tokens.textoSecundario;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Controles de Simulacion',
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 16,
                color: tokens.textoPrimario,
              ),
            ),
            if (_cargando) const LinearProgressIndicator(),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text('Estado:',
                    style: TextStyle(color: tokens.textoSecundario)),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colorEstado.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: colorEstado),
                  ),
                  child: Text(
                    estado.toUpperCase(),
                    style: TextStyle(
                      color: colorEstado,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ElevatedButton.icon(
                  icon: const Icon(Icons.play_arrow),
                  label: const Text('Iniciar'),
                  onPressed: estaActiva
                      ? null
                      : () => _ejecutarAccion(
                            'iniciar',
                            widget.api.iniciarSesion(widget.sesionId),
                          ),
                ),
                ElevatedButton.icon(
                  icon: const Icon(Icons.stop),
                  label: const Text('Detener'),
                  onPressed: !estaActiva
                      ? null
                      : () => _ejecutarAccion(
                            'detener',
                            widget.api.detenerSesion(widget.sesionId),
                          ),
                ),
                ElevatedButton.icon(
                  icon: const Icon(Icons.restart_alt),
                  label: const Text('Reiniciar'),
                  onPressed: !estaActiva
                      ? null
                      : () => _ejecutarAccion(
                            'reiniciar',
                            widget.api.reiniciarSesion(widget.sesionId),
                          ),
                ),
                ElevatedButton.icon(
                  icon: const Icon(Icons.file_upload),
                  label: const Text('Flashear'),
                  onPressed:
                      !estaActiva ? null : () => _mostrarDialogoFlashear(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              _estado['firmware_cargado'] != null
                  ? 'Firmware: ${_estado['firmware_cargado']}'
                  : 'Sin firmware cargado',
              style: TextStyle(fontSize: 12, color: tokens.textoSecundario),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _mostrarDialogoFlashear() async {
    String archivo = '';
    String direccion = '0x10000';
    final messenger = ScaffoldMessenger.of(context);
    final tokens = TokensIde.of(context);

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Flashear Firmware'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              decoration: const InputDecoration(labelText: 'Archivo (.bin)'),
              onChanged: (v) => archivo = v,
            ),
            const SizedBox(height: 8),
            TextField(
              decoration: const InputDecoration(labelText: 'Direccion'),
              onChanged: (v) => direccion = v,
            ),
          ],
        ),
        actions: [
          TextButton(
            child: const Text('Cancelar'),
            onPressed: () => Navigator.of(dialogCtx).pop(),
          ),
          ElevatedButton(
            child: const Text('Flashear'),
            onPressed: () async {
              Navigator.of(dialogCtx).pop();
              final r = await widget.api.flashearSesion(widget.sesionId, {
                'archivo': archivo,
                'direccion': direccion,
              });
              if (!mounted) return;
              if (!r.ok) {
                messenger.showSnackBar(
                  SnackBar(
                    content: Text('Error: ${r.error}',
                        style: TextStyle(color: tokens.sobrePrimario)),
                    backgroundColor: tokens.error,
                  ),
                );
              } else {
                setState(() => _estado = r.data ?? {});
              }
            },
          ),
        ],
      ),
    );
  }
}

// Archivo: modules/simulacion/frontend/lib/widgets/virtual_board.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

/// Widget que representa visualmente una placa ESP32 virtual.
class VirtualBoard extends StatelessWidget {
  const VirtualBoard({
    super.key,
    required this.estado,
    this.chipModelo = 'ESP32-S3',
  });

  final String estado;
  final String chipModelo;

  @override
  Widget build(BuildContext context) {
    final tokens = TokensIde.of(context);
    final activa = estado == 'iniciada';
    final colorEstado = activa ? tokens.exito : tokens.textoSecundario;

    return Card(
      elevation: 2,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 240, maxWidth: 280),
        child: Container(
          decoration: BoxDecoration(
            color: tokens.superficie,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: tokens.bordeControl),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(
                  color: tokens.superficieElevada,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(8),
                    topRight: Radius.circular(8),
                  ),
                  border:
                      Border(bottom: BorderSide(color: tokens.bordeControl)),
                ),
                child: Center(
                  child: Text(
                    'ESP32 Virtual',
                    style: TextStyle(
                      color: tokens.textoPrimario,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: tokens.secundario.withOpacity(0.22),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: tokens.secundario, width: 2),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      chipModelo.replaceAll('ESP32-', ''),
                      style: TextStyle(
                        color: tokens.textoPrimario,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      'CPU',
                      style: TextStyle(
                        color: tokens.textoSecundario,
                        fontSize: 8,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colorEstado.withOpacity(0.18),
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: colorEstado, width: 1),
                ),
                child: Text(
                  estado.toUpperCase(),
                  style: TextStyle(
                    color: colorEstado,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _ledIndicador(tokens, 'PWR', activa),
                  const SizedBox(width: 8),
                  _ledIndicador(tokens, 'TX', activa),
                  const SizedBox(width: 8),
                  _ledIndicador(tokens, 'RX', activa),
                ],
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }

  Widget _ledIndicador(TokensIde tokens, String nombre, bool encendido) {
    return Column(
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(
            color: encendido ? tokens.exito : tokens.superficieElevada,
            shape: BoxShape.circle,
            border: Border.all(color: tokens.bordeControl, width: 1),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          nombre,
          style: TextStyle(color: tokens.textoSecundario, fontSize: 8),
        ),
      ],
    );
  }
}

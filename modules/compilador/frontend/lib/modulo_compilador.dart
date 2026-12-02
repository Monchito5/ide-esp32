// Archivo: modules/compilador/frontend/lib/modulo_compilador.dart
import 'package:flutter/material.dart';
import 'package:ide_core/ide_core.dart';

import 'ui/vistas/vista_compilador.dart';

/// Modulo integrado de compilacion ESP-IDF, verificacion de chip y flasheo.
class ModuloCompilador implements ModuloIde {
  ModuloCompilador({EstadoEspacioTrabajoIde? espacioTrabajo})
      : _espacioTrabajo = espacioTrabajo;

  final EstadoEspacioTrabajoIde? _espacioTrabajo;

  @override
  String get id => 'compilador';

  @override
  String get nombre => 'Compilador';

  @override
  IconData get icono => Icons.precision_manufacturing;

  @override
  Widget construirVista(BuildContext context) {
    return VistaCompilador(espacioTrabajo: _espacioTrabajo);
  }
}

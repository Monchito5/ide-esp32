// Archivo: modules/simulacion/frontend/lib/ui/lienzo/semantica_parte.dart
import 'package:flutter/widgets.dart';

/// Envuelve una parte del circuito con su descripcion accesible (Seccion 6.11).
class SemanticaParte extends StatelessWidget {
  const SemanticaParte({
    super.key,
    required this.descripcion,
    required this.seleccionada,
    required this.alSeleccionar,
    required this.hijo,
  });

  final String descripcion;
  final bool seleccionada;
  final VoidCallback alSeleccionar;
  final Widget hijo;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: descripcion,
      selected: seleccionada,
      button: true,
      onTap: alSeleccionar,
      child: ExcludeSemantics(child: hijo),
    );
  }
}

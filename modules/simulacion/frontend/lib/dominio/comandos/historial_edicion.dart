// Archivo: modules/simulacion/frontend/lib/dominio/comandos/historial_edicion.dart
// Capa de dominio puro: PROHIBIDO importar dart:ui, dart:io o package:flutter.

import '../diagrama.dart';

/// Operacion reversible sobre el diagrama (Seccion 6.2).
abstract class ComandoEdicion {
  const ComandoEdicion();

  /// Devuelve el diagrama resultante de aplicar la operacion.
  Diagrama aplicar(Diagrama diagrama);

  /// Devuelve el diagrama resultante de deshacer la operacion.
  Diagrama revertir(Diagrama diagrama);
}

/// Agrega una nueva parte al diagrama.
class ComandoAgregarParte extends ComandoEdicion {
  const ComandoAgregarParte(this.parte);

  final Parte parte;

  @override
  Diagrama aplicar(Diagrama diagrama) {
    final nuevas = List<Parte>.of(diagrama.partes)
      ..removeWhere((p) => p.id == parte.id)
      ..add(parte);
    return diagrama.copyWith(partes: nuevas);
  }

  @override
  Diagrama revertir(Diagrama diagrama) {
    final nuevas = diagrama.partes.where((p) => p.id != parte.id).toList();
    return diagrama.copyWith(partes: nuevas);
  }
}

/// Mueve una parte desde su posicion previa a una nueva posicion (un solo comando al soltar).
class ComandoMoverParte extends ComandoEdicion {
  const ComandoMoverParte({
    required this.idParte,
    required this.leftAnterior,
    required this.topAnterior,
    required this.leftNuevo,
    required this.topNuevo,
  });

  final String idParte;
  final double leftAnterior;
  final double topAnterior;
  final double leftNuevo;
  final double topNuevo;

  @override
  Diagrama aplicar(Diagrama diagrama) {
    return diagrama.copyWith(
      partes: diagrama.partes
          .map(
            (p) => p.id == idParte
                ? p.copyWith(left: leftNuevo, top: topNuevo)
                : p,
          )
          .toList(),
    );
  }

  @override
  Diagrama revertir(Diagrama diagrama) {
    return diagrama.copyWith(
      partes: diagrama.partes
          .map(
            (p) => p.id == idParte
                ? p.copyWith(left: leftAnterior, top: topAnterior)
                : p,
          )
          .toList(),
    );
  }
}

/// Rota una parte 90 grados (o a un angulo especifico) de forma reversible.
class ComandoRotarParte extends ComandoEdicion {
  const ComandoRotarParte({
    required this.idParte,
    required this.rotacionAnterior,
    required this.rotacionNueva,
  });

  final String idParte;
  final int rotacionAnterior;
  final int rotacionNueva;

  @override
  Diagrama aplicar(Diagrama diagrama) {
    return diagrama.copyWith(
      partes: diagrama.partes
          .map((p) => p.id == idParte ? p.copyWith(rotate: rotacionNueva) : p)
          .toList(),
    );
  }

  @override
  Diagrama revertir(Diagrama diagrama) {
    return diagrama.copyWith(
      partes: diagrama.partes
          .map(
              (p) => p.id == idParte ? p.copyWith(rotate: rotacionAnterior) : p)
          .toList(),
    );
  }
}

/// Modifica un atributo configurable de una parte en el inspector.
class ComandoActualizarAtributoParte extends ComandoEdicion {
  const ComandoActualizarAtributoParte({
    required this.idParte,
    required this.clave,
    required this.valorAnterior,
    required this.valorNuevo,
  });

  final String idParte;
  final String clave;
  final String? valorAnterior;
  final String valorNuevo;

  @override
  Diagrama aplicar(Diagrama diagrama) {
    return diagrama.copyWith(
      partes: diagrama.partes.map((p) {
        if (p.id != idParte) return p;
        final nuevoMapa = Map<String, String>.of(p.attrs)..[clave] = valorNuevo;
        return p.copyWith(attrs: nuevoMapa);
      }).toList(),
    );
  }

  @override
  Diagrama revertir(Diagrama diagrama) {
    return diagrama.copyWith(
      partes: diagrama.partes.map((p) {
        if (p.id != idParte) return p;
        final nuevoMapa = Map<String, String>.of(p.attrs);
        if (valorAnterior == null) {
          nuevoMapa.remove(clave);
        } else {
          nuevoMapa[clave] = valorAnterior!;
        }
        return p.copyWith(attrs: nuevoMapa);
      }).toList(),
    );
  }
}

/// Elimina una parte y todos los cables conectados a ella en una sola operacion atomica.
class ComandoEliminarParte extends ComandoEdicion {
  const ComandoEliminarParte({
    required this.parteEliminada,
    required this.cablesEliminados,
  });

  final Parte parteEliminada;
  final List<Cable> cablesEliminados;

  @override
  Diagrama aplicar(Diagrama diagrama) {
    return diagrama.copyWith(
      partes: diagrama.partes.where((p) => p.id != parteEliminada.id).toList(),
      cables: diagrama.cables
          .where((c) => !c.conectaParte(parteEliminada.id))
          .toList(),
    );
  }

  @override
  Diagrama revertir(Diagrama diagrama) {
    final nuevasPartes = List<Parte>.of(diagrama.partes)..add(parteEliminada);
    final nuevosCables = List<Cable>.of(diagrama.cables)
      ..addAll(cablesEliminados);
    return diagrama.copyWith(partes: nuevasPartes, cables: nuevosCables);
  }
}

/// Conecta dos pines mediante un nuevo cable.
class ComandoConectarCable extends ComandoEdicion {
  const ComandoConectarCable(this.cable);

  final Cable cable;

  @override
  Diagrama aplicar(Diagrama diagrama) {
    final nuevos = List<Cable>.of(diagrama.cables)
      ..removeWhere((c) => c.id == cable.id)
      ..add(cable);
    return diagrama.copyWith(cables: nuevos);
  }

  @override
  Diagrama revertir(Diagrama diagrama) {
    return diagrama.copyWith(
      cables: diagrama.cables.where((c) => c.id != cable.id).toList(),
    );
  }
}

/// Elimina un cable existente.
class ComandoEliminarCable extends ComandoEdicion {
  const ComandoEliminarCable(this.cable);

  final Cable cable;

  @override
  Diagrama aplicar(Diagrama diagrama) {
    return diagrama.copyWith(
      cables: diagrama.cables.where((c) => c.id != cable.id).toList(),
    );
  }

  @override
  Diagrama revertir(Diagrama diagrama) {
    final nuevos = List<Cable>.of(diagrama.cables)..add(cable);
    return diagrama.copyWith(cables: nuevos);
  }
}

/// Pila de operaciones hechas y deshechas (Seccion 6.2).
class HistorialEdicion {
  static const int limiteHistorial = 200;

  final List<ComandoEdicion> _hechos = <ComandoEdicion>[];
  final List<ComandoEdicion> _deshechos = <ComandoEdicion>[];

  bool get puedeDeshacer => _hechos.isNotEmpty;
  bool get puedeRehacer => _deshechos.isNotEmpty;

  /// Aplica un comando y lo registra; descarta lo que se podia rehacer.
  Diagrama ejecutar(ComandoEdicion comando, Diagrama actual) {
    _hechos.add(comando);
    if (_hechos.length > limiteHistorial) _hechos.removeAt(0);
    _deshechos.clear();
    return comando.aplicar(actual);
  }

  /// Revierte el ultimo comando; devuelve el mismo diagrama si no hay nada.
  Diagrama deshacer(Diagrama actual) {
    if (!puedeDeshacer) return actual;
    final comando = _hechos.removeLast();
    _deshechos.add(comando);
    return comando.revertir(actual);
  }

  /// Reaplica el ultimo comando deshecho; devuelve el mismo diagrama si no hay.
  Diagrama rehacer(Diagrama actual) {
    if (!puedeRehacer) return actual;
    final comando = _deshechos.removeLast();
    _hechos.add(comando);
    return comando.aplicar(actual);
  }

  void limpiar() {
    _hechos.clear();
    _deshechos.clear();
  }
}

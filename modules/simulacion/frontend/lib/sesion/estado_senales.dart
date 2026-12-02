// Archivo: modules/simulacion/frontend/lib/sesion/estado_senales.dart
import 'package:flutter/foundation.dart';

import '../dominio/constructor_redes.dart';
import '../dominio/diagrama.dart';

/// Nivel logico de un pin en tiempo de ejecucion (Seccion 6.8).
enum NivelSenal {
  bajo,
  alto,
  flotante,
  conflicto;

  /// Simbolo textual obligatorio para no depender unicamente del color (WCAG 1.4.1).
  String get simbolo {
    switch (this) {
      case NivelSenal.alto:
        return '1';
      case NivelSenal.bajo:
        return '0';
      case NivelSenal.flotante:
        return 'Z';
      case NivelSenal.conflicto:
        return '!';
    }
  }

  String get etiqueta {
    switch (this) {
      case NivelSenal.alto:
        return 'HIGH (1)';
      case NivelSenal.bajo:
        return 'LOW (0)';
      case NivelSenal.flotante:
        return 'FLOAT (Z)';
      case NivelSenal.conflicto:
        return 'CONFLICTO (!)';
    }
  }
}

/// Evento de cambio de nivel de un pin en la simulacion.
class EventoSenal {
  const EventoSenal({
    required this.pin,
    required this.nivel,
    this.tiempoMicros = 0,
    this.cicloTrabajo = 1.0,
  });

  final String pin;
  final NivelSenal nivel;
  final int tiempoMicros;
  final double cicloTrabajo;
}

/// Mantiene un ValueNotifier por pin para repintar solo la parte afectada (Seccion 6.8).
class EstadoSenales {
  final Map<String, ValueNotifier<NivelSenal>> _niveles =
      <String, ValueNotifier<NivelSenal>>{};
  final Map<String, double> _ciclosTrabajo = <String, double>{};

  /// Devuelve el notificador del pin (formato "idParte:pin"); nace en estado flotante.
  ValueListenable<NivelSenal> nivelDe(String pin) {
    return _niveles.putIfAbsent(
      pin,
      () => ValueNotifier<NivelSenal>(NivelSenal.flotante),
    );
  }

  NivelSenal valorActual(String pin) {
    return _niveles[pin]?.value ?? NivelSenal.flotante;
  }

  /// Ciclo de trabajo promedio (0.0 a 1.0) para brillo proporcional del LED (WCAG 2.3.1).
  double cicloTrabajoDe(String pin) => _ciclosTrabajo[pin] ?? 1.0;

  /// Aplica un lote de eventos recibido del servidor o del motor local.
  void aplicarLote(Iterable<EventoSenal> eventos) {
    for (final evento in eventos) {
      _ciclosTrabajo[evento.pin] = evento.cicloTrabajo.clamp(0.0, 1.0);
      final notificador = _niveles.putIfAbsent(
        evento.pin,
        () => ValueNotifier<NivelSenal>(NivelSenal.flotante),
      );
      if (notificador.value != evento.nivel) {
        notificador.value = evento.nivel;
      }
    }
  }

  /// Propaga niveles logicos a traves de las redes electricas y resistencias en serie.
  void propagarDesdeDiagrama({
    required Diagrama diagrama,
    required Map<String, NivelSenal> pinesMcuActivos,
    required Set<String> pulsadoresPresionados,
  }) {
    final constructor = ConstructorRedes();
    for (final c in diagrama.cables) {
      constructor.unir(c.desde, c.hasta);
    }
    // Pulsadores presionados cierran el contacto entre 1.l y 2.r
    for (final p in diagrama.partes) {
      if (p.tipo.contains('pushbutton') &&
          pulsadoresPresionados.contains(p.id)) {
        constructor.unir('${p.id}:1.l', '${p.id}:2.r');
      }
    }
    final redes = constructor.construir();

    final lote = <EventoSenal>[];
    final nivelPorRed = <int, NivelSenal>{};

    for (int idx = 0; idx < redes.length; idx++) {
      final red = redes[idx];
      bool conduceAlto = false;
      bool conduceBajo = false;

      for (final ep in red) {
        final segs = ep.split(':');
        if (segs.length != 2) continue;
        final pinNombre = segs[1].toUpperCase();
        if (pinNombre == '3V3' || pinNombre == '5V' || pinNombre == 'VCC') {
          conduceAlto = true;
        } else if (pinNombre == 'GND') {
          conduceBajo = true;
        } else if (pinesMcuActivos.containsKey(ep)) {
          final niv = pinesMcuActivos[ep]!;
          if (niv == NivelSenal.alto) conduceAlto = true;
          if (niv == NivelSenal.bajo) conduceBajo = true;
        }
      }

      NivelSenal nivelRed = NivelSenal.flotante;
      if (conduceAlto && conduceBajo) {
        nivelRed = NivelSenal.conflicto;
      } else if (conduceAlto) {
        nivelRed = NivelSenal.alto;
      } else if (conduceBajo) {
        nivelRed = NivelSenal.bajo;
      }
      nivelPorRed[idx] = nivelRed;

      for (final ep in red) {
        lote.add(EventoSenal(pin: ep, nivel: nivelRed));
      }
    }

    // Propagar a traves de resistencias pasivas (terminal 1 <-> terminal 2) si un lado esta flotante
    for (final p in diagrama.partes) {
      if (p.tipo.contains('resistor')) {
        final p1 = '${p.id}:1';
        final p2 = '${p.id}:2';
        final red1 = ConstructorRedes.redDePin(p1, redes);
        final red2 = ConstructorRedes.redDePin(p2, redes);
        final n1 =
            lote.where((e) => e.pin == p1).map((e) => e.nivel).firstOrNull ??
                NivelSenal.flotante;
        final n2 =
            lote.where((e) => e.pin == p2).map((e) => e.nivel).firstOrNull ??
                NivelSenal.flotante;
        if (n1 != NivelSenal.flotante && n2 == NivelSenal.flotante) {
          for (final ep in red2) {
            lote.add(EventoSenal(pin: ep, nivel: n1));
          }
        } else if (n2 != NivelSenal.flotante && n1 == NivelSenal.flotante) {
          for (final ep in red1) {
            lote.add(EventoSenal(pin: ep, nivel: n2));
          }
        }
      }
    }

    aplicarLote(lote);
  }

  /// Evalua si un LED ("idLed") tiene su anodo en ALTO y su catodo en BAJO.
  bool ledEncendido(String idLed) {
    final anodo = valorActual('$idLed:A');
    final catodo = valorActual('$idLed:C');
    return anodo == NivelSenal.alto && catodo == NivelSenal.bajo;
  }

  void reiniciarTodo() {
    for (final notifier in _niveles.values) {
      notifier.value = NivelSenal.flotante;
    }
    _ciclosTrabajo.clear();
  }

  /// Libera notificadores huerfanos cuando se eliminan partes o cambia la plantilla.
  void sincronizarClaves(Set<String> clavesActivas) {
    final huerfanas =
        _niveles.keys.where((k) => !clavesActivas.contains(k)).toList();
    for (final clave in huerfanas) {
      _niveles.remove(clave)?.dispose();
      _ciclosTrabajo.remove(clave);
    }
  }

  void dispose() {
    for (final notifier in _niveles.values) {
      notifier.dispose();
    }
    _niveles.clear();
  }
}

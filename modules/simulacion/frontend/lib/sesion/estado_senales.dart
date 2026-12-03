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
  final Map<String, ValueNotifier<double>> _ciclosNotifier =
      <String, ValueNotifier<double>>{};
  final Map<String, ValueNotifier<double>> _analogicos =
      <String, ValueNotifier<double>>{};

  /// Devuelve el notificador del pin (formato "idParte:pin"); nace en estado flotante.
  ValueListenable<NivelSenal> nivelDe(String pin) {
    return _niveles.putIfAbsent(
      pin,
      () => ValueNotifier<NivelSenal>(NivelSenal.flotante),
    );
  }

  /// Notificador de ciclo de trabajo / intensidad (0.0..1.0) para animaciones sin reasignar listas.
  ValueListenable<double> cicloListenableDe(String pin) {
    return _ciclosNotifier.putIfAbsent(
      pin,
      () => ValueNotifier<double>(_ciclosTrabajo[pin] ?? 1.0),
    );
  }

  /// Notificador normalizado (0.0..1.0) para potenciometros y sensores analogicos.
  ValueListenable<double> analogicoDe(String clave, {double inicial = 0.5}) {
    return _analogicos.putIfAbsent(
      clave,
      () => ValueNotifier<double>(inicial.clamp(0.0, 1.0)),
    );
  }

  double valorAnalogico(String clave, {double defecto = 0.5}) {
    return _analogicos[clave]?.value ?? defecto.clamp(0.0, 1.0);
  }

  void fijarValorAnalogico(String clave, double valor) {
    final acotado = valor.clamp(0.0, 1.0).toDouble();
    final notif = _analogicos.putIfAbsent(
      clave,
      () => ValueNotifier<double>(acotado),
    );
    if ((notif.value - acotado).abs() > 0.001) {
      notif.value = acotado;
    }
  }

  NivelSenal valorActual(String pin) {
    return _niveles[pin]?.value ?? NivelSenal.flotante;
  }

  /// Ciclo de trabajo promedio (0.0 a 1.0) para brillo proporcional del LED (WCAG 2.3.1).
  double cicloTrabajoDe(String pin) => _ciclosTrabajo[pin] ?? 1.0;

  /// Aplica un lote de eventos recibido del servidor o del motor local.
  void aplicarLote(Iterable<EventoSenal> eventos) {
    for (final evento in eventos) {
      final nuevoCiclo = evento.cicloTrabajo.clamp(0.0, 1.0).toDouble();
      _ciclosTrabajo[evento.pin] = nuevoCiclo;
      final cicloNotif = _ciclosNotifier[evento.pin];
      if (cicloNotif != null && (cicloNotif.value - nuevoCiclo).abs() > 0.005) {
        cicloNotif.value = nuevoCiclo;
      }
      final notificador = _niveles.putIfAbsent(
        evento.pin,
        () => ValueNotifier<NivelSenal>(NivelSenal.flotante),
      );
      if (notificador.value != evento.nivel) {
        notificador.value = evento.nivel;
      }
    }
  }

  /// Propaga niveles logicos a traves de las redes electricas, sensores y resistencias en serie.
  void propagarDesdeDiagrama({
    required Diagrama diagrama,
    required Map<String, NivelSenal> pinesMcuActivos,
    required Set<String> pulsadoresPresionados,
    Map<String, double> ciclosMcu = const <String, double>{},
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

    final Map<String, EventoSenal> eventosPorPin = <String, EventoSenal>{};

    for (final red in redes) {
      bool conduceAlto = false;
      bool conduceBajo = false;
      double cicloRed = 1.0;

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
          if (ciclosMcu.containsKey(ep)) {
            cicloRed = ciclosMcu[ep]!.clamp(0.0, 1.0).toDouble();
          }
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

      for (final ep in red) {
        eventosPorPin[ep] =
            EventoSenal(pin: ep, nivel: nivelRed, cicloTrabajo: cicloRed);
      }
    }

    // Evaluar potenciometros y sensores activos cuando estan energizados
    for (final p in diagrama.partes) {
      if (p.tipo == 'ide-potentiometer') {
        final vcc = eventosPorPin['${p.id}:VCC']?.nivel ?? NivelSenal.flotante;
        final gnd = eventosPorPin['${p.id}:GND']?.nivel ?? NivelSenal.flotante;
        if (vcc == NivelSenal.alto && gnd == NivelSenal.bajo) {
          final defPos =
              ((double.tryParse(p.attrs['posicion'] ?? '50') ?? 50.0) / 100.0)
                  .clamp(0.0, 1.0);
          final pos = valorAnalogico(p.id, defecto: defPos);
          final sig = '${p.id}:SIG';
          final redSig = ConstructorRedes.redDePin(sig, redes);
          final nivelPot = pos >= 0.2 ? NivelSenal.alto : NivelSenal.bajo;
          for (final ep in (redSig.isEmpty ? <String>[sig] : redSig)) {
            final actual = eventosPorPin[ep]?.nivel ?? NivelSenal.flotante;
            if (actual != NivelSenal.conflicto) {
              eventosPorPin[ep] = EventoSenal(
                pin: ep,
                nivel: nivelPot,
                cicloTrabajo: pos,
              );
            }
          }
        }
      } else if (p.tipo == 'ide-hc-sr04' || p.tipo == 'ide-dht22') {
        final vcc = eventosPorPin['${p.id}:VCC']?.nivel ?? NivelSenal.flotante;
        final gnd = eventosPorPin['${p.id}:GND']?.nivel ?? NivelSenal.flotante;
        if (vcc == NivelSenal.alto && gnd == NivelSenal.bajo) {
          final pinSalida =
              p.tipo == 'ide-hc-sr04' ? '${p.id}:ECHO' : '${p.id}:SDA';
          final redOut = ConstructorRedes.redDePin(pinSalida, redes);
          final double cicloSensor = p.tipo == 'ide-hc-sr04'
              ? (((double.tryParse(p.attrs['distancia_cm'] ?? '50') ?? 50.0) /
                      200.0)
                  .clamp(0.1, 1.0))
              : (((double.tryParse(p.attrs['temperatura_c'] ?? '24') ?? 24.0) /
                      50.0)
                  .clamp(0.1, 1.0));
          for (final ep in (redOut.isEmpty ? <String>[pinSalida] : redOut)) {
            if ((eventosPorPin[ep]?.nivel ?? NivelSenal.flotante) ==
                NivelSenal.flotante) {
              eventosPorPin[ep] = EventoSenal(
                pin: ep,
                nivel: NivelSenal.alto,
                cicloTrabajo: cicloSensor,
              );
            }
          }
        }
      }
    }

    // Propagar a traves de resistencias pasivas (terminal 1 <-> terminal 2) si un lado esta flotante
    for (final p in diagrama.partes) {
      if (p.tipo.contains('resistor')) {
        final p1 = '${p.id}:1';
        final p2 = '${p.id}:2';
        final red1 = ConstructorRedes.redDePin(p1, redes);
        final red2 = ConstructorRedes.redDePin(p2, redes);
        final e1 = eventosPorPin[p1];
        final e2 = eventosPorPin[p2];
        final n1 = e1?.nivel ?? NivelSenal.flotante;
        final n2 = e2?.nivel ?? NivelSenal.flotante;
        if (n1 != NivelSenal.flotante && n2 == NivelSenal.flotante) {
          final ciclo = e1?.cicloTrabajo ?? 1.0;
          for (final ep in red2) {
            eventosPorPin[ep] =
                EventoSenal(pin: ep, nivel: n1, cicloTrabajo: ciclo);
          }
        } else if (n2 != NivelSenal.flotante && n1 == NivelSenal.flotante) {
          final ciclo = e2?.cicloTrabajo ?? 1.0;
          for (final ep in red1) {
            eventosPorPin[ep] =
                EventoSenal(pin: ep, nivel: n2, cicloTrabajo: ciclo);
          }
        }
      }
    }

    aplicarLote(eventosPorPin.values);
  }

  /// Evalua si un LED ("idLed") tiene su anodo en ALTO y su catodo en BAJO.
  bool ledEncendido(String idLed) {
    final anodo = valorActual('$idLed:A');
    final catodo = valorActual('$idLed:C');
    return anodo == NivelSenal.alto && catodo == NivelSenal.bajo;
  }

  /// Evalua canales R, G y B encendidos de un LED RGB.
  ({bool r, bool g, bool b}) canalesLedRgb(
    String idLed, {
    bool catodoComun = true,
  }) {
    final com = valorActual('$idLed:COM');
    if (catodoComun) {
      if (com != NivelSenal.bajo) return (r: false, g: false, b: false);
      return (
        r: valorActual('$idLed:R') == NivelSenal.alto,
        g: valorActual('$idLed:G') == NivelSenal.alto,
        b: valorActual('$idLed:B') == NivelSenal.alto,
      );
    }
    if (com != NivelSenal.alto) return (r: false, g: false, b: false);
    return (
      r: valorActual('$idLed:R') == NivelSenal.bajo,
      g: valorActual('$idLed:G') == NivelSenal.bajo,
      b: valorActual('$idLed:B') == NivelSenal.bajo,
    );
  }

  /// Evalua si el buzzer piezoeléctrico recibe tensión polarizada positiva.
  bool buzzerEncendido(String idBuzzer) {
    final p1 = valorActual('$idBuzzer:1');
    final p2 = valorActual('$idBuzzer:2');
    return (p1 == NivelSenal.alto && p2 == NivelSenal.bajo) ||
        (p1 == NivelSenal.bajo && p2 == NivelSenal.alto);
  }

  void reiniciarTodo() {
    for (final notifier in _niveles.values) {
      notifier.value = NivelSenal.flotante;
    }
    for (final cicloNotif in _ciclosNotifier.values) {
      cicloNotif.value = 1.0;
    }
    _ciclosTrabajo.clear();
  }

  /// Libera notificadores huerfanos cuando se eliminan partes o cambia la plantilla.
  void sincronizarClaves(
    Set<String> clavesActivas, {
    Set<String>? idsPartesActivas,
  }) {
    final huerfanas =
        _niveles.keys.where((k) => !clavesActivas.contains(k)).toList();
    for (final clave in huerfanas) {
      _niveles.remove(clave)?.dispose();
      _ciclosNotifier.remove(clave)?.dispose();
      _ciclosTrabajo.remove(clave);
    }
    if (idsPartesActivas != null) {
      final analogosHuerfanos = _analogicos.keys
          .where((id) => !idsPartesActivas.contains(id))
          .toList();
      for (final id in analogosHuerfanos) {
        _analogicos.remove(id)?.dispose();
      }
    }
  }

  void dispose() {
    for (final notifier in _niveles.values) {
      notifier.dispose();
    }
    for (final cicloNotif in _ciclosNotifier.values) {
      cicloNotif.dispose();
    }
    for (final analogNotif in _analogicos.values) {
      analogNotif.dispose();
    }
    _niveles.clear();
    _ciclosNotifier.clear();
    _analogicos.clear();
    _ciclosTrabajo.clear();
  }
}

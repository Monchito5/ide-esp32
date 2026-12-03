// Archivo: modules/simulacion/frontend/lib/catalogo/catalogo_partes.dart
// Catalogo declarativo de partes del Corte A (Seccion 6.5).

import '../dominio/diagrama.dart';

enum CategoriaParte {
  placas,
  salidas,
  pasivos,
  entradas,
}

enum TipoAtributo {
  enumerado,
  numero,
  texto,
}

/// Describe un atributo editable de una parte para generar el inspector automaticamente.
class DefinicionAtributo {
  const DefinicionAtributo({
    required this.clave,
    required this.etiqueta,
    required this.tipo,
    required this.valorPredeterminado,
    this.opciones = const <String>[],
    this.ayuda = '',
  });

  final String clave;
  final String etiqueta;
  final TipoAtributo tipo;
  final String valorPredeterminado;
  final List<String> opciones;
  final String ayuda;
}

/// Describe una clase de componente electronico (que es, pines y atributos).
class DefinicionParte {
  const DefinicionParte({
    required this.tipo,
    required this.nombre,
    required this.categoria,
    required this.ancho,
    required this.alto,
    required this.pines,
    this.atributos = const <DefinicionAtributo>[],
    this.esMarcadorNoSoportado = false,
  });

  final String tipo;
  final String nombre;
  final CategoriaParte categoria;
  final double ancho;
  final double alto;
  final List<PinCircuito> pines;
  final List<DefinicionAtributo> atributos;
  final bool esMarcadorNoSoportado;
}

/// Catalogo oficial de partes del Corte A (Placa ESP32, LED, Resistencia, Pulsador).
class CatalogoPartes {
  static const DefinicionParte placaEsp32DevKit = DefinicionParte(
    tipo: 'ide-esp32-devkit',
    nombre: 'Placa ESP32-S3 DevKit',
    categoria: CategoriaParte.placas,
    ancho: 134.4,
    alto: 172.8,
    pines: <PinCircuito>[
      PinCircuito(nombre: '3V3', dx: 0, dy: 28.8, funcion: 'alimentacion'),
      PinCircuito(nombre: 'GND', dx: 0, dy: 48.0, funcion: 'tierra'),
      PinCircuito(nombre: 'GPIO2', dx: 134.4, dy: 28.8, funcion: 'digital'),
      PinCircuito(nombre: 'GPIO4', dx: 134.4, dy: 48.0, funcion: 'digital'),
      PinCircuito(nombre: 'GPIO5', dx: 134.4, dy: 67.2, funcion: 'digital'),
      PinCircuito(nombre: 'GPIO12', dx: 134.4, dy: 86.4, funcion: 'digital'),
      PinCircuito(nombre: 'GPIO13', dx: 134.4, dy: 105.6, funcion: 'digital'),
      PinCircuito(nombre: 'GPIO14', dx: 134.4, dy: 124.8, funcion: 'digital'),
      PinCircuito(nombre: 'GPIO15', dx: 0, dy: 67.2, funcion: 'digital'),
      PinCircuito(nombre: 'GPIO18', dx: 0, dy: 86.4, funcion: 'digital'),
      PinCircuito(nombre: 'GPIO19', dx: 0, dy: 105.6, funcion: 'digital'),
      PinCircuito(nombre: 'GPIO21', dx: 0, dy: 124.8, funcion: 'i2c_sda'),
      PinCircuito(nombre: 'GPIO22', dx: 0, dy: 144.0, funcion: 'i2c_scl'),
      PinCircuito(
        nombre: 'GPIO6',
        dx: 134.4,
        dy: 144.0,
        funcion: 'flash_reservado',
      ),
    ],
    atributos: <DefinicionAtributo>[
      DefinicionAtributo(
        clave: 'variante',
        etiqueta: 'SoC Objetivo',
        tipo: TipoAtributo.enumerado,
        valorPredeterminado: 'ESP32-S3',
        opciones: <String>['ESP32-S3', 'ESP32-C3', 'ESP32'],
        ayuda: 'Variante de microcontrolador Espressif simulada',
      ),
    ],
  );

  static const DefinicionParte led = DefinicionParte(
    tipo: 'ide-led',
    nombre: 'LED 5mm',
    categoria: CategoriaParte.salidas,
    ancho: 48.0,
    alto: 57.6,
    pines: <PinCircuito>[
      PinCircuito(nombre: 'A', dx: 9.6, dy: 57.6, funcion: 'anodo'),
      PinCircuito(nombre: 'C', dx: 38.4, dy: 57.6, funcion: 'catodo'),
    ],
    atributos: <DefinicionAtributo>[
      DefinicionAtributo(
        clave: 'color',
        etiqueta: 'Color de lente',
        tipo: TipoAtributo.enumerado,
        valorPredeterminado: 'red',
        opciones: <String>[
          'red',
          'green',
          'blue',
          'yellow',
          'orange',
          'white',
        ],
        ayuda: 'Color del diodo emisor de luz',
      ),
      DefinicionAtributo(
        clave: 'label',
        etiqueta: 'Etiqueta',
        tipo: TipoAtributo.texto,
        valorPredeterminado: 'LED',
        ayuda: 'Etiqueta visible junto al componente',
      ),
    ],
  );

  static const DefinicionParte resistencia = DefinicionParte(
    tipo: 'ide-resistor',
    nombre: 'Resistencia',
    categoria: CategoriaParte.pasivos,
    ancho: 67.2,
    alto: 28.8,
    pines: <PinCircuito>[
      PinCircuito(nombre: '1', dx: 0, dy: 19.2, funcion: 'terminal'),
      PinCircuito(nombre: '2', dx: 67.2, dy: 19.2, funcion: 'terminal'),
    ],
    atributos: <DefinicionAtributo>[
      DefinicionAtributo(
        clave: 'value',
        etiqueta: 'Valor (Ω)',
        tipo: TipoAtributo.enumerado,
        valorPredeterminado: '220',
        opciones: <String>['100', '220', '330', '1000', '4700', '10000'],
        ayuda: 'Resistencia en ohmios',
      ),
    ],
  );

  static const DefinicionParte pulsador = DefinicionParte(
    tipo: 'ide-pushbutton',
    nombre: 'Pulsador Táctil',
    categoria: CategoriaParte.entradas,
    ancho: 57.6,
    alto: 48.0,
    pines: <PinCircuito>[
      PinCircuito(nombre: '1.l', dx: 0, dy: 19.2, funcion: 'contacto_a'),
      PinCircuito(nombre: '2.r', dx: 57.6, dy: 19.2, funcion: 'contacto_b'),
    ],
    atributos: <DefinicionAtributo>[
      DefinicionAtributo(
        clave: 'color',
        etiqueta: 'Color de tapa',
        tipo: TipoAtributo.enumerado,
        valorPredeterminado: 'blue',
        opciones: <String>['blue', 'red', 'green', 'yellow'],
        ayuda: 'Color del boton pulsador',
      ),
    ],
  );

  static const DefinicionParte potenciometro = DefinicionParte(
    tipo: 'ide-potentiometer',
    nombre: 'Potenciómetro Rotativo',
    categoria: CategoriaParte.entradas,
    ancho: 76.8,
    alto: 67.2,
    pines: <PinCircuito>[
      PinCircuito(nombre: 'GND', dx: 9.6, dy: 67.2, funcion: 'tierra'),
      PinCircuito(nombre: 'SIG', dx: 38.4, dy: 67.2, funcion: 'analogico'),
      PinCircuito(nombre: 'VCC', dx: 67.2, dy: 67.2, funcion: 'alimentacion'),
    ],
    atributos: <DefinicionAtributo>[
      DefinicionAtributo(
        clave: 'value',
        etiqueta: 'Resistencia total (Ω)',
        tipo: TipoAtributo.enumerado,
        valorPredeterminado: '10000',
        opciones: <String>['1000', '10000', '50000', '100000'],
        ayuda: 'Valor nominal del potenciómetro en ohmios',
      ),
      DefinicionAtributo(
        clave: 'posicion',
        etiqueta: 'Posición inicial (%)',
        tipo: TipoAtributo.enumerado,
        valorPredeterminado: '50',
        opciones: <String>['0', '25', '50', '75', '100'],
        ayuda: 'Porcentaje inicial de recorrido del cursor analógico',
      ),
    ],
  );

  static const DefinicionParte ledRgb = DefinicionParte(
    tipo: 'ide-rgb-led',
    nombre: 'LED RGB',
    categoria: CategoriaParte.salidas,
    ancho: 86.4,
    alto: 67.2,
    pines: <PinCircuito>[
      PinCircuito(nombre: 'R', dx: 9.6, dy: 67.2, funcion: 'anodo_rojo'),
      PinCircuito(nombre: 'COM', dx: 28.8, dy: 67.2, funcion: 'comun'),
      PinCircuito(nombre: 'G', dx: 57.6, dy: 67.2, funcion: 'anodo_verde'),
      PinCircuito(nombre: 'B', dx: 76.8, dy: 67.2, funcion: 'anodo_azul'),
    ],
    atributos: <DefinicionAtributo>[
      DefinicionAtributo(
        clave: 'common',
        etiqueta: 'Configuración común',
        tipo: TipoAtributo.enumerado,
        valorPredeterminado: 'cathode',
        opciones: <String>['cathode', 'anode'],
        ayuda: 'Cátodo común a GND o ánodo común a 3V3',
      ),
    ],
  );

  static const DefinicionParte buzzer = DefinicionParte(
    tipo: 'ide-buzzer',
    nombre: 'Buzzer Piezoeléctrico',
    categoria: CategoriaParte.salidas,
    ancho: 57.6,
    alto: 57.6,
    pines: <PinCircuito>[
      PinCircuito(nombre: '1', dx: 19.2, dy: 57.6, funcion: 'positivo'),
      PinCircuito(nombre: '2', dx: 38.4, dy: 57.6, funcion: 'negativo'),
    ],
    atributos: <DefinicionAtributo>[
      DefinicionAtributo(
        clave: 'tono_hz',
        etiqueta: 'Frecuencia base (Hz)',
        tipo: TipoAtributo.enumerado,
        valorPredeterminado: '1000',
        opciones: <String>['440', '880', '1000', '2000'],
        ayuda: 'Frecuencia de referencia visual del zumbador',
      ),
    ],
  );

  static const DefinicionParte sensorUltrasonico = DefinicionParte(
    tipo: 'ide-hc-sr04',
    nombre: 'Sensor Ultrasónico HC-SR04',
    categoria: CategoriaParte.entradas,
    ancho: 96.0,
    alto: 67.2,
    pines: <PinCircuito>[
      PinCircuito(nombre: 'VCC', dx: 9.6, dy: 67.2, funcion: 'alimentacion'),
      PinCircuito(nombre: 'TRIG', dx: 38.4, dy: 67.2, funcion: 'disparo'),
      PinCircuito(nombre: 'ECHO', dx: 67.2, dy: 67.2, funcion: 'eco'),
      PinCircuito(nombre: 'GND', dx: 86.4, dy: 67.2, funcion: 'tierra'),
    ],
    atributos: <DefinicionAtributo>[
      DefinicionAtributo(
        clave: 'distancia_cm',
        etiqueta: 'Distancia medida (cm)',
        tipo: TipoAtributo.enumerado,
        valorPredeterminado: '50',
        opciones: <String>['10', '25', '50', '100', '200'],
        ayuda: 'Distancia simulada al obstáculo en centímetros',
      ),
    ],
  );

  static const DefinicionParte sensorDht22 = DefinicionParte(
    tipo: 'ide-dht22',
    nombre: 'Sensor Temp/Humedad DHT22',
    categoria: CategoriaParte.entradas,
    ancho: 67.2,
    alto: 67.2,
    pines: <PinCircuito>[
      PinCircuito(nombre: 'VCC', dx: 9.6, dy: 67.2, funcion: 'alimentacion'),
      PinCircuito(nombre: 'SDA', dx: 38.4, dy: 67.2, funcion: 'datos'),
      PinCircuito(nombre: 'GND', dx: 57.6, dy: 67.2, funcion: 'tierra'),
    ],
    atributos: <DefinicionAtributo>[
      DefinicionAtributo(
        clave: 'temperatura_c',
        etiqueta: 'Temperatura (°C)',
        tipo: TipoAtributo.enumerado,
        valorPredeterminado: '24',
        opciones: <String>['15', '24', '30', '40'],
        ayuda: 'Temperatura ambiente simulada',
      ),
      DefinicionAtributo(
        clave: 'humedad_pct',
        etiqueta: 'Humedad relativa (%)',
        tipo: TipoAtributo.enumerado,
        valorPredeterminado: '55',
        opciones: <String>['30', '55', '75', '90'],
        ayuda: 'Humedad relativa simulada',
      ),
    ],
  );

  static const List<DefinicionParte> todas = <DefinicionParte>[
    placaEsp32DevKit,
    led,
    resistencia,
    pulsador,
    potenciometro,
    ledRgb,
    buzzer,
    sensorUltrasonico,
    sensorDht22,
  ];

  static DefinicionParte obtener(String tipo) {
    for (final def in todas) {
      if (def.tipo == tipo) return def;
    }
    return DefinicionParte(
      tipo: tipo,
      nombre: 'Parte no soportada ($tipo)',
      categoria: CategoriaParte.pasivos,
      ancho: 76.8,
      alto: 48.0,
      pines: const <PinCircuito>[
        PinCircuito(nombre: '1', dx: 0, dy: 19.2, funcion: 'desconocido'),
        PinCircuito(nombre: '2', dx: 76.8, dy: 19.2, funcion: 'desconocido'),
      ],
      esMarcadorNoSoportado: true,
    );
  }
}

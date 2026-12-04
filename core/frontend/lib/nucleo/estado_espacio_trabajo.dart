// Archivo: core/frontend/lib/nucleo/estado_espacio_trabajo.dart
import 'package:flutter/material.dart';

/// Diagnostico estructurado devuelto por el compilador (GCC / ld / ESP-IDF).
@immutable
class DiagnosticoCompilacionIde {
  const DiagnosticoCompilacionIde({
    required this.archivo,
    required this.linea,
    required this.columna,
    required this.severidad,
    required this.mensaje,
  });

  factory DiagnosticoCompilacionIde.fromJson(Map<String, dynamic> json) {
    return DiagnosticoCompilacionIde(
      archivo: json['file']?.toString() ?? 'main.c',
      linea: (json['line'] as num?)?.toInt() ?? 1,
      columna: (json['column'] as num?)?.toInt() ?? 1,
      severidad: json['severity']?.toString() ?? 'error',
      mensaje: json['message']?.toString() ?? '',
    );
  }

  final String archivo;
  final int linea;
  final int columna;
  final String severidad;
  final String mensaje;
}

/// Acciones expuestas por el Editor activo para que el menu superior de LayoutPrincipal las invoque.
class AccionesEditorIde {
  const AccionesEditorIde({
    this.deshacer,
    this.rehacer,
    this.cortar,
    this.copiar,
    this.pegar,
    this.seleccionarTodo,
    this.alternarComentario,
    this.aumentarSangria,
    this.disminuirSangria,
    this.autoFormato,
    this.abrirBuscarReemplazar,
    this.abrirIrALinea,
    this.irALinea,
  });

  final VoidCallback? deshacer;
  final VoidCallback? rehacer;
  final Future<void> Function()? cortar;
  final Future<void> Function()? copiar;
  final Future<void> Function()? pegar;
  final VoidCallback? seleccionarTodo;
  final VoidCallback? alternarComentario;
  final VoidCallback? aumentarSangria;
  final VoidCallback? disminuirSangria;
  final VoidCallback? autoFormato;
  final VoidCallback? abrirBuscarReemplazar;
  final VoidCallback? abrirIrALinea;
  final void Function(int linea)? irALinea;
}

/// Muestra numerica multicanal compartida entre Simulador y Plotter.
@immutable
class MuestraTelemetriaIde {
  const MuestraTelemetriaIde({
    required this.seq,
    required this.canales,
  });

  final int seq;
  final Map<String, double> canales;
}

/// Estado reactivo compartido entre Shell, Archivo, Editor, Sketch y Compilador.
class EstadoEspacioTrabajoIde extends ChangeNotifier {
  static const String plantillaEspIdfPredeterminada = '''#include <stdio.h>
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"

void app_main(void) {
  printf("Sistema iniciado\\n");
  while (1) {
    vTaskDelay(pdMS_TO_TICKS(1000));
  }
}''';

  String _nombreProyecto = 'esp32_sketch';
  String? _rutaProyecto;
  String? _rutaArchivoActual;
  String _nombreArchivoActual = 'main.c';
  String _codigoActual = plantillaEspIdfPredeterminada;
  bool _tieneCambiosSinGuardar = false;

  String _placaSeleccionada = 'ESP32-S3 DevKitC-1';
  String _targetIdfSeleccionado = 'esp32s3';
  String _puertoSeleccionado = 'Buscando...';

  List<DiagnosticoCompilacionIde> _diagnosticos =
      const <DiagnosticoCompilacionIde>[];
  List<String> _archivosProyecto = const <String>[];
  List<String> _archivosRecientes = const <String>[];
  bool _simulacionEnEjecucion = false;
  int _seqSimulacion = 0;
  final List<MuestraTelemetriaIde> _muestrasSimulacion =
      <MuestraTelemetriaIde>[];

  AccionesEditorIde? accionesEditor;
  void Function(String idDestino)? onSolicitarDestino;
  void Function(String mensaje)? onRegistrarLog;

  /// Contador monotónico para distinguir cambios externos de archivo respecto a escritura del usuario.
  int _revisionDocumento = 0;

  String get nombreProyecto => _nombreProyecto;
  String? get rutaProyecto => _rutaProyecto;
  String? get rutaArchivoActual => _rutaArchivoActual;
  String get nombreArchivoActual => _nombreArchivoActual;
  String get codigoActual => _codigoActual;
  bool get tieneCambiosSinGuardar => _tieneCambiosSinGuardar;

  String get placaSeleccionada => _placaSeleccionada;
  String get targetIdfSeleccionado => _targetIdfSeleccionado;
  String get puertoSeleccionado => _puertoSeleccionado;

  List<DiagnosticoCompilacionIde> get diagnosticos => _diagnosticos;
  List<String> get archivosProyecto => _archivosProyecto;
  List<String> get archivosRecientes => _archivosRecientes;
  int get revisionDocumento => _revisionDocumento;
  bool get simulacionEnEjecucion => _simulacionEnEjecucion;
  List<MuestraTelemetriaIde> get muestrasSimulacion =>
      List<MuestraTelemetriaIde>.unmodifiable(_muestrasSimulacion);

  void actualizarEstadoSimulacion(bool activa, {bool notificar = true}) {
    if (_simulacionEnEjecucion == activa) return;
    _simulacionEnEjecucion = activa;
    if (notificar) notifyListeners();
  }

  void publicarMuestraSimulacion(Map<String, double> canales) {
    final filtrados = <String, double>{};
    canales.forEach((k, v) {
      if (v.isFinite) filtrados[k] = v;
    });
    if (filtrados.isEmpty) return;
    _seqSimulacion += 1;
    _muestrasSimulacion.add(
      MuestraTelemetriaIde(seq: _seqSimulacion, canales: filtrados),
    );
    if (_muestrasSimulacion.length > 300) {
      _muestrasSimulacion.removeRange(0, _muestrasSimulacion.length - 300);
    }
    notifyListeners();
  }

  void limpiarMuestrasSimulacion() {
    if (_muestrasSimulacion.isEmpty) return;
    _muestrasSimulacion.clear();
    _seqSimulacion = 0;
    notifyListeners();
  }

  void actualizarCodigo(
    String nuevo, {
    bool desdeEditor = false,
    bool marcarModificado = true,
  }) {
    if (_codigoActual == nuevo &&
        !_tieneCambiosSinGuardar == !marcarModificado) {
      return;
    }
    _codigoActual = nuevo;
    if (marcarModificado) {
      _tieneCambiosSinGuardar = true;
    }
    if (!desdeEditor) {
      _revisionDocumento++;
    }
    if (_diagnosticos.isNotEmpty) {
      _diagnosticos = const <DiagnosticoCompilacionIde>[];
    }
    notifyListeners();
  }

  void abrirDocumento({
    required String ruta,
    required String contenido,
    String? nombreProyecto,
    String? rutaProyecto,
  }) {
    final limpio = ruta.trim();
    _rutaArchivoActual = limpio.isEmpty ? null : limpio;
    _nombreArchivoActual =
        limpio.isEmpty ? 'main.c' : limpio.split(RegExp(r'[\\/]')).last;
    if (nombreProyecto != null && nombreProyecto.trim().isNotEmpty) {
      _nombreProyecto = nombreProyecto.trim();
    } else if (_rutaArchivoActual != null) {
      final partes = _rutaArchivoActual!.split(RegExp(r'[\\/]'));
      if (partes.length >= 2) {
        final padre = partes[partes.length - 2];
        _nombreProyecto = padre == 'main' && partes.length >= 3
            ? partes[partes.length - 3]
            : padre;
      }
    }
    if (rutaProyecto != null && rutaProyecto.trim().isNotEmpty) {
      _rutaProyecto = rutaProyecto.trim();
    } else if (_rutaArchivoActual != null) {
      final idx = _rutaArchivoActual!.lastIndexOf(RegExp(r'[\\/]'));
      if (idx > 0) {
        _rutaProyecto = _rutaArchivoActual!.substring(0, idx);
      }
    }
    _codigoActual = contenido;
    _tieneCambiosSinGuardar = false;
    _diagnosticos = const <DiagnosticoCompilacionIde>[];
    _revisionDocumento++;
    if (_rutaArchivoActual != null) {
      _registrarReciente(_rutaArchivoActual!);
    }
    notifyListeners();
  }

  void nuevoDocumento({
    String? contenido,
    String nombreArchivo = 'main.c',
  }) {
    _rutaArchivoActual = null;
    _nombreArchivoActual = nombreArchivo;
    _codigoActual = contenido ?? plantillaEspIdfPredeterminada;
    _tieneCambiosSinGuardar = false;
    _diagnosticos = const <DiagnosticoCompilacionIde>[];
    _revisionDocumento++;
    notifyListeners();
  }

  void marcarGuardado(String ruta) {
    final limpio = ruta.trim();
    if (limpio.isNotEmpty) {
      _rutaArchivoActual = limpio;
      _nombreArchivoActual = limpio.split(RegExp(r'[\\/]')).last;
      final idx = limpio.lastIndexOf(RegExp(r'[\\/]'));
      if (idx > 0) {
        _rutaProyecto = limpio.substring(0, idx);
      }
      _registrarReciente(limpio);
    }
    _tieneCambiosSinGuardar = false;
    notifyListeners();
  }

  void _registrarReciente(String ruta) {
    final nueva = <String>[
      ruta,
      ..._archivosRecientes.where((r) => r != ruta),
    ];
    _archivosRecientes =
        nueva.length > 20 ? nueva.sublist(0, 20) : List.unmodifiable(nueva);
  }

  void actualizarArchivosProyecto(List<String> rutas) {
    _archivosProyecto = List<String>.unmodifiable(rutas);
    notifyListeners();
  }

  void actualizarHardware({
    String? placa,
    String? target,
    String? puerto,
  }) {
    bool cambio = false;
    if (placa != null && placa != _placaSeleccionada) {
      _placaSeleccionada = placa;
      cambio = true;
    }
    if (target != null && target != _targetIdfSeleccionado) {
      _targetIdfSeleccionado = target;
      cambio = true;
    }
    if (puerto != null && puerto != _puertoSeleccionado) {
      _puertoSeleccionado = puerto;
      cambio = true;
    }
    if (cambio) notifyListeners();
  }

  void actualizarNombreProyecto(String nombre) {
    final limpio = nombre.trim();
    if (limpio.isNotEmpty && limpio != _nombreProyecto) {
      _nombreProyecto = limpio;
      notifyListeners();
    }
  }

  void actualizarDiagnosticos(List<DiagnosticoCompilacionIde> lista) {
    _diagnosticos = List<DiagnosticoCompilacionIde>.unmodifiable(lista);
    notifyListeners();
  }

  void limpiarDiagnosticos() {
    if (_diagnosticos.isEmpty) return;
    _diagnosticos = const <DiagnosticoCompilacionIde>[];
    notifyListeners();
  }

  void irADiagnostico(DiagnosticoCompilacionIde diag) {
    onSolicitarDestino?.call('editor');
    accionesEditor?.irALinea?.call(diag.linea);
    registrarLog(
      'Navegando a ${diag.archivo}:${diag.linea}:${diag.columna} — ${diag.mensaje}',
    );
  }

  void navegarA(String idDestino) {
    onSolicitarDestino?.call(idDestino);
  }

  void registrarLog(String mensaje) {
    onRegistrarLog?.call(mensaje);
  }
}

final EstadoEspacioTrabajoIde estadoEspacioTrabajoGlobal =
    EstadoEspacioTrabajoIde();

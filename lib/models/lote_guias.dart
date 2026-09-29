/// Cotización de prueba de un lote de guías desde Excel — ver
/// MasivosController / CotizarLoteGuiasCommand en el backend.
library;

import 'dart:convert';
import 'dart:typed_data';

double? _d(dynamic v) => (v as num?)?.toDouble();

class ResumenLoteDto {
  const ResumenLoteDto({
    required this.cliente,
    required this.cuenta,
    required this.matriz,
    required this.origenPrecio,
    required this.tasaIva,
    required this.totalFilas,
    required this.filasValidas,
    required this.filasConError,
    required this.costoTotalSinIva,
    required this.ventaSinIva,
    required this.iva,
    required this.ventaConIva,
    required this.utilidadSinIva,
  });

  final String cliente;
  final String cuenta;
  final String matriz;
  final String origenPrecio;
  final double tasaIva;
  final int totalFilas;
  final int filasValidas;
  final int filasConError;
  final double costoTotalSinIva;
  final double ventaSinIva;
  final double iva;
  final double ventaConIva;
  final double utilidadSinIva;

  factory ResumenLoteDto.fromJson(Map<String, dynamic> j) => ResumenLoteDto(
        cliente: j['cliente'] as String,
        cuenta: j['cuenta'] as String,
        matriz: j['matriz'] as String,
        origenPrecio: j['origenPrecio'] as String,
        tasaIva: _d(j['tasaIva']) ?? 0,
        totalFilas: j['totalFilas'] as int,
        filasValidas: j['filasValidas'] as int,
        filasConError: j['filasConError'] as int,
        costoTotalSinIva: _d(j['costoTotalSinIva']) ?? 0,
        ventaSinIva: _d(j['ventaSinIva']) ?? 0,
        iva: _d(j['iva']) ?? 0,
        ventaConIva: _d(j['ventaConIva']) ?? 0,
        utilidadSinIva: _d(j['utilidadSinIva']) ?? 0,
      );
}

class ResultadoFilaLoteDto {
  const ResultadoFilaLoteDto({
    required this.numeroFila,
    required this.valida,
    this.destinoCp,
    this.pesoCobradoKg,
    this.precioConIva,
    this.observaciones,
  });

  final int numeroFila;
  final bool valida;
  final String? destinoCp;
  final double? pesoCobradoKg;
  final double? precioConIva;
  final String? observaciones;

  factory ResultadoFilaLoteDto.fromJson(Map<String, dynamic> j) => ResultadoFilaLoteDto(
        numeroFila: j['numeroFila'] as int,
        valida: j['valida'] as bool,
        destinoCp: j['destinoCp'] as String?,
        pesoCobradoKg: _d(j['pesoCobradoKg']),
        precioConIva: _d(j['precioConIva']),
        observaciones: j['observaciones'] as String?,
      );
}

class ResultadoCotizacionLoteDto {
  const ResultadoCotizacionLoteDto({
    required this.resumen,
    required this.filas,
    required this.archivo,
    required this.nombreArchivo,
  });

  final ResumenLoteDto resumen;
  final List<ResultadoFilaLoteDto> filas;

  /// El mismo Excel subido, con columnas de resultado y hoja "Resumen".
  final Uint8List archivo;
  final String nombreArchivo;

  factory ResultadoCotizacionLoteDto.fromJson(Map<String, dynamic> j) => ResultadoCotizacionLoteDto(
        resumen: ResumenLoteDto.fromJson(j['resumen'] as Map<String, dynamic>),
        filas: (j['filas'] as List<dynamic>)
            .map((e) => ResultadoFilaLoteDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        archivo: base64Decode(j['archivoBase64'] as String),
        nombreArchivo: j['nombreArchivo'] as String,
      );
}

/// Generación masiva — ver LoteGuias en el backend.
enum EstadoLote { enProceso, pausado, completado, cancelado }

EstadoLote estadoLoteFromJson(String v) => switch (v) {
      'Pausado' => EstadoLote.pausado,
      'Completado' => EstadoLote.completado,
      'Cancelado' => EstadoLote.cancelado,
      _ => EstadoLote.enProceso,
    };

extension EstadoLoteEtiqueta on EstadoLote {
  String get etiqueta => switch (this) {
        EstadoLote.enProceso => 'En proceso',
        EstadoLote.pausado => 'Pausado',
        EstadoLote.completado => 'Completado',
        EstadoLote.cancelado => 'Cancelado',
      };
}

enum EstadoRenglonLote { pendiente, procesando, generada, error, cancelado }

EstadoRenglonLote estadoRenglonFromJson(String v) => switch (v) {
      'Procesando' => EstadoRenglonLote.procesando,
      'Generada' => EstadoRenglonLote.generada,
      'Error' => EstadoRenglonLote.error,
      'Cancelado' => EstadoRenglonLote.cancelado,
      _ => EstadoRenglonLote.pendiente,
    };

enum AccionLote { pausar, reanudar, cancelar, reintentarErrores }

extension AccionLoteJson on AccionLote {
  String toJson() => switch (this) {
        AccionLote.pausar => 'Pausar',
        AccionLote.reanudar => 'Reanudar',
        AccionLote.cancelar => 'Cancelar',
        AccionLote.reintentarErrores => 'ReintentarErrores',
      };
}

class LoteRenglonDto {
  const LoteRenglonDto({
    required this.id,
    required this.numeroFila,
    required this.estado,
    this.destinoCp,
    this.numeroGuia,
    this.precioCobrado,
    this.mensaje,
    required this.intentos,
  });

  final String id;
  final int numeroFila;
  final EstadoRenglonLote estado;
  final String? destinoCp;
  final String? numeroGuia;
  final double? precioCobrado;
  final String? mensaje;
  final int intentos;

  factory LoteRenglonDto.fromJson(Map<String, dynamic> j) => LoteRenglonDto(
        id: j['id'] as String,
        numeroFila: j['numeroFila'] as int,
        estado: estadoRenglonFromJson(j['estado'] as String),
        destinoCp: j['destinoCp'] as String?,
        numeroGuia: j['numeroGuia'] as String?,
        precioCobrado: _d(j['precioCobrado']),
        mensaje: j['mensaje'] as String?,
        intentos: j['intentos'] as int? ?? 0,
      );
}

class LoteGuiasDto {
  const LoteGuiasDto({
    required this.id,
    required this.cliente,
    required this.cuenta,
    required this.nombreArchivo,
    required this.estado,
    this.motivoPausa,
    required this.fechaCreacion,
    this.fechaFin,
    required this.total,
    required this.pendientes,
    required this.generadas,
    required this.errores,
    required this.cancelados,
    this.totalCobradoSinIva,
    this.renglones,
  });

  final String id;
  final String cliente;
  final String cuenta;
  final String nombreArchivo;
  final EstadoLote estado;
  final String? motivoPausa;
  final DateTime fechaCreacion;
  final DateTime? fechaFin;
  final int total;
  final int pendientes;
  final int generadas;
  final int errores;
  final int cancelados;
  final double? totalCobradoSinIva;
  final List<LoteRenglonDto>? renglones;

  /// Avance 0..1 (generadas + errores + cancelados sobre el total).
  double get avance => total == 0 ? 0 : (generadas + errores + cancelados) / total;

  factory LoteGuiasDto.fromJson(Map<String, dynamic> j) => LoteGuiasDto(
        id: j['id'] as String,
        cliente: j['cliente'] as String,
        cuenta: j['cuenta'] as String,
        nombreArchivo: j['nombreArchivo'] as String,
        estado: estadoLoteFromJson(j['estado'] as String),
        motivoPausa: j['motivoPausa'] as String?,
        fechaCreacion: DateTime.parse(j['fechaCreacion'] as String),
        fechaFin: j['fechaFin'] == null ? null : DateTime.parse(j['fechaFin'] as String),
        total: j['total'] as int,
        pendientes: j['pendientes'] as int,
        generadas: j['generadas'] as int,
        errores: j['errores'] as int,
        cancelados: j['cancelados'] as int,
        totalCobradoSinIva: _d(j['totalCobradoSinIva']),
        renglones: (j['renglones'] as List<dynamic>?)
            ?.map((e) => LoteRenglonDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

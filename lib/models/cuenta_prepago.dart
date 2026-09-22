import 'forma_pago.dart';

enum TipoMovimientoCuentaPrepago { recarga, consumo }

TipoMovimientoCuentaPrepago tipoMovimientoCuentaPrepagoFromJson(String valor) => switch (valor) {
      'Recarga' => TipoMovimientoCuentaPrepago.recarga,
      'Consumo' => TipoMovimientoCuentaPrepago.consumo,
      _ => throw ArgumentError('TipoMovimientoCuentaPrepago desconocido: $valor'),
    };

extension TipoMovimientoCuentaPrepagoJson on TipoMovimientoCuentaPrepago {
  String toJson() => switch (this) {
        TipoMovimientoCuentaPrepago.recarga => 'Recarga',
        TipoMovimientoCuentaPrepago.consumo => 'Consumo',
      };

  String get etiqueta => switch (this) {
        TipoMovimientoCuentaPrepago.recarga => 'Recarga',
        TipoMovimientoCuentaPrepago.consumo => 'Consumo',
      };
}

/// Espejo de MovimientoCuentaCorrienteDto pero para saldo prepagado (ver
/// MovimientoCuentaPrepagoDto en el backend).
class MovimientoCuentaPrepagoDto {
  const MovimientoCuentaPrepagoDto({
    required this.id,
    required this.tipo,
    required this.monto,
    required this.saldoResultante,
    required this.concepto,
    required this.guiaId,
    required this.fecha,
    required this.formaPago,
  });

  final String id;
  final TipoMovimientoCuentaPrepago tipo;
  final double monto;
  final double saldoResultante;
  final String concepto;
  final String? guiaId;
  final DateTime fecha;

  /// Medio por el que entró el dinero — solo en movimientos de tipo recarga.
  final FormaPago? formaPago;

  factory MovimientoCuentaPrepagoDto.fromJson(Map<String, dynamic> json) => MovimientoCuentaPrepagoDto(
        id: json['id'] as String,
        tipo: tipoMovimientoCuentaPrepagoFromJson(json['tipo'] as String),
        monto: (json['monto'] as num).toDouble(),
        saldoResultante: (json['saldoResultante'] as num).toDouble(),
        concepto: json['concepto'] as String,
        guiaId: json['guiaId'] as String?,
        fecha: DateTime.parse(json['fecha'] as String),
        formaPago: json['formaPago'] == null ? null : formaPagoFromJson(json['formaPago'] as String),
      );
}

/// Espejo de CuentaCorrienteDto pero para saldo prepagado (ver
/// CuentaPrepagoDto en el backend). Un cliente Prepago sin ninguna recarga
/// todavía no tiene fila propia — el backend regresa saldo 0 con id vacío
/// en ese caso, nunca un 404 (ver ObtenerEstadoCuentaPrepagoQuery).
class CuentaPrepagoDto {
  const CuentaPrepagoDto({
    required this.id,
    required this.clienteFinalId,
    required this.saldoDisponible,
    required this.fechaUltimoMovimiento,
    required this.movimientos,
  });

  final String id;
  final String clienteFinalId;
  final double saldoDisponible;
  final DateTime? fechaUltimoMovimiento;
  final List<MovimientoCuentaPrepagoDto> movimientos;

  factory CuentaPrepagoDto.fromJson(Map<String, dynamic> json) => CuentaPrepagoDto(
        id: json['id'] as String,
        clienteFinalId: json['clienteFinalId'] as String,
        saldoDisponible: (json['saldoDisponible'] as num).toDouble(),
        fechaUltimoMovimiento: json['fechaUltimoMovimiento'] == null
            ? null
            : DateTime.parse(json['fechaUltimoMovimiento'] as String),
        movimientos: (json['movimientos'] as List<dynamic>? ?? [])
            .map((e) => MovimientoCuentaPrepagoDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

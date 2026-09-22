import 'forma_pago.dart';

enum TipoMovimientoCuentaCorriente { cargo, abono }

TipoMovimientoCuentaCorriente tipoMovimientoCuentaCorrienteFromJson(String valor) => switch (valor) {
      'Cargo' => TipoMovimientoCuentaCorriente.cargo,
      'Abono' => TipoMovimientoCuentaCorriente.abono,
      _ => throw ArgumentError('TipoMovimientoCuentaCorriente desconocido: $valor'),
    };

extension TipoMovimientoCuentaCorrienteJson on TipoMovimientoCuentaCorriente {
  String toJson() => switch (this) {
        TipoMovimientoCuentaCorriente.cargo => 'Cargo',
        TipoMovimientoCuentaCorriente.abono => 'Abono',
      };

  String get etiqueta => switch (this) {
        TipoMovimientoCuentaCorriente.cargo => 'Cargo',
        TipoMovimientoCuentaCorriente.abono => 'Abono',
      };
}

class MovimientoCuentaCorrienteDto {
  const MovimientoCuentaCorrienteDto({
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
  final TipoMovimientoCuentaCorriente tipo;
  final double monto;
  final double saldoResultante;
  final String concepto;
  final String? guiaId;
  final DateTime fecha;

  /// Medio por el que entró el dinero — solo en movimientos de tipo abono.
  final FormaPago? formaPago;

  factory MovimientoCuentaCorrienteDto.fromJson(Map<String, dynamic> json) => MovimientoCuentaCorrienteDto(
        id: json['id'] as String,
        tipo: tipoMovimientoCuentaCorrienteFromJson(json['tipo'] as String),
        monto: (json['monto'] as num).toDouble(),
        saldoResultante: (json['saldoResultante'] as num).toDouble(),
        concepto: json['concepto'] as String,
        guiaId: json['guiaId'] as String?,
        fecha: DateTime.parse(json['fecha'] as String),
        formaPago: json['formaPago'] == null ? null : formaPagoFromJson(json['formaPago'] as String),
      );
}

class CuentaCorrienteDto {
  const CuentaCorrienteDto({
    required this.id,
    required this.clienteFinalId,
    required this.saldoActual,
    required this.fechaUltimoMovimiento,
    required this.movimientos,
  });

  final String id;
  final String clienteFinalId;
  final double saldoActual;
  final DateTime? fechaUltimoMovimiento;
  final List<MovimientoCuentaCorrienteDto> movimientos;

  factory CuentaCorrienteDto.fromJson(Map<String, dynamic> json) => CuentaCorrienteDto(
        id: json['id'] as String,
        clienteFinalId: json['clienteFinalId'] as String,
        saldoActual: (json['saldoActual'] as num).toDouble(),
        fechaUltimoMovimiento: json['fechaUltimoMovimiento'] == null
            ? null
            : DateTime.parse(json['fechaUltimoMovimiento'] as String),
        movimientos: (json['movimientos'] as List<dynamic>? ?? [])
            .map((e) => MovimientoCuentaCorrienteDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

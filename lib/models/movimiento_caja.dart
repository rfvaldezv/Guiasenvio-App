import 'forma_pago.dart';

/// Si el movimiento es dinero que YA se recibió (Abono) o solo un aumento de
/// lo que un cliente debe / consumo de saldo ya recibido antes (Cargo) —
/// espejo de NaturalezaMovimientoCaja en el backend. Solo los Abono son
/// plata que debería aparecer en el estado de cuenta bancario.
enum NaturalezaMovimientoCaja { cargo, abono }

NaturalezaMovimientoCaja naturalezaMovimientoCajaFromJson(String valor) => switch (valor) {
      'Cargo' => NaturalezaMovimientoCaja.cargo,
      'Abono' => NaturalezaMovimientoCaja.abono,
      _ => throw ArgumentError('NaturalezaMovimientoCaja desconocida: $valor'),
    };

extension NaturalezaMovimientoCajaJson on NaturalezaMovimientoCaja {
  String toJson() => switch (this) {
        NaturalezaMovimientoCaja.cargo => 'Cargo',
        NaturalezaMovimientoCaja.abono => 'Abono',
      };

  String get etiqueta => switch (this) {
        NaturalezaMovimientoCaja.cargo => 'Cargo',
        NaturalezaMovimientoCaja.abono => 'Abono',
      };
}

/// Origen concreto del movimiento — espejo de TipoMovimientoCaja en el
/// backend (ver MovimientoCaja.cs).
enum TipoMovimientoCaja {
  cargoCredito,
  abonoCredito,
  consumoPrepago,
  recargaPrepago,
  cobroPagoInmediato,
  ventaMostrador,
  facturaCobrada,
}

TipoMovimientoCaja tipoMovimientoCajaFromJson(String valor) => switch (valor) {
      'CargoCredito' => TipoMovimientoCaja.cargoCredito,
      'AbonoCredito' => TipoMovimientoCaja.abonoCredito,
      'ConsumoPrepago' => TipoMovimientoCaja.consumoPrepago,
      'RecargaPrepago' => TipoMovimientoCaja.recargaPrepago,
      'CobroPagoInmediato' => TipoMovimientoCaja.cobroPagoInmediato,
      'VentaMostrador' => TipoMovimientoCaja.ventaMostrador,
      'FacturaCobrada' => TipoMovimientoCaja.facturaCobrada,
      _ => throw ArgumentError('TipoMovimientoCaja desconocido: $valor'),
    };

extension TipoMovimientoCajaJson on TipoMovimientoCaja {
  String toJson() => switch (this) {
        TipoMovimientoCaja.cargoCredito => 'CargoCredito',
        TipoMovimientoCaja.abonoCredito => 'AbonoCredito',
        TipoMovimientoCaja.consumoPrepago => 'ConsumoPrepago',
        TipoMovimientoCaja.recargaPrepago => 'RecargaPrepago',
        TipoMovimientoCaja.cobroPagoInmediato => 'CobroPagoInmediato',
        TipoMovimientoCaja.ventaMostrador => 'VentaMostrador',
        TipoMovimientoCaja.facturaCobrada => 'FacturaCobrada',
      };

  String get etiqueta => switch (this) {
        TipoMovimientoCaja.cargoCredito => 'Cargo a crédito',
        TipoMovimientoCaja.abonoCredito => 'Abono a crédito',
        TipoMovimientoCaja.consumoPrepago => 'Consumo prepago',
        TipoMovimientoCaja.recargaPrepago => 'Recarga prepago',
        TipoMovimientoCaja.cobroPagoInmediato => 'Cobro inmediato (Openpay)',
        TipoMovimientoCaja.ventaMostrador => 'Venta de mostrador',
        TipoMovimientoCaja.facturaCobrada => 'Factura cobrada',
      };
}

/// Un renglón de la bitácora unificada de caja (ver MovimientoCaja en el
/// backend) — la fuente de la vista consolidada de Conciliación Bancaria:
/// TODO cargo y abono, de cualquier esquema de pago, en un solo lugar.
class MovimientoCajaDto {
  const MovimientoCajaDto({
    required this.id,
    required this.naturaleza,
    required this.tipo,
    required this.monto,
    required this.concepto,
    required this.fecha,
    required this.vendedorId,
    this.clienteFinalId,
    this.guiaId,
    this.facturaId,
    this.formaPago,
    this.referenciaExterna,
    this.clienteNombre,
    this.vendedorNombre,
  });

  final String id;
  final NaturalezaMovimientoCaja naturaleza;
  final TipoMovimientoCaja tipo;
  final double monto;
  final String concepto;
  final DateTime fecha;
  final String vendedorId;
  final String? clienteFinalId;
  final String? guiaId;
  final String? facturaId;

  /// Medio por el que entró el dinero — solo en movimientos Abono; null en Cargo.
  final FormaPago? formaPago;

  /// Referencia externa (p. ej. el CargoId de Openpay en un cobro inmediato).
  final String? referenciaExterna;

  /// Razón social del cliente / nombre del vendedor, ya resueltos por el
  /// backend — null si el movimiento no tiene cliente (poco común) o si el
  /// handler no lo resolvió.
  final String? clienteNombre;
  final String? vendedorNombre;

  factory MovimientoCajaDto.fromJson(Map<String, dynamic> json) => MovimientoCajaDto(
        id: json['id'] as String,
        naturaleza: naturalezaMovimientoCajaFromJson(json['naturaleza'] as String),
        tipo: tipoMovimientoCajaFromJson(json['tipo'] as String),
        monto: (json['monto'] as num).toDouble(),
        concepto: json['concepto'] as String,
        fecha: DateTime.parse(json['fecha'] as String),
        vendedorId: json['vendedorId'] as String,
        clienteFinalId: json['clienteFinalId'] as String?,
        guiaId: json['guiaId'] as String?,
        facturaId: json['facturaId'] as String?,
        formaPago: json['formaPago'] == null ? null : formaPagoFromJson(json['formaPago'] as String),
        referenciaExterna: json['referenciaExterna'] as String?,
        clienteNombre: json['clienteNombre'] as String?,
        vendedorNombre: json['vendedorNombre'] as String?,
      );
}

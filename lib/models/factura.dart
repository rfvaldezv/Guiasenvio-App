import 'forma_pago.dart';

enum TipoFactura { comisionVendedor, consumoCliente }

TipoFactura tipoFacturaFromJson(String valor) => switch (valor) {
      'ComisionVendedor' => TipoFactura.comisionVendedor,
      'ConsumoCliente' => TipoFactura.consumoCliente,
      _ => throw ArgumentError('TipoFactura desconocido: $valor'),
    };

extension TipoFacturaJson on TipoFactura {
  String toJson() => switch (this) {
        TipoFactura.comisionVendedor => 'ComisionVendedor',
        TipoFactura.consumoCliente => 'ConsumoCliente',
      };

  String get etiqueta => switch (this) {
        TipoFactura.comisionVendedor => 'Comisión de vendedor',
        TipoFactura.consumoCliente => 'Consumo de cliente',
      };
}

enum EstadoFactura { pendiente, emitida, cancelada, cobrada }

EstadoFactura estadoFacturaFromJson(String valor) => switch (valor) {
      'Pendiente' => EstadoFactura.pendiente,
      'Emitida' => EstadoFactura.emitida,
      'Cancelada' => EstadoFactura.cancelada,
      'Cobrada' => EstadoFactura.cobrada,
      _ => throw ArgumentError('EstadoFactura desconocido: $valor'),
    };

extension EstadoFacturaJson on EstadoFactura {
  String toJson() => switch (this) {
        EstadoFactura.pendiente => 'Pendiente',
        EstadoFactura.emitida => 'Emitida',
        EstadoFactura.cancelada => 'Cancelada',
        EstadoFactura.cobrada => 'Cobrada',
      };

  String get etiqueta => switch (this) {
        EstadoFactura.pendiente => 'Pendiente',
        EstadoFactura.emitida => 'Emitida',
        EstadoFactura.cancelada => 'Cancelada',
        EstadoFactura.cobrada => 'Cobrada',
      };
}

class FacturaDetalleDto {
  const FacturaDetalleDto({
    required this.id,
    required this.concepto,
    required this.cantidad,
    required this.precioUnitario,
    required this.importe,
    required this.guiaId,
    required this.comisionId,
  });

  final String id;
  final String concepto;
  final double cantidad;
  final double precioUnitario;
  final double importe;
  final String? guiaId;
  final String? comisionId;

  factory FacturaDetalleDto.fromJson(Map<String, dynamic> json) => FacturaDetalleDto(
        id: json['id'] as String,
        concepto: json['concepto'] as String,
        cantidad: (json['cantidad'] as num).toDouble(),
        precioUnitario: (json['precioUnitario'] as num).toDouble(),
        importe: (json['importe'] as num).toDouble(),
        guiaId: json['guiaId'] as String?,
        comisionId: json['comisionId'] as String?,
      );
}

class FacturaDto {
  const FacturaDto({
    required this.id,
    required this.tipo,
    required this.vendedorId,
    required this.clienteFinalId,
    required this.folio,
    required this.uuidCfdi,
    required this.subtotal,
    required this.iva,
    required this.total,
    required this.periodoInicio,
    required this.periodoFin,
    required this.estado,
    required this.fechaEmision,
    required this.detalles,
    this.clienteNombre,
    this.vendedorNombre,
    this.fechaCobro,
    this.formaPagoCobro,
    this.referenciaCobro,
  });

  final String id;
  final TipoFactura tipo;
  final String? vendedorId;
  final String? clienteFinalId;
  final String? folio;
  final String? uuidCfdi;
  final double subtotal;
  final double iva;
  final double total;
  final DateTime periodoInicio;
  final DateTime periodoFin;
  final EstadoFactura estado;
  final DateTime? fechaEmision;
  final List<FacturaDetalleDto> detalles;

  /// Razón social del cliente / nombre del vendedor, ya resueltos por el
  /// backend (ver FacturaDto.ClienteNombre/VendedorNombre) — null solo en
  /// una de comisión de vendedor (no tiene cliente) o de consumo de cliente
  /// (no tiene vendedor propio), o si el handler no los resolvió.
  final String? clienteNombre;
  final String? vendedorNombre;

  /// Aditivo (ver Factura.Cobrar en el backend) — null hasta que la factura
  /// se marca como cobrada (ver EstadoFactura.cobrada).
  final DateTime? fechaCobro;
  final FormaPago? formaPagoCobro;
  final String? referenciaCobro;

  factory FacturaDto.fromJson(Map<String, dynamic> json) => FacturaDto(
        id: json['id'] as String,
        tipo: tipoFacturaFromJson(json['tipo'] as String),
        vendedorId: json['vendedorId'] as String?,
        clienteFinalId: json['clienteFinalId'] as String?,
        folio: json['folio'] as String?,
        uuidCfdi: json['uuidCfdi'] as String?,
        subtotal: (json['subtotal'] as num).toDouble(),
        iva: (json['iva'] as num).toDouble(),
        total: (json['total'] as num).toDouble(),
        periodoInicio: DateTime.parse(json['periodoInicio'] as String),
        periodoFin: DateTime.parse(json['periodoFin'] as String),
        estado: estadoFacturaFromJson(json['estado'] as String),
        fechaEmision: json['fechaEmision'] == null ? null : DateTime.parse(json['fechaEmision'] as String),
        detalles: (json['detalles'] as List<dynamic>? ?? [])
            .map((e) => FacturaDetalleDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        clienteNombre: json['clienteNombre'] as String?,
        vendedorNombre: json['vendedorNombre'] as String?,
        fechaCobro: json['fechaCobro'] == null ? null : DateTime.parse(json['fechaCobro'] as String),
        formaPagoCobro: json['formaPagoCobro'] == null ? null : formaPagoFromJson(json['formaPagoCobro'] as String),
        referenciaCobro: json['referenciaCobro'] as String?,
      );
}

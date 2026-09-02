enum TipoPagoCliente { credito, pagoInmediato, prepago }

TipoPagoCliente tipoPagoClienteFromJson(String valor) => switch (valor) {
      'Credito' => TipoPagoCliente.credito,
      'PagoInmediato' => TipoPagoCliente.pagoInmediato,
      'Prepago' => TipoPagoCliente.prepago,
      _ => throw ArgumentError('TipoPagoCliente desconocido: $valor'),
    };

extension TipoPagoClienteJson on TipoPagoCliente {
  String toJson() => switch (this) {
        TipoPagoCliente.credito => 'Credito',
        TipoPagoCliente.pagoInmediato => 'PagoInmediato',
        TipoPagoCliente.prepago => 'Prepago',
      };

  String get etiqueta => switch (this) {
        TipoPagoCliente.credito => 'Crédito',
        TipoPagoCliente.pagoInmediato => 'Pago inmediato',
        TipoPagoCliente.prepago => 'Prepago',
      };
}

class ClienteFinalDto {
  const ClienteFinalDto({
    required this.id,
    required this.razonSocial,
    required this.rfc,
    required this.email,
    required this.telefono,
    required this.tipoPago,
    required this.limiteCredito,
    required this.vendedorId,
    required this.activo,
    required this.tieneTarjetaGuardada,
    required this.tarjetaMarca,
    required this.tarjetaUltimosDigitos,
    required this.tarjetaAutorizadaEn,
  });

  final String id;
  final String razonSocial;
  final String? rfc;
  final String email;
  final String? telefono;
  final TipoPagoCliente tipoPago;
  final double? limiteCredito;
  final String vendedorId;
  final bool activo;

  /// Tarjeta guardada para el esquema PagoInmediato (Openpay) — nunca se
  /// expone el número real ni ningún id de Openpay, solo lo necesario para
  /// mostrarle al usuario qué tarjeta tiene guardada (ver ClienteFinalDto
  /// en el backend).
  final bool tieneTarjetaGuardada;
  final String? tarjetaMarca;
  final String? tarjetaUltimosDigitos;
  final DateTime? tarjetaAutorizadaEn;

  factory ClienteFinalDto.fromJson(Map<String, dynamic> json) => ClienteFinalDto(
        id: json['id'] as String,
        razonSocial: json['razonSocial'] as String,
        rfc: json['rfc'] as String?,
        email: json['email'] as String,
        telefono: json['telefono'] as String?,
        tipoPago: tipoPagoClienteFromJson(json['tipoPago'] as String),
        limiteCredito: (json['limiteCredito'] as num?)?.toDouble(),
        vendedorId: json['vendedorId'] as String,
        activo: json['activo'] as bool,
        tieneTarjetaGuardada: json['tieneTarjetaGuardada'] as bool? ?? false,
        tarjetaMarca: json['tarjetaMarca'] as String?,
        tarjetaUltimosDigitos: json['tarjetaUltimosDigitos'] as String?,
        tarjetaAutorizadaEn:
            json['tarjetaAutorizadaEn'] == null ? null : DateTime.parse(json['tarjetaAutorizadaEn'] as String),
      );
}

/// Un renglón del reporte de cartera — ver ClienteCarteraDto en el backend.
class ClienteCarteraDto {
  const ClienteCarteraDto({
    required this.clienteFinalId,
    required this.razonSocial,
    required this.vendedorId,
    required this.tipoPago,
    required this.limiteCredito,
    required this.saldoActual,
    required this.porcentajeUtilizado,
    required this.activo,
  });

  final String clienteFinalId;
  final String razonSocial;
  final String vendedorId;
  final TipoPagoCliente tipoPago;
  final double? limiteCredito;
  final double saldoActual;

  /// Null si no es cliente de crédito, o si es de crédito pero sin límite capturado.
  final double? porcentajeUtilizado;
  final bool activo;

  factory ClienteCarteraDto.fromJson(Map<String, dynamic> json) => ClienteCarteraDto(
        clienteFinalId: json['clienteFinalId'] as String,
        razonSocial: json['razonSocial'] as String,
        vendedorId: json['vendedorId'] as String,
        tipoPago: tipoPagoClienteFromJson(json['tipoPago'] as String),
        limiteCredito: (json['limiteCredito'] as num?)?.toDouble(),
        saldoActual: (json['saldoActual'] as num).toDouble(),
        porcentajeUtilizado: (json['porcentajeUtilizado'] as num?)?.toDouble(),
        activo: json['activo'] as bool,
      );
}

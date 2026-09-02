/// Cómo se hizo el contacto de cobranza — ver TipoContactoCobranza en el backend.
enum TipoContactoCobranza { llamada, email, whatsApp, visita }

TipoContactoCobranza tipoContactoCobranzaFromJson(String valor) => switch (valor) {
      'Llamada' => TipoContactoCobranza.llamada,
      'Email' => TipoContactoCobranza.email,
      'WhatsApp' => TipoContactoCobranza.whatsApp,
      'Visita' => TipoContactoCobranza.visita,
      _ => throw ArgumentError('TipoContactoCobranza desconocido: $valor'),
    };

extension TipoContactoCobranzaJson on TipoContactoCobranza {
  String toJson() => switch (this) {
        TipoContactoCobranza.llamada => 'Llamada',
        TipoContactoCobranza.email => 'Email',
        TipoContactoCobranza.whatsApp => 'WhatsApp',
        TipoContactoCobranza.visita => 'Visita',
      };

  String get etiqueta => switch (this) {
        TipoContactoCobranza.llamada => 'Llamada',
        TipoContactoCobranza.email => 'Email',
        TipoContactoCobranza.whatsApp => 'WhatsApp',
        TipoContactoCobranza.visita => 'Visita',
      };
}

/// Resultado de una gestión de cobro — ver ResultadoGestionCobranza en el
/// backend. PromesaPago exige capturar [GestionCobranzaDto.fechaPromesaPago].
enum ResultadoGestionCobranza { promesaPago, sinRespuesta, pagado, disputa }

ResultadoGestionCobranza resultadoGestionCobranzaFromJson(String valor) => switch (valor) {
      'PromesaPago' => ResultadoGestionCobranza.promesaPago,
      'SinRespuesta' => ResultadoGestionCobranza.sinRespuesta,
      'Pagado' => ResultadoGestionCobranza.pagado,
      'Disputa' => ResultadoGestionCobranza.disputa,
      _ => throw ArgumentError('ResultadoGestionCobranza desconocido: $valor'),
    };

extension ResultadoGestionCobranzaJson on ResultadoGestionCobranza {
  String toJson() => switch (this) {
        ResultadoGestionCobranza.promesaPago => 'PromesaPago',
        ResultadoGestionCobranza.sinRespuesta => 'SinRespuesta',
        ResultadoGestionCobranza.pagado => 'Pagado',
        ResultadoGestionCobranza.disputa => 'Disputa',
      };

  String get etiqueta => switch (this) {
        ResultadoGestionCobranza.promesaPago => 'Promesa de pago',
        ResultadoGestionCobranza.sinRespuesta => 'Sin respuesta',
        ResultadoGestionCobranza.pagado => 'Pagado',
        ResultadoGestionCobranza.disputa => 'Disputa',
      };
}

/// Bitácora de una gestión de cobro sobre un cliente de crédito — registro
/// de auditoría de un contacto ya hecho, no tiene estado que cambie
/// después. Espejo de GestionCobranzaDto en el backend.
class GestionCobranzaDto {
  const GestionCobranzaDto({
    required this.id,
    required this.clienteFinalId,
    required this.fechaGestion,
    required this.tipoContacto,
    required this.resultado,
    required this.fechaPromesaPago,
    required this.comentario,
    required this.registradoPorUsuarioId,
  });

  final String id;
  final String clienteFinalId;
  final DateTime fechaGestion;
  final TipoContactoCobranza tipoContacto;
  final ResultadoGestionCobranza resultado;

  /// Solo tiene valor cuando [resultado] es promesaPago.
  final DateTime? fechaPromesaPago;
  final String? comentario;
  final String registradoPorUsuarioId;

  factory GestionCobranzaDto.fromJson(Map<String, dynamic> json) => GestionCobranzaDto(
        id: json['id'] as String,
        clienteFinalId: json['clienteFinalId'] as String,
        fechaGestion: DateTime.parse(json['fechaGestion'] as String),
        tipoContacto: tipoContactoCobranzaFromJson(json['tipoContacto'] as String),
        resultado: resultadoGestionCobranzaFromJson(json['resultado'] as String),
        fechaPromesaPago:
            json['fechaPromesaPago'] == null ? null : DateTime.parse(json['fechaPromesaPago'] as String),
        comentario: json['comentario'] as String?,
        registradoPorUsuarioId: json['registradoPorUsuarioId'] as String,
      );
}

/// Un renglón del dashboard de cartera vencida — solo clientes de Crédito
/// con algo vencido (ver ListarSaldosVencidosQuery/SaldoVencidoClienteDto
/// en el backend).
class SaldoVencidoClienteDto {
  const SaldoVencidoClienteDto({
    required this.clienteFinalId,
    required this.razonSocial,
    required this.vendedorId,
    required this.saldoActual,
    required this.montoVencido,
    required this.fechaVencimientoMasAntigua,
  });

  final String clienteFinalId;
  final String razonSocial;
  final String vendedorId;
  final double saldoActual;
  final double montoVencido;
  final DateTime fechaVencimientoMasAntigua;

  factory SaldoVencidoClienteDto.fromJson(Map<String, dynamic> json) => SaldoVencidoClienteDto(
        clienteFinalId: json['clienteFinalId'] as String,
        razonSocial: json['razonSocial'] as String,
        vendedorId: json['vendedorId'] as String,
        saldoActual: (json['saldoActual'] as num).toDouble(),
        montoVencido: (json['montoVencido'] as num).toDouble(),
        fechaVencimientoMasAntigua: DateTime.parse(json['fechaVencimientoMasAntigua'] as String),
      );
}

/// A qué tipo de persona (según el RFC) aplica un régimen fiscal del
/// catálogo c_RegimenFiscal del SAT — el PAC (Solución Factible) rechaza el
/// timbrado con el error CFDI40158 si el régimen del receptor no
/// corresponde a su tipo de persona, así que esto sirve para filtrar el
/// selector en EditarClienteDialog y evitar esa combinación desde la
/// captura, en vez de que el error salga hasta que se intenta facturar.
enum PersonaFiscal { fisica, moral, ambas }

/// Catálogo de referencia para el selector de "Régimen fiscal" al editar un
/// cliente — subconjunto de c_RegimenFiscal (SAT) con los regímenes más
/// comunes para persona física/moral, no el catálogo completo. Verifica
/// contra el catálogo oficial del SAT (o el que provea el PAC, Solución
/// Factible) antes de depender de que esta lista esté completa/vigente.
const regimenesFiscales = <(String codigo, String etiqueta, PersonaFiscal persona)>[
  ('601', '601 - General de Ley Personas Morales', PersonaFiscal.moral),
  ('603', '603 - Personas Morales con Fines no Lucrativos', PersonaFiscal.moral),
  ('605', '605 - Sueldos y Salarios e Ingresos Asimilados a Salarios', PersonaFiscal.fisica),
  ('606', '606 - Arrendamiento', PersonaFiscal.fisica),
  ('608', '608 - Demás ingresos', PersonaFiscal.fisica),
  ('612', '612 - Personas Físicas con Actividades Empresariales y Profesionales', PersonaFiscal.fisica),
  ('614', '614 - Ingresos por intereses', PersonaFiscal.fisica),
  ('616', '616 - Sin obligaciones fiscales', PersonaFiscal.fisica),
  ('621', '621 - Incorporación Fiscal', PersonaFiscal.fisica),
  (
    '625',
    '625 - Régimen de las Actividades Empresariales con ingresos a través de Plataformas Tecnológicas',
    PersonaFiscal.fisica,
  ),
  ('626', '626 - Régimen Simplificado de Confianza (RESICO)', PersonaFiscal.ambas),
];

/// Persona fiscal que implica [rfc] por su longitud (13 caracteres = persona
/// física, 12 = persona moral, igual que lo valida el PAC) — null si el RFC
/// está vacío o a medio capturar, caso en el que no conviene filtrar nada
/// todavía.
PersonaFiscal? personaFiscalPorRfc(String? rfc) {
  final limpio = rfc?.trim() ?? '';
  if (limpio.length == 13) return PersonaFiscal.fisica;
  if (limpio.length == 12) return PersonaFiscal.moral;
  return null;
}

/// Subconjunto de [regimenesFiscales] válido para el tipo de persona que
/// implica [rfc] (ver [personaFiscalPorRfc]) — el catálogo completo si el
/// RFC todavía no deja claro el tipo de persona, para no bloquear la
/// captura. Esto es lo que evita, desde EditarClienteDialog, dejar guardado
/// un régimen que el PAC va a rechazar con el error CFDI40158.
List<(String codigo, String etiqueta, PersonaFiscal persona)> regimenesFiscalesPara(String? rfc) {
  final persona = personaFiscalPorRfc(rfc);
  if (persona == null) return regimenesFiscales;
  return regimenesFiscales.where((r) => r.$3 == persona || r.$3 == PersonaFiscal.ambas).toList();
}

/// Catálogo de referencia para "Uso de CFDI" — subconjunto de c_UsoCFDI
/// (SAT, versión CFDI 4.0) con los usos más comunes. Mismo aviso que
/// [regimenesFiscales]: verifica contra el catálogo oficial antes de
/// depender de que esté completo.
const usosCfdi = <(String codigo, String etiqueta)>[
  ('G01', 'G01 - Adquisición de mercancías'),
  ('G02', 'G02 - Devoluciones, descuentos o bonificaciones'),
  ('G03', 'G03 - Gastos en general'),
  ('I01', 'I01 - Construcciones'),
  ('I08', 'I08 - Otra maquinaria y equipo'),
  ('D01', 'D01 - Honorarios médicos, dentales y gastos hospitalarios'),
  ('S01', 'S01 - Sin efectos fiscales'),
  ('CP01', 'CP01 - Pagos'),
  ('CN01', 'CN01 - Nómina'),
];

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
    this.regimenFiscalReceptor,
    this.usoCfdi,
    this.codigoPostalFiscal,
    this.saldoActual,
    this.saldoDisponiblePrepago,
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

  /// Los 3 datos que exige CFDI 4.0 del receptor para poder facturarle —
  /// ver ClienteFinal.RegimenFiscalReceptor/UsoCfdi/CodigoPostalFiscal en el
  /// backend. Null mientras no se hayan capturado (el cliente no se ha
  /// editado, o no se le va a facturar todavía).
  final String? regimenFiscalReceptor;
  final String? usoCfdi;
  final String? codigoPostalFiscal;

  /// Solo tiene valor si [tipoPago] es Crédito (lo que el cliente debe hoy);
  /// null para los demás esquemas. Se usa en el Cotizador para avisar el
  /// crédito disponible antes de generar una guía — ver
  /// ClienteFinalDto.SaldoActual en el backend.
  final double? saldoActual;

  /// Espejo de [saldoActual] pero para Prepago (saldo a favor del cliente);
  /// null para los demás esquemas.
  final double? saldoDisponiblePrepago;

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
        regimenFiscalReceptor: json['regimenFiscalReceptor'] as String?,
        usoCfdi: json['usoCfdi'] as String?,
        codigoPostalFiscal: json['codigoPostalFiscal'] as String?,
        saldoActual: (json['saldoActual'] as num?)?.toDouble(),
        saldoDisponiblePrepago: (json['saldoDisponiblePrepago'] as num?)?.toDouble(),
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

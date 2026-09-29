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

/// Clasificación comercial del cliente — código de un catálogo administrable
/// (ver SegmentoComercial en el backend; SegmentoComercialDto/
/// segmentos_comerciales_service.dart en esta app), ya no un enum fijo en
/// código: un nuevo segmento se da de alta desde "Segmentos comerciales"
/// (solo Administrador), sin tocar ni volver a publicar la app. El nombre
/// para mostrar y el esquema de liquidación (Crédito/PagoInmediato/Prepago)
/// de un código dado se resuelven contra ese catálogo — ver
/// [SegmentosComercialesLookup] en segmento_comercial.dart.
typedef Segmento = String;

/// Códigos de los 5 segmentos "de sistema" sembrados junto con la migración
/// (espejo de SegmentosDeSistema en el backend) — se siguen usando como
/// default puntual en un puñado de flujos que necesitan un código fijo sin
/// depender de que el catálogo ya haya terminado de cargar: venta de
/// mostrador/invitado sin cuenta, y el segmento con el que cotiza un
/// Vendedor que no configuró ninguno por defecto. Un Administrador podría en
/// teoría desactivar alguno de estos 5 desde "Segmentos comerciales" —mismo
/// riesgo aceptado que ya existe en el backend.
class SegmentosDeSistema {
  const SegmentosDeSistema._();
  static const l1Mostrador = 'L1Mostrador';
  static const l2Registrado = 'L2Registrado';
  static const l3Prepago = 'L3Prepago';
  static const l4PrepagoPlus = 'L4PrepagoPlus';
  static const l5Credito = 'L5Credito';
}

class ClienteFinalDto {
  const ClienteFinalDto({
    required this.id,
    required this.razonSocial,
    required this.rfc,
    required this.email,
    required this.telefono,
    required this.segmento,
    required this.esquemaLiquidacion,
    required this.limiteCredito,
    required this.vendedorId,
    required this.activo,
    required this.tieneTarjetaGuardada,
    required this.tarjetaMarca,
    required this.tarjetaUltimosDigitos,
    required this.tarjetaAutorizadaEn,
    this.diasCredito,
    this.regimenFiscalReceptor,
    this.usoCfdi,
    this.codigoPostalFiscal,
    this.saldoActual,
    this.saldoDisponiblePrepago,
    this.cuentaExclusivaId,
    this.porcentajeReventa,
    this.porcentajeMargenPersonalizado,
  });

  final String id;
  final String razonSocial;
  final String? rfc;
  final String email;
  final String? telefono;
  final Segmento segmento;

  /// Esquema de liquidación de [segmento] — ya no se deriva con un switch
  /// fijo (el catálogo es administrable, ver SegmentoComercial en el
  /// backend): el backend lo resuelve contra el catálogo y lo manda
  /// resuelto aquí.
  final TipoPagoCliente esquemaLiquidacion;

  /// Alias de [esquemaLiquidacion] — se conserva este nombre porque ya es el
  /// criterio que usa toda la UI (crédito vs. prepago vs. pago inmediato),
  /// sin importar el segmento fino.
  TipoPagoCliente get tipoPago => esquemaLiquidacion;

  final double? limiteCredito;

  /// Solo tiene valor si [esquemaLiquidacion] es Crédito. Ver
  /// ActualizarEsquemaPagoCommand en el backend.
  final int? diasCredito;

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

  /// Cuenta (de un Proveedor) a la que este cliente queda ligado en
  /// exclusiva — null (el caso normal) si no tiene esta restricción y puede
  /// facturarse con cualquier cuenta que el vendedor elija en el Cotizador.
  /// Ver ClienteFinal.CuentaExclusivaId en el backend.
  final String? cuentaExclusivaId;

  /// Porcentaje (0-100) que este cliente le suma, por su cuenta, al precio
  /// que se le cobra para revender el servicio a sus propios clientes — caso
  /// de uso: un cliente que además es su propio pequeño revendedor. Null
  /// (el caso normal) para quien no revende nada. Puramente informativo: no
  /// cambia en nada lo que se le cobra/factura — ver
  /// ClienteFinal.PorcentajeReventa en el backend, y
  /// [calcularPrecioReventa]/[calcularUtilidadReventa] para sugerirle a este
  /// cliente cuánto le conviene cobrar.
  final double? porcentajeReventa;

  /// % de utilidad propio de este cliente sobre el costo del proveedor (sin
  /// IVA) — gana sobre el de su segmento al aceptar la cotización. Null = usa
  /// el de su segmento. Ver ClienteFinal.PorcentajeMargenPersonalizado en el
  /// backend. A diferencia de [porcentajeReventa], SÍ cambia lo que se le cobra.
  final double? porcentajeMargenPersonalizado;

  /// Precio sugerido al que este cliente podría revender, a partir de lo que
  /// ya se le cobra ([precioCliente]) — espejo de
  /// ClienteFinal.CalcularPrecioReventa en el backend. Null si no tiene
  /// [porcentajeReventa] configurado.
  double? calcularPrecioReventa(double precioCliente) =>
      porcentajeReventa == null ? null : precioCliente * (1 + porcentajeReventa! / 100);

  /// Utilidad que se quedaría este cliente si revende al precio sugerido de
  /// [calcularPrecioReventa] — espejo de ClienteFinal.CalcularUtilidadReventa.
  double? calcularUtilidadReventa(double precioCliente) {
    final precioReventa = calcularPrecioReventa(precioCliente);
    return precioReventa == null ? null : precioReventa - precioCliente;
  }

  factory ClienteFinalDto.fromJson(Map<String, dynamic> json) => ClienteFinalDto(
        id: json['id'] as String,
        razonSocial: json['razonSocial'] as String,
        rfc: json['rfc'] as String?,
        email: json['email'] as String,
        telefono: json['telefono'] as String?,
        segmento: json['segmento'] as String,
        esquemaLiquidacion: tipoPagoClienteFromJson(json['esquemaLiquidacion'] as String),
        limiteCredito: (json['limiteCredito'] as num?)?.toDouble(),
        diasCredito: (json['diasCredito'] as num?)?.toInt(),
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
        cuentaExclusivaId: json['cuentaExclusivaId'] as String?,
        porcentajeReventa: (json['porcentajeReventa'] as num?)?.toDouble(),
        porcentajeMargenPersonalizado: (json['porcentajeMargenPersonalizado'] as num?)?.toDouble(),
      );
}

/// Un renglón del reporte de cartera — ver ClienteCarteraDto en el backend.
class ClienteCarteraDto {
  const ClienteCarteraDto({
    required this.clienteFinalId,
    required this.razonSocial,
    required this.vendedorId,
    required this.segmento,
    required this.esquemaLiquidacion,
    required this.limiteCredito,
    required this.saldoActual,
    required this.porcentajeUtilizado,
    required this.activo,
  });

  final String clienteFinalId;
  final String razonSocial;
  final String vendedorId;
  final Segmento segmento;

  /// Ver [ClienteFinalDto.esquemaLiquidacion].
  final TipoPagoCliente esquemaLiquidacion;

  /// Alias de [esquemaLiquidacion] — ver [ClienteFinalDto.tipoPago].
  TipoPagoCliente get tipoPago => esquemaLiquidacion;

  final double? limiteCredito;
  final double saldoActual;

  /// Null si no es cliente de crédito, o si es de crédito pero sin límite capturado.
  final double? porcentajeUtilizado;
  final bool activo;

  factory ClienteCarteraDto.fromJson(Map<String, dynamic> json) => ClienteCarteraDto(
        clienteFinalId: json['clienteFinalId'] as String,
        razonSocial: json['razonSocial'] as String,
        vendedorId: json['vendedorId'] as String,
        segmento: json['segmento'] as String,
        esquemaLiquidacion: tipoPagoClienteFromJson(json['esquemaLiquidacion'] as String),
        limiteCredito: (json['limiteCredito'] as num?)?.toDouble(),
        saldoActual: (json['saldoActual'] as num).toDouble(),
        porcentajeUtilizado: (json['porcentajeUtilizado'] as num?)?.toDouble(),
        activo: json['activo'] as bool,
      );
}

import 'cliente_final.dart';

enum EstadoGuia { generada, enTransito, entregada, cancelada, excepcion }

EstadoGuia estadoGuiaFromJson(String valor) => switch (valor) {
      'Generada' => EstadoGuia.generada,
      'EnTransito' => EstadoGuia.enTransito,
      'Entregada' => EstadoGuia.entregada,
      'Cancelada' => EstadoGuia.cancelada,
      'Excepcion' => EstadoGuia.excepcion,
      _ => throw ArgumentError('EstadoGuia desconocido: $valor'),
    };

extension EstadoGuiaJson on EstadoGuia {
  String toJson() => switch (this) {
        EstadoGuia.generada => 'Generada',
        EstadoGuia.enTransito => 'EnTransito',
        EstadoGuia.entregada => 'Entregada',
        EstadoGuia.cancelada => 'Cancelada',
        EstadoGuia.excepcion => 'Excepcion',
      };

  String get etiqueta => switch (this) {
        EstadoGuia.generada => 'Generada',
        EstadoGuia.enTransito => 'En tránsito',
        EstadoGuia.entregada => 'Entregada',
        EstadoGuia.cancelada => 'Cancelada',
        EstadoGuia.excepcion => 'Excepción',
      };
}

/// Por dónde entró la guía a la plataforma — ver CanalGuia en el backend.
/// En la UI se muestra como "Origen del registro" (no confundir con
/// [GuiaDto.origen], que es el CP de origen del envío).
enum CanalGuia { cotizador, masiva, historico, api, whatsApp }

CanalGuia canalGuiaFromJson(String? valor) => switch (valor) {
      'Masiva' => CanalGuia.masiva,
      'Historico' => CanalGuia.historico,
      'Api' => CanalGuia.api,
      'WhatsApp' => CanalGuia.whatsApp,
      _ => CanalGuia.cotizador,
    };

extension CanalGuiaJson on CanalGuia {
  String toJson() => switch (this) {
        CanalGuia.cotizador => 'Cotizador',
        CanalGuia.masiva => 'Masiva',
        CanalGuia.historico => 'Historico',
        CanalGuia.api => 'Api',
        CanalGuia.whatsApp => 'WhatsApp',
      };

  String get etiqueta => switch (this) {
        CanalGuia.cotizador => 'Cotizador',
        CanalGuia.masiva => 'Masiva',
        CanalGuia.historico => 'Histórico',
        CanalGuia.api => 'API',
        CanalGuia.whatsApp => 'WhatsApp',
      };
}

class RastreoEventoDto {
  const RastreoEventoDto({
    required this.id,
    required this.fecha,
    required this.descripcion,
    required this.ubicacion,
    required this.fuente,
  });

  final String id;
  final DateTime fecha;
  final String descripcion;
  final String? ubicacion;
  final String fuente;

  factory RastreoEventoDto.fromJson(Map<String, dynamic> json) => RastreoEventoDto(
        id: json['id'] as String,
        fecha: DateTime.parse(json['fecha'] as String),
        descripcion: json['descripcion'] as String,
        ubicacion: json['ubicacion'] as String?,
        fuente: json['fuente'] as String,
      );
}

class GuiaDto {
  const GuiaDto({
    required this.id,
    required this.cotizacionId,
    required this.clienteFinalId,
    required this.vendedorId,
    required this.proveedorId,
    required this.cuentaId,
    required this.numeroGuia,
    required this.origen,
    required this.destino,
    required this.pesoKg,
    required this.costo,
    required this.precioVenta,
    required this.margen,
    required this.tipoPago,
    required this.estado,
    required this.pdfReferencia,
    required this.fechaGeneracion,
    required this.fechaEntregaEstimada,
    required this.fechaEntregaReal,
    required this.eventosRastreo,
    this.facturada = false,
    this.recoleccionSolicitada = false,
    this.paqueteriaReal,
    this.servicioReal,
    this.facturaEmitidaId,
    this.clienteNombre,
    this.vendedorNombre,
    this.tieneSolicitudCancelacionPendiente = false,
    this.precioSugerido,
    this.canal = CanalGuia.cotizador,
    this.urlRastreoPublico,
    this.puedeCancelarse = true,
    this.motivoNoCancelable,
  });

  final String id;
  final String? cotizacionId;
  final String clienteFinalId;
  final String vendedorId;
  final String proveedorId;
  final String cuentaId;
  final String? numeroGuia;
  final String origen;
  final String destino;
  final double pesoKg;
  final double costo;
  final double precioVenta;
  final double margen;
  final TipoPagoCliente tipoPago;
  final EstadoGuia estado;
  final String? pdfReferencia;
  final DateTime fechaGeneracion;
  final DateTime? fechaEntregaEstimada;
  final DateTime? fechaEntregaReal;
  final List<RastreoEventoDto> eventosRastreo;

  /// Si ya forma parte de una factura de consumo no cancelada — ver
  /// GuiaDto.Facturada en el backend (solo "por-vendedor" lo calcula de verdad).
  final bool facturada;

  /// Si el vendedor pidió recolección a domicilio al generarla — ver
  /// Guia.RecoleccionSolicitada en el backend. Por ahora es solo un registro
  /// de la intención (ningún proveedor tiene la integración real conectada
  /// todavía), útil para que Soporte sepa qué guías agendar manualmente.
  final bool recoleccionSolicitada;

  /// Para un agregador multi-paquetería (Manuable): la paquetería real que
  /// finalmente atendió este envío (p. ej. "Estafeta", "FedEx") — ver
  /// Guia.PaqueteriaReal en el backend. Null para proveedores de una sola
  /// paquetería y para guías generadas antes de este cambio.
  final String? paqueteriaReal;

  /// Junto con [paqueteriaReal]: el nivel de servicio con el que finalmente
  /// se generó este envío — ver GuiaDto.ServicioReal en el backend.
  final String? servicioReal;

  /// Id de la factura ya EMITIDA (timbrada, no solo solicitada) que incluye
  /// esta guía — ver GuiaDto.FacturaEmitidaId en el backend. Distinto de
  /// [facturada]: puede haber factura solicitada (facturada = true) todavía
  /// sin timbrar (facturaEmitidaId = null). Cuando no es null, "Mis guías"
  /// puede ofrecer descargar el XML/PDF del CFDI directamente aquí.
  final String? facturaEmitidaId;

  /// Nombre/razón social del cliente y del vendedor, ya resueltos por el
  /// backend (ver GuiaDto.ClienteNombre/VendedorNombre) — null solo si el
  /// handler que armó esta guía no los resolvió (p. ej. respuestas viejas
  /// en caché). Para las pantallas de Soporte/Reportes/Facturación, en vez
  /// de mostrar el Guid crudo de clienteFinalId/vendedorId.
  final String? clienteNombre;
  final String? vendedorNombre;

  /// Si esta guía tiene una "solicitud de cancelación" del vendedor (ver
  /// GuiasService.solicitarCancelacion) todavía sin resolver — ver
  /// GuiaDto.TieneSolicitudCancelacionPendiente en el backend. Se limpia
  /// solo cuando alguien de Soporte/Administrador realmente cancela la guía
  /// (GuiasService.cancelar); no hay forma de "descartar" la solicitud sin
  /// cancelar.
  final bool tieneSolicitudCancelacionPendiente;

  /// Precio que sugería el sistema cuando el vendedor capturó [precioVenta]
  /// a mano (siempre menor o igual). Null = se cobró el sugerido.
  final double? precioSugerido;

  /// Por dónde entró la guía (Cotizador, Masiva, Histórico, API, WhatsApp).
  final CanalGuia canal;

  /// URL pública de rastreo en la web de la paquetería real (Estafeta, DHL,
  /// FedEx, UPS, iMile, PaqueteExpress, ampm...) — armada en el backend por
  /// IUrlRastreoBuilder a partir de [paqueteriaReal] y [numeroGuia]. Null si
  /// la paquetería no está en el catálogo del builder, o si la guía no tiene
  /// número asignado. Cuando es null, la UI oculta el botón "Rastrear".
  final String? urlRastreoPublico;

  /// Si la guía puede cancelarse aún — ver GuiaDto.CalcularCancelabilidad en
  /// el backend. False para guías EnTransito/Entregada/Cancelada. Cuando es
  /// false, la UI oculta "Solicitar cancelación" y muestra [motivoNoCancelable].
  final bool puedeCancelarse;

  /// Mensaje para el usuario explicando por qué no se puede cancelar — null
  /// cuando [puedeCancelarse] es true. Ej. "La guía ya fue recibida por la
  /// paquetería. No procede cancelación."
  final String? motivoNoCancelable;

  factory GuiaDto.fromJson(Map<String, dynamic> json) => GuiaDto(
        id: json['id'] as String,
        cotizacionId: json['cotizacionId'] as String?,
        clienteFinalId: json['clienteFinalId'] as String,
        vendedorId: json['vendedorId'] as String,
        proveedorId: json['proveedorId'] as String,
        cuentaId: json['cuentaId'] as String,
        numeroGuia: json['numeroGuia'] as String?,
        origen: json['origen'] as String,
        destino: json['destino'] as String,
        pesoKg: (json['pesoKg'] as num).toDouble(),
        costo: (json['costo'] as num).toDouble(),
        precioVenta: (json['precioVenta'] as num).toDouble(),
        margen: (json['margen'] as num).toDouble(),
        tipoPago: tipoPagoClienteFromJson(json['tipoPago'] as String),
        estado: estadoGuiaFromJson(json['estado'] as String),
        pdfReferencia: json['pdfReferencia'] as String?,
        fechaGeneracion: DateTime.parse(json['fechaGeneracion'] as String),
        fechaEntregaEstimada: json['fechaEntregaEstimada'] == null
            ? null
            : DateTime.parse(json['fechaEntregaEstimada'] as String),
        fechaEntregaReal:
            json['fechaEntregaReal'] == null ? null : DateTime.parse(json['fechaEntregaReal'] as String),
        eventosRastreo: (json['eventosRastreo'] as List<dynamic>? ?? [])
            .map((e) => RastreoEventoDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        facturada: json['facturada'] as bool? ?? false,
        recoleccionSolicitada: json['recoleccionSolicitada'] as bool? ?? false,
        paqueteriaReal: json['paqueteriaReal'] as String?,
        servicioReal: json['servicioReal'] as String?,
        facturaEmitidaId: json['facturaEmitidaId'] as String?,
        clienteNombre: json['clienteNombre'] as String?,
        vendedorNombre: json['vendedorNombre'] as String?,
        tieneSolicitudCancelacionPendiente: json['tieneSolicitudCancelacionPendiente'] as bool? ?? false,
        precioSugerido: (json['precioSugerido'] as num?)?.toDouble(),
        canal: canalGuiaFromJson(json['canal'] as String?),
        urlRastreoPublico: json['urlRastreoPublico'] as String?,
        puedeCancelarse: json['puedeCancelarse'] as bool? ?? true,
        motivoNoCancelable: json['motivoNoCancelable'] as String?,
      );
}

/// Guías de un vendedor todavía sin facturar, separadas en los dos pools que
/// junta el cierre de mes (ver ListarGuiasPoolSinFacturarQuery/
/// CerrarMesFacturacionCommand en el backend): [sinCliente] es venta de
/// mostrador (sin cliente real asignado); [conClientePendiente] tiene
/// cliente real pero nadie pidió su factura a tiempo. El cierre de mes junta
/// ambos pools en una sola factura al Mostrador del vendedor.
class PoolFacturacionDto {
  const PoolFacturacionDto({required this.sinCliente, required this.conClientePendiente});

  final List<GuiaDto> sinCliente;
  final List<GuiaDto> conClientePendiente;

  int get total => sinCliente.length + conClientePendiente.length;

  factory PoolFacturacionDto.fromJson(Map<String, dynamic> json) => PoolFacturacionDto(
        sinCliente: (json['sinCliente'] as List<dynamic>? ?? [])
            .map((e) => GuiaDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        conClientePendiente: (json['conClientePendiente'] as List<dynamic>? ?? [])
            .map((e) => GuiaDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

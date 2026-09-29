enum TipoComision { porcentaje, montoFijo }

TipoComision tipoComisionFromJson(String valor) => switch (valor) {
      'Porcentaje' => TipoComision.porcentaje,
      'MontoFijo' => TipoComision.montoFijo,
      _ => throw ArgumentError('TipoComision desconocido: $valor'),
    };

extension TipoComisionJson on TipoComision {
  String toJson() => switch (this) {
        TipoComision.porcentaje => 'Porcentaje',
        TipoComision.montoFijo => 'MontoFijo',
      };

  String get etiqueta => switch (this) {
        TipoComision.porcentaje => 'Porcentaje',
        TipoComision.montoFijo => 'Monto fijo',
      };
}

enum PeriodoCorte { semanal, quincenal, mensual }

PeriodoCorte periodoCorteFromJson(String valor) => switch (valor) {
      'Semanal' => PeriodoCorte.semanal,
      'Quincenal' => PeriodoCorte.quincenal,
      'Mensual' => PeriodoCorte.mensual,
      _ => throw ArgumentError('PeriodoCorte desconocido: $valor'),
    };

extension PeriodoCorteJson on PeriodoCorte {
  String toJson() => switch (this) {
        PeriodoCorte.semanal => 'Semanal',
        PeriodoCorte.quincenal => 'Quincenal',
        PeriodoCorte.mensual => 'Mensual',
      };

  String get etiqueta => switch (this) {
        PeriodoCorte.semanal => 'Semanal',
        PeriodoCorte.quincenal => 'Quincenal',
        PeriodoCorte.mensual => 'Mensual',
      };
}

/// Origen de una comisión (ver Comisiones.OrigenComision en el backend):
/// VentaPropia es la comisión normal por vender una guía; BonoReferido es
/// el bono que cobra quien recomendó al vendedor que vendió esa guía (ver
/// Usuario.ReferidoPorVendedorId / BonoReferidoEventHandler). Comparten toda
/// la infraestructura de reportes/autorizar/pagar — solo cambia este campo
/// y, en un bono, [ComisionDto.vendedorReferidoId]. ComisionJerarquica es
/// la comisión de un ancestro (Usuario.PorcentajeComisionSobreEquipo) sobre
/// lo que vende su red hacia abajo — ver [ComisionDto.vendedorSubordinadoId].
enum OrigenComision { ventaPropia, bonoReferido, comisionJerarquica }

OrigenComision origenComisionFromJson(String valor) => switch (valor) {
      'VentaPropia' => OrigenComision.ventaPropia,
      'BonoReferido' => OrigenComision.bonoReferido,
      'ComisionJerarquica' => OrigenComision.comisionJerarquica,
      _ => throw ArgumentError('OrigenComision desconocido: $valor'),
    };

extension OrigenComisionJson on OrigenComision {
  String toJson() => switch (this) {
        OrigenComision.ventaPropia => 'VentaPropia',
        OrigenComision.bonoReferido => 'BonoReferido',
        OrigenComision.comisionJerarquica => 'ComisionJerarquica',
      };

  String get etiqueta => switch (this) {
        OrigenComision.ventaPropia => 'Venta propia',
        OrigenComision.bonoReferido => 'Bono por recomendación',
        OrigenComision.comisionJerarquica => 'Comisión de equipo',
      };
}

enum EstadoComision { pendiente, autorizada, pagada }

EstadoComision estadoComisionFromJson(String valor) => switch (valor) {
      'Pendiente' => EstadoComision.pendiente,
      'Autorizada' => EstadoComision.autorizada,
      'Pagada' => EstadoComision.pagada,
      _ => throw ArgumentError('EstadoComision desconocido: $valor'),
    };

extension EstadoComisionJson on EstadoComision {
  String toJson() => switch (this) {
        EstadoComision.pendiente => 'Pendiente',
        EstadoComision.autorizada => 'Autorizada',
        EstadoComision.pagada => 'Pagada',
      };

  String get etiqueta => switch (this) {
        EstadoComision.pendiente => 'Pendiente',
        EstadoComision.autorizada => 'Autorizada',
        EstadoComision.pagada => 'Pagada',
      };
}

class ReglaComisionDto {
  const ReglaComisionDto({
    required this.id,
    required this.vendedorId,
    required this.proveedorId,
    required this.pesoDesdeKg,
    required this.pesoHastaKg,
    required this.tipo,
    required this.valor,
    required this.periodoCorte,
    required this.activa,
  });

  final String id;
  final String vendedorId;
  final String? proveedorId;
  final double pesoDesdeKg;
  final double pesoHastaKg;
  final TipoComision tipo;
  final double valor;
  final PeriodoCorte periodoCorte;
  final bool activa;

  factory ReglaComisionDto.fromJson(Map<String, dynamic> json) => ReglaComisionDto(
        id: json['id'] as String,
        vendedorId: json['vendedorId'] as String,
        proveedorId: json['proveedorId'] as String?,
        pesoDesdeKg: (json['pesoDesdeKg'] as num).toDouble(),
        pesoHastaKg: (json['pesoHastaKg'] as num).toDouble(),
        tipo: tipoComisionFromJson(json['tipo'] as String),
        valor: (json['valor'] as num).toDouble(),
        periodoCorte: periodoCorteFromJson(json['periodoCorte'] as String),
        activa: json['activa'] as bool,
      );
}

class ComisionDto {
  const ComisionDto({
    required this.id,
    required this.vendedorId,
    required this.guiaId,
    this.reglaComisionId,
    required this.monto,
    required this.periodoInicio,
    required this.periodoFin,
    required this.estado,
    required this.fechaAutorizacion,
    required this.fechaPago,
    this.origen = OrigenComision.ventaPropia,
    this.vendedorReferidoId,
    this.vendedorSubordinadoId,
  });

  final String id;
  final String vendedorId;
  final String guiaId;

  /// Null cuando [origen] es BonoReferido — un bono por recomendación no
  /// nace de una ReglaComision propia (ver Comision.CrearBonoReferido).
  final String? reglaComisionId;
  final double monto;
  final DateTime periodoInicio;
  final DateTime periodoFin;
  final EstadoComision estado;
  final DateTime? fechaAutorizacion;
  final DateTime? fechaPago;

  /// VentaPropia (default) o BonoReferido — ver [OrigenComision].
  final OrigenComision origen;

  /// Solo presente cuando [origen] es BonoReferido: el vendedor recomendado
  /// cuya guía disparó este bono (quien lo cobra sigue siendo [vendedorId]).
  final String? vendedorReferidoId;

  /// Solo presente cuando [origen] es ComisionJerarquica: el vendedor de la
  /// red (hacia abajo) que vendió la guía que generó esta comisión.
  final String? vendedorSubordinadoId;

  factory ComisionDto.fromJson(Map<String, dynamic> json) => ComisionDto(
        id: json['id'] as String,
        vendedorId: json['vendedorId'] as String,
        guiaId: json['guiaId'] as String,
        reglaComisionId: json['reglaComisionId'] as String?,
        monto: (json['monto'] as num).toDouble(),
        periodoInicio: DateTime.parse(json['periodoInicio'] as String),
        periodoFin: DateTime.parse(json['periodoFin'] as String),
        estado: estadoComisionFromJson(json['estado'] as String),
        fechaAutorizacion:
            json['fechaAutorizacion'] == null ? null : DateTime.parse(json['fechaAutorizacion'] as String),
        fechaPago: json['fechaPago'] == null ? null : DateTime.parse(json['fechaPago'] as String),
        origen: json['origen'] == null ? OrigenComision.ventaPropia : origenComisionFromJson(json['origen'] as String),
        vendedorReferidoId: json['vendedorReferidoId'] as String?,
        vendedorSubordinadoId: json['vendedorSubordinadoId'] as String?,
      );
}

class ResumenComisionesPeriodoDto {
  const ResumenComisionesPeriodoDto({
    required this.vendedorId,
    required this.periodoInicio,
    required this.periodoFin,
    required this.totalGuias,
    required this.montoPendiente,
    required this.montoAutorizado,
    required this.montoPagado,
  });

  final String vendedorId;
  final DateTime periodoInicio;
  final DateTime periodoFin;
  final int totalGuias;
  final double montoPendiente;
  final double montoAutorizado;
  final double montoPagado;

  factory ResumenComisionesPeriodoDto.fromJson(Map<String, dynamic> json) => ResumenComisionesPeriodoDto(
        vendedorId: json['vendedorId'] as String,
        periodoInicio: DateTime.parse(json['periodoInicio'] as String),
        periodoFin: DateTime.parse(json['periodoFin'] as String),
        totalGuias: json['totalGuias'] as int,
        montoPendiente: (json['montoPendiente'] as num).toDouble(),
        montoAutorizado: (json['montoAutorizado'] as num).toDouble(),
        montoPagado: (json['montoPagado'] as num).toDouble(),
      );
}

/// Un renglón del reporte consolidado (un vendedor) — ver
/// ResumenComisionesConsolidadoDto.PorVendedor en el backend.
class ComisionVendedorResumenDto {
  const ComisionVendedorResumenDto({
    required this.vendedorId,
    required this.totalGuias,
    required this.montoPendiente,
    required this.montoAutorizado,
    required this.montoPagado,
  });

  final String vendedorId;
  final int totalGuias;
  final double montoPendiente;
  final double montoAutorizado;
  final double montoPagado;

  factory ComisionVendedorResumenDto.fromJson(Map<String, dynamic> json) => ComisionVendedorResumenDto(
        vendedorId: json['vendedorId'] as String,
        totalGuias: json['totalGuias'] as int,
        montoPendiente: (json['montoPendiente'] as num).toDouble(),
        montoAutorizado: (json['montoAutorizado'] as num).toDouble(),
        montoPagado: (json['montoPagado'] as num).toDouble(),
      );
}

/// Reporte de cierre de periodo: todos los vendedores a la vez — panel de
/// Reportes (ver ComisionesController.Consolidado).
class ResumenComisionesConsolidadoDto {
  const ResumenComisionesConsolidadoDto({
    required this.periodoInicio,
    required this.periodoFin,
    required this.porVendedor,
    required this.totalGuias,
    required this.totalPendiente,
    required this.totalAutorizado,
    required this.totalPagado,
  });

  final DateTime periodoInicio;
  final DateTime periodoFin;
  final List<ComisionVendedorResumenDto> porVendedor;
  final int totalGuias;
  final double totalPendiente;
  final double totalAutorizado;
  final double totalPagado;

  factory ResumenComisionesConsolidadoDto.fromJson(Map<String, dynamic> json) => ResumenComisionesConsolidadoDto(
        periodoInicio: DateTime.parse(json['periodoInicio'] as String),
        periodoFin: DateTime.parse(json['periodoFin'] as String),
        porVendedor: (json['porVendedor'] as List<dynamic>? ?? [])
            .map((e) => ComisionVendedorResumenDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        totalGuias: json['totalGuias'] as int,
        totalPendiente: (json['totalPendiente'] as num).toDouble(),
        totalAutorizado: (json['totalAutorizado'] as num).toDouble(),
        totalPagado: (json['totalPagado'] as num).toDouble(),
      );
}

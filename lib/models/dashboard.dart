/// Modelos de los 3 dashboards (Administrador/Vendedor/Mi dashboard) — ver
/// DashboardsController y GuiasEnvio.Application.Dashboards en el backend.
/// Todos los enums viajan como string (JsonStringEnumConverter global, ver
/// Program.cs), igual que el resto de la app.
library;

enum PeriodoDashboard { mesActual, mesAnterior, anual }

extension PeriodoDashboardJson on PeriodoDashboard {
  /// Nombre tal como lo espera el query param `?periodo=` (enlazado por
  /// nombre del lado del backend, no requiere JSON) — ver DashboardsController.
  String toJson() => switch (this) {
        PeriodoDashboard.mesActual => 'MesActual',
        PeriodoDashboard.mesAnterior => 'MesAnterior',
        PeriodoDashboard.anual => 'Anual',
      };

  String get etiqueta => switch (this) {
        PeriodoDashboard.mesActual => 'Mes actual',
        PeriodoDashboard.mesAnterior => 'Mes anterior',
        PeriodoDashboard.anual => 'Año actual',
      };
}

enum SemaforoNivel { verde, amarillo, rojo }

SemaforoNivel semaforoNivelFromJson(String valor) => switch (valor) {
      'Verde' => SemaforoNivel.verde,
      'Amarillo' => SemaforoNivel.amarillo,
      'Rojo' => SemaforoNivel.rojo,
      _ => throw ArgumentError('SemaforoNivel desconocido: $valor'),
    };

class RangoPeriodoDashboardDto {
  const RangoPeriodoDashboardDto({
    required this.inicio,
    required this.fin,
    required this.inicioComparacion,
    required this.finComparacion,
    required this.etiqueta,
  });

  final DateTime inicio;
  final DateTime fin;
  final DateTime inicioComparacion;
  final DateTime finComparacion;
  final String etiqueta;

  factory RangoPeriodoDashboardDto.fromJson(Map<String, dynamic> json) => RangoPeriodoDashboardDto(
        inicio: DateTime.parse(json['inicio'] as String),
        fin: DateTime.parse(json['fin'] as String),
        inicioComparacion: DateTime.parse(json['inicioComparacion'] as String),
        finComparacion: DateTime.parse(json['finComparacion'] as String),
        etiqueta: json['etiqueta'] as String,
      );
}

/// Un KPI con su comparación contra el periodo anterior — `porcentajeCambio`
/// null significa "sin comparación posible" (el periodo anterior fue cero),
/// no que no hubo cambio: la UI debe mostrar "nuevo"/"sin datos previos" en
/// vez de una flecha en ese caso (ver KpiCard).
class KpiComparativoDto {
  const KpiComparativoDto({
    required this.valorActual,
    required this.valorAnterior,
    required this.porcentajeCambio,
  });

  final double valorActual;
  final double valorAnterior;
  final double? porcentajeCambio;

  factory KpiComparativoDto.fromJson(Map<String, dynamic> json) => KpiComparativoDto(
        valorActual: (json['valorActual'] as num).toDouble(),
        valorAnterior: (json['valorAnterior'] as num).toDouble(),
        porcentajeCambio: (json['porcentajeCambio'] as num?)?.toDouble(),
      );
}

class PuntoSerieDto {
  const PuntoSerieDto({required this.fecha, required this.valor});

  final DateTime fecha;
  final double valor;

  factory PuntoSerieDto.fromJson(Map<String, dynamic> json) => PuntoSerieDto(
        fecha: DateTime.parse(json['fecha'] as String),
        valor: (json['valor'] as num).toDouble(),
      );
}

class DistribucionDto {
  const DistribucionDto({required this.etiqueta, required this.cantidad, required this.monto});

  final String etiqueta;
  final int cantidad;
  final double monto;

  factory DistribucionDto.fromJson(Map<String, dynamic> json) => DistribucionDto(
        etiqueta: json['etiqueta'] as String,
        cantidad: json['cantidad'] as int,
        monto: (json['monto'] as num).toDouble(),
      );
}

class RankingItemDto {
  const RankingItemDto({required this.id, required this.nombre, required this.cantidadGuias, required this.monto});

  final String id;
  final String nombre;
  final int cantidadGuias;
  final double monto;

  factory RankingItemDto.fromJson(Map<String, dynamic> json) => RankingItemDto(
        id: json['id'] as String,
        nombre: json['nombre'] as String,
        cantidadGuias: json['cantidadGuias'] as int,
        monto: (json['monto'] as num).toDouble(),
      );
}

class ClienteRiesgoDto {
  const ClienteRiesgoDto({
    required this.clienteFinalId,
    required this.razonSocial,
    required this.saldoActual,
    required this.limiteCredito,
    required this.porcentajeUtilizado,
    required this.nivel,
  });

  final String clienteFinalId;
  final String razonSocial;
  final double saldoActual;
  final double limiteCredito;
  final double porcentajeUtilizado;
  final SemaforoNivel nivel;

  factory ClienteRiesgoDto.fromJson(Map<String, dynamic> json) => ClienteRiesgoDto(
        clienteFinalId: json['clienteFinalId'] as String,
        razonSocial: json['razonSocial'] as String,
        saldoActual: (json['saldoActual'] as num).toDouble(),
        limiteCredito: (json['limiteCredito'] as num).toDouble(),
        porcentajeUtilizado: (json['porcentajeUtilizado'] as num).toDouble(),
        nivel: semaforoNivelFromJson(json['nivel'] as String),
      );
}

class AlertaDto {
  const AlertaDto({required this.mensaje, required this.nivel});

  final String mensaje;
  final SemaforoNivel nivel;

  factory AlertaDto.fromJson(Map<String, dynamic> json) => AlertaDto(
        mensaje: json['mensaje'] as String,
        nivel: semaforoNivelFromJson(json['nivel'] as String),
      );
}

class DashboardAdministradorDto {
  const DashboardAdministradorDto({
    required this.rangoPeriodo,
    required this.ingresos,
    required this.margen,
    required this.guiasGeneradas,
    required this.tasaConversionCotizaciones,
    required this.ingresosPorDia,
    required this.guiasPorEstado,
    required this.guiasPorProveedor,
    required this.topVendedores,
    required this.comisionesPendientes,
    required this.comisionesAutorizadas,
    required this.comisionesPagadas,
    required this.facturacionEmitida,
    required this.facturacionPendiente,
    required this.clientesEnRiesgo,
    required this.alertas,
  });

  final RangoPeriodoDashboardDto rangoPeriodo;
  final KpiComparativoDto ingresos;
  final KpiComparativoDto margen;
  final KpiComparativoDto guiasGeneradas;
  final KpiComparativoDto tasaConversionCotizaciones;
  final List<PuntoSerieDto> ingresosPorDia;
  final List<DistribucionDto> guiasPorEstado;
  final List<DistribucionDto> guiasPorProveedor;
  final List<RankingItemDto> topVendedores;
  final double comisionesPendientes;
  final double comisionesAutorizadas;
  final double comisionesPagadas;
  final double facturacionEmitida;
  final double facturacionPendiente;
  final List<ClienteRiesgoDto> clientesEnRiesgo;
  final List<AlertaDto> alertas;

  factory DashboardAdministradorDto.fromJson(Map<String, dynamic> json) => DashboardAdministradorDto(
        rangoPeriodo: RangoPeriodoDashboardDto.fromJson(json['rangoPeriodo'] as Map<String, dynamic>),
        ingresos: KpiComparativoDto.fromJson(json['ingresos'] as Map<String, dynamic>),
        margen: KpiComparativoDto.fromJson(json['margen'] as Map<String, dynamic>),
        guiasGeneradas: KpiComparativoDto.fromJson(json['guiasGeneradas'] as Map<String, dynamic>),
        tasaConversionCotizaciones: KpiComparativoDto.fromJson(json['tasaConversionCotizaciones'] as Map<String, dynamic>),
        ingresosPorDia: (json['ingresosPorDia'] as List<dynamic>? ?? [])
            .map((e) => PuntoSerieDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        guiasPorEstado: (json['guiasPorEstado'] as List<dynamic>? ?? [])
            .map((e) => DistribucionDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        guiasPorProveedor: (json['guiasPorProveedor'] as List<dynamic>? ?? [])
            .map((e) => DistribucionDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        topVendedores: (json['topVendedores'] as List<dynamic>? ?? [])
            .map((e) => RankingItemDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        comisionesPendientes: (json['comisionesPendientes'] as num).toDouble(),
        comisionesAutorizadas: (json['comisionesAutorizadas'] as num).toDouble(),
        comisionesPagadas: (json['comisionesPagadas'] as num).toDouble(),
        facturacionEmitida: (json['facturacionEmitida'] as num).toDouble(),
        facturacionPendiente: (json['facturacionPendiente'] as num).toDouble(),
        clientesEnRiesgo: (json['clientesEnRiesgo'] as List<dynamic>? ?? [])
            .map((e) => ClienteRiesgoDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        alertas: (json['alertas'] as List<dynamic>? ?? [])
            .map((e) => AlertaDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class DashboardVendedorDto {
  const DashboardVendedorDto({
    required this.rangoPeriodo,
    required this.ingresos,
    required this.margen,
    required this.guiasGeneradas,
    required this.tasaConversionCotizaciones,
    required this.ingresosPorDia,
    required this.guiasPorEstado,
    required this.comisionesPendientes,
    required this.comisionesAutorizadas,
    required this.comisionesPagadas,
    required this.tamanoEquipo,
    required this.topAgentesEquipo,
    required this.clientesEnRiesgo,
    required this.alertas,
  });

  final RangoPeriodoDashboardDto rangoPeriodo;
  final KpiComparativoDto ingresos;
  final KpiComparativoDto margen;
  final KpiComparativoDto guiasGeneradas;
  final KpiComparativoDto tasaConversionCotizaciones;
  final List<PuntoSerieDto> ingresosPorDia;
  final List<DistribucionDto> guiasPorEstado;
  final double comisionesPendientes;
  final double comisionesAutorizadas;
  final double comisionesPagadas;
  final int tamanoEquipo;
  final List<RankingItemDto> topAgentesEquipo;
  final List<ClienteRiesgoDto> clientesEnRiesgo;
  final List<AlertaDto> alertas;

  factory DashboardVendedorDto.fromJson(Map<String, dynamic> json) => DashboardVendedorDto(
        rangoPeriodo: RangoPeriodoDashboardDto.fromJson(json['rangoPeriodo'] as Map<String, dynamic>),
        ingresos: KpiComparativoDto.fromJson(json['ingresos'] as Map<String, dynamic>),
        margen: KpiComparativoDto.fromJson(json['margen'] as Map<String, dynamic>),
        guiasGeneradas: KpiComparativoDto.fromJson(json['guiasGeneradas'] as Map<String, dynamic>),
        tasaConversionCotizaciones: KpiComparativoDto.fromJson(json['tasaConversionCotizaciones'] as Map<String, dynamic>),
        ingresosPorDia: (json['ingresosPorDia'] as List<dynamic>? ?? [])
            .map((e) => PuntoSerieDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        guiasPorEstado: (json['guiasPorEstado'] as List<dynamic>? ?? [])
            .map((e) => DistribucionDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        comisionesPendientes: (json['comisionesPendientes'] as num).toDouble(),
        comisionesAutorizadas: (json['comisionesAutorizadas'] as num).toDouble(),
        comisionesPagadas: (json['comisionesPagadas'] as num).toDouble(),
        tamanoEquipo: json['tamanoEquipo'] as int,
        topAgentesEquipo: (json['topAgentesEquipo'] as List<dynamic>? ?? [])
            .map((e) => RankingItemDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        clientesEnRiesgo: (json['clientesEnRiesgo'] as List<dynamic>? ?? [])
            .map((e) => ClienteRiesgoDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        alertas: (json['alertas'] as List<dynamic>? ?? [])
            .map((e) => AlertaDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class UltimaGuiaDto {
  const UltimaGuiaDto({
    required this.id,
    required this.numeroGuia,
    required this.origen,
    required this.destino,
    required this.precioVenta,
    required this.estado,
    required this.fechaGeneracion,
  });

  final String id;
  final String? numeroGuia;
  final String origen;
  final String destino;
  final double precioVenta;
  final String estado;
  final DateTime fechaGeneracion;

  factory UltimaGuiaDto.fromJson(Map<String, dynamic> json) => UltimaGuiaDto(
        id: json['id'] as String,
        numeroGuia: json['numeroGuia'] as String?,
        origen: json['origen'] as String,
        destino: json['destino'] as String,
        precioVenta: (json['precioVenta'] as num).toDouble(),
        estado: json['estado'] as String,
        fechaGeneracion: DateTime.parse(json['fechaGeneracion'] as String),
      );
}

class MiDashboardDto {
  const MiDashboardDto({
    required this.rangoPeriodo,
    required this.gastoTotal,
    required this.guiasGeneradas,
    required this.tieneCuentaPropia,
    required this.saldoActual,
    required this.limiteCredito,
    required this.porcentajeUtilizado,
    required this.semaforoCuenta,
    required this.gastoMensual6Meses,
    required this.guiasPorEstado,
    required this.alertas,
    required this.ultimasGuias,
  });

  final RangoPeriodoDashboardDto rangoPeriodo;
  final KpiComparativoDto gastoTotal;
  final KpiComparativoDto guiasGeneradas;
  final bool tieneCuentaPropia;
  final double saldoActual;
  final double? limiteCredito;
  final double? porcentajeUtilizado;
  final SemaforoNivel semaforoCuenta;
  final List<PuntoSerieDto> gastoMensual6Meses;
  final List<DistribucionDto> guiasPorEstado;
  final List<AlertaDto> alertas;
  final List<UltimaGuiaDto> ultimasGuias;

  factory MiDashboardDto.fromJson(Map<String, dynamic> json) => MiDashboardDto(
        rangoPeriodo: RangoPeriodoDashboardDto.fromJson(json['rangoPeriodo'] as Map<String, dynamic>),
        gastoTotal: KpiComparativoDto.fromJson(json['gastoTotal'] as Map<String, dynamic>),
        guiasGeneradas: KpiComparativoDto.fromJson(json['guiasGeneradas'] as Map<String, dynamic>),
        tieneCuentaPropia: json['tieneCuentaPropia'] as bool,
        saldoActual: (json['saldoActual'] as num).toDouble(),
        limiteCredito: (json['limiteCredito'] as num?)?.toDouble(),
        porcentajeUtilizado: (json['porcentajeUtilizado'] as num?)?.toDouble(),
        semaforoCuenta: semaforoNivelFromJson(json['semaforoCuenta'] as String),
        gastoMensual6Meses: (json['gastoMensual6Meses'] as List<dynamic>? ?? [])
            .map((e) => PuntoSerieDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        guiasPorEstado: (json['guiasPorEstado'] as List<dynamic>? ?? [])
            .map((e) => DistribucionDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        alertas: (json['alertas'] as List<dynamic>? ?? [])
            .map((e) => AlertaDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        ultimasGuias: (json['ultimasGuias'] as List<dynamic>? ?? [])
            .map((e) => UltimaGuiaDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

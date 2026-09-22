/// Agrupación del reporte administrativo de periodo — ver
/// GenerarReportePeriodoQuery/AgrupacionReporte en el backend. Los valores
/// del JSON son los nombres del enum de C# (ver el JsonStringEnumConverter
/// global de la Api, mismo criterio que EstadoGuia/EstadoFactura/TipoFactura).
enum AgrupacionReporte { general, vendedor, cliente, proveedor }

extension AgrupacionReporteJson on AgrupacionReporte {
  String toJson() => switch (this) {
        AgrupacionReporte.general => 'General',
        AgrupacionReporte.vendedor => 'Vendedor',
        AgrupacionReporte.cliente => 'Cliente',
        AgrupacionReporte.proveedor => 'Proveedor',
      };

  String get etiqueta => switch (this) {
        AgrupacionReporte.general => 'Resumen general',
        AgrupacionReporte.vendedor => 'Por vendedor',
        AgrupacionReporte.cliente => 'Por cliente',
        AgrupacionReporte.proveedor => 'Por proveedor de paquetería',
      };

  /// Encabezado de la primera columna de la tabla — el nombre de qué se agrupó.
  String get etiquetaColumna => switch (this) {
        AgrupacionReporte.general => 'Concepto',
        AgrupacionReporte.vendedor => 'Vendedor',
        AgrupacionReporte.cliente => 'Cliente',
        AgrupacionReporte.proveedor => 'Proveedor',
      };
}

AgrupacionReporte agrupacionReporteFromJson(String valor) => switch (valor) {
      'General' => AgrupacionReporte.general,
      'Vendedor' => AgrupacionReporte.vendedor,
      'Cliente' => AgrupacionReporte.cliente,
      'Proveedor' => AgrupacionReporte.proveedor,
      _ => throw ArgumentError('AgrupacionReporte desconocido: $valor'),
    };

/// Una fila del reporte: el total del periodo completo, o el resumen de un
/// solo vendedor/cliente/proveedor — ver ReporteFilaDto en el backend. Las
/// sumas monetarias solo cuentan guías NO canceladas (ver docstring de
/// GenerarReportePeriodoQuery); [cantidadCanceladas] es aparte para que no
/// desaparezcan sin explicación.
class ReporteFilaDto {
  const ReporteFilaDto({
    this.id,
    required this.nombre,
    required this.cantidadGuias,
    required this.cantidadCanceladas,
    required this.sumaPrecioVenta,
    required this.sumaCosto,
    required this.sumaMargen,
  });

  final String? id;
  final String nombre;
  final int cantidadGuias;
  final int cantidadCanceladas;
  final double sumaPrecioVenta;
  final double sumaCosto;
  final double sumaMargen;

  factory ReporteFilaDto.fromJson(Map<String, dynamic> json) => ReporteFilaDto(
        id: json['id'] as String?,
        nombre: (json['nombre'] ?? '').toString(),
        cantidadGuias: (json['cantidadGuias'] as num?)?.toInt() ?? 0,
        cantidadCanceladas: (json['cantidadCanceladas'] as num?)?.toInt() ?? 0,
        sumaPrecioVenta: (json['sumaPrecioVenta'] as num?)?.toDouble() ?? 0,
        sumaCosto: (json['sumaCosto'] as num?)?.toDouble() ?? 0,
        sumaMargen: (json['sumaMargen'] as num?)?.toDouble() ?? 0,
      );
}

class ReportePeriodoDto {
  const ReportePeriodoDto({
    required this.desde,
    required this.hasta,
    required this.agrupacion,
    required this.filas,
    required this.total,
  });

  final DateTime desde;
  final DateTime hasta;
  final AgrupacionReporte agrupacion;
  final List<ReporteFilaDto> filas;
  final ReporteFilaDto total;

  factory ReportePeriodoDto.fromJson(Map<String, dynamic> json) => ReportePeriodoDto(
        desde: DateTime.parse(json['desde'] as String),
        hasta: DateTime.parse(json['hasta'] as String),
        agrupacion: agrupacionReporteFromJson(json['agrupacion'] as String),
        filas: (json['filas'] as List<dynamic>? ?? [])
            .map((e) => ReporteFilaDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        total: ReporteFilaDto.fromJson(json['total'] as Map<String, dynamic>),
      );
}

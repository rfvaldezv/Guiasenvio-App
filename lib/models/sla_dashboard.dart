import 'dashboard.dart';

/// Modelos del dashboard de SLA (2026-10-03) — ver
/// ObtenerSlaDashboardQuery y DashboardsController en el backend.
///
/// Métrica principal: % de incidencias = (guías con al menos 1 ticket /
/// total de guías del periodo) × 100. Se cuenta por GUÍA, no por ticket.

class SlaDesgloseDto {
  const SlaDesgloseDto({
    required this.nombre,
    required this.totalGuias,
    required this.guiasConTicket,
    required this.porcentajeIncidencias,
    required this.estandar,
    required this.estatus,
  });

  final String nombre;
  final int totalGuias;
  final int guiasConTicket;
  final double porcentajeIncidencias;
  final double estandar;
  final SemaforoNivel estatus;

  factory SlaDesgloseDto.fromJson(Map<String, dynamic> json) => SlaDesgloseDto(
        nombre: json['nombre'] as String,
        totalGuias: json['totalGuias'] as int,
        guiasConTicket: json['guiasConTicket'] as int,
        porcentajeIncidencias: (json['porcentajeIncidencias'] as num).toDouble(),
        estandar: (json['estandar'] as num).toDouble(),
        estatus: semaforoNivelFromJson(json['estatus'] as String),
      );
}

class SlaDashboardDto {
  const SlaDashboardDto({
    required this.rangoPeriodo,
    required this.totalGuias,
    required this.guiasConTicket,
    required this.porcentajeIncidencias,
    required this.estandar,
    required this.umbralAmarillo,
    required this.estatus,
    required this.totalTickets,
    required this.ticketsAbiertos,
    required this.ticketsCriticosAbiertos,
    required this.tiempoPromPrimeraRespuestaHoras,
    required this.tiempoPromResolucionHoras,
    required this.porcentajeDentroSla,
    required this.desglosePorCategoria,
    required this.desglosePorPaqueteria,
    required this.desglosePorVendedor,
    required this.tendenciaDiaria,
    required this.maxHorasPrimeraRespuesta,
    required this.maxHorasResolucion,
  });

  final RangoPeriodoDashboardDto rangoPeriodo;
  final int totalGuias;
  final int guiasConTicket;
  final double porcentajeIncidencias;
  final double estandar;
  final double umbralAmarillo;
  final SemaforoNivel estatus;
  final int totalTickets;
  final int ticketsAbiertos;
  final int ticketsCriticosAbiertos;
  final double? tiempoPromPrimeraRespuestaHoras;
  final double? tiempoPromResolucionHoras;
  final double porcentajeDentroSla;
  final List<SlaDesgloseDto> desglosePorCategoria;
  final List<SlaDesgloseDto> desglosePorPaqueteria;
  final List<SlaDesgloseDto> desglosePorVendedor;
  final List<PuntoSerieDto> tendenciaDiaria;
  final int maxHorasPrimeraRespuesta;
  final int maxHorasResolucion;

  factory SlaDashboardDto.fromJson(Map<String, dynamic> json) => SlaDashboardDto(
        rangoPeriodo: RangoPeriodoDashboardDto.fromJson(json['rangoPeriodo'] as Map<String, dynamic>),
        totalGuias: json['totalGuias'] as int,
        guiasConTicket: json['guiasConTicket'] as int,
        porcentajeIncidencias: (json['porcentajeIncidencias'] as num).toDouble(),
        estandar: (json['estandar'] as num).toDouble(),
        umbralAmarillo: (json['umbralAmarillo'] as num).toDouble(),
        estatus: semaforoNivelFromJson(json['estatus'] as String),
        totalTickets: json['totalTickets'] as int,
        ticketsAbiertos: json['ticketsAbiertos'] as int,
        ticketsCriticosAbiertos: json['ticketsCriticosAbiertos'] as int,
        tiempoPromPrimeraRespuestaHoras: (json['tiempoPromPrimeraRespuestaHoras'] as num?)?.toDouble(),
        tiempoPromResolucionHoras: (json['tiempoPromResolucionHoras'] as num?)?.toDouble(),
        porcentajeDentroSla: (json['porcentajeDentroSla'] as num).toDouble(),
        desglosePorCategoria: (json['desglosePorCategoria'] as List<dynamic>? ?? [])
            .map((e) => SlaDesgloseDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        desglosePorPaqueteria: (json['desglosePorPaqueteria'] as List<dynamic>? ?? [])
            .map((e) => SlaDesgloseDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        desglosePorVendedor: (json['desglosePorVendedor'] as List<dynamic>? ?? [])
            .map((e) => SlaDesgloseDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        tendenciaDiaria: (json['tendenciaDiaria'] as List<dynamic>? ?? [])
            .map((e) => PuntoSerieDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        maxHorasPrimeraRespuesta: json['maxHorasPrimeraRespuesta'] as int,
        maxHorasResolucion: json['maxHorasResolucion'] as int,
      );
}

class SlaConfiguracionDto {
  const SlaConfiguracionDto({
    required this.maxPorcentajeIncidencias,
    required this.umbralAmarillo,
    required this.maxHorasPrimeraRespuesta,
    required this.maxHorasResolucion,
    required this.fechaActualizacion,
  });

  final double maxPorcentajeIncidencias;
  final double umbralAmarillo;
  final int maxHorasPrimeraRespuesta;
  final int maxHorasResolucion;
  final DateTime fechaActualizacion;

  factory SlaConfiguracionDto.fromJson(Map<String, dynamic> json) => SlaConfiguracionDto(
        maxPorcentajeIncidencias: (json['maxPorcentajeIncidencias'] as num).toDouble(),
        umbralAmarillo: (json['umbralAmarillo'] as num).toDouble(),
        maxHorasPrimeraRespuesta: json['maxHorasPrimeraRespuesta'] as int,
        maxHorasResolucion: json['maxHorasResolucion'] as int,
        fechaActualizacion: DateTime.parse(json['fechaActualizacion'] as String),
      );
}

import 'ticket_categoria.dart';
import 'ticket_comentario.dart';

/// Estatus de un ticket — espejo de TicketEstatus en el backend.
/// Transiciones válidas:
///   Abierto → EnProceso | Cancelado
///   EnProceso → EnEspera | Resuelto | Cancelado
///   EnEspera → EnProceso | Resuelto | Cancelado
///   Resuelto → Cerrado | EnProceso (reabrir) | Cancelado
enum TicketEstatus { abierto, enProceso, enEspera, resuelto, cerrado, cancelado }

TicketEstatus ticketEstatusFromJson(String valor) => switch (valor) {
      'Abierto' => TicketEstatus.abierto,
      'EnProceso' => TicketEstatus.enProceso,
      'EnEspera' => TicketEstatus.enEspera,
      'Resuelto' => TicketEstatus.resuelto,
      'Cerrado' => TicketEstatus.cerrado,
      'Cancelado' => TicketEstatus.cancelado,
      _ => throw ArgumentError('TicketEstatus desconocido: $valor'),
    };

extension TicketEstatusJson on TicketEstatus {
  String toJson() => switch (this) {
        TicketEstatus.abierto => 'Abierto',
        TicketEstatus.enProceso => 'EnProceso',
        TicketEstatus.enEspera => 'EnEspera',
        TicketEstatus.resuelto => 'Resuelto',
        TicketEstatus.cerrado => 'Cerrado',
        TicketEstatus.cancelado => 'Cancelado',
      };

  String get etiqueta => switch (this) {
        TicketEstatus.abierto => 'Abierto',
        TicketEstatus.enProceso => 'En proceso',
        TicketEstatus.enEspera => 'En espera',
        TicketEstatus.resuelto => 'Resuelto',
        TicketEstatus.cerrado => 'Cerrado',
        TicketEstatus.cancelado => 'Cancelado',
      };

  /// ¿Es un estado final (ya no se puede modificar)?
  bool get esFinal => this == TicketEstatus.cerrado || this == TicketEstatus.cancelado;
}

/// Ticket de soporte — espejo de TicketDto en el backend.
///
/// Los datos de categoría, guía y creador son snapshots tomados al momento
/// de crear el ticket. No reflejan el estado actual de esos objetos — si
/// después se renombra una categoría o cambia un nombre de usuario, el
/// ticket conserva lo que se reportó.
class TicketDto {
  const TicketDto({
    required this.id,
    required this.numeroTicket,
    // Categoría (snapshot)
    required this.categoriaId,
    required this.categoriaNombre,
    required this.categoriaSensibilidad,
    required this.categoriaSensibilidadEtiqueta,
    required this.categoriaSensibilidadColor,
    // Guía (snapshot)
    required this.guiaId,
    required this.guiaNumeroRastreo,
    required this.guiaPaqueteriaCodigo,
    required this.guiaPaqueteriaNombre,
    // Creador (snapshot)
    required this.creadoPorUsuarioId,
    required this.creadoPorNombre,
    required this.creadoPorRol,
    required this.creadoPorEmail,
    // Contenido
    required this.titulo,
    required this.descripcion,
    // Estatus y fechas
    required this.estatus,
    required this.estatusEtiqueta,
    required this.fechaCreacion,
    required this.fechaPrimeraRespuesta,
    required this.fechaResolucion,
    required this.fechaCierre,
    required this.fechaCancelacion,
    // Comentarios (solo en el detalle)
    required this.comentarios,
  });

  final String id;
  final String numeroTicket;

  // Categoría (snapshot)
  final String categoriaId;
  final String categoriaNombre;
  final SensibilidadTicket categoriaSensibilidad;
  final String categoriaSensibilidadEtiqueta;
  final String categoriaSensibilidadColor;

  // Guía (snapshot)
  final String guiaId;
  final String? guiaNumeroRastreo;
  final String? guiaPaqueteriaCodigo;
  final String? guiaPaqueteriaNombre;

  // Creador (snapshot)
  final String creadoPorUsuarioId;
  final String creadoPorNombre;
  final String creadoPorRol;
  final String creadoPorEmail;

  // Contenido
  final String titulo;
  final String descripcion;

  // Estatus y fechas
  final TicketEstatus estatus;
  final String estatusEtiqueta;
  final DateTime fechaCreacion;
  final DateTime? fechaPrimeraRespuesta;
  final DateTime? fechaResolucion;
  final DateTime? fechaCierre;
  final DateTime? fechaCancelacion;

  /// Solo viene poblado cuando se pide el detalle del ticket.
  final List<TicketComentarioDto>? comentarios;

  factory TicketDto.fromJson(Map<String, dynamic> json) => TicketDto(
        id: json['id'] as String,
        numeroTicket: json['numeroTicket'] as String,
        categoriaId: json['categoriaId'] as String,
        categoriaNombre: json['categoriaNombre'] as String,
        categoriaSensibilidad: sensibilidadTicketFromJson(json['categoriaSensibilidad'] as String),
        categoriaSensibilidadEtiqueta: json['categoriaSensibilidadEtiqueta'] as String,
        categoriaSensibilidadColor: json['categoriaSensibilidadColor'] as String,
        guiaId: json['guiaId'] as String,
        guiaNumeroRastreo: json['guiaNumeroRastreo'] as String?,
        guiaPaqueteriaCodigo: json['guiaPaqueteriaCodigo'] as String?,
        guiaPaqueteriaNombre: json['guiaPaqueteriaNombre'] as String?,
        creadoPorUsuarioId: json['creadoPorUsuarioId'] as String,
        creadoPorNombre: json['creadoPorNombre'] as String,
        creadoPorRol: json['creadoPorRol'] as String,
        creadoPorEmail: json['creadoPorEmail'] as String,
        titulo: json['titulo'] as String,
        descripcion: json['descripcion'] as String,
        estatus: ticketEstatusFromJson(json['estatus'] as String),
        estatusEtiqueta: json['estatusEtiqueta'] as String,
        fechaCreacion: DateTime.parse(json['fechaCreacion'] as String),
        fechaPrimeraRespuesta: json['fechaPrimeraRespuesta'] == null
            ? null
            : DateTime.parse(json['fechaPrimeraRespuesta'] as String),
        fechaResolucion: json['fechaResolucion'] == null
            ? null
            : DateTime.parse(json['fechaResolucion'] as String),
        fechaCierre: json['fechaCierre'] == null
            ? null
            : DateTime.parse(json['fechaCierre'] as String),
        fechaCancelacion: json['fechaCancelacion'] == null
            ? null
            : DateTime.parse(json['fechaCancelacion'] as String),
        comentarios: (json['comentarios'] as List<dynamic>?)
            ?.map((e) => TicketComentarioDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

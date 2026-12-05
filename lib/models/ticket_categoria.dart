/// Sensibilidad (urgencia) de una categoría de ticket — espejo de
/// SensibilidadTicket en el backend. Se hereda al ticket al crear (la
/// categoría define la urgencia, no el usuario que reporta).
enum SensibilidadTicket { baja, media, alta, critica }

SensibilidadTicket sensibilidadTicketFromJson(String valor) => switch (valor) {
      'Baja' => SensibilidadTicket.baja,
      'Media' => SensibilidadTicket.media,
      'Alta' => SensibilidadTicket.alta,
      'Critica' => SensibilidadTicket.critica,
      _ => throw ArgumentError('SensibilidadTicket desconocida: $valor'),
    };

extension SensibilidadTicketJson on SensibilidadTicket {
  String toJson() => switch (this) {
        SensibilidadTicket.baja => 'Baja',
        SensibilidadTicket.media => 'Media',
        SensibilidadTicket.alta => 'Alta',
        SensibilidadTicket.critica => 'Critica',
      };

  String get etiqueta => switch (this) {
        SensibilidadTicket.baja => 'Baja',
        SensibilidadTicket.media => 'Media',
        SensibilidadTicket.alta => 'Alta',
        SensibilidadTicket.critica => 'Crítica',
      };
}

/// Categoría de ticket — espejo de TicketCategoriaDto en el backend.
/// El backend ya envía la etiqueta y el color calculados, así que el
/// frontend no tiene que replicar esa lógica — se usan directamente.
class TicketCategoriaDto {
  const TicketCategoriaDto({
    required this.id,
    required this.nombre,
    required this.descripcion,
    required this.sensibilidad,
    required this.sensibilidadEtiqueta,
    required this.sensibilidadColor,
    required this.activa,
    required this.orden,
  });

  final String id;
  final String nombre;
  final String? descripcion;
  final SensibilidadTicket sensibilidad;

  /// Etiqueta legible enviada por el backend (ej. "Crítica").
  final String sensibilidadEtiqueta;

  /// Color en formato hex (ej. "#F44336") enviado por el backend.
  final String sensibilidadColor;

  final bool activa;
  final int orden;

  factory TicketCategoriaDto.fromJson(Map<String, dynamic> json) => TicketCategoriaDto(
        id: json['id'] as String,
        nombre: json['nombre'] as String,
        descripcion: json['descripcion'] as String?,
        sensibilidad: sensibilidadTicketFromJson(json['sensibilidad'] as String),
        sensibilidadEtiqueta: json['sensibilidadEtiqueta'] as String,
        sensibilidadColor: json['sensibilidadColor'] as String,
        activa: json['activa'] as bool,
        orden: json['orden'] as int,
      );
}

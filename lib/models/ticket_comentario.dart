/// Comentario dentro de la bitácora de un ticket — espejo de
/// TicketComentarioDto en el backend. Los comentarios son inmutables (no
/// se pueden editar ni borrar). Un comentario interno (EsInterno=true) solo
/// lo ven Soporte y Administrador — el backend ya filtra según el usuario
/// que hace la consulta.
class TicketComentarioDto {
  const TicketComentarioDto({
    required this.id,
    required this.autorNombre,
    required this.autorRol,
    required this.esInterno,
    required this.mensaje,
    required this.fechaCreacion,
  });

  final String id;
  final String autorNombre;
  final String autorRol;
  final bool esInterno;
  final String mensaje;
  final DateTime fechaCreacion;

  factory TicketComentarioDto.fromJson(Map<String, dynamic> json) => TicketComentarioDto(
        id: json['id'] as String,
        autorNombre: json['autorNombre'] as String,
        autorRol: json['autorRol'] as String,
        esInterno: json['esInterno'] as bool,
        mensaje: json['mensaje'] as String,
        fechaCreacion: DateTime.parse(json['fechaCreacion'] as String),
      );
}

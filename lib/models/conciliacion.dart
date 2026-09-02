enum EstadoConciliacion { pendiente, enRevision, conciliada, conDiferencias }

EstadoConciliacion estadoConciliacionFromJson(String valor) => switch (valor) {
      'Pendiente' => EstadoConciliacion.pendiente,
      'EnRevision' => EstadoConciliacion.enRevision,
      'Conciliada' => EstadoConciliacion.conciliada,
      'ConDiferencias' => EstadoConciliacion.conDiferencias,
      _ => throw ArgumentError('EstadoConciliacion desconocido: $valor'),
    };

extension EstadoConciliacionJson on EstadoConciliacion {
  String toJson() => switch (this) {
        EstadoConciliacion.pendiente => 'Pendiente',
        EstadoConciliacion.enRevision => 'EnRevision',
        EstadoConciliacion.conciliada => 'Conciliada',
        EstadoConciliacion.conDiferencias => 'ConDiferencias',
      };

  String get etiqueta => switch (this) {
        EstadoConciliacion.pendiente => 'Pendiente',
        EstadoConciliacion.enRevision => 'En revisión',
        EstadoConciliacion.conciliada => 'Conciliada',
        EstadoConciliacion.conDiferencias => 'Con diferencias',
      };
}

class ConciliacionDetalleDto {
  const ConciliacionDetalleDto({
    required this.id,
    required this.guiaId,
    required this.numeroGuiaProveedor,
    required this.costoProveedor,
    required this.costoSistema,
    required this.diferencia,
    required this.observacion,
  });

  final String id;
  final String? guiaId;
  final String numeroGuiaProveedor;
  final double costoProveedor;
  final double? costoSistema;
  final double? diferencia;
  final String? observacion;

  factory ConciliacionDetalleDto.fromJson(Map<String, dynamic> json) => ConciliacionDetalleDto(
        id: json['id'] as String,
        guiaId: json['guiaId'] as String?,
        numeroGuiaProveedor: json['numeroGuiaProveedor'] as String,
        costoProveedor: (json['costoProveedor'] as num).toDouble(),
        costoSistema: (json['costoSistema'] as num?)?.toDouble(),
        diferencia: (json['diferencia'] as num?)?.toDouble(),
        observacion: json['observacion'] as String?,
      );
}

class ConciliacionDto {
  const ConciliacionDto({
    required this.id,
    required this.proveedorId,
    required this.cuentaId,
    required this.periodoInicio,
    required this.periodoFin,
    required this.estado,
    required this.fechaConciliacion,
    required this.observaciones,
    required this.detalles,
  });

  final String id;
  final String proveedorId;
  final String? cuentaId;
  final DateTime periodoInicio;
  final DateTime periodoFin;
  final EstadoConciliacion estado;
  final DateTime? fechaConciliacion;
  final String? observaciones;
  final List<ConciliacionDetalleDto> detalles;

  factory ConciliacionDto.fromJson(Map<String, dynamic> json) => ConciliacionDto(
        id: json['id'] as String,
        proveedorId: json['proveedorId'] as String,
        cuentaId: json['cuentaId'] as String?,
        periodoInicio: DateTime.parse(json['periodoInicio'] as String),
        periodoFin: DateTime.parse(json['periodoFin'] as String),
        estado: estadoConciliacionFromJson(json['estado'] as String),
        fechaConciliacion:
            json['fechaConciliacion'] == null ? null : DateTime.parse(json['fechaConciliacion'] as String),
        observaciones: json['observaciones'] as String?,
        detalles: (json['detalles'] as List<dynamic>? ?? [])
            .map((e) => ConciliacionDetalleDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

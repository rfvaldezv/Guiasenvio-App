enum EstadoCotizacion { pendiente, aceptada, rechazada, expirada }

EstadoCotizacion estadoCotizacionFromJson(String valor) => switch (valor) {
      'Pendiente' => EstadoCotizacion.pendiente,
      'Aceptada' => EstadoCotizacion.aceptada,
      'Rechazada' => EstadoCotizacion.rechazada,
      'Expirada' => EstadoCotizacion.expirada,
      _ => throw ArgumentError('EstadoCotizacion desconocido: $valor'),
    };

extension EstadoCotizacionJson on EstadoCotizacion {
  String toJson() => switch (this) {
        EstadoCotizacion.pendiente => 'Pendiente',
        EstadoCotizacion.aceptada => 'Aceptada',
        EstadoCotizacion.rechazada => 'Rechazada',
        EstadoCotizacion.expirada => 'Expirada',
      };

  String get etiqueta => switch (this) {
        EstadoCotizacion.pendiente => 'Pendiente',
        EstadoCotizacion.aceptada => 'Aceptada',
        EstadoCotizacion.rechazada => 'Rechazada',
        EstadoCotizacion.expirada => 'Expirada',
      };
}

class CotizacionDto {
  const CotizacionDto({
    required this.id,
    this.clienteFinalId,
    required this.vendedorId,
    required this.proveedorId,
    required this.cuentaId,
    required this.tarifarioId,
    required this.origen,
    required this.destino,
    required this.pesoKg,
    required this.largoCm,
    required this.anchoCm,
    required this.altoCm,
    required this.precioCotizado,
    required this.costoEstimado,
    required this.estado,
    required this.fechaExpiracion,
    required this.fechaCreacion,
    this.paqueteriaSeleccionada,
    this.servicioSeleccionado,
    this.precioSugerido,
  });

  /// Solo si el vendedor capturó el precio a mano al aceptar: el precio que
  /// sugería el sistema (precioCotizado queda con el capturado, siempre >=).
  final double? precioSugerido;

  final String id;
  final String? clienteFinalId;
  final String vendedorId;
  final String proveedorId;
  final String cuentaId;
  final String? tarifarioId;
  final String origen;
  final String destino;
  final double pesoKg;
  final double largoCm;
  final double anchoCm;
  final double altoCm;
  final double precioCotizado;
  final double? costoEstimado;
  final EstadoCotizacion estado;
  final DateTime fechaExpiracion;

  /// Cuándo se generó (cotizó) por primera vez — no cuándo se aceptó. Se usa
  /// en el panel de Soporte para saber hace cuánto quedó pendiente una
  /// cotización aceptada sin guía.
  final DateTime fechaCreacion;

  /// Para un agregador multi-paquetería (Manuable): la paquetería puntual
  /// que el cliente eligió al cotizar — ver
  /// OpcionCotizacionDto.paqueteriaReal. Null para proveedores de una sola
  /// paquetería y para cotizaciones creadas antes de este cambio.
  final String? paqueteriaSeleccionada;

  /// Junto con [paqueteriaSeleccionada]: el nivel de servicio puntual que el
  /// cliente eligió dentro de esa paquetería. Null si el proveedor no
  /// distingue nivel de servicio.
  final String? servicioSeleccionado;

  factory CotizacionDto.fromJson(Map<String, dynamic> json) => CotizacionDto(
        id: json['id'] as String,
        clienteFinalId: json['clienteFinalId'] as String?,
        vendedorId: json['vendedorId'] as String,
        proveedorId: json['proveedorId'] as String,
        cuentaId: json['cuentaId'] as String,
        tarifarioId: json['tarifarioId'] as String?,
        origen: json['origen'] as String,
        destino: json['destino'] as String,
        pesoKg: (json['pesoKg'] as num).toDouble(),
        largoCm: (json['largoCm'] as num).toDouble(),
        anchoCm: (json['anchoCm'] as num).toDouble(),
        altoCm: (json['altoCm'] as num).toDouble(),
        precioCotizado: (json['precioCotizado'] as num).toDouble(),
        costoEstimado: (json['costoEstimado'] as num?)?.toDouble(),
        estado: estadoCotizacionFromJson(json['estado'] as String),
        fechaExpiracion: DateTime.parse(json['fechaExpiracion'] as String),
        // Los backends viejos (antes de este cambio) no lo mandan — usar
        // fechaExpiracion como respaldo es mejor que tronar por un campo
        // ausente.
        fechaCreacion: json['fechaCreacion'] == null
            ? DateTime.parse(json['fechaExpiracion'] as String)
            : DateTime.parse(json['fechaCreacion'] as String),
        paqueteriaSeleccionada: json['paqueteriaSeleccionada'] as String?,
        servicioSeleccionado: json['servicioSeleccionado'] as String?,
        precioSugerido: (json['precioSugerido'] as num?)?.toDouble(),
      );
}

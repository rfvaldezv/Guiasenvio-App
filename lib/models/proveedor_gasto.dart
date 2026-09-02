/// Catálogo de proveedores de gasto de la empresa (renta, insumos,
/// servicios, etc.) — el lado de cuentas por pagar de la operación. No
/// confundir con [ProveedorDto] (proveedor.dart): las paqueterías que
/// generan las guías son un catálogo completamente distinto — ver sección
/// 0/5 del modelo de datos para el porqué del renombre a "Proveedores de
/// gasto". Espejo de ProveedorGastoDto en el backend.
class ProveedorGastoDto {
  const ProveedorGastoDto({
    required this.id,
    required this.razonSocial,
    required this.rfc,
    required this.contacto,
    required this.telefono,
    required this.email,
    required this.activo,
  });

  final String id;
  final String razonSocial;
  final String? rfc;
  final String? contacto;
  final String? telefono;
  final String? email;
  final bool activo;

  factory ProveedorGastoDto.fromJson(Map<String, dynamic> json) => ProveedorGastoDto(
        id: json['id'] as String,
        razonSocial: json['razonSocial'] as String,
        rfc: json['rfc'] as String?,
        contacto: json['contacto'] as String?,
        telefono: json['telefono'] as String?,
        email: json['email'] as String?,
        activo: json['activo'] as bool,
      );
}

/// Estado del ciclo de vida de un soporte de gasto — mismo espíritu que
/// Conciliacion para el lado de paqueterías: auditar antes de pagar. Solo
/// se puede pasar a Aprobado/Rechazado desde Pendiente; solo se puede pagar
/// (Pagado) un soporte ya Aprobado; Rechazado es un estado final — ver
/// EstadoSoporteGasto en el backend.
enum EstadoSoporteGasto { pendiente, aprobado, rechazado, pagado }

EstadoSoporteGasto estadoSoporteGastoFromJson(String valor) => switch (valor) {
      'Pendiente' => EstadoSoporteGasto.pendiente,
      'Aprobado' => EstadoSoporteGasto.aprobado,
      'Rechazado' => EstadoSoporteGasto.rechazado,
      'Pagado' => EstadoSoporteGasto.pagado,
      _ => throw ArgumentError('EstadoSoporteGasto desconocido: $valor'),
    };

extension EstadoSoporteGastoJson on EstadoSoporteGasto {
  String toJson() => switch (this) {
        EstadoSoporteGasto.pendiente => 'Pendiente',
        EstadoSoporteGasto.aprobado => 'Aprobado',
        EstadoSoporteGasto.rechazado => 'Rechazado',
        EstadoSoporteGasto.pagado => 'Pagado',
      };

  String get etiqueta => switch (this) {
        EstadoSoporteGasto.pendiente => 'Pendiente',
        EstadoSoporteGasto.aprobado => 'Aprobado',
        EstadoSoporteGasto.rechazado => 'Rechazado',
        EstadoSoporteGasto.pagado => 'Pagado',
      };
}

/// Comprobante puntual de un gasto frente a un [ProveedorGastoDto] — se
/// audita (Aprobar/Rechazar) antes de poder pagarse. Espejo de
/// SoporteGastoDto en el backend.
class SoporteGastoDto {
  const SoporteGastoDto({
    required this.id,
    required this.proveedorGastoId,
    required this.concepto,
    required this.monto,
    required this.fechaEmision,
    required this.archivoUrl,
    required this.categoria,
    required this.estado,
    required this.auditadoPorUsuarioId,
    required this.fechaAuditoria,
    required this.comentarioAuditoria,
    required this.pagadoPorUsuarioId,
    required this.fechaPago,
    required this.referenciaPago,
  });

  final String id;
  final String proveedorGastoId;
  final String concepto;
  final double monto;
  final DateTime fechaEmision;

  /// Referencia al comprobante almacenado — nunca el archivo en sí. Puede
  /// venir como URL absoluta o como ruta relativa del servidor, según cómo
  /// esté configurado IComprobanteGastoStorageService en el backend.
  final String archivoUrl;

  /// Texto libre, no catálogo cerrado — ver docstring en el backend.
  final String categoria;
  final EstadoSoporteGasto estado;

  final String? auditadoPorUsuarioId;
  final DateTime? fechaAuditoria;
  final String? comentarioAuditoria;

  final String? pagadoPorUsuarioId;
  final DateTime? fechaPago;
  final String? referenciaPago;

  factory SoporteGastoDto.fromJson(Map<String, dynamic> json) => SoporteGastoDto(
        id: json['id'] as String,
        proveedorGastoId: json['proveedorGastoId'] as String,
        concepto: json['concepto'] as String,
        monto: (json['monto'] as num).toDouble(),
        fechaEmision: DateTime.parse(json['fechaEmision'] as String),
        archivoUrl: json['archivoUrl'] as String,
        categoria: json['categoria'] as String,
        estado: estadoSoporteGastoFromJson(json['estado'] as String),
        auditadoPorUsuarioId: json['auditadoPorUsuarioId'] as String?,
        fechaAuditoria: json['fechaAuditoria'] == null ? null : DateTime.parse(json['fechaAuditoria'] as String),
        comentarioAuditoria: json['comentarioAuditoria'] as String?,
        pagadoPorUsuarioId: json['pagadoPorUsuarioId'] as String?,
        fechaPago: json['fechaPago'] == null ? null : DateTime.parse(json['fechaPago'] as String),
        referenciaPago: json['referenciaPago'] as String?,
      );
}

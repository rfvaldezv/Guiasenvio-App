/// Modelo del catálogo de servicios de paquetería (2026-10-05) — ver
/// ServicioPaqueteriaDto en el backend.
///
/// Un "servicio" es una combinación puntual de carrier + nivel de servicio
/// que un proveedor ofrece. Para brokers/agregadores (Manuable, Ventromoda)
/// hay varios servicios por proveedor; para paqueterías directas (FedEx,
/// DHL) normalmente hay uno solo.
///
/// Ejemplos:
///   - Manuable → "Estafeta Estándar", "FedEx Ground", "DHL Express" (N servicios)
///   - Ventromoda → "Estafeta Estándar" (1 servicio)
///   - DHL → "DHL Express" (1 servicio)
library;

class ServicioPaqueteriaDto {
  const ServicioPaqueteriaDto({
    required this.id,
    required this.proveedorId,
    required this.codigo,
    required this.nombre,
    this.descripcion,
    this.carrierOriginal,
    this.servicioOriginal,
    required this.habilitado,
    required this.orden,
  });

  final String id;
  final String proveedorId;

  /// Código estable único por proveedor — formato
  /// "{PROVEEDOR}-{CARRIER}-{SERVICIO}". Ej: "MANUABLE-ESTAFETA-STANDARD".
  final String codigo;

  /// Nombre legible — ej. "Estafeta Estándar".
  final String nombre;

  final String? descripcion;

  /// Nombre crudo del carrier según el adapter — ej. "Estafeta".
  final String? carrierOriginal;

  /// Nombre crudo del servicio según el adapter — ej. "standard".
  final String? servicioOriginal;

  /// Si está habilitado por el Admin. Los deshabilitados NO se ofrecen en
  /// cotizaciones nuevas (pero las guías ya generadas siguen funcionando).
  final bool habilitado;

  /// Orden para mostrarlo en dropdowns.
  final int orden;

  factory ServicioPaqueteriaDto.fromJson(Map<String, dynamic> json) => ServicioPaqueteriaDto(
        id: json['id'] as String,
        proveedorId: json['proveedorId'] as String,
        codigo: json['codigo'] as String,
        nombre: json['nombre'] as String,
        descripcion: json['descripcion'] as String?,
        carrierOriginal: json['carrierOriginal'] as String?,
        servicioOriginal: json['servicioOriginal'] as String?,
        habilitado: json['habilitado'] as bool,
        orden: json['orden'] as int,
      );

  /// Etiqueta amigable para dropdowns, que incluye si está deshabilitado.
  String get etiquetaCompleta => habilitado ? nombre : '$nombre (deshabilitado)';
}

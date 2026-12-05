/// Una opción de cotización: precio que ofrece una cuenta/proveedor
/// concreto para el envío que se está armando.
///
/// IMPORTANTE (2026-10-06): `precio` viene NETO (sin IVA) — es el valor
/// que el backend persiste en Cotizacion.PrecioCotizado y Guia.PrecioVenta.
/// Para mostrar al vendedor SIEMPRE usar `precioConIva` (lo que el cliente
/// paga). Si `precioConIva` es null (backend viejo), cae de vuelta a
/// `precio`.
class OpcionCotizacionDto {
  const OpcionCotizacionDto({
    required this.proveedorId,
    required this.proveedorNombre,
    required this.proveedorCodigo,
    required this.cuentaId,
    required this.cuentaAlias,
    required this.precio,
    required this.costoEstimado,
    this.precioConIva,
    this.paqueteriaReal,
    this.soportaRecoleccion = false,
    this.servicio,
    this.tiempoEntrega,
    this.pesoFacturableKg,
    this.pesoVolumetricoKg,
    this.servicioPaqueteriaId,
    this.codigoServicio,
  });

  final String proveedorId;
  final String proveedorNombre;
  final String proveedorCodigo;
  final String cuentaId;
  final String cuentaAlias;

  /// Precio NETO (sin IVA) — es el valor que se persiste en el backend.
  /// NO usar para mostrar en la UI; usar [precioConIva].
  final double precio;

  final double? costoEstimado;

  /// Precio CON IVA — es lo que el vendedor ve ("total a pagar").
  /// Si viene null (backend viejo), la UI puede caer de vuelta a [precio].
  final double? precioConIva;

  final String? paqueteriaReal;
  final bool soportaRecoleccion;
  final String? servicio;
  final String? tiempoEntrega;
  final double? pesoFacturableKg;
  final double? pesoVolumetricoKg;
  final String? servicioPaqueteriaId;
  final String? codigoServicio;

  /// Precio que se debe mostrar al usuario. SIEMPRE con IVA si el backend
  /// lo mandó; si no, cae de vuelta al precio neto (compatibilidad con
  /// backends viejos).
  double get precioParaMostrar => precioConIva ?? precio;

  factory OpcionCotizacionDto.fromJson(Map<String, dynamic> json) => OpcionCotizacionDto(
        proveedorId: json['proveedorId'] as String,
        proveedorNombre: json['proveedorNombre'] as String,
        proveedorCodigo: json['proveedorCodigo'] as String? ?? '',
        cuentaId: json['cuentaId'] as String,
        cuentaAlias: json['cuentaAlias'] as String,
        precio: (json['precio'] as num).toDouble(),
        costoEstimado: (json['costoEstimado'] as num?)?.toDouble(),
        precioConIva: (json['precioConIva'] as num?)?.toDouble(),
        paqueteriaReal: json['paqueteriaReal'] as String?,
        soportaRecoleccion: json['soportaRecoleccion'] as bool? ?? false,
        servicio: json['servicio'] as String?,
        tiempoEntrega: json['tiempoEntrega'] as String?,
        pesoFacturableKg: (json['pesoFacturableKg'] as num?)?.toDouble(),
        pesoVolumetricoKg: (json['pesoVolumetricoKg'] as num?)?.toDouble(),
        servicioPaqueteriaId: json['servicioPaqueteriaId'] as String?,
        codigoServicio: json['codigoServicio'] as String?,
      );
}

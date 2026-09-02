/// Una opción de cotización: precio que ofrece una cuenta/proveedor
/// concreto para el envío que se está armando. Se obtienen varias a la vez
/// (una por cada cuenta activa que logró responder) para que el vendedor
/// elija la que más le convenga — no necesariamente la más barata.
class OpcionCotizacionDto {
  const OpcionCotizacionDto({
    required this.proveedorId,
    required this.proveedorNombre,
    required this.proveedorCodigo,
    required this.cuentaId,
    required this.cuentaAlias,
    required this.precio,
    required this.costoEstimado,
    this.paqueteriaReal,
  });

  final String proveedorId;
  final String proveedorNombre;

  /// Código interno del proveedor (p. ej. "VENTROMODA", "MANUABLE", "FEDEX",
  /// "DHL") — a diferencia de proveedorNombre (texto libre editable por el
  /// admin), este código es estable y sirve para elegir un ícono/color
  /// consistente por paquetería en la lista de opciones.
  final String proveedorCodigo;
  final String cuentaId;
  final String cuentaAlias;
  final double precio;
  final double? costoEstimado;

  /// Paquetería real que atendería el envío (p. ej. "Estafeta", "FedEx"),
  /// cuando el backend pudo determinarla — null para proveedores sin
  /// paquetería real detrás (el servidor de prueba/Stub). proveedorNombre es
  /// el proveedor intermediario (Manuable/Ventromoda) y nunca debe mostrarse
  /// tal cual en la UI: cuando paqueteriaReal viene, se usa en su lugar.
  final String? paqueteriaReal;

  factory OpcionCotizacionDto.fromJson(Map<String, dynamic> json) => OpcionCotizacionDto(
        proveedorId: json['proveedorId'] as String,
        proveedorNombre: json['proveedorNombre'] as String,
        proveedorCodigo: json['proveedorCodigo'] as String? ?? '',
        cuentaId: json['cuentaId'] as String,
        cuentaAlias: json['cuentaAlias'] as String,
        precio: (json['precio'] as num).toDouble(),
        costoEstimado: (json['costoEstimado'] as num?)?.toDouble(),
        paqueteriaReal: json['paqueteriaReal'] as String?,
      );
}

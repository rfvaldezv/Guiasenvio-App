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
    this.soportaRecoleccion = false,
    this.servicio,
    this.tiempoEntrega,
    this.pesoFacturableKg,
    this.pesoVolumetricoKg,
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

  /// Si el proveedor de esta opción tiene prendida la bandera de negocio
  /// "solicitar recolección a domicilio" (ver ProveedorDto.soportaRecoleccion
  /// / Proveedor.SoportaRecoleccion en el backend) — solo si esto es true la
  /// pantalla de captura de guía debe ofrecer el checkbox de recolección.
  final bool soportaRecoleccion;

  /// Nivel de servicio dentro de la paquetería (p. ej. "Terrestre", "Día
  /// siguiente"), cuando el backend pudo determinarlo — junto con
  /// [paqueteriaReal] y [precio] es lo que distingue una tarjeta de otra
  /// cuando la misma paquetería ofrece más de un servicio (igual que se ve
  /// en el panel propio de Manuable). Null cuando el proveedor no distingue
  /// nivel de servicio.
  final String? servicio;

  /// Tiempo de entrega estimado tal cual lo regresa el proveedor (p. ej.
  /// "2-3 días hábiles") — puramente informativo para comparar al elegir.
  /// Null cuando el proveedor no lo expone.
  final String? tiempoEntrega;

  /// Peso por el que se cobra esta opción: el mayor entre el peso real y el
  /// volumétrico (largo × ancho × alto / factor del proveedor, 5000 por
  /// default), redondeado hacia arriba al kilo — ver PesoFacturable en el
  /// backend.
  final double? pesoFacturableKg;

  /// Peso volumétrico sin redondear, con el factor de este proveedor.
  final double? pesoVolumetricoKg;

  factory OpcionCotizacionDto.fromJson(Map<String, dynamic> json) => OpcionCotizacionDto(
        proveedorId: json['proveedorId'] as String,
        proveedorNombre: json['proveedorNombre'] as String,
        proveedorCodigo: json['proveedorCodigo'] as String? ?? '',
        cuentaId: json['cuentaId'] as String,
        cuentaAlias: json['cuentaAlias'] as String,
        precio: (json['precio'] as num).toDouble(),
        costoEstimado: (json['costoEstimado'] as num?)?.toDouble(),
        paqueteriaReal: json['paqueteriaReal'] as String?,
        soportaRecoleccion: json['soportaRecoleccion'] as bool? ?? false,
        servicio: json['servicio'] as String?,
        tiempoEntrega: json['tiempoEntrega'] as String?,
        pesoFacturableKg: (json['pesoFacturableKg'] as num?)?.toDouble(),
        pesoVolumetricoKg: (json['pesoVolumetricoKg'] as num?)?.toDouble(),
      );
}

enum TipoIntegracionProveedor { apiDirecta, intermediario }

TipoIntegracionProveedor tipoIntegracionProveedorFromJson(String valor) => switch (valor) {
      'ApiDirecta' => TipoIntegracionProveedor.apiDirecta,
      'Intermediario' => TipoIntegracionProveedor.intermediario,
      _ => throw ArgumentError('TipoIntegracionProveedor desconocido: $valor'),
    };

extension TipoIntegracionProveedorJson on TipoIntegracionProveedor {
  String toJson() => switch (this) {
        TipoIntegracionProveedor.apiDirecta => 'ApiDirecta',
        TipoIntegracionProveedor.intermediario => 'Intermediario',
      };

  String get etiqueta => switch (this) {
        TipoIntegracionProveedor.apiDirecta => 'API directa',
        TipoIntegracionProveedor.intermediario => 'Intermediario',
      };
}

class CuentaDto {
  const CuentaDto({
    required this.id,
    required this.alias,
    required this.numeroCuenta,
    required this.activa,
    required this.tieneCredenciales,
  });

  final String id;
  final String alias;
  final String numeroCuenta;
  final bool activa;

  /// Si la cuenta ya tiene credenciales de proveedor configuradas — nunca se
  /// regresan las credenciales mismas, solo esta bandera (ver CuentaDto en
  /// GuiasEnvio.Application).
  final bool tieneCredenciales;

  factory CuentaDto.fromJson(Map<String, dynamic> json) => CuentaDto(
        id: json['id'] as String,
        alias: json['alias'] as String,
        numeroCuenta: json['numeroCuenta'] as String,
        activa: json['activa'] as bool,
        tieneCredenciales: json['tieneCredenciales'] as bool,
      );
}

class ProveedorDto {
  const ProveedorDto({
    required this.id,
    required this.nombre,
    required this.codigo,
    required this.tipoIntegracion,
    required this.activo,
    required this.cuentas,
    this.soportaRecoleccion = false,
  });

  final String id;
  final String nombre;
  final String codigo;
  final TipoIntegracionProveedor tipoIntegracion;
  final bool activo;
  final List<CuentaDto> cuentas;

  /// Si este proveedor tiene prendida la bandera de negocio "solicitar
  /// recolección a domicilio" (ver Proveedor.SoportaRecoleccion en el
  /// backend) — el Administrador la prende a mano desde este panel.
  final bool soportaRecoleccion;

  factory ProveedorDto.fromJson(Map<String, dynamic> json) => ProveedorDto(
        id: json['id'] as String,
        nombre: json['nombre'] as String,
        codigo: json['codigo'] as String,
        tipoIntegracion: tipoIntegracionProveedorFromJson(json['tipoIntegracion'] as String),
        activo: json['activo'] as bool,
        cuentas: (json['cuentas'] as List<dynamic>? ?? [])
            .map((e) => CuentaDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        soportaRecoleccion: json['soportaRecoleccion'] as bool? ?? false,
      );
}

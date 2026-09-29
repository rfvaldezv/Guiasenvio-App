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

/// De dónde sale el costo al cotizar con una cuenta — ver Cuenta.ModoCosteo
/// en el backend.
enum ModoCosteo { api, matriz, matrizConVerificacion }

ModoCosteo modoCosteoFromJson(String? valor) => switch (valor) {
      'Matriz' => ModoCosteo.matriz,
      'MatrizConVerificacion' => ModoCosteo.matrizConVerificacion,
      _ => ModoCosteo.api,
    };

extension ModoCosteoJson on ModoCosteo {
  String toJson() => switch (this) {
        ModoCosteo.api => 'Api',
        ModoCosteo.matriz => 'Matriz',
        ModoCosteo.matrizConVerificacion => 'MatrizConVerificacion',
      };

  String get etiqueta => switch (this) {
        ModoCosteo.api => 'Costo por API',
        ModoCosteo.matriz => 'Costo por matriz',
        ModoCosteo.matrizConVerificacion => 'Matriz + verificación API',
      };

  String get descripcion => switch (this) {
        ModoCosteo.api => 'El proveedor regresa el costo en cada cotización.',
        ModoCosteo.matriz => 'El costo sale de la matriz vigente; no se consulta al proveedor para cotizar.',
        ModoCosteo.matrizConVerificacion =>
          'Cotiza con la matriz y además consulta al proveedor para avisar si su costo ya no coincide.',
      };
}

class CuentaDto {
  const CuentaDto({
    required this.id,
    required this.alias,
    required this.numeroCuenta,
    required this.activa,
    required this.tieneCredenciales,
    this.modoCosteo = ModoCosteo.api,
  });

  final String id;
  final String alias;
  final String numeroCuenta;
  final bool activa;

  /// Si la cuenta ya tiene credenciales de proveedor configuradas — nunca se
  /// regresan las credenciales mismas, solo esta bandera (ver CuentaDto en
  /// GuiasEnvio.Application).
  final bool tieneCredenciales;

  final ModoCosteo modoCosteo;

  factory CuentaDto.fromJson(Map<String, dynamic> json) => CuentaDto(
        id: json['id'] as String,
        alias: json['alias'] as String,
        numeroCuenta: json['numeroCuenta'] as String,
        activa: json['activa'] as bool,
        tieneCredenciales: json['tieneCredenciales'] as bool,
        modoCosteo: modoCosteoFromJson(json['modoCosteo'] as String?),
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
    this.factorVolumetrico = 5000,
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

  /// Divisor del peso volumétrico (largo × ancho × alto / factor = kg) —
  /// ver Proveedor.FactorVolumetrico en el backend. 5000 por default.
  final int factorVolumetrico;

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
        factorVolumetrico: (json['factorVolumetrico'] as num?)?.toInt() ?? 5000,
      );
}

// Refleja los DTOs expuestos por GuiasEnvio.Api. Mantener en sync con los
// records de GuiasEnvio.Application/*/*.Dto.cs (igual que hacía types.ts en
// el frontend React original).

enum RolUsuario { administrador, vendedor, mostrador, invitado, soporte, agente, administrativo }

/// Física o moral (empresa) — determina qué campos son obligatorios en el
/// formulario de alta de usuario (ver login_page.dart y mi_equipo_page.dart).
enum TipoPersona { fisica, moral }

TipoPersona tipoPersonaFromJson(String valor) => switch (valor) {
      'Fisica' => TipoPersona.fisica,
      'Moral' => TipoPersona.moral,
      _ => throw ArgumentError('TipoPersona desconocido: $valor'),
    };

extension TipoPersonaJson on TipoPersona {
  String toJson() => switch (this) {
        TipoPersona.fisica => 'Fisica',
        TipoPersona.moral => 'Moral',
      };

  String get etiqueta => switch (this) {
        TipoPersona.fisica => 'Persona física',
        TipoPersona.moral => 'Persona moral (empresa)',
      };
}

RolUsuario rolUsuarioFromJson(String valor) => switch (valor) {
      'Administrador' => RolUsuario.administrador,
      'Vendedor' => RolUsuario.vendedor,
      'Mostrador' => RolUsuario.mostrador,
      'Invitado' => RolUsuario.invitado,
      'Soporte' => RolUsuario.soporte,
      'Agente' => RolUsuario.agente,
      'Administrativo' => RolUsuario.administrativo,
      _ => throw ArgumentError('RolUsuario desconocido: $valor'),
    };

extension RolUsuarioJson on RolUsuario {
  String toJson() => switch (this) {
        RolUsuario.administrador => 'Administrador',
        RolUsuario.vendedor => 'Vendedor',
        RolUsuario.mostrador => 'Mostrador',
        RolUsuario.invitado => 'Invitado',
        RolUsuario.soporte => 'Soporte',
        RolUsuario.agente => 'Agente',
        RolUsuario.administrativo => 'Administrativo',
      };

  String get etiqueta => switch (this) {
        RolUsuario.administrador => 'Administrador',
        RolUsuario.vendedor => 'Vendedor',
        RolUsuario.mostrador => 'Mostrador',
        RolUsuario.invitado => 'Invitado',
        RolUsuario.soporte => 'Soporte',
        RolUsuario.agente => 'Agente',
        RolUsuario.administrativo => 'Administrativo',
      };
}

/// Permiso operativo ("cachucha") que puede tener un Usuario con
/// [RolUsuario.administrativo] — ver PermisoAdministrativo.cs en el backend.
/// La gestión de usuarios/roles/configuración de la app queda fuera de este
/// catálogo a propósito: es exclusiva de Administrador y nunca se delega, ni
/// combinando los tres permisos de aquí. En el negocio, "Control" es quien
/// tiene los tres, "Administración" es Ingresos, "Cobranza" es Cobranza —
/// esos nombres no son valores propios del enum, son combinaciones sobre
/// este mismo catálogo (ver alta_usuario_dialog.dart/permisos_administrativos_dialog.dart).
enum PermisoAdministrativo { proveedoresGasto, ingresos, cobranza }

PermisoAdministrativo permisoAdministrativoFromJson(String valor) => switch (valor) {
      'ProveedoresGasto' => PermisoAdministrativo.proveedoresGasto,
      'Ingresos' => PermisoAdministrativo.ingresos,
      'Cobranza' => PermisoAdministrativo.cobranza,
      _ => throw ArgumentError('PermisoAdministrativo desconocido: $valor'),
    };

extension PermisoAdministrativoJson on PermisoAdministrativo {
  String toJson() => switch (this) {
        PermisoAdministrativo.proveedoresGasto => 'ProveedoresGasto',
        PermisoAdministrativo.ingresos => 'Ingresos',
        PermisoAdministrativo.cobranza => 'Cobranza',
      };

  String get etiqueta => switch (this) {
        PermisoAdministrativo.proveedoresGasto => 'Proveedores de gasto',
        PermisoAdministrativo.ingresos => 'Ingresos',
        PermisoAdministrativo.cobranza => 'Cobranza',
      };

  String get descripcion => switch (this) {
        PermisoAdministrativo.proveedoresGasto =>
          'Auditar y pagar soportes de gasto de proveedores (renta, insumos, servicios).',
        PermisoAdministrativo.ingresos =>
          'Registrar ingresos que llegan por un medio distinto a la pasarela (transferencia, depósito, cheque, efectivo).',
        PermisoAdministrativo.cobranza => 'Ver saldos vencidos y registrar gestiones de cobro sobre clientes de crédito.',
      };
}

class UsuarioDto {
  const UsuarioDto({
    required this.id,
    required this.nombre,
    required this.email,
    required this.rol,
    required this.activo,
    required this.usuarioAgrupadorId,
    required this.tipoPersona,
    required this.rfc,
    required this.telefono,
    required this.esCorporativo,
    required this.emailConfirmado,
    required this.permisosAdministrativos,
  });

  final String id;

  /// Nombre completo (persona física) o razón social/empresa (persona moral).
  final String nombre;
  final String email;
  final RolUsuario rol;
  final bool activo;
  final String? usuarioAgrupadorId;

  /// Null solo para cuentas de sistema (Administrador semilla, Invitado
  /// compartido) que no pasaron por el formulario de alta.
  final TipoPersona? tipoPersona;
  final String? rfc;
  final String? telefono;

  /// Marca explícita de que este vendedor se gestiona como corporativo/pool
  /// (ver Usuario.EsCorporativo) — solo tiene sentido cuando [rol] es
  /// Vendedor. A diferencia de tener miembros asignados, esto le da su
  /// propia sección en "Vendedores" aunque todavía no tenga ninguno.
  final bool esCorporativo;

  /// false solo en una cuenta Mostrador recién auto-registrada desde el
  /// login que todavía no abre su enlace de activación (ver
  /// Usuario.EmailConfirmado) — cualquier otro rol/canal de alta siempre
  /// llega en true.
  final bool emailConfirmado;

  /// Cachuchas vigentes — solo tiene elementos cuando [rol] es
  /// [RolUsuario.administrativo]; siempre vacío para cualquier otro rol.
  final List<PermisoAdministrativo> permisosAdministrativos;

  factory UsuarioDto.fromJson(Map<String, dynamic> json) => UsuarioDto(
        id: json['id'] as String,
        nombre: json['nombre'] as String,
        email: json['email'] as String,
        rol: rolUsuarioFromJson(json['rol'] as String),
        activo: json['activo'] as bool,
        usuarioAgrupadorId: json['usuarioAgrupadorId'] as String?,
        tipoPersona:
            json['tipoPersona'] == null ? null : tipoPersonaFromJson(json['tipoPersona'] as String),
        rfc: json['rfc'] as String?,
        telefono: json['telefono'] as String?,
        esCorporativo: json['esCorporativo'] as bool? ?? false,
        emailConfirmado: json['emailConfirmado'] as bool? ?? true,
        permisosAdministrativos: (json['permisosAdministrativos'] as List<dynamic>?)
                ?.map((e) => permisoAdministrativoFromJson(e as String))
                .toList() ??
            const [],
      );
}

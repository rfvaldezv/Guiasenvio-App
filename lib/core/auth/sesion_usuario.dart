import '../../models/usuario.dart';

/// Datos mínimos de sesión que se persisten localmente tras el login
/// (equivalente a la interfaz SesionUsuario del AuthContext React original).
class SesionUsuario {
  const SesionUsuario({
    required this.usuarioId,
    required this.nombre,
    required this.email,
    required this.rol,
    this.usuarioAgrupadorId,
    this.permisosAdministrativos = const [],
    this.puedeRegistrarUsuarios = false,
    this.puedeGuiasMasivas = false,
  });

  final String usuarioId;
  final String nombre;
  final String email;
  final RolUsuario rol;

  /// Vendedor al que este usuario está ligado — null si no aplica (Vendedor
  /// independiente, Administrador, Mostrador, Invitado). Determina qué
  /// tarifario usa un Agente o un Vendedor de grupo al cotizar: el de SU
  /// agrupador, no el propio (ver `_usuarioAgrupadorIdParaTarifario` en
  /// cotizador_page.dart). Si un Administrador reasigna a este usuario a
  /// otro vendedor mientras la sesión sigue abierta, el cambio no se refleja
  /// hasta que vuelva a iniciar sesión — es un dato que solo viaja en el
  /// login, no se refresca en caliente.
  final String? usuarioAgrupadorId;

  /// Cachuchas vigentes — solo tiene elementos cuando [rol] es
  /// [RolUsuario.administrativo]. Igual que [usuarioAgrupadorId], solo viaja
  /// en el login: si un Administrador le cambia las cachuchas a este usuario
  /// mientras su sesión sigue abierta, no se refleja hasta que vuelva a
  /// iniciar sesión.
  final List<PermisoAdministrativo> permisosAdministrativos;

  /// Solo tiene sentido cuando [rol] es Vendedor — si puede dar de alta
  /// usuarios en "Mi equipo" (ver Usuario.PuedeRegistrarUsuarios). Igual que
  /// [usuarioAgrupadorId]/[permisosAdministrativos], solo viaja en el login:
  /// si un Administrador se lo cambia mientras la sesión sigue abierta, no
  /// se refleja hasta que vuelva a iniciar sesión.
  final bool puedeRegistrarUsuarios;

  /// Solo tiene sentido cuando [rol] es Vendedor o Agente — si puede usar
  /// la funcionalidad de "Guías masivas" (ver Usuario.PuedeGuiasMasivas).
  /// Igual que [puedeRegistrarUsuarios], solo viaja en el login: si un
  /// Administrador se lo cambia mientras la sesión sigue abierta, no se
  /// refleja hasta que vuelva a iniciar sesión.
  final bool puedeGuiasMasivas;

  bool get esAdministrador => rol == RolUsuario.administrador;
  
  /// Rol Mostrador: usuario auto-registrado desde el login, sin vendedor
  /// ligado — cotiza con el tarifario de mostrador del proveedor. Ya no se
  /// asigna a cuentas nuevas (ver [esAgente], su reemplazo); se conserva
  /// solo por cuentas ya existentes con este rol.
  bool get esMostrador => rol == RolUsuario.mostrador;

  /// Rol Agente: miembro del equipo de un Vendedor (o auto-registrado desde
  /// el login, dependiendo por default del vendedor mostrador) con acceso
  /// restringido — cotizar, sus propias guías, su cuenta corriente y
  /// facturar. Nunca elige cliente al aceptar una cotización: el Agente ES
  /// el cliente final (ver ClienteFinal.UsuarioId). Para efectos de precio
  /// hereda el tarifario de [usuarioAgrupadorId] (su vendedor real) — al
  /// principio eso es el vendedor mostrador reservado, así que en la
  /// práctica cotiza con el tarifario de mostrador hasta que un
  /// Administrador lo reasigne a un vendedor con su propia lista de
  /// precios (ver cotizador_page.dart).
  bool get esAgente => rol == RolUsuario.agente;

  /// Rol Invitado: entró con "Continuar como invitado" (cuenta compartida,
  /// sin credenciales propias) — cotiza con el tarifario predeterminado
  /// (el más costoso) y solo tiene acceso al Cotizador.
  bool get esInvitado => rol == RolUsuario.invitado;

  /// Rol Soporte: servicio a cliente — sin guías/cotizaciones propias, pero
  /// puede ver y actuar sobre las de cualquier vendedor (ver
  /// soporte_guias_page.dart). Confinado a esa sección, igual que Invitado
  /// lo está al Cotizador (ver app_router.dart).
  bool get esSoporte => rol == RolUsuario.soporte;

  /// Rol Administrativo: personal de back-office con permisos configurables
  /// (ver [permisosAdministrativos]) — sin Cotizador/guías propias ni acceso
  /// a la gestión de usuarios/roles/configuración de la app (eso nunca es
  /// delegable). Solo ve, en el Drawer, los módulos para los que tiene
  /// cachucha — ver [tienePermiso] y app_scaffold.dart.
  bool get esAdministrativo => rol == RolUsuario.administrativo;

  bool tienePermiso(PermisoAdministrativo permiso) =>
      esAdministrador || permisosAdministrativos.contains(permiso);
}

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/usuario.dart';

class RegistrarEnMiGrupoRequest {
  const RegistrarEnMiGrupoRequest({
    required this.nombre,
    required this.email,
    required this.password,
    required this.tipoPersona,
    required this.telefono,
    this.rfc,
  });

  /// Nombre completo (persona física) o razón social/empresa (persona moral).
  final String nombre;
  final String email;
  final String password;
  final TipoPersona tipoPersona;
  final String telefono;

  /// Obligatorio si [tipoPersona] es moral; opcional si es física.
  final String? rfc;

  Map<String, dynamic> toJson() => {
        'nombre': nombre,
        'email': email,
        'password': password,
        'tipoPersona': tipoPersona.toJson(),
        'telefono': telefono,
        if (rfc != null && rfc!.isNotEmpty) 'rfc': rfc,
      };
}

/// Alta libre de un Administrador: a diferencia de [RegistrarEnMiGrupoRequest]
/// (rol y agrupador fijos, decididos por el backend a partir del JWT), aquí
/// el Administrador elige el rol y, si es Vendedor, opcionalmente a qué
/// agrupador/corporativo queda ligado — ver UsuariosController.Registrar.
class RegistrarUsuarioRequest {
  const RegistrarUsuarioRequest({
    required this.nombre,
    required this.email,
    required this.password,
    required this.rol,
    required this.tipoPersona,
    required this.telefono,
    this.rfc,
    this.usuarioAgrupadorId,
    this.esCorporativo = false,
  });

  /// Nombre completo (persona física) o razón social/empresa (persona moral).
  final String nombre;
  final String email;
  final String password;
  final RolUsuario rol;
  final TipoPersona tipoPersona;
  final String telefono;

  /// Obligatorio si [tipoPersona] es moral; opcional si es física.
  final String? rfc;

  /// Solo tiene sentido cuando [rol] es Vendedor — el backend rechaza
  /// asignarlo a cualquier otro rol (ver Usuario.AsignarAgrupador).
  final String? usuarioAgrupadorId;

  /// Solo tiene sentido cuando [rol] es Vendedor — marca desde el alta que
  /// este vendedor es un corporativo/pool, aunque todavía no tenga ningún
  /// miembro (ver Usuario.EsCorporativo).
  final bool esCorporativo;

  Map<String, dynamic> toJson() => {
        'nombre': nombre,
        'email': email,
        'password': password,
        'rol': rol.toJson(),
        'tipoPersona': tipoPersona.toJson(),
        'telefono': telefono,
        if (rfc != null && rfc!.isNotEmpty) 'rfc': rfc,
        if (usuarioAgrupadorId != null) 'usuarioAgrupadorId': usuarioAgrupadorId,
        'esCorporativo': esCorporativo,
      };
}

class UsuariosService {
  UsuariosService(this._dio);
  final Dio _dio;

  /// Alta libre por un Administrador — cualquier rol, cualquier agrupador.
  Future<UsuarioDto> registrar(RegistrarUsuarioRequest request) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/usuarios', data: request.toJson());
      return UsuarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Un vendedor da de alta a otro usuario ligado directamente a sí mismo
  /// (mismo grupo/"corporativo"): el rol (Vendedor) y el agrupador (quien
  /// hace la llamada) los decide el backend a partir del JWT, no se mandan
  /// aquí — ver UsuariosController.RegistrarEnMiGrupo.
  Future<UsuarioDto> registrarEnMiGrupo(RegistrarEnMiGrupoRequest request) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/usuarios/mi-grupo', data: request.toJson());
      return UsuarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<UsuarioDto> obtener(String id) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>('/usuarios/$id');
      return UsuarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<List<UsuarioDto>> listarVendedores({String? usuarioAgrupadorId}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/usuarios/vendedores',
        queryParameters: {
          if (usuarioAgrupadorId != null) 'usuarioAgrupadorId': usuarioAgrupadorId,
        },
      );
      return respuesta.data!.map((e) => UsuarioDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Autoservicio "Mi equipo": los Agentes ligados a mí (el vendedor
  /// autenticado) — el id lo resuelve el backend a partir del JWT, no se
  /// manda aquí. A diferencia de [listarVendedores] (rol Vendedor, catálogo
  /// de Administrador), esto siempre trae Agentes — ver
  /// UsuariosController.ListarMiEquipo.
  Future<List<UsuarioDto>> listarMiEquipo() async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/usuarios/mi-equipo');
      return respuesta.data!.map((e) => UsuarioDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Catálogo general (Administrador, Vendedor, Mostrador — nunca Invitado)
  /// para la pantalla "Usuarios": admite buscar por nombre/email y filtrar
  /// por rol o por estado activo/inactivo (ver UsuariosController.ListarUsuarios).
  Future<List<UsuarioDto>> listarUsuarios({String? busqueda, RolUsuario? rol, bool? activo}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/usuarios',
        queryParameters: {
          if (busqueda != null && busqueda.isNotEmpty) 'busqueda': busqueda,
          if (rol != null) 'rol': rol.toJson(),
          if (activo != null) 'activo': activo,
        },
      );
      return respuesta.data!.map((e) => UsuarioDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Reasigna a qué corporativo/agrupador pertenece un vendedor.
  /// [usuarioAgrupadorId] en null lo quita (queda independiente).
  Future<void> asignarAgrupador({required String vendedorId, String? usuarioAgrupadorId}) async {
    try {
      await _dio.post<void>(
        '/usuarios/asignar-agrupador',
        data: {
          'vendedorId': vendedorId,
          'usuarioAgrupadorId': usuarioAgrupadorId,
        },
      );
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> desactivar(String usuarioId) async {
    try {
      await _dio.post<void>('/usuarios/$usuarioId/desactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> reactivar(String usuarioId) async {
    try {
      await _dio.post<void>('/usuarios/$usuarioId/reactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Edita los datos capturados en el alta — nunca rol, agrupador,
  /// contraseña ni activo/inactivo (ver UsuariosController.Actualizar).
  Future<UsuarioDto> actualizar(
    String usuarioId, {
    required String nombre,
    required String email,
    required TipoPersona? tipoPersona,
    required String? rfc,
    required String? telefono,
  }) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/usuarios/$usuarioId',
        data: {
          'nombre': nombre,
          'email': email,
          'tipoPersona': tipoPersona?.toJson(),
          'rfc': rfc,
          'telefono': telefono,
        },
      );
      return UsuarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Corrige el rol de un usuario ya existente — antes no había forma de
  /// arreglar un rol mal capturado al alta salvo desactivar y volver a dar
  /// de alta. El backend rechaza el cambio si dejaría la plataforma sin
  /// ningún Administrador activo, si el usuario es un vendedor que todavía
  /// pertenece a un grupo o tiene miembros a cargo, o si el rol nuevo/actual
  /// es Invitado (cuenta reservada del sistema) — ver UsuariosController.CambiarRol.
  Future<UsuarioDto> cambiarRol(String usuarioId, RolUsuario nuevoRol) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/usuarios/$usuarioId/cambiar-rol',
        data: {'nuevoRol': nuevoRol.toJson()},
      );
      return UsuarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Marca o quita la marca de corporativo/pool de un vendedor ya
  /// existente — complementa al checkbox del alta (ver
  /// UsuariosController.MarcarCorporativo).
  Future<void> marcarCorporativo(String usuarioId, bool esCorporativo) async {
    try {
      await _dio.post<void>('/usuarios/$usuarioId/marcar-corporativo', data: {'esCorporativo': esCorporativo});
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Respaldo de Administrador cuando el correo de activación nunca llegó
  /// (ver UsuariosController.ConfirmarEmailManualmente) — solo tiene efecto
  /// real en una cuenta Mostrador todavía sin confirmar.
  Future<void> confirmarEmailManualmente(String usuarioId) async {
    try {
      await _dio.post<void>('/usuarios/$usuarioId/confirmar-email-manualmente');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Autoservicio "Mi perfil": edita mis propios datos (nunca los de otro
  /// usuario — el id lo resuelve el backend a partir del JWT, no se manda
  /// aquí). A diferencia de [actualizar] (uso exclusivo de Administrador
  /// sobre cualquier usuario), este no incluye tipoPersona — ver
  /// UsuariosController.ActualizarMiPerfil.
  Future<UsuarioDto> actualizarMiPerfil({
    required String nombre,
    required String email,
    required String? rfc,
    required String? telefono,
  }) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/usuarios/mi-perfil',
        data: {
          'nombre': nombre,
          'email': email,
          'rfc': rfc,
          'telefono': telefono,
        },
      );
      return UsuarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Autoservicio "Mi perfil": cambia mi propia contraseña sabiendo la
  /// actual (distinto de "olvidé mi contraseña" — ver AuthService).
  Future<void> cambiarMiPassword({required String passwordActual, required String passwordNueva}) async {
    try {
      await _dio.post<void>(
        '/usuarios/mi-password',
        data: {'passwordActual': passwordActual, 'passwordNueva': passwordNueva},
      );
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Las cachuchas vigentes de un Usuario Administrativo — ver
  /// UsuariosController.ListarPermisosAdministrativos.
  Future<List<PermisoAdministrativo>> listarPermisosAdministrativos(String usuarioId) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/usuarios/$usuarioId/permisos-administrativos');
      return respuesta.data!.map((e) => permisoAdministrativoFromJson(e as String)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Da de alta una cachucha a un Usuario Administrativo — exclusivo de
  /// Administrador, igual que cambiarRol/asignarAgrupador. Idempotente: si
  /// ya la tenía, no truena (ver UsuariosController.AsignarPermisoAdministrativo).
  Future<void> asignarPermisoAdministrativo(String usuarioId, PermisoAdministrativo permiso) async {
    try {
      await _dio.post<void>(
        '/usuarios/$usuarioId/permisos-administrativos',
        data: {'permiso': permiso.toJson()},
      );
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Quita una cachucha a un Usuario Administrativo — idempotente: si no la
  /// tenía, no truena (ver UsuariosController.QuitarPermisoAdministrativo).
  Future<void> quitarPermisoAdministrativo(String usuarioId, PermisoAdministrativo permiso) async {
    try {
      await _dio.delete<void>('/usuarios/$usuarioId/permisos-administrativos/${permiso.toJson()}');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final usuariosServiceProvider = Provider<UsuariosService>((ref) => UsuariosService(ref.watch(dioClientProvider).dio));

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/cliente_final.dart';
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
    this.puedeRegistrarUsuarios = false,
    this.referidoPorVendedorId,
    this.tipoBonoReferido,
    this.montoBonoReferido,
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

  /// Solo tiene sentido cuando [rol] es Vendedor — habilita desde el alta
  /// que este vendedor pueda dar de alta usuarios en su equipo (ver
  /// Usuario.PuedeRegistrarUsuarios). Por decisión de negocio, el default es
  /// false: de inicio solo el equipo administrativo lo habilita.
  final bool puedeRegistrarUsuarios;

  /// Solo tiene sentido cuando [rol] es Vendedor — id del vendedor que lo
  /// recomendó. La recomendación nace en estado Pendiente; un Administrador
  /// la aprueba o rechaza aparte (ver ListarReferidosPendientes/AprobarReferido).
  final String? referidoPorVendedorId;

  /// Obligatorio si [referidoPorVendedorId] se manda — esquema del bono que
  /// cobrará el recomendador por cada guía que venda este vendedor.
  final TipoBonoReferido? tipoBonoReferido;

  /// Obligatorio si [referidoPorVendedorId] se manda — monto fijo o
  /// porcentaje (≤100 si [tipoBonoReferido] es Porcentaje) del bono.
  final double? montoBonoReferido;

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
        'puedeRegistrarUsuarios': puedeRegistrarUsuarios,
        if (referidoPorVendedorId != null) 'referidoPorVendedorId': referidoPorVendedorId,
        if (tipoBonoReferido != null) 'tipoBonoReferido': tipoBonoReferido!.toJson(),
        if (montoBonoReferido != null) 'montoBonoReferido': montoBonoReferido,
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
  /// por rol, estado activo/inactivo, origen del alta, rango de fecha de
  /// alta (ambos inclusivos por día), si está ligado a un vendedor y si el
  /// correo está confirmado (ver UsuariosController.ListarUsuarios).
  Future<List<UsuarioDto>> listarUsuarios({
    String? busqueda,
    RolUsuario? rol,
    bool? activo,
    OrigenAlta? origen,
    DateTime? fechaAltaDesde,
    DateTime? fechaAltaHasta,
    bool? vinculadoAVendedor,
    bool? emailConfirmado,
  }) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/usuarios',
        queryParameters: {
          if (busqueda != null && busqueda.isNotEmpty) 'busqueda': busqueda,
          if (rol != null) 'rol': rol.toJson(),
          if (activo != null) 'activo': activo,
          if (origen != null) 'origen': origen.toJson(),
          if (fechaAltaDesde != null) 'fechaAltaDesde': fechaAltaDesde.toIso8601String(),
          if (fechaAltaHasta != null) 'fechaAltaHasta': fechaAltaHasta.toIso8601String(),
          if (vinculadoAVendedor != null) 'vinculadoAVendedor': vinculadoAVendedor,
          if (emailConfirmado != null) 'emailConfirmado': emailConfirmado,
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

  /// Habilita o quita a un vendedor ya existente el permiso de dar de alta
  /// usuarios en su equipo — complementa al checkbox del alta (ver
  /// UsuariosController.EstablecerPuedeRegistrarUsuarios).
  Future<void> establecerPuedeRegistrarUsuarios(String usuarioId, bool puede) async {
    try {
      await _dio.post<void>('/usuarios/$usuarioId/puede-registrar-usuarios', data: {'puede': puede});
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Habilita o quita a un Vendedor/Agente ya existente el permiso de usar
  /// "Guías masivas" — complementa al checkbox del alta (ver
  /// UsuariosController.EstablecerPuedeGuiasMasivas). Exclusivo de Administrador.
  Future<void> establecerPuedeGuiasMasivas(String usuarioId, bool puede) async {
    try {
      await _dio.post<void>('/usuarios/$usuarioId/puede-guias-masivas', data: {'puede': puede});
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Fija (o quita, con null) el markup que este Vendedor aplica al revender
  /// a los vendedores que registre debajo de sí — ver
  /// Usuario.PorcentajeMarkupPropio en el backend. Exclusivo de
  /// Administrador (ver UsuariosController.EstablecerMarkupPropio).
  Future<void> establecerMarkupPropio(String usuarioId, double? porcentaje) async {
    try {
      await _dio.post<void>('/usuarios/$usuarioId/markup-propio', data: {'porcentaje': porcentaje});
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Fija (o quita, con null) la comisión que este Vendedor cobra sobre las
  /// ventas de toda su red hacia abajo — ver
  /// Usuario.PorcentajeComisionSobreEquipo en el backend. Exclusivo de
  /// Administrador (ver UsuariosController.EstablecerComisionSobreEquipo).
  Future<void> establecerComisionSobreEquipo(String usuarioId, double? porcentaje) async {
    try {
      await _dio.post<void>('/usuarios/$usuarioId/comision-sobre-equipo', data: {'porcentaje': porcentaje});
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Fija (o quita, con null) el segmento que se precaptura al abrir "Nuevo
  /// cliente" en el Cotizador para este vendedor — solo válido para un
  /// usuario con rol Vendedor (ver UsuariosController.EstablecerSegmentoPorDefecto
  /// y Usuario.EstablecerSegmentoPorDefecto en el backend).
  Future<void> establecerSegmentoPorDefecto(String usuarioId, Segmento? segmento) async {
    try {
      await _dio.post<void>(
        '/usuarios/$usuarioId/segmento-por-defecto',
        data: {'segmento': segmento},
      );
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

  /// Autoservicio "Mi perfil": elimino mi propia cuenta — requisito de
  /// Google Play para apps que permiten crear cuenta desde dentro de ella.
  /// Pide la contraseña vigente como comprobante de identidad. El backend
  /// puede rechazarla (409) con un mensaje claro si hay comisiones o saldo
  /// pendiente, si eres el único administrador activo, o si todavía tienes
  /// un equipo/grupo a tu cargo — ver UsuariosController.EliminarMiCuenta.
  /// No borra tus guías/facturas (se conservan por obligación fiscal, solo
  /// se desvinculan de tu nombre); el llamador debe cerrar la sesión local
  /// al recibir éxito, ya que el JWT sigue siendo válido hasta que expire.
  Future<void> eliminarMiCuenta({required String password}) async {
    try {
      await _dio.post<void>('/usuarios/mi-cuenta/eliminar', data: {'password': password});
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

  /// Vendedores con una recomendación todavía sin aprobar/rechazar — panel
  /// de Administrador (ver UsuariosController.ListarReferidosPendientes).
  Future<List<UsuarioDto>> listarReferidosPendientes() async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/usuarios/referidos-pendientes');
      return respuesta.data!.map((e) => UsuarioDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Aprueba la recomendación de un vendedor — a partir de aquí cada guía
  /// que venda genera el bono para quien lo recomendó.
  Future<UsuarioDto> aprobarReferido(String usuarioId) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/usuarios/$usuarioId/aprobar-referido');
      return UsuarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Rechaza la recomendación de un vendedor — nunca se generará bono para
  /// quien lo recomendó.
  Future<UsuarioDto> rechazarReferido(String usuarioId) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/usuarios/$usuarioId/rechazar-referido');
      return UsuarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Fija, corrige o quita (con [referidoPorVendedorId] null) quién
  /// recomendó a un vendedor y, por separado, si esa recomendación paga
  /// bono — [tipoBonoReferido]/[montoBonoReferido] son independientes de
  /// [referidoPorVendedorId]: puede haber referidor sin bono, pero nunca
  /// bono sin referidor. A diferencia de como nació esto (solo capturable
  /// al alta), ahora también se puede corregir después — cualquier bono
  /// nuevo o modificado vuelve a quedar pendiente de aprobación (ver
  /// UsuariosController.EstablecerReferido).
  Future<UsuarioDto> establecerReferido(
    String usuarioId, {
    required String? referidoPorVendedorId,
    TipoBonoReferido? tipoBonoReferido,
    double? montoBonoReferido,
  }) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/usuarios/$usuarioId/referido',
        data: {
          'referidoPorVendedorId': referidoPorVendedorId,
          'tipoBonoReferido': tipoBonoReferido?.toJson(),
          'montoBonoReferido': montoBonoReferido,
        },
      );
      return UsuarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final usuariosServiceProvider = Provider<UsuariosService>((ref) => UsuariosService(ref.watch(dioClientProvider).dio));

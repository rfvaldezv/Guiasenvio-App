import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/usuario.dart';

class LoginResponse {
  const LoginResponse({
    required this.token,
    required this.usuarioId,
    required this.nombre,
    required this.email,
    required this.rol,
    this.usuarioAgrupadorId,
    this.permisosAdministrativos = const [],
    this.puedeRegistrarUsuarios = false,
    this.puedeGuiasMasivas = false,
  });

  final String token;
  final String usuarioId;
  final String nombre;
  final String email;
  final String rol;

  /// Vendedor al que este usuario está ligado — null si no aplica. Ver
  /// SesionUsuario.usuarioAgrupadorId para el porqué.
  final String? usuarioAgrupadorId;

  /// Cachuchas vigentes — solo tiene elementos cuando [rol] es
  /// "Administrativo"; siempre vacío para cualquier otro rol (ver
  /// AuthController.LoginResponse en el backend).
  final List<PermisoAdministrativo> permisosAdministrativos;

  /// Solo tiene sentido cuando [rol] es "Vendedor" — si puede dar de alta
  /// usuarios en "Mi equipo" (ver SesionUsuario.puedeRegistrarUsuarios).
  final bool puedeRegistrarUsuarios;

  /// Solo tiene sentido cuando [rol] es "Vendedor" o "Agente" — si puede
  /// usar la funcionalidad de "Guías masivas" (ver
  /// SesionUsuario.puedeGuiasMasivas).
  final bool puedeGuiasMasivas;

  factory LoginResponse.fromJson(Map<String, dynamic> json) => LoginResponse(
        token: json['token'] as String,
        usuarioId: json['usuarioId'] as String,
        nombre: json['nombre'] as String,
        email: json['email'] as String,
        rol: json['rol'] as String,
        usuarioAgrupadorId: json['usuarioAgrupadorId'] as String?,
        permisosAdministrativos: (json['permisosAdministrativos'] as List<dynamic>?)
                ?.map((e) => permisoAdministrativoFromJson(e as String))
                .toList() ??
            const [],
        puedeRegistrarUsuarios: json['puedeRegistrarUsuarios'] as bool? ?? false,
        puedeGuiasMasivas: json['puedeGuiasMasivas'] as bool? ?? false,
      );
}

/// Respuesta de /auth/registrar, /auth/confirmar-email,
/// /auth/reenviar-confirmacion y /auth/restablecer-password — a diferencia
/// de [LoginResponse], no trae token: ninguna de estas acciones inicia
/// sesión, solo confirman qué se hizo con el correo.
class RegistroResponse {
  const RegistroResponse({required this.mensaje});

  final String mensaje;

  factory RegistroResponse.fromJson(Map<String, dynamic> json) => RegistroResponse(mensaje: json['mensaje'] as String);
}

class AuthService {
  AuthService(this._dio);
  final Dio _dio;

  Future<LoginResponse> login(String email, String password) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/auth/login',
        data: {'email': email, 'password': password},
      );
      return LoginResponse.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Auto-registro desde la propia pantalla de login: crea la cuenta con rol
  /// Agente (dependiente por default del vendedor mostrador reservado del
  /// sistema). A diferencia de [login], ya NO inicia sesión de una vez — la
  /// cuenta queda pendiente hasta que se confirma el correo con el código
  /// de 6 dígitos que se le envía (ver [confirmarEmail] y
  /// [reenviarConfirmacion] si no llega). [rfc] es obligatorio si
  /// [tipoPersona] es moral; opcional si es física.
  Future<RegistroResponse> registrar({
    required String nombre,
    required String email,
    required String password,
    required TipoPersona tipoPersona,
    required String telefono,
    String? rfc,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/auth/registrar',
        data: {
          'nombre': nombre,
          'email': email,
          'password': password,
          'tipoPersona': tipoPersona.toJson(),
          'telefono': telefono,
          if (rfc != null && rfc.isNotEmpty) 'rfc': rfc,
        },
      );
      return RegistroResponse.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Activa la cuenta a partir del código de 6 dígitos que el usuario
  /// captura en la app (ver AuthController.ConfirmarEmail). Falla si el
  /// código es incorrecto, ya expiró, o se agotaron los intentos — el
  /// backend responde con el mensaje correspondiente que se propaga como
  /// [ApiException].
  Future<RegistroResponse> confirmarEmail({
    required String email,
    required String codigo,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/auth/confirmar-email',
        data: {'email': email, 'codigo': codigo},
      );
      return RegistroResponse.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Reenvía el código de activación de una cuenta pendiente de confirmar.
  /// Deliberadamente anti-enumeración del lado del backend: la respuesta es
  /// siempre el mismo mensaje genérico, exista o no una cuenta con ese
  /// correo (ver AuthController.ReenviarConfirmacion). También respeta el
  /// rate limit de 1 minuto entre reenvíos sin avisar — el UI puede mostrar
  /// una cuenta regresiva al usuario para que no parezca que falla.
  Future<RegistroResponse> reenviarConfirmacion(String email) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/auth/reenviar-confirmacion', data: {'email': email});
      return RegistroResponse.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Primer paso de "olvidé mi contraseña": pide un código de 6 dígitos por
  /// correo. Deliberadamente anti-enumeración del lado del backend: la
  /// respuesta es siempre el mismo mensaje genérico, exista o no una cuenta
  /// con ese correo (ver AuthController.SolicitarRecuperacion).
  Future<RegistroResponse> solicitarRecuperacionPassword(String email) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/auth/solicitar-recuperacion', data: {'email': email});
      return RegistroResponse.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Segundo y último paso de "olvidé mi contraseña": envía el código
  /// recibido por correo junto con la contraseña nueva. Si el código es
  /// incorrecto o ya expiró, la Api regresa un error (ver
  /// RestablecerPasswordCommand) que se propaga como [ApiException].
  Future<RegistroResponse> restablecerPassword({
    required String email,
    required String codigo,
    required String nuevaPassword,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/auth/restablecer-password',
        data: {'email': email, 'codigo': codigo, 'nuevaPassword': nuevaPassword},
      );
      return RegistroResponse.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Botón "Continuar como invitado": sin credenciales, obtiene un JWT para
  /// la cuenta reservada Invitado (compartida por cualquiera que entre así).
  Future<LoginResponse> continuarComoInvitado() async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/auth/invitado');
      return LoginResponse.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final authServiceProvider = Provider<AuthService>((ref) => AuthService(ref.watch(dioClientProvider).dio));

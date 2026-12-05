import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../models/usuario.dart';
import '../../services/auth_service.dart';
import '../network/dio_client.dart';
import 'sesion_usuario.dart';

/// Controla el ciclo de vida de la sesión: login, logout, y restauración de
/// la sesión guardada al arrancar la app. go_router (ver app_router.dart)
/// observa este provider para decidir si redirigir a /login o a la app.
class AuthController extends AsyncNotifier<SesionUsuario?> {
  /// true una vez que se resolvió (una sola vez, al arrancar la app) si hay
  /// una sesión guardada o no. El router lo usa para saber cuándo ya puede
  /// dejar de mostrar /splash — a diferencia de `state.isLoading`, que
  /// también es true mientras `iniciarSesion` está en curso y NO debe sacar
  /// al usuario de la pantalla de login.
  bool sesionInicialCargada = false;

  @override
  FutureOr<SesionUsuario?> build() async {
    // Si cualquier llamada a la Api responde 401 (token vencido/inválido),
    // cerramos la sesión automáticamente y el router regresa a /login.
    ref.read(dioClientProvider).onUnauthorized = () {
      unawaited(cerrarSesion());
    };

    // CORRECCIÓN (2026-09-21): sesionInicialCargada se marca en un
    // try/finally — SIEMPRE, pase lo que pase con leerSesion() — porque el
    // router (ver app_router.dart) se queda en /splash mientras esta
    // bandera sea false. Antes solo se marcaba en el camino feliz: si
    // leerSesion() tronaba por cualquier motivo, el router se quedaba
    // pegado en /splash para siempre (el usuario ve el spinner girar sin
    // parar, sin ningún error visible), en vez de mandarlo a /login como
    // si no hubiera sesión guardada.
    //
    // DIAGNÓSTICO TEMPORAL — quitar los print() una vez confirmado qué
    // pasa; imprimen a la consola del navegador incluso en build --release.
    // ignore: avoid_print
    print('[AuthController] build(): leyendo sesión guardada...');
    try {
      final datos = await ref.read(secureStorageProvider).leerSesion();
      // ignore: avoid_print
      print('[AuthController] build(): leerSesion() OK — ${datos == null ? "sin sesión guardada" : "sesión encontrada"}');
      if (datos == null) return null;

      return SesionUsuario(
        usuarioId: datos['usuarioId']!,
        nombre: datos['nombre']!,
        email: datos['email']!,
        rol: rolUsuarioFromJson(datos['rol']!),
        usuarioAgrupadorId: datos['usuarioAgrupadorId'],
        permisosAdministrativos: _decodificarPermisos(datos['permisosAdministrativos']),
        puedeRegistrarUsuarios: datos['puedeRegistrarUsuarios'] != null,
        puedeGuiasMasivas: datos['puedeGuiasMasivas'] != null,
      );
    } catch (e, st) {
      // ignore: avoid_print
      print('[AuthController] build(): leerSesion() TRONÓ -> $e');
      // ignore: avoid_print
      print(st);
      rethrow;
    } finally {
      sesionInicialCargada = true;
    }
  }

  Future<void> iniciarSesion(String email, String password) async {
    await _resolverConLogin(() => ref.read(authServiceProvider).login(email, password));
  }

  /// Botón "Continuar como invitado": no requiere credenciales.
  Future<void> continuarComoInvitado() async {
    await _resolverConLogin(() => ref.read(authServiceProvider).continuarComoInvitado());
  }

  Future<void> _resolverConLogin(Future<LoginResponse> Function() obtenerRespuesta) async {
    state = const AsyncLoading();
    state = await AsyncValue.guard(() async {
      final respuesta = await obtenerRespuesta();
      await ref.read(secureStorageProvider).guardarSesion(
            token: respuesta.token,
            usuarioId: respuesta.usuarioId,
            nombre: respuesta.nombre,
            email: respuesta.email,
            rol: respuesta.rol,
            usuarioAgrupadorId: respuesta.usuarioAgrupadorId,
            permisosAdministrativos: respuesta.permisosAdministrativos.map((p) => p.toJson()).toList(),
            puedeRegistrarUsuarios: respuesta.puedeRegistrarUsuarios,
            puedeGuiasMasivas: respuesta.puedeGuiasMasivas,
          );
        return SesionUsuario(
        usuarioId: respuesta.usuarioId,
        nombre: respuesta.nombre,
        email: respuesta.email,
        rol: rolUsuarioFromJson(respuesta.rol),
        usuarioAgrupadorId: respuesta.usuarioAgrupadorId,
        permisosAdministrativos: respuesta.permisosAdministrativos,
        puedeRegistrarUsuarios: respuesta.puedeRegistrarUsuarios,
        puedeGuiasMasivas: respuesta.puedeGuiasMasivas,
      );
    });
  }

  Future<void> cerrarSesion() async {
    await ref.read(secureStorageProvider).limpiarSesion();
    state = const AsyncData(null);
  }

  /// Refleja en la sesión (memoria + almacenamiento persistido) un nombre
  /// nuevo guardado desde "Mi perfil" — para que el AppBar/Drawer lo
  /// muestren de inmediato sin pedir volver a iniciar sesión. El resto de
  /// los datos del perfil (email, teléfono, RFC) no se persisten aquí
  /// porque SesionUsuario no los guarda — la propia PerfilPage los vuelve a
  /// cargar del backend cada vez que se abre.
  Future<void> actualizarNombreSesion(String nombreNuevo) async {
    final actual = state.valueOrNull;
    if (actual == null) return;

    await ref.read(secureStorageProvider).actualizarNombre(nombreNuevo);
    state = AsyncData(SesionUsuario(
      usuarioId: actual.usuarioId,
      nombre: nombreNuevo,
      email: actual.email,
      rol: actual.rol,
      usuarioAgrupadorId: actual.usuarioAgrupadorId,
      permisosAdministrativos: actual.permisosAdministrativos,
      puedeRegistrarUsuarios: actual.puedeRegistrarUsuarios,
      puedeGuiasMasivas: actual.puedeGuiasMasivas,
    ));
  }
  
  static List<PermisoAdministrativo> _decodificarPermisos(String? crudo) {
    if (crudo == null || crudo.isEmpty) return const [];
    return crudo.split(',').map(permisoAdministrativoFromJson).toList();
  }
}

final authControllerProvider = AsyncNotifierProvider<AuthController, SesionUsuario?>(AuthController.new);

// ─── FIN DEL ARCHIVO ───

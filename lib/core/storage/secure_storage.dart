import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Envoltura sobre flutter_secure_storage (nativo/desktop) o SharedPreferences
/// (Flutter Web) para persistir el JWT y los datos mínimos de sesión entre
/// reinicios de la app (equivalente a los localStorage.setItem
/// ('guiasEnvio.token'/'guiasEnvio.sesion') del frontend React original).
///
/// CORRECCIÓN (2026-09-20): en Flutter Web, flutter_secure_storage cifra
/// usando el Web Crypto API del navegador (`window.crypto.subtle`), que el
/// propio navegador solo expone en un "contexto seguro" (HTTPS o localhost).
/// Servido por HTTP plano (como app-test.guiasenvio.com hoy, todavía sin
/// certificado), `crypto.subtle` viene `undefined` y cualquier lectura o
/// escritura truena con "Null check operator used on null value" apenas
/// arranca la app — antes incluso de que el usuario toque el login (ver
/// AuthController.build(), que llama a leerSesion() de entrada) — y otra
/// vez justo después de un login exitoso, al intentar guardarSesion(). Por
/// eso en Web usamos SharedPreferences (localStorage del navegador, sin
/// cifrar) en vez de bloquear las pruebas hasta tener HTTPS en staging.
///
/// IMPORTANTE: esto es aceptable para staging/pruebas, pero NO para
/// producción — ahí (app.guiasenvio.com) sí hay que servir con HTTPS antes
/// de lanzar, ya sea usando flutter_secure_storage también en Web (una vez
/// que haya contexto seguro, deja de tronar solo) o aceptando
/// conscientemente que el JWT viva sin cifrar en el navegador. No cambiar
/// esto de vuelta a FlutterSecureStorage puro para Web sin antes confirmar
/// que app.guiasenvio.com corre en HTTPS.
class SecureStorage {
  SecureStorage() : _storage = const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _claveToken = 'guiasEnvio.token';
  static const String _claveUsuarioId = 'guiasEnvio.usuarioId';
  static const String _claveNombre = 'guiasEnvio.nombre';
  static const String _claveEmail = 'guiasEnvio.email';
  static const String _claveRol = 'guiasEnvio.rol';

  /// Vendedor al que este usuario está ligado — null si no aplica (Vendedor
  /// independiente, Administrador, Mostrador, Invitado). Se persiste para
  /// que el Cotizador pueda pedir el tarifario correcto sin depender de una
  /// llamada extra al backend — ver `_usuarioAgrupadorIdParaTarifario` en
  /// cotizador_page.dart.
  static const String _claveUsuarioAgrupadorId = 'guiasEnvio.usuarioAgrupadorId';

  /// Cachuchas del usuario Administrativo, serializadas como valores de
  /// PermisoAdministrativo separados por coma (p. ej. "Ingresos,Cobranza")
  /// — nunca más de tres valores, así que una coma simple basta sin
  /// necesidad de JSON. Ausente (no una cadena vacía) cuando el usuario no
  /// es Administrativo o no tiene ninguna cachucha todavía.
  static const String _clavePermisosAdministrativos = 'guiasEnvio.permisosAdministrativos';

  /// Si el usuario (Vendedor) puede dar de alta usuarios en "Mi equipo" —
  /// ver SesionUsuario.puedeRegistrarUsuarios. Igual que
  /// [_clavePermisosAdministrativos], solo se escribe cuando es true; su
  /// ausencia se lee como false.
  static const String _clavePuedeRegistrarUsuarios = 'guiasEnvio.puedeRegistrarUsuarios';

  /// Si el usuario (Vendedor o Agente) puede usar "Guías masivas" — ver
  /// SesionUsuario.puedeGuiasMasivas. Igual que [_clavePuedeRegistrarUsuarios],
  /// solo se escribe cuando es true; su ausencia se lee como false.
  static const String _clavePuedeGuiasMasivas = 'guiasEnvio.puedeGuiasMasivas';

  /// Punto único donde se decide el backend según la plataforma — todo lo
  /// demás en esta clase pasa por [_escribir]/[_leer]/[_borrar] en vez de
  /// llamar a `_storage`/`SharedPreferences` directamente, para no repetir
  /// el `if (kIsWeb)` en cada método.
  Future<void> _escribir(String clave, String valor) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(clave, valor);
    } else {
      await _storage.write(key: clave, value: valor);
    }
  }

  Future<void> _borrar(String clave) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(clave);
    } else {
      await _storage.delete(key: clave);
    }
  }

  Future<String?> _leer(String clave) async {
    if (kIsWeb) {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(clave);
    }
    return _storage.read(key: clave);
  }

  Future<void> guardarSesion({
    required String token,
    required String usuarioId,
    required String nombre,
    required String email,
    required String rol,
    String? usuarioAgrupadorId,
    List<String> permisosAdministrativos = const [],
    bool puedeRegistrarUsuarios = false,
    bool puedeGuiasMasivas = false,
    }) async {
    // IMPORTANTE: se escriben una por una (no con Future.wait) porque en
    // desktop (Windows/Linux) flutter_secure_storage no tiene una ranura
    // verdaderamente independiente por clave — el backend hace, por cada
    // write(), un ciclo de leer-todo → modificar una clave → escribir-todo.
    // Si se disparan varios writes en paralelo, cada uno puede leer el
    // estado ANTES de que los otros hayan escrito el suyo, y el que termina
    // último "gana", pisando los demás — incluido, en la práctica, el propio
    // token recién generado, que quedaba sin persistir aunque el Future de
    // guardarSesion resolviera sin error. Eso producía 401 en toda request
    // inmediatamente después de un login exitoso (el header Authorization
    // nunca se adjuntaba porque leerToken() devolvía null). Escribiéndolas
    // en serie se elimina la condición de carrera (SharedPreferences en Web
    // no tiene este problema, pero mantenerlo en serie no cuesta nada).
    await _escribir(_claveToken, token);
    await _escribir(_claveUsuarioId, usuarioId);
    await _escribir(_claveNombre, nombre);
    await _escribir(_claveEmail, email);
    await _escribir(_claveRol, rol);
    // null borra la clave en vez de escribir un string vacío/"null" — para
    // que leerSesion() lo distinga limpio de "no tiene agrupador".
    if (usuarioAgrupadorId == null) {
      await _borrar(_claveUsuarioAgrupadorId);
    } else {
      await _escribir(_claveUsuarioAgrupadorId, usuarioAgrupadorId);
    }
    if (permisosAdministrativos.isEmpty) {
      await _borrar(_clavePermisosAdministrativos);
    } else {
      await _escribir(_clavePermisosAdministrativos, permisosAdministrativos.join(','));
    }
    if (puedeRegistrarUsuarios) {
      await _escribir(_clavePuedeRegistrarUsuarios, '1');
    } else {
      await _borrar(_clavePuedeRegistrarUsuarios);
    }
    if (puedeGuiasMasivas) {
      await _escribir(_clavePuedeGuiasMasivas, '1');
    } else {
      await _borrar(_clavePuedeGuiasMasivas);
    }
  }

  Future<String?> leerToken() => _leer(_claveToken);

  /// Actualiza solo el nombre persistido (sin tocar el resto) — para cuando
  /// el propio usuario edita su nombre desde "Mi perfil" y hay que
  /// reflejarlo en la sesión guardada sin pedirle que vuelva a iniciar
  /// sesión.
  Future<void> actualizarNombre(String nombre) => _escribir(_claveNombre, nombre);

  /// Devuelve los datos de sesión guardados, o null si no hay una sesión
  /// completa persistida (p. ej. tras un logout o en el primer arranque).
  /// `usuarioAgrupadorId`/`permisosAdministrativos` están ausentes del mapa
  /// (no una clave con valor vacío) cuando no aplican — revisar con
  /// `datos['usuarioAgrupadorId']`/`datos['permisosAdministrativos']`.
  Future<Map<String, String>?> leerSesion() async {
    final valores = await Future.wait([
      _leer(_claveToken),
      _leer(_claveUsuarioId),
      _leer(_claveNombre),
      _leer(_claveEmail),
      _leer(_claveRol),
      _leer(_claveUsuarioAgrupadorId),
      _leer(_clavePermisosAdministrativos),
      _leer(_clavePuedeRegistrarUsuarios),
      _leer(_clavePuedeGuiasMasivas),
    ]);

    final token = valores[0];
    final usuarioId = valores[1];
    final nombre = valores[2];
    final email = valores[3];
    final rol = valores[4];
    final usuarioAgrupadorId = valores[5];
    final permisosAdministrativos = valores[6];
    final puedeRegistrarUsuarios = valores[7];
    final puedeGuiasMasivas = valores[8];

    if (token == null || usuarioId == null || nombre == null || email == null || rol == null) {
      return null;
    }

    return {
      'token': token,
      'usuarioId': usuarioId,
      'nombre': nombre,
      'email': email,
      'rol': rol,
      if (usuarioAgrupadorId != null) 'usuarioAgrupadorId': usuarioAgrupadorId,
      if (permisosAdministrativos != null) 'permisosAdministrativos': permisosAdministrativos,
      if (puedeRegistrarUsuarios != null) 'puedeRegistrarUsuarios': puedeRegistrarUsuarios,
      if (puedeGuiasMasivas != null) 'puedeGuiasMasivas': puedeGuiasMasivas,
    };
  }

  Future<void> limpiarSesion() async {
    // Mismo motivo que en guardarSesion: en serie, no en paralelo, para
    // evitar perder alguna clave por la condición de carrera del backend
    // de escritorio.
    await _borrar(_claveToken);
    await _borrar(_claveUsuarioId);
    await _borrar(_claveNombre);
    await _borrar(_claveEmail);
    await _borrar(_claveRol);
    await _borrar(_claveUsuarioAgrupadorId);
    await _borrar(_clavePermisosAdministrativos);
    await _borrar(_clavePuedeRegistrarUsuarios);
    await _borrar(_clavePuedeGuiasMasivas);
  }
}

// ─── FIN DEL ARCHIVO ───

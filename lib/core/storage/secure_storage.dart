import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Envoltura sobre flutter_secure_storage para persistir el JWT y los datos
/// mínimos de sesión entre reinicios de la app (equivalente a los
/// localStorage.setItem('guiasEnvio.token'/'guiasEnvio.sesion') del frontend
/// React original).
class SecureStorage {
  SecureStorage() : _storage = const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  static const String _claveToken = 'guiasEnvio.token';
  static const String _claveUsuarioId = 'guiasEnvio.usuarioId';
  static const String _claveNombre = 'guiasEnvio.nombre';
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

  Future<void> guardarSesion({
    required String token,
    required String usuarioId,
    required String nombre,
    required String rol,
    String? usuarioAgrupadorId,
    List<String> permisosAdministrativos = const [],
    bool puedeRegistrarUsuarios = false,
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
    // en serie se elimina la condición de carrera.
    await _storage.write(key: _claveToken, value: token);
    await _storage.write(key: _claveUsuarioId, value: usuarioId);
    await _storage.write(key: _claveNombre, value: nombre);
    await _storage.write(key: _claveRol, value: rol);
    // null borra la clave en vez de escribir un string vacío/"null" — para
    // que leerSesion() lo distinga limpio de "no tiene agrupador".
    if (usuarioAgrupadorId == null) {
      await _storage.delete(key: _claveUsuarioAgrupadorId);
    } else {
      await _storage.write(key: _claveUsuarioAgrupadorId, value: usuarioAgrupadorId);
    }
    if (permisosAdministrativos.isEmpty) {
      await _storage.delete(key: _clavePermisosAdministrativos);
    } else {
      await _storage.write(key: _clavePermisosAdministrativos, value: permisosAdministrativos.join(','));
    }
    if (puedeRegistrarUsuarios) {
      await _storage.write(key: _clavePuedeRegistrarUsuarios, value: '1');
    } else {
      await _storage.delete(key: _clavePuedeRegistrarUsuarios);
    }
  }

  Future<String?> leerToken() => _storage.read(key: _claveToken);

  /// Actualiza solo el nombre persistido (sin tocar el resto) — para cuando
  /// el propio usuario edita su nombre desde "Mi perfil" y hay que
  /// reflejarlo en la sesión guardada sin pedirle que vuelva a iniciar
  /// sesión.
  Future<void> actualizarNombre(String nombre) => _storage.write(key: _claveNombre, value: nombre);

  /// Devuelve los datos de sesión guardados, o null si no hay una sesión
  /// completa persistida (p. ej. tras un logout o en el primer arranque).
  /// `usuarioAgrupadorId`/`permisosAdministrativos` están ausentes del mapa
  /// (no una clave con valor vacío) cuando no aplican — revisar con
  /// `datos['usuarioAgrupadorId']`/`datos['permisosAdministrativos']`.
  Future<Map<String, String>?> leerSesion() async {
    final valores = await Future.wait([
      _storage.read(key: _claveToken),
      _storage.read(key: _claveUsuarioId),
      _storage.read(key: _claveNombre),
      _storage.read(key: _claveRol),
      _storage.read(key: _claveUsuarioAgrupadorId),
      _storage.read(key: _clavePermisosAdministrativos),
      _storage.read(key: _clavePuedeRegistrarUsuarios),
    ]);

    final token = valores[0];
    final usuarioId = valores[1];
    final nombre = valores[2];
    final rol = valores[3];
    final usuarioAgrupadorId = valores[4];
    final permisosAdministrativos = valores[5];
    final puedeRegistrarUsuarios = valores[6];

    if (token == null || usuarioId == null || nombre == null || rol == null) {
      return null;
    }

    return {
      'token': token,
      'usuarioId': usuarioId,
      'nombre': nombre,
      'rol': rol,
      if (usuarioAgrupadorId != null) 'usuarioAgrupadorId': usuarioAgrupadorId,
      if (permisosAdministrativos != null) 'permisosAdministrativos': permisosAdministrativos,
      if (puedeRegistrarUsuarios != null) 'puedeRegistrarUsuarios': puedeRegistrarUsuarios,
    };
  }

  Future<void> limpiarSesion() async {
    // Mismo motivo que en guardarSesion: en serie, no en paralelo, para
    // evitar perder alguna clave por la condición de carrera del backend
    // de escritorio.
    await _storage.delete(key: _claveToken);
    await _storage.delete(key: _claveUsuarioId);
    await _storage.delete(key: _claveNombre);
    await _storage.delete(key: _claveRol);
    await _storage.delete(key: _claveUsuarioAgrupadorId);
    await _storage.delete(key: _clavePermisosAdministrativos);
    await _storage.delete(key: _clavePuedeRegistrarUsuarios);
  }
}

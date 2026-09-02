import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../config/app_config.dart';
import '../storage/secure_storage.dart';

/// Cliente Dio único para toda la app: adjunta el JWT en cada request y
/// avisa (onUnauthorized) cuando la Api responde 401, para que la capa de
/// autenticación pueda cerrar la sesión y regresar a /login.
class DioClient {
  DioClient(this._secureStorage) {
    _dio = Dio(
      BaseOptions(
        baseUrl: AppConfig.apiBaseUrl,
        connectTimeout: const Duration(seconds: 15),
        // Subido a 70s (2026-09-02) junto con el HttpClient de los adapters
        // reales en la Api (25s -> 60s, ver Infrastructure/DependencyInjection.cs)
        // mientras se diagnostica si Ventromoda de verdad tarda más de 25s
        // en responder — mantiene el mismo margen de ~10s bajo ese límite
        // que ya se usaba antes (35s de app vs 25s de HttpClient). Si se
        // confirma que el servidor sí responde rápido y el problema era
        // otra cosa, hay que bajar los dos números otra vez, no dejarlos
        // así "por si acaso": la comparación en la Api corre en paralelo
        // (Task.WhenAll, ver CotizarOpcionesQueryHandler) desde la
        // corrección del 2026-08-25, así que este límite ya no tiene que
        // cubrir la suma de varios proveedores reales, solo al más lento.
        receiveTimeout: const Duration(seconds: 70),
        contentType: 'application/json',
      ),
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _secureStorage.leerToken();
          if (token != null) {
            options.headers['Authorization'] = 'Bearer $token';
          }
          handler.next(options);
        },
        onError: (DioException error, handler) {
          // Solo tratamos el 401 como "sesión expirada/token inválido" si la
          // request que falló SÍ llevaba un Bearer token — si no llevaba
          // ninguno (como la propia llamada de login con credenciales
          // incorrectas), es un 401 normal de "email o contraseña
          // incorrectos" y no debe cerrar sesión ni pisar el mensaje de
          // error que va a mostrar la pantalla de login.
          final teniaToken = error.requestOptions.headers.containsKey('Authorization');
          if (error.response?.statusCode == 401 && teniaToken) {
            onUnauthorized?.call();
          }
          handler.next(error);
        },
      ),
    );

    // Log temporal de diagnóstico — solo en modo debug, nunca en release.
    // Imprime cada request/response completo en la terminal de `flutter run`
    // para poder ver exactamente qué se envía (incluido el header
    // Authorization) y qué contesta el servidor.
    if (kDebugMode) {
      _dio.interceptors.add(
        LogInterceptor(requestBody: true, responseBody: true, requestHeader: true, responseHeader: false),
      );
    }
  }

  final SecureStorage _secureStorage;
  late final Dio _dio;

  /// Wired por AuthController al inicializarse. Se dispara cuando cualquier
  /// llamada a la Api responde 401 (token vencido/ inválido).
  VoidCallback? onUnauthorized;

  Dio get dio => _dio;
}

final secureStorageProvider = Provider<SecureStorage>((ref) => SecureStorage());

final dioClientProvider = Provider<DioClient>((ref) {
  return DioClient(ref.watch(secureStorageProvider));
});

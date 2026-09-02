import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/llave_api.dart';

/// Panel de Administrador: alta/revocación de llaves de la API pública — ver
/// LlavesApiController en el backend. Ruta base 'llavesapi', igual al
/// segmento que genera el token [controller] de ASP.NET Core a partir de
/// 'LlavesApiController' (sin guion — el ruteo es insensible a mayúsculas,
/// pero no separa palabras solo).
class LlavesApiService {
  LlavesApiService(this._dio);
  final Dio _dio;

  Future<List<LlaveApiDto>> listar({String? vendedorId}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/llavesapi',
        queryParameters: {if (vendedorId != null) 'vendedorId': vendedorId},
      );
      return respuesta.data!.map((e) => LlaveApiDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Genera un PAR de llaves (prueba + producción, ver
  /// [ParLlavesApiGeneradasDto]) — ambos secretos regresan solo esta vez y no
  /// se vuelven a poder consultar después.
  Future<ParLlavesApiGeneradasDto> generar({required String vendedorId, required String nombre}) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/llavesapi',
        data: {'vendedorId': vendedorId, 'nombre': nombre},
      );
      return ParLlavesApiGeneradasDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> revocar(String id) async {
    try {
      await _dio.post('/llavesapi/$id/revocar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> reactivar(String id) async {
    try {
      await _dio.post('/llavesapi/$id/reactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final llavesApiServiceProvider = Provider<LlavesApiService>((ref) => LlavesApiService(ref.watch(dioClientProvider).dio));

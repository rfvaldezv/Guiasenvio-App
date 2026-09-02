import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/conciliacion.dart';

class ConciliacionesService {
  ConciliacionesService(this._dio);
  final Dio _dio;

  Future<List<ConciliacionDto>> listarPendientes() async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/conciliaciones/pendientes');
      return respuesta.data!.map((e) => ConciliacionDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ConciliacionDto> crear(
    String proveedorId,
    DateTime periodoInicio,
    DateTime periodoFin, {
    String? cuentaId,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/conciliaciones',
        data: {
          'proveedorId': proveedorId,
          'periodoInicio': periodoInicio.toIso8601String(),
          'periodoFin': periodoFin.toIso8601String(),
          if (cuentaId != null) 'cuentaId': cuentaId,
        },
      );
      return ConciliacionDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ConciliacionDetalleDto> agregarDetalle(
    String id,
    String numeroGuiaProveedor,
    double costoProveedor, {
    String? observacion,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/conciliaciones/$id/detalles',
        data: {
          'numeroGuiaProveedor': numeroGuiaProveedor,
          'costoProveedor': costoProveedor,
          if (observacion != null) 'observacion': observacion,
        },
      );
      return ConciliacionDetalleDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ConciliacionDto> cerrar(
    String id,
    String usuarioResponsableId, {
    String? observaciones,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/conciliaciones/$id/cerrar',
        data: {
          'usuarioResponsableId': usuarioResponsableId,
          if (observaciones != null) 'observaciones': observaciones,
        },
      );
      return ConciliacionDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final conciliacionesServiceProvider =
    Provider<ConciliacionesService>((ref) => ConciliacionesService(ref.watch(dioClientProvider).dio));

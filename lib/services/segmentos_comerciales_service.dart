import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/cliente_final.dart';
import '../models/segmento_comercial.dart';

class CrearSegmentoComercialRequest {
  const CrearSegmentoComercialRequest({
    required this.codigo,
    required this.nombre,
    required this.esquemaLiquidacion,
    this.orden = 0,
    this.porcentajeMargen,
  });

  final String codigo;
  final String nombre;
  final TipoPagoCliente esquemaLiquidacion;
  final int orden;
  final double? porcentajeMargen;

  Map<String, dynamic> toJson() => {
        'codigo': codigo,
        'nombre': nombre,
        'esquemaLiquidacion': esquemaLiquidacion.toJson(),
        'orden': orden,
        'porcentajeMargen': porcentajeMargen,
      };
}

class ActualizarSegmentoComercialRequest {
  const ActualizarSegmentoComercialRequest({
    required this.nombre,
    required this.orden,
    this.porcentajeMargen,
  });

  final String nombre;
  final int orden;
  final double? porcentajeMargen;

  Map<String, dynamic> toJson() => {
        'nombre': nombre,
        'orden': orden,
        'porcentajeMargen': porcentajeMargen,
      };
}

class SegmentosComercialesService {
  SegmentosComercialesService(this._dio);
  final Dio _dio;

  Future<List<SegmentoComercialDto>> listar({bool soloActivos = false}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/segmentos-comerciales',
        queryParameters: {'soloActivos': soloActivos},
      );
      return respuesta.data!
          .map((e) => SegmentoComercialDto.fromJson(e as Map<String, dynamic>))
          .toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<SegmentoComercialDto> crear(CrearSegmentoComercialRequest request) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/segmentos-comerciales',
        data: request.toJson(),
      );
      return SegmentoComercialDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<SegmentoComercialDto> actualizar(
      String id, ActualizarSegmentoComercialRequest request) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/segmentos-comerciales/$id',
        data: request.toJson(),
      );
      return SegmentoComercialDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> desactivar(String id) async {
    try {
      await _dio.post<void>('/segmentos-comerciales/$id/desactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> reactivar(String id) async {
    try {
      await _dio.post<void>('/segmentos-comerciales/$id/reactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final segmentosComercialesServiceProvider =
    Provider<SegmentosComercialesService>((ref) =>
        SegmentosComercialesService(ref.watch(dioClientProvider).dio));

final segmentosComercialesProvider =
    FutureProvider<List<SegmentoComercialDto>>((ref) async {
  return ref.watch(segmentosComercialesServiceProvider).listar();
}
);

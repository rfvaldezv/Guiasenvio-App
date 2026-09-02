import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/factura.dart';

class FacturasService {
  FacturasService(this._dio);
  final Dio _dio;

  Future<List<FacturaDto>> listarPorCliente(String clienteFinalId) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/facturas/por-cliente/$clienteFinalId');
      return respuesta.data!.map((e) => FacturaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<List<FacturaDto>> listarPorVendedor(String vendedorId) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/facturas/por-vendedor/$vendedorId');
      return respuesta.data!.map((e) => FacturaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// "Solicitar factura": por guías puntuales (lo típico desde "Mis guías" —
  /// el periodo de la factura se calcula solo a partir de esas guías si se
  /// omite [periodoInicio]/[periodoFin]) o, si se omite [guiaIds], por todo
  /// un periodo de fechas (ambas obligatorias en ese caso).
  Future<FacturaDto> generarConsumoCliente({
    required String clienteFinalId,
    DateTime? periodoInicio,
    DateTime? periodoFin,
    List<String>? guiaIds,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/facturas/consumo-cliente',
        data: {
          'clienteFinalId': clienteFinalId,
          if (periodoInicio != null) 'periodoInicio': periodoInicio.toIso8601String(),
          if (periodoFin != null) 'periodoFin': periodoFin.toIso8601String(),
          if (guiaIds != null) 'guiaIds': guiaIds,
        },
      );
      return FacturaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Facturas (de cualquier tipo) pendientes de emitir — para el panel de Facturación.
  Future<List<FacturaDto>> listarPendientes() async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/facturas/pendientes');
      return respuesta.data!.map((e) => FacturaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<FacturaDto> generarComisionVendedor(
    String vendedorId,
    DateTime periodoInicio,
    DateTime periodoFin,
  ) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/facturas/comision-vendedor',
        data: {
          'vendedorId': vendedorId,
          'periodoInicio': periodoInicio.toIso8601String(),
          'periodoFin': periodoFin.toIso8601String(),
        },
      );
      return FacturaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<FacturaDto> emitir(String id) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/facturas/$id/emitir');
      return FacturaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final facturasServiceProvider = Provider<FacturasService>((ref) => FacturasService(ref.watch(dioClientProvider).dio));

import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/reporte_periodo.dart';

/// Reporte administrativo de periodo (ver ReportesController en el backend)
/// — a diferencia de DashboardsService (3 periodos fijos), aquí el rango de
/// fechas es libre y se puede agrupar por vendedor/cliente/proveedor o ver
/// solo el resumen general, con 3 salidas: en pantalla (JSON), Excel o PDF.
class ReportesService {
  ReportesService(this._dio);
  final Dio _dio;

  Future<ReportePeriodoDto> periodo({
    required DateTime desde,
    required DateTime hasta,
    required AgrupacionReporte agrupacion,
  }) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>(
        '/reportes/periodo',
        queryParameters: {
          'desde': desde.toIso8601String(),
          'hasta': hasta.toIso8601String(),
          'agrupacion': agrupacion.toJson(),
        },
      );
      return ReportePeriodoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<Uint8List> descargarExcel({
    required DateTime desde,
    required DateTime hasta,
    required AgrupacionReporte agrupacion,
  }) async {
    try {
      final respuesta = await _dio.get<List<int>>(
        '/reportes/periodo/excel',
        queryParameters: {
          'desde': desde.toIso8601String(),
          'hasta': hasta.toIso8601String(),
          'agrupacion': agrupacion.toJson(),
        },
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<Uint8List> descargarPdf({
    required DateTime desde,
    required DateTime hasta,
    required AgrupacionReporte agrupacion,
  }) async {
    try {
      final respuesta = await _dio.get<List<int>>(
        '/reportes/periodo/pdf',
        queryParameters: {
          'desde': desde.toIso8601String(),
          'hasta': hasta.toIso8601String(),
          'agrupacion': agrupacion.toJson(),
        },
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final reportesServiceProvider = Provider<ReportesService>((ref) => ReportesService(ref.watch(dioClientProvider).dio));

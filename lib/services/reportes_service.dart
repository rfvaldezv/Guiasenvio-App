import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/reporte_periodo.dart';

/// Reporte de periodo (ver ReportesController en el backend) — a diferencia
/// de DashboardsService (3 periodos fijos), aquí el rango de fechas es libre
/// y se puede agrupar por vendedor/cliente/proveedor o ver solo el resumen
/// general, con 3 salidas: en pantalla (JSON), Excel o PDF.
///
/// Scope piramidal (2026-10-02): los 3 métodos aceptan [soloMios]. Para
/// Admin/Administrativo/Soporte se ignora (ven todo). Para Vendedor/Agente/
/// Mostrador: true = solo él, false = él + su equipo. El toggle de la
/// pantalla de Reportes lo controla.
class ReportesService {
  ReportesService(this._dio);
  final Dio _dio;

  Future<ReportePeriodoDto> periodo({
    required DateTime desde,
    required DateTime hasta,
    required AgrupacionReporte agrupacion,
    bool soloMios = false,
  }) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>(
        '/reportes/periodo',
        queryParameters: {
          'desde': desde.toIso8601String(),
          'hasta': hasta.toIso8601String(),
          'agrupacion': agrupacion.toJson(),
          if (soloMios) 'soloMios': true,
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
    bool soloMios = false,
  }) async {
    try {
      final respuesta = await _dio.get<List<int>>(
        '/reportes/periodo/excel',
        queryParameters: {
          'desde': desde.toIso8601String(),
          'hasta': hasta.toIso8601String(),
          'agrupacion': agrupacion.toJson(),
          if (soloMios) 'soloMios': true,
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
    bool soloMios = false,
  }) async {
    try {
      final respuesta = await _dio.get<List<int>>(
        '/reportes/periodo/pdf',
        queryParameters: {
          'desde': desde.toIso8601String(),
          'hasta': hasta.toIso8601String(),
          'agrupacion': agrupacion.toJson(),
          if (soloMios) 'soloMios': true,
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

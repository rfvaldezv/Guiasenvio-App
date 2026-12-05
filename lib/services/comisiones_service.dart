import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/comision.dart';

class CrearReglaComisionRequest {
  const CrearReglaComisionRequest({
    required this.vendedorId,
    required this.pesoDesdeKg,
    required this.pesoHastaKg,
    required this.tipo,
    required this.valor,
    required this.periodoCorte,
    required this.vigenciaInicio,
    this.proveedorId,
  });

  final String vendedorId;
  final double pesoDesdeKg;
  final double pesoHastaKg;
  final TipoComision tipo;
  final double valor;
  final PeriodoCorte periodoCorte;
  final DateTime vigenciaInicio;
  final String? proveedorId;

  Map<String, dynamic> toJson() => {
        'vendedorId': vendedorId,
        'pesoDesdeKg': pesoDesdeKg,
        'pesoHastaKg': pesoHastaKg,
        'tipo': tipo.toJson(),
        'valor': valor,
        'periodoCorte': periodoCorte.toJson(),
        'vigenciaInicio': vigenciaInicio.toIso8601String(),
        if (proveedorId != null) 'proveedorId': proveedorId,
      };
}

class ComisionesService {
  ComisionesService(this._dio);
  final Dio _dio;

  Future<List<ReglaComisionDto>> listarReglasPorVendedor(String vendedorId) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/comisiones/reglas/por-vendedor/$vendedorId');
      return respuesta.data!.map((e) => ReglaComisionDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ReglaComisionDto> crearRegla(CrearReglaComisionRequest request) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/comisiones/reglas', data: request.toJson());
      return ReglaComisionDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<List<ComisionDto>> listarPorVendedor(
    String vendedorId, {
    DateTime? periodoInicio,
    DateTime? periodoFin,
  }) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/comisiones/por-vendedor/$vendedorId',
        queryParameters: {
          if (periodoInicio != null) 'periodoInicio': periodoInicio.toIso8601String(),
          if (periodoFin != null) 'periodoFin': periodoFin.toIso8601String(),
        },
      );
      return respuesta.data!.map((e) => ComisionDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ResumenComisionesPeriodoDto> resumen(
    String vendedorId,
    DateTime periodoInicio,
    DateTime periodoFin,
  ) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>(
        '/comisiones/resumen/$vendedorId',
        queryParameters: {
          'periodoInicio': periodoInicio.toIso8601String(),
          'periodoFin': periodoFin.toIso8601String(),
        },
      );
      return ResumenComisionesPeriodoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Reporte de cierre de periodo — panel de Reportes.
  ///
  /// Scope piramidal (2026-10-02): [soloMios] controla el scope para roles
  /// piramidales (Vendedor/Agente/Mostrador). Para Admin/Administrativo/
  /// Soporte se ignora.
  Future<ResumenComisionesConsolidadoDto> consolidado(
    DateTime periodoInicio,
    DateTime periodoFin, {
    bool soloMios = false,
  }) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>(
        '/comisiones/consolidado',
        queryParameters: {
          'periodoInicio': periodoInicio.toIso8601String(),
          'periodoFin': periodoFin.toIso8601String(),
          if (soloMios) 'soloMios': true,
        },
      );
      return ResumenComisionesConsolidadoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ComisionDto> autorizar(String id) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/comisiones/$id/autorizar');
      return ComisionDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ComisionDto> marcarPagada(String id) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/comisiones/$id/marcar-pagada');
      return ComisionDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final comisionesServiceProvider =
    Provider<ComisionesService>((ref) => ComisionesService(ref.watch(dioClientProvider).dio));

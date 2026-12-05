import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/costeo.dart';

/// Datos para importar una matriz de costos nueva (versión nueva de la
/// cuenta). El CSV va como texto: `kg,zona_1,zona_2,...`.
///
/// REGLA 2026-10-06: los montos del CSV se capturan CON IVA incluido. Ya no
/// existe el toggle "con IVA / sin IVA" — el backend asume que todo viene
/// con IVA.
class ImportarMatrizCostoRequest {
  const ImportarMatrizCostoRequest({
    required this.cuentaId,
    required this.nombre,
    required this.paqueteria,
    this.servicio,
    this.tiempoEntrega,
    this.vigenteDesde,
    this.porcentajeCombustible = 0,
    this.costoKgAdicional,
    this.sobreprecioZonaExtendida,
    this.usaZonas,
    required this.contenidoCsv,
  });

  final String cuentaId;
  final String nombre;
  final String paqueteria;
  final String? servicio;
  final String? tiempoEntrega;
  final DateTime? vigenteDesde;
  final double porcentajeCombustible;
  final double? costoKgAdicional;

  /// NUEVO 2026-10-06: sobreprecio de zona extendida CON IVA incluido.
  /// Null = no aplica.
  final double? sobreprecioZonaExtendida;

  /// Null = que el backend lo detecte (si todas las zonas cuestan igual, sin zonas).
  final bool? usaZonas;
  final String contenidoCsv;

  Map<String, dynamic> toJson() => {
        'cuentaId': cuentaId,
        'nombre': nombre,
        'paqueteria': paqueteria,
        'servicio': servicio,
        'tiempoEntrega': tiempoEntrega,
        'vigenteDesde': vigenteDesde?.toUtc().toIso8601String(),
        'porcentajeCombustible': porcentajeCombustible,
        'costoKgAdicional': costoKgAdicional,
        'sobreprecioZonaExtendida': sobreprecioZonaExtendida,
        'usaZonas': usaZonas,
        'contenidoCsv': contenidoCsv,
      };
}

class CosteoService {
  CosteoService(this._dio);

  final Dio _dio;

  Future<List<MatrizCostoDto>> listarMatrices(String cuentaId) async {
    try {
      final r = await _dio.get<List<dynamic>>('/costeo/matrices', queryParameters: {'cuentaId': cuentaId});
      return r.data!.map((e) => MatrizCostoDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<MatrizCostoDto> obtenerMatriz(String id) async {
    try {
      final r = await _dio.get<Map<String, dynamic>>('/costeo/matrices/$id');
      return MatrizCostoDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<MatrizCostoDto> importarMatriz(ImportarMatrizCostoRequest request) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>('/costeo/matrices/importar', data: request.toJson());
      return MatrizCostoDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> cambiarEstadoMatriz(String id, {required bool activa}) async {
    try {
      await _dio.post<void>('/costeo/matrices/$id/estado', data: {'activa': activa});
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// NUEVO 2026-10-06: actualiza SOLO el sobreprecio de zona extendida de
  /// una matriz existente (sin re-importar CSV).
  Future<MatrizCostoDto> establecerSobreprecioZonaExtendida(
    String matrizId,
    double? sobreprecio,
  ) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        '/costeo/matrices/$matrizId/sobreprecio-zona-extendida',
        data: {'sobreprecio': sobreprecio},
      );
      return MatrizCostoDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<List<String>> listarPaqueterias() async {
    try {
      final r = await _dio.get<List<dynamic>>('/costeo/paqueterias');
      return r.data!.cast<String>();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ResumenZonasDto> resumenZonas(String paqueteria) async {
    try {
      final r = await _dio.get<Map<String, dynamic>>('/costeo/zonas', queryParameters: {'paqueteria': paqueteria});
      return ResumenZonasDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Reemplaza COMPLETA la tabla de zonas de la paquetería.
  /// CSV: `cp_origen_desde,cp_origen_hasta,cp_destino_desde,cp_destino_hasta,zona`.
  Future<ResumenZonasDto> importarZonas(String paqueteria, String contenidoCsv) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        '/costeo/zonas/importar',
        data: {'paqueteria': paqueteria, 'contenidoCsv': contenidoCsv},
      );
      return ResumenZonasDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<List<RecargoCodigoPostalDto>> listarRecargos(String paqueteria) async {
    try {
      final r = await _dio.get<List<dynamic>>('/costeo/recargos', queryParameters: {'paqueteria': paqueteria});
      return r.data!.map((e) => RecargoCodigoPostalDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Reemplaza COMPLETOS los recargos de la paquetería. CSV: `cp_desde,cp_hasta,tipo,monto`.
  /// DEPRECATED 2026-10-06: se conserva por compatibilidad. El nuevo flujo usa
  /// `MatrizCosto.SobreprecioZonaExtendida` en su lugar.
  Future<List<RecargoCodigoPostalDto>> importarRecargos(String paqueteria, String contenidoCsv) async {
    try {
      final r = await _dio.post<List<dynamic>>(
        '/costeo/recargos/importar',
        data: {'paqueteria': paqueteria, 'contenidoCsv': contenidoCsv},
      );
      return r.data!.map((e) => RecargoCodigoPostalDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ResultadoCosteoMatrizDto> simular({
    required String cuentaId,
    required String origen,
    required String destino,
    required double pesoKg,
    required double largoCm,
    required double anchoCm,
    required double altoCm,
  }) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>('/costeo/simular', data: {
        'cuentaId': cuentaId,
        'origen': origen,
        'destino': destino,
        'pesoKg': pesoKg,
        'largoCm': largoCm,
        'anchoCm': anchoCm,
        'altoCm': altoCm,
      });
      return ResultadoCosteoMatrizDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final costeoServiceProvider = Provider<CosteoService>((ref) => CosteoService(ref.watch(dioClientProvider).dio));

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/lote_guias.dart';

class MasivosService {
  MasivosService(this._dio);
  final Dio _dio;

  /// Cotización de PRUEBA del lote (no genera guías). Puede tardar con
  /// cientos de renglones, por eso el timeout amplio.
  Future<ResultadoCotizacionLoteDto> cotizarLote({
    required String clienteFinalId,
    required String cuentaId,
    required Uint8List archivo,
    required String nombreArchivo,
  }) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        '/masivos/cotizar',
        data: {
          'clienteFinalId': clienteFinalId,
          'cuentaId': cuentaId,
          'archivoBase64': base64Encode(archivo),
          'nombreArchivo': nombreArchivo,
        },
        options: Options(receiveTimeout: const Duration(minutes: 5), sendTimeout: const Duration(minutes: 2)),
      );
      return ResultadoCotizacionLoteDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Crea el lote y empieza a generar las guías REALES en segundo plano.
  Future<LoteGuiasDto> crearLote({
    required String clienteFinalId,
    required String cuentaId,
    required Uint8List archivo,
    required String nombreArchivo,
    required String contenidoPorDefecto,
  }) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        '/masivos/lotes',
        data: {
          'clienteFinalId': clienteFinalId,
          'cuentaId': cuentaId,
          'archivoBase64': base64Encode(archivo),
          'nombreArchivo': nombreArchivo,
          'contenidoPorDefecto': contenidoPorDefecto,
        },
        options: Options(receiveTimeout: const Duration(minutes: 5), sendTimeout: const Duration(minutes: 2)),
      );
      return LoteGuiasDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<List<LoteGuiasDto>> listarLotes() async {
    try {
      final r = await _dio.get<List<dynamic>>('/masivos/lotes');
      return r.data!.map((e) => LoteGuiasDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<LoteGuiasDto> obtenerLote(String id) async {
    try {
      final r = await _dio.get<Map<String, dynamic>>('/masivos/lotes/$id');
      return LoteGuiasDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<LoteGuiasDto> accion(String id, AccionLote accion) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>('/masivos/lotes/$id/accion', data: {'accion': accion.toJson()});
      return LoteGuiasDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<Uint8List> descargarExcel(String id) => _bytes('/masivos/lotes/$id/excel');

  Future<Uint8List> descargarPdfs(String id) => _bytes('/masivos/lotes/$id/pdfs');

  Future<Uint8List> _bytes(String ruta) async {
    try {
      final r = await _dio.get<List<int>>(
        ruta,
        options: Options(responseType: ResponseType.bytes, receiveTimeout: const Duration(minutes: 5)),
      );
      return Uint8List.fromList(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final masivosServiceProvider = Provider<MasivosService>((ref) => MasivosService(ref.watch(dioClientProvider).dio));

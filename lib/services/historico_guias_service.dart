import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/historico_guias.dart';

/// Opciones de la importación de histórico — las mismas para simular e
/// importar (ver ImportarHistoricoGuiasCommand en el backend).
class OpcionesImportacionHistorico {
  const OpcionesImportacionHistorico({
    this.cuentaPorDefectoId,
    this.vendedorPorDefectoId,
    this.crearClientesFaltantes = true,
    this.segmentoClientesNuevos,
    this.diasCreditoClientesNuevos,
    this.preciosIncluyenIva = false,
  });

  final String? cuentaPorDefectoId;
  final String? vendedorPorDefectoId;
  final bool crearClientesFaltantes;
  final String? segmentoClientesNuevos;
  final int? diasCreditoClientesNuevos;
  final bool preciosIncluyenIva;

  Map<String, dynamic> toJson() => {
        if (cuentaPorDefectoId != null) 'cuentaPorDefectoId': cuentaPorDefectoId,
        if (vendedorPorDefectoId != null) 'vendedorPorDefectoId': vendedorPorDefectoId,
        'crearClientesFaltantes': crearClientesFaltantes,
        if (segmentoClientesNuevos != null) 'segmentoClientesNuevos': segmentoClientesNuevos,
        if (diasCreditoClientesNuevos != null) 'diasCreditoClientesNuevos': diasCreditoClientesNuevos,
        'preciosIncluyenIva': preciosIncluyenIva,
      };
}

class HistoricoGuiasService {
  HistoricoGuiasService(this._dio);
  final Dio _dio;

  /// Valida el archivo y regresa el Excel con resultados. No guarda nada.
  Future<ResultadoImportacionHistoricaDto> simular({
    required Uint8List archivo,
    required String nombreArchivo,
    required OpcionesImportacionHistorico opciones,
  }) =>
      _enviar('/historicoguias/simular', archivo, nombreArchivo, opciones);

  /// Registra los renglones válidos (una sola transacción en el servidor).
  Future<ResultadoImportacionHistoricaDto> importar({
    required Uint8List archivo,
    required String nombreArchivo,
    required OpcionesImportacionHistorico opciones,
  }) =>
      _enviar('/historicoguias/importar', archivo, nombreArchivo, opciones);

  Future<List<ImportacionGuiasDto>> listar() async {
    try {
      final r = await _dio.get<List<dynamic>>('/historicoguias');
      return r.data!.map((e) => ImportacionGuiasDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<Uint8List> descargarPlantilla() async {
    try {
      final r = await _dio.get<List<int>>(
        '/historicoguias/plantilla',
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ResultadoImportacionHistoricaDto> _enviar(
    String ruta,
    Uint8List archivo,
    String nombreArchivo,
    OpcionesImportacionHistorico opciones,
  ) async {
    try {
      final r = await _dio.post<Map<String, dynamic>>(
        ruta,
        data: {
          'archivoBase64': base64Encode(archivo),
          'nombreArchivo': nombreArchivo,
          ...opciones.toJson(),
        },
        options: Options(receiveTimeout: const Duration(minutes: 10), sendTimeout: const Duration(minutes: 3)),
      );
      return ResultadoImportacionHistoricaDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final historicoGuiasServiceProvider =
    Provider<HistoricoGuiasService>((ref) => HistoricoGuiasService(ref.watch(dioClientProvider).dio));

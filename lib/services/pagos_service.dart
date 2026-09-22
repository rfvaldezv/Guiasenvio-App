import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/cuenta_corriente.dart';
import '../models/cuenta_prepago.dart';
import '../models/forma_pago.dart';
import '../models/formato_estado_cuenta.dart';

/// Archivo descargado (estado de cuenta en CSV o PDF) — espejo de
/// ArchivoDescargableDto en el backend.
class ArchivoDescargadoDto {
  const ArchivoDescargadoDto({required this.contenido, required this.nombreArchivo, required this.contentType});

  final Uint8List contenido;
  final String nombreArchivo;
  final String contentType;
}

class PagosService {
  PagosService(this._dio);
  final Dio _dio;

  Future<CuentaCorrienteDto> obtenerEstadoCuenta(String clienteFinalId) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>('/pagos/estado-cuenta/$clienteFinalId');
      return CuentaCorrienteDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<CuentaCorrienteDto> registrarAbono(String clienteFinalId, double monto, String concepto, FormaPago formaPago) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/pagos/abonos',
        data: {'clienteFinalId': clienteFinalId, 'monto': monto, 'concepto': concepto, 'formaPago': formaPago.toJson()},
      );
      return CuentaCorrienteDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Saldo prepagado y sus movimientos — espejo de obtenerEstadoCuenta pero
  /// para el esquema Prepago.
  Future<CuentaPrepagoDto> obtenerEstadoCuentaPrepago(String clienteFinalId) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>('/pagos/estado-cuenta-prepago/$clienteFinalId');
      return CuentaPrepagoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Registro manual de una recarga de saldo prepago ya recibida
  /// (depósito/transferencia) — no pasa por ninguna pasarela de pagos,
  /// igual que registrarAbono para crédito (ver README).
  Future<CuentaPrepagoDto> registrarRecargaPrepago(String clienteFinalId, double monto, String concepto, FormaPago formaPago) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/pagos/recargas-prepago',
        data: {'clienteFinalId': clienteFinalId, 'monto': monto, 'concepto': concepto, 'formaPago': formaPago.toJson()},
      );
      return CuentaPrepagoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Descarga el estado de cuenta (Crédito o Prepago, según el esquema del
  /// cliente) en el formato pedido — el nombre de archivo lo manda el
  /// backend en Content-Disposition (ver DescargarEstadoCuentaQuery); si
  /// por algún motivo no viene, se arma uno genérico de respaldo.
  Future<ArchivoDescargadoDto> descargarEstadoCuenta(String clienteFinalId, FormatoEstadoCuenta formato) async {
    try {
      final respuesta = await _dio.get<List<int>>(
        '/pagos/estado-cuenta/$clienteFinalId/descarga',
        queryParameters: {'formato': formato.valorQuery},
        options: Options(responseType: ResponseType.bytes),
      );
      final contentType = respuesta.headers.value('content-type') ??
          (formato == FormatoEstadoCuenta.pdf ? 'application/pdf' : 'text/csv');
      final nombreArchivo = _nombreArchivoDesdeContentDisposition(respuesta.headers.value('content-disposition')) ??
          'EstadoCuenta.${formato == FormatoEstadoCuenta.pdf ? 'pdf' : 'csv'}';
      return ArchivoDescargadoDto(
        contenido: Uint8List.fromList(respuesta.data!),
        nombreArchivo: nombreArchivo,
        contentType: contentType,
      );
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  String? _nombreArchivoDesdeContentDisposition(String? header) {
    if (header == null) return null;
    final coincidencia = RegExp(r'filename="?([^"]+)"?').firstMatch(header);
    return coincidencia?.group(1);
  }
}

final pagosServiceProvider = Provider<PagosService>((ref) => PagosService(ref.watch(dioClientProvider).dio));

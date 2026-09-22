import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/factura.dart';
import '../models/forma_pago.dart';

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

  /// Facturas ya emitidas más recientes (acotado en el backend, no es un
  /// historial completo) — para el panel de Facturación, donde se pueden
  /// revisar y cancelar (ver [cancelar]).
  Future<List<FacturaDto>> listarEmitidas() async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/facturas/emitidas');
      return respuesta.data!.map((e) => FacturaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Búsqueda de facturas de CUALQUIER cliente/vendedor — a diferencia de
  /// [listarPendientes]/[listarEmitidas] (fijas a un solo estado) y de
  /// [listarPorCliente]/[listarPorVendedor] (exigen saber de antemano a
  /// quién), este es el único que también encuentra facturas ya Canceladas,
  /// o cualquiera fuera de las 100 más recientes emitidas — ver
  /// FacturasController.Buscar. Cada filtro es opcional; sin ninguno,
  /// regresa las más recientes según el orden del backend.
  Future<List<FacturaDto>> buscar({
    String? texto,
    String? clienteFinalId,
    String? vendedorId,
    EstadoFactura? estado,
    TipoFactura? tipo,
    DateTime? desde,
    DateTime? hasta,
  }) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/facturas/buscar',
        queryParameters: {
          if (texto != null && texto.isNotEmpty) 'texto': texto,
          if (clienteFinalId != null) 'clienteFinalId': clienteFinalId,
          if (vendedorId != null) 'vendedorId': vendedorId,
          if (estado != null) 'estado': estado.toJson(),
          if (tipo != null) 'tipo': tipo.toJson(),
          if (desde != null) 'desde': desde.toIso8601String(),
          if (hasta != null) 'hasta': hasta.toIso8601String(),
        },
      );
      return (respuesta.data ?? []).map((e) => FacturaDto.fromJson(e as Map<String, dynamic>)).toList();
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

  /// Cancela ante el PAC una factura ya emitida (ver
  /// FacturasController.Cancelar/CancelarFacturaCommand). [motivo] es el
  /// catálogo c_MotivoCancelacion del SAT — solo "02" (comprobante emitido
  /// con errores, sin relación — el default), "03" (la operación no se
  /// llevó a cabo) y "04" (nominativa relacionada en factura global) están
  /// soportados; "01" (con relación a un CFDI sustituto) no todavía.
  Future<FacturaDto> cancelar(String id, {String motivo = '02'}) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/facturas/$id/cancelar',
        data: {'motivo': motivo},
      );
      return FacturaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Registra el cobro de una factura ya emitida (Fase 3 de "cuenta
  /// corriente ampliada / conciliación bancaria") — ver
  /// FacturasController.Cobrar/CobrarFacturaCommand. [referencia] es libre
  /// (folio de depósito, id de transacción, etc.), opcional.
  Future<FacturaDto> cobrar(String id, FormaPago formaPago, {String? referencia}) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/facturas/$id/cobrar',
        data: {
          'formaPago': formaPago.toJson(),
          if (referencia != null && referencia.isNotEmpty) 'referencia': referencia,
        },
      );
      return FacturaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Descarga el XML del CFDI ya timbrado (ver FacturasController.ObtenerXml)
  /// — mismo patrón que GuiasService.descargarPdf: se trae completo a
  /// memoria, la pantalla que llama decide qué hacer con los bytes.
  Future<Uint8List> descargarXml(String id) async {
    try {
      final respuesta = await _dio.get<List<int>>(
        '/facturas/$id/xml',
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Descarga la representación impresa (PDF) de la factura ya emitida — ver
  /// FacturasController.ObtenerPdf.
  Future<Uint8List> descargarPdf(String id) async {
    try {
      final respuesta = await _dio.get<List<int>>(
        '/facturas/$id/pdf',
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Cierre de mes: para cada vendedor, consolida en una sola factura al
  /// Mostrador todo lo que siga sin facturar hasta [fechaCorte] (venta de
  /// mostrador y guías con cliente real que nadie facturó a tiempo) — ver
  /// FacturasController.CerrarMes. Manual, exclusivo de Administrador; sin
  /// [fechaCorte] el backend usa la fecha/hora actual.
  Future<List<FacturaDto>> cerrarMes({DateTime? fechaCorte}) async {
    try {
      final respuesta = await _dio.post<List<dynamic>>(
        '/facturas/cerrar-mes',
        data: {if (fechaCorte != null) 'fechaCorte': fechaCorte.toIso8601String()},
      );
      return (respuesta.data ?? []).map((e) => FacturaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final facturasServiceProvider = Provider<FacturasService>((ref) => FacturasService(ref.watch(dioClientProvider).dio));

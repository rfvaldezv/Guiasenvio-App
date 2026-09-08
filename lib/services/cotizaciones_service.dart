import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/cotizacion.dart';
import '../models/opcion_cotizacion.dart';

class CotizarOpcionesRequest {
  const CotizarOpcionesRequest({
    required this.origen,
    required this.destino,
    required this.pesoKg,
    required this.largoCm,
    required this.anchoCm,
    required this.altoCm,
    this.usuarioAgrupadorId,
    this.esMostrador = false,
  });

  final String origen;
  final String destino;
  final double pesoKg;
  final double largoCm;
  final double anchoCm;
  final double altoCm;

  /// El cliente final todavía no se conoce al cotizar (es un dato de
  /// facturación, se captura hasta aceptar) — el precio se resuelve con el
  /// tarifario ligado al vendedor (aquí se manda su propio id) o, en su
  /// defecto, el predeterminado del proveedor.
  final String? usuarioAgrupadorId;

  /// true si quien cotiza es un usuario de rol Mostrador (sin vendedor
  /// ligado): además del predeterminado, el backend también busca el
  /// tarifario de mostrador del proveedor. Los invitados no mandan esto en
  /// true — ellos siempre caen al predeterminado (el más costoso).
  final bool esMostrador;

  Map<String, dynamic> toJson() => {
        'origen': origen,
        'destino': destino,
        'pesoKg': pesoKg,
        'largoCm': largoCm,
        'anchoCm': anchoCm,
        'altoCm': altoCm,
        if (usuarioAgrupadorId != null) 'usuarioAgrupadorId': usuarioAgrupadorId,
        'esMostrador': esMostrador,
      };
}

class CrearCotizacionRequest {
  const CrearCotizacionRequest({
    required this.vendedorId,
    required this.proveedorId,
    required this.cuentaId,
    required this.origen,
    required this.destino,
    required this.pesoKg,
    required this.largoCm,
    required this.anchoCm,
    required this.altoCm,
    this.usuarioAgrupadorId,
    this.esMostrador = false,
    this.paqueteriaSeleccionada,
    this.servicioSeleccionado,
  });

  final String vendedorId;
  final String proveedorId;
  final String cuentaId;
  final String origen;
  final String destino;
  final double pesoKg;
  final double largoCm;
  final double anchoCm;
  final double altoCm;
  final String? usuarioAgrupadorId;
  final bool esMostrador;

  /// Para un agregador multi-paquetería (Manuable): la paquetería puntual
  /// (OpcionCotizacionDto.paqueteriaReal) que el vendedor eligió entre las
  /// varias que esa cuenta ofreció en cotizarOpciones — el backend la guarda
  /// para pedir esa misma al generar la guía real. Null para proveedores de
  /// una sola paquetería, que lo ignoran.
  final String? paqueteriaSeleccionada;

  /// Junto con [paqueteriaSeleccionada]: el nivel de servicio puntual
  /// (OpcionCotizacionDto.servicio) que el vendedor eligió — una misma
  /// paquetería puede tener varios servicios con distinto precio. Null si
  /// el proveedor no distingue nivel de servicio.
  final String? servicioSeleccionado;

  Map<String, dynamic> toJson() => {
        'vendedorId': vendedorId,
        'proveedorId': proveedorId,
        'cuentaId': cuentaId,
        'origen': origen,
        'destino': destino,
        'pesoKg': pesoKg,
        'largoCm': largoCm,
        'anchoCm': anchoCm,
        'altoCm': altoCm,
        if (usuarioAgrupadorId != null) 'usuarioAgrupadorId': usuarioAgrupadorId,
        'esMostrador': esMostrador,
        if (paqueteriaSeleccionada != null) 'paqueteriaSeleccionada': paqueteriaSeleccionada,
        if (servicioSeleccionado != null) 'servicioSeleccionado': servicioSeleccionado,
      };
}

class CotizacionesService {
  CotizacionesService(this._dio);
  final Dio _dio;

  /// Compara el envío contra todas las cuentas activas que logren responder
  /// y regresa las opciones (proveedor + cuenta + precio) para elegir —
  /// todavía no crea ninguna cotización real.
  Future<List<OpcionCotizacionDto>> cotizarOpciones(CotizarOpcionesRequest request) async {
    try {
      final respuesta = await _dio.post<List<dynamic>>('/cotizaciones/opciones', data: request.toJson());
      return (respuesta.data ?? []).map((e) => OpcionCotizacionDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<CotizacionDto> crear(CrearCotizacionRequest request) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/cotizaciones', data: request.toJson());
      return CotizacionDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// El cliente final (dato de facturación) se captura hasta aceptar, no al
  /// cotizar — aquí se manda para que el backend lo asigne y, de paso,
  /// revise si ese cliente en particular tiene su propio tarifario.
  /// [clienteFinalId] null es válido: lo usa un Agente, que nunca elige
  /// cliente — el backend lo resuelve solo a partir del JWT (el Agente ES
  /// el cliente final, ver AceptarCotizacionCommand).
  Future<CotizacionDto> aceptar(String id, String? clienteFinalId) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/cotizaciones/$id/aceptar',
        data: {if (clienteFinalId != null) 'clienteFinalId': clienteFinalId},
      );
      return CotizacionDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> rechazar(String id) async {
    try {
      await _dio.post<dynamic>('/cotizaciones/$id/rechazar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<List<CotizacionDto>> listarPendientes(String vendedorId) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/cotizaciones/pendientes/$vendedorId');
      return respuesta.data!.map((e) => CotizacionDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Panel de Soporte: cotizaciones ya aceptadas por el cliente que nunca
  /// llegaron a convertirse en una guía real (ver
  /// CotizacionesController.ListarAceptadasSinGuia).
  Future<List<CotizacionDto>> listarAceptadasSinGuia() async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/cotizaciones/aceptadas-sin-guia');
      return (respuesta.data ?? []).map((e) => CotizacionDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final cotizacionesServiceProvider =
    Provider<CotizacionesService>((ref) => CotizacionesService(ref.watch(dioClientProvider).dio));

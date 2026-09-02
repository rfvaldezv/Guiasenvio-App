import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/cliente_final.dart';

class RegistrarClienteRequest {
  const RegistrarClienteRequest({
    required this.razonSocial,
    required this.email,
    required this.tipoPago,
    required this.vendedorId,
    this.rfc,
    this.limiteCredito,
  });

  final String razonSocial;
  final String email;
  final TipoPagoCliente tipoPago;
  final String vendedorId;
  final String? rfc;
  final double? limiteCredito;

  Map<String, dynamic> toJson() => {
        'razonSocial': razonSocial,
        'email': email,
        'tipoPago': tipoPago.toJson(),
        'vendedorId': vendedorId,
        if (rfc != null) 'rfc': rfc,
        if (limiteCredito != null) 'limiteCredito': limiteCredito,
      };
}

class ClientesService {
  ClientesService(this._dio);
  final Dio _dio;

  Future<List<ClienteFinalDto>> listarPorVendedor(String vendedorId) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/clientes/por-vendedor/$vendedorId');
      return respuesta.data!.map((e) => ClienteFinalDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Vuelve a consultar un cliente por id — útil para refrescar
  /// tieneTarjetaGuardada/tarjetaMarca/etc. después de gestionar su tarjeta
  /// (ver GestionarMetodoPagoPage) sin tener que recargar toda la lista de
  /// clientes del vendedor.
  Future<ClienteFinalDto> obtenerPorId(String id) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>('/clientes/$id');
      return ClienteFinalDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Buscador de autocompletado por razón social/RFC/email, acotado a
  /// clientes activos y a 25 resultados (ver ClientesController.Buscar) —
  /// para que un Usuario Administrativo con la cachucha Ingresos o
  /// Cobranza encuentre un cliente sin conocer su vendedor de antemano.
  /// [texto] vacío o null trae los primeros clientes activos, para no
  /// dejar el picker vacío al abrirlo.
  Future<List<ClienteFinalDto>> buscar({String? texto}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/clientes/buscar',
        queryParameters: {if (texto != null && texto.isNotEmpty) 'texto': texto},
      );
      return respuesta.data!.map((e) => ClienteFinalDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Reporte de cartera (saldo vs. límite de crédito) — panel de Reportes,
  /// solo Administrador. Sin [vendedorId], regresa la de todos los vendedores.
  Future<List<ClienteCarteraDto>> cartera({String? vendedorId}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/clientes/cartera',
        queryParameters: {if (vendedorId != null) 'vendedorId': vendedorId},
      );
      return (respuesta.data ?? []).map((e) => ClienteCarteraDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ClienteFinalDto> registrar(RegistrarClienteRequest request) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/clientes', data: request.toJson());
      return ClienteFinalDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Registra (o reemplaza) la tarjeta guardada del cliente para el esquema
  /// PagoInmediato (Openpay) — [tokenTarjeta]/[deviceSessionId] vienen del
  /// WebView de Openpay.js (ver TarjetaOpenpayWebView), nunca del número de
  /// tarjeta real. [autorizado] debe venir de una casilla que el cliente
  /// marcó explícitamente (ver ClienteFinal.RegistrarMetodoPago en el
  /// backend, que lo vuelve a exigir como segunda barrera).
  Future<ClienteFinalDto> registrarMetodoPago(
    String clienteFinalId, {
    required String tokenTarjeta,
    required String deviceSessionId,
    required bool autorizado,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/clientes/$clienteFinalId/metodo-pago',
        data: {
          'tokenTarjeta': tokenTarjeta,
          'deviceSessionId': deviceSessionId,
          'autorizado': autorizado,
        },
      );
      return ClienteFinalDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Quita la tarjeta guardada — el cliente siempre puede volver a
  /// registrar una nueva después (ver README, requisito confirmado).
  Future<void> eliminarMetodoPago(String clienteFinalId) async {
    try {
      await _dio.delete<void>('/clientes/$clienteFinalId/metodo-pago');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final clientesServiceProvider = Provider<ClientesService>((ref) => ClientesService(ref.watch(dioClientProvider).dio));

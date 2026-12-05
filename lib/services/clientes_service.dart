import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/cliente_final.dart';
import '../models/servicio_paqueteria.dart';

class RegistrarClienteRequest {
  const RegistrarClienteRequest({
    required this.razonSocial,
    required this.email,
    required this.segmento,
    required this.vendedorId,
    this.rfc,
    this.limiteCredito,
    this.diasCredito,
    this.esOcasional = false,
  });

  final String razonSocial;
  final String email;
  final Segmento segmento;
  final String vendedorId;
  final String? rfc;
  final double? limiteCredito;
  final int? diasCredito;
  final bool esOcasional;

  Map<String, dynamic> toJson() => {
        'razonSocial': razonSocial,
        'email': email,
        'segmento': segmento,
        'vendedorId': vendedorId,
        if (rfc != null) 'rfc': rfc,
        if (limiteCredito != null) 'limiteCredito': limiteCredito,
        if (diasCredito != null) 'diasCredito': diasCredito,
        'esOcasional': esOcasional,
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
  /// tieneTarjetaGuardada/tarjetaMarca/etc. después de gestionar su tarjeta.
  Future<ClienteFinalDto> obtenerPorId(String id) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>('/clientes/$id');
      return ClienteFinalDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Clientes propios + los de todo el equipo (cada Agente a cargo).
  Future<List<ClienteFinalDto>> listarMiEquipo() async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/clientes/mi-equipo');
      return respuesta.data!.map((e) => ClienteFinalDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Buscador de autocompletado por razón social/RFC/email, acotado a
  /// clientes activos y a 25 resultados.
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

  /// Reporte de cartera (saldo vs. límite de crédito) — panel de Reportes.
  Future<List<ClienteCarteraDto>> cartera({
    String? vendedorId,
    bool soloMios = false,
  }) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/clientes/cartera',
        queryParameters: {
          if (vendedorId != null) 'vendedorId': vendedorId,
          if (soloMios) 'soloMios': true,
        },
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

  /// Corrige los datos capturados al dar de alta.
  Future<ClienteFinalDto> actualizar(
    String clienteFinalId, {
    required String razonSocial,
    required String email,
    String? telefono,
    String? rfc,
    String? regimenFiscalReceptor,
    String? usoCfdi,
    String? codigoPostalFiscal,
  }) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/clientes/$clienteFinalId',
        data: {
          'razonSocial': razonSocial,
          'email': email,
          if (telefono != null) 'telefono': telefono,
          if (rfc != null) 'rfc': rfc,
          if (regimenFiscalReceptor != null) 'regimenFiscalReceptor': regimenFiscalReceptor,
          if (usoCfdi != null) 'usoCfdi': usoCfdi,
          if (codigoPostalFiscal != null) 'codigoPostalFiscal': codigoPostalFiscal,
        },
      );
      return ClienteFinalDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Registra (o reemplaza) la tarjeta guardada del cliente para el esquema
  /// PagoInmediato (Openpay).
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

  /// Cambia el segmento comercial del cliente (y, si aplica, su límite/días
  /// de crédito) — ver ActualizarEsquemaPagoCommand en el backend.
  Future<void> cambiarSegmento(
    String clienteFinalId, {
    required Segmento segmento,
    double? limiteCredito,
    int? diasCredito,
  }) async {
    try {
      await _dio.put<void>(
        '/clientes/$clienteFinalId/esquema-pago',
        data: {
          'segmento': segmento,
          'limiteCredito': limiteCredito,
          if (diasCredito != null) 'diasCredito': diasCredito,
        },
      );
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Liga (o quita, con [cuentaId] null) la cuenta exclusiva de este cliente.
  Future<ClienteFinalDto> asignarCuentaExclusiva(String clienteFinalId, {required String? cuentaId}) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/clientes/$clienteFinalId/cuenta-exclusiva',
        data: {'cuentaId': cuentaId},
      );
      return ClienteFinalDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Fija (o quita) el porcentaje de reventa de este cliente.
  Future<ClienteFinalDto> actualizarPorcentajeReventa(String clienteFinalId, {required double? porcentaje}) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/clientes/$clienteFinalId/porcentaje-reventa',
        data: {'porcentaje': porcentaje},
      );
      return ClienteFinalDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// % de utilidad propio del cliente (null lo quita) — Administrador.
  Future<ClienteFinalDto> establecerPorcentajeMargen(String clienteFinalId, {required double? porcentaje}) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/clientes/$clienteFinalId/porcentaje-margen',
        data: {'porcentaje': porcentaje},
      );
      return ClienteFinalDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Quita la tarjeta guardada — el cliente siempre puede volver a
  /// registrar una nueva después.
  Future<void> eliminarMetodoPago(String clienteFinalId) async {
    try {
      await _dio.delete<void>('/clientes/$clienteFinalId/metodo-pago');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Checkout de invitado (ver ClienteFinal.EsOcasional en el backend).
  Future<void> convertirEnRegular(String clienteFinalId) async {
    try {
      await _dio.post<void>('/clientes/$clienteFinalId/convertir-en-regular');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  // ─────────────────────────────────────────────────────────────
  //  Servicios permitidos del cliente (2026-10-05)
  // ─────────────────────────────────────────────────────────────

  /// Lista los servicios permitidos actuales del cliente.
  /// Lista vacía = sin restricción (todos los de su cuenta exclusiva).
  Future<List<String>> listarServiciosPermitidos(String clienteFinalId) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/clientes/$clienteFinalId/servicios-permitidos');
      return (respuesta.data ?? []).map((e) => e as String).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Establece los servicios permitidos del cliente.
  /// Vacío = sin restricción.
  Future<List<String>> establecerServiciosPermitidos(
    String clienteFinalId, {
    required List<String> servicioIds,
  }) async {
    try {
      final respuesta = await _dio.put<List<dynamic>>(
        '/clientes/$clienteFinalId/servicios-permitidos',
        data: {'servicioIds': servicioIds},
      );
      return (respuesta.data ?? []).map((e) => e as String).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Carga los servicios disponibles de una cuenta puntual (para el diálogo
  /// de restricciones). Reusa el service de servicios de paquetería — ver
  /// ServiciosPaqueteriaService. Se expone aquí para no exponer 2 services
  /// al llamador.
  Future<List<ServicioPaqueteriaDto>> listarServiciosDeCuenta(String cuentaId, String proveedorId) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/proveedores/$proveedorId/servicios');
      final servicios = (respuesta.data ?? [])
          .map((e) => ServicioPaqueteriaDto.fromJson(e as Map<String, dynamic>))
          .toList();
      // Filtrar los habilitados (los deshabilitados no se pueden permitir).
      return servicios.where((s) => s.habilitado).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final clientesServiceProvider = Provider<ClientesService>((ref) => ClientesService(ref.watch(dioClientProvider).dio));

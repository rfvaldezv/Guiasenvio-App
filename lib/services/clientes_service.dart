import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/cliente_final.dart';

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

  /// Solo tiene sentido cuando [segmento] es L5 Crédito.
  final int? diasCredito;

  /// Checkout de invitado (ver ClienteFinal.EsOcasional en el backend y
  /// cotizador_page.dart _checkoutInvitado) — true solo cuando este cliente
  /// se está creando al vuelo para cobrar una guía sin cliente seleccionado.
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

  /// Clientes propios + los de todo el equipo (cada Agente a cargo) —
  /// respalda la pantalla "Clientes" para el rol Vendedor (ver
  /// ClientesController.ListarMiEquipo). El vendedor autenticado se resuelve
  /// del JWT en el backend, nunca se manda aquí.
  Future<List<ClienteFinalDto>> listarMiEquipo() async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/clientes/mi-equipo');
      return respuesta.data!.map((e) => ClienteFinalDto.fromJson(e as Map<String, dynamic>)).toList();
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

  /// Corrige los datos capturados al dar de alta (razón social, contacto,
  /// RFC y los 3 datos de CFDI 4.0 del receptor) — nunca el esquema de pago
  /// ni la tarjeta guardada, que tienen sus propias acciones (ver
  /// ActualizarClienteCommand en el backend). El resultado no trae saldo
  /// (siempre null aquí) — si se necesita, vuelve a consultar con
  /// [obtenerPorId] después.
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

  /// Cambia el segmento comercial del cliente (y, si aplica, su límite/días
  /// de crédito) — ver ActualizarEsquemaPagoCommand en el backend. La
  /// respuesta es 204 sin cuerpo, así que quien llame debe volver a
  /// consultar el cliente (ver [obtenerPorId]) para refrescar la UI con el
  /// nuevo segmento.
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

  /// Liga (o quita, con [cuentaId] null) la cuenta exclusiva de este cliente
  /// — ver ClienteFinal.CuentaExclusivaId en el backend. A partir de esto,
  /// aceptar una cotización de este cliente contra otra cuenta se rechaza, y
  /// es lo que usa el generador masivo de guías para saber contra qué cuenta
  /// generar las suyas.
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

  /// Fija (o quita, con [porcentaje] null) el porcentaje de reventa de este
  /// cliente — ver ActualizarPorcentajeReventaCommand en el backend.
  /// Puramente informativo: no afecta el Tarifario/Segmento de este cliente
  /// ni lo que se le factura, solo lo que su propia app usa para sugerirle
  /// un precio de reventa y su utilidad (ver
  /// ClienteFinalDto.calcularPrecioReventa/calcularUtilidadReventa).
  /// % de utilidad propio del cliente (null lo quita) — Administrador. Ver
  /// ClienteFinal.PorcentajeMargenPersonalizado en el backend.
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

  /// Quita la tarjeta guardada — el cliente siempre puede volver a
  /// registrar una nueva después (ver README, requisito confirmado).
  Future<void> eliminarMetodoPago(String clienteFinalId) async {
    try {
      await _dio.delete<void>('/clientes/$clienteFinalId/metodo-pago');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Checkout de invitado (ver ClienteFinal.EsOcasional en el backend): ya
  /// cobrada la guía, el comprador aceptó guardar su tarjeta para la
  /// próxima — este cliente deja de estar oculto del selector normal.
  Future<void> convertirEnRegular(String clienteFinalId) async {
    try {
      await _dio.post<void>('/clientes/$clienteFinalId/convertir-en-regular');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final clientesServiceProvider = Provider<ClientesService>((ref) => ClientesService(ref.watch(dioClientProvider).dio));

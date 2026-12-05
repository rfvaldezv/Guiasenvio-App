import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/guia.dart';
import '../models/cliente_final.dart';
import '../models/ticket.dart';

class GenerarGuiaRequest {
  const GenerarGuiaRequest({
    required this.cotizacionId,
    required this.remitenteNombre,
    required this.remitenteDireccion,
    required this.destinatarioNombre,
    required this.destinatarioDireccion,
    this.remitenteTelefono,
    this.destinatarioTelefono,
    this.remitenteNumeroExterior,
    this.remitenteNumeroInterior,
    this.remitenteColonia,
    this.remitenteCiudad,
    this.remitenteEstado,
    this.remitenteEmail,
    this.destinatarioNumeroExterior,
    this.destinatarioNumeroInterior,
    this.destinatarioColonia,
    this.destinatarioCiudad,
    this.destinatarioEstado,
    this.destinatarioEmail,
    this.contenido,
    this.valorDeclarado,
    this.solicitarRecoleccion = false,
    this.confirmadoSobreprecioExtendida = false,
  });

  final String cotizacionId;
  final String remitenteNombre;
  final String remitenteDireccion;
  final String? remitenteTelefono;
  final String destinatarioNombre;
  final String destinatarioDireccion;
  final String? destinatarioTelefono;
  final String? remitenteNumeroExterior;
  final String? remitenteNumeroInterior;
  final String? remitenteColonia;
  final String? remitenteCiudad;
  final String? remitenteEstado;
  final String? remitenteEmail;
  final String? destinatarioNumeroExterior;
  final String? destinatarioNumeroInterior;
  final String? destinatarioColonia;
  final String? destinatarioCiudad;
  final String? destinatarioEstado;
  final String? destinatarioEmail;
  final String? contenido;
  final double? valorDeclarado;
  final bool solicitarRecoleccion;
  final bool confirmadoSobreprecioExtendida;

  Map<String, dynamic> toJson() => {
        'cotizacionId': cotizacionId,
        'remitenteNombre': remitenteNombre,
        'remitenteDireccion': remitenteDireccion,
        if (remitenteTelefono != null) 'remitenteTelefono': remitenteTelefono,
        if (remitenteNumeroExterior != null) 'remitenteNumeroExterior': remitenteNumeroExterior,
        if (remitenteNumeroInterior != null) 'remitenteNumeroInterior': remitenteNumeroInterior,
        if (remitenteColonia != null) 'remitenteColonia': remitenteColonia,
        if (remitenteCiudad != null) 'remitenteCiudad': remitenteCiudad,
        if (remitenteEstado != null) 'remitenteEstado': remitenteEstado,
        if (remitenteEmail != null) 'remitenteEmail': remitenteEmail,
        'destinatarioNombre': destinatarioNombre,
        'destinatarioDireccion': destinatarioDireccion,
        if (destinatarioTelefono != null) 'destinatarioTelefono': destinatarioTelefono,
        if (destinatarioNumeroExterior != null) 'destinatarioNumeroExterior': destinatarioNumeroExterior,
        if (destinatarioNumeroInterior != null) 'destinatarioNumeroInterior': destinatarioNumeroInterior,
        if (destinatarioColonia != null) 'destinatarioColonia': destinatarioColonia,
        if (destinatarioCiudad != null) 'destinatarioCiudad': destinatarioCiudad,
        if (destinatarioEstado != null) 'destinatarioEstado': destinatarioEstado,
        if (destinatarioEmail != null) 'destinatarioEmail': destinatarioEmail,
        if (contenido != null) 'contenido': contenido,
        if (valorDeclarado != null) 'valorDeclarado': valorDeclarado,
        'solicitarRecoleccion': solicitarRecoleccion,
        if (confirmadoSobreprecioExtendida) 'confirmadoSobreprecioExtendida': true,
      };
}

class GuiasService {
  GuiasService(this._dio);
  final Dio _dio;

  Future<GuiaDto> generar(GenerarGuiaRequest request) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/guias', data: request.toJson());
      return GuiaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<GuiaDto> confirmarPago3ds(GenerarGuiaRequest request, String cargoId) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/guias/confirmar-3ds',
        data: {'datosGuia': request.toJson(), 'cargoId': cargoId},
      );
      return GuiaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<List<GuiaDto>> listarPorVendedor(String vendedorId, {DateTime? desde, DateTime? hasta}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/guias/por-vendedor/$vendedorId',
        queryParameters: {
          if (desde != null) 'desde': desde.toIso8601String(),
          if (hasta != null) 'hasta': hasta.toIso8601String(),
        },
      );
      return respuesta.data!.map((e) => GuiaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<PoolFacturacionDto> poolSinFacturar(String vendedorId) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>('/guias/por-vendedor/$vendedorId/pool-sin-facturar');
      return PoolFacturacionDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<GuiaDto> rastrear(String id) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>('/guias/$id/rastreo');
      return GuiaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Búsqueda de guías con TODOS los filtros (2026-12-04).
  ///
  /// Filtros nuevos respecto a la versión anterior:
  /// - [tipoPago]: PagoInmediato / Prepago / Crédito.
  /// - [soloSinCobro]: solo guías con OpenpayCargoId NULL (para auditar
  ///   fraudes como el de Laura/kenneth).
  /// - [paqueteriaReal]: filtra por paquetería real (Estafeta, FedEx, DHL...).
  Future<List<GuiaDto>> buscar({
    String? texto,
    String? vendedorId,
    EstadoGuia? estado,
    DateTime? desde,
    DateTime? hasta,
    String? clienteFinalId,
    String? proveedorId,
    bool? soloConSolicitudCancelacionPendiente,
    CanalGuia? canal,
    bool soloMios = false,
    TipoPagoCliente? tipoPago,
    bool? soloSinCobro,
    String? paqueteriaReal,
  }) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/guias/buscar',
        queryParameters: {
          if (texto != null && texto.isNotEmpty) 'texto': texto,
          if (vendedorId != null) 'vendedorId': vendedorId,
          if (estado != null) 'estado': estado.toJson(),
          if (desde != null) 'desde': desde.toIso8601String(),
          if (hasta != null) 'hasta': hasta.toIso8601String(),
          if (clienteFinalId != null) 'clienteFinalId': clienteFinalId,
          if (proveedorId != null) 'proveedorId': proveedorId,
          if (soloConSolicitudCancelacionPendiente != null)
            'soloConSolicitudCancelacionPendiente': soloConSolicitudCancelacionPendiente,
          if (canal != null) 'canal': canal.toJson(),
          if (soloMios) 'soloMios': true,
          if (tipoPago != null) 'tipoPago': tipoPago.name,
          if (soloSinCobro != null) 'soloSinCobro': soloSinCobro,
          if (paqueteriaReal != null && paqueteriaReal.isNotEmpty) 'paqueteriaReal': paqueteriaReal,
        },
      );
      return (respuesta.data ?? []).map((e) => GuiaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Cancela una guía (Soporte/Administrador). El backend rechaza la
  /// operación si la guía es de una paquetería que no acepta cancelaciones
  /// (hoy: Estafeta) o si ya está en un estado final.
  Future<GuiaDto> cancelar(
    String id, {
    String? motivo,
    bool reembolsarCliente = false,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/guias/$id/cancelar',
        data: {
          if (motivo != null && motivo.isNotEmpty) 'motivo': motivo,
          'reembolsarCliente': reembolsarCliente,
        },
      );
      return GuiaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<GuiaDto> solicitarCancelacion(String id, {String? motivo}) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/guias/$id/solicitar-cancelacion',
        data: {if (motivo != null && motivo.isNotEmpty) 'motivo': motivo},
      );
      return GuiaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Solicita recolección a domicilio para una guía ya generada. El backend
  /// crea un ticket de categoría "Solicitud de recolección" que Soporte
  /// atiende agendando con la paquetería real (Estafeta, DHL, FedEx...).
  /// Ver ServicioSolicitudRecoleccion en el backend para el flujo completo.
  ///
  /// Devuelve el TicketDto del ticket creado (o lanza ApiException si el
  /// backend rechaza: guía Entregada/Cancelada, o ya hay ticket activo).
  Future<TicketDto> solicitarRecoleccion(String guiaId) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/guias/$guiaId/solicitar-recoleccion');
      return TicketDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<Uint8List> descargarPdf(String id) async {
    try {
      final respuesta = await _dio.get<List<int>>(
        '/guias/$id/pdf',
        options: Options(responseType: ResponseType.bytes),
      );
      return Uint8List.fromList(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<List<GuiaDto>> listarMiEquipo({DateTime? desde, DateTime? hasta}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/guias/mi-equipo',
        queryParameters: {
          if (desde != null) 'desde': desde.toIso8601String(),
          if (hasta != null) 'hasta': hasta.toIso8601String(),
        },
      );
      return respuesta.data!.map((e) => GuiaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final guiasServiceProvider = Provider<GuiasService>((ref) => GuiasService(ref.watch(dioClientProvider).dio));

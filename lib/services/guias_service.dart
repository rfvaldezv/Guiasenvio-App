import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/guia.dart';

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
  });

  final String cotizacionId;
  final String remitenteNombre;
  final String remitenteDireccion;
  final String? remitenteTelefono;
  final String destinatarioNombre;
  final String destinatarioDireccion;
  final String? destinatarioTelefono;

  /// Número exterior, número interior, colonia, ciudad, estado y email: no
  /// todos los proveedores los necesitan (por eso son opcionales aquí
  /// también), pero Ventromoda/Estafeta y Manuable sí los requieren para
  /// generar la guía — si faltan, esa paquetería en particular regresará un
  /// error al generar (Ventromoda puede resolver ciudad/estado solo a partir
  /// del código postal si se dejan vacíos; Manuable no, y además exige
  /// también el email y el teléfono de ambos contactos).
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

  /// Descripción breve del contenido del paquete (algunos proveedores la
  /// requieren en la guía, p. ej. Ventromoda/Estafeta).
  final String? contenido;

  /// Valor declarado del paquete (seguro/aduana) — opcional aquí también,
  /// pero Manuable exige que sea mayor a 0 para generar la guía.
  final double? valorDeclarado;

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

  Future<GuiaDto> rastrear(String id) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>('/guias/$id/rastreo');
      return GuiaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Búsqueda de guías de CUALQUIER vendedor — para el panel de Soporte y
  /// para el reporte de guías del panel de Reportes (ver
  /// GuiasController.Buscar). Cada filtro es opcional; sin ninguno, regresa
  /// las 500 guías más recientes.
  Future<List<GuiaDto>> buscar({
    String? texto,
    String? vendedorId,
    EstadoGuia? estado,
    DateTime? desde,
    DateTime? hasta,
    String? clienteFinalId,
    String? proveedorId,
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
        },
      );
      return (respuesta.data ?? []).map((e) => GuiaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// "Solicitar cancelación" desde Soporte/Administrador — ver
  /// CancelarGuiaCommand para la advertencia de que esto NO cancela nada del
  /// lado del proveedor real, solo el estado interno de la guía.
  Future<GuiaDto> cancelar(String id, {String? motivo}) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/guias/$id/cancelar',
        data: {if (motivo != null && motivo.isNotEmpty) 'motivo': motivo},
      );
      return GuiaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Descarga el PDF de la guía ya generada (ver GuiasController.ObtenerPdf).
  /// Se trae completo a memoria en vez de guardarlo en disco aquí mismo: la
  /// pantalla que lo llama decide qué hacer con los bytes (mostrarlo con
  /// PdfPreview, que además ya trae sus propios botones de imprimir/compartir).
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
}

final guiasServiceProvider = Provider<GuiasService>((ref) => GuiasService(ref.watch(dioClientProvider).dio));

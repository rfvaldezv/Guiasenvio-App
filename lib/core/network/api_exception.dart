import 'dart:convert';

import 'package:dio/dio.dart';

/// Excepción de dominio con un mensaje ya listo para mostrar en la UI,
/// extraído de una respuesta application/problem+json de ASP.NET Core
/// (equivalente a extraerMensajeError() del frontend React original).
class ApiException implements Exception {
  const ApiException(
    this.mensaje, {
    this.statusCode,
    this.erroresPorCampo,
    this.requiere3ds = false,
    this.challengeUrl,
    this.cargoId,
    this.requiereConfirmacionExtendida = false,
    this.precioAnterior,
    this.precioNuevo,
    this.sobreprecio,
    this.detalleExtendida,
  });

  final String mensaje;
  final int? statusCode;
  final Map<String, List<String>>? erroresPorCampo;

  /// Certificación Openpay (2026-09-11): true cuando el backend respondió 402
  /// porque el banco exige 3D Secure antes de cobrar (ver
  /// Openpay3dsRequeridoException/ExceptionHandlingMiddleware en la API). En
  /// ese caso [mensaje] NO es un error para mostrar tal cual — quien capture
  /// este ApiException debe abrir [challengeUrl] en un WebView y, cuando el
  /// banco confirme, reintentar con [cargoId] contra el endpoint
  /// "confirmar-3ds" (ver GuiasService.confirmarPago3ds).
  final bool requiere3ds;
  final String? challengeUrl;
  final String? cargoId;

  /// NUEVO 2026-10-06: true cuando el backend respondió 409 porque el CP de
  /// destino es zona extendida y hay sobreprecio configurado. Quien capture
  /// este ApiException debe mostrar un diálogo con los precios y, si el
  /// usuario acepta, reintentar con `confirmadoSobreprecioExtendida: true`.
  final bool requiereConfirmacionExtendida;
  final double? precioAnterior;
  final double? precioNuevo;
  final double? sobreprecio;
  final String? detalleExtendida;

  @override
  String toString() => mensaje;
}

/// Traduce un DioException (incluyendo respuestas application/problem+json
/// del backend, o errores de red/timeout) a un ApiException con un mensaje
/// legible para mostrar directo en la UI.
ApiException mapearErrorDio(DioException error) {
  Object? data = error.response?.data;
  final int? statusCode = error.response?.statusCode;

  // Cuando la petición se hizo con responseType: bytes (p. ej. descargarPdf
  // en GuiasService), Dio no decodifica el cuerpo de la respuesta de error
  // como texto — lo deja como List<int> crudo. Lo pasamos a String antes de
  // intentar decodificarlo como JSON más abajo, igual que con el caso
  // "String plano" normal.
  if (data is List<int> && data.isNotEmpty) {
    try {
      data = utf8.decode(data);
    } catch (_) {
      // No era texto UTF-8 válido — se deja como está y sigue de largo hasta
      // el mensaje genérico de abajo.
    }
  }

  // Dio solo reconoce automáticamente el content-type "application/json"
  // para decodificar la respuesta; nuestro middleware de errores responde
  // con "application/problem+json" (el estándar de ASP.NET Core para
  // errores), que Dio no detecta como JSON y deja tal cual en `data` como
  // String plano. Lo decodificamos nosotros mismos en ese caso.
  if (data is String && data.isNotEmpty) {
    try {
      data = jsonDecode(data);
    } catch (_) {
      // No era JSON válido (por ejemplo un error HTML de IIS/Kestrel) — se
      // deja como String y sigue de largo hasta el mensaje genérico de abajo.
    }
  }

  if (data is Map<String, dynamic>) {
    final erroresRaw = data['errors'];
    if (erroresRaw is Map<String, dynamic>) {
      final erroresPorCampo = erroresRaw.map<String, List<String>>(
        (clave, valor) => MapEntry(clave, (valor as List).map((e) => e.toString()).toList()),
      );
      final mensaje = erroresPorCampo.values.expand((lista) => lista).join(' ');
      if (mensaje.isNotEmpty) {
        return ApiException(mensaje, statusCode: statusCode, erroresPorCampo: erroresPorCampo);
      }
    }

    // ═══════════════════════════════════════════════════════════════
    // NUEVO 2026-10-06: 409 con requiereConfirmacionExtendida = true.
    // ═══════════════════════════════════════════════════════════════
    if (data['requiereConfirmacionExtendida'] == true) {
      return ApiException(
        (data['title'] as String?) ?? 'Esta ruta requiere un sobreprecio.',
        statusCode: statusCode,
        requiereConfirmacionExtendida: true,
        precioAnterior: _toDouble(data['precioAnterior']),
        precioNuevo: _toDouble(data['precioNuevo']),
        sobreprecio: _toDouble(data['sobreprecio']),
        detalleExtendida: data['detalle'] as String?,
      );
    }

    final titulo = data['title'];
    if (titulo is String && titulo.isNotEmpty) {
      if (statusCode == 402 && data['requiere3ds'] == true) {
        return ApiException(
          titulo,
          statusCode: statusCode,
          requiere3ds: true,
          challengeUrl: data['challengeUrl'] as String?,
          cargoId: data['cargoId'] as String?,
        );
      }
      return ApiException(titulo, statusCode: statusCode);
    }
  }

  if (error.type == DioExceptionType.connectionTimeout ||
      error.type == DioExceptionType.receiveTimeout ||
      error.type == DioExceptionType.connectionError) {
    return const ApiException('No se pudo conectar con el servidor. Revisa tu conexión e inténtalo de nuevo.');
  }

  return ApiException(error.message ?? 'Ocurrió un error inesperado. Intenta de nuevo.', statusCode: statusCode);
}

/// Convierte un valor JSON (num, string numérico o null) a double?.
double? _toDouble(Object? value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

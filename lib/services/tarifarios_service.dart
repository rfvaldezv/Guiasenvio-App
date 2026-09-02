import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/tarifario.dart';

class CrearTarifarioRequest {
  const CrearTarifarioRequest({
    required this.nombre,
    required this.proveedorId,
    required this.cuentaId,
    required this.esPredeterminado,
    required this.esMostrador,
    required this.vigenciaInicio,
    this.clienteFinalId,
    this.usuarioAgrupadorId,
    this.porcentajeMargen,
  });

  final String nombre;
  final String proveedorId;

  /// Obligatoria: el tarifario aplica a una cuenta puntual del proveedor, no
  /// a "todas las cuentas" — dos cuentas del mismo proveedor pueden tener
  /// condiciones negociadas distintas (ver Tarifario.CuentaId en el backend).
  final String cuentaId;
  final String? clienteFinalId;
  final String? usuarioAgrupadorId;
  final bool esPredeterminado;
  final bool esMostrador;
  final DateTime vigenciaInicio;

  /// Opcional: porcentaje que se suma al costo del proveedor cuando el envío
  /// no cae en ningún rango de este tarifario — ver Tarifario.PorcentajeMargen.
  final double? porcentajeMargen;

  Map<String, dynamic> toJson() => {
        'nombre': nombre,
        'proveedorId': proveedorId,
        'cuentaId': cuentaId,
        if (clienteFinalId != null) 'clienteFinalId': clienteFinalId,
        if (usuarioAgrupadorId != null) 'usuarioAgrupadorId': usuarioAgrupadorId,
        'esPredeterminado': esPredeterminado,
        'esMostrador': esMostrador,
        'vigenciaInicio': vigenciaInicio.toIso8601String(),
        if (porcentajeMargen != null) 'porcentajeMargen': porcentajeMargen,
      };
}

class ActualizarTarifarioRequest {
  const ActualizarTarifarioRequest({required this.nombre, this.porcentajeMargen});

  final String nombre;

  /// Reemplaza siempre el valor completo (igual que RangoTarifa.Actualizar):
  /// null quita el margen configurado, no significa "no tocar".
  final double? porcentajeMargen;

  Map<String, dynamic> toJson() => {'nombre': nombre, 'porcentajeMargen': porcentajeMargen};
}

class AgregarRangoTarifaRequest {
  const AgregarRangoTarifaRequest({
    required this.pesoDesdeKg,
    required this.pesoHastaKg,
    required this.precio,
    this.origen,
    this.destino,
    this.largoMaximoCm,
    this.anchoMaximoCm,
    this.altoMaximoCm,
  });

  final double pesoDesdeKg;
  final double pesoHastaKg;
  final double precio;
  final String? origen;
  final String? destino;
  final double? largoMaximoCm;
  final double? anchoMaximoCm;
  final double? altoMaximoCm;

  Map<String, dynamic> toJson() => {
        'pesoDesdeKg': pesoDesdeKg,
        'pesoHastaKg': pesoHastaKg,
        'precio': precio,
        if (origen != null) 'origen': origen,
        if (destino != null) 'destino': destino,
        if (largoMaximoCm != null) 'largoMaximoCm': largoMaximoCm,
        if (anchoMaximoCm != null) 'anchoMaximoCm': anchoMaximoCm,
        if (altoMaximoCm != null) 'altoMaximoCm': altoMaximoCm,
      };
}

/// Mismos campos que [AgregarRangoTarifaRequest] — se editan todos juntos
/// (ver RangoTarifa.Actualizar, en el dominio).
class ActualizarRangoTarifaRequest {
  const ActualizarRangoTarifaRequest({
    required this.pesoDesdeKg,
    required this.pesoHastaKg,
    required this.precio,
    this.origen,
    this.destino,
    this.largoMaximoCm,
    this.anchoMaximoCm,
    this.altoMaximoCm,
  });

  final double pesoDesdeKg;
  final double pesoHastaKg;
  final double precio;
  final String? origen;
  final String? destino;
  final double? largoMaximoCm;
  final double? anchoMaximoCm;
  final double? altoMaximoCm;

  Map<String, dynamic> toJson() => {
        'pesoDesdeKg': pesoDesdeKg,
        'pesoHastaKg': pesoHastaKg,
        'precio': precio,
        if (origen != null) 'origen': origen,
        if (destino != null) 'destino': destino,
        if (largoMaximoCm != null) 'largoMaximoCm': largoMaximoCm,
        if (anchoMaximoCm != null) 'anchoMaximoCm': anchoMaximoCm,
        if (altoMaximoCm != null) 'altoMaximoCm': altoMaximoCm,
      };
}

class TarifariosService {
  TarifariosService(this._dio);
  final Dio _dio;

  Future<List<TarifarioDto>> listarPorCuenta(String cuentaId) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/tarifarios/por-cuenta/$cuentaId');
      return respuesta.data!.map((e) => TarifarioDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<TarifarioDto> crear(CrearTarifarioRequest request) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/tarifarios', data: request.toJson());
      return TarifarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> agregarRango(String tarifarioId, AgregarRangoTarifaRequest request) async {
    try {
      await _dio.post<dynamic>('/tarifarios/$tarifarioId/rangos', data: request.toJson());
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<TarifarioDto> actualizar(String id, ActualizarTarifarioRequest request) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>('/tarifarios/$id', data: request.toJson());
      return TarifarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> desactivar(String id) async {
    try {
      await _dio.post<void>('/tarifarios/$id/desactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> reactivar(String id) async {
    try {
      await _dio.post<void>('/tarifarios/$id/reactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<RangoTarifaDto> actualizarRango(String tarifarioId, String rangoId, ActualizarRangoTarifaRequest request) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/tarifarios/$tarifarioId/rangos/$rangoId',
        data: request.toJson(),
      );
      return RangoTarifaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Reporte de alerta: tarifarios activos (de cualquier proveedor) sin
  /// rangos ni porcentaje de margen — panel de Reportes.
  Future<List<TarifarioDto>> sinPrecioConfigurado() async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/tarifarios/sin-precio-configurado');
      return (respuesta.data ?? []).map((e) => TarifarioDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> eliminarRango(String tarifarioId, String rangoId) async {
    try {
      await _dio.delete<void>('/tarifarios/$tarifarioId/rangos/$rangoId');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final tarifariosServiceProvider =
    Provider<TarifariosService>((ref) => TarifariosService(ref.watch(dioClientProvider).dio));

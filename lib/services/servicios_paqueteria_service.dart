import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/servicio_paqueteria.dart';

/// Cliente del catálogo de servicios de paquetería (2026-10-05).
///
/// Endpoints:
///   GET    /api/proveedores/{id}/servicios
///   POST   /api/proveedores/{id}/servicios/sincronizar
///   PUT    /api/proveedores/servicios/{servicioId}/habilitar?habilitado=true
///   PUT    /api/proveedores/{id}/cuentas/{cuentaId}/servicios
///   GET    /api/clientes/{id}/servicios-permitidos
///   PUT    /api/clientes/{id}/servicios-permitidos
class ServiciosPaqueteriaService {
  ServiciosPaqueteriaService(this._dio);
  final Dio _dio;

  /// Lista TODOS los servicios del proveedor (habilitados o no) —
  /// para el panel de administración.
  Future<List<ServicioPaqueteriaDto>> listarPorProveedor(String proveedorId) async {
    try {
      final r = await _dio.get<List<dynamic>>('/proveedores/$proveedorId/servicios');
      return (r.data ?? []).map((e) => ServicioPaqueteriaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Sincroniza el catálogo consultando el adapter del proveedor.
  Future<List<ServicioPaqueteriaDto>> sincronizar(String proveedorId) async {
    try {
      final r = await _dio.post<List<dynamic>>('/proveedores/$proveedorId/servicios/sincronizar');
      return (r.data ?? []).map((e) => ServicioPaqueteriaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Prende/apaga un servicio puntual.
  Future<ServicioPaqueteriaDto> habilitar(String servicioId, {required bool habilitado}) async {
    try {
      final r = await _dio.put<Map<String, dynamic>>(
        '/proveedores/servicios/$servicioId/habilitar',
        queryParameters: {'habilitado': habilitado},
      );
      return ServicioPaqueteriaDto.fromJson(r.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Establece los servicios permitidos para una cuenta puntual.
  /// Vacío = sin restricción (todos los del proveedor).
  Future<List<String>> establecerServiciosDeCuenta(
    String proveedorId,
    String cuentaId, {
    required List<String> servicioIds,
  }) async {
    try {
      final r = await _dio.put<List<dynamic>>(
        '/proveedores/$proveedorId/cuentas/$cuentaId/servicios',
        data: {'servicioIds': servicioIds},
      );
      return (r.data ?? []).map((e) => e as String).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Lista los servicios permitidos actuales de un cliente.
  /// Lista vacía = sin restricción.
  Future<List<String>> listarServiciosPermitidosDeCliente(String clienteId) async {
    try {
      final r = await _dio.get<List<dynamic>>('/clientes/$clienteId/servicios-permitidos');
      return (r.data ?? []).map((e) => e as String).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Establece los servicios permitidos de un cliente.
  /// Vacío = sin restricción.
  Future<List<String>> establecerServiciosDeCliente(
    String clienteId, {
    required List<String> servicioIds,
  }) async {
    try {
      final r = await _dio.put<List<dynamic>>(
        '/clientes/$clienteId/servicios-permitidos',
        data: {'servicioIds': servicioIds},
      );
      return (r.data ?? []).map((e) => e as String).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final serviciosPaqueteriaServiceProvider =
    Provider<ServiciosPaqueteriaService>((ref) => ServiciosPaqueteriaService(ref.watch(dioClientProvider).dio));

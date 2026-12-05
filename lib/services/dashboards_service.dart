import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/dashboard.dart';

/// Alcance del dashboard del Vendedor (2026-10-02): "Solo míos" vs "Todo mi
/// equipo" — mismo toggle que ya usan Mis Guías, Mis Facturas y Cancelaciones.
enum ScopeDashboard {
  mio,
  equipo;

  String toJson() => switch (this) {
        ScopeDashboard.mio => 'Mio',
        ScopeDashboard.equipo => 'Equipo',
      };
}

/// Los 3 dashboards con gráficas/semáforos/comparación por periodo — ver
/// DashboardsController en el backend. Ninguno recibe ningún id por
/// defecto: el usuario se resuelve del JWT (autoservicio).
///
/// Excepción: `administrador()` acepta un `vendedorId` opcional (2026-10-05)
/// para que un Admin pueda "ver como vendedor" — ver el dropdown "Ver como:"
/// en /admin/dashboard.
class DashboardsService {
  DashboardsService(this._dio);
  final Dio _dio;

  /// Dashboard de Administrador. Si [vendedorId] viene, se acota a ese
  /// vendedor + su equipo (scope piramidal) — útil para que el Admin
  /// audite/soporte sin loguearse como el vendedor.
  Future<DashboardAdministradorDto> administrador(
    PeriodoDashboard periodo, {
    String? vendedorId,
  }) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>(
        '/dashboards/administrador',
        queryParameters: {
          'periodo': periodo.toJson(),
          if (vendedorId != null) 'vendedorId': vendedorId,
        },
      );
      return DashboardAdministradorDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Dashboard del Vendedor con toggle "Solo míos / Todo mi equipo"
  /// (2026-10-02). El [scope] controla si se suma solo la actividad del
  /// vendedor autenticado ([ScopeDashboard.mio]) o la de él + todo su equipo
  /// ([ScopeDashboard.equipo], default histórico).
  Future<DashboardVendedorDto> vendedor(
    PeriodoDashboard periodo, {
    ScopeDashboard scope = ScopeDashboard.equipo,
  }) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>(
        '/dashboards/vendedor',
        queryParameters: {
          'periodo': periodo.toJson(),
          'scope': scope.toJson(),
        },
      );
      return DashboardVendedorDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<MiDashboardDto> miDashboard(PeriodoDashboard periodo) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>(
        '/dashboards/mi-dashboard',
        queryParameters: {'periodo': periodo.toJson()},
      );
      return MiDashboardDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final dashboardsServiceProvider =
    Provider<DashboardsService>((ref) => DashboardsService(ref.watch(dioClientProvider).dio));

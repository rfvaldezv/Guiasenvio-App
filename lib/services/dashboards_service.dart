import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/dashboard.dart';

/// Los 3 dashboards con gráficas/semáforos/comparación por periodo — ver
/// DashboardsController en el backend. Ninguno recibe ningún id: el usuario
/// se resuelve del JWT del lado del backend (autoservicio), igual que
/// "Mi equipo"/"Mi perfil".
class DashboardsService {
  DashboardsService(this._dio);
  final Dio _dio;

  Future<DashboardAdministradorDto> administrador(PeriodoDashboard periodo) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>(
        '/dashboards/administrador',
        queryParameters: {'periodo': periodo.toJson()},
      );
      return DashboardAdministradorDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<DashboardVendedorDto> vendedor(PeriodoDashboard periodo) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>(
        '/dashboards/vendedor',
        queryParameters: {'periodo': periodo.toJson()},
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

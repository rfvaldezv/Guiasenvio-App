import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/dashboard.dart';
import '../models/sla_dashboard.dart';

/// Cliente del dashboard de SLA (2026-10-03) — ver DashboardsController en
/// el backend.
class SlaService {
  SlaService(this._dio);
  final Dio _dio;

  /// Dashboard de SLA con scope piramidal.
  /// [soloMios] controla si se acota al usuario (true) o a él + equipo (false).
  /// El backend ignora [soloMios] para roles globales (Admin/Admin/Soporte).
  Future<SlaDashboardDto> dashboard({
    required PeriodoDashboard periodo,
    bool soloMios = false,
  }) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>(
        '/dashboards/sla',
        queryParameters: {
          'periodo': periodo.toJson(),
          if (soloMios) 'soloMios': true,
        },
      );
      return SlaDashboardDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Actualiza la configuración global del SLA. Solo Administrador.
  Future<SlaConfiguracionDto> actualizarConfiguracion({
    required double maxPorcentajeIncidencias,
    required double umbralAmarillo,
    required int maxHorasPrimeraRespuesta,
    required int maxHorasResolucion,
  }) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/dashboards/sla/configuracion',
        data: {
          'maxPorcentajeIncidencias': maxPorcentajeIncidencias,
          'umbralAmarillo': umbralAmarillo,
          'maxHorasPrimeraRespuesta': maxHorasPrimeraRespuesta,
          'maxHorasResolucion': maxHorasResolucion,
        },
      );
      return SlaConfiguracionDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final slaServiceProvider = Provider<SlaService>((ref) => SlaService(ref.watch(dioClientProvider).dio));

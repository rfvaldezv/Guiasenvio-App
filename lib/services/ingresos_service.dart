import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/ingreso_externo.dart';

/// Cliente de IngresosController: registro de dinero que llega por un medio
/// distinto a la pasarela de la app (transferencia, depósito, cheque,
/// efectivo). Módulo delegable a un Usuario Administrativo con la cachucha
/// Ingresos (ver PermisoAdministrativo) — Administrador siempre tiene
/// acceso también. Quién registra el ingreso lo toma el backend del JWT,
/// nunca se manda en el cuerpo de la request.
class IngresosService {
  IngresosService(this._dio);
  final Dio _dio;

  Future<IngresoExternoDto> registrar({
    required String clienteFinalId,
    required double monto,
    required DateTime fechaIngreso,
    required MedioIngresoExterno medioPago,
    String? referencia,
    String? comentario,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/ingresos',
        data: {
          'clienteFinalId': clienteFinalId,
          'monto': monto,
          'fechaIngreso': fechaIngreso.toIso8601String(),
          'medioPago': medioPago.toJson(),
          if (referencia != null) 'referencia': referencia,
          if (comentario != null) 'comentario': comentario,
        },
      );
      return IngresoExternoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Sin [clienteFinalId] trae todos los ingresos registrados.
  Future<List<IngresoExternoDto>> listar({String? clienteFinalId}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/ingresos',
        queryParameters: {if (clienteFinalId != null) 'clienteFinalId': clienteFinalId},
      );
      return respuesta.data!.map((e) => IngresoExternoDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final ingresosServiceProvider = Provider<IngresosService>((ref) => IngresosService(ref.watch(dioClientProvider).dio));

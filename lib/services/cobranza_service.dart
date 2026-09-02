import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/gestion_cobranza.dart';

/// Cliente de CobranzaController: dashboard de cartera vencida y bitácora
/// de gestiones de cobro. Módulo delegable a un Usuario Administrativo con
/// la cachucha Cobranza (ver PermisoAdministrativo) — Administrador
/// siempre tiene acceso también. Quién registra la gestión lo toma el
/// backend del JWT, nunca se manda en el cuerpo de la request.
class CobranzaService {
  CobranzaService(this._dio);
  final Dio _dio;

  /// Dashboard: solo los clientes de Crédito que sí tienen algo vencido.
  Future<List<SaldoVencidoClienteDto>> listarSaldosVencidos() async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/cobranza/saldos-vencidos');
      return respuesta.data!.map((e) => SaldoVencidoClienteDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<GestionCobranzaDto> registrarGestion({
    required String clienteFinalId,
    required DateTime fechaGestion,
    required TipoContactoCobranza tipoContacto,
    required ResultadoGestionCobranza resultado,
    DateTime? fechaPromesaPago,
    String? comentario,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/cobranza/gestiones',
        data: {
          'clienteFinalId': clienteFinalId,
          'fechaGestion': fechaGestion.toIso8601String(),
          'tipoContacto': tipoContacto.toJson(),
          'resultado': resultado.toJson(),
          if (fechaPromesaPago != null) 'fechaPromesaPago': fechaPromesaPago.toIso8601String(),
          if (comentario != null) 'comentario': comentario,
        },
      );
      return GestionCobranzaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Sin [clienteFinalId] trae la bitácora completa.
  Future<List<GestionCobranzaDto>> listarGestiones({String? clienteFinalId}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/cobranza/gestiones',
        queryParameters: {if (clienteFinalId != null) 'clienteFinalId': clienteFinalId},
      );
      return respuesta.data!.map((e) => GestionCobranzaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final cobranzaServiceProvider = Provider<CobranzaService>((ref) => CobranzaService(ref.watch(dioClientProvider).dio));

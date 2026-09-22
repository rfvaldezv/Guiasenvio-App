import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/movimiento_caja.dart';

/// Cliente de ConciliacionBancariaController: vista consolidada de "cuenta
/// corriente ampliada" (Fase 4) — todo cargo y abono de cualquier esquema de
/// pago (crédito, prepago, pago inmediato, mostrador, factura cobrada) en un
/// solo lugar, filtrable. Un Vendedor/Agente/Mostrador solo puede ver lo
/// suyo (el backend se lo fuerza aunque no mande vendedorId); Administrador
/// y Soporte pueden ver cualquiera o sin acotar.
class ConciliacionBancariaService {
  ConciliacionBancariaService(this._dio);
  final Dio _dio;

  Future<List<MovimientoCajaDto>> buscarMovimientos({
    String? clienteFinalId,
    String? vendedorId,
    NaturalezaMovimientoCaja? naturaleza,
    TipoMovimientoCaja? tipo,
    DateTime? desde,
    DateTime? hasta,
  }) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/conciliacion-bancaria/movimientos',
        queryParameters: {
          if (clienteFinalId != null) 'clienteFinalId': clienteFinalId,
          if (vendedorId != null) 'vendedorId': vendedorId,
          if (naturaleza != null) 'naturaleza': naturaleza.toJson(),
          if (tipo != null) 'tipo': tipo.toJson(),
          if (desde != null) 'desde': desde.toIso8601String(),
          if (hasta != null) 'hasta': hasta.toIso8601String(),
        },
      );
      return (respuesta.data ?? []).map((e) => MovimientoCajaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final conciliacionBancariaServiceProvider =
    Provider<ConciliacionBancariaService>((ref) => ConciliacionBancariaService(ref.watch(dioClientProvider).dio));

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/proveedor.dart';

class RegistrarProveedorRequest {
  const RegistrarProveedorRequest({
    required this.nombre,
    required this.codigo,
    required this.tipoIntegracion,
  });

  final String nombre;
  final String codigo;
  final TipoIntegracionProveedor tipoIntegracion;

  Map<String, dynamic> toJson() => {
        'nombre': nombre,
        'codigo': codigo,
        'tipoIntegracion': tipoIntegracion.toJson(),
      };
}

class ActualizarProveedorRequest {
  const ActualizarProveedorRequest({
    required this.nombre,
    required this.codigo,
    required this.tipoIntegracion,
  });

  final String nombre;
  final String codigo;
  final TipoIntegracionProveedor tipoIntegracion;

  Map<String, dynamic> toJson() => {
        'nombre': nombre,
        'codigo': codigo,
        'tipoIntegracion': tipoIntegracion.toJson(),
      };
}

class AgregarCuentaRequest {
  const AgregarCuentaRequest({
    required this.alias,
    required this.numeroCuenta,
    this.credencialesReferencia,
  });

  final String alias;
  final String numeroCuenta;
  final String? credencialesReferencia;

  Map<String, dynamic> toJson() => {
        'alias': alias,
        'numeroCuenta': numeroCuenta,
        if (credencialesReferencia != null) 'credencialesReferencia': credencialesReferencia,
      };
}

class ActualizarCuentaRequest {
  const ActualizarCuentaRequest({required this.alias, required this.numeroCuenta});

  final String alias;
  final String numeroCuenta;

  Map<String, dynamic> toJson() => {'alias': alias, 'numeroCuenta': numeroCuenta};
}

/// Reemplaza las credenciales de proveedor de una cuenta — nunca se regresan
/// en texto plano (ver [CuentaDto.tieneCredenciales]), así que esta es la
/// única forma de corregirlas una vez guardadas.
class ActualizarCredencialesCuentaRequest {
  const ActualizarCredencialesCuentaRequest({required this.credencialesReferencia});

  final String credencialesReferencia;

  Map<String, dynamic> toJson() => {'credencialesReferencia': credencialesReferencia};
}

class ProveedoresService {
  ProveedoresService(this._dio);
  final Dio _dio;

  Future<List<ProveedorDto>> listar({bool soloActivos = true}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/proveedores',
        queryParameters: {'soloActivos': soloActivos},
      );
      return respuesta.data!.map((e) => ProveedorDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ProveedorDto> obtener(String id) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>('/proveedores/$id');
      return ProveedorDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ProveedorDto> registrar(RegistrarProveedorRequest request) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/proveedores', data: request.toJson());
      return ProveedorDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<CuentaDto> agregarCuenta(String proveedorId, AgregarCuentaRequest request) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/proveedores/$proveedorId/cuentas',
        data: request.toJson(),
      );
      return CuentaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ProveedorDto> actualizar(String id, ActualizarProveedorRequest request) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>('/proveedores/$id', data: request.toJson());
      return ProveedorDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> desactivar(String id) async {
    try {
      await _dio.post<void>('/proveedores/$id/desactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> reactivar(String id) async {
    try {
      await _dio.post<void>('/proveedores/$id/reactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Ver Proveedor.SoportaRecoleccion en el backend.
  Future<void> establecerSoportaRecoleccion(String id, bool soporta) async {
    try {
      await _dio.post<void>('/proveedores/$id/soporta-recoleccion', data: {'soporta': soporta});
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Ver Cuenta.ModoCosteo en el backend. Pasar a matriz exige que la cuenta
  /// ya tenga una matriz de costos vigente (el backend lo valida).
  Future<CuentaDto> establecerModoCosteo(String proveedorId, String cuentaId, ModoCosteo modo) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/proveedores/$proveedorId/cuentas/$cuentaId/modo-costeo',
        data: {'modo': modo.toJson()},
      );
      return CuentaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Ver Proveedor.FactorVolumetrico en el backend (1000–10000; 5000 estándar).
  Future<void> establecerFactorVolumetrico(String id, int factor) async {
    try {
      await _dio.post<void>('/proveedores/$id/factor-volumetrico', data: {'factor': factor});
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<CuentaDto> actualizarCuenta(String proveedorId, String cuentaId, ActualizarCuentaRequest request) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/proveedores/$proveedorId/cuentas/$cuentaId',
        data: request.toJson(),
      );
      return CuentaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<CuentaDto> actualizarCredencialesCuenta(
    String proveedorId,
    String cuentaId,
    ActualizarCredencialesCuentaRequest request,
  ) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/proveedores/$proveedorId/cuentas/$cuentaId/credenciales',
        data: request.toJson(),
      );
      return CuentaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> desactivarCuenta(String proveedorId, String cuentaId) async {
    try {
      await _dio.post<void>('/proveedores/$proveedorId/cuentas/$cuentaId/desactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> reactivarCuenta(String proveedorId, String cuentaId) async {
    try {
      await _dio.post<void>('/proveedores/$proveedorId/cuentas/$cuentaId/reactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final proveedoresServiceProvider =
    Provider<ProveedoresService>((ref) => ProveedoresService(ref.watch(dioClientProvider).dio));

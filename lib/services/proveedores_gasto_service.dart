import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/proveedor_gasto.dart';

class RegistrarProveedorGastoRequest {
  const RegistrarProveedorGastoRequest({
    required this.razonSocial,
    this.rfc,
    this.contacto,
    this.telefono,
    this.email,
  });

  final String razonSocial;
  final String? rfc;
  final String? contacto;
  final String? telefono;
  final String? email;

  Map<String, dynamic> toJson() => {
        'razonSocial': razonSocial,
        if (rfc != null) 'rfc': rfc,
        if (contacto != null) 'contacto': contacto,
        if (telefono != null) 'telefono': telefono,
        if (email != null) 'email': email,
      };
}

/// Un archivo ya elegido por el usuario (ver FilePicker en el diálogo de
/// registro) — bytes en memoria + nombre original, para armar el
/// multipart/form-data sin depender de tener una ruta de archivo real
/// (necesario en Web).
class ArchivoSeleccionado {
  const ArchivoSeleccionado({required this.bytes, required this.nombre});
  final Uint8List bytes;
  final String nombre;
}

/// Cliente de ProveedoresGastoController: catálogo de proveedores de gasto
/// (cuentas por pagar de la empresa) y auditoría de sus soportes de gasto.
/// Módulo delegable a un Usuario Administrativo con la cachucha
/// ProveedoresGasto (ver PermisoAdministrativo) — Administrador siempre
/// tiene acceso también.
class ProveedoresGastoService {
  ProveedoresGastoService(this._dio);
  final Dio _dio;

  // --- Catálogo de proveedores ---------------------------------------

  Future<List<ProveedorGastoDto>> listarProveedores({bool soloActivos = true}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/proveedoresgasto',
        queryParameters: {'soloActivos': soloActivos},
      );
      return respuesta.data!.map((e) => ProveedorGastoDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ProveedorGastoDto> registrarProveedor(RegistrarProveedorGastoRequest request) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>('/proveedoresgasto', data: request.toJson());
      return ProveedorGastoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<ProveedorGastoDto> actualizarProveedor(String id, RegistrarProveedorGastoRequest request) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>('/proveedoresgasto/$id', data: request.toJson());
      return ProveedorGastoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> desactivarProveedor(String id) async {
    try {
      await _dio.post<void>('/proveedoresgasto/$id/desactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<void> reactivarProveedor(String id) async {
    try {
      await _dio.post<void>('/proveedoresgasto/$id/reactivar');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  // --- Soportes de gasto -----------------------------------------------

  /// multipart/form-data porque incluye el archivo del comprobante (ver
  /// ProveedoresGastoController.RegistrarSoporte).
  Future<SoporteGastoDto> registrarSoporte({
    required String proveedorGastoId,
    required String concepto,
    required double monto,
    required DateTime fechaEmision,
    required String categoria,
    required ArchivoSeleccionado archivo,
  }) async {
    try {
      final formData = FormData.fromMap({
        'ProveedorGastoId': proveedorGastoId,
        'Concepto': concepto,
        'Monto': monto,
        'FechaEmision': fechaEmision.toIso8601String(),
        'Categoria': categoria,
        'Archivo': MultipartFile.fromBytes(archivo.bytes, filename: archivo.nombre),
      });
      final respuesta = await _dio.post<Map<String, dynamic>>('/proveedoresgasto/soportes', data: formData);
      return SoporteGastoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Ambos filtros son opcionales y combinables — p. ej. la cola de
  /// auditoría filtra por estado == pendiente.
  Future<List<SoporteGastoDto>> listarSoportes({String? proveedorGastoId, EstadoSoporteGasto? estado}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/proveedoresgasto/soportes',
        queryParameters: {
          if (proveedorGastoId != null) 'proveedorGastoId': proveedorGastoId,
          if (estado != null) 'estado': estado.toJson(),
        },
      );
      return respuesta.data!.map((e) => SoporteGastoDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<SoporteGastoDto> aprobarSoporte(String id, {String? comentario}) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/proveedoresgasto/soportes/$id/aprobar',
        data: {if (comentario != null) 'comentario': comentario},
      );
      return SoporteGastoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<SoporteGastoDto> rechazarSoporte(String id, {String? comentario}) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/proveedoresgasto/soportes/$id/rechazar',
        data: {if (comentario != null) 'comentario': comentario},
      );
      return SoporteGastoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<SoporteGastoDto> pagarSoporte(String id, {String? referenciaPago}) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/proveedoresgasto/soportes/$id/pagar',
        data: {if (referenciaPago != null) 'referenciaPago': referenciaPago},
      );
      return SoporteGastoDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final proveedoresGastoServiceProvider =
    Provider<ProveedoresGastoService>((ref) => ProveedoresGastoService(ref.watch(dioClientProvider).dio));

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/empresa.dart';

class GuardarEmpresaRequest {
  const GuardarEmpresaRequest({
    required this.nombreComercial,
    required this.razonSocial,
    required this.rfc,
    required this.regimenFiscal,
    required this.calle,
    required this.ciudad,
    required this.estado,
    required this.codigoPostal,
    this.numeroExterior,
    this.numeroInterior,
    this.colonia,
    this.telefono,
    this.email,
  });

  final String nombreComercial;
  final String razonSocial;
  final String rfc;
  final String regimenFiscal;
  final String calle;
  final String ciudad;
  final String estado;
  final String codigoPostal;
  final String? numeroExterior;
  final String? numeroInterior;
  final String? colonia;
  final String? telefono;
  final String? email;

  Map<String, dynamic> toJson() => {
        'nombreComercial': nombreComercial,
        'razonSocial': razonSocial,
        'rfc': rfc,
        'regimenFiscal': regimenFiscal,
        'calle': calle,
        'ciudad': ciudad,
        'estado': estado,
        'codigoPostal': codigoPostal,
        'numeroExterior': numeroExterior,
        'numeroInterior': numeroInterior,
        'colonia': colonia,
        'telefono': telefono,
        'email': email,
      };
}

/// Reemplaza la contraseña del CSD — nunca se regresa en texto plano (ver
/// [EmpresaDto.tieneCsdConfigurado]), así que este es el único lugar para
/// corregirla una vez guardada.
class ActualizarPasswordCsdRequest {
  const ActualizarPasswordCsdRequest({required this.passwordCsd});

  final String passwordCsd;

  Map<String, dynamic> toJson() => {'passwordCsd': passwordCsd};
}

class EmpresaService {
  EmpresaService(this._dio);
  final Dio _dio;

  /// Null si todavía no se ha capturado el catálogo de empresa.
  Future<EmpresaDto?> obtener() async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>?>('/empresa');
      final data = respuesta.data;
      return data == null ? null : EmpresaDto.fromJson(data);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<EmpresaDto> guardar(GuardarEmpresaRequest request) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>('/empresa', data: request.toJson());
      return EmpresaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// [tasaIva] como fracción (0.16 = 16%). Ver Empresa.TasaIva en el backend.
  Future<EmpresaDto> actualizarTasaIva(double tasaIva) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>('/empresa/tasa-iva', data: {'tasaIva': tasaIva});
      return EmpresaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  Future<EmpresaDto> actualizarPasswordCsd(ActualizarPasswordCsdRequest request) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>('/empresa/csd/password', data: request.toJson());
      return EmpresaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final empresaServiceProvider = Provider<EmpresaService>((ref) => EmpresaService(ref.watch(dioClientProvider).dio));

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';

/// Un archivo ya elegido por el usuario (ver FilePicker en el diálogo de
/// registro) — bytes en memoria + nombre original. A diferencia de
/// ProveedoresGastoService.ArchivoSeleccionado (que arma un
/// multipart/form-data), aquí el archivo va como base64 dentro del JSON —
/// así lo espera RegistrarEmisorFiscalVendedorCommand en el backend, porque
/// el CSD se guarda como bytes en la tabla EmisoresFiscalesVendedor (no como
/// archivo en el servidor, a diferencia del CSD global de la Empresa).
class ArchivoCsdSeleccionado {
  const ArchivoCsdSeleccionado({required this.bytes, required this.nombre});
  final Uint8List bytes;
  final String nombre;
}

/// Da de alta (o reemplaza por completo) el emisor fiscal propio de un
/// Vendedor que factura a sus propios clientes con su propia razón social —
/// ver EmisorFiscalVendedor/EmisoresFiscalesVendedorController en el
/// backend. Exclusivo de Administrador.
class RegistrarEmisorFiscalVendedorRequest {
  const RegistrarEmisorFiscalVendedorRequest({
    required this.razonSocial,
    required this.rfc,
    required this.regimenFiscal,
    required this.codigoPostal,
    required this.certificadoCsd,
    required this.llavePrivadaCsd,
    required this.passwordCsd,
    required this.pacUsuario,
    required this.pacPassword,
  });

  final String razonSocial;
  final String rfc;
  final String regimenFiscal;
  final String codigoPostal;
  final ArchivoCsdSeleccionado certificadoCsd;
  final ArchivoCsdSeleccionado llavePrivadaCsd;
  final String passwordCsd;
  final String pacUsuario;
  final String pacPassword;

  Map<String, dynamic> toJson() => {
        'razonSocial': razonSocial,
        'rfc': rfc,
        'regimenFiscal': regimenFiscal,
        'codigoPostal': codigoPostal,
        'certificadoCsdBase64': base64Encode(certificadoCsd.bytes),
        'llavePrivadaCsdBase64': base64Encode(llavePrivadaCsd.bytes),
        'passwordCsd': passwordCsd,
        'pacUsuario': pacUsuario,
        'pacPassword': pacPassword,
      };
}

/// Vista pública del emisor fiscal propio de un vendedor — nunca incluye el
/// CSD ni las credenciales del PAC (esas nunca se regresan de vuelta, mismo
/// criterio que Empresa). [activo] es la bandera para prender/apagar la
/// facturación con razón social propia sin tener que volver a capturar el
/// CSD/PAC — ver EstablecerActivoEmisorFiscalVendedorCommand en el backend.
class EmisorFiscalVendedorDto {
  const EmisorFiscalVendedorDto({
    required this.id,
    required this.vendedorId,
    required this.razonSocial,
    required this.rfc,
    required this.regimenFiscal,
    required this.codigoPostal,
    required this.activo,
  });

  final String id;
  final String vendedorId;
  final String razonSocial;
  final String rfc;
  final String regimenFiscal;
  final String codigoPostal;
  final bool activo;

  factory EmisorFiscalVendedorDto.fromJson(Map<String, dynamic> json) => EmisorFiscalVendedorDto(
        id: json['id'] as String,
        vendedorId: json['vendedorId'] as String,
        razonSocial: json['razonSocial'] as String,
        rfc: json['rfc'] as String,
        regimenFiscal: json['regimenFiscal'] as String,
        codigoPostal: json['codigoPostal'] as String,
        activo: json['activo'] as bool,
      );
}

class EmisorFiscalVendedorService {
  EmisorFiscalVendedorService(this._dio);
  final Dio _dio;

  /// Null si este vendedor todavía no tiene emisor fiscal propio capturado
  /// — para decidir si el diálogo abre en modo "Configurar" o "Reemplazar",
  /// y para mostrar el estado actual de la bandera [EmisorFiscalVendedorDto.activo].
  Future<EmisorFiscalVendedorDto?> obtener(String vendedorId) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>?>('/emisoresfiscalesvendedor/$vendedorId');
      final data = respuesta.data;
      return data == null ? null : EmisorFiscalVendedorDto.fromJson(data);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Regresa el id del EmisorFiscalVendedor creado/reemplazado.
  Future<String> registrar(String vendedorId, RegistrarEmisorFiscalVendedorRequest request) async {
    try {
      final respuesta = await _dio.put<String>(
        '/emisoresfiscalesvendedor/$vendedorId',
        data: request.toJson(),
      );
      // El controller regresa el Guid como JSON (una cadena entre comillas si
      // Dio no lo parseó como texto plano) — se limpia por si acaso.
      final crudo = respuesta.data ?? '';
      return crudo.replaceAll('"', '').trim();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Prende/apaga la facturación con razón social propia sin tocar el
  /// CSD/PAC ya capturados — 404 si este vendedor todavía no tiene nada
  /// capturado (hay que usar [registrar] primero).
  Future<EmisorFiscalVendedorDto> establecerActivo(String vendedorId, bool activo) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/emisoresfiscalesvendedor/$vendedorId/activo',
        data: {'activo': activo},
      );
      return EmisorFiscalVendedorDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final emisorFiscalVendedorServiceProvider =
    Provider<EmisorFiscalVendedorService>((ref) => EmisorFiscalVendedorService(ref.watch(dioClientProvider).dio));

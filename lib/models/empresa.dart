/// Catálogo de empresa (una sola fila): datos generales y fiscales del
/// emisor que se usan para timbrar CFDI (ver EmpresaController en el backend).
class EmpresaDto {
  const EmpresaDto({
    required this.id,
    required this.nombreComercial,
    this.telefono,
    this.email,
    required this.calle,
    this.numeroExterior,
    this.numeroInterior,
    this.colonia,
    required this.ciudad,
    required this.estado,
    required this.codigoPostal,
    required this.razonSocial,
    required this.rfc,
    required this.regimenFiscal,
    required this.tieneCsdConfigurado,
  });

  final String id;

  // Datos generales.
  final String nombreComercial;
  final String? telefono;
  final String? email;

  // Domicilio — también es el domicilio fiscal (LugarExpedicion) del CFDI.
  final String calle;
  final String? numeroExterior;
  final String? numeroInterior;
  final String? colonia;
  final String ciudad;
  final String estado;
  final String codigoPostal;

  // Datos fiscales (emisor de CFDI).
  final String razonSocial;
  final String rfc;
  final String regimenFiscal;

  /// Si ya se capturó la contraseña del CSD — nunca se regresa la
  /// contraseña misma (ni cifrada ni en texto plano), solo esta bandera.
  final bool tieneCsdConfigurado;

  factory EmpresaDto.fromJson(Map<String, dynamic> json) => EmpresaDto(
        id: json['id'] as String,
        nombreComercial: json['nombreComercial'] as String,
        telefono: json['telefono'] as String?,
        email: json['email'] as String?,
        calle: json['calle'] as String,
        numeroExterior: json['numeroExterior'] as String?,
        numeroInterior: json['numeroInterior'] as String?,
        colonia: json['colonia'] as String?,
        ciudad: json['ciudad'] as String,
        estado: json['estado'] as String,
        codigoPostal: json['codigoPostal'] as String,
        razonSocial: json['razonSocial'] as String,
        rfc: json['rfc'] as String,
        regimenFiscal: json['regimenFiscal'] as String,
        tieneCsdConfigurado: json['tieneCsdConfigurado'] as bool,
      );
}

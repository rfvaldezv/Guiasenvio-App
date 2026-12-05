import 'cliente_final.dart' show TipoPagoCliente, tipoPagoClienteFromJson;

/// Catálogo administrable de segmentos comerciales — reemplaza al viejo
/// enum Segmento fijo en código (ver SegmentoComercial en el backend).
class SegmentoComercialDto {
  const SegmentoComercialDto({
    required this.id,
    required this.codigo,
    required this.nombre,
    required this.esquemaLiquidacion,
    required this.orden,
    required this.activo,
    required this.esSistema,
    this.porcentajeMargen,
  });

  final String id;
  final String codigo;
  final String nombre;
  final TipoPagoCliente esquemaLiquidacion;
  final int orden;
  final bool activo;
  final bool esSistema;

  /// Porcentaje de margen sobre el costo (2026-10-05) — es el DEFAULT para
  /// los clientes de este segmento. Un cliente puede tener su propio
  /// PorcentajeMargenPersonalizado, que gana sobre este.
  /// Null = sin margen configurado (los precios no se pueden cotizar).
  final double? porcentajeMargen;

  factory SegmentoComercialDto.fromJson(Map<String, dynamic> json) => SegmentoComercialDto(
        id: json['id'] as String,
        codigo: json['codigo'] as String,
        nombre: json['nombre'] as String,
        esquemaLiquidacion: tipoPagoClienteFromJson(json['esquemaLiquidacion'] as String),
        orden: (json['orden'] as num).toInt(),
        activo: json['activo'] as bool,
        esSistema: json['esSistema'] as bool,
        porcentajeMargen: (json['porcentajeMargen'] as num?)?.toDouble(),
      );
}

extension SegmentosComercialesLookup on List<SegmentoComercialDto> {
  SegmentoComercialDto? porCodigo(String codigo) {
    for (final s in this) {
      if (s.codigo == codigo) return s;
    }
    return null;
  }

  String etiquetaDe(String codigo) => porCodigo(codigo)?.nombre ?? codigo;
}

List<SegmentoComercialDto> segmentosParaSeleccionar(
    List<SegmentoComercialDto> catalogo, String? actual) {
  final opciones = catalogo.where((s) => s.activo || s.codigo == actual).toList();
  if (actual == null || opciones.any((s) => s.codigo == actual)) return opciones;
  return [
    ...opciones,
    SegmentoComercialDto(
      id: actual,
      codigo: actual,
      nombre: actual,
      esquemaLiquidacion: TipoPagoCliente.pagoInmediato,
      orden: 999999,
      activo: false,
      esSistema: false,
      porcentajeMargen: null,
    ),
  ];
}

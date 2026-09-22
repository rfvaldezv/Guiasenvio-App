import 'cliente_final.dart';
import 'segmento_comercial.dart';

class RangoTarifaDto {
  const RangoTarifaDto({
    required this.id,
    required this.pesoDesdeKg,
    required this.pesoHastaKg,
    required this.origen,
    required this.destino,
    required this.largoMaximoCm,
    required this.anchoMaximoCm,
    required this.altoMaximoCm,
    required this.precio,
  });

  final String id;
  final double pesoDesdeKg;
  final double pesoHastaKg;
  final String? origen;
  final String? destino;
  final double? largoMaximoCm;
  final double? anchoMaximoCm;
  final double? altoMaximoCm;
  final double precio;

  factory RangoTarifaDto.fromJson(Map<String, dynamic> json) => RangoTarifaDto(
        id: json['id'] as String,
        pesoDesdeKg: (json['pesoDesdeKg'] as num).toDouble(),
        pesoHastaKg: (json['pesoHastaKg'] as num).toDouble(),
        origen: json['origen'] as String?,
        destino: json['destino'] as String?,
        largoMaximoCm: (json['largoMaximoCm'] as num?)?.toDouble(),
        anchoMaximoCm: (json['anchoMaximoCm'] as num?)?.toDouble(),
        altoMaximoCm: (json['altoMaximoCm'] as num?)?.toDouble(),
        precio: (json['precio'] as num).toDouble(),
      );
}

class TarifarioDto {
  const TarifarioDto({
    required this.id,
    required this.nombre,
    required this.proveedorId,
    required this.cuentaId,
    required this.segmento,
    required this.esPredeterminado,
    required this.activo,
    required this.vigenciaInicio,
    required this.vigenciaFin,
    required this.rangos,
    this.porcentajeMargen,
  });

  final String id;
  final String nombre;
  final String proveedorId;

  /// Cuenta puntual del proveedor a la que aplica este tarifario — ver
  /// Tarifario.CuentaId en el backend (obligatoria: dos cuentas del mismo
  /// proveedor pueden tener condiciones distintas).
  final String cuentaId;

  /// Mutuamente excluyente con [esPredeterminado] — ver Tarifario.Segmento
  /// en el backend.
  final Segmento? segmento;
  final bool esPredeterminado;
  final bool activo;
  final DateTime vigenciaInicio;
  final DateTime? vigenciaFin;
  final List<RangoTarifaDto> rangos;

  /// Porcentaje que se suma al costo del proveedor cuando el envío no cae en
  /// ningún rango capturado (ver Tarifario.PorcentajeMargen en el backend) —
  /// null si este tarifario no tiene margen configurado.
  final double? porcentajeMargen;

  /// Etiqueta corta para mostrar a qué le pertenece este tarifario —
  /// resuelve el nombre de [segmento] contra el catálogo ya cargado (ver
  /// segmentosComercialesProvider); si no se tiene a la mano, cae al propio
  /// código en vez de tronar.
  String etiquetaTipo([List<SegmentoComercialDto> segmentosComerciales = const []]) {
    if (esPredeterminado) return 'Predeterminado';
    final codigo = segmento;
    if (codigo == null) return 'Sin clasificar';
    return segmentosComerciales.etiquetaDe(codigo);
  }

  factory TarifarioDto.fromJson(Map<String, dynamic> json) => TarifarioDto(
        id: json['id'] as String,
        nombre: json['nombre'] as String,
        proveedorId: json['proveedorId'] as String,
        cuentaId: json['cuentaId'] as String,
        segmento: json['segmento'] as String?,
        esPredeterminado: json['esPredeterminado'] as bool,
        activo: json['activo'] as bool,
        vigenciaInicio: DateTime.parse(json['vigenciaInicio'] as String),
        vigenciaFin: json['vigenciaFin'] == null ? null : DateTime.parse(json['vigenciaFin'] as String),
        rangos: (json['rangos'] as List<dynamic>? ?? [])
            .map((e) => RangoTarifaDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        porcentajeMargen: (json['porcentajeMargen'] as num?)?.toDouble(),
      );
}

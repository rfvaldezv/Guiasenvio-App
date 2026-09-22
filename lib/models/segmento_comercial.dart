import 'cliente_final.dart' show TipoPagoCliente, tipoPagoClienteFromJson;

/// Catálogo administrable de segmentos comerciales — reemplaza al viejo
/// enum Segmento fijo en código (ver SegmentoComercial en el backend). Dar
/// de alta un segmento nuevo, o ajustar su nombre/orden/estado, ya no
/// requiere tocar código ni volver a publicar la app: basta con
/// administrarlo desde "Segmentos comerciales" (solo Administrador).
class SegmentoComercialDto {
  const SegmentoComercialDto({
    required this.id,
    required this.codigo,
    required this.nombre,
    required this.esquemaLiquidacion,
    required this.orden,
    required this.activo,
    required this.esSistema,
  });

  final String id;

  /// Identificador estable (nunca cambia) — es lo que se guarda en
  /// ClienteFinal.Segmento/Tarifario.Segmento/etc. en el backend, y lo que
  /// viaja en los requests de esta app en vez del código de un enum fijo.
  final String codigo;

  /// Nombre para mostrar — el único campo editable libremente después del
  /// alta (junto con [orden]).
  final String nombre;

  /// Esquema de liquidación (Crédito/PagoInmediato/Prepago) que define cómo
  /// se factura a los clientes de este segmento — fijo desde el alta, ver
  /// SegmentoComercial.EsquemaLiquidacion en el backend.
  final TipoPagoCliente esquemaLiquidacion;

  /// Orden de aparición en selectores — menor primero.
  final int orden;

  /// Un segmento desactivado ya no se puede elegir para un cliente/tarifario
  /// nuevo, pero los que ya lo tenían lo conservan (ver
  /// ExisteCodigoActivoAsync vs. ExisteCodigoAsync en el backend).
  final bool activo;

  /// true en los 5 segmentos históricos (L1..L5) sembrados con la migración
  /// — puramente informativo, no cambia ninguna regla de negocio.
  final bool esSistema;

  factory SegmentoComercialDto.fromJson(Map<String, dynamic> json) => SegmentoComercialDto(
        id: json['id'] as String,
        codigo: json['codigo'] as String,
        nombre: json['nombre'] as String,
        esquemaLiquidacion: tipoPagoClienteFromJson(json['esquemaLiquidacion'] as String),
        orden: (json['orden'] as num).toInt(),
        activo: json['activo'] as bool,
        esSistema: json['esSistema'] as bool,
      );
}

/// Atajos para resolver nombre/segmento a partir del código guardado en un
/// ClienteFinal/Tarifario, contra el catálogo ya cargado — evita repetir el
/// mismo `for` en cada pantalla.
extension SegmentosComercialesLookup on List<SegmentoComercialDto> {
  SegmentoComercialDto? porCodigo(String codigo) {
    for (final s in this) {
      if (s.codigo == codigo) return s;
    }
    return null;
  }

  /// Nombre para mostrar de [codigo] — el propio código si el catálogo
  /// todavía no cargó o el segmento ya no existe (mejor eso que reventar la
  /// pantalla).
  String etiquetaDe(String codigo) => porCodigo(codigo)?.nombre ?? codigo;
}

/// Universo seguro para un `DropdownButtonFormField<String>` de segmento:
/// los activos del catálogo, más [actual] (si no es null y no está ya
/// incluido) aunque esté desactivado o el catálogo no lo conozca — evita el
/// assertion error de Flutter cuando ningún DropdownMenuItem calza con el
/// valor ya seleccionado (p. ej. un cliente/tarifario/vendedor viejo con un
/// segmento que después se desactivó, o mientras el catálogo todavía no
/// termina de cargar).
List<SegmentoComercialDto> segmentosParaSeleccionar(List<SegmentoComercialDto> catalogo, String? actual) {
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
    ),
  ];
}

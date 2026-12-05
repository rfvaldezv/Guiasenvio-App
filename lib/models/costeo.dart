/// Matrices de costos por cuenta, zonas y recargos por paquetería — ver
/// CosteoController / CosteoMatrizService en el backend.
///
/// REGLA 2026-10-06: TODOS los montos (matrices, sobreprecios, recargos,
/// costos) se manejan CON IVA incluido en toda la plataforma. Ya no existe
/// el toggle "con IVA / sin IVA".
library;

double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;

class MatrizCostoRenglonDto {
  const MatrizCostoRenglonDto({
    required this.pesoDesdeKg,
    required this.pesoHastaKg,
    this.zona,
    required this.costo,
  });

  final double pesoDesdeKg;
  final double pesoHastaKg;
  final int? zona;
  final double costo;

  factory MatrizCostoRenglonDto.fromJson(Map<String, dynamic> json) => MatrizCostoRenglonDto(
        pesoDesdeKg: _d(json['pesoDesdeKg']),
        pesoHastaKg: _d(json['pesoHastaKg']),
        zona: json['zona'] as int?,
        costo: _d(json['costo']),
      );
}

class MatrizCostoDto {
  const MatrizCostoDto({
    required this.id,
    required this.cuentaId,
    required this.nombre,
    required this.paqueteria,
    this.servicio,
    this.tiempoEntrega,
    required this.vigenteDesde,
    required this.activa,
    required this.usaZonas,
    required this.porcentajeCombustible,
    this.costoKgAdicional,
    this.sobreprecioZonaExtendida,
    required this.totalRenglones,
    required this.esLaVigente,
    required this.fechaCreacion,
    this.renglones,
  });

  final String id;
  final String cuentaId;
  final String nombre;
  final String paqueteria;
  final String? servicio;
  final String? tiempoEntrega;
  final DateTime vigenteDesde;
  final bool activa;
  final bool usaZonas;
  final double porcentajeCombustible;
  final double? costoKgAdicional;

  /// NUEVO 2026-10-06: monto fijo CON IVA que se suma al costo cuando el CP
  /// destino es zona extendida. Null = no configurado.
  final double? sobreprecioZonaExtendida;

  final int totalRenglones;

  /// La que aplica hoy al cotizar con esta cuenta.
  final bool esLaVigente;
  final DateTime fechaCreacion;
  final List<MatrizCostoRenglonDto>? renglones;

  factory MatrizCostoDto.fromJson(Map<String, dynamic> json) => MatrizCostoDto(
        id: json['id'] as String,
        cuentaId: json['cuentaId'] as String,
        nombre: json['nombre'] as String,
        paqueteria: json['paqueteria'] as String,
        servicio: json['servicio'] as String?,
        tiempoEntrega: json['tiempoEntrega'] as String?,
        vigenteDesde: DateTime.parse(json['vigenteDesde'] as String),
        activa: json['activa'] as bool,
        usaZonas: json['usaZonas'] as bool,
        porcentajeCombustible: _d(json['porcentajeCombustible']),
        costoKgAdicional: (json['costoKgAdicional'] as num?)?.toDouble(),
        sobreprecioZonaExtendida: (json['sobreprecioZonaExtendida'] as num?)?.toDouble(),
        totalRenglones: json['totalRenglones'] as int? ?? 0,
        esLaVigente: json['esLaVigente'] as bool? ?? false,
        fechaCreacion: DateTime.parse(json['fechaCreacion'] as String),
        renglones: (json['renglones'] as List<dynamic>?)
            ?.map((e) => MatrizCostoRenglonDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}

class ResumenZonasDto {
  const ResumenZonasDto({
    required this.paqueteria,
    required this.totalRenglones,
    required this.porZona,
  });

  final String paqueteria;
  final int totalRenglones;

  /// (zona, renglones de la tabla que caen en esa zona).
  final List<(int, int)> porZona;

  factory ResumenZonasDto.fromJson(Map<String, dynamic> json) => ResumenZonasDto(
        paqueteria: json['paqueteria'] as String,
        totalRenglones: json['totalRenglones'] as int? ?? 0,
        porZona: (json['porZona'] as List<dynamic>? ?? [])
            .map((e) => ((e as Map<String, dynamic>)['zona'] as int, e['renglones'] as int))
            .toList(),
      );
}

class RecargoCodigoPostalDto {
  const RecargoCodigoPostalDto({
    required this.cpDesde,
    required this.cpHasta,
    required this.tipo,
    required this.monto,
  });

  final int cpDesde;
  final int cpHasta;
  final String tipo;
  final double monto;

  factory RecargoCodigoPostalDto.fromJson(Map<String, dynamic> json) => RecargoCodigoPostalDto(
        cpDesde: json['cpDesde'] as int,
        cpHasta: json['cpHasta'] as int,
        tipo: json['tipo'] as String,
        monto: _d(json['monto']),
      );
}

/// Desglose del costo calculado con la matriz (simulador).
///
/// REGLA 2026-10-06: todos los montos CON IVA. `costoTotal` es el valor
/// final que se usa para aplicar margen; ya no hay "costo sin IVA" separado.
class ResultadoCosteoMatrizDto {
  const ResultadoCosteoMatrizDto({
    required this.exitoso,
    this.motivo,
    this.matrizNombre,
    this.paqueteria,
    required this.pesoCobradoKg,
    required this.pesoVolumetricoKg,
    this.zona,
    required this.costoBase,
    required this.cargoKgAdicional,
    required this.cargoCombustible,
    required this.recargos,
    this.detalleRecargos,
    required this.costoTotal,
  });

  final bool exitoso;
  final String? motivo;
  final String? matrizNombre;
  final String? paqueteria;
  final double pesoCobradoKg;
  final double pesoVolumetricoKg;
  final int? zona;
  final double costoBase;
  final double cargoKgAdicional;
  final double cargoCombustible;
  final double recargos;
  final String? detalleRecargos;

  /// NUEVO 2026-10-06: costo final CON IVA. Base para aplicar margen.
  final double costoTotal;

  factory ResultadoCosteoMatrizDto.fromJson(Map<String, dynamic> json) => ResultadoCosteoMatrizDto(
        exitoso: json['exitoso'] as bool,
        motivo: json['motivo'] as String?,
        matrizNombre: json['matrizNombre'] as String?,
        paqueteria: json['paqueteria'] as String?,
        pesoCobradoKg: _d(json['pesoCobradoKg']),
        pesoVolumetricoKg: _d(json['pesoVolumetricoKg']),
        zona: json['zona'] as int?,
        costoBase: _d(json['costoBase']),
        cargoKgAdicional: _d(json['cargoKgAdicional']),
        cargoCombustible: _d(json['cargoCombustible']),
        recargos: _d(json['recargos']),
        detalleRecargos: json['detalleRecargos'] as String?,
        // Compatibilidad: acepta tanto costoTotalMatriz (viejo) como costoTotal (nuevo)
        costoTotal: _d(json['costoTotal'] ?? json['costoTotalMatriz'] ?? json['costoSinIva']),
      );
}

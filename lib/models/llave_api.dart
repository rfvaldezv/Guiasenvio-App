// Refleja LlaveApiDto/LlaveApiGeneradaDto/ParLlavesApiGeneradasDto de
// GuiasEnvio.Application/ApiPublica — panel de Administrador para gestionar
// el acceso a la API pública (api/publica/v1/...) que un vendedor usa para
// integrar su propio sistema.

/// Vista de una llave ya generada — nunca trae el secreto completo, solo
/// [prefijo] (los primeros caracteres, para identificarla en la lista).
/// [esPrueba] distingue una llave de prueba (gsv_test_..., sin ningún efecto
/// real — ver GuiaPrueba) de una de producción (gsv_live_...). Ver
/// [LlaveApiGeneradaDto] para el secreto completo, que solo existe una vez.
class LlaveApiDto {
  const LlaveApiDto({
    required this.id,
    required this.vendedorId,
    required this.vendedorNombre,
    required this.nombre,
    required this.esPrueba,
    required this.prefijo,
    required this.activa,
    required this.fechaCreacion,
    this.fechaUltimoUso,
  });

  final String id;
  final String vendedorId;
  final String vendedorNombre;
  final String nombre;
  final bool esPrueba;
  final String prefijo;
  final bool activa;
  final DateTime fechaCreacion;
  final DateTime? fechaUltimoUso;

  factory LlaveApiDto.fromJson(Map<String, dynamic> json) => LlaveApiDto(
        id: json['id'] as String,
        vendedorId: json['vendedorId'] as String,
        vendedorNombre: json['vendedorNombre'] as String,
        nombre: json['nombre'] as String,
        esPrueba: json['esPrueba'] as bool,
        prefijo: json['prefijo'] as String,
        activa: json['activa'] as bool,
        fechaCreacion: DateTime.parse(json['fechaCreacion'] as String),
        fechaUltimoUso: json['fechaUltimoUso'] != null ? DateTime.parse(json['fechaUltimoUso'] as String) : null,
      );
}

/// Respuesta de generar UNA llave (dentro de un [ParLlavesApiGeneradasDto]) —
/// [llaveCompleta] es el secreto real, visible ÚNICA Y EXCLUSIVAMENTE en este
/// momento: el servidor solo guarda su hash, así que no hay forma de volver a
/// consultarlo después. Hay que mostrárselo al Administrador de inmediato con
/// una advertencia clara.
class LlaveApiGeneradaDto {
  const LlaveApiGeneradaDto({
    required this.id,
    required this.nombre,
    required this.esPrueba,
    required this.llaveCompleta,
    required this.prefijo,
    required this.fechaCreacion,
  });

  final String id;
  final String nombre;
  final bool esPrueba;
  final String llaveCompleta;
  final String prefijo;
  final DateTime fechaCreacion;

  factory LlaveApiGeneradaDto.fromJson(Map<String, dynamic> json) => LlaveApiGeneradaDto(
        id: json['id'] as String,
        nombre: json['nombre'] as String,
        esPrueba: json['esPrueba'] as bool,
        llaveCompleta: json['llaveCompleta'] as String,
        prefijo: json['prefijo'] as String,
        fechaCreacion: DateTime.parse(json['fechaCreacion'] as String),
      );
}

/// Respuesta de "Generar llave": SIEMPRE se generan las dos juntas — el
/// vendedor integra y prueba todo con [prueba] y, cuando esté listo, cambia a
/// [produccion] sin volver a pedir nada. Ambos secretos se muestran juntos al
/// Administrador, una sola vez.
class ParLlavesApiGeneradasDto {
  const ParLlavesApiGeneradasDto({
    required this.prueba,
    required this.produccion,
  });

  final LlaveApiGeneradaDto prueba;
  final LlaveApiGeneradaDto produccion;

  factory ParLlavesApiGeneradasDto.fromJson(Map<String, dynamic> json) => ParLlavesApiGeneradasDto(
        prueba: LlaveApiGeneradaDto.fromJson(json['prueba'] as Map<String, dynamic>),
        produccion: LlaveApiGeneradaDto.fromJson(json['produccion'] as Map<String, dynamic>),
      );
}

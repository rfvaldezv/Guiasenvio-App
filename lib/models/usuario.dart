// Refleja los DTOs expuestos por GuiasEnvio.Api. Mantener en sync con los
// records de GuiasEnvio.Application/*/*.Dto.cs (igual que hacía types.ts en
// el frontend React original).

import 'cliente_final.dart' show Segmento;

enum RolUsuario { administrador, vendedor, mostrador, invitado, soporte, agente, administrativo }

/// Física o moral (empresa) — determina qué campos son obligatorios en el
/// formulario de alta de usuario (ver login_page.dart y mi_equipo_page.dart).
enum TipoPersona { fisica, moral }

TipoPersona tipoPersonaFromJson(String valor) => switch (valor) {
      'Fisica' => TipoPersona.fisica,
      'Moral' => TipoPersona.moral,
      _ => throw ArgumentError('TipoPersona desconocido: $valor'),
    };

extension TipoPersonaJson on TipoPersona {
  String toJson() => switch (this) {
        TipoPersona.fisica => 'Fisica',
        TipoPersona.moral => 'Moral',
      };

  String get etiqueta => switch (this) {
        TipoPersona.fisica => 'Persona física',
        TipoPersona.moral => 'Persona moral (empresa)',
      };
}

RolUsuario rolUsuarioFromJson(String valor) => switch (valor) {
      'Administrador' => RolUsuario.administrador,
      'Vendedor' => RolUsuario.vendedor,
      'Mostrador' => RolUsuario.mostrador,
      'Invitado' => RolUsuario.invitado,
      'Soporte' => RolUsuario.soporte,
      'Agente' => RolUsuario.agente,
      'Administrativo' => RolUsuario.administrativo,
      _ => throw ArgumentError('RolUsuario desconocido: $valor'),
    };

extension RolUsuarioJson on RolUsuario {
  String toJson() => switch (this) {
        RolUsuario.administrador => 'Administrador',
        RolUsuario.vendedor => 'Vendedor',
        RolUsuario.mostrador => 'Mostrador',
        RolUsuario.invitado => 'Invitado',
        RolUsuario.soporte => 'Soporte',
        RolUsuario.agente => 'Agente',
        RolUsuario.administrativo => 'Administrativo',
      };

  String get etiqueta => switch (this) {
        RolUsuario.administrador => 'Administrador',
        RolUsuario.vendedor => 'Vendedor',
        RolUsuario.mostrador => 'Mostrador',
        RolUsuario.invitado => 'Invitado',
        RolUsuario.soporte => 'Soporte',
        RolUsuario.agente => 'Agente',
        RolUsuario.administrativo => 'Administrativo',
      };
}

/// Permiso operativo ("cachucha") que puede tener un Usuario con
/// [RolUsuario.administrativo] — ver PermisoAdministrativo.cs en el backend.
/// La gestión de usuarios/roles/configuración de la app queda fuera de este
/// catálogo a propósito: es exclusiva de Administrador y nunca se delega, ni
/// combinando los tres permisos de aquí. En el negocio, "Control" es quien
/// tiene los tres, "Administración" es Ingresos, "Cobranza" es Cobranza —
/// esos nombres no son valores propios del enum, son combinaciones sobre
/// este mismo catálogo (ver alta_usuario_dialog.dart/permisos_administrativos_dialog.dart).
enum PermisoAdministrativo { proveedoresGasto, ingresos, cobranza }

PermisoAdministrativo permisoAdministrativoFromJson(String valor) => switch (valor) {
      'ProveedoresGasto' => PermisoAdministrativo.proveedoresGasto,
      'Ingresos' => PermisoAdministrativo.ingresos,
      'Cobranza' => PermisoAdministrativo.cobranza,
      _ => throw ArgumentError('PermisoAdministrativo desconocido: $valor'),
    };

extension PermisoAdministrativoJson on PermisoAdministrativo {
  String toJson() => switch (this) {
        PermisoAdministrativo.proveedoresGasto => 'ProveedoresGasto',
        PermisoAdministrativo.ingresos => 'Ingresos',
        PermisoAdministrativo.cobranza => 'Cobranza',
      };

  String get etiqueta => switch (this) {
        PermisoAdministrativo.proveedoresGasto => 'Proveedores de gasto',
        PermisoAdministrativo.ingresos => 'Ingresos',
        PermisoAdministrativo.cobranza => 'Cobranza',
      };

  String get descripcion => switch (this) {
        PermisoAdministrativo.proveedoresGasto =>
          'Auditar y pagar soportes de gasto de proveedores (renta, insumos, servicios).',
        PermisoAdministrativo.ingresos =>
          'Registrar ingresos que llegan por un medio distinto a la pasarela (transferencia, depósito, cheque, efectivo).',
        PermisoAdministrativo.cobranza => 'Ver saldos vencidos y registrar gestiones de cobro sobre clientes de crédito.',
      };
}

/// Esquema del bono por recomendar a un nuevo vendedor (ver
/// Usuario.TipoBonoReferido en el backend) — Único se paga una sola vez, con
/// la primera guía que venda el recomendado; Porcentaje y FijoPorGuia se
/// acumulan con cada guía que venda.
enum TipoBonoReferido { unico, porcentaje, fijoPorGuia }

TipoBonoReferido tipoBonoReferidoFromJson(String valor) => switch (valor) {
      'Unico' => TipoBonoReferido.unico,
      'Porcentaje' => TipoBonoReferido.porcentaje,
      'FijoPorGuia' => TipoBonoReferido.fijoPorGuia,
      _ => throw ArgumentError('TipoBonoReferido desconocido: $valor'),
    };

extension TipoBonoReferidoJson on TipoBonoReferido {
  String toJson() => switch (this) {
        TipoBonoReferido.unico => 'Unico',
        TipoBonoReferido.porcentaje => 'Porcentaje',
        TipoBonoReferido.fijoPorGuia => 'FijoPorGuia',
      };

  String get etiqueta => switch (this) {
        TipoBonoReferido.unico => 'Único (una sola vez)',
        TipoBonoReferido.porcentaje => 'Porcentaje por guía',
        TipoBonoReferido.fijoPorGuia => 'Monto fijo por guía',
      };
}

/// Estado de aprobación de la recomendación de un vendedor (ver
/// Usuario.EstadoReferido) — solo mientras está Aprobada se calcula el bono.
enum EstadoReferido { pendiente, aprobada, rechazada }

EstadoReferido estadoReferidoFromJson(String valor) => switch (valor) {
      'Pendiente' => EstadoReferido.pendiente,
      'Aprobada' => EstadoReferido.aprobada,
      'Rechazada' => EstadoReferido.rechazada,
      _ => throw ArgumentError('EstadoReferido desconocido: $valor'),
    };

extension EstadoReferidoJson on EstadoReferido {
  String toJson() => switch (this) {
        EstadoReferido.pendiente => 'Pendiente',
        EstadoReferido.aprobada => 'Aprobada',
        EstadoReferido.rechazada => 'Rechazada',
      };

  String get etiqueta => switch (this) {
        EstadoReferido.pendiente => 'Pendiente',
        EstadoReferido.aprobada => 'Aprobada',
        EstadoReferido.rechazada => 'Rechazada',
      };
}

/// Cómo entró originalmente un usuario a la plataforma (ver
/// Usuario.Origen/Domain.Common.OrigenAlta en el backend) — se fija una
/// sola vez en el alta y nunca cambia después, ni siquiera si más adelante
/// se le reasigna a otro vendedor o se le corrige el rol: es historia, no
/// estado actual. El mismo enum se reutiliza en ClienteFinal.Origen.
enum OrigenAlta { desconocido, sistema, altaPorAdministrador, altaPorVendedor, autoRegistro }

OrigenAlta origenAltaFromJson(String valor) => switch (valor) {
      'Desconocido' => OrigenAlta.desconocido,
      'Sistema' => OrigenAlta.sistema,
      'AltaPorAdministrador' => OrigenAlta.altaPorAdministrador,
      'AltaPorVendedor' => OrigenAlta.altaPorVendedor,
      'AutoRegistro' => OrigenAlta.autoRegistro,
      _ => throw ArgumentError('OrigenAlta desconocido: $valor'),
    };

extension OrigenAltaJson on OrigenAlta {
  String toJson() => switch (this) {
        OrigenAlta.desconocido => 'Desconocido',
        OrigenAlta.sistema => 'Sistema',
        OrigenAlta.altaPorAdministrador => 'AltaPorAdministrador',
        OrigenAlta.altaPorVendedor => 'AltaPorVendedor',
        OrigenAlta.autoRegistro => 'AutoRegistro',
      };

  String get etiqueta => switch (this) {
        OrigenAlta.desconocido => 'Desconocido',
        OrigenAlta.sistema => 'Sistema',
        OrigenAlta.altaPorAdministrador => 'Alta por administrador',
        OrigenAlta.altaPorVendedor => 'Alta por vendedor',
        OrigenAlta.autoRegistro => 'Auto-registro',
      };
}

class UsuarioDto {
  const UsuarioDto({
    required this.id,
    required this.nombre,
    required this.email,
    required this.rol,
    required this.activo,
    required this.usuarioAgrupadorId,
    required this.tipoPersona,
    required this.rfc,
    required this.telefono,
    required this.esCorporativo,
    this.puedeRegistrarUsuarios = false,
    this.puedeGuiasMasivas = false,
    required this.emailConfirmado,
    required this.permisosAdministrativos,
    required this.origen,
    required this.fechaCreacion,
    this.referidoPorVendedorId,
    this.tipoBonoReferido,
    this.montoBonoReferido,
    this.estadoReferido,
    this.segmentoPorDefecto,
    this.porcentajeMarkupPropio,
    this.porcentajeComisionSobreEquipo,
  });

  final String id;

  /// Nombre completo (persona física) o razón social/empresa (persona moral).
  final String nombre;
  final String email;
  final RolUsuario rol;
  final bool activo;
  final String? usuarioAgrupadorId;

  /// Null solo para cuentas de sistema (Administrador semilla, Invitado
  /// compartido) que no pasaron por el formulario de alta.
  final TipoPersona? tipoPersona;
  final String? rfc;
  final String? telefono;

  /// Marca explícita de que este vendedor se gestiona como corporativo/pool
  /// (ver Usuario.EsCorporativo) — solo tiene sentido cuando [rol] es
  /// Vendedor. A diferencia de tener miembros asignados, esto le da su
  /// propia sección en "Vendedores" aunque todavía no tenga ninguno.
  final bool esCorporativo;

  /// Permiso explícito para que este Vendedor dé de alta usuarios (Agentes)
  /// en "Mi equipo" (ver Usuario.PuedeRegistrarUsuarios) — solo tiene
  /// sentido cuando [rol] es Vendedor. Por decisión de negocio nace SIEMPRE
  /// en false; solo un Administrador lo habilita, uno por uno.
  final bool puedeRegistrarUsuarios;

  /// Permiso explícito para que este Vendedor o Agente use la funcionalidad
  /// de "Guías masivas" (ver Usuario.PuedeGuiasMasivas) — solo tiene
  /// sentido cuando [rol] es Vendedor o Agente. Por decisión de negocio
  /// nace SIEMPRE en false; solo un Administrador lo habilita, uno por uno.
  final bool puedeGuiasMasivas;

  /// false solo en una cuenta Mostrador recién auto-registrada desde el
  /// login que todavía no abre su enlace de activación (ver
  /// Usuario.EmailConfirmado) — cualquier otro rol/canal de alta siempre
  /// llega en true.
  final bool emailConfirmado;

  /// Cachuchas vigentes — solo tiene elementos cuando [rol] es
  /// [RolUsuario.administrativo]; siempre vacío para cualquier otro rol.
  final List<PermisoAdministrativo> permisosAdministrativos;

  /// Cómo entró originalmente este usuario a la plataforma — ver [OrigenAlta].
  final OrigenAlta origen;

  /// Cuándo se dio de alta este usuario (ver Usuario.FechaCreacion en el
  /// backend) — se fija una sola vez y nunca cambia después.
  final DateTime fechaCreacion;

  /// Id del vendedor que lo recomendó (ver Usuario.ReferidoPorVendedorId) —
  /// solo tiene sentido cuando [rol] es Vendedor; null si nadie lo recomendó.
  final String? referidoPorVendedorId;

  /// Esquema del bono que cobra el recomendador por cada guía que venda
  /// este vendedor — solo presente junto con [referidoPorVendedorId].
  final TipoBonoReferido? tipoBonoReferido;

  /// Monto (pesos si [tipoBonoReferido] es fijo, porcentaje si es
  /// Porcentaje) del bono por recomendación — solo presente junto con
  /// [referidoPorVendedorId].
  final double? montoBonoReferido;

  /// Estado de aprobación de la recomendación — solo mientras es Aprobada
  /// se calcula el bono en cada guía que venda este vendedor.
  final EstadoReferido? estadoReferido;

  /// Segmento que se precaptura al abrir "Nuevo cliente" en el Cotizador
  /// para este vendedor — solo tiene sentido cuando [rol] es Vendedor; null
  /// si no se configuró (ver Usuario.EstablecerSegmentoPorDefecto). No
  /// implica que este vendedor cotice con ese segmento: eso lo resuelve la
  /// app en el momento (ver cotizador_page.dart). Código del catálogo
  /// administrable (ver SegmentoComercialDto) — resuelve su nombre contra
  /// ese catálogo, no contra un enum fijo.
  final Segmento? segmentoPorDefecto;

  /// Porcentaje (0-100) de markup que este Vendedor aplica al revender a los
  /// vendedores que registre debajo de sí — ver Usuario.PorcentajeMarkupPropio
  /// en el backend. OJO: nunca afecta el precio que este mismo Vendedor ve o
  /// cobra, solo el de sus subordinados. Null si no revende con margen a su
  /// equipo. Solo tiene sentido cuando [rol] es Vendedor.
  final double? porcentajeMarkupPropio;

  /// Porcentaje (0-100) de comisión que este Vendedor cobra sobre TODO lo
  /// que venda su red hacia abajo (directos o no), calculada sobre el precio
  /// al que ESTE Vendedor vende — ver Usuario.PorcentajeComisionSobreEquipo
  /// en el backend. No requiere aprobación (a diferencia del bono por
  /// recomendación). Null si no cobra comisión de equipo. Solo tiene sentido
  /// cuando [rol] es Vendedor.
  final double? porcentajeComisionSobreEquipo;

  factory UsuarioDto.fromJson(Map<String, dynamic> json) => UsuarioDto(
        id: json['id'] as String,
        nombre: json['nombre'] as String,
        email: json['email'] as String,
        rol: rolUsuarioFromJson(json['rol'] as String),
        activo: json['activo'] as bool,
        usuarioAgrupadorId: json['usuarioAgrupadorId'] as String?,
        tipoPersona:
            json['tipoPersona'] == null ? null : tipoPersonaFromJson(json['tipoPersona'] as String),
        rfc: json['rfc'] as String?,
        telefono: json['telefono'] as String?,
        esCorporativo: json['esCorporativo'] as bool? ?? false,
        puedeRegistrarUsuarios: json['puedeRegistrarUsuarios'] as bool? ?? false,
        puedeGuiasMasivas: json['puedeGuiasMasivas'] as bool? ?? false,
        emailConfirmado: json['emailConfirmado'] as bool? ?? true,
        permisosAdministrativos: (json['permisosAdministrativos'] as List<dynamic>?)
                ?.map((e) => permisoAdministrativoFromJson(e as String))
                .toList() ??
            const [],
        origen: origenAltaFromJson(json['origen'] as String),
        fechaCreacion: DateTime.parse(json['fechaCreacion'] as String),
        referidoPorVendedorId: json['referidoPorVendedorId'] as String?,
        tipoBonoReferido: json['tipoBonoReferido'] == null
            ? null
            : tipoBonoReferidoFromJson(json['tipoBonoReferido'] as String),
        montoBonoReferido: (json['montoBonoReferido'] as num?)?.toDouble(),
        estadoReferido: json['estadoReferido'] == null
            ? null
            : estadoReferidoFromJson(json['estadoReferido'] as String),
        segmentoPorDefecto: json['segmentoPorDefecto'] as String?,
        porcentajeMarkupPropio: (json['porcentajeMarkupPropio'] as num?)?.toDouble(),
        porcentajeComisionSobreEquipo: (json['porcentajeComisionSobreEquipo'] as num?)?.toDouble(),
      );
}

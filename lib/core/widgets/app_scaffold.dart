import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../models/usuario.dart';
import '../auth/auth_controller.dart';
import '../auth/sesion_usuario.dart';
import '../config/app_config.dart';

class _EnlaceNav {
  const _EnlaceNav(this.ruta, this.etiqueta, this.icono);
  final String ruta;
  final String etiqueta;
  final IconData icono;
}

// Base compartida por Administrador, Mostrador y Agente (Vendedor la
// extiende con "Mi equipo" más abajo) — "Solicitar factura" vive dentro de
// "Mis guías", así que un Agente ya tiene ahí lo que necesita (cotizar,
// guías, facturar) sin ninguna pantalla extra.
const _enlacesBase = [
  _EnlaceNav('/cotizador', 'Cotizador', Icons.calculate_outlined),
  _EnlaceNav('/cotizaciones', 'Mis cotizaciones', Icons.description_outlined),
  _EnlaceNav('/guias', 'Mis guías', Icons.local_shipping_outlined),
];

// Solo Vendedor puede dar de alta usuarios ligados a sí mismo (ver
// UsuariosController.RegistrarEnMiGrupo) — ni Mostrador (no tiene grupo
// propio) ni Administrador (usa Registrar directo) necesitan esta pantalla.
// "Mi dashboard" va primero: es la nueva pantalla de aterrizaje con
// gráficas/semáforos del negocio completo (él + su equipo de Agentes) — ver
// DashboardsController.Vendedor. "Mi equipo" solo se muestra si el
// Administrador le habilitó el permiso (ver SesionUsuario.puedeRegistrarUsuarios
// / Usuario.PuedeRegistrarUsuarios) — por default todo Vendedor nace sin él.
// "Clientes" (ver ClientesPage): promueve a pantalla propia la edición de
// datos que antes solo vivía dentro del Cotizador — para un Vendedor trae
// sus propios clientes + los de todo su equipo ("hacia abajo", ver
// ClientesController.ListarMiEquipo), a petición del negocio.
List<_EnlaceNav> _enlacesVendedor(SesionUsuario sesion) => [
      const _EnlaceNav('/vendedor/dashboard', 'Mi dashboard', Icons.dashboard_outlined),
      ..._enlacesBase,
      const _EnlaceNav('/clientes', 'Clientes', Icons.people_outline),
      if (sesion.puedeRegistrarUsuarios)
        const _EnlaceNav('/equipo', 'Mi equipo', Icons.groups_outlined),
    ];

// Agente y Mostrador comparten el mismo dashboard de autoservicio ("Mi
// dashboard") — ver DashboardsController.MiDashboard. "Clientes" aquí solo
// trae los suyos propios (ver ClientesPage/ClientesController.ListarPorVendedor
// con su propio id) — a diferencia de Vendedor, sin equipo que agregar.
const _enlacesAgenteMostrador = [
  _EnlaceNav('/mi-dashboard', 'Mi dashboard', Icons.dashboard_outlined),
  ..._enlacesBase,
  _EnlaceNav('/clientes', 'Clientes', Icons.people_outline),
];

// Los invitados usan la cuenta reservada Invitado, COMPARTIDA por cualquier
// persona que entre así: mostrarles "Mis cotizaciones"/"Mis guías" mezclaría
// el historial de distintos invitados anónimos entre sí, así que solo ven
// el Cotizador.
const _enlacesInvitado = [
  _EnlaceNav('/cotizador', 'Cotizador', Icons.calculate_outlined),
];

// Rol Soporte: sin Cotizador/Mis guías propias (no es un vendedor) — solo su
// propio panel de "cualquier guía". También se le muestra a Administrador
// (ver AppScaffold.build), como una sección aparte de "Administración".
const _enlacesSoporte = [
  _EnlaceNav('/soporte/guias', 'Soporte de guías', Icons.support_agent_outlined),
];

// Bandeja centralizada de cancelaciones (solicitudes pendientes + historial
// de guías/facturas ya canceladas, ver CancelacionesPage) — sección PROPIA
// del Drawer, no anidada dentro de "Soporte" ni "Administración", por pedido
// explícito del usuario 2026-09-14: antes las solicitudes quedaban
// escondidas como una pestaña más de "Soporte de guías". Mismo criterio de
// visibilidad que _enlacesSoporte (Soporte y Administrador).
const _enlacesCancelaciones = [
  _EnlaceNav('/cancelaciones', 'Cancelaciones', Icons.cancel_outlined),
];

const _enlacesAdmin = [
  _EnlaceNav('/admin/dashboard', 'Dashboard', Icons.dashboard_outlined),
  _EnlaceNav('/admin/empresa', 'Datos de la empresa', Icons.business_outlined),
  _EnlaceNav('/admin/usuarios', 'Usuarios', Icons.person_add_alt_1_outlined),
  _EnlaceNav('/admin/vendedores', 'Vendedores', Icons.groups_outlined),
  // Catálogo administrable de segmentos comerciales (ver SegmentoComercial
  // en el backend) — reemplaza al viejo enum Segmento fijo en código.
  _EnlaceNav('/admin/segmentos-comerciales', 'Segmentos comerciales', Icons.sell_outlined),
  // A diferencia del resto de esta lista, ClientesPage elige por su cuenta
  // qué mostrarle a Administrador (selector de vendedor primero — ver
  // ClientesPage._ClientesAdmin) en vez de una pantalla de administración
  // dedicada: la lista completa de clientes de toda la plataforma sin
  // acotar sería inmanejable.
  _EnlaceNav('/clientes', 'Clientes', Icons.people_outline),
  _EnlaceNav('/admin/proveedores', 'Proveedores', Icons.local_shipping),
  _EnlaceNav('/admin/tarifarios', 'Tarifarios', Icons.price_change_outlined),
  // Matrices de costos por cuenta, zonas y recargos por paquetería (ver
  // Cuenta.ModoCosteo en el backend).
  _EnlaceNav('/admin/costeo', 'Matrices de costos', Icons.grid_on_outlined),
  _EnlaceNav('/admin/guias-masivas', 'Guías masivas', Icons.upload_file_outlined),
  // Guías generadas fuera de la app (ver HistoricoGuiasPage).
  _EnlaceNav('/admin/historico-guias', 'Importar histórico', Icons.history_edu_outlined),
  _EnlaceNav('/admin/comisiones', 'Comisiones', Icons.percent),
  _EnlaceNav('/admin/facturas', 'Facturación', Icons.receipt_long_outlined),
  _EnlaceNav('/admin/conciliaciones', 'Auditoría Proveedor', Icons.fact_check_outlined),
  _EnlaceNav('/admin/pagos', 'Crédito y Prepago', Icons.account_balance_wallet_outlined),
  _EnlaceNav('/admin/conciliacion-bancaria', 'Conciliación de movimientos', Icons.account_balance_outlined),
  _EnlaceNav('/admin/llaves-api', 'Llaves API', Icons.vpn_key_outlined),
];

// Panel de Reportes (Administrador): comisiones consolidado, cartera de
// clientes, guías con filtros y tarifarios en riesgo — sección propia en el
// Drawer, separada de las pantallas de administración (que son de captura,
// no de consulta).
const _enlacesReportes = [
  _EnlaceNav('/admin/reportes', 'Reportes', Icons.bar_chart_outlined),
];

/// Los tres módulos delegables a un Usuario Administrativo (ver
/// PermisoAdministrativo) — filtrados por cachucha: un Administrador los ve
/// todos (tienePermiso es siempre true para él, ver SesionUsuario), un
/// Administrativo solo los que tiene asignados.
List<_EnlaceNav> _enlacesModulosDelegados(SesionUsuario sesion) => [
      if (sesion.tienePermiso(PermisoAdministrativo.proveedoresGasto))
        const _EnlaceNav('/admin-delegado/proveedores-gasto', 'Proveedores de gasto', Icons.local_shipping_outlined),
      if (sesion.tienePermiso(PermisoAdministrativo.ingresos))
        const _EnlaceNav('/admin-delegado/ingresos', 'Ingresos', Icons.payments_outlined),
      if (sesion.tienePermiso(PermisoAdministrativo.cobranza))
        const _EnlaceNav('/admin-delegado/cobranza', 'Cobranza', Icons.request_quote_outlined),
    ];

/// Shell de navegación compartido por todas las pantallas autenticadas
/// (equivalente a AppLayout.tsx): AppBar con el nombre del usuario y botón
/// de cerrar sesión, y un menú lateral con las secciones de Vendedor y,
/// solo si el rol es Administrador, las de Administración.
class AppScaffold extends ConsumerWidget {
  const AppScaffold({required this.child, required this.rutaActual, super.key});

  final Widget child;
  final String rutaActual;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesion = ref.watch(authControllerProvider).valueOrNull;
    // Invitado (cuenta compartida) solo ve el Cotizador; Vendedor ve además
    // "Mi equipo" (y "Mi dashboard" del negocio completo, él + su equipo);
    // Agente/Mostrador ven su propio "Mi dashboard" de autoservicio;
    // Administrativo ve solo los módulos para los que tiene cachucha (sin
    // Cotizador/guías propias, no es un vendedor); Administrador ve la base
    // de 3 pantallas (además de las de administración —con su propio
    // "Dashboard" global— agregadas más abajo, en el propio Drawer).
    final enlacesBase = switch (sesion) {
      null => _enlacesBase,
      _ when sesion.esInvitado => _enlacesInvitado,
      _ when sesion.esSoporte => [..._enlacesSoporte, ..._enlacesCancelaciones],
      _ when sesion.esAdministrativo => _enlacesModulosDelegados(sesion),
      _ when sesion.rol == RolUsuario.vendedor => _enlacesVendedor(sesion),
      _ when sesion.esAgente || sesion.esMostrador => _enlacesAgenteMostrador,
      _ => _enlacesBase,
    };
    final enlaces = sesion?.esAdministrador == true
        ? [
            ...enlacesBase,
            ..._enlacesSoporte,
            ..._enlacesCancelaciones,
            ..._enlacesAdmin,
            ..._enlacesModulosDelegados(sesion!),
            ..._enlacesReportes,
          ]
        : enlacesBase;

    Widget construirTitulo() {
      if (rutaActual == '/perfil') return const Text('Mi perfil');
      final actual = enlaces.where((e) => e.ruta == rutaActual);
      return Text(actual.isNotEmpty ? actual.first.etiqueta : AppConfig.nombreApp);
    }

    return Scaffold(
      appBar: AppBar(
        title: construirTitulo(),
        actions: [
          if (sesion != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Center(child: Text(sesion.nombre, style: const TextStyle(color: Colors.white))),
            ),
          // Invitado es una cuenta compartida (ver ObtenerOCrearUsuarioInvitadoCommand
          // en el backend) sin dueño real — no tiene sentido que edite "su"
          // perfil ni cambie "su" contraseña, así que ni se le muestra el
          // botón (el router igual la rebota si teclea /perfil a mano).
          if (sesion != null && !sesion.esInvitado)
            IconButton(
              tooltip: 'Mi perfil',
              icon: const Icon(Icons.person_outline),
              onPressed: () => context.go('/perfil'),
            ),
          IconButton(
            tooltip: 'Cerrar sesión',
            icon: const Icon(Icons.logout),
            onPressed: () => ref.read(authControllerProvider.notifier).cerrarSesion(),
          ),
        ],
      ),
      drawer: Drawer(
        child: SafeArea(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              DrawerHeader(
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Row(
                      children: [
                        Image.asset(AppConfig.logoIconoAsset, height: 36),
                        const SizedBox(width: 10),
                        const Text(
                          AppConfig.nombreApp,
                          style: TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                    if (sesion != null)
                      Text(
                        '${sesion.nombre} · ${sesion.rol.etiqueta}',
                        style: const TextStyle(color: Colors.white70),
                      ),
                  ],
                ),
              ),
              if (sesion != null && sesion.esAdministrativo && enlacesBase.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Todavía no tienes ningún módulo asignado. Pídele a un Administrador que te dé una cachucha '
                    '(Proveedores de gasto, Ingresos o Cobranza).',
                    style: TextStyle(fontStyle: FontStyle.italic),
                  ),
                ),
              for (final enlace in enlacesBase) _itemNav(context, enlace, rutaActual),
              if (sesion?.esAdministrador == true) ...[
                const Divider(),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text('Soporte', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                for (final enlace in _enlacesSoporte) _itemNav(context, enlace, rutaActual),
                const Divider(),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text('Cancelaciones', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                for (final enlace in _enlacesCancelaciones) _itemNav(context, enlace, rutaActual),
                const Divider(),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text('Administración', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                for (final enlace in _enlacesAdmin) _itemNav(context, enlace, rutaActual),
                const Divider(),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text('Módulos delegables', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                for (final enlace in _enlacesModulosDelegados(sesion!)) _itemNav(context, enlace, rutaActual),
                const Divider(),
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
                  child: Text('Reportes', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
                for (final enlace in _enlacesReportes) _itemNav(context, enlace, rutaActual),
              ],
            ],
          ),
        ),
      ),
      body: SafeArea(child: child),
    );
  }

  Widget _itemNav(BuildContext context, _EnlaceNav enlace, String rutaActual) {
    final seleccionado = enlace.ruta == rutaActual;
    return ListTile(
      leading: Icon(enlace.icono),
      title: Text(enlace.etiqueta),
      selected: seleccionado,
      onTap: () {
        Navigator.of(context).pop();
        if (!seleccionado) context.go(enlace.ruta);
      },
    );
  }
}

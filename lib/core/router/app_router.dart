import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../features/admin/comisiones_page.dart';
import '../../features/admin/conciliacion_bancaria_page.dart';
import '../../features/admin/costeo_page.dart';
import '../../features/admin/guias_masivas_page.dart';
import '../../features/admin/historico_guias_page.dart';
import '../../features/admin/conciliaciones_page.dart';
import '../../features/admin/empresa_page.dart';
import '../../features/admin/facturas_page.dart';
import '../../features/admin/llaves_api_page.dart';
import '../../features/admin/pagos_page.dart';
import '../../features/admin/proveedores_page.dart';
import '../../features/admin/segmentos_comerciales_page.dart';
import '../../features/admin/usuarios_page.dart';
import '../../features/admin/vendedores_page.dart';
import '../../features/admin_delegado/cobranza_page.dart';
import '../../features/admin_delegado/ingresos_page.dart';
import '../../features/admin_delegado/proveedores_gasto_page.dart';
import '../../features/auth/login_page.dart';
import '../../features/cancelaciones/cancelaciones_page.dart';
import '../../features/clientes/clientes_page.dart';
import '../../features/auth/splash_page.dart';
import '../../features/cotizaciones/mis_cotizaciones_page.dart';
import '../../features/cotizador/cotizador_page.dart';
import '../../features/dashboard/admin_dashboard_page.dart';
import '../../features/dashboard/mi_dashboard_page.dart';
import '../../features/dashboard/vendedor_dashboard_page.dart';
import '../../features/equipo/mi_equipo_page.dart';
import '../../features/guias/mis_guias_page.dart';
import '../../features/perfil/perfil_page.dart';
import '../../features/reportes/reportes_page.dart';
import '../../features/sla/sla_page.dart';
import '../../features/soporte/soporte_guias_page.dart';
import '../../features/soporte/soporte_tickets_page.dart';
import '../../features/tickets/detalle_ticket_page.dart';
import '../../features/tickets/mis_tickets_page.dart';
import '../../features/tickets/nuevo_ticket_page.dart';
import '../../features/vendedor/mis_facturas_page.dart';
import '../../models/usuario.dart';
import '../auth/auth_controller.dart';
import '../auth/sesion_usuario.dart';
import '../widgets/app_scaffold.dart';
import '../../models/guia.dart';

/// Notifica a go_router cuando cambia el estado de autenticación, para que
/// vuelva a evaluar `redirect` sin depender de un rebuild manual de la UI.
class _NotificadorSesion extends ChangeNotifier {
  _NotificadorSesion(Ref ref) {
    ref.listen<AsyncValue<dynamic>>(authControllerProvider, (_, __) => notifyListeners());
  }
}

/// Ruta de aterrizaje de un Usuario Administrativo: el primer módulo (en
/// este orden) para el que tenga cachucha — ver PermisoAdministrativo. Si
/// todavía no tiene ninguna (recién dado de alta, antes de que un
/// Administrador le asigne algo), cae a "Mi perfil".
String _rutaAdministrativo(SesionUsuario sesion) {
  if (sesion.tienePermiso(PermisoAdministrativo.proveedoresGasto)) return '/admin-delegado/proveedores-gasto';
  if (sesion.tienePermiso(PermisoAdministrativo.ingresos)) return '/admin-delegado/ingresos';
  if (sesion.tienePermiso(PermisoAdministrativo.cobranza)) return '/admin-delegado/cobranza';
  return '/perfil';
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final notificadorSesion = _NotificadorSesion(ref);
  ref.onDispose(notificadorSesion.dispose);

  return GoRouter(
    initialLocation: '/splash',
    refreshListenable: notificadorSesion,
    redirect: (context, state) {
      final authController = ref.read(authControllerProvider.notifier);
      final authState = ref.read(authControllerProvider);
      final enSplash = state.matchedLocation == '/splash';

      if (!authController.sesionInicialCargada) {
        return enSplash ? null : '/splash';
      }

      final sesion = authState.valueOrNull;
      final vaALogin = state.matchedLocation == '/login';

      if (sesion == null) {
        return vaALogin ? null : '/login';
      }

      if (vaALogin || enSplash) {
        if (sesion.esSoporte) return '/soporte/guias';
        if (sesion.esAdministrativo) return _rutaAdministrativo(sesion);
        return '/cotizador';
      }

      final esRutaAdminDelegado = state.matchedLocation.startsWith('/admin-delegado');
      if (sesion.esAdministrativo && !esRutaAdminDelegado && state.matchedLocation != '/perfil') {
        return _rutaAdministrativo(sesion);
      }
      if (esRutaAdminDelegado && !sesion.esAdministrativo && !sesion.esAdministrador) {
        return '/cotizador';
      }
      if (esRutaAdminDelegado && !sesion.esAdministrador) {
        final permisoDeLaRuta = switch (state.matchedLocation) {
          '/admin-delegado/proveedores-gasto' => PermisoAdministrativo.proveedoresGasto,
          '/admin-delegado/ingresos' => PermisoAdministrativo.ingresos,
          '/admin-delegado/cobranza' => PermisoAdministrativo.cobranza,
          _ => null,
        };
        if (permisoDeLaRuta != null && !sesion.tienePermiso(permisoDeLaRuta)) {
          return _rutaAdministrativo(sesion);
        }
      }

      // Guías masivas (2026-10-02): permitido a Admin (siempre) y a
      // Vendedor/Agente con el permiso PuedeGuiasMasivas.
      final esRutaGuiasMasivas = state.matchedLocation == '/admin/guias-masivas';
      final puedeGuiasMasivas = sesion.esAdministrador ||
          ((sesion.rol == RolUsuario.vendedor || sesion.esAgente) && sesion.puedeGuiasMasivas);

      // Reportes (2026-10-02): permitido a Admin (siempre) y a Vendedor/
      // Agente/Mostrador (ven su scope piramidal).
      final esRutaReportes = state.matchedLocation == '/admin/reportes';
      final puedeVerReportes = sesion.esAdministrador ||
          sesion.rol == RolUsuario.vendedor ||
          sesion.esAgente ||
          sesion.esMostrador;

      final esRutaAdmin = state.matchedLocation.startsWith('/admin') && !esRutaAdminDelegado;
      if (esRutaAdmin && !sesion.esAdministrador) {
        if (!(esRutaGuiasMasivas && puedeGuiasMasivas) && !(esRutaReportes && puedeVerReportes)) {
          return '/cotizador';
        }
      }

      final esRutaSoporte = state.matchedLocation.startsWith('/soporte');
      if (esRutaSoporte && !(sesion.esAdministrador || sesion.esSoporte)) {
        return '/cotizador';
      }

      final esRutaCancelaciones = state.matchedLocation.startsWith('/cancelaciones');
      final puedeVerCancelaciones = sesion.esAdministrador ||
          sesion.esSoporte ||
          sesion.rol == RolUsuario.vendedor ||
          sesion.esAgente ||
          sesion.esMostrador;
      if (esRutaCancelaciones && !puedeVerCancelaciones) {
        return '/cotizador';
      }

      // "Mis facturas" es exclusiva de los roles vendedores reales.
      final esRutaMisFacturas = state.matchedLocation == '/mis-facturas';
      final puedeVerMisFacturas = sesion.rol == RolUsuario.vendedor ||
          sesion.esAgente ||
          sesion.esMostrador;
      if (esRutaMisFacturas && !puedeVerMisFacturas) {
        return '/cotizador';
      }

      // SLA (2026-10-03): accesible a Admin/Administrativo/Soporte (ven todo)
      // y a Vendedor/Agente/Mostrador (ven su scope piramidal).
      final esRutaSla = state.matchedLocation == '/sla';
      final puedeVerSla = sesion.esAdministrador ||
          sesion.esAdministrativo ||
          sesion.esSoporte ||
          sesion.rol == RolUsuario.vendedor ||
          sesion.esAgente ||
          sesion.esMostrador;
      if (esRutaSla && !puedeVerSla) {
        return '/cotizador';
      }

      final esRutaTickets = state.matchedLocation.startsWith('/tickets');
      if (esRutaTickets && sesion.esInvitado) {
        return '/cotizador';
      }

      if (sesion.esInvitado && state.matchedLocation != '/cotizador') {
        return '/cotizador';
      }

      if (sesion.esSoporte &&
          !esRutaSoporte &&
          !esRutaCancelaciones &&
          !esRutaSla &&
          !esRutaTickets &&
          state.matchedLocation != '/perfil') {
        return '/soporte/guias';
      }

      if (state.matchedLocation == '/equipo' && sesion.rol != RolUsuario.vendedor) {
        return '/cotizador';
      }

      if (state.matchedLocation == '/vendedor/dashboard' && sesion.rol != RolUsuario.vendedor) {
        return '/cotizador';
      }
      if (state.matchedLocation == '/mi-dashboard' && !(sesion.esAgente || sesion.esMostrador)) {
        return '/cotizador';
      }

      return null;
    },
    routes: [
      GoRoute(path: '/splash', builder: (context, state) => const SplashPage()),
      GoRoute(path: '/login', builder: (context, state) => const LoginPage()),
      ShellRoute(
        builder: (context, state, child) => AppScaffold(rutaActual: state.matchedLocation, child: child),
        routes: [
          GoRoute(path: '/cotizador', builder: (context, state) => const CotizadorPage()),
          GoRoute(path: '/cotizaciones', builder: (context, state) => const MisCotizacionesPage()),
          GoRoute(path: '/guias', builder: (context, state) => const MisGuiasPage()),
          GoRoute(path: '/mis-facturas', builder: (context, state) => const MisFacturasPage()),
          GoRoute(path: '/sla', builder: (context, state) => const SlaPage()),
          GoRoute(path: '/soporte/guias', builder: (context, state) => const SoporteGuiasPage()),
          GoRoute(path: '/soporte/tickets', builder: (context, state) => const SoporteTicketsPage()),
          GoRoute(path: '/cancelaciones', builder: (context, state) => const CancelacionesPage()),
          GoRoute(path: '/equipo', builder: (context, state) => const MiEquipoPage()),
          GoRoute(path: '/clientes', builder: (context, state) => const ClientesPage()),
          GoRoute(path: '/perfil', builder: (context, state) => const PerfilPage()),
          // ─── Tickets ─────────────────────────────────────────────
          GoRoute(path: '/tickets', builder: (context, state) => const MisTicketsPage()),
          GoRoute(
            path: '/tickets/nuevo',
            builder: (context, state) => NuevoTicketPage(
              guiaInicial: state.extra as GuiaDto?,
            ),
          ),
          GoRoute(
            path: '/tickets/:id',
            builder: (context, state) => DetalleTicketPage(ticketId: state.pathParameters['id']!),
          ),
          // ─── Dashboards ──────────────────────────────────────────
          GoRoute(path: '/vendedor/dashboard', builder: (context, state) => const VendedorDashboardPage()),
          GoRoute(path: '/mi-dashboard', builder: (context, state) => const MiDashboardPage()),
          GoRoute(path: '/admin/dashboard', builder: (context, state) => const AdminDashboardPage()),
          // ─── Admin ───────────────────────────────────────────────
          GoRoute(path: '/admin/usuarios', builder: (context, state) => const UsuariosPage()),
          GoRoute(path: '/admin/vendedores', builder: (context, state) => const VendedoresPage()),
          GoRoute(path: '/admin/segmentos-comerciales', builder: (context, state) => const SegmentosComercialesPage()),
          GoRoute(path: '/admin/proveedores', builder: (context, state) => const ProveedoresPage()),
          GoRoute(path: '/admin/guias-masivas', builder: (context, state) => const GuiasMasivasPage()),
          GoRoute(path: '/admin/historico-guias', builder: (context, state) => const HistoricoGuiasPage()),
          GoRoute(
            path: '/admin/costeo',
            builder: (context, state) => CosteoPage(cuentaIdInicial: state.uri.queryParameters['cuentaId']),
          ),
          GoRoute(path: '/admin/comisiones', builder: (context, state) => const ComisionesPage()),
          GoRoute(path: '/admin/facturas', builder: (context, state) => const FacturasPage()),
          GoRoute(path: '/admin/conciliaciones', builder: (context, state) => const ConciliacionesPage()),
          GoRoute(path: '/admin/conciliacion-bancaria', builder: (context, state) => const ConciliacionBancariaPage()),
          GoRoute(path: '/admin/pagos', builder: (context, state) => const PagosPage()),
          GoRoute(path: '/admin/llaves-api', builder: (context, state) => const LlavesApiPage()),
          GoRoute(path: '/admin/empresa', builder: (context, state) => const EmpresaPage()),
          GoRoute(path: '/admin/reportes', builder: (context, state) => const ReportesPage()),
          // Módulos delegables a un Usuario Administrativo.
          GoRoute(path: '/admin-delegado/proveedores-gasto', builder: (context, state) => const ProveedoresGastoPage()),
          GoRoute(path: '/admin-delegado/ingresos', builder: (context, state) => const IngresosPage()),
          GoRoute(path: '/admin-delegado/cobranza', builder: (context, state) => const CobranzaPage()),
        ],
      ),
    ],
    errorBuilder: (context, state) => Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Esa pantalla no existe.'),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () => context.go('/cotizador'),
              child: const Text('Ir al cotizador'),
            ),
          ],
        ),
      ),
    ),
  );
});

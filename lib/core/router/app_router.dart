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
import '../../features/admin/tarifarios_page.dart';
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
import '../../features/soporte/soporte_guias_page.dart';
import '../../models/usuario.dart';
import '../auth/auth_controller.dart';
import '../auth/sesion_usuario.dart';
import '../widgets/app_scaffold.dart';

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
/// Administrador le asigne algo), cae a "Mi perfil": no tiene ningún módulo
/// que mostrar, pero sí puede cambiar su propia contraseña.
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

      // Solo mientras se resuelve la sesión guardada al arrancar la app (una
      // sola vez) nos quedamos en /splash — ninguna pantalla protegida puede
      // construirse sin un usuario actual resuelto. Un `isLoading` posterior
      // (por ejemplo, mientras `iniciarSesion` procesa el login) NO debe
      // sacar al usuario de /login a medio intento; ese loading ya lo
      // maneja la propia LoginPage con su spinner.
      if (!authController.sesionInicialCargada) {
        return enSplash ? null : '/splash';
      }

      final sesion = authState.valueOrNull;
      final vaALogin = state.matchedLocation == '/login';

      if (sesion == null) {
        return vaALogin ? null : '/login';
      }

      if (vaALogin || enSplash) {
        // Soporte no tiene Cotizador propio (no es un vendedor) — entra
        // directo a su panel. Administrativo tampoco es un vendedor —
        // entra directo al primer módulo delegado que tenga.
        if (sesion.esSoporte) return '/soporte/guias';
        if (sesion.esAdministrativo) return _rutaAdministrativo(sesion);
        return '/cotizador';
      }

      // Administrativo: sin Cotizador/guías/equipo propios (no es un
      // vendedor) ni acceso a la sección /admin (esa sigue siendo exclusiva
      // de Administrador — la gestión de usuarios/roles/configuración nunca
      // se delega). Se confina a sus rutas /admin-delegado/*, más "Mi
      // perfil" para su propia contraseña — mismo criterio que Soporte.
      final esRutaAdminDelegado = state.matchedLocation.startsWith('/admin-delegado');
      if (sesion.esAdministrativo && !esRutaAdminDelegado && state.matchedLocation != '/perfil') {
        return _rutaAdministrativo(sesion);
      }
      if (esRutaAdminDelegado && !sesion.esAdministrativo && !sesion.esAdministrador) {
        return '/cotizador';
      }
      // Dentro de /admin-delegado, cada módulo exige su propia cachucha
      // (o ser Administrador, que las tiene todas) — un Administrativo con
      // solo Ingresos que teclea /admin-delegado/cobranza a mano rebota a
      // su propio módulo, igual que /admin con cualquier otro rol.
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

      final esRutaAdmin = state.matchedLocation.startsWith('/admin') && !esRutaAdminDelegado;
      if (esRutaAdmin && !sesion.esAdministrador) {
        return '/cotizador';
      }

      // El panel de Soporte lo puede usar tanto Soporte como Administrador
      // (ver AppScaffold) — cualquier otro rol que teclee la URL a mano
      // rebota al Cotizador, igual que con /admin.
      final esRutaSoporte = state.matchedLocation.startsWith('/soporte');
      if (esRutaSoporte && !(sesion.esAdministrador || sesion.esSoporte)) {
        return '/cotizador';
      }

      // Cancelaciones (bandeja de solicitudes + historial de guías/facturas
      // canceladas, ver CancelacionesPage) — mismo criterio de acceso que
      // Soporte: Administrador o Soporte, cualquier otro rebota al Cotizador.
      final esRutaCancelaciones = state.matchedLocation.startsWith('/cancelaciones');
      if (esRutaCancelaciones && !(sesion.esAdministrador || sesion.esSoporte)) {
        return '/cotizador';
      }

      // La cuenta Invitado es compartida por cualquiera que entre así (ver
      // ObtenerOCrearUsuarioInvitadoCommand en el backend): "Mis
      // cotizaciones"/"Mis guías" mezclarían el historial de distintos
      // invitados anónimos, así que solo puede ver el Cotizador — el Drawer
      // ya no le muestra esos enlaces, pero esto cubre también una URL
      // tecleada a mano o un enlace directo.
      if (sesion.esInvitado && state.matchedLocation != '/cotizador') {
        return '/cotizador';
      }

      // Soporte no es un vendedor: no tiene Cotizador/Mis cotizaciones/Mis
      // guías propias — se confina a su panel, igual que Invitado al suyo.
      // "Mi perfil" es la única excepción: como cualquier otro rol real
      // (a diferencia de Invitado, cuenta compartida sin dueño), Soporte
      // también necesita poder cambiar su propia contraseña/datos.
      if (sesion.esSoporte && !esRutaSoporte && !esRutaCancelaciones && state.matchedLocation != '/perfil') {
        return '/soporte/guias';
      }

      // "Mi equipo" (dar de alta usuarios ligados a uno mismo) es exclusivo
      // de Vendedor — ni Mostrador (no tiene grupo propio) ni Administrador
      // (usa Registrar directo, con rol y agrupador libres) lo necesitan.
      if (state.matchedLocation == '/equipo' && sesion.rol != RolUsuario.vendedor) {
        return '/cotizador';
      }

      // Cada rol tiene su propio dashboard — ver DashboardsController: el de
      // Vendedor ya incluye a su equipo completo, así que no necesita el de
      // Administrador ni el de Agente/Mostrador, y viceversa.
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
          GoRoute(path: '/soporte/guias', builder: (context, state) => const SoporteGuiasPage()),
          GoRoute(path: '/cancelaciones', builder: (context, state) => const CancelacionesPage()),
          GoRoute(path: '/equipo', builder: (context, state) => const MiEquipoPage()),
          GoRoute(path: '/clientes', builder: (context, state) => const ClientesPage()),
          GoRoute(path: '/perfil', builder: (context, state) => const PerfilPage()),
          GoRoute(path: '/vendedor/dashboard', builder: (context, state) => const VendedorDashboardPage()),
          GoRoute(path: '/mi-dashboard', builder: (context, state) => const MiDashboardPage()),
          GoRoute(path: '/admin/dashboard', builder: (context, state) => const AdminDashboardPage()),
          GoRoute(path: '/admin/usuarios', builder: (context, state) => const UsuariosPage()),
          GoRoute(path: '/admin/vendedores', builder: (context, state) => const VendedoresPage()),
          GoRoute(path: '/admin/segmentos-comerciales', builder: (context, state) => const SegmentosComercialesPage()),
          GoRoute(path: '/admin/proveedores', builder: (context, state) => const ProveedoresPage()),
          GoRoute(path: '/admin/tarifarios', builder: (context, state) => const TarifariosPage()),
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
          // Módulos delegables a un Usuario Administrativo (ver
          // PermisoAdministrativo) — Administrador también los usa, con
          // acceso a los tres sin importar la cachucha (ver el redirect de
          // arriba).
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

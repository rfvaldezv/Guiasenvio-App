import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../models/factura.dart';
import '../../models/guia.dart';
import '../../services/usuarios_service.dart';
import '../admin/buscar_facturas_tab.dart';
import '../soporte/buscar_guias_tab.dart';

/// Bandeja centralizada de cancelaciones — sección propia del menú (pedido
/// explícito del usuario 2026-09-14: "solicitudes, cancelar (acción) y
/// canceladas" en un solo lugar, no repartidas entre Soporte y Facturación).
///
/// Antes, las solicitudes de cancelación de guía vivían escondidas como 3ª
/// pestaña de "Soporte de guías", y las guías/facturas ya canceladas solo se
/// encontraban filtrando a mano en "Buscar guías"/"Buscar facturas" — nada
/// avisaba en el menú que había algo pendiente. Reusa los mismos widgets de
/// búsqueda (BuscarGuiasTab/BuscarFacturasTab) con un estado fijo, así que la
/// acción real de cancelar (no solo verlas) sigue disponible desde aquí.
///
/// El rol Soporte no tiene acceso a Facturación (ver SesionUsuario.esSoporte
/// / app_router.dart), así que solo ve las 2 pestañas de guías; Administrador
/// ve las 3.
class CancelacionesPage extends ConsumerStatefulWidget {
  const CancelacionesPage({super.key});

  @override
  ConsumerState<CancelacionesPage> createState() => _CancelacionesPageState();
}

class _CancelacionesPageState extends ConsumerState<CancelacionesPage> with SingleTickerProviderStateMixin {
  late final bool _esAdministrador;
  late final TabController _tabController;

  Map<String, String> _nombresPorId = {};
  bool _cargandoUsuarios = true;

  @override
  void initState() {
    super.initState();
    // El rol no cambia mientras esta pantalla está abierta — se lee una sola
    // vez, mismo criterio que el resto de las pantallas de esta app.
    _esAdministrador = ref.read(authControllerProvider).valueOrNull?.esAdministrador ?? false;
    _tabController = TabController(length: _esAdministrador ? 3 : 2, vsync: this);
    _cargarUsuarios();
  }

  Future<void> _cargarUsuarios() async {
    try {
      final usuarios = await ref.read(usuariosServiceProvider).listarUsuarios();
      if (mounted) setState(() => _nombresPorId = {for (final u in usuarios) u.id: u.nombre});
    } on ApiException {
      // No es crítico: si falla, BuscarGuiasTab simplemente muestra el id
      // crudo del vendedor en vez de su nombre.
    } finally {
      if (mounted) setState(() => _cargandoUsuarios = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_cargandoUsuarios) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface,
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabs: [
              const Tab(text: 'Solicitudes pendientes'),
              const Tab(text: 'Guías canceladas'),
              if (_esAdministrador) const Tab(text: 'Facturas canceladas'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              BuscarGuiasTab(nombresPorId: _nombresPorId, soloConSolicitudCancelacionPendiente: true),
              BuscarGuiasTab(nombresPorId: _nombresPorId, estadoFijo: EstadoGuia.cancelada),
              if (_esAdministrador) const BuscarFacturasTab(estadoFijo: EstadoFactura.cancelada),
            ],
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../models/factura.dart';
import '../../models/guia.dart';
import '../../models/usuario.dart';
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
///
/// Toggle "Solo míos / Todo mi equipo" (2026-10-02): visible SOLO para
/// Vendedor (Agente/Mostrador no tienen equipo debajo, y Admin/Soporte ven
/// todo por default). Cuando está en "Solo míos", se manda soloMios=true al
/// backend, que acota el scope únicamente al usuario autenticado.
class CancelacionesPage extends ConsumerStatefulWidget {
  const CancelacionesPage({super.key});

  @override
  ConsumerState<CancelacionesPage> createState() => _CancelacionesPageState();
}

class _CancelacionesPageState extends ConsumerState<CancelacionesPage> with SingleTickerProviderStateMixin {
  late final bool _esAdministrador;
  late final bool _puedeVerEquipo;
  late final TabController _tabController;

  Map<String, String> _nombresPorId = {};
  bool _soloMios = false;

  @override
  void initState() {
    super.initState();
    final sesion = ref.read(authControllerProvider).valueOrNull;
    _esAdministrador = sesion?.esAdministrador ?? false;
    // Solo el Vendedor tiene equipo debajo (Agente y Mostrador son hojas de
    // la pirámide). El toggle solo se muestra si aplica.
    _puedeVerEquipo = sesion != null &&
        sesion.rol == RolUsuario.vendedor;
    // Por default: "Solo míos" (coherente con Mis Guías / Mis Facturas).
    _soloMios = _puedeVerEquipo;

    _tabController = TabController(length: _esAdministrador ? 3 : 2, vsync: this);

    // Los nombres de vendedor se cargan en segundo plano (no bloquean la UI):
    // el backend YA resuelve guia.vendedorNombre/clienteNombre (ver
    // GuiaDto), así que este mapa es solo un respaldo por si alguna respuesta
    // vieja en caché no los trae.
    _cargarNombresDeVendedor();
  }

  Future<void> _cargarNombresDeVendedor() async {
    try {
      final usuarios = await ref.read(usuariosServiceProvider).listarUsuarios();
      if (mounted) setState(() => _nombresPorId = {for (final u in usuarios) u.id: u.nombre});
    } on ApiException {
      // Silencioso a propósito: el backend ya resuelve los nombres. Si este
      // respaldo falla (p. ej. 403 para vendedor), no pasa nada.
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Toggle "Solo míos / Todo mi equipo" (solo Vendedor).
        if (_puedeVerEquipo)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.filter_alt_outlined, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('Ver cancelaciones de:', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment<bool>(
                          value: true,
                          label: Text('Solo míos'),
                          icon: Icon(Icons.person_outline, size: 18),
                        ),
                        ButtonSegment<bool>(
                          value: false,
                          label: Text('Todo mi equipo'),
                          icon: Icon(Icons.groups_outlined, size: 18),
                        ),
                      ],
                      selected: {_soloMios},
                      onSelectionChanged: (seleccion) => setState(() => _soloMios = seleccion.first),
                    ),
                  ],
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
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
              // El ValueKey(_soloMios) fuerza que Flutter reconstruya el
              // widget cuando cambia el toggle → initState() corre de nuevo →
              // _buscar() se dispara con el nuevo scope.
              BuscarGuiasTab(
                key: ValueKey('solicitudes-$_soloMios'),
                nombresPorId: _nombresPorId,
                soloConSolicitudCancelacionPendiente: true,
                soloMios: _soloMios,
              ),
              BuscarGuiasTab(
                key: ValueKey('canceladas-$_soloMios'),
                nombresPorId: _nombresPorId,
                estadoFijo: EstadoGuia.cancelada,
                soloMios: _soloMios,
              ),
              if (_esAdministrador)
                const BuscarFacturasTab(estadoFijo: EstadoFactura.cancelada),
            ],
          ),
        ),
      ],
    );
  }
}

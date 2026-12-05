import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/guia.dart';
import '../../services/guias_service.dart';
import '../soporte/buscar_guias_tab.dart';

/// Pantalla "Mis Guías".
///
/// Desde 2026-12-04 esta pantalla se simplificó: la búsqueda y el listado
/// se delegan a [BuscarGuiasTab] (el mismo widget reutilizable que usa
/// Soporte y Cancelaciones). Esto le da al usuario:
///
///   - Barra de búsqueda por folio/origen/destino.
///   - Filtros básicos: estado, rango de fechas.
///   - Filtros avanzados (panel "Más filtros"): canal, tipo de pago,
///     paquetería, "solo sin cobro" (para auditar fraudes).
///   - Acciones por guía: Ver PDF, Rastrear, Solicitar factura, Solicitar
///     recolección, Reportar problema, Solicitar/Cancelar cancelación.
///
/// El toggle "Solo míos / Todo mi equipo" se mantiene aquí (arriba del
/// tab): controla el parámetro [soloMios] que se pasa a [BuscarGuiasTab].
///
///   - "Solo míos"     → soloMios=true  → backend acota al usuario.
///   - "Todo mi equipo" → soloMios=false → backend devuelve el scope
///     piramidal del usuario (él + subordinados). Para Admin/Soporte/
///     Administrativo, el backend devuelve TODAS las guías del sistema
///     (ver GuiasController.Buscar y el FIX 7 de 2026-12-04).
///
/// El banner de "guías sin facturar" (pool) se mantiene: se carga aparte
/// con el endpoint pool-sin-facturar.
class MisGuiasPage extends ConsumerStatefulWidget {
  const MisGuiasPage({super.key});

  @override
  ConsumerState<MisGuiasPage> createState() => _MisGuiasPageState();
}

class _MisGuiasPageState extends ConsumerState<MisGuiasPage> {
  bool _verEquipo = false;
  PoolFacturacionDto? _pool;
  String? _mensajeError;

  String get _miId => ref.read(authControllerProvider).valueOrNull!.usuarioId;

  @override
  void initState() {
    super.initState();
    _cargarPool();
  }

  Future<void> _cargarPool() async {
    try {
      final pool = await ref.read(guiasServiceProvider).poolSinFacturar(_miId);
      if (mounted) setState(() => _pool = pool);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    }
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Toggle "Solo míos" / "Todo mi equipo".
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
                    child: Text('Ver guías de:', style: TextStyle(fontWeight: FontWeight.w600)),
                  ),
                  SegmentedButton<bool>(
                    segments: const [
                      ButtonSegment<bool>(
                        value: false,
                        label: Text('Solo míos'),
                        icon: Icon(Icons.person_outline, size: 18),
                      ),
                      ButtonSegment<bool>(
                        value: true,
                        label: Text('Todo mi equipo'),
                        icon: Icon(Icons.groups_outlined, size: 18),
                      ),
                    ],
                    selected: {_verEquipo},
                    onSelectionChanged: (seleccion) {
                      setState(() => _verEquipo = seleccion.first);
                    },
                  ),
                ],
              ),
            ),
          ),
        ),
        if (_mensajeError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: ErrorBanner(mensaje: _mensajeError!),
          ),
        if (_pool != null && _pool!.total > 0)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: _bannerPoolSinFacturar(context, _pool!, esquema),
          ),
        // El ValueKey(_verEquipo) fuerza que Flutter reconstruya el widget
        // cuando cambia el toggle → initState() corre de nuevo → _buscar()
        // se dispara con el nuevo scope.
        Expanded(
          child: BuscarGuiasTab(
            key: ValueKey('mis-guias-$_verEquipo'),
            nombresPorId: const {},
            soloMios: !_verEquipo,
	    mostrarAccionesVendedor: true,
          ),
        ),
      ],
    );
  }

  Widget _bannerPoolSinFacturar(BuildContext context, PoolFacturacionDto pool, ColorScheme esquema) {
    return Card(
      margin: EdgeInsets.zero,
      color: esquema.secondaryContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            const Icon(Icons.receipt_long_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Tienes ${pool.total} guía(s) sin facturar: ${pool.sinCliente.length} de mostrador y '
                '${pool.conClientePendiente.length} con cliente pendiente. Si no se solicitan a tiempo, '
                'quedan en el cierre de mes.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/ticket.dart';
import '../../models/ticket_categoria.dart';
import '../../models/usuario.dart';
import '../../services/tickets_service.dart';

/// Pantalla "Mis tickets": lista los tickets creados por el usuario
/// autenticado, con filtros y opción de ver los del equipo (si es
/// Vendedor/Agente/Mostrador con subordinados).
///
/// Toggle "Solo míos / Todo mi equipo" (2026-10-02): mismo patrón visual
/// que ya usan Mis Guías, Mis Facturas, Cancelaciones, Dashboard y Reportes
/// — SegmentedButton dentro de una Card arriba de los filtros.
///
/// Para Soporte/Admin, el enlace del Drawer apunta directo a
/// /soporte/tickets (todos los tickets), así que esta pantalla no se
/// muestra en su menú — pero si teclean la URL a mano, funciona igual
/// (solo que verán "solo los suyos", y no se les muestra el toggle porque
/// no tienen equipo en el sentido piramidal).
class MisTicketsPage extends ConsumerStatefulWidget {
  const MisTicketsPage({super.key});

  @override
  ConsumerState<MisTicketsPage> createState() => _MisTicketsPageState();
}

class _MisTicketsPageState extends ConsumerState<MisTicketsPage> {
  bool _cargando = true;
  String? _mensajeError;
  List<TicketDto> _tickets = [];

  // Filtros
  TicketEstatus? _filtroEstatus;
  String? _filtroCategoriaId;
  bool _incluirCerrados = false;

  /// Toggle "Solo míos" / "Todo mi equipo". Default: solo míos (coherente
  /// con Mis Guías / Mis Facturas / Cancelaciones / Reportes).
  bool _verEquipo = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      final service = ref.read(ticketsServiceProvider);
      final tickets = _verEquipo
          ? await service.listarTicketsEquipo(
              estatus: _filtroEstatus,
              categoriaId: _filtroCategoriaId,
              incluirCerrados: _incluirCerrados,
            )
          : await service.listarMisTickets(
              estatus: _filtroEstatus,
              categoriaId: _filtroCategoriaId,
              incluirCerrados: _incluirCerrados,
            );
      if (mounted) setState(() => _tickets = tickets);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// Abre el detalle del ticket y, al volver, recarga la lista. El detalle
  /// pudo haber cambiado el estatus, cancelado el ticket o agregado
  /// comentarios — sin esta recarga, la lista mostraría datos viejos hasta
  /// que el usuario actualice manualmente.
  Future<void> _abrirDetalle(String ticketId) async {
    await context.push('/tickets/$ticketId');
    if (mounted) _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(authControllerProvider).valueOrNull;
    // Solo Vendedor/Agente/Mostrador pueden ver tickets del equipo.
    final puedeVerEquipo = sesion != null &&
        (sesion.rol == RolUsuario.vendedor ||
         sesion.rol == RolUsuario.agente ||
         sesion.rol == RolUsuario.mostrador);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Mis tickets'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _cargar,
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        // context.push (no context.go) para que al volver del formulario
        // regreses a esta pantalla (MisTickets) en vez de a una ruta fija.
        onPressed: () => context.push('/tickets/nuevo'),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo ticket'),
      ),
      body: Column(
        children: [
          // Toggle "Solo míos / Todo mi equipo" — solo para roles piramidales.
          // Mismo diseño que Mis Guías / Mis Facturas / Cancelaciones /
          // Reportes: SegmentedButton dentro de una Card.
          if (puedeVerEquipo)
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
                        child: Text('Ver tickets de:', style: TextStyle(fontWeight: FontWeight.w600)),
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
                          _cargar();
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          _Filtros(
            filtroEstatus: _filtroEstatus,
            filtroCategoriaId: _filtroCategoriaId,
            incluirCerrados: _incluirCerrados,
            onCambioEstatus: (v) {
              setState(() => _filtroEstatus = v);
              _cargar();
            },
            onCambioCategoria: (v) {
              setState(() => _filtroCategoriaId = v);
              _cargar();
            },
            onCambioIncluirCerrados: (v) {
              setState(() => _incluirCerrados = v);
              _cargar();
            },
          ),
          if (_mensajeError != null)
            Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorBanner(mensaje: _mensajeError!),
            ),
          Expanded(
            child: _cargando
                ? const Center(child: CircularProgressIndicator())
                : _tickets.isEmpty
                    ? const Center(child: Text('No hay tickets que coincidan con los filtros.'))
                    : RefreshIndicator(
                        onRefresh: _cargar,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(8, 0, 8, 80),
                          itemCount: _tickets.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, i) => _TicketTile(
                            ticket: _tickets[i],
                            // Callback: cuando el usuario vuelve del detalle,
                            // este tile dispara la recarga de la lista
                            // completa (método del State, no del tile).
                            onVolverDelDetalle: () => _abrirDetalle(_tickets[i].id),
                          ),
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

/// Filtros compartidos: estatus, categoría, incluir cerrados.
class _Filtros extends ConsumerWidget {
  const _Filtros({
    required this.filtroEstatus,
    required this.filtroCategoriaId,
    required this.incluirCerrados,
    required this.onCambioEstatus,
    required this.onCambioCategoria,
    required this.onCambioIncluirCerrados,
  });

  final TicketEstatus? filtroEstatus;
  final String? filtroCategoriaId;
  final bool incluirCerrados;
  final ValueChanged<TicketEstatus?> onCambioEstatus;
  final ValueChanged<String?> onCambioCategoria;
  final ValueChanged<bool> onCambioIncluirCerrados;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Se cargan las categorías una sola vez.
    final categoriasAsync = ref.watch(_categoriasProvider);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<TicketEstatus?>(
                  initialValue: filtroEstatus,
                  decoration: const InputDecoration(labelText: 'Estatus', isDense: true),
                  items: [
                    const DropdownMenuItem<TicketEstatus?>(value: null, child: Text('Todos')),
                    ...TicketEstatus.values.map((e) => DropdownMenuItem<TicketEstatus?>(value: e, child: Text(e.etiqueta))),
                  ],
                  onChanged: onCambioEstatus,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: categoriasAsync.when(
                  loading: () => const LinearProgressIndicator(),
                  error: (_, __) => const Text('Error al cargar categorías'),
                  data: (categorias) => DropdownButtonFormField<String?>(
                    initialValue: filtroCategoriaId,
                    decoration: const InputDecoration(labelText: 'Categoría', isDense: true),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Todas')),
                      ...categorias.map((c) => DropdownMenuItem<String?>(value: c.id, child: Text(c.nombre))),
                    ],
                    onChanged: onCambioCategoria,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              FilterChip(
                label: const Text('Incluir cerrados y cancelados'),
                selected: incluirCerrados,
                onSelected: onCambioIncluirCerrados,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

final _categoriasProvider = FutureProvider<List<TicketCategoriaDto>>((ref) async {
  return ref.watch(ticketsServiceProvider).listarCategorias();
});

/// Tile individual de un ticket en las listas.
///
/// El `onVolverDelDetalle` es un callback que se dispara cuando el usuario
/// regresa del detalle del ticket. Vive en el State padre (_MisTicketsPageState),
/// porque este tile es `StatelessWidget` y no tiene acceso a `_cargar()`
/// ni a `mounted` — ver `_abrirDetalle` en el padre.
class _TicketTile extends StatelessWidget {
  const _TicketTile({
    required this.ticket,
    required this.onVolverDelDetalle,
  });

  final TicketDto ticket;
  final VoidCallback onVolverDelDetalle;

  @override
  Widget build(BuildContext context) {
    final color = _colorDesdeHex(ticket.categoriaSensibilidadColor);
    return ListTile(
      leading: Container(
        width: 6,
        height: 48,
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3)),
      ),
      title: Text('${ticket.numeroTicket} — ${ticket.titulo}'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 2),
          Text(ticket.categoriaNombre, style: Theme.of(context).textTheme.bodySmall),
          if (ticket.guiaNumeroRastreo != null)
            Text('Guía: ${ticket.guiaNumeroRastreo}', style: Theme.of(context).textTheme.bodySmall),
          Text('Creado por ${ticket.creadoPorNombre} · ${_formatearFecha(ticket.fechaCreacion)}',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      trailing: Chip(
        label: Text(ticket.estatusEtiqueta, style: const TextStyle(color: Colors.white, fontSize: 11)),
        backgroundColor: _colorEstatus(ticket.estatus),
        padding: EdgeInsets.zero,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      // context.push (no context.go): apila el detalle para que el "Volver"
      // regrese a MisTickets y no a la ruta hardcodeada /tickets.
      //
      // El callback onVolverDelDetalle lo maneja el State padre: primero
      // navega al detalle, después recarga la lista al volver. Así el
      // tile no necesita saber nada de _cargar ni de mounted.
      onTap: onVolverDelDetalle,
    );
  }
}

// ─── Helpers ────────────────────────────────────────────────────────────

Color _colorDesdeHex(String hex) {
  final limpio = hex.replaceFirst('#', '');
  return Color(int.parse('FF$limpio', radix: 16));
}

Color _colorEstatus(TicketEstatus estatus) => switch (estatus) {
      TicketEstatus.abierto => Colors.blue,
      TicketEstatus.enProceso => Colors.orange,
      TicketEstatus.enEspera => Colors.amber,
      TicketEstatus.resuelto => Colors.green,
      TicketEstatus.cerrado => Colors.grey,
      TicketEstatus.cancelado => Colors.red,
    };

String _formatearFecha(DateTime fecha) {
  final d = fecha.toLocal();
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
}

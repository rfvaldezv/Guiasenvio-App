import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/ticket.dart';
import '../../models/ticket_categoria.dart';
import '../../services/tickets_service.dart';

/// Panel de Soporte: ve TODOS los tickets de la plataforma, con filtros
/// avanzados (estatus, categoría, sensibilidad, fechas, búsqueda).
/// Solo accesible para Soporte y Administrador.
class SoporteTicketsPage extends ConsumerStatefulWidget {
  const SoporteTicketsPage({super.key});

  @override
  ConsumerState<SoporteTicketsPage> createState() => _SoporteTicketsPageState();
}

class _SoporteTicketsPageState extends ConsumerState<SoporteTicketsPage> {
  bool _cargando = true;
  String? _mensajeError;
  List<TicketDto> _tickets = [];

  // Filtros
  TicketEstatus? _filtroEstatus;
  String? _filtroCategoriaId;
  SensibilidadTicket? _filtroSensibilidad;
  String _busqueda = '';
  final _busquedaController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _busquedaController.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      final tickets = await ref.read(ticketsServiceProvider).listarTodos(
            estatus: _filtroEstatus,
            categoriaId: _filtroCategoriaId,
            sensibilidad: _filtroSensibilidad,
            busqueda: _busqueda.isEmpty ? null : _busqueda,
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
    return Scaffold(
      appBar: AppBar(
        title: const Text('Tickets de soporte'),
        actions: [
          IconButton(
            tooltip: 'Actualizar',
            icon: const Icon(Icons.refresh),
            onPressed: _cargar,
          ),
        ],
      ),
      body: Column(
        children: [
          // ─── Barra de búsqueda ──────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: TextField(
              controller: _busquedaController,
              decoration: InputDecoration(
                labelText: 'Buscar por número, título o guía',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _busqueda.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () {
                          _busquedaController.clear();
                          setState(() => _busqueda = '');
                          _cargar();
                        },
                      ),
                border: const OutlineInputBorder(),
                isDense: true,
              ),
              onSubmitted: (v) {
                setState(() => _busqueda = v.trim());
                _cargar();
              },
            ),
          ),

          // ─── Filtros ───────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  // Estatus
                  FilterChip(
                    label: Text(_filtroEstatus == null ? 'Todos los estatus' : _filtroEstatus!.etiqueta),
                    selected: _filtroEstatus != null,
                    onSelected: (_) => _mostrarSelectorEstatus(),
                  ),
                  const SizedBox(width: 8),
                  // Sensibilidad
                  FilterChip(
                    label: Text(_filtroSensibilidad == null
                        ? 'Todas las sensibilidades'
                        : _filtroSensibilidad!.etiqueta),
                    selected: _filtroSensibilidad != null,
                    onSelected: (_) => _mostrarSelectorSensibilidad(),
                  ),
                  const SizedBox(width: 8),
                  // Categoría
                  FilterChip(
                    label: Text(_filtroCategoriaId == null ? 'Todas las categorías' : 'Categoría'),
                    selected: _filtroCategoriaId != null,
                    onSelected: (_) => _mostrarSelectorCategoria(),
                  ),
                  const SizedBox(width: 8),
                  // Limpiar
                  if (_filtroEstatus != null || _filtroSensibilidad != null || _filtroCategoriaId != null)
                    TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _filtroEstatus = null;
                          _filtroSensibilidad = null;
                          _filtroCategoriaId = null;
                        });
                        _cargar();
                      },
                      icon: const Icon(Icons.clear_all, size: 18),
                      label: const Text('Limpiar'),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 8),

          // ─── Estadísticas rápidas ───────────────────────────────────
          if (!_cargando && _tickets.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  _chipEstadistica(
                    'Abiertos',
                    _tickets.where((t) => t.estatus == TicketEstatus.abierto).length,
                    Colors.blue,
                  ),
                  const SizedBox(width: 8),
                  _chipEstadistica(
                    'En proceso',
                    _tickets.where((t) => t.estatus == TicketEstatus.enProceso).length,
                    Colors.orange,
                  ),
                  const SizedBox(width: 8),
                  _chipEstadistica(
                    'Críticos',
                    _tickets.where((t) =>
                        t.categoriaSensibilidad == SensibilidadTicket.critica &&
                        !t.estatus.esFinal).length,
                    Colors.red,
                  ),
                ],
              ),
            ),

          const SizedBox(height: 8),

          // ─── Lista ──────────────────────────────────────────────────
          Expanded(
            child: _cargando
                ? const Center(child: CircularProgressIndicator())
                : _mensajeError != null
                    ? Padding(padding: const EdgeInsets.all(16), child: ErrorBanner(mensaje: _mensajeError!))
                    : _tickets.isEmpty
                        ? const Center(child: Text('No hay tickets que coincidan con los filtros.'))
                        : RefreshIndicator(
                            onRefresh: _cargar,
                            child: ListView.separated(
                              padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                              itemCount: _tickets.length,
                              separatorBuilder: (_, __) => const Divider(height: 1),
                              itemBuilder: (context, i) => _TicketTile(
                                ticket: _tickets[i],
                                // Callback: cuando el usuario vuelve del
                                // detalle, este tile dispara la recarga de
                                // la lista completa (método del State, no
                                // del propio tile).
                                onVolverDelDetalle: () => _abrirDetalle(_tickets[i].id),
                              ),
                            ),
                          ),
          ),
        ],
      ),
    );
  }

  Widget _chipEstadistica(String etiqueta, int valor, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Column(
            children: [
              Text(valor.toString(), style: TextStyle(fontWeight: FontWeight.bold, color: color, fontSize: 18)),
              Text(etiqueta, style: const TextStyle(fontSize: 11)),
            ],
          ),
        ),
      );

  Future<void> _mostrarSelectorEstatus() async {
    final seleccionado = await showModalBottomSheet<TicketEstatus?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Estatus', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            ListTile(
              title: const Text('Todos'),
              onTap: () => Navigator.of(ctx).pop(null),
            ),
            ...TicketEstatus.values.map((e) => ListTile(
                  title: Text(e.etiqueta),
                  onTap: () => Navigator.of(ctx).pop(e),
                )),
          ],
        ),
      ),
    );
    if (seleccionado != null || seleccionado == null) {
      // El user pudo haber elegido "Todos" (null) o cerrado el modal.
      // Solo refrescamos si el valor cambió.
      setState(() => _filtroEstatus = seleccionado);
      _cargar();
    }
  }

  Future<void> _mostrarSelectorSensibilidad() async {
    final seleccionado = await showModalBottomSheet<SensibilidadTicket?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Sensibilidad', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            ListTile(
              title: const Text('Todas'),
              onTap: () => Navigator.of(ctx).pop(null),
            ),
            ...SensibilidadTicket.values.map((e) => ListTile(
                  title: Text(e.etiqueta),
                  onTap: () => Navigator.of(ctx).pop(e),
                )),
          ],
        ),
      ),
    );
    setState(() => _filtroSensibilidad = seleccionado);
    _cargar();
  }

  Future<void> _mostrarSelectorCategoria() async {
    final categorias = await ref.read(ticketsServiceProvider).listarCategorias(soloActivas: false);
    if (!mounted) return;

    final seleccionado = await showModalBottomSheet<String?>(
      context: context,
      builder: (ctx) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text('Categoría', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ),
            ListTile(
              title: const Text('Todas'),
              onTap: () => Navigator.of(ctx).pop(null),
            ),
            ...categorias.map((c) => ListTile(
                  title: Text(c.nombre),
                  onTap: () => Navigator.of(ctx).pop(c.id),
                )),
          ],
        ),
      ),
    );
    setState(() => _filtroCategoriaId = seleccionado);
    _cargar();
  }
}

/// Tile individual de un ticket en el panel de Soporte.
///
/// El `onVolverDelDetalle` es un callback que se dispara cuando el usuario
/// regresa del detalle del ticket. Vive en el State padre (_SoporteTicketsPageState),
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
      title: Text('${ticket.numeroTicket} · ${ticket.titulo}'),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 2),
          Text(ticket.categoriaNombre, style: Theme.of(context).textTheme.bodySmall),
          if (ticket.guiaNumeroRastreo != null)
            Text('Guía: ${ticket.guiaNumeroRastreo}', style: Theme.of(context).textTheme.bodySmall),
          Text('Por ${ticket.creadoPorNombre} · ${_formatearFecha(ticket.fechaCreacion)}',
              style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
      trailing: Chip(
        label: Text(ticket.estatusEtiqueta, style: const TextStyle(color: Colors.white, fontSize: 11)),
        backgroundColor: _colorEstatus(ticket.estatus),
        padding: EdgeInsets.zero,
        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      ),
      // context.push (no context.go): apila el detalle sobre esta pantalla
      // para que el "Volver" regrese AQUÍ (SoporteTickets) y no a la ruta
      // hardcodeada /tickets (que es MisTickets).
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

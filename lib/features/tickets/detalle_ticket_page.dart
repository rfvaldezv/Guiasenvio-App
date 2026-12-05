import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/ticket.dart';
import '../../models/ticket_comentario.dart';
import '../../models/usuario.dart';
import '../../services/tickets_service.dart';

/// Pantalla "Detalle del ticket": muestra el ticket completo con su
/// bitácora de comentarios, permite comentar (visible o interno si es
/// Soporte/Admin), cambiar estatus (solo Soporte/Admin) y cancelar
/// (creador si está Abierto, Soporte/Admin en cualquier momento).
class DetalleTicketPage extends ConsumerStatefulWidget {
  const DetalleTicketPage({required this.ticketId, super.key});

  final String ticketId;

  @override
  ConsumerState<DetalleTicketPage> createState() => _DetalleTicketPageState();
}

class _DetalleTicketPageState extends ConsumerState<DetalleTicketPage> {
  bool _cargando = true;
  String? _mensajeError;
  TicketDto? _ticket;

  // Comentario
  final _comentarioController = TextEditingController();
  bool _esNotaInterna = false;
  bool _enviandoComentario = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _comentarioController.dispose();
    super.dispose();
  }

  /// Recarga el ticket desde el backend.
  ///
  /// [mostrarSpinner] — true por default (uso en el pull-to-refresh o en el
  /// initState). Cuando se llama DESPUÉS de una acción que ya sabe el
  /// resultado (cambiar estatus, cancelar), se pasa false para NO mostrar el
  /// spinner a pantalla completa — así el usuario ve el cambio reflejado sin
  /// parpadeo (antes: el spinner reemplazaba toda la pantalla, dando la
  /// sensación de que "no se refresca al momento").
  Future<void> _cargar({bool mostrarSpinner = true}) async {
    if (mostrarSpinner) {
      setState(() {
        _cargando = true;
        _mensajeError = null;
      });
    }
    try {
      final ticket = await ref.read(ticketsServiceProvider).obtener(widget.ticketId);
      if (mounted) setState(() => _ticket = ticket);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted && mostrarSpinner) setState(() => _cargando = false);
    }
  }

  Future<void> _enviarComentario() async {
    final mensaje = _comentarioController.text.trim();
    if (mensaje.isEmpty) return;

    setState(() {
      _enviandoComentario = true;
      _mensajeError = null;
    });
    try {
      await ref.read(ticketsServiceProvider).agregarComentario(
            ticketId: widget.ticketId,
            mensaje: mensaje,
            esInterno: _esNotaInterna,
          );
      _comentarioController.clear();
      setState(() => _esNotaInterna = false);
      // Sin spinner a pantalla completa — solo refresca el detalle. El
      // usuario ve su comentario agregado al instante, sin parpadeo.
      await _cargar(mostrarSpinner: false);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _enviandoComentario = false);
    }
  }

  Future<void> _cambiarEstatus() async {
    if (_ticket == null) return;

    final nuevoEstatus = await showDialog<TicketEstatus>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cambiar estatus'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: TicketEstatus.values
              .where((e) => e != _ticket!.estatus)
              .map((e) => ListTile(
                    title: Text(e.etiqueta),
                    onTap: () => Navigator.of(dialogContext).pop(e),
                  ))
              .toList(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Cancelar'),
          ),
        ],
      ),
    );

    if (nuevoEstatus == null) return;

    try {
      debugPrint('[detalle] 1) Antes del PUT — _ticket?.estatus=${_ticket?.estatus}');
      await ref.read(ticketsServiceProvider).cambiarEstatus(
            ticketId: widget.ticketId,
            nuevoEstatus: nuevoEstatus,
          );
      debugPrint('[detalle] 2) PUT respondió OK');

      await _cargar(mostrarSpinner: false);
      debugPrint('[detalle] 3) Después de _cargar — _ticket?.estatus=${_ticket?.estatus}');

      // Fuerza un rebuild explícito, por si acaso
      if (mounted) setState(() {});
      debugPrint('[detalle] 4) setState(() {}) ejecutado');
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      }
    }
  }
  
  Future<void> _cancelarTicket() async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cancelar ticket'),
        content: const Text('¿Estás seguro de que quieres cancelar este ticket? Esta acción no se puede deshacer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('No'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Sí, cancelar'),
          ),
        ],
      ),
    );

    if (confirmado != true) return;

    try {
      await ref.read(ticketsServiceProvider).cancelar(
            ticketId: widget.ticketId,
          );
      // Mismo patrón que _cambiarEstatus: recargar del backend (sin spinner)
      // para no depender de la respuesta directa — así evitamos el race
      // condition con el GET inicial del initState.
      await _cargar(mostrarSpinner: false);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final sesion = ref.watch(authControllerProvider).valueOrNull;
    final esSoporteOAdmin = sesion != null &&
        (sesion.rol == RolUsuario.soporte || sesion.rol == RolUsuario.administrador);

    return Scaffold(
      appBar: AppBar(
        title: Text(_ticket?.numeroTicket ?? 'Ticket'),
        leading: IconButton(
          tooltip: 'Volver',
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            // context.pop() vuelve a la pantalla ANTERIOR (sea
            // SoporteTicketsPage, MisTicketsPage, o cualquier otra desde la
            // que se haya abierto este detalle). Antes usaba
            // context.go('/tickets'), que hardcodeaba la ruta y mandaba
            // SIEMPRE a "Mis tickets" — un bug cuando el usuario venía de
            // "Tickets de soporte" (bandeja global de admin/soporte).
            //
            // El fallback a context.go('/tickets') es solo por si alguien
            // abrió el detalle por URL directa (deep link) — en ese caso no
            // hay nada en el stack del router para hacer pop.
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/tickets');
            }
          },
        ),
        actions: [
          if (_ticket != null && esSoporteOAdmin && !_ticket!.estatus.esFinal)
            IconButton(
              tooltip: 'Cambiar estatus',
              icon: const Icon(Icons.swap_horiz),
              onPressed: _cambiarEstatus,
            ),
          if (_ticket != null && !_ticket!.estatus.esFinal)
            IconButton(
              tooltip: 'Cancelar ticket',
              icon: const Icon(Icons.cancel_outlined),
              onPressed: _cancelarTicket,
            ),
        ],
      ),
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : _mensajeError != null
              ? Padding(padding: const EdgeInsets.all(16), child: ErrorBanner(mensaje: _mensajeError!))
              : _ticket == null
                  ? const Center(child: Text('Ticket no encontrado.'))
                  : _buildContenido(context, _ticket!, esSoporteOAdmin),
    );
  }

  Widget _buildContenido(BuildContext context, TicketDto ticket, bool esSoporteOAdmin) {
    return Column(
      children: [
        Expanded(
          child: RefreshIndicator(
            onRefresh: _cargar,
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                // ─── Encabezado ──────────────────────────────────────
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: _colorDesdeHex(ticket.categoriaSensibilidadColor),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                ticket.categoriaSensibilidadEtiqueta,
                                style: const TextStyle(color: Colors.white, fontSize: 12, fontWeight: FontWeight.bold),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Chip(
                              label: Text(ticket.estatusEtiqueta, style: const TextStyle(color: Colors.white, fontSize: 12)),
                              backgroundColor: _colorEstatus(ticket.estatus),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(ticket.titulo, style: Theme.of(context).textTheme.titleLarge),
                        const SizedBox(height: 8),
                        Text(ticket.categoriaNombre, style: Theme.of(context).textTheme.bodyMedium),
                        const Divider(height: 24),
                        _dato('Guía', ticket.guiaNumeroRastreo ?? '(sin número)'),
                        if (ticket.guiaPaqueteriaNombre != null) _dato('Paquetería', ticket.guiaPaqueteriaNombre!),
                        _dato('Creado por', '${ticket.creadoPorNombre} (${ticket.creadoPorRol})'),
                        _dato('Email', ticket.creadoPorEmail),
                        _dato('Fecha de creación', _formatearFechaHora(ticket.fechaCreacion)),
                        if (ticket.fechaPrimeraRespuesta != null)
                          _dato('Primera respuesta', _formatearFechaHora(ticket.fechaPrimeraRespuesta!)),
                        if (ticket.fechaResolucion != null)
                          _dato('Fecha de resolución', _formatearFechaHora(ticket.fechaResolucion!)),
                        if (ticket.fechaCierre != null)
                          _dato('Fecha de cierre', _formatearFechaHora(ticket.fechaCierre!)),
                        if (ticket.fechaCancelacion != null)
                          _dato('Fecha de cancelación', _formatearFechaHora(ticket.fechaCancelacion!)),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // ─── Descripción ─────────────────────────────────────
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Descripción', style: Theme.of(context).textTheme.titleMedium),
                        const SizedBox(height: 8),
                        Text(ticket.descripcion),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 16),

                // ─── Bitácora ────────────────────────────────────────
                Text('Bitácora', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (ticket.comentarios == null || ticket.comentarios!.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Todavía no hay comentarios.', style: TextStyle(fontStyle: FontStyle.italic)),
                  )
                else
                  ...ticket.comentarios!.map((c) => _ComentarioCard(comentario: c)),
              ],
            ),
          ),
        ),

        // ─── Agregar comentario ──────────────────────────────────────
        if (ticket.estatus != TicketEstatus.cerrado && ticket.estatus != TicketEstatus.cancelado)
          Container(
            decoration: BoxDecoration(
              border: Border(top: BorderSide(color: Colors.grey.shade300)),
              color: Theme.of(context).scaffoldBackgroundColor,
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                if (esSoporteOAdmin)
                  CheckboxListTile(
                    value: _esNotaInterna,
                    onChanged: (v) => setState(() => _esNotaInterna = v ?? false),
                    title: const Text('Nota interna (no visible al creador)', style: TextStyle(fontSize: 13)),
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                  ),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _comentarioController,
                        decoration: const InputDecoration(
                          hintText: 'Escribe un comentario...',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        maxLines: 3,
                        minLines: 1,
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton.filled(
                      onPressed: _enviandoComentario ? null : _enviarComentario,
                      icon: _enviandoComentario
                          ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.send),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _dato(String etiqueta, String valor) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 140,
              child: Text(etiqueta, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
            ),
            Expanded(child: Text(valor, style: const TextStyle(fontSize: 13))),
          ],
        ),
      );
}

/// Tarjeta individual de un comentario en la bitácora.
class _ComentarioCard extends StatelessWidget {
  const _ComentarioCard({required this.comentario});
  final TicketComentarioDto comentario;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      color: comentario.esInterno ? Colors.amber.shade50 : null,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '${comentario.autorNombre} · ${comentario.autorRol}',
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                  ),
                ),
                if (comentario.esInterno)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: Colors.amber.shade700,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Text('Nota interna', style: TextStyle(color: Colors.white, fontSize: 10)),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            Text(_formatearFechaHora(comentario.fechaCreacion), style: const TextStyle(fontSize: 11, color: Colors.grey)),
            const SizedBox(height: 8),
            Text(comentario.mensaje),
          ],
        ),
      ),
    );
  }
}

// ─── Helpers ───────────────────────────────────────────────────────────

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

String _formatearFechaHora(DateTime fecha) {
  final d = fecha.toLocal();
  return '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year} '
      '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
}

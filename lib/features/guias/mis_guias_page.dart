import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/guia.dart';
import '../../services/clientes_service.dart';
import '../../services/facturas_service.dart';
import '../../services/guias_service.dart';
import '../admin/descargar_factura.dart';
import '../pagos/editar_cliente_dialog.dart';
import 'pdf_guia_page.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Pantalla de un vendedor (o Mostrador): lista las guías que él generó y
/// permite, guía por guía, "solicitar factura" del consumo de su cliente ante
/// esa guía (llama a POST /api/facturas/consumo-cliente — ver
/// GenerarFacturaConsumoClienteCommandHandler). El backend rechaza pedirla
/// dos veces sobre la misma guía.
class MisGuiasPage extends ConsumerStatefulWidget {
  const MisGuiasPage({super.key});

  @override
  ConsumerState<MisGuiasPage> createState() => _MisGuiasPageState();
}

class _MisGuiasPageState extends ConsumerState<MisGuiasPage> {
  bool _cargando = true;
  String? _mensajeError;
  List<GuiaDto> _guias = [];
  PoolFacturacionDto? _pool;
  final Set<String> _solicitando = {};

  /// Cliente de cada guía, por clienteFinalId — se llena aparte al cargar
  /// (ver [_cargarClientes]) porque GuiaDto solo trae el id, no el nombre.
  /// Es lo que le permite a esta pantalla mostrar quién es el cliente de
  /// cada guía y saltar directo a corregirlo (RFC, régimen fiscal, etc.) sin
  /// tener que ir primero a la pantalla "Clientes" a buscarlo — antes no
  /// había manera de hacer eso desde aquí.
  final Map<String, ClienteFinalDto> _clientesPorId = {};
  final Set<String> _clientesConError = {};

  String get _miId => ref.read(authControllerProvider).valueOrNull!.usuarioId;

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
      final guiasService = ref.read(guiasServiceProvider);
      final guias = await guiasService.listarPorVendedor(_miId);
      guias.sort((a, b) => b.fechaGeneracion.compareTo(a.fechaGeneracion));
      final pool = await guiasService.poolSinFacturar(_miId);
      if (mounted) {
        setState(() {
          _guias = guias;
          _pool = pool;
        });
      }
      unawaited(_cargarClientes(guias));
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// Trae, en paralelo, el cliente de cada guía que todavía no se conozca —
  /// aparte de [_cargar] para no bloquear la lista de guías si algún cliente
  /// tarda o falla (p. ej. ya no existe): esa guía simplemente se queda sin
  /// nombre de cliente en vez de tumbar toda la pantalla.
  Future<void> _cargarClientes(List<GuiaDto> guias) async {
    final clientesService = ref.read(clientesServiceProvider);
    final idsFaltantes = guias
        .map((g) => g.clienteFinalId)
        .toSet()
        .where((id) => !_clientesPorId.containsKey(id) && !_clientesConError.contains(id));

    await Future.wait(idsFaltantes.map((id) async {
      try {
        final cliente = await clientesService.obtenerPorId(id);
        if (mounted) setState(() => _clientesPorId[id] = cliente);
      } on ApiException {
        if (mounted) setState(() => _clientesConError.add(id));
      }
    }));
  }

  Future<void> _editarCliente(ClienteFinalDto cliente) async {
    final actualizado = await showDialog<ClienteFinalDto>(
      context: context,
      builder: (_) => EditarClienteDialog(cliente: cliente),
    );
    if (actualizado != null && mounted) {
      setState(() => _clientesPorId[actualizado.id] = actualizado);
    }
  }

  /// "Solicitar cancelación" — a diferencia de Soporte (que sí cancela de
  /// verdad), aquí solo se manda un aviso: Soporte confirma la política de
  /// cancelación/reembolso del proveedor real antes de cancelar de verdad
  /// (ver CancelarGuiaCommand), algo que un vendedor no necesariamente sabe.
  Future<void> _solicitarCancelacion(GuiaDto guia) async {
    final motivoController = TextEditingController();
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Solicitar cancelación'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Guía ${guia.numeroGuia ?? guia.id.substring(0, 8)} (${guia.origen} → ${guia.destino}).'),
            const SizedBox(height: 12),
            const Text(
              'Esto no cancela la guía de inmediato: se le avisa a Soporte, que '
              'revisa la política de cancelación de la paquetería y confirma la '
              'cancelación (y el reembolso, si procede).',
              style: TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: motivoController,
              decoration: const InputDecoration(labelText: 'Motivo (opcional)'),
              maxLength: 300,
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cerrar')),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Solicitar cancelación'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    setState(() => _solicitando.add(guia.id));
    try {
      await ref.read(guiasServiceProvider).solicitarCancelacion(guia.id, motivo: motivoController.text.trim());
      await _cargar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cancelación solicitada. Soporte la revisará.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _solicitando.remove(guia.id));
    }
  }

  Future<void> _solicitarFactura(GuiaDto guia) async {
    setState(() => _solicitando.add(guia.id));
    try {
      await ref.read(facturasServiceProvider).generarConsumoCliente(
            clienteFinalId: guia.clienteFinalId,
            guiaIds: [guia.id],
          );
      // Se refresca desde el servidor (en vez de solo voltear `facturada` en
      // memoria) para que el estado siempre refleje lo que el backend
      // decidió — es la misma fuente de verdad que ya valida que no se
      // pueda facturar dos veces.
      await _cargar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Factura solicitada. Quedará pendiente de que administración la emita.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      }
    } finally {
      if (mounted) setState(() => _solicitando.remove(guia.id));
    }
  }

  Color _colorEstado(EstadoGuia estado, ColorScheme esquema) => switch (estado) {
        EstadoGuia.entregada => Colors.green,
        EstadoGuia.cancelada => esquema.error,
        EstadoGuia.excepcion => Colors.orange,
        EstadoGuia.enTransito => esquema.primary,
        EstadoGuia.generada => esquema.outline,
      };

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;

    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
        if (_pool != null && _pool!.total > 0) _bannerPoolSinFacturar(context, _pool!),
        if (_guias.isEmpty && _mensajeError == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: Text('Todavía no has generado ninguna guía.')),
          )
        else
          for (final guia in _guias) _tarjetaGuia(context, guia, esquema),
      ],
    );
  }

  /// Resumen de los dos pools que junta el cierre de mes (ver
  /// ListarGuiasPoolSinFacturarQuery/CerrarMesFacturacionCommand) — solo
  /// informativo: cada guía puntual ya se puede facturar aquí abajo con
  /// "Solicitar factura"; lo que no se pida a tiempo, administración lo
  /// consolida al cierre de mes.
  Widget _bannerPoolSinFacturar(BuildContext context, PoolFacturacionDto pool) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Theme.of(context).colorScheme.secondaryContainer.withValues(alpha: 0.35),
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

  Widget _tarjetaGuia(BuildContext context, GuiaDto guia, ColorScheme esquema) {
    final solicitando = _solicitando.contains(guia.id);
    final puedeFacturar = !guia.facturada && guia.estado != EstadoGuia.cancelada;
    final puedeCancelar = guia.estado != EstadoGuia.cancelada && guia.estado != EstadoGuia.entregada;
    final cancelacionYaSolicitada = guia.eventosRastreo.any((e) => e.fuente == 'SolicitudCancelacion');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    guia.numeroGuia ?? 'Guía ${guia.id.substring(0, 8)}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Chip(
                  label: Text(guia.estado.etiqueta),
                  backgroundColor: _colorEstado(guia.estado, esquema).withValues(alpha: 0.15),
                  labelStyle: TextStyle(color: _colorEstado(guia.estado, esquema)),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text('${guia.origen} → ${guia.destino}'),
            const SizedBox(height: 4),
            Text(
              '${_formatoFecha.format(guia.fechaGeneracion)} · ${_formatoMoneda.format(guia.precioVenta)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            _filaCliente(context, guia),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                OutlinedButton.icon(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => PdfGuiaPage(guiaId: guia.id, numeroGuia: guia.numeroGuia),
                    ),
                  ),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text('Ver PDF'),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    // Ya se timbró de verdad (no solo "solicitada") — se puede
                    // descargar el XML/PDF del CFDI directamente desde aquí,
                    // sin ir al panel de Facturación (ver GuiaDto.facturaEmitidaId).
                    if (guia.facturaEmitidaId != null)
                      OutlinedButton.icon(
                        onPressed: () => descargarFactura(context, ref, guia.facturaEmitidaId!, null),
                        icon: const Icon(Icons.download_outlined, size: 18),
                        label: const Text('Descargar factura'),
                      )
                    else if (guia.facturada)
                      const Chip(
                        avatar: Icon(Icons.check_circle_outline, size: 18),
                        label: Text('Factura solicitada'),
                        visualDensity: VisualDensity.compact,
                      )
                    else
                      OutlinedButton.icon(
                        onPressed: (!puedeFacturar || solicitando) ? null : () => _solicitarFactura(guia),
                        icon: solicitando
                            ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.receipt_long_outlined, size: 18),
                        label: const Text('Solicitar factura'),
                      ),
                    if (puedeCancelar)
                      cancelacionYaSolicitada
                          ? const Chip(
                              avatar: Icon(Icons.info_outline, size: 18),
                              label: Text('Cancelación solicitada'),
                              visualDensity: VisualDensity.compact,
                            )
                          : OutlinedButton.icon(
                              onPressed: solicitando ? null : () => _solicitarCancelacion(guia),
                              style: OutlinedButton.styleFrom(foregroundColor: esquema.error),
                              icon: const Icon(Icons.cancel_outlined, size: 18),
                              label: const Text('Solicitar cancelación'),
                            ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Quién es el cliente de esta guía, con acceso directo a corregir su
  /// registro (RFC, régimen fiscal, uso de CFDI, código postal fiscal) sin
  /// salir de "Mis guías" — antes de esto, la única forma de encontrar y
  /// editar un cliente era ir a la pantalla "Clientes" y buscarlo ahí,
  /// suponiendo que se supiera su nombre de memoria.
  Widget _filaCliente(BuildContext context, GuiaDto guia) {
    final cliente = _clientesPorId[guia.clienteFinalId];

    if (cliente == null) {
      final conError = _clientesConError.contains(guia.clienteFinalId);
      return Row(
        children: [
          Icon(Icons.person_outline, size: 16, color: Theme.of(context).colorScheme.outline),
          const SizedBox(width: 4),
          Text(
            conError ? 'Cliente no disponible' : 'Cargando cliente…',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      );
    }

    return Row(
      children: [
        Icon(Icons.person_outline, size: 16, color: Theme.of(context).colorScheme.outline),
        const SizedBox(width: 4),
        Expanded(
          child: Text(
            [cliente.razonSocial, if (cliente.rfc != null && cliente.rfc!.isNotEmpty) cliente.rfc!].join(' · '),
            style: Theme.of(context).textTheme.bodySmall,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        InkWell(
          onTap: () => _editarCliente(cliente),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            child: Text('Editar', style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600)),
          ),
        ),
      ],
    );
  }
}

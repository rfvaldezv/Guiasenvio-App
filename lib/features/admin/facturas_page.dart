import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/factura.dart';
import '../../models/forma_pago.dart';
import '../../services/facturas_service.dart';
import 'buscar_facturas_tab.dart';
import 'cobrar_factura_dialog.dart';
import 'descargar_factura.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');

enum _VistaFactura { pendientes, emitidas, canceladas, buscar }

/// Panel de Administrador: lista las facturas pendientes de emitir (tanto de
/// consumo de cliente —"solicitar factura" desde Mis guías— como de comisión
/// de vendedor) y permite timbrarlas ante el PAC (POST /api/facturas/{id}/emitir).
/// "Canceladas" y "Buscar" (ver BuscarFacturasTab) son las únicas dos vistas
/// que no vienen de listarPendientes()/listarEmitidas() — usan
/// FacturasService.buscar(), la única forma de encontrar una factura ya
/// Cancelada o fuera de las 100 más recientes emitidas. "Canceladas" es
/// BuscarFacturasTab con el estado fijo a Cancelada (sin dropdown, busca
/// sola al entrar); "Buscar" es el mismo widget libre. El pedido del usuario
/// 2026-09-14 de que "Canceladas" apareciera junto a Pendientes/Emitidas en
/// los filtros superiores (y no solo dentro de "Buscar") es lo que agregó
/// esta pestaña — el mismo historial también vive en CancelacionesPage.
class FacturasPage extends ConsumerStatefulWidget {
  const FacturasPage({super.key});

  @override
  ConsumerState<FacturasPage> createState() => _FacturasPageState();
}

class _FacturasPageState extends ConsumerState<FacturasPage> {
  bool _cargando = true;
  String? _mensajeError;
  List<FacturaDto> _pendientes = [];
  final Set<String> _emitiendo = {};
  bool _cerrandoMes = false;

  /// Antes de esto no había ninguna pantalla que mostrara facturas ya
  /// EMITIDAS (solo pendientes, arriba) — sin poder verlas, tampoco había
  /// forma de llegar a cancelar ninguna desde la app. "Pendientes"/"Emitidas"/
  /// "Buscar" son tres vistas de la misma pantalla (ver [_vista]), no
  /// pantallas separadas, para no duplicar el layout de "Cerrar mes" arriba.
  List<FacturaDto> _emitidas = [];
  final Set<String> _cancelando = {};
  _VistaFactura _vista = _VistaFactura.pendientes;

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
      final facturasService = ref.read(facturasServiceProvider);
      final resultados = await Future.wait([
        facturasService.listarPendientes(),
        facturasService.listarEmitidas(),
      ]);
      final pendientes = resultados[0]..sort((a, b) => a.periodoInicio.compareTo(b.periodoInicio));
      final emitidas = resultados[1]
        ..sort((a, b) => (b.fechaEmision ?? b.periodoFin).compareTo(a.fechaEmision ?? a.periodoFin));
      if (mounted) {
        setState(() {
          _pendientes = pendientes;
          _emitidas = emitidas;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _emitir(FacturaDto factura) async {
    setState(() => _emitiendo.add(factura.id));
    try {
      final emitida = await ref.read(facturasServiceProvider).emitir(factura.id);
      if (mounted) {
        setState(() => _pendientes.removeWhere((f) => f.id == factura.id));
        // Una vez emitida desaparece de "pendientes" (arriba) — el correo con
        // el XML/PDF ya se manda solo al receptor (ver EmitirFacturaCommandHandler),
        // pero se ofrece descargarla de una vez por si el envío falló o quien
        // está aquí también la necesita.
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Factura emitida. Folio ${emitida.folio}.'),
            action: SnackBarAction(
              label: 'Descargar',
              onPressed: () => descargarFactura(context, ref, emitida.id, emitida.folio),
            ),
            duration: const Duration(seconds: 8),
          ),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      }
    } finally {
      if (mounted) setState(() => _emitiendo.remove(factura.id));
    }
  }

  /// Motivos de cancelación soportados hoy por el backend (ver
  /// CancelarFacturaCommand) — catálogo c_MotivoCancelacion del SAT, sin el
  /// "01" (con relación a un CFDI sustituto), que todavía no está disponible.
  static const _motivosCancelacion = <(String codigo, String etiqueta)>[
    ('02', '02 - Comprobante emitido con errores, sin relación'),
    ('03', '03 - La operación no se llevó a cabo'),
    ('04', '04 - Nominativa relacionada en una factura global'),
  ];

  /// Pide confirmar y elegir el motivo (catálogo del SAT) antes de cancelar
  /// ante el PAC — a diferencia de emitir, cancelar es una llamada real al
  /// PAC que no se puede deshacer desde aquí, así que no basta un solo tap.
  Future<void> _cancelar(FacturaDto factura) async {
    var motivo = _motivosCancelacion.first.$1;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Cancelar factura'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Se cancelará ante el SAT el CFDI folio ${factura.folio ?? '—'} (UUID ${factura.uuidCfdi ?? '—'}). '
                'Esta acción no se puede deshacer.',
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: motivo,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'Motivo de cancelación'),
                items: _motivosCancelacion
                    .map((m) => DropdownMenuItem(value: m.$1, child: Text(m.$2, overflow: TextOverflow.ellipsis)))
                    .toList(),
                onChanged: (valor) => setDialogState(() => motivo = valor ?? motivo),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('No cancelar')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Theme.of(dialogContext).colorScheme.error),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Cancelar factura'),
            ),
          ],
        ),
      ),
    );
    if (confirmado != true) return;

    setState(() => _cancelando.add(factura.id));
    try {
      await ref.read(facturasServiceProvider).cancelar(factura.id, motivo: motivo);
      if (mounted) {
        setState(() => _emitidas.removeWhere((f) => f.id == factura.id));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Factura folio ${factura.folio ?? factura.id.substring(0, 8)} cancelada.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _cancelando.remove(factura.id));
    }
  }

  /// Abre CobrarFacturaDialog (forma de pago + referencia) y, si se
  /// confirma, registra el cobro (ver FacturasController.Cobrar). A
  /// diferencia de _cancelar, no se quita de "Emitidas" — sigue siendo "lo
  /// timbrado recientemente" (ver FacturaRepository.ListarEmitidasAsync),
  /// solo se reemplaza en su lugar con el estado ya actualizado a Cobrada.
  Future<void> _cobrar(FacturaDto factura) async {
    final cobrada = await showDialog<FacturaDto>(
      context: context,
      builder: (_) => CobrarFacturaDialog(factura: factura),
    );
    if (cobrada == null) return;

    if (mounted) {
      setState(() {
        final indice = _emitidas.indexWhere((f) => f.id == cobrada.id);
        if (indice != -1) _emitidas[indice] = cobrada;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Factura folio ${cobrada.folio ?? cobrada.id.substring(0, 8)} marcada como cobrada.')),
      );
    }
  }

  /// Cierre de mes: junta, por cada vendedor, todo lo que siga sin facturar
  /// (venta de mostrador y guías con cliente real pendiente) en una sola
  /// factura al Mostrador — ver FacturasService.cerrarMes. Pide confirmar
  /// primero porque genera facturas de golpe para todos los vendedores.
  Future<void> _cerrarMes() async {
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Cerrar mes'),
        content: const Text(
          'Se generará una factura consolidada al Mostrador de CADA vendedor con guías '
          'sin facturar (venta de mostrador y cliente real pendiente), hasta hoy. '
          'Esta acción no se puede deshacer. ¿Continuar?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Cerrar mes')),
        ],
      ),
    );
    if (confirmado != true) return;

    setState(() => _cerrandoMes = true);
    try {
      final generadas = await ref.read(facturasServiceProvider).cerrarMes();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              generadas.isEmpty
                  ? 'No había nada pendiente de facturar.'
                  : 'Se generaron ${generadas.length} factura(s) de cierre de mes.',
            ),
          ),
        );
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _cerrandoMes = false);
    }
  }

  /// "Cliente Fulano" / "Vendedor Fulano" — el backend ya resuelve
  /// clienteNombre/vendedorNombre (ver FacturaDto), así que solo se cae al
  /// Guid crudo si por lo que sea no vino resuelto (respuesta vieja en caché).
  String _receptorFactura(FacturaDto factura) => factura.tipo == TipoFactura.consumoCliente
      ? 'Cliente ${factura.clienteNombre ?? factura.clienteFinalId?.substring(0, 8) ?? '—'}'
      : 'Vendedor ${factura.vendedorNombre ?? factura.vendedorId?.substring(0, 8) ?? '—'}';

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            children: [
              if (_mensajeError != null) ...[ErrorBanner(mensaje: _mensajeError!), const SizedBox(height: 12)],
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: _cerrandoMes ? null : _cerrarMes,
                  icon: _cerrandoMes
                      ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.event_repeat_outlined, size: 18),
                  label: const Text('Cerrar mes'),
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                children: [
                  ChoiceChip(
                    label: Text('Pendientes (${_pendientes.length})'),
                    selected: _vista == _VistaFactura.pendientes,
                    onSelected: (_) => setState(() => _vista = _VistaFactura.pendientes),
                  ),
                  ChoiceChip(
                    label: Text('Emitidas (${_emitidas.length})'),
                    selected: _vista == _VistaFactura.emitidas,
                    onSelected: (_) => setState(() => _vista = _VistaFactura.emitidas),
                  ),
                  ChoiceChip(
                    label: const Text('Canceladas'),
                    selected: _vista == _VistaFactura.canceladas,
                    onSelected: (_) => setState(() => _vista = _VistaFactura.canceladas),
                  ),
                  ChoiceChip(
                    label: const Text('Buscar'),
                    selected: _vista == _VistaFactura.buscar,
                    onSelected: (_) => setState(() => _vista = _VistaFactura.buscar),
                  ),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: switch (_vista) {
            _VistaFactura.buscar => BuscarFacturasTab(onAccionRealizada: _cargar),
            _VistaFactura.canceladas => const BuscarFacturasTab(estadoFijo: EstadoFactura.cancelada),
            _VistaFactura.emitidas => ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                children: [
                  if (_emitidas.isEmpty && _mensajeError == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: Text('Todavía no hay facturas emitidas.')),
                    )
                  else
                    for (final factura in _emitidas) _tarjetaFacturaEmitida(context, factura),
                ],
              ),
            _VistaFactura.pendientes => ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                children: [
                  if (_pendientes.isEmpty && _mensajeError == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 32),
                      child: Center(child: Text('No hay facturas pendientes de emitir.')),
                    )
                  else
                    for (final factura in _pendientes) _tarjetaFactura(context, factura),
                ],
              ),
          },
        ),
      ],
    );
  }

  Widget _tarjetaFactura(BuildContext context, FacturaDto factura) {
    final emitiendo = _emitiendo.contains(factura.id);
    final receptor = _receptorFactura(factura);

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
                  child: Text(receptor, style: Theme.of(context).textTheme.titleMedium),
                ),
                Chip(
                  label: Text(factura.tipo.etiqueta),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${_formatoFecha.format(factura.periodoInicio)} – ${_formatoFecha.format(factura.periodoFin)}'
              ' · ${factura.detalles.length} concepto(s)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Text('Subtotal ${_formatoMoneda.format(factura.subtotal)}'),
                const SizedBox(width: 12),
                Text('IVA ${_formatoMoneda.format(factura.iva)}'),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Total ${_formatoMoneda.format(factura.total)}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.icon(
                onPressed: emitiendo ? null : () => _emitir(factura),
                icon: emitiendo
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_outlined, size: 18),
                label: const Text('Emitir'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjetaFacturaEmitida(BuildContext context, FacturaDto factura) {
    final cancelando = _cancelando.contains(factura.id);
    final receptor = _receptorFactura(factura);
    final cobrada = factura.estado == EstadoFactura.cobrada;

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
                  child: Text('Folio ${factura.folio ?? '—'} · $receptor', style: Theme.of(context).textTheme.titleMedium),
                ),
                if (cobrada) ...[
                  Chip(
                    label: const Text('Cobrada'),
                    backgroundColor: Theme.of(context).colorScheme.primary.withValues(alpha: 0.15),
                    labelStyle: TextStyle(color: Theme.of(context).colorScheme.primary),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 6),
                ],
                Chip(
                  label: Text(factura.tipo.etiqueta),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'UUID ${factura.uuidCfdi ?? '—'}',
              style: Theme.of(context).textTheme.bodySmall,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 4),
            Text(
              factura.fechaEmision == null ? '' : 'Emitida el ${_formatoFecha.format(factura.fechaEmision!)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (cobrada && factura.fechaCobro != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Cobrada ${_formatoFecha.format(factura.fechaCobro!)}'
                  '${factura.formaPagoCobro != null ? ' · ${factura.formaPagoCobro!.etiqueta}' : ''}'
                  '${factura.referenciaCobro != null ? ' · ref. ${factura.referenciaCobro}' : ''}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Total ${_formatoMoneda.format(factura.total)}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (!cobrada)
                  FilledButton.icon(
                    onPressed: () => _cobrar(factura),
                    icon: const Icon(Icons.paid_outlined, size: 18),
                    label: const Text('Cobrar'),
                  ),
                if (!cobrada)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                    onPressed: cancelando ? null : () => _cancelar(factura),
                    icon: cancelando
                        ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Cancelar'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/factura.dart';
import '../../services/facturas_service.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Panel de Administrador: lista las facturas pendientes de emitir (tanto de
/// consumo de cliente —"solicitar factura" desde Mis guías— como de comisión
/// de vendedor) y permite timbrarlas ante el PAC (POST /api/facturas/{id}/emitir).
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
      final facturas = await ref.read(facturasServiceProvider).listarPendientes();
      facturas.sort((a, b) => a.periodoInicio.compareTo(b.periodoInicio));
      if (mounted) setState(() => _pendientes = facturas);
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Factura emitida. Folio ${emitida.folio}.')),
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

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
        if (_pendientes.isEmpty && _mensajeError == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: Text('No hay facturas pendientes de emitir.')),
          )
        else
          for (final factura in _pendientes) _tarjetaFactura(context, factura),
      ],
    );
  }

  Widget _tarjetaFactura(BuildContext context, FacturaDto factura) {
    final emitiendo = _emitiendo.contains(factura.id);
    final receptor = factura.tipo == TipoFactura.consumoCliente
        ? 'Cliente ${factura.clienteFinalId?.substring(0, 8)}'
        : 'Vendedor ${factura.vendedorId?.substring(0, 8)}';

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
}

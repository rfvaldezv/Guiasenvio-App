import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/guia.dart';
import '../../services/facturas_service.dart';
import '../../services/guias_service.dart';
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
  final Set<String> _solicitando = {};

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
      final guias = await ref.read(guiasServiceProvider).listarPorVendedor(_miId);
      guias.sort((a, b) => b.fechaGeneracion.compareTo(a.fechaGeneracion));
      if (mounted) setState(() => _guias = guias);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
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

  Widget _tarjetaGuia(BuildContext context, GuiaDto guia, ColorScheme esquema) {
    final solicitando = _solicitando.contains(guia.id);
    final puedeFacturar = !guia.facturada && guia.estado != EstadoGuia.cancelada;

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
                  backgroundColor: _colorEstado(guia.estado, esquema).withOpacity(0.15),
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
                guia.facturada
                    ? Chip(
                        avatar: const Icon(Icons.check_circle_outline, size: 18),
                        label: const Text('Factura solicitada'),
                        visualDensity: VisualDensity.compact,
                      )
                    : OutlinedButton.icon(
                        onPressed: (!puedeFacturar || solicitando) ? null : () => _solicitarFactura(guia),
                        icon: solicitando
                            ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.receipt_long_outlined, size: 18),
                        label: const Text('Solicitar factura'),
                      ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

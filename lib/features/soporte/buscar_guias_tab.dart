import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/guia.dart';
import '../../services/facturas_service.dart';
import '../../services/guias_service.dart';
import '../guias/pdf_guia_page.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y, HH:mm', 'es_MX');

/// Buscador de guías de CUALQUIER vendedor con acciones (ver PDF, solicitar
/// factura, cancelar) — extraído de soporte_guias_page.dart para poder
/// reusarlo también en CancelacionesPage con un estado fijo, sin duplicar la
/// lógica de búsqueda/cancelación. Tres formas de usarse (mutuamente
/// excluyentes):
/// - Libre: [estadoFijo] y [soloConSolicitudCancelacionPendiente] en null/false
///   — pestaña "Buscar guías" de Soporte, con el dropdown de Estado visible.
/// - [soloConSolicitudCancelacionPendiente]=true — la bandeja de solicitudes
///   pendientes (vendedor pidió cancelar desde "Mis guías", ver
///   GuiaDto.tieneSolicitudCancelacionPendiente); busca sola al entrar.
/// - [estadoFijo] fijo (p. ej. Cancelada) — historial ya filtrado a ese
///   estado, sin dropdown; también busca sola al entrar.
class BuscarGuiasTab extends ConsumerStatefulWidget {
  const BuscarGuiasTab({
    super.key,
    required this.nombresPorId,
    this.soloConSolicitudCancelacionPendiente = false,
    this.estadoFijo,
  });

  final Map<String, String> nombresPorId;
  final bool soloConSolicitudCancelacionPendiente;
  final EstadoGuia? estadoFijo;

  @override
  ConsumerState<BuscarGuiasTab> createState() => _BuscarGuiasTabState();
}

class _BuscarGuiasTabState extends ConsumerState<BuscarGuiasTab> {
  final _textoController = TextEditingController();
  EstadoGuia? _estadoFiltro;
  DateTime? _desde;
  DateTime? _hasta;

  bool _cargando = false;
  bool _yaBusco = false;
  String? _mensajeError;
  List<GuiaDto> _resultados = [];
  final Set<String> _procesando = {};

  bool get _dropdownEstadoVisible => !widget.soloConSolicitudCancelacionPendiente && widget.estadoFijo == null;

  @override
  void initState() {
    super.initState();
    // La bandeja de "Cancelaciones pendientes" y las vistas con estado fijo
    // (p. ej. "Guías canceladas") deben llegar ya cargadas, sin que quien
    // atiende tenga que darle a Buscar primero.
    if (widget.soloConSolicitudCancelacionPendiente || widget.estadoFijo != null) {
      _buscar();
    }
  }

  @override
  void dispose() {
    _textoController.dispose();
    super.dispose();
  }

  Future<void> _buscar() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      final resultados = await ref.read(guiasServiceProvider).buscar(
            texto: _textoController.text.trim(),
            estado: widget.soloConSolicitudCancelacionPendiente ? null : (widget.estadoFijo ?? _estadoFiltro),
            desde: _desde,
            hasta: _hasta,
            soloConSolicitudCancelacionPendiente: widget.soloConSolicitudCancelacionPendiente ? true : null,
          );
      if (mounted) setState(() => _resultados = resultados);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) {
        setState(() {
          _cargando = false;
          _yaBusco = true;
        });
      }
    }
  }

  Future<void> _elegirFecha({required bool esDesde}) async {
    final inicial = (esDesde ? _desde : _hasta) ?? DateTime.now();
    final elegida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (elegida == null) return;
    setState(() {
      if (esDesde) {
        _desde = elegida;
      } else {
        _hasta = elegida;
      }
    });
  }

  void _verPdf(GuiaDto guia) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => PdfGuiaPage(guiaId: guia.id, numeroGuia: guia.numeroGuia)),
    );
  }

  Future<void> _solicitarFactura(GuiaDto guia) async {
    setState(() => _procesando.add(guia.id));
    try {
      await ref.read(facturasServiceProvider).generarConsumoCliente(
            clienteFinalId: guia.clienteFinalId,
            guiaIds: [guia.id],
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Factura solicitada. Quedará pendiente de que administración la emita.')),
        );
      }
      await _buscar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(guia.id));
    }
  }

  Future<void> _solicitarCancelacion(GuiaDto guia) async {
    final motivoController = TextEditingController();
    var reembolsarCliente = false;
    var proveedorNuncaCumplio = false;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Solicitar cancelación'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Guía ${guia.numeroGuia ?? guia.id.substring(0, 8)} (${guia.origen} → ${guia.destino}).'),
                const SizedBox(height: 12),
                const Text(
                  'Importante: esto solo marca la guía como cancelada en el sistema. '
                  'No cancela el envío ante la paquetería real — si ya se generó '
                  'ante el proveedor, hay que cancelarla también desde su portal.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: motivoController,
                  decoration: const InputDecoration(labelText: 'Motivo (opcional)'),
                  maxLength: 300,
                ),
                const SizedBox(height: 4),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: reembolsarCliente,
                  onChanged: (valor) => setDialogState(() => reembolsarCliente = valor ?? false),
                  title: const Text('Reembolsar al cliente'),
                  subtitle: Text(
                    guia.precioVenta > 0
                        ? '${_formatoMoneda.format(guia.precioVenta)} — ${_textoDestinoReembolso(guia.tipoPago)}'
                        : _textoDestinoReembolso(guia.tipoPago),
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                if (reembolsarCliente && guia.tipoPago == TipoPagoCliente.pagoInmediato)
                  const Padding(
                    padding: EdgeInsets.only(left: 12, bottom: 4),
                    child: Text(
                      'El reembolso en Openpay es al mejor esfuerzo: si falla, la guía '
                      'se cancela de todas formas y hay que reembolsar manualmente.',
                      style: TextStyle(fontSize: 11, fontStyle: FontStyle.italic),
                    ),
                  ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: proveedorNuncaCumplio,
                  onChanged: (valor) => setDialogState(() => proveedorNuncaCumplio = valor ?? false),
                  title: const Text('El proveedor nunca cumplió'),
                  subtitle: const Text(
                    'Marcar si la cancelación es porque la paquetería no entregó/recolectó, '
                    'no porque el cliente se arrepintió.',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('No cancelar')),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
              child: const Text('Sí, cancelar guía'),
            ),
          ],
        ),
      ),
    );

    if (confirmar != true) return;

    setState(() => _procesando.add(guia.id));
    try {
      await ref.read(guiasServiceProvider).cancelar(
            guia.id,
            motivo: motivoController.text.trim(),
            reembolsarCliente: reembolsarCliente,
            proveedorNuncaCumplio: proveedorNuncaCumplio,
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(reembolsarCliente ? 'Guía cancelada y reembolso solicitado.' : 'Guía cancelada.')),
        );
      }
      await _buscar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(guia.id));
    }
  }

  String _textoDestinoReembolso(TipoPagoCliente tipoPago) => switch (tipoPago) {
        TipoPagoCliente.credito => 'se abonará a su cuenta corriente.',
        TipoPagoCliente.prepago => 'se regresará a su saldo prepago.',
        TipoPagoCliente.pagoInmediato => 'se reembolsará el cargo en Openpay.',
      };

  /// Aviso cuando el vendedor ya pidió la cancelación desde "Mis guías" (ver
  /// GuiasController.SolicitarCancelacion) — para que quien atiende no tenga
  /// que adivinar revisando el historial completo de eventos de la guía.
  List<Widget> _avisoSolicitudCancelacion(BuildContext context, GuiaDto guia, ColorScheme esquema) {
    if (!guia.tieneSolicitudCancelacionPendiente) return const [];
    final solicitudes = guia.eventosRastreo.where((e) => e.fuente == 'SolicitudCancelacion');
    final descripcion = solicitudes.isEmpty
        ? 'El vendedor solicitó la cancelación de esta guía.'
        : solicitudes.last.descripcion;

    return [
      const SizedBox(height: 6),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        decoration: BoxDecoration(
          color: esquema.errorContainer.withValues(alpha: 0.5),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.flag_outlined, size: 16, color: esquema.error),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                descripcion,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: esquema.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  Color _colorEstado(EstadoGuia estado, ColorScheme esquema) => switch (estado) {
        EstadoGuia.entregada => Colors.green,
        EstadoGuia.cancelada => esquema.error,
        EstadoGuia.excepcion => Colors.orange,
        EstadoGuia.enTransito => esquema.primary,
        EstadoGuia.generada => esquema.outline,
      };

  String get _textoAyuda {
    if (widget.soloConSolicitudCancelacionPendiente) {
      return 'Guías donde el vendedor pidió la cancelación (desde "Mis guías") y todavía nadie la resolvió. '
          'Se quita de esta lista solo cuando se cancela la guía de verdad, abajo.';
    }
    if (widget.estadoFijo == EstadoGuia.cancelada) {
      return 'Historial de guías ya canceladas.';
    }
    return '';
  }

  String get _textoVacio {
    if (widget.soloConSolicitudCancelacionPendiente) return 'No hay ninguna solicitud de cancelación pendiente.';
    if (widget.estadoFijo == EstadoGuia.cancelada) return 'No hay ninguna guía cancelada.';
    return 'No se encontró ninguna guía con esos filtros.';
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_textoAyuda.isNotEmpty) ...[
          Text(_textoAyuda, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
        ],
        TextField(
          controller: _textoController,
          decoration: const InputDecoration(
            labelText: 'Folio, origen o destino',
            hintText: 'p. ej. un número de guía o una ciudad',
            prefixIcon: Icon(Icons.search),
          ),
          onSubmitted: (_) => _buscar(),
        ),
        const SizedBox(height: 12),
        if (_dropdownEstadoVisible) ...[
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<EstadoGuia?>(
                  initialValue: _estadoFiltro,
                  decoration: const InputDecoration(labelText: 'Estado'),
                  items: [
                    const DropdownMenuItem<EstadoGuia?>(value: null, child: Text('Todos')),
                    for (final e in EstadoGuia.values)
                      DropdownMenuItem<EstadoGuia?>(value: e, child: Text(e.etiqueta)),
                  ],
                  onChanged: (valor) => setState(() => _estadoFiltro = valor),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _elegirFecha(esDesde: true),
                child: Text(_desde == null ? 'Desde' : DateFormat('d MMM y', 'es_MX').format(_desde!)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _elegirFecha(esDesde: false),
                child: Text(_hasta == null ? 'Hasta' : DateFormat('d MMM y', 'es_MX').format(_hasta!)),
              ),
            ),
            if (_desde != null || _hasta != null)
              IconButton(
                tooltip: 'Quitar rango de fechas',
                icon: const Icon(Icons.clear),
                onPressed: () => setState(() {
                  _desde = null;
                  _hasta = null;
                }),
              ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _cargando ? null : _buscar,
          icon: _cargando
              ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.search),
          label: const Text('Buscar'),
        ),
        const SizedBox(height: 16),
        if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
        if (_yaBusco && _resultados.isEmpty && _mensajeError == null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 32),
            child: Center(child: Text(_textoVacio)),
          ),
        if ((widget.soloConSolicitudCancelacionPendiente || widget.estadoFijo != null) && _resultados.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text('${_resultados.length} resultado(s).', style: Theme.of(context).textTheme.titleSmall),
          ),
        for (final guia in _resultados) _tarjetaGuia(context, guia, esquema),
      ],
    );
  }

  Widget _tarjetaGuia(BuildContext context, GuiaDto guia, ColorScheme esquema) {
    final procesando = _procesando.contains(guia.id);
    // El backend ya resuelve estos nombres (ver GuiaDto.ClienteNombre/
    // VendedorNombre); nombresPorId (de GET /api/usuarios) queda solo como
    // respaldo por si una respuesta vieja en caché no los trae.
    final vendedorNombre =
        guia.vendedorNombre ?? widget.nombresPorId[guia.vendedorId] ?? 'vendedor ${guia.vendedorId.substring(0, 8)}';
    final clienteNombre = guia.clienteNombre ?? 'cliente ${guia.clienteFinalId.substring(0, 8)}';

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
              'Vendedor: $vendedorNombre · Cliente: $clienteNombre',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Text(
              '${_formatoFecha.format(guia.fechaGeneracion)} · ${_formatoMoneda.format(guia.precioVenta)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            ..._avisoSolicitudCancelacion(context, guia, esquema),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _verPdf(guia),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text('Ver PDF'),
                ),
                if (guia.facturada)
                  const Chip(
                    avatar: Icon(Icons.check_circle_outline, size: 18),
                    label: Text('Factura solicitada'),
                    visualDensity: VisualDensity.compact,
                  )
                else
                  OutlinedButton.icon(
                    onPressed: (procesando || guia.estado == EstadoGuia.cancelada) ? null : () => _solicitarFactura(guia),
                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                    label: const Text('Solicitar factura'),
                  ),
                if (guia.estado != EstadoGuia.cancelada && guia.estado != EstadoGuia.entregada)
                  OutlinedButton.icon(
                    onPressed: procesando ? null : () => _solicitarCancelacion(guia),
                    style: OutlinedButton.styleFrom(foregroundColor: esquema.error),
                    icon: procesando
                        ? SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: esquema.error))
                        : const Icon(Icons.cancel_outlined, size: 18),
                    label: const Text('Cancelar guía'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

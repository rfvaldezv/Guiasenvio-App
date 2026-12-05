import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/guia.dart';
import '../../services/clientes_service.dart';
import '../../services/facturas_service.dart';
import '../../services/guias_service.dart';
import '../guias/pdf_guia_page.dart';
import '../pagos/editar_cliente_dialog.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y, HH:mm', 'es_MX');

/// Buscador de guías reutilizable por:
///   - Soporte (búsqueda libre, sin filtros fijos).
///   - CancelacionesPage (con estado fijo o solicitud pendiente).
///   - MisGuiasPage (con acciones de vendedor habilitadas — 2026-12-04).
///
/// Parámetros:
///   - [soloConSolicitudCancelacionPendiente]: filtra por guías con
///     solicitud de cancelación pendiente (para CancelacionesPage).
///   - [estadoFijo]: fija el estado (p. ej. Cancelada) — oculta el dropdown
///     de estado.
///   - [soloMios]: acota el scope al usuario autenticado (sin equipo).
///   - [mostrarAccionesVendedor] (2026-12-04): cuando es true, muestra
///     acciones adicionales pensadas para vendedores en "Mis Guías":
///       * Sección colapsable de eventos de rastreo (ExpansionTile).
///       * Botón "Reportar problema" (crea ticket ligado a la guía).
///       * Botón "Editar cliente" (abre EditarClienteDialog).
///     En Soporte y Cancelaciones queda en false (default) para no
///     duplicar acciones que ya están en otros flujos.
///
/// Cancelación de Estafeta (2026-10-07): el botón "Cancelar guía" se oculta
/// cuando GuiaDto.PuedeCancelarse es false. Se muestra el motivo en su lugar.
///
/// Recolección (2026-10-07): el botón "Solicitar recolección" crea un ticket
/// que Soporte atiende agendando con la paquetería real.
class BuscarGuiasTab extends ConsumerStatefulWidget {
  const BuscarGuiasTab({
    super.key,
    required this.nombresPorId,
    this.soloConSolicitudCancelacionPendiente = false,
    this.estadoFijo,
    this.soloMios = false,
    this.mostrarAccionesVendedor = false,
  });

  final Map<String, String> nombresPorId;
  final bool soloConSolicitudCancelacionPendiente;
  final EstadoGuia? estadoFijo;
  final bool soloMios;
  final bool mostrarAccionesVendedor;

  @override
  ConsumerState<BuscarGuiasTab> createState() => _BuscarGuiasTabState();
}

class _BuscarGuiasTabState extends ConsumerState<BuscarGuiasTab> {
  final _textoController = TextEditingController();
  EstadoGuia? _estadoFiltro;
  DateTime? _desde;
  DateTime? _hasta;

  // Filtros avanzados (panel "Más filtros").
  bool _filtrosAvanzadosVisibles = false;
  TipoPagoCliente? _tipoPagoFiltro;
  bool _soloSinCobro = false;
  final _paqueteriaController = TextEditingController();
  CanalGuia? _canalFiltro;

  bool _cargando = false;
  bool _yaBusco = false;
  String? _mensajeError;
  List<GuiaDto> _resultados = [];
  final Set<String> _procesando = {};

  /// Guías cuyo rastreo se está refrescando (para spinner en el botón).
  final Set<String> _rastreando = {};

  /// Cliente cargado por guía (solo cuando [mostrarAccionesVendedor] es true).
  final Map<String, ClienteFinalDto> _clientesPorId = {};
  final Set<String> _clientesConError = {};

  bool get _dropdownEstadoVisible =>
      !widget.soloConSolicitudCancelacionPendiente && widget.estadoFijo == null;

  @override
  void initState() {
    super.initState();
    if (widget.soloConSolicitudCancelacionPendiente || widget.estadoFijo != null) {
      _buscar();
    }
  }

  @override
  void dispose() {
    _textoController.dispose();
    _paqueteriaController.dispose();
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
            estado: widget.soloConSolicitudCancelacionPendiente
                ? null
                : (widget.estadoFijo ?? _estadoFiltro),
            desde: _desde,
            hasta: _hasta,
            soloConSolicitudCancelacionPendiente:
                widget.soloConSolicitudCancelacionPendiente ? true : null,
            soloMios: widget.soloMios,
            tipoPago: _tipoPagoFiltro,
            soloSinCobro: _soloSinCobro ? true : null,
            paqueteriaReal: _paqueteriaController.text.trim().isEmpty
                ? null
                : _paqueteriaController.text.trim(),
            canal: _canalFiltro,
          );
      if (mounted) setState(() => _resultados = resultados);
      if (widget.mostrarAccionesVendedor) {
        _cargarClientes(resultados);
      }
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

  /// Solo se usa cuando [mostrarAccionesVendedor] es true (Mis Guías).
  /// BuscarGuiasTab no recibe clienteNombre del backend para no romper la
  /// respuesta existente, así que carga los clientes que aún no conoce.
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

  void _limpiarFiltrosAvanzados() {
    setState(() {
      _tipoPagoFiltro = null;
      _soloSinCobro = false;
      _paqueteriaController.clear();
      _canalFiltro = null;
    });
  }

  void _verPdf(GuiaDto guia) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => PdfGuiaPage(guiaId: guia.id, numeroGuia: guia.numeroGuia),
      ),
    );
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

  void _reportarProblema(GuiaDto guia) {
    // context.push (no context.go) para que el "Volver" del detalle de
    // ticket regrese a la pantalla actual (Mis Guías / Soporte / etc.).
    context.push('/tickets/nuevo', extra: guia);
  }

  Future<void> _abrirNavegador(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    try {
      final abierto = await launchUrl(uri, mode: LaunchMode.externalApplication);
      if (!abierto && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el navegador.')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se pudo abrir el navegador.')),
        );
      }
    }
  }

  Future<void> _rastrear(GuiaDto guia) async {
    if (_rastreando.contains(guia.id)) return;
    setState(() => _rastreando.add(guia.id));

    try {
      try {
        final actualizada = await ref.read(guiasServiceProvider).rastrear(guia.id);
        if (mounted) {
          setState(() {
            final idx = _resultados.indexWhere((g) => g.id == guia.id);
            if (idx >= 0) _resultados[idx] = actualizada;
          });
        }
      } on ApiException {
        // Silencioso — el usuario igual quiere ver la paquetería.
      }

      if (guia.urlRastreoPublico != null && guia.urlRastreoPublico!.isNotEmpty) {
        await _abrirNavegador(guia.urlRastreoPublico!);
      }
    } finally {
      if (mounted) setState(() => _rastreando.remove(guia.id));
    }
  }

  Future<void> _refrescarSolamente(GuiaDto guia) async {
    if (_rastreando.contains(guia.id)) return;
    setState(() => _rastreando.add(guia.id));
    try {
      try {
        final actualizada = await ref.read(guiasServiceProvider).rastrear(guia.id);
        if (mounted) {
          setState(() {
            final idx = _resultados.indexWhere((g) => g.id == guia.id);
            if (idx >= 0) _resultados[idx] = actualizada;
          });
        }
      } on ApiException {
        // Silencioso.
      }
    } finally {
      if (mounted) setState(() => _rastreando.remove(guia.id));
    }
  }

  Future<void> _solicitarRecoleccion(GuiaDto guia) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Solicitar recolección'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Guía ${guia.numeroGuia ?? guia.id.substring(0, 8)} '
              '(${guia.origen} → ${guia.destino}).',
            ),
            const SizedBox(height: 12),
            const Text(
              'Se creará un ticket de soporte para agendar la recolección con '
              'la paquetería. No se agenda automáticamente desde aquí — '
              'Soporte te confirmará en el ticket.',
              style: TextStyle(fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Solicitar recolección'),
          ),
        ],
      ),
    );

    if (confirmar != true) return;

    setState(() => _procesando.add(guia.id));
    try {
      await ref.read(guiasServiceProvider).solicitarRecoleccion(guia.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Solicitud de recolección enviada. Soporte dará seguimiento.'),
          ),
        );
      }
      await _buscar();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      }
    } finally {
      if (mounted) setState(() => _procesando.remove(guia.id));
    }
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
          const SnackBar(
            content: Text('Factura solicitada. Quedará pendiente de que administración la emita.'),
          ),
        );
      }
      await _buscar();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      }
    } finally {
      if (mounted) setState(() => _procesando.remove(guia.id));
    }
  }

  Future<void> _solicitarCancelacion(GuiaDto guia) async {
    final motivoController = TextEditingController();
    var reembolsarCliente = false;

    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Cancelar guía'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Guía ${guia.numeroGuia ?? guia.id.substring(0, 8)} '
                  '(${guia.origen} → ${guia.destino}).',
                ),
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
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('No cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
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
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              reembolsarCliente ? 'Guía cancelada y reembolso solicitado.' : 'Guía cancelada.',
            ),
          ),
        );
      }
      await _buscar();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      }
    } finally {
      if (mounted) setState(() => _procesando.remove(guia.id));
    }
  }

  String _textoDestinoReembolso(TipoPagoCliente tipoPago) => switch (tipoPago) {
        TipoPagoCliente.credito => 'se abonará a su cuenta corriente.',
        TipoPagoCliente.prepago => 'se regresará a su saldo prepago.',
        TipoPagoCliente.pagoInmediato => 'se reembolsará el cargo en Openpay.',
      };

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
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(color: esquema.onErrorContainer),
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
    if (widget.soloConSolicitudCancelacionPendiente) {
      return 'No hay ninguna solicitud de cancelación pendiente.';
    }
    if (widget.estadoFijo == EstadoGuia.cancelada) {
      return 'No hay ninguna guía cancelada.';
    }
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
          DropdownButtonFormField<EstadoGuia?>(
            initialValue: _estadoFiltro,
            decoration: const InputDecoration(labelText: 'Estado'),
            items: [
              const DropdownMenuItem<EstadoGuia?>(value: null, child: Text('Todos')),
              for (final e in EstadoGuia.values)
                DropdownMenuItem<EstadoGuia?>(value: e, child: Text(e.etiqueta)),
            ],
            onChanged: (valor) => setState(() => _estadoFiltro = valor),
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _elegirFecha(esDesde: true),
                child: Text(
                  _desde == null
                      ? 'Desde'
                      : DateFormat('d MMM y', 'es_MX').format(_desde!),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _elegirFecha(esDesde: false),
                child: Text(
                  _hasta == null
                      ? 'Hasta'
                      : DateFormat('d MMM y', 'es_MX').format(_hasta!),
                ),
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
        const SizedBox(height: 8),
        TextButton.icon(
          onPressed: () =>
              setState(() => _filtrosAvanzadosVisibles = !_filtrosAvanzadosVisibles),
          icon: Icon(_filtrosAvanzadosVisibles ? Icons.expand_less : Icons.expand_more),
          label: Text(
            _filtrosAvanzadosVisibles ? 'Ocultar filtros avanzados' : 'Más filtros',
          ),
        ),
        if (_filtrosAvanzadosVisibles) ...[
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  DropdownButtonFormField<CanalGuia?>(
                    initialValue: _canalFiltro,
                    decoration: const InputDecoration(labelText: 'Canal'),
                    items: [
                      const DropdownMenuItem<CanalGuia?>(value: null, child: Text('Todos')),
                      for (final c in CanalGuia.values)
                        DropdownMenuItem<CanalGuia?>(value: c, child: Text(c.etiqueta)),
                    ],
                    onChanged: (valor) => setState(() => _canalFiltro = valor),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<TipoPagoCliente?>(
                    initialValue: _tipoPagoFiltro,
                    decoration: const InputDecoration(labelText: 'Tipo de pago'),
                    items: const [
                      DropdownMenuItem<TipoPagoCliente?>(value: null, child: Text('Todos')),
                      DropdownMenuItem<TipoPagoCliente?>(
                        value: TipoPagoCliente.pagoInmediato,
                        child: Text('Pago inmediato'),
                      ),
                      DropdownMenuItem<TipoPagoCliente?>(
                        value: TipoPagoCliente.prepago,
                        child: Text('Prepago'),
                      ),
                      DropdownMenuItem<TipoPagoCliente?>(
                        value: TipoPagoCliente.credito,
                        child: Text('Crédito'),
                      ),
                    ],
                    onChanged: (valor) => setState(() => _tipoPagoFiltro = valor),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _paqueteriaController,
                    decoration: const InputDecoration(
                      labelText: 'Paquetería',
                      hintText: 'p. ej. Estafeta, FedEx, DHL',
                      prefixIcon: Icon(Icons.local_shipping_outlined),
                    ),
                  ),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _soloSinCobro,
                    onChanged: (valor) => setState(() => _soloSinCobro = valor ?? false),
                    title: const Text('Solo sin cobro'),
                    subtitle: const Text(
                      'Guías sin OpenpayCargoId (auditoría de fraudes)',
                      style: TextStyle(fontSize: 11),
                    ),
                  ),
                  const SizedBox(height: 4),
                  TextButton.icon(
                    onPressed: _limpiarFiltrosAvanzados,
                    icon: const Icon(Icons.clear_all),
                    label: const Text('Limpiar filtros avanzados'),
                  ),
                ],
              ),
            ),
          ),
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: _cargando ? null : _buscar,
          icon: _cargando
              ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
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
        if (_yaBusco && _resultados.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${_resultados.length} resultado(s).',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
        for (final guia in _resultados) _tarjetaGuia(context, guia, esquema),
      ],
    );
  }

  Widget _tarjetaGuia(BuildContext context, GuiaDto guia, ColorScheme esquema) {
    final procesando = _procesando.contains(guia.id);
    final rastreando = _rastreando.contains(guia.id);
    final vendedorNombre = guia.vendedorNombre ??
        widget.nombresPorId[guia.vendedorId] ??
        'vendedor ${guia.vendedorId.substring(0, 8)}';
    final clienteNombre =
        guia.clienteNombre ?? 'cliente ${guia.clienteFinalId.substring(0, 8)}';
    final tieneUrlPublica =
        guia.urlRastreoPublico != null && guia.urlRastreoPublico!.isNotEmpty;

    final puedeSolicitarRecoleccion = guia.estado != EstadoGuia.entregada &&
        guia.estado != EstadoGuia.cancelada &&
        !guia.recoleccionSolicitada;

    final cliente = _clientesPorId[guia.clienteFinalId];
    final conErrorCliente = _clientesConError.contains(guia.clienteFinalId);

    final cancelacionYaSolicitada = guia.eventosRastreo.any(
      (e) => e.fuente == 'SolicitudCancelacion',
    );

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
            // Fila de cliente con botón "Editar" (solo vendedor).
            if (widget.mostrarAccionesVendedor) ...[
              const SizedBox(height: 4),
              Row(
                children: [
                  Icon(Icons.person_outline, size: 16, color: esquema.outline),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Text(
                      cliente == null
                          ? (conErrorCliente
                              ? 'Cliente no disponible'
                              : 'Cargando cliente…')
                          : [
                              cliente.razonSocial,
                              if (cliente.rfc != null && cliente.rfc!.isNotEmpty)
                                cliente.rfc!,
                            ].join(' · '),
                      style: Theme.of(context).textTheme.bodySmall,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (cliente != null)
                    InkWell(
                      onTap: () => _editarCliente(cliente),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Text(
                          'Editar',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 4),
            Text(
              '${_formatoFecha.format(guia.fechaGeneracion)} · ${_formatoMoneda.format(guia.precioVenta)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 2),
            Text(
              'Pago: ${guia.tipoPago.etiqueta} · Canal: ${guia.canal.etiqueta}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (guia.paqueteriaReal != null && guia.paqueteriaReal!.trim().isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                guia.servicioReal != null && guia.servicioReal!.trim().isNotEmpty
                    ? 'Paquetería: ${guia.paqueteriaReal} · ${guia.servicioReal}'
                    : 'Paquetería: ${guia.paqueteriaReal}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            ..._avisoSolicitudCancelacion(context, guia, esquema),
            // Sección de eventos de rastreo (solo vendedor).
            if (widget.mostrarAccionesVendedor && guia.eventosRastreo.isNotEmpty) ...[
              const SizedBox(height: 8),
              _seccionEventosRastreo(context, guia, esquema, rastreando),
            ],
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  onPressed: () => _verPdf(guia),
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: const Text('Ver PDF'),
                ),
                if (tieneUrlPublica)
                  OutlinedButton.icon(
                    onPressed: rastreando ? null : () => _rastrear(guia),
                    icon: rastreando
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.location_searching_outlined, size: 18),
                    label: const Text('Rastrear'),
                  )
                else
                  OutlinedButton.icon(
                    onPressed: rastreando ? null : () => _refrescarSolamente(guia),
                    icon: rastreando
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh, size: 18),
                    label: const Text('Refrescar rastreo'),
                  ),
                if (guia.facturada)
                  const Chip(
                    avatar: Icon(Icons.check_circle_outline, size: 18),
                    label: Text('Factura solicitada'),
                    visualDensity: VisualDensity.compact,
                  )
                else
                  OutlinedButton.icon(
                    onPressed: (procesando || guia.estado == EstadoGuia.cancelada)
                        ? null
                        : () => _solicitarFactura(guia),
                    icon: const Icon(Icons.receipt_long_outlined, size: 18),
                    label: const Text('Solicitar factura'),
                  ),
                if (puedeSolicitarRecoleccion)
                  OutlinedButton.icon(
                    onPressed: procesando ? null : () => _solicitarRecoleccion(guia),
                    icon: procesando
                        ? const SizedBox(
                            height: 16,
                            width: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.local_shipping_outlined, size: 18),
                    label: const Text('Solicitar recolección'),
                  )
                else if (guia.recoleccionSolicitada)
                  Chip(
                    avatar: const Icon(Icons.local_shipping_outlined, size: 18),
                    label: const Text('Recolección solicitada'),
                    visualDensity: VisualDensity.compact,
                    backgroundColor: esquema.secondaryContainer.withValues(alpha: 0.5),
                  ),
                // "Reportar problema" — solo vendedor.
                if (widget.mostrarAccionesVendedor)
                  OutlinedButton.icon(
                    onPressed: () => _reportarProblema(guia),
                    icon: const Icon(Icons.report_problem_outlined, size: 18),
                    label: const Text('Reportar problema'),
                  ),
                if (guia.puedeCancelarse)
                  cancelacionYaSolicitada
                      ? const Chip(
                          avatar: Icon(Icons.info_outline, size: 18),
                          label: Text('Cancelación solicitada'),
                          visualDensity: VisualDensity.compact,
                        )
                      : OutlinedButton.icon(
                          onPressed: procesando ? null : () => _solicitarCancelacion(guia),
                          style: OutlinedButton.styleFrom(foregroundColor: esquema.error),
                          icon: procesando
                              ? SizedBox(
                                  height: 16,
                                  width: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: esquema.error,
                                  ),
                                )
                              : const Icon(Icons.cancel_outlined, size: 18),
                          label: const Text('Cancelar guía'),
                        )
                else if (guia.motivoNoCancelable != null &&
                    guia.motivoNoCancelable!.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: esquema.errorContainer.withValues(alpha: 0.5),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.info_outline, size: 16, color: esquema.onErrorContainer),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            guia.motivoNoCancelable!,
                            style: TextStyle(fontSize: 12, color: esquema.onErrorContainer),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _seccionEventosRastreo(
    BuildContext context,
    GuiaDto guia,
    ColorScheme esquema,
    bool rastreando,
  ) {
    final eventos = [...guia.eventosRastreo]..sort((a, b) => b.fecha.compareTo(a.fecha));

    return Card(
      elevation: 0,
      color: esquema.surfaceContainerHighest.withValues(alpha: 0.5),
      margin: EdgeInsets.zero,
      child: ExpansionTile(
        tilePadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
        childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
        shape: const Border(),
        collapsedShape: const Border(),
        leading: Icon(Icons.timeline, size: 20, color: esquema.primary),
        title: Text(
          'Rastreo · ${eventos.length} evento${eventos.length == 1 ? '' : 's'}',
          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              onPressed: rastreando ? null : () => _refrescarSolamente(guia),
              icon: rastreando
                  ? const SizedBox(
                      height: 16,
                      width: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh, size: 20),
              tooltip: 'Refrescar eventos',
              visualDensity: VisualDensity.compact,
            ),
            const Icon(Icons.expand_more),
          ],
        ),
        children: [
          for (final evento in eventos) _filaEvento(context, evento, esquema),
        ],
      ),
    );
  }

  Widget _filaEvento(BuildContext context, RastreoEventoDto evento, ColorScheme esquema) {
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Icon(Icons.circle, size: 8, color: esquema.primary),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  evento.descripcion,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      _formatoFecha.format(evento.fecha),
                      style: TextStyle(fontSize: 11, color: esquema.outline),
                    ),
                    if (evento.ubicacion != null && evento.ubicacion!.trim().isNotEmpty) ...[
                      Text(' · ', style: TextStyle(fontSize: 11, color: esquema.outline)),
                      Flexible(
                        child: Text(
                          evento.ubicacion!,
                          style: TextStyle(fontSize: 11, color: esquema.outline),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
          if (evento.fuente != 'API Proveedor' && evento.fuente != 'Manual')
            Padding(
              padding: const EdgeInsets.only(left: 4),
              child: Chip(
                label: Text(evento.fuente, style: const TextStyle(fontSize: 10)),
                visualDensity: VisualDensity.compact,
                padding: EdgeInsets.zero,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
        ],
      ),
    );
  }
}

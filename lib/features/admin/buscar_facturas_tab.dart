import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/factura.dart';
import '../../models/forma_pago.dart';
import '../../services/clientes_service.dart';
import '../../services/facturas_service.dart';
import '../../services/usuarios_service.dart';
import 'cobrar_factura_dialog.dart';
import 'descargar_factura.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Buscador de facturas con acciones (emitir/cancelar/descargar) — extraído
/// de facturas_page.dart para poder reusarlo también en CancelacionesPage
/// con un estado fijo, sin duplicar la lógica de búsqueda/cancelación. Es el
/// único punto de la app que también encuentra facturas ya Canceladas o
/// fuera de las 100 emitidas más recientes que trae FacturasPage (ver
/// FacturasService.buscar).
///
/// [estadoFijo] null = pestaña "Buscar" de Facturación (dropdown de Estado
/// visible, no busca sola); [estadoFijo] fijo (p. ej. Cancelada) = historial
/// ya filtrado a ese estado, sin dropdown, busca sola al entrar — usado por
/// CancelacionesPage. [onAccionRealizada] se llama tras emitir/cancelar, para
/// que una pantalla contenedora (como FacturasPage) pueda refrescar sus
/// propias listas de Pendientes/Emitidas si hace falta.
class BuscarFacturasTab extends ConsumerStatefulWidget {
  const BuscarFacturasTab({super.key, this.estadoFijo, this.onAccionRealizada});

  final EstadoFactura? estadoFijo;
  final VoidCallback? onAccionRealizada;

  @override
  ConsumerState<BuscarFacturasTab> createState() => _BuscarFacturasTabState();
}

class _BuscarFacturasTabState extends ConsumerState<BuscarFacturasTab> {
  final _textoController = TextEditingController();
  ClienteFinalDto? _cliente;
  String? _vendedorId;
  EstadoFactura? _estadoFiltro;
  TipoFactura? _tipo;
  DateTime? _desde;
  DateTime? _hasta;
  bool _cargando = false;
  bool _yaBusco = false;
  String? _mensajeError;
  List<FacturaDto> _resultados = [];
  final Set<String> _emitiendo = {};
  final Set<String> _cancelando = {};

  /// id de vendedor → nombre, para el dropdown de "Vendedor" — mismo patrón
  /// que soporte_guias_page.dart/buscar_guias_tab.dart.
  Map<String, String> _nombresVendedor = {};

  bool get _dropdownEstadoVisible => widget.estadoFijo == null;

  /// Catálogo c_MotivoCancelacion del SAT soportado hoy por el backend (ver
  /// CancelarFacturaCommand), sin el "01" (con relación a un CFDI sustituto),
  /// que todavía no está disponible.
  static const _motivosCancelacion = <(String codigo, String etiqueta)>[
    ('02', '02 - Comprobante emitido con errores, sin relación'),
    ('03', '03 - La operación no se llevó a cabo'),
    ('04', '04 - Nominativa relacionada en una factura global'),
  ];

  @override
  void initState() {
    super.initState();
    _cargarVendedores();
    // El historial con estado fijo (p. ej. "Facturas canceladas" en
    // CancelacionesPage) debe llegar ya cargado, sin que el usuario tenga
    // que darle a Buscar primero.
    if (widget.estadoFijo != null) _buscar();
  }

  @override
  void dispose() {
    _textoController.dispose();
    super.dispose();
  }

  Future<void> _cargarVendedores() async {
    try {
      final usuarios = await ref.read(usuariosServiceProvider).listarUsuarios();
      if (mounted) setState(() => _nombresVendedor = {for (final u in usuarios) u.id: u.nombre});
    } on ApiException {
      // No es crítico: el dropdown de vendedor simplemente queda vacío.
    }
  }

  Future<void> _buscar() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      final resultados = await ref.read(facturasServiceProvider).buscar(
            texto: _textoController.text.trim(),
            clienteFinalId: _cliente?.id,
            vendedorId: _vendedorId,
            estado: widget.estadoFijo ?? _estadoFiltro,
            tipo: _tipo,
            desde: _desde,
            hasta: _hasta,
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

  /// Picker de cliente — usa ClientesService.buscar (autocompletado por
  /// razón social/RFC/email, ya usado en el cotizador), sin depender de
  /// conocer de antemano el vendedor del cliente.
  Future<void> _seleccionarCliente() async {
    List<ClienteFinalDto> inicial = [];
    try {
      inicial = await ref.read(clientesServiceProvider).buscar();
    } on ApiException {
      // Silencioso: el picker simplemente abre vacío y se puede buscar a mano.
    }
    if (!mounted) return;

    final controller = TextEditingController();
    var resultados = inicial;
    var buscando = false;
    String? error;

    final elegido = await showDialog<ClienteFinalDto>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) {
          Future<void> buscar() async {
            setDialogState(() {
              buscando = true;
              error = null;
            });
            try {
              final lista = await ref.read(clientesServiceProvider).buscar(texto: controller.text.trim());
              setDialogState(() => resultados = lista);
            } on ApiException catch (e) {
              setDialogState(() => error = e.mensaje);
            } finally {
              setDialogState(() => buscando = false);
            }
          }

          return AlertDialog(
            title: const Text('Filtrar por cliente'),
            content: SizedBox(
              width: 360,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: controller,
                    decoration: InputDecoration(
                      labelText: 'Razón social, RFC o email',
                      prefixIcon: const Icon(Icons.search),
                      suffixIcon: IconButton(icon: const Icon(Icons.arrow_forward), onPressed: buscar),
                    ),
                    onSubmitted: (_) => buscar(),
                  ),
                  const SizedBox(height: 12),
                  if (buscando)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (error != null)
                    ErrorBanner(mensaje: error!)
                  else if (resultados.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 16),
                      child: Text('Sin resultados.'),
                    )
                  else
                    SizedBox(
                      height: 240,
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: resultados.length,
                        itemBuilder: (_, i) {
                          final cliente = resultados[i];
                          return ListTile(
                            title: Text(cliente.razonSocial),
                            subtitle: Text(cliente.rfc ?? cliente.email),
                            onTap: () => Navigator.of(dialogContext).pop(cliente),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cerrar')),
            ],
          );
        },
      ),
    );

    if (elegido != null && mounted) setState(() => _cliente = elegido);
  }

  Future<void> _emitir(FacturaDto factura) async {
    setState(() => _emitiendo.add(factura.id));
    try {
      final emitida = await ref.read(facturasServiceProvider).emitir(factura.id);
      if (mounted) {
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
      widget.onAccionRealizada?.call();
      await _buscar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _emitiendo.remove(factura.id));
    }
  }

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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Factura folio ${factura.folio ?? factura.id.substring(0, 8)} cancelada.')),
        );
      }
      widget.onAccionRealizada?.call();
      await _buscar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _cancelando.remove(factura.id));
    }
  }

  /// Abre CobrarFacturaDialog (forma de pago + referencia) y, si se
  /// confirma, registra el cobro — ver FacturasController.Cobrar. Mismo
  /// patrón que _emitir/_cancelar: refresca la búsqueda y avisa al
  /// contenedor (FacturasPage) para que también actualice sus propias
  /// listas.
  Future<void> _cobrar(FacturaDto factura) async {
    final cobrada = await showDialog<FacturaDto>(
      context: context,
      builder: (_) => CobrarFacturaDialog(factura: factura),
    );
    if (cobrada == null) return;

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Factura folio ${cobrada.folio ?? cobrada.id.substring(0, 8)} marcada como cobrada.')),
      );
    }
    widget.onAccionRealizada?.call();
    await _buscar();
  }

  Color _colorEstadoFactura(EstadoFactura estado, ColorScheme esquema) => switch (estado) {
        EstadoFactura.pendiente => Colors.amber,
        EstadoFactura.emitida => Colors.green,
        EstadoFactura.cancelada => esquema.error,
        EstadoFactura.cobrada => esquema.primary,
      };

  /// "Cliente Fulano" / "Vendedor Fulano" — el backend ya resuelve
  /// clienteNombre/vendedorNombre (ver FacturaDto), así que solo se cae al
  /// Guid crudo si por lo que sea no vino resuelto (respuesta vieja en caché).
  String _receptorFactura(FacturaDto factura) => factura.tipo == TipoFactura.consumoCliente
      ? 'Cliente ${factura.clienteNombre ?? factura.clienteFinalId?.substring(0, 8) ?? '—'}'
      : 'Vendedor ${factura.vendedorNombre ?? factura.vendedorId?.substring(0, 8) ?? '—'}';

  String get _textoVacio =>
      widget.estadoFijo == EstadoFactura.cancelada
          ? 'No hay ninguna factura cancelada.'
          : 'No se encontró ninguna factura con esos filtros.';

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        TextField(
          controller: _textoController,
          decoration: const InputDecoration(
            labelText: 'Folio o UUID',
            prefixIcon: Icon(Icons.search),
          ),
          onSubmitted: (_) => _buscar(),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _seleccionarCliente,
                icon: const Icon(Icons.person_outline, size: 18),
                label: Text(
                  _cliente?.razonSocial ?? 'Filtrar por cliente',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
            if (_cliente != null)
              IconButton(
                tooltip: 'Quitar filtro de cliente',
                icon: const Icon(Icons.clear),
                onPressed: () => setState(() => _cliente = null),
              ),
          ],
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: _vendedorId,
          decoration: const InputDecoration(labelText: 'Vendedor'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Todos')),
            for (final entrada in _nombresVendedor.entries)
              DropdownMenuItem<String?>(value: entrada.key, child: Text(entrada.value, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: (valor) => setState(() => _vendedorId = valor),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            if (_dropdownEstadoVisible)
              Expanded(
                child: DropdownButtonFormField<EstadoFactura?>(
                  initialValue: _estadoFiltro,
                  decoration: const InputDecoration(labelText: 'Estado'),
                  items: [
                    const DropdownMenuItem<EstadoFactura?>(value: null, child: Text('Todos')),
                    for (final e in EstadoFactura.values) DropdownMenuItem<EstadoFactura?>(value: e, child: Text(e.etiqueta)),
                  ],
                  onChanged: (valor) => setState(() => _estadoFiltro = valor),
                ),
              ),
            if (_dropdownEstadoVisible) const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<TipoFactura?>(
                initialValue: _tipo,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: [
                  const DropdownMenuItem<TipoFactura?>(value: null, child: Text('Todos')),
                  for (final t in TipoFactura.values) DropdownMenuItem<TipoFactura?>(value: t, child: Text(t.etiqueta)),
                ],
                onChanged: (valor) => setState(() => _tipo = valor),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: () => _elegirFecha(esDesde: true),
                child: Text(_desde == null ? 'Desde' : _formatoFecha.format(_desde!)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                onPressed: () => _elegirFecha(esDesde: false),
                child: Text(_hasta == null ? 'Hasta' : _formatoFecha.format(_hasta!)),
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
        for (final factura in _resultados) _tarjetaFactura(context, factura, esquema),
      ],
    );
  }

  Widget _tarjetaFactura(BuildContext context, FacturaDto factura, ColorScheme esquema) {
    final receptor = _receptorFactura(factura);
    final emitiendo = _emitiendo.contains(factura.id);
    final cancelando = _cancelando.contains(factura.id);
    final color = _colorEstadoFactura(factura.estado, esquema);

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
                    '${factura.folio ?? 'Sin folio'} · $receptor',
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Chip(
                  label: Text(factura.estado.etiqueta),
                  backgroundColor: color.withValues(alpha: 0.15),
                  labelStyle: TextStyle(color: color),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(factura.tipo.etiqueta, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Text(
              '${_formatoFecha.format(factura.periodoInicio)} – ${_formatoFecha.format(factura.periodoFin)}'
              '${factura.fechaEmision != null ? ' · emitida ${_formatoFecha.format(factura.fechaEmision!)}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (factura.estado == EstadoFactura.cobrada && factura.fechaCobro != null)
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
            Text('Total ${_formatoMoneda.format(factura.total)}', style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 8,
              runSpacing: 8,
              children: [
                if (factura.estado != EstadoFactura.pendiente)
                  OutlinedButton.icon(
                    onPressed: () => descargarFactura(context, ref, factura.id, factura.folio),
                    icon: const Icon(Icons.download_outlined, size: 18),
                    label: const Text('Descargar'),
                  ),
                if (factura.estado == EstadoFactura.pendiente)
                  FilledButton.icon(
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
                if (factura.estado == EstadoFactura.emitida)
                  FilledButton.icon(
                    onPressed: () => _cobrar(factura),
                    icon: const Icon(Icons.paid_outlined, size: 18),
                    label: const Text('Cobrar'),
                  ),
                if (factura.estado == EstadoFactura.emitida)
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(foregroundColor: esquema.error),
                    onPressed: cancelando ? null : () => _cancelar(factura),
                    icon: cancelando
                        ? SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2, color: esquema.error))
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

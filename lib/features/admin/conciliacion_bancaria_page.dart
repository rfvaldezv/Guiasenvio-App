import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/forma_pago.dart';
import '../../models/movimiento_caja.dart';
import '../../services/clientes_service.dart';
import '../../services/conciliacion_bancaria_service.dart';
import '../../services/usuarios_service.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');
final _formatoFechaHora = DateFormat('d MMM y, HH:mm', 'es_MX');

/// Vista consolidada de "cuenta corriente ampliada / conciliación bancaria"
/// (Fase 4 — ver ConciliacionBancariaController/BuscarMovimientosCajaQuery):
/// TODO cargo y abono de cualquier esquema de pago (crédito, prepago, pago
/// inmediato, mostrador, factura cobrada), filtrable por cliente/vendedor/
/// todos — la idea original del cliente: "cargos y abonos del tipo que sea,
/// por filtros los ubicamos, ahí aparece lo que necesitamos para la
/// conciliación bancaria, ya que finalmente todo entra al banco". No
/// confundir con "Conciliación" en el Drawer (ConciliacionesPage): esa es
/// contra el soporte de un proveedor de paquetería, un concepto distinto.
class ConciliacionBancariaPage extends ConsumerStatefulWidget {
  const ConciliacionBancariaPage({super.key});

  @override
  ConsumerState<ConciliacionBancariaPage> createState() => _ConciliacionBancariaPageState();
}

class _ConciliacionBancariaPageState extends ConsumerState<ConciliacionBancariaPage> {
  ClienteFinalDto? _cliente;
  String? _vendedorId;
  NaturalezaMovimientoCaja? _naturaleza;
  TipoMovimientoCaja? _tipo;
  DateTime? _desde;
  DateTime? _hasta;

  bool _cargando = false;
  String? _mensajeError;
  List<MovimientoCajaDto> _resultados = [];
  Map<String, String> _nombresVendedor = {};

  @override
  void initState() {
    super.initState();
    _cargarVendedores();
    _buscar();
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
      final resultados = await ref.read(conciliacionBancariaServiceProvider).buscarMovimientos(
            clienteFinalId: _cliente?.id,
            vendedorId: _vendedorId,
            naturaleza: _naturaleza,
            tipo: _tipo,
            desde: _desde,
            hasta: _hasta,
          );
      if (mounted) setState(() => _resultados = resultados);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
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

  /// Picker de cliente — mismo patrón que BuscarFacturasTab._seleccionarCliente
  /// (autocompletado por razón social/RFC/email vía ClientesService.buscar).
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

  double get _totalAbonos => _resultados
      .where((m) => m.naturaleza == NaturalezaMovimientoCaja.abono)
      .fold(0.0, (suma, m) => suma + m.monto);

  double get _totalCargos => _resultados
      .where((m) => m.naturaleza == NaturalezaMovimientoCaja.cargo)
      .fold(0.0, (suma, m) => suma + m.monto);

  Color _colorNaturaleza(NaturalezaMovimientoCaja naturaleza, ColorScheme esquema) =>
      naturaleza == NaturalezaMovimientoCaja.abono ? Colors.green : esquema.error;

  /// "Cliente Fulano" — solo los movimientos con ClienteFinalId lo traen; el
  /// vendedor siempre está (ver MovimientoCaja.VendedorId, obligatorio).
  String _descripcionReceptor(MovimientoCajaDto movimiento) {
    final vendedor = 'Vendedor ${movimiento.vendedorNombre ?? movimiento.vendedorId.substring(0, 8)}';
    if (movimiento.clienteFinalId == null) return vendedor;
    return 'Cliente ${movimiento.clienteNombre ?? movimiento.clienteFinalId!.substring(0, 8)} · $vendedor';
  }

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Todo cargo y abono de cualquier esquema de pago (crédito, prepago, pago inmediato, mostrador, '
          'factura cobrada) en un solo lugar — para conciliar contra el estado de cuenta bancario.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _seleccionarCliente,
                icon: const Icon(Icons.person_outline, size: 18),
                label: Text(_cliente?.razonSocial ?? 'Cliente: todos', overflow: TextOverflow.ellipsis),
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
            Expanded(
              child: DropdownButtonFormField<NaturalezaMovimientoCaja?>(
                initialValue: _naturaleza,
                decoration: const InputDecoration(labelText: 'Naturaleza'),
                items: [
                  const DropdownMenuItem<NaturalezaMovimientoCaja?>(value: null, child: Text('Todas')),
                  for (final n in NaturalezaMovimientoCaja.values)
                    DropdownMenuItem<NaturalezaMovimientoCaja?>(value: n, child: Text(n.etiqueta)),
                ],
                onChanged: (valor) => setState(() => _naturaleza = valor),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<TipoMovimientoCaja?>(
                initialValue: _tipo,
                decoration: const InputDecoration(labelText: 'Tipo'),
                items: [
                  const DropdownMenuItem<TipoMovimientoCaja?>(value: null, child: Text('Todos')),
                  for (final t in TipoMovimientoCaja.values)
                    DropdownMenuItem<TipoMovimientoCaja?>(value: t, child: Text(t.etiqueta, overflow: TextOverflow.ellipsis)),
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
        if (!_cargando && _resultados.isNotEmpty) _tarjetaResumen(context, esquema),
        const SizedBox(height: 12),
        if (!_cargando && _resultados.isEmpty && _mensajeError == null)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: Text('No hay movimientos con esos filtros.')),
          ),
        for (final movimiento in _resultados) _tarjetaMovimiento(context, movimiento, esquema),
      ],
    );
  }

  Widget _tarjetaResumen(BuildContext context, ColorScheme esquema) {
    return Card(
      color: esquema.surfaceContainerHighest,
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Abonos (${_resultados.where((m) => m.naturaleza == NaturalezaMovimientoCaja.abono).length})',
                      style: Theme.of(context).textTheme.bodySmall),
                  Text(_formatoMoneda.format(_totalAbonos),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: Colors.green)),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Cargos (${_resultados.where((m) => m.naturaleza == NaturalezaMovimientoCaja.cargo).length})',
                      style: Theme.of(context).textTheme.bodySmall),
                  Text(_formatoMoneda.format(_totalCargos),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(color: esquema.error)),
                ],
              ),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Neto', style: Theme.of(context).textTheme.bodySmall),
                  Text(_formatoMoneda.format(_totalAbonos - _totalCargos), style: Theme.of(context).textTheme.titleMedium),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tarjetaMovimiento(BuildContext context, MovimientoCajaDto movimiento, ColorScheme esquema) {
    final color = _colorNaturaleza(movimiento.naturaleza, esquema);
    final signo = movimiento.naturaleza == NaturalezaMovimientoCaja.abono ? '+' : '−';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: color.withValues(alpha: 0.15),
          child: Icon(
            movimiento.naturaleza == NaturalezaMovimientoCaja.abono ? Icons.arrow_downward : Icons.arrow_upward,
            color: color,
          ),
        ),
        title: Text(movimiento.concepto, overflow: TextOverflow.ellipsis),
        subtitle: Text(
          '${movimiento.tipo.etiqueta} · ${_descripcionReceptor(movimiento)}\n'
          '${_formatoFechaHora.format(movimiento.fecha)}'
          '${movimiento.formaPago != null ? ' · ${movimiento.formaPago!.etiqueta}' : ''}'
          '${movimiento.referenciaExterna != null ? ' · ref. ${movimiento.referenciaExterna}' : ''}',
        ),
        isThreeLine: true,
        trailing: Text(
          '$signo${_formatoMoneda.format(movimiento.monto)}',
          style: Theme.of(context).textTheme.titleSmall?.copyWith(color: color, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

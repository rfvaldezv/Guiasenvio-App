import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/cuenta_corriente.dart';
import '../../models/cuenta_prepago.dart';
import '../../models/usuario.dart';
import '../../services/clientes_service.dart';
import '../../services/pagos_service.dart';
import '../../services/usuarios_service.dart';
import '../pagos/descargar_estado_cuenta.dart';
import '../pagos/editar_cliente_dialog.dart';
import '../pagos/gestionar_metodo_pago_page.dart';
import '../pagos/registrar_recarga_prepago_dialog.dart';
import 'registrar_abono_dialog.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y, HH:mm', 'es_MX');

/// Pantalla exclusiva de Administrador: los 3 esquemas de pago de los
/// clientes (ver README) en 3 pestañas — Crédito (cuenta corriente, ya
/// existía) y Prepago (saldo prepagado, espejo de crédito) llevan cuenta,
/// estado de cuenta descargable y abono/recarga manual; Pago inmediato solo
/// administra la tarjeta guardada de Openpay, no tiene saldo que consultar.
class PagosPage extends StatelessWidget {
  const PagosPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Pagos'),
          bottom: const TabBar(tabs: [
            Tab(text: 'Crédito'),
            Tab(text: 'Prepago'),
            Tab(text: 'Pago inmediato'),
          ]),
        ),
        body: const TabBarView(children: [
          _CuentaTab(esquema: TipoPagoCliente.credito),
          _CuentaTab(esquema: TipoPagoCliente.prepago),
          _TarjetasTab(),
        ]),
      ),
    );
  }
}

/// Selector común de vendedor → cliente (filtrado por [esquema]) que
/// comparten las 3 pestañas — solo elige, no carga ni muestra nada del
/// cliente elegido; eso lo hace cada pestaña con [onClienteSeleccionado].
class _SelectorVendedorCliente extends ConsumerStatefulWidget {
  const _SelectorVendedorCliente({
    required this.esquema,
    required this.onClienteSeleccionado,
  });

  final TipoPagoCliente esquema;
  final ValueChanged<ClienteFinalDto?> onClienteSeleccionado;

  @override
  ConsumerState<_SelectorVendedorCliente> createState() => _SelectorVendedorClienteState();
}

class _SelectorVendedorClienteState extends ConsumerState<_SelectorVendedorCliente> {
  bool _cargandoVendedores = true;
  String? _mensajeError;
  List<UsuarioDto> _vendedores = [];
  String? _vendedorId;

  bool _cargandoClientes = false;
  List<ClienteFinalDto> _clientes = [];
  ClienteFinalDto? _clienteSeleccionado;

  @override
  void initState() {
    super.initState();
    _cargarVendedores();
  }

  Future<void> _cargarVendedores() async {
    setState(() {
      _cargandoVendedores = true;
      _mensajeError = null;
    });
    try {
      final vendedores = await ref.read(usuariosServiceProvider).listarVendedores();
      if (mounted) setState(() => _vendedores = vendedores);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoVendedores = false);
    }
  }

  Future<void> _cargarClientes(String vendedorId) async {
    setState(() {
      _cargandoClientes = true;
      _mensajeError = null;
      _clientes = [];
      _clienteSeleccionado = null;
    });
    widget.onClienteSeleccionado(null);
    try {
      final clientes = await ref.read(clientesServiceProvider).listarPorVendedor(vendedorId);
      if (mounted) {
        setState(() => _clientes = clientes.where((c) => c.tipoPago == widget.esquema).toList());
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoClientes = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
        if (_cargandoVendedores)
          const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
        else if (_vendedores.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 32),
            child: Center(child: Text('Todavía no hay vendedores registrados.')),
          )
        else ...[
          DropdownButtonFormField<String>(
            initialValue: _vendedorId,
            decoration: const InputDecoration(labelText: 'Vendedor'),
            items: _vendedores.map((v) => DropdownMenuItem(value: v.id, child: Text(v.nombre))).toList(),
            onChanged: (valor) {
              setState(() => _vendedorId = valor);
              if (valor != null) _cargarClientes(valor);
            },
          ),
          const SizedBox(height: 12),
          if (_cargandoClientes)
            const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
          else if (_vendedorId != null && _clientes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Center(child: Text('Este vendedor no tiene clientes con este esquema de pago.')),
            )
          else if (_clientes.isNotEmpty)
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<ClienteFinalDto>(
                    initialValue: _clienteSeleccionado,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Cliente'),
                    items: _clientes
                        .map((c) => DropdownMenuItem(value: c, child: Text(c.razonSocial, overflow: TextOverflow.ellipsis)))
                        .toList(),
                    onChanged: (valor) {
                      setState(() => _clienteSeleccionado = valor);
                      widget.onClienteSeleccionado(valor);
                    },
                  ),
                ),
                if (_clienteSeleccionado != null) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    tooltip: 'Editar cliente',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () async {
                      final cliente = _clienteSeleccionado!;
                      final actualizado = await showDialog<ClienteFinalDto>(
                        context: context,
                        builder: (_) => EditarClienteDialog(cliente: cliente),
                      );
                      if (actualizado == null || !mounted) return;
                      setState(() {
                        _clientes = _clientes.map((c) => c.id == actualizado.id ? actualizado : c).toList();
                        _clienteSeleccionado = actualizado;
                      });
                      widget.onClienteSeleccionado(actualizado);
                    },
                  ),
                ],
              ],
            ),
        ],
      ],
    );
  }
}

/// Crédito o Prepago: cuenta con saldo, movimientos, registro manual
/// (abono/recarga) y descarga de estado de cuenta (CSV/PDF).
class _CuentaTab extends StatefulWidget {
  const _CuentaTab({required this.esquema});

  final TipoPagoCliente esquema;

  @override
  State<_CuentaTab> createState() => _CuentaTabState();
}

class _CuentaTabState extends State<_CuentaTab> {
  ClienteFinalDto? _cliente;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _SelectorVendedorCliente(
          esquema: widget.esquema,
          onClienteSeleccionado: (c) => setState(() => _cliente = c),
        ),
        if (_cliente != null) ...[
          const SizedBox(height: 16),
          // Key por id: fuerza recrear este widget (y su State, con su
          // propio initState que carga la cuenta) cada vez que cambia el
          // cliente elegido, en vez de tener que comparar "cliente
          // anterior vs. nuevo" a mano dentro de build().
          _CuentaDetalle(key: ValueKey(_cliente!.id), esquema: widget.esquema, clienteFinalId: _cliente!.id),
        ],
      ],
    );
  }
}

class _CuentaDetalle extends ConsumerStatefulWidget {
  const _CuentaDetalle({super.key, required this.esquema, required this.clienteFinalId});

  final TipoPagoCliente esquema;
  final String clienteFinalId;

  @override
  ConsumerState<_CuentaDetalle> createState() => _CuentaDetalleState();
}

class _CuentaDetalleState extends ConsumerState<_CuentaDetalle> {
  bool _cargando = true;
  String? _mensajeError;
  CuentaCorrienteDto? _cuentaCredito;
  CuentaPrepagoDto? _cuentaPrepago;

  bool get _esCredito => widget.esquema == TipoPagoCliente.credito;

  @override
  void initState() {
    super.initState();
    _cargarCuenta();
  }

  Future<void> _cargarCuenta() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      if (_esCredito) {
        final cuenta = await ref.read(pagosServiceProvider).obtenerEstadoCuenta(widget.clienteFinalId);
        if (mounted) setState(() => _cuentaCredito = cuenta);
      } else {
        final cuenta = await ref.read(pagosServiceProvider).obtenerEstadoCuentaPrepago(widget.clienteFinalId);
        if (mounted) setState(() => _cuentaPrepago = cuenta);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _registrar() async {
    if (_esCredito) {
      final actualizada = await showDialog<CuentaCorrienteDto>(
        context: context,
        builder: (_) => RegistrarAbonoDialog(clienteFinalId: widget.clienteFinalId),
      );
      if (actualizada == null) return;
      if (mounted) {
        setState(() => _cuentaCredito = actualizada);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Abono registrado.')));
      }
    } else {
      final actualizada = await showDialog<CuentaPrepagoDto>(
        context: context,
        builder: (_) => RegistrarRecargaPrepagoDialog(clienteFinalId: widget.clienteFinalId),
      );
      if (actualizada == null) return;
      if (mounted) {
        setState(() => _cuentaPrepago = actualizada);
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Recarga registrada.')));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()));
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
        if (_esCredito && _cuentaCredito != null)
          _tarjetaSaldo(context, saldo: _cuentaCredito!.saldoActual, fecha: _cuentaCredito!.fechaUltimoMovimiento, esCredito: true),
        if (!_esCredito && _cuentaPrepago != null)
          _tarjetaSaldo(context, saldo: _cuentaPrepago!.saldoDisponible, fecha: _cuentaPrepago!.fechaUltimoMovimiento, esCredito: false),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                onPressed: _registrar,
                icon: const Icon(Icons.payments_outlined),
                label: Text(_esCredito ? 'Registrar abono' : 'Registrar recarga'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: () => descargarEstadoCuenta(context, ref, widget.clienteFinalId),
                icon: const Icon(Icons.download_outlined),
                label: const Text('Descargar'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text('Movimientos', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (_esCredito)
          for (final m in _cuentaCredito?.movimientos ?? <MovimientoCuentaCorrienteDto>[]) _filaMovimientoCredito(context, m)
        else
          for (final m in _cuentaPrepago?.movimientos ?? <MovimientoCuentaPrepagoDto>[]) _filaMovimientoPrepago(context, m),
      ],
    );
  }

  Widget _tarjetaSaldo(BuildContext context, {required double saldo, required DateTime? fecha, required bool esCredito}) {
    // Crédito: saldo > 0 es una deuda (rojo). Prepago: saldo > 0 es a favor
    // del cliente (verde) — la lógica de color se invierte a propósito.
    final colorSaldo = esCredito
        ? (saldo > 0 ? Theme.of(context).colorScheme.error : Colors.green)
        : (saldo > 0 ? Colors.green : Theme.of(context).colorScheme.error);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(esCredito ? 'Saldo por pagar' : 'Saldo disponible', style: Theme.of(context).textTheme.bodySmall),
            Text(
              _formatoMoneda.format(saldo),
              style: Theme.of(context).textTheme.headlineMedium?.copyWith(color: colorSaldo),
            ),
            if (fecha != null)
              Text('Último movimiento: ${_formatoFecha.format(fecha)}', style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }

  Widget _filaMovimientoCredito(BuildContext context, MovimientoCuentaCorrienteDto m) {
    final esCargo = m.tipo == TipoMovimientoCuentaCorriente.cargo;
    final color = esCargo ? Theme.of(context).colorScheme.error : Colors.green;
    return _filaMovimiento(context, concepto: m.concepto, fecha: m.fecha, monto: m.monto, saldoResultante: m.saldoResultante, positivo: !esCargo, color: color);
  }

  Widget _filaMovimientoPrepago(BuildContext context, MovimientoCuentaPrepagoDto m) {
    final esConsumo = m.tipo == TipoMovimientoCuentaPrepago.consumo;
    final color = esConsumo ? Theme.of(context).colorScheme.error : Colors.green;
    return _filaMovimiento(context, concepto: m.concepto, fecha: m.fecha, monto: m.monto, saldoResultante: m.saldoResultante, positivo: !esConsumo, color: color);
  }

  Widget _filaMovimiento(
    BuildContext context, {
    required String concepto,
    required DateTime fecha,
    required double monto,
    required double saldoResultante,
    required bool positivo,
    required Color color,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: Icon(positivo ? Icons.arrow_downward : Icons.arrow_upward, color: color),
        title: Text(concepto),
        subtitle: Text(_formatoFecha.format(fecha)),
        trailing: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Text('${positivo ? '+' : '-'}${_formatoMoneda.format(monto)}', style: TextStyle(color: color, fontWeight: FontWeight.bold)),
            Text('Saldo: ${_formatoMoneda.format(saldoResultante)}', style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// Pago inmediato: solo la tarjeta guardada de Openpay — sin saldo ni
/// estado de cuenta (cada guía se cobra y se liquida en el momento).
class _TarjetasTab extends ConsumerStatefulWidget {
  const _TarjetasTab();

  @override
  ConsumerState<_TarjetasTab> createState() => _TarjetasTabState();
}

class _TarjetasTabState extends ConsumerState<_TarjetasTab> {
  ClienteFinalDto? _cliente;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        _SelectorVendedorCliente(
          esquema: TipoPagoCliente.pagoInmediato,
          onClienteSeleccionado: (c) => setState(() => _cliente = c),
        ),
        if (_cliente != null) ...[
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        _cliente!.tieneTarjetaGuardada ? Icons.credit_card : Icons.credit_card_off_outlined,
                        color: _cliente!.tieneTarjetaGuardada ? Colors.green : Colors.grey,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _cliente!.tieneTarjetaGuardada
                              ? '${_cliente!.tarjetaMarca ?? 'Tarjeta'} terminación ${_cliente!.tarjetaUltimosDigitos ?? '----'}'
                              : 'Sin tarjeta guardada',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => GestionarMetodoPagoPage(cliente: _cliente!)),
                      );
                      // Al volver, se vuelve a consultar el cliente (en vez
                      // de confiar en un valor de regreso de
                      // GestionarMetodoPagoPage) para reflejar la tarjeta
                      // tal como quedó guardada en el backend.
                      if (!mounted) return;
                      try {
                        final actualizado = await ref.read(clientesServiceProvider).obtenerPorId(_cliente!.id);
                        if (mounted) setState(() => _cliente = actualizado);
                      } on ApiException {
                        // Si falla el refresco, se deja el estado anterior
                        // en pantalla — no es crítico, el usuario puede
                        // volver a elegir el cliente para verlo actualizado.
                      }
                    },
                    icon: const Icon(Icons.credit_card_outlined),
                    label: const Text('Gestionar tarjeta'),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

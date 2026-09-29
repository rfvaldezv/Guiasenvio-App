import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/comision.dart';
import '../../models/proveedor.dart';
import '../../models/usuario.dart';
import '../../services/comisiones_service.dart';
import '../../services/proveedores_service.dart';
import '../../services/usuarios_service.dart';
import 'nueva_regla_comision_dialog.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Pantalla exclusiva de Administrador: reglas de comisión por vendedor,
/// autorizar/marcar pagada cada comisión generada por guía, y un resumen
/// por periodo (ComisionesController).
class ComisionesPage extends ConsumerStatefulWidget {
  const ComisionesPage({super.key});

  @override
  ConsumerState<ComisionesPage> createState() => _ComisionesPageState();
}

class _ComisionesPageState extends ConsumerState<ComisionesPage> with SingleTickerProviderStateMixin {
  late final _tabController = TabController(length: 2, vsync: this);

  bool _cargandoVendedores = true;
  String? _mensajeError;
  List<UsuarioDto> _vendedores = [];
  String? _vendedorId;
  List<ProveedorDto> _proveedores = [];

  DateTime _periodoInicio = DateTime.now().subtract(const Duration(days: 15));
  DateTime _periodoFin = DateTime.now();

  bool _cargandoResumen = false;
  ResumenComisionesPeriodoDto? _resumen;

  bool _cargandoComisiones = false;
  List<ComisionDto> _comisiones = [];

  bool _cargandoReglas = false;
  List<ReglaComisionDto> _reglas = [];

  final Set<String> _procesando = {};

  @override
  void initState() {
    super.initState();
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) setState(() {});
    });
    _cargarVendedores();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _cargarVendedores() async {
    setState(() {
      _cargandoVendedores = true;
      _mensajeError = null;
    });
    try {
      final resultados = await Future.wait([
        ref.read(usuariosServiceProvider).listarVendedores(),
        ref.read(proveedoresServiceProvider).listar(),
      ]);
      final vendedores = resultados[0] as List<UsuarioDto>;
      final proveedores = resultados[1] as List<ProveedorDto>;
      if (mounted) {
        setState(() {
          _vendedores = vendedores;
          _proveedores = proveedores;
          _vendedorId ??= vendedores.isEmpty ? null : vendedores.first.id;
        });
      }
      if (_vendedorId != null) await _cargarTodo();
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoVendedores = false);
    }
  }

  Future<void> _cargarTodo() async {
    await Future.wait([_cargarResumen(), _cargarComisiones(), _cargarReglas()]);
  }

  Future<void> _cargarResumen() async {
    final vendedorId = _vendedorId;
    if (vendedorId == null) return;
    setState(() => _cargandoResumen = true);
    try {
      final resumen = await ref.read(comisionesServiceProvider).resumen(vendedorId, _periodoInicio, _periodoFin);
      if (mounted) setState(() => _resumen = resumen);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoResumen = false);
    }
  }

  Future<void> _cargarComisiones() async {
    final vendedorId = _vendedorId;
    if (vendedorId == null) return;
    setState(() => _cargandoComisiones = true);
    try {
      final comisiones = await ref.read(comisionesServiceProvider).listarPorVendedor(
            vendedorId,
            periodoInicio: _periodoInicio,
            periodoFin: _periodoFin,
          );
      if (mounted) setState(() => _comisiones = comisiones);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoComisiones = false);
    }
  }

  Future<void> _cargarReglas() async {
    final vendedorId = _vendedorId;
    if (vendedorId == null) return;
    setState(() => _cargandoReglas = true);
    try {
      final reglas = await ref.read(comisionesServiceProvider).listarReglasPorVendedor(vendedorId);
      if (mounted) setState(() => _reglas = reglas);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoReglas = false);
    }
  }

  Future<void> _elegirPeriodo({required bool esInicio}) async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: esInicio ? _periodoInicio : _periodoFin,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 2)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (elegida == null) return;
    setState(() {
      if (esInicio) {
        _periodoInicio = elegida;
      } else {
        _periodoFin = elegida;
      }
    });
    await Future.wait([_cargarResumen(), _cargarComisiones()]);
  }

  Future<void> _autorizar(ComisionDto comision) async {
    setState(() => _procesando.add(comision.id));
    try {
      await ref.read(comisionesServiceProvider).autorizar(comision.id);
      await Future.wait([_cargarComisiones(), _cargarResumen()]);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(comision.id));
    }
  }

  Future<void> _marcarPagada(ComisionDto comision) async {
    setState(() => _procesando.add(comision.id));
    try {
      await ref.read(comisionesServiceProvider).marcarPagada(comision.id);
      await Future.wait([_cargarComisiones(), _cargarResumen()]);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(comision.id));
    }
  }

  Future<void> _nuevaRegla() async {
    final vendedorId = _vendedorId;
    if (vendedorId == null) return;
    final nueva = await showDialog<ReglaComisionDto>(
      context: context,
      builder: (_) => NuevaReglaComisionDialog(vendedorId: vendedorId, proveedores: _proveedores),
    );
    if (nueva == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Regla registrada.')));
    }
    _cargarReglas();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
                if (_cargandoVendedores)
                  const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
                else if (_vendedores.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 16),
                    child: Center(child: Text('Todavía no hay vendedores registrados.')),
                  )
                else ...[
                  DropdownButtonFormField<String>(
                    initialValue: _vendedorId,
                    decoration: const InputDecoration(labelText: 'Vendedor'),
                    items: _vendedores.map((v) => DropdownMenuItem(value: v.id, child: Text(v.nombre))).toList(),
                    onChanged: (valor) {
                      setState(() => _vendedorId = valor);
                      _cargarTodo();
                    },
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Del'),
                          subtitle: Text(_formatoFecha.format(_periodoInicio)),
                          trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                          onTap: () => _elegirPeriodo(esInicio: true),
                        ),
                      ),
                      Expanded(
                        child: ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Al'),
                          subtitle: Text(_formatoFecha.format(_periodoFin)),
                          trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                          onTap: () => _elegirPeriodo(esInicio: false),
                        ),
                      ),
                    ],
                  ),
                  if (_cargandoResumen)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 12),
                      child: LinearProgressIndicator(),
                    )
                  else if (_resumen != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          _estadisticaChip('Guías', '${_resumen!.totalGuias}'),
                          _estadisticaChip('Pendiente', _formatoMoneda.format(_resumen!.montoPendiente)),
                          _estadisticaChip('Autorizado', _formatoMoneda.format(_resumen!.montoAutorizado)),
                          _estadisticaChip('Pagado', _formatoMoneda.format(_resumen!.montoPagado)),
                        ],
                      ),
                    ),
                  TabBar(
                    controller: _tabController,
                    tabs: const [Tab(text: 'Comisiones'), Tab(text: 'Reglas')],
                  ),
                ],
              ],
            ),
          ),
          if (_vendedores.isNotEmpty)
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [_tabComisiones(context), _tabReglas(context)],
              ),
            ),
        ],
      ),
      floatingActionButton: (_vendedorId == null || _tabController.index != 1)
          ? null
          : FloatingActionButton.extended(
              onPressed: _nuevaRegla,
              icon: const Icon(Icons.add),
              label: const Text('Nueva regla'),
            ),
    );
  }

  Widget _estadisticaChip(String etiqueta, String valor) => Chip(
        label: Text('$etiqueta: $valor'),
        visualDensity: VisualDensity.compact,
      );

  Widget _tabComisiones(BuildContext context) {
    if (_cargandoComisiones) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_comisiones.isEmpty) {
      return const Center(child: Text('No hay comisiones en este periodo.'));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [for (final comision in _comisiones) _tarjetaComision(context, comision)],
    );
  }

  Widget _tarjetaComision(BuildContext context, ComisionDto comision) {
    final procesando = _procesando.contains(comision.id);
    final colorEstado = switch (comision.estado) {
      EstadoComision.pendiente => Colors.orange,
      EstadoComision.autorizada => Colors.blue,
      EstadoComision.pagada => Colors.green,
    };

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
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_formatoMoneda.format(comision.monto), style: Theme.of(context).textTheme.titleMedium),
                      Text(
                        '${_formatoFecha.format(comision.periodoInicio)} – ${_formatoFecha.format(comision.periodoFin)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (comision.origen != OrigenComision.ventaPropia)
                        Text(comision.origen.etiqueta, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Chip(
                  label: Text(comision.estado.etiqueta),
                  backgroundColor: colorEstado.withValues(alpha: 0.15),
                  labelStyle: TextStyle(color: colorEstado),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            if (comision.estado != EstadoComision.pendiente) ...[
              const SizedBox(height: 4),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (comision.fechaAutorizacion != null)
                    Text(
                      'Autorizada: ${_formatoFecha.format(comision.fechaAutorizacion!)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  if (comision.fechaPago != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      'Pagada: ${_formatoFecha.format(comision.fechaPago!)}',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                ],
              ),
            ],
            if (comision.estado != EstadoComision.pagada) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (comision.estado == EstadoComision.pendiente)
                    FilledButton.tonalIcon(
                      onPressed: procesando ? null : () => _autorizar(comision),
                      icon: procesando
                          ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.check, size: 18),
                      label: const Text('Autorizar'),
                    ),
                  if (comision.estado == EstadoComision.autorizada)
                    FilledButton.tonalIcon(
                      onPressed: procesando ? null : () => _marcarPagada(comision),
                      icon: procesando
                          ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Icon(Icons.paid_outlined, size: 18),
                      label: const Text('Marcar pagada'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _tabReglas(BuildContext context) {
    if (_cargandoReglas) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_reglas.isEmpty) {
      return const Center(child: Text('Este vendedor todavía no tiene reglas de comisión.'));
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [for (final regla in _reglas) _tarjetaRegla(context, regla)],
    );
  }

  Widget _tarjetaRegla(BuildContext context, ReglaComisionDto regla) {
    final proveedor = regla.proveedorId == null
        ? 'Cualquier proveedor'
        : _proveedores.firstWhere(
            (p) => p.id == regla.proveedorId,
            orElse: () => const ProveedorDto(
              id: '',
              nombre: 'Proveedor',
              codigo: '',
              tipoIntegracion: TipoIntegracionProveedor.apiDirecta,
              activo: true,
              cuentas: [],
            ),
          ).nombre;
    final valorTexto = regla.tipo == TipoComision.porcentaje ? '${regla.valor}%' : _formatoMoneda.format(regla.valor);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${regla.pesoDesdeKg} – ${regla.pesoHastaKg} kg · $valorTexto',
                      style: Theme.of(context).textTheme.titleMedium),
                  Text('$proveedor · ${regla.periodoCorte.etiqueta}', style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
            Chip(
              label: Text(regla.activa ? 'Activa' : 'Inactiva'),
              backgroundColor: (regla.activa ? Colors.green : Theme.of(context).colorScheme.error).withValues(alpha: 0.15),
              labelStyle: TextStyle(color: regla.activa ? Colors.green : Theme.of(context).colorScheme.error),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ),
    );
  }
}

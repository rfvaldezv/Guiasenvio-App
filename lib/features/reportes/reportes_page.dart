import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/comision.dart';
import '../../models/guia.dart';
import '../../models/proveedor.dart';
import '../../models/tarifario.dart';
import '../../models/usuario.dart';
import '../../services/clientes_service.dart';
import '../../services/comisiones_service.dart';
import '../../services/facturas_service.dart';
import '../../services/guias_service.dart';
import '../../services/proveedores_service.dart';
import '../../services/tarifarios_service.dart';
import '../../services/usuarios_service.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');

Widget _estadisticaChip(String etiqueta, String valor) =>
    Chip(label: Text('$etiqueta: $valor'), visualDensity: VisualDensity.compact);

/// Pantalla exclusiva de Administrador: los reportes que el negocio necesita
/// además de las pantallas de captura/consulta puntual que ya existen —
/// cierre de comisiones de todos los vendedores, cartera de clientes,
/// detalle/rentabilidad de guías con filtros amplios, y una alerta de
/// tarifarios mal configurados (ver README, sección de Reportes).
class ReportesPage extends ConsumerStatefulWidget {
  const ReportesPage({super.key});

  @override
  ConsumerState<ReportesPage> createState() => _ReportesPageState();
}

class _ReportesPageState extends ConsumerState<ReportesPage> with SingleTickerProviderStateMixin {
  late final _tabController = TabController(length: 4, vsync: this);

  bool _cargandoCatalogos = true;
  String? _mensajeError;
  List<UsuarioDto> _vendedores = [];
  List<ProveedorDto> _proveedores = [];

  @override
  void initState() {
    super.initState();
    _cargarCatalogos();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _cargarCatalogos() async {
    setState(() {
      _cargandoCatalogos = true;
      _mensajeError = null;
    });
    try {
      final resultados = await Future.wait([
        ref.read(usuariosServiceProvider).listarVendedores(),
        ref.read(proveedoresServiceProvider).listar(),
      ]);
      if (mounted) {
        setState(() {
          _vendedores = resultados[0] as List<UsuarioDto>;
          _proveedores = resultados[1] as List<ProveedorDto>;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoCatalogos = false);
    }
  }

  /// Resuelve id→nombre a partir de la lista ya cargada; si no lo encuentra
  /// (dato borrado, o todavía cargando), regresa el id crudo en vez de tronar.
  String _nombreVendedor(String id) {
    for (final v in _vendedores) {
      if (v.id == id) return v.nombre;
    }
    return id;
  }

  String _nombreProveedor(String id) {
    for (final p in _proveedores) {
      if (p.id == id) return p.nombre;
    }
    return id;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Column(
        children: [
          if (_mensajeError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: ErrorBanner(mensaje: _mensajeError!),
            ),
          TabBar(
            controller: _tabController,
            isScrollable: true,
            tabs: const [
              Tab(text: 'Comisiones'),
              Tab(text: 'Cartera de clientes'),
              Tab(text: 'Guías'),
              Tab(text: 'Tarifarios en riesgo'),
            ],
          ),
          Expanded(
            child: _cargandoCatalogos
                ? const Center(child: CircularProgressIndicator())
                : TabBarView(
                    controller: _tabController,
                    children: [
                      _ComisionesConsolidadoTab(nombreVendedor: _nombreVendedor),
                      _CarteraClientesTab(vendedores: _vendedores, nombreVendedor: _nombreVendedor),
                      _GuiasReporteTab(
                        vendedores: _vendedores,
                        proveedores: _proveedores,
                        nombreVendedor: _nombreVendedor,
                        nombreProveedor: _nombreProveedor,
                      ),
                      _TarifariosRiesgoTab(nombreProveedor: _nombreProveedor),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// Cierre de periodo de comisiones: todos los vendedores a la vez (ver
/// ComisionesController.Consolidado) — a diferencia de la pantalla
/// "Comisiones" (vendedor por vendedor), aquí también se puede facturar la
/// comisión autorizada de cada vendedor sin salir del reporte.
class _ComisionesConsolidadoTab extends ConsumerStatefulWidget {
  const _ComisionesConsolidadoTab({required this.nombreVendedor});

  final String Function(String id) nombreVendedor;

  @override
  ConsumerState<_ComisionesConsolidadoTab> createState() => _ComisionesConsolidadoTabState();
}

class _ComisionesConsolidadoTabState extends ConsumerState<_ComisionesConsolidadoTab> {
  DateTime _periodoInicio = DateTime.now().subtract(const Duration(days: 15));
  DateTime _periodoFin = DateTime.now();
  bool _cargando = true;
  String? _mensajeError;
  ResumenComisionesConsolidadoDto? _resumen;
  final Set<String> _facturando = {};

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
      final resumen = await ref.read(comisionesServiceProvider).consolidado(_periodoInicio, _periodoFin);
      if (mounted) setState(() => _resumen = resumen);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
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
    _cargar();
  }

  Future<void> _facturar(String vendedorId) async {
    setState(() => _facturando.add(vendedorId));
    try {
      await ref.read(facturasServiceProvider).generarComisionVendedor(vendedorId, _periodoInicio, _periodoFin);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(const SnackBar(content: Text('Factura de comisión generada.')));
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _facturando.remove(vendedorId));
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_mensajeError != null) ...[ErrorBanner(mensaje: _mensajeError!), const SizedBox(height: 12)],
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
          if (_cargando)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_resumen == null || _resumen!.porVendedor.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('No hay comisiones generadas en este periodo.')),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _estadisticaChip('Guías', '${_resumen!.totalGuias}'),
                _estadisticaChip('Pendiente', _formatoMoneda.format(_resumen!.totalPendiente)),
                _estadisticaChip('Autorizado', _formatoMoneda.format(_resumen!.totalAutorizado)),
                _estadisticaChip('Pagado', _formatoMoneda.format(_resumen!.totalPagado)),
              ],
            ),
            const SizedBox(height: 12),
            for (final v in _resumen!.porVendedor) _tarjetaVendedor(context, v),
          ],
        ],
      ),
    );
  }

  Widget _tarjetaVendedor(BuildContext context, ComisionVendedorResumenDto v) {
    final facturando = _facturando.contains(v.vendedorId);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(widget.nombreVendedor(v.vendedorId), style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _estadisticaChip('Guías', '${v.totalGuias}'),
                _estadisticaChip('Pendiente', _formatoMoneda.format(v.montoPendiente)),
                _estadisticaChip('Autorizado', _formatoMoneda.format(v.montoAutorizado)),
                _estadisticaChip('Pagado', _formatoMoneda.format(v.montoPagado)),
              ],
            ),
            if (v.montoAutorizado > 0) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.tonalIcon(
                  onPressed: facturando ? null : () => _facturar(v.vendedorId),
                  icon: facturando
                      ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.receipt_long_outlined, size: 18),
                  label: const Text('Facturar comisiones autorizadas'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Cartera de clientes: saldo de cuenta corriente vs. límite de crédito, de
/// cualquier vendedor o de todos — para detectar quién se está acercando a
/// su tope antes de que truene un cargo (ver ClientesController.Cartera).
class _CarteraClientesTab extends ConsumerStatefulWidget {
  const _CarteraClientesTab({required this.vendedores, required this.nombreVendedor});

  final List<UsuarioDto> vendedores;
  final String Function(String id) nombreVendedor;

  @override
  ConsumerState<_CarteraClientesTab> createState() => _CarteraClientesTabState();
}

class _CarteraClientesTabState extends ConsumerState<_CarteraClientesTab> {
  String? _vendedorId;
  bool _cargando = true;
  String? _mensajeError;
  List<ClienteCarteraDto> _clientes = [];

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
      final clientes = await ref.read(clientesServiceProvider).cartera(vendedorId: _vendedorId);
      if (mounted) setState(() => _clientes = clientes);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_mensajeError != null) ...[ErrorBanner(mensaje: _mensajeError!), const SizedBox(height: 12)],
          DropdownButtonFormField<String?>(
            initialValue: _vendedorId,
            decoration: const InputDecoration(labelText: 'Vendedor'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Todos los vendedores')),
              for (final v in widget.vendedores) DropdownMenuItem<String?>(value: v.id, child: Text(v.nombre)),
            ],
            onChanged: (valor) {
              setState(() => _vendedorId = valor);
              _cargar();
            },
          ),
          const SizedBox(height: 12),
          if (_cargando)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_clientes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('No hay clientes que mostrar.')),
            )
          else
            for (final c in _clientes) _tarjetaCliente(context, c),
        ],
      ),
    );
  }

  Widget _tarjetaCliente(BuildContext context, ClienteCarteraDto c) {
    final utilizado = c.porcentajeUtilizado;
    final limite = c.limiteCredito;
    final colorRiesgo = utilizado == null
        ? Colors.grey
        : utilizado >= 90
            ? Colors.red
            : utilizado >= 70
                ? Colors.orange
                : Colors.green;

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
                      Text(c.razonSocial, style: Theme.of(context).textTheme.titleMedium),
                      Text(widget.nombreVendedor(c.vendedorId), style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Chip(label: Text(c.tipoPago.etiqueta), visualDensity: VisualDensity.compact),
              ],
            ),
            const SizedBox(height: 8),
            if (c.tipoPago == TipoPagoCliente.credito) ...[
              Text(
                'Saldo: ${_formatoMoneda.format(c.saldoActual)}'
                '${limite != null ? ' de ${_formatoMoneda.format(limite)} de límite' : ' (sin límite capturado)'}',
              ),
              if (utilizado != null) ...[
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: (utilizado / 100).clamp(0, 1).toDouble(),
                    minHeight: 8,
                    color: colorRiesgo,
                    backgroundColor: colorRiesgo.withOpacity(0.15),
                  ),
                ),
                const SizedBox(height: 4),
                Text('$utilizado% utilizado', style: TextStyle(color: colorRiesgo, fontWeight: FontWeight.bold)),
              ],
            ] else
              Text('Saldo: ${_formatoMoneda.format(c.saldoActual)} (pago inmediato)'),
          ],
        ),
      ),
    );
  }
}

/// Detalle/rentabilidad de guías con filtros amplios (periodo, cliente,
/// paquetería, vendedor, folio/ruta, estado) y totales de costo/venta/margen
/// — reutiliza el mismo endpoint de búsqueda cross-vendedor del panel de
/// Soporte (ver GuiasController.Buscar).
class _GuiasReporteTab extends ConsumerStatefulWidget {
  const _GuiasReporteTab({
    required this.vendedores,
    required this.proveedores,
    required this.nombreVendedor,
    required this.nombreProveedor,
  });

  final List<UsuarioDto> vendedores;
  final List<ProveedorDto> proveedores;
  final String Function(String id) nombreVendedor;
  final String Function(String id) nombreProveedor;

  @override
  ConsumerState<_GuiasReporteTab> createState() => _GuiasReporteTabState();
}

class _GuiasReporteTabState extends ConsumerState<_GuiasReporteTab> {
  final _textoController = TextEditingController();
  DateTime _desde = DateTime.now().subtract(const Duration(days: 30));
  DateTime _hasta = DateTime.now();
  String? _vendedorId;
  String? _proveedorId;
  String? _clienteFinalId;
  EstadoGuia? _estado;

  bool _buscando = false;
  bool _yaBusco = false;
  String? _mensajeError;
  List<GuiaDto> _resultados = [];

  List<ClienteCarteraDto> _clientes = [];
  bool _cargandoClientes = true;

  @override
  void initState() {
    super.initState();
    _cargarClientes();
    _buscar();
  }

  @override
  void dispose() {
    _textoController.dispose();
    super.dispose();
  }

  Future<void> _cargarClientes() async {
    try {
      // Reutiliza el mismo endpoint de cartera solo para resolver
      // id→razón social de TODOS los clientes (cross-vendedor) — evita
      // duplicar un endpoint nuevo solo para este dropdown.
      final clientes = await ref.read(clientesServiceProvider).cartera();
      if (mounted) setState(() => _clientes = clientes);
    } on ApiException {
      // Si falla, el filtro de cliente queda vacío; el resto del reporte sigue funcionando.
    } finally {
      if (mounted) setState(() => _cargandoClientes = false);
    }
  }

  Future<void> _elegirFecha({required bool esDesde}) async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: esDesde ? _desde : _hasta,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 3)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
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

  Future<void> _buscar() async {
    setState(() {
      _buscando = true;
      _mensajeError = null;
      _yaBusco = true;
    });
    try {
      final resultados = await ref.read(guiasServiceProvider).buscar(
            texto: _textoController.text.trim(),
            vendedorId: _vendedorId,
            estado: _estado,
            desde: _desde,
            hasta: _hasta,
            clienteFinalId: _clienteFinalId,
            proveedorId: _proveedorId,
          );
      if (mounted) setState(() => _resultados = resultados);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final totalCosto = _resultados.fold<double>(0, (acc, g) => acc + g.costo);
    final totalVenta = _resultados.fold<double>(0, (acc, g) => acc + g.precioVenta);
    final totalMargen = _resultados.fold<double>(0, (acc, g) => acc + g.margen);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [
        if (_mensajeError != null) ...[ErrorBanner(mensaje: _mensajeError!), const SizedBox(height: 12)],
        TextFormField(
          controller: _textoController,
          decoration: const InputDecoration(labelText: 'Folio / origen / destino (opcional)'),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Desde'),
                subtitle: Text(_formatoFecha.format(_desde)),
                trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                onTap: () => _elegirFecha(esDesde: true),
              ),
            ),
            Expanded(
              child: ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Hasta'),
                subtitle: Text(_formatoFecha.format(_hasta)),
                trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                onTap: () => _elegirFecha(esDesde: false),
              ),
            ),
          ],
        ),
        DropdownButtonFormField<String?>(
          initialValue: _vendedorId,
          decoration: const InputDecoration(labelText: 'Vendedor (opcional)'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Todos')),
            for (final v in widget.vendedores) DropdownMenuItem<String?>(value: v.id, child: Text(v.nombre)),
          ],
          onChanged: (valor) => setState(() => _vendedorId = valor),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: _proveedorId,
          decoration: const InputDecoration(labelText: 'Paquetería (opcional)'),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Todas')),
            for (final p in widget.proveedores) DropdownMenuItem<String?>(value: p.id, child: Text(p.nombre)),
          ],
          onChanged: (valor) => setState(() => _proveedorId = valor),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String?>(
          initialValue: _clienteFinalId,
          decoration: InputDecoration(
            labelText: 'Cliente (opcional)',
            helperText: _cargandoClientes ? 'Cargando clientes…' : null,
          ),
          items: [
            const DropdownMenuItem<String?>(value: null, child: Text('Todos')),
            for (final c in _clientes) DropdownMenuItem<String?>(value: c.clienteFinalId, child: Text(c.razonSocial)),
          ],
          onChanged: _cargandoClientes ? null : (valor) => setState(() => _clienteFinalId = valor),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<EstadoGuia?>(
          initialValue: _estado,
          decoration: const InputDecoration(labelText: 'Estado (opcional)'),
          items: [
            const DropdownMenuItem<EstadoGuia?>(value: null, child: Text('Cualquiera')),
            for (final e in EstadoGuia.values) DropdownMenuItem<EstadoGuia?>(value: e, child: Text(e.etiqueta)),
          ],
          onChanged: (valor) => setState(() => _estado = valor),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _buscando ? null : _buscar,
          icon: _buscando
              ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.search),
          label: const Text('Buscar'),
        ),
        const SizedBox(height: 16),
        if (_yaBusco && !_buscando) ...[
          if (_resultados.isEmpty)
            const Center(child: Text('No se encontraron guías con esos filtros.'))
          else ...[
            if (_resultados.length >= 500)
              const Padding(
                padding: EdgeInsets.only(bottom: 12),
                child: Text(
                  'Se alcanzó el máximo de 500 resultados: los totales de abajo pueden no reflejar '
                  'el periodo completo. Usa filtros más específicos.',
                  style: TextStyle(fontStyle: FontStyle.italic),
                ),
              ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _estadisticaChip('Guías', '${_resultados.length}'),
                _estadisticaChip('Costo', _formatoMoneda.format(totalCosto)),
                _estadisticaChip('Venta', _formatoMoneda.format(totalVenta)),
                _estadisticaChip('Margen', _formatoMoneda.format(totalMargen)),
              ],
            ),
            const SizedBox(height: 12),
            for (final g in _resultados) _tarjetaGuia(context, g),
          ],
        ],
      ],
    );
  }

  Widget _tarjetaGuia(BuildContext context, GuiaDto g) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(g.numeroGuia ?? '(sin número)', style: Theme.of(context).textTheme.titleSmall),
                ),
                Chip(label: Text(g.estado.etiqueta), visualDensity: VisualDensity.compact),
              ],
            ),
            Text(
              '${g.origen} → ${g.destino} · ${widget.nombreProveedor(g.proveedorId)} · ${widget.nombreVendedor(g.vendedorId)}',
            ),
            Text(
              'Costo ${_formatoMoneda.format(g.costo)} · Venta ${_formatoMoneda.format(g.precioVenta)} · '
              'Margen ${_formatoMoneda.format(g.margen)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            Text(_formatoFecha.format(g.fechaGeneracion), style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

/// Alerta: tarifarios activos sin rangos ni porcentaje de margen — el hueco
/// exacto que causaba el bug de "precio proveedor en vez de precio cliente"
/// (ver TarifariosController.SinPrecioConfigurado y el README).
class _TarifariosRiesgoTab extends ConsumerStatefulWidget {
  const _TarifariosRiesgoTab({required this.nombreProveedor});

  final String Function(String id) nombreProveedor;

  @override
  ConsumerState<_TarifariosRiesgoTab> createState() => _TarifariosRiesgoTabState();
}

class _TarifariosRiesgoTabState extends ConsumerState<_TarifariosRiesgoTab> {
  bool _cargando = true;
  String? _mensajeError;
  List<TarifarioDto> _tarifarios = [];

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
      final tarifarios = await ref.read(tarifariosServiceProvider).sinPrecioConfigurado();
      if (mounted) setState(() => _tarifarios = tarifarios);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_mensajeError != null) ...[ErrorBanner(mensaje: _mensajeError!), const SizedBox(height: 12)],
          if (_cargando)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 24),
              child: Center(child: CircularProgressIndicator()),
            )
          else if (_tarifarios.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text('Ningún tarifario activo está sin margen ni rangos configurados.'),
              ),
            )
          else ...[
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Estos tarifarios están activos pero no tienen ni rangos de peso capturados ni un '
                'porcentaje de margen: en cuanto alguien cotice con ellos, el precio al cliente cae '
                'directo al costo del proveedor. Entra a "Tarifarios" y asígnales una lista de precios '
                'o un porcentaje de margen.',
              ),
            ),
            for (final t in _tarifarios) _tarjetaTarifario(context, t),
          ],
        ],
      ),
    );
  }

  Widget _tarjetaTarifario(BuildContext context, TarifarioDto t) {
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
                  Text(t.nombre, style: Theme.of(context).textTheme.titleMedium),
                  Text(
                    '${widget.nombreProveedor(t.proveedorId)} · ${t.etiquetaTipo}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const Icon(Icons.warning_amber_outlined, color: Colors.orange),
          ],
        ),
      ),
    );
  }
}

import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/costeo.dart';
import '../../models/proveedor.dart';
import '../../services/costeo_service.dart';
import '../../services/proveedores_service.dart';

final _moneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _fecha = DateFormat('d MMM y', 'es_MX');

String _kg(double v) => NumberFormat('#,##0.##', 'es_MX').format(v);

/// Lee un CSV elegido por el usuario como texto (UTF-8, tolerando acentos
/// guardados en otra codificación por Excel). Null si canceló.
Future<(String nombre, String contenido)?> _elegirCsv() async {
  final r = await FilePicker.platform.pickFiles(withData: true, type: FileType.custom, allowedExtensions: ['csv', 'txt']);
  final archivo = r?.files.single;
  if (archivo?.bytes == null) return null;
  final bytes = archivo!.bytes!;
  String texto;
  try {
    texto = utf8.decode(bytes);
  } on FormatException {
    texto = latin1.decode(bytes);
  }
  return (archivo.name, texto);
}

/// Pantalla de Administrador: matrices de costos por cuenta (versionadas),
/// tabla de zonas y recargos por CP de cada paquetería, y simulador de
/// costo — ver Cuenta.ModoCosteo / CosteoMatrizService en el backend. El
/// modo de costeo de cada cuenta se cambia desde Proveedores.
class CosteoPage extends ConsumerStatefulWidget {
  const CosteoPage({super.key, this.cuentaIdInicial});

  final String? cuentaIdInicial;

  @override
  ConsumerState<CosteoPage> createState() => _CosteoPageState();
}

class _CosteoPageState extends ConsumerState<CosteoPage> {
  List<ProveedorDto> _proveedores = const [];
  String? _cuentaId;
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargarProveedores();
  }

  Future<void> _cargarProveedores() async {
    try {
      final proveedores = await ref.read(proveedoresServiceProvider).listar(soloActivos: false);
      if (!mounted) return;
      setState(() {
        _proveedores = proveedores;
        final todas = proveedores.expand((p) => p.cuentas).toList();
        _cuentaId = todas.any((c) => c.id == widget.cuentaIdInicial)
            ? widget.cuentaIdInicial
            : (todas.isEmpty ? null : todas.first.id);
        _cargando = false;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.mensaje;
          _cargando = false;
        });
      }
    }
  }

  (ProveedorDto, CuentaDto)? get _seleccion {
    for (final p in _proveedores) {
      for (final c in p.cuentas) {
        if (c.id == _cuentaId) return (p, c);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    if (_error != null) {
      return Scaffold(body: Padding(padding: const EdgeInsets.all(16), child: ErrorBanner(mensaje: _error!)));
    }
    final seleccion = _seleccion;

    return Scaffold(body: DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: DropdownButtonFormField<String>(
              initialValue: _cuentaId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Cuenta'),
              items: [
                for (final p in _proveedores)
                  for (final c in p.cuentas)
                    DropdownMenuItem(value: c.id, child: Text('${p.nombre} — ${c.alias} (${c.modoCosteo.etiqueta})')),
              ],
              onChanged: (v) => setState(() => _cuentaId = v),
            ),
          ),
          const TabBar(tabs: [Tab(text: 'Matrices'), Tab(text: 'Zonas y recargos'), Tab(text: 'Simulador')]),
          Expanded(
            child: seleccion == null
                ? const Center(child: Text('No hay cuentas registradas.'))
                : TabBarView(
                    children: [
                      _MatricesTab(key: ValueKey('m-${seleccion.$2.id}'), proveedor: seleccion.$1, cuenta: seleccion.$2),
                      const _ZonasRecargosTab(),
                      _SimuladorTab(key: ValueKey('s-${seleccion.$2.id}'), cuenta: seleccion.$2),
                    ],
                  ),
          ),
        ],
      ),
    ));
  }
}

// ---------------------------------------------------------------------------
// Matrices (versiones) de la cuenta
// ---------------------------------------------------------------------------

class _MatricesTab extends ConsumerStatefulWidget {
  const _MatricesTab({super.key, required this.proveedor, required this.cuenta});

  final ProveedorDto proveedor;
  final CuentaDto cuenta;

  @override
  ConsumerState<_MatricesTab> createState() => _MatricesTabState();
}

class _MatricesTabState extends ConsumerState<_MatricesTab> {
  List<MatrizCostoDto> _matrices = const [];
  bool _cargando = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final m = await ref.read(costeoServiceProvider).listarMatrices(widget.cuenta.id);
      if (mounted) setState(() => _matrices = m);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _importar() async {
    final creada = await showDialog<MatrizCostoDto>(
      context: context,
      builder: (_) => _ImportarMatrizDialog(proveedor: widget.proveedor, cuenta: widget.cuenta),
    );
    if (creada == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('Matriz "${creada.nombre}" importada (${creada.totalRenglones} renglones, '
            '${creada.usaZonas ? 'con zonas' : 'sin zonas'}).'),
      ));
    }
    _cargar();
  }

  Future<void> _cambiarEstado(MatrizCostoDto m) async {
    try {
      await ref.read(costeoServiceProvider).cambiarEstadoMatriz(m.id, activa: !m.activa);
      _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    }
  }

  Future<void> _verDetalle(MatrizCostoDto m) async {
    await showDialog<void>(context: context, builder: (_) => _DetalleMatrizDialog(matrizId: m.id));
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text('Modo de costeo: ${widget.cuenta.modoCosteo.etiqueta}'),
            subtitle: Text('${widget.cuenta.modoCosteo.descripcion}\nSe cambia desde Proveedores.'),
            isThreeLine: true,
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _importar,
            icon: const Icon(Icons.upload_file),
            label: const Text('Importar matriz (CSV)'),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Formato: kg,zona_1,zona_2,… — un renglón por kilo (el kg es el límite superior del renglón). '
          'Cada importación crea una versión nueva; las anteriores quedan como historial.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 12),
        if (_error != null) ErrorBanner(mensaje: _error!),
        if (_cargando)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))
        else if (_matrices.isEmpty)
          const Padding(padding: EdgeInsets.all(24), child: Center(child: Text('Esta cuenta no tiene matrices.')))
        else
          for (final m in _matrices)
            Card(
              child: ListTile(
                onTap: () => _verDetalle(m),
                title: Text(m.nombre),
                subtitle: Text(
                    '${m.paqueteria}${m.servicio != null ? ' · ${m.servicio}' : ''} · desde ${_fecha.format(m.vigenteDesde.toLocal())}\n'
                    '${m.totalRenglones} renglones · ${m.usaZonas ? 'con zonas' : 'sin zonas'}'
                    '${m.porcentajeCombustible > 0 ? ' · combustible ${_kg(m.porcentajeCombustible)}%' : ''}'
                    '${m.costoKgAdicional != null ? ' · kg adicional ${_moneda.format(m.costoKgAdicional)}' : ''}'
                    '${m.sobreprecioZonaExtendida != null ? ' · sobreprecio extendida ${_moneda.format(m.sobreprecioZonaExtendida!)}' : ''}',                ),
                isThreeLine: true,
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (m.esLaVigente)
                      const Chip(label: Text('Vigente'), visualDensity: VisualDensity.compact)
                    else if (!m.activa)
                      const Chip(label: Text('Inactiva'), visualDensity: VisualDensity.compact),
                    IconButton(
                      tooltip: m.activa ? 'Desactivar' : 'Reactivar',
                      icon: Icon(m.activa ? Icons.block_outlined : Icons.check_circle_outline),
                      onPressed: () => _cambiarEstado(m),
                    ),
                  ],
                ),
              ),
            ),
      ],
    );
  }
}

class _ImportarMatrizDialog extends ConsumerStatefulWidget {
  const _ImportarMatrizDialog({required this.proveedor, required this.cuenta});

  final ProveedorDto proveedor;
  final CuentaDto cuenta;

  @override
  ConsumerState<_ImportarMatrizDialog> createState() => _ImportarMatrizDialogState();
}

class _ImportarMatrizDialogState extends ConsumerState<_ImportarMatrizDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _nombre = TextEditingController(text: '${widget.cuenta.alias} ${DateFormat('yyyy-MM-dd').format(DateTime.now())}');
  final _paqueteria = TextEditingController();
  final _servicio = TextEditingController();
  final _tiempo = TextEditingController();
  final _combustible = TextEditingController(text: '0');
  final _kgAdicional = TextEditingController();
  final _sobreprecioExtendida = TextEditingController();
  bool? _usaZonas; // null = detectar
  DateTime _vigenteDesde = DateTime.now();
  String? _archivoNombre;
  String? _contenido;
  bool _guardando = false;
  String? _error;

  @override
  void dispose() {
for (final c in [_nombre, _paqueteria, _servicio, _tiempo, _combustible, _kgAdicional, _sobreprecioExtendida]) {
    c.dispose();
    }
    super.dispose();
  }

  Future<void> _elegir() async {
    final r = await _elegirCsv();
    if (r == null) return;
    setState(() {
      _archivoNombre = r.$1;
      _contenido = r.$2;
    });
  }

  Future<void> _fechaVigencia() async {
    final f = await showDatePicker(
      context: context,
      initialDate: _vigenteDesde,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (f != null) setState(() => _vigenteDesde = f);
  }

  String? _numero(String? v, {bool opcional = false, double max = 1e9}) {
    final t = (v ?? '').trim();
    if (t.isEmpty) return opcional ? null : 'Requerido.';
    final n = double.tryParse(t);
    if (n == null || n < 0 || n > max) return 'Número inválido.';
    return null;
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    if (_contenido == null) {
      setState(() => _error = 'Elige el archivo CSV de la matriz.');
      return;
    }
    setState(() {
      _guardando = true;
      _error = null;
    });
    try {
      final creada = await ref.read(costeoServiceProvider).importarMatriz(ImportarMatrizCostoRequest(
            cuentaId: widget.cuenta.id,
            nombre: _nombre.text.trim(),
            paqueteria: _paqueteria.text.trim(),
            servicio: _servicio.text.trim().isEmpty ? null : _servicio.text.trim(),
            tiempoEntrega: _tiempo.text.trim().isEmpty ? null : _tiempo.text.trim(),
            vigenteDesde: DateTime(_vigenteDesde.year, _vigenteDesde.month, _vigenteDesde.day),
            sobreprecioZonaExtendida: _sobreprecioExtendida.text.trim().isEmpty 
                ? null 
                : double.parse(_sobreprecioExtendida.text.trim()),
            porcentajeCombustible: double.parse(_combustible.text.trim()),
            costoKgAdicional: _kgAdicional.text.trim().isEmpty ? null : double.parse(_kgAdicional.text.trim()),
            usaZonas: _usaZonas,
            contenidoCsv: _contenido!,
          ));
      if (mounted) Navigator.of(context).pop(creada);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.mensaje;
          _guardando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Importar matriz — ${widget.proveedor.nombre} / ${widget.cuenta.alias}'),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ...[ErrorBanner(mensaje: _error!), const SizedBox(height: 8)],
                OutlinedButton.icon(
                  onPressed: _guardando ? null : _elegir,
                  icon: const Icon(Icons.attach_file),
                  label: Text(_archivoNombre ?? 'Elegir archivo CSV'),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _nombre,
                  decoration: const InputDecoration(labelText: 'Nombre de la versión'),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Requerido.' : null,
                ),
                TextFormField(
                  controller: _paqueteria,
                  decoration: const InputDecoration(
                    labelText: 'Paquetería real',
                    helperText: 'Ej. Estafeta — liga la tabla de zonas y los recargos de esa paquetería.',
                  ),
                  validator: (v) => (v ?? '').trim().isEmpty ? 'Requerido.' : null,
                ),
                TextFormField(controller: _servicio, decoration: const InputDecoration(labelText: 'Servicio (opcional)', hintText: 'Estándar')),
                TextFormField(controller: _tiempo, decoration: const InputDecoration(labelText: 'Tiempo de entrega (opcional)', hintText: '2-5 días hábiles')),
                const SizedBox(height: 8),
                Card(
                  margin: EdgeInsets.zero,
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
                      children: [
                        Icon(Icons.info_outline, color: Theme.of(context).colorScheme.primary),
                        const SizedBox(width: 8),
                        const Expanded(
                          child: Text(
                            'Todos los montos del CSV deben capturarse CON IVA incluido (16%).',
                            style: TextStyle(fontWeight: FontWeight.w500),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _sobreprecioExtendida,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Sobreprecio zona extendida (opcional, CON IVA)',
                    helperText: 'Monto fijo que se suma cuando el CP destino es zona extendida. Vacío = no aplica.',
                    prefixText: r'$ ',
                  ),
                  validator: (v) => _numero(v, opcional: true),
                ),
                TextFormField(
                  controller: _combustible,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Cargo por combustible', suffixText: '%'),
                  validator: (v) => _numero(v, max: 100),
                ),
                TextFormField(
                  controller: _kgAdicional,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Costo por kg adicional (opcional)',
                    helperText: 'Para pesos mayores al último renglón. Vacío = no se cotiza arriba de ese peso.',
                    prefixText: r'$ ',
                  ),
                  validator: (v) => _numero(v, opcional: true),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<bool?>(
                  initialValue: _usaZonas,
                  decoration: const InputDecoration(labelText: 'Zonas'),
                  items: const [
                    DropdownMenuItem(value: null, child: Text('Detectar (si todas las zonas cuestan igual, sin zonas)')),
                    DropdownMenuItem(value: true, child: Text('Usa zonas (requiere tabla de zonas)')),
                    DropdownMenuItem(value: false, child: Text('Sin zonas (solo columna zona_1)')),
                  ],
                  onChanged: (v) => setState(() => _usaZonas = v),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event),
                  title: Text('Vigente desde: ${_fecha.format(_vigenteDesde)}'),
                  onTap: _guardando ? null : _fechaVigencia,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(onPressed: _guardando ? null : () => Navigator.of(context).pop(), child: const Text('Cancelar')),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: _guardando
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Importar'),
        ),
      ],
    );
  }
}

class _DetalleMatrizDialog extends ConsumerWidget {
  const _DetalleMatrizDialog({required this.matrizId});

  final String matrizId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return AlertDialog(
      title: const Text('Detalle de la matriz'),
      content: SizedBox(
        width: 560,
        height: 480,
        child: FutureBuilder<MatrizCostoDto>(
          future: ref.read(costeoServiceProvider).obtenerMatriz(matrizId),
          builder: (context, snap) {
            if (snap.hasError) {
              final e = snap.error;
              return ErrorBanner(mensaje: e is ApiException ? e.mensaje : '$e');
            }
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());
            final m = snap.data!;
            final renglones = m.renglones ?? const <MatrizCostoRenglonDto>[];
            final zonas = renglones.map((r) => r.zona).toSet().toList()..sort((a, b) => (a ?? 0).compareTo(b ?? 0));
            final pesos = renglones.map((r) => r.pesoHastaKg).toSet().toList()..sort();
            double? costo(double kg, int? zona) {
              for (final r in renglones) {
                if (r.pesoHastaKg == kg && r.zona == zona) return r.costo;
              }
              return null;
            }

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('${m.nombre} · ${m.paqueteria} · precios con IVA incluido'),
                const SizedBox(height: 8),
                Expanded(
                  child: SingleChildScrollView(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                        headingRowHeight: 36,
                        dataRowMinHeight: 28,
                        dataRowMaxHeight: 32,
                        columns: [
                          const DataColumn(label: Text('kg')),
                          for (final z in zonas) DataColumn(label: Text(z == null ? 'Costo' : 'Zona $z'), numeric: true),
                        ],
                        rows: [
                          for (final kg in pesos)
                            DataRow(cells: [
                              DataCell(Text(_kg(kg))),
                              for (final z in zonas)
                                DataCell(Text(costo(kg, z) == null ? '—' : _moneda.format(costo(kg, z)))),
                            ]),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
      actions: [TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar'))],
    );
  }
}

// ---------------------------------------------------------------------------
// Zonas y recargos por paquetería
// ---------------------------------------------------------------------------

class _ZonasRecargosTab extends ConsumerStatefulWidget {
  const _ZonasRecargosTab();

  @override
  ConsumerState<_ZonasRecargosTab> createState() => _ZonasRecargosTabState();
}

class _ZonasRecargosTabState extends ConsumerState<_ZonasRecargosTab> {
  final _paqueteria = TextEditingController(text: 'Estafeta');
  List<String> _sugerencias = const [];
  ResumenZonasDto? _zonas;
  List<RecargoCodigoPostalDto> _recargos = const [];
  bool _cargando = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ref.read(costeoServiceProvider).listarPaqueterias().then((p) {
      if (mounted) setState(() => _sugerencias = p);
    }).catchError((_) {});
    _consultar();
  }

  @override
  void dispose() {
    _paqueteria.dispose();
    super.dispose();
  }

  Future<void> _consultar() async {
    final paq = _paqueteria.text.trim();
    if (paq.isEmpty) return;
    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final servicio = ref.read(costeoServiceProvider);
      final zonas = await servicio.resumenZonas(paq);
      final recargos = await servicio.listarRecargos(paq);
      if (mounted) {
        setState(() {
          _zonas = zonas;
          _recargos = recargos;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _importar({required bool zonas}) async {
    final paq = _paqueteria.text.trim();
    if (paq.isEmpty) return;
    final archivo = await _elegirCsv();
    if (archivo == null || !mounted) return;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(zonas ? 'Reemplazar tabla de zonas' : 'Reemplazar recargos'),
        content: Text('Se reemplaza COMPLETA la ${zonas ? 'tabla de zonas' : 'lista de recargos'} de $paq '
            'con el contenido de ${archivo.$1}. ¿Continuar?'),
        actions: [
          TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Reemplazar')),
        ],
      ),
    );
    if (confirmar != true) return;

    setState(() {
      _cargando = true;
      _error = null;
    });
    try {
      final servicio = ref.read(costeoServiceProvider);
      if (zonas) {
        await servicio.importarZonas(paq, archivo.$2);
      } else {
        await servicio.importarRecargos(paq, archivo.$2);
      }
      await _consultar();
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = e.mensaje;
          _cargando = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _paqueteria,
                decoration: const InputDecoration(labelText: 'Paquetería'),
                onSubmitted: (_) => _consultar(),
              ),
            ),
            if (_sugerencias.isNotEmpty)
              PopupMenuButton<String>(
                tooltip: 'Paqueterías registradas',
                icon: const Icon(Icons.arrow_drop_down),
                itemBuilder: (_) => [for (final s in _sugerencias) PopupMenuItem(value: s, child: Text(s))],
                onSelected: (s) {
                  _paqueteria.text = s;
                  _consultar();
                },
              ),
            const SizedBox(width: 8),
            IconButton(onPressed: _cargando ? null : _consultar, icon: const Icon(Icons.search), tooltip: 'Consultar'),
          ],
        ),
        const SizedBox(height: 12),
        if (_error != null) ErrorBanner(mensaje: _error!),
        if (_cargando) const LinearProgressIndicator(),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Tabla de zonas', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'CSV: cp_origen_desde,cp_origen_hasta,cp_destino_desde,cp_destino_hasta,zona. '
                  'Solo hace falta si alguna matriz de esta paquetería usa zonas.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                Text(_zonas == null || _zonas!.totalRenglones == 0
                    ? 'Sin tabla de zonas cargada.'
                    : '${_zonas!.totalRenglones} renglones · '
                        '${_zonas!.porZona.map((z) => 'zona ${z.$1}: ${z.$2}').join(' · ')}'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _cargando ? null : () => _importar(zonas: true),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Importar zonas (reemplaza)'),
                ),
              ],
            ),
          ),
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Recargos por CP de destino', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  'CSV: cp_desde,cp_hasta,tipo,monto (p. ej. zona extendida). El monto va en la misma base de IVA que las matrices de esta paquetería.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 8),
                if (_recargos.isEmpty)
                  const Text('Sin recargos cargados.')
                else
                  for (final r in _recargos.take(50))
                    Text('${r.cpDesde.toString().padLeft(5, '0')}–${r.cpHasta.toString().padLeft(5, '0')} · ${r.tipo} · ${_moneda.format(r.monto)}'),
                if (_recargos.length > 50) Text('… y ${_recargos.length - 50} más'),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _cargando ? null : () => _importar(zonas: false),
                  icon: const Icon(Icons.upload_file),
                  label: const Text('Importar recargos (reemplaza)'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Simulador
// ---------------------------------------------------------------------------

class _SimuladorTab extends ConsumerStatefulWidget {
  const _SimuladorTab({super.key, required this.cuenta});

  final CuentaDto cuenta;

  @override
  ConsumerState<_SimuladorTab> createState() => _SimuladorTabState();
}

class _SimuladorTabState extends ConsumerState<_SimuladorTab> {
  final _origen = TextEditingController(text: '44910');
  final _destino = TextEditingController();
  final _peso = TextEditingController(text: '1');
  final _largo = TextEditingController(text: '30');
  final _ancho = TextEditingController(text: '20');
  final _alto = TextEditingController(text: '10');
  ResultadoCosteoMatrizDto? _resultado;
  bool _calculando = false;
  String? _error;

  @override
  void dispose() {
    for (final c in [_origen, _destino, _peso, _largo, _ancho, _alto]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _calcular() async {
    final nums = [_peso, _largo, _ancho, _alto].map((c) => double.tryParse(c.text.trim())).toList();
    if (nums.any((n) => n == null || n <= 0) || _origen.text.trim().isEmpty || _destino.text.trim().isEmpty) {
      setState(() => _error = 'Captura CP de origen y destino, peso y medidas mayores a cero.');
      return;
    }
    setState(() {
      _calculando = true;
      _error = null;
    });
    try {
      final r = await ref.read(costeoServiceProvider).simular(
            cuentaId: widget.cuenta.id,
            origen: _origen.text.trim(),
            destino: _destino.text.trim(),
            pesoKg: nums[0]!,
            largoCm: nums[1]!,
            anchoCm: nums[2]!,
            altoCm: nums[3]!,
          );
      if (mounted) setState(() => _resultado = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _calculando = false);
    }
  }

  Widget _campo(TextEditingController c, String etiqueta, {String? sufijo}) => Expanded(
        child: TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: etiqueta, suffixText: sufijo),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final r = _resultado;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
      children: [
        Text('Calcula el costo con la matriz vigente de ${widget.cuenta.alias} (funciona aunque la cuenta siga cotizando por API).',
            style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 8),
        Row(children: [_campo(_origen, 'CP origen'), const SizedBox(width: 8), _campo(_destino, 'CP destino')]),
        Row(children: [
          _campo(_peso, 'Peso', sufijo: 'kg'),
          const SizedBox(width: 8),
          _campo(_largo, 'Largo', sufijo: 'cm'),
          const SizedBox(width: 8),
          _campo(_ancho, 'Ancho', sufijo: 'cm'),
          const SizedBox(width: 8),
          _campo(_alto, 'Alto', sufijo: 'cm'),
        ]),
        const SizedBox(height: 12),
        Align(
          alignment: Alignment.centerLeft,
          child: FilledButton.icon(
            onPressed: _calculando ? null : _calcular,
            icon: const Icon(Icons.calculate_outlined),
            label: const Text('Calcular'),
          ),
        ),
        const SizedBox(height: 12),
        if (_error != null) ErrorBanner(mensaje: _error!),
        if (r != null)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: !r.exitoso
                  ? Text(r.motivo ?? 'No se pudo calcular.', style: TextStyle(color: Theme.of(context).colorScheme.error))
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('${r.matrizNombre} · ${r.paqueteria}', style: Theme.of(context).textTheme.titleSmall),
                        const SizedBox(height: 8),
                        Text('Peso cobrado: ${_kg(r.pesoCobradoKg)} kg (volumétrico ${_kg(r.pesoVolumetricoKg)} kg)'),
                        if (r.zona != null) Text('Zona: ${r.zona}'),
                        Text('Costo base: ${_moneda.format(r.costoBase)}'),
                        if (r.cargoKgAdicional > 0) Text('Kilos adicionales: ${_moneda.format(r.cargoKgAdicional)}'),
                        if (r.cargoCombustible > 0) Text('Combustible: ${_moneda.format(r.cargoCombustible)}'),
                        if (r.recargos > 0) Text('Recargos: ${_moneda.format(r.recargos)} (${r.detalleRecargos})'),
                        const Divider(),
                        Text('Costo total (con IVA): ${_moneda.format(r.costoTotal)}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),                      ],
                    ),
            ),
          ),
      ],
    );
  }
}

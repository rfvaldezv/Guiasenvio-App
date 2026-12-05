import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/lote_guias.dart';
import '../../models/proveedor.dart';
import '../../models/servicio_paqueteria.dart';
import '../../services/masivos_service.dart';
import '../../services/proveedores_service.dart';
import '../../services/servicios_paqueteria_service.dart';
import '../admin_delegado/cliente_buscador_field.dart';
import '../clientes/alta_cliente_dialog.dart';
import 'lote_guias_detalle_page.dart';

final _moneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');

/// Guías masivas desde Excel — por ahora la COTIZACIÓN DE PRUEBA del lote
/// (no genera guías): cliente + cuenta (en modo matriz) + Excel con el
/// layout de masivas → resumen y el mismo Excel con el resultado por
/// renglón. Ver MasivosController en el backend.
///
/// Servicio de paquetería (2026-10-05): cuando la cuenta tiene varios
/// servicios habilitados (Manuable → 8), aparece un dropdown para elegir
/// cuál usar. Si la cuenta tiene uno solo, se autoselecciona. El
/// servicioPaqueteriaId viaja al backend para que genere con ese servicio
/// puntual.
class GuiasMasivasPage extends ConsumerStatefulWidget {
  const GuiasMasivasPage({super.key});

  @override
  ConsumerState<GuiasMasivasPage> createState() => _GuiasMasivasPageState();
}

class _GuiasMasivasPageState extends ConsumerState<GuiasMasivasPage> {
  List<(ProveedorDto, CuentaDto)> _cuentas = const [];
  ClienteFinalDto? _cliente;
  int _versionBuscador = 0;
  String? _cuentaId;
  String? _archivoNombre;
  Uint8List? _archivo;
  bool _procesando = false;
  String? _error;
  ResultadoCotizacionLoteDto? _resultado;
  List<LoteGuiasDto> _lotes = const [];

  /// Servicios de la cuenta seleccionada (2026-10-05).
  List<ServicioPaqueteriaDto> _serviciosDeCuenta = const [];

  /// Servicio seleccionado por el usuario (o autoseleccionado si solo hay 1).
  String? _servicioId;

  /// Indica que se están cargando los servicios de la cuenta.
  bool _cargandoServicios = false;

  @override
  void initState() {
    super.initState();
    _cargarCuentas();
    _cargarLotes();
  }

  Future<void> _cargarLotes() async {
    try {
      final lotes = await ref.read(masivosServiceProvider).listarLotes();
      if (mounted) setState(() => _lotes = lotes);
    } on ApiException {
      // La lista de lotes es secundaria; si falla, la pantalla sigue sirviendo.
    }
  }

  Future<void> _abrirLote(String id) async {
    await Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => LoteGuiasDetallePage(loteId: id)));
    _cargarLotes();
  }

  /// Crea el lote con los renglones VÁLIDOS y lo manda a generar. Pide el
  /// contenido a declarar y una confirmación explícita: aquí sí se generan
  /// guías reales y se carga al crédito/saldo del cliente.
  Future<void> _generar() async {
    final r = _resultado;
    if (r == null || _cliente == null || _cuentaId == null || _archivo == null) return;

    final contenidoCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();
    final contenido = await showDialog<String>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Generar ${r.resumen.filasValidas} guías'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Se generarán ${r.resumen.filasValidas} guías REALES para ${r.resumen.cliente} con ${r.resumen.cuenta}, '
                'y se cargarán ${_moneda.format(r.resumen.ventaSinIva)} (sin IVA) a su cuenta. '
                'Los ${r.resumen.filasConError} renglones con error NO se incluyen.',
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: contenidoCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Contenido a declarar',
                  helperText: 'Se usa en los renglones que no traen la columna "contenido".',
                ),
                validator: (v) => (v ?? '').trim().isEmpty ? 'Requerido.' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) Navigator.of(dialogContext).pop(contenidoCtrl.text.trim());
            },
            child: const Text('Generar guías'),
          ),
        ],
      ),
    );
    contenidoCtrl.dispose();
    if (contenido == null) return;

    setState(() {
      _procesando = true;
      _error = null;
    });
    try {
      final lote = await ref.read(masivosServiceProvider).crearLote(
            clienteFinalId: _cliente!.id,
            cuentaId: _cuentaId!,
            archivo: _archivo!,
            nombreArchivo: _archivoNombre ?? 'lote.xlsx',
            contenidoPorDefecto: contenido,
            servicioPaqueteriaId: _servicioId,
          );
      if (!mounted) return;
      setState(() => _resultado = null);
      await _abrirLote(lote.id);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  /// Cliente que llega con el lote y todavía no existe: alta aquí mismo
  /// (Crédito por defecto, que es lo que usa la generación masiva) y queda
  /// elegido. Si la cuenta seleccionada es exclusiva de este cliente, eso se
  /// liga después desde "Clientes" (ícono de cadena).
  Future<void> _nuevoCliente() async {
    final creado = await mostrarAltaClienteDialog(context, segmentoInicial: SegmentosDeSistema.l5Credito);
    if (creado == null || !mounted) return;
    setState(() {
      _cliente = creado;
      _resultado = null;
      _versionBuscador++;
    });
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cliente "${creado.razonSocial}" dado de alta y seleccionado.')));
  }

  Future<void> _cargarCuentas() async {
    try {
      final proveedores = await ref.read(proveedoresServiceProvider).listar();
      if (!mounted) return;
      final cuentas = [
        for (final p in proveedores)
          for (final c in p.cuentas)
            if (c.activa) (p, c),
      ];
      setState(() {
        _cuentas = cuentas;
        // Preselecciona la primera cuenta que ya cotiza por matriz.
        _cuentaId = cuentas.where((x) => x.$2.modoCosteo != ModoCosteo.api).map((x) => x.$2.id).firstOrNull;
      });
      // Cargar servicios de la cuenta preseleccionada (si hay).
      if (_cuentaId != null) {
        await _cargarServiciosDeCuenta(_cuentaId!);
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  /// Carga los servicios permitidos de una cuenta (2026-10-05).
  /// Si solo hay 1 → autoselecciona. Si hay varios → el usuario elige.
  Future<void> _cargarServiciosDeCuenta(String cuentaId) async {
    setState(() {
      _cargandoServicios = true;
      _serviciosDeCuenta = const [];
      _servicioId = null;
    });
    try {
      // Encontrar el proveedor de esa cuenta para pedir los servicios.
      final entrada = _cuentas.firstWhere((x) => x.$2.id == cuentaId, orElse: () => throw StateError('Cuenta no encontrada'));
      final proveedor = entrada.$1;

      // Listar TODOS los servicios del proveedor (incluye deshabilitados),
      // y filtrar los habilitados.
      final todos = await ref.read(serviciosPaqueteriaServiceProvider).listarPorProveedor(proveedor.id);
      final habilitados = todos.where((s) => s.habilitado).toList();

      if (!mounted) return;

      // Autoseleccionar si solo hay 1.
      setState(() {
        _serviciosDeCuenta = habilitados;
        _servicioId = habilitados.length == 1 ? habilitados.first.id : null;
      });
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _error = 'No se pudieron cargar los servicios de la cuenta: ${e.mensaje}';
          _serviciosDeCuenta = const [];
        });
      }
    } finally {
      if (mounted) setState(() => _cargandoServicios = false);
    }
  }

  Future<void> _elegirArchivo() async {
    final r = await FilePicker.platform.pickFiles(withData: true, type: FileType.custom, allowedExtensions: ['xlsx']);
    final f = r?.files.single;
    if (f?.bytes == null) return;
    setState(() {
      _archivo = f!.bytes;
      _archivoNombre = f.name;
      _resultado = null;
    });
  }

  Future<void> _cotizar() async {
    if (_cliente == null || _cuentaId == null || _archivo == null) {
      setState(() => _error = 'Elige cliente, cuenta y el Excel del lote.');
      return;
    }
    // Validar servicio si la cuenta tiene varios.
    if (_serviciosDeCuenta.length > 1 && _servicioId == null) {
      setState(() => _error = 'Elige el servicio de paquetería para el lote.');
      return;
    }
    setState(() {
      _procesando = true;
      _error = null;
      _resultado = null;
    });
    try {
      final r = await ref.read(masivosServiceProvider).cotizarLote(
            clienteFinalId: _cliente!.id,
            cuentaId: _cuentaId!,
            archivo: _archivo!,
            nombreArchivo: _archivoNombre ?? 'lote.xlsx',
            servicioPaqueteriaId: _servicioId,
          );
      if (mounted) setState(() => _resultado = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  Future<void> _descargar() async {
    final r = _resultado;
    if (r == null) return;
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(r.archivo, mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')],
        fileNameOverrides: [r.nombreArchivo],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final r = _resultado;
    final errores = r?.filas.where((f) => !f.valida).toList() ?? const <ResultadoFilaLoteDto>[];

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_lotes.isNotEmpty) ...[
            Text('Lotes recientes', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            for (final l in _lotes.take(10))
              Card(
                child: ListTile(
                  onTap: () => _abrirLote(l.id),
                  title: Text('${l.cliente} · ${l.nombreArchivo}'),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('${l.estado.etiqueta} · ${l.generadas}/${l.total} generadas'
                          '${l.errores > 0 ? ' · ${l.errores} con error' : ''}'),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(value: l.avance),
                    ],
                  ),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
            const Divider(height: 32),
          ],
          Text('Cotización de prueba de un lote', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'No genera guías ni guarda nada: valida cada renglón y calcula peso cobrado, costo (matriz de la cuenta), '
            'precio del cliente e IVA. Layout: origen_cp, destino_cp, peso_kg, largo_cm, ancho_cm, alto_cm, '
            'destino_nombre, destino_calle, destino_colonia…',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: ClienteBuscadorField(
                  // Se recrea solo al dar de alta un cliente aquí mismo, para
                  // que arranque ya con él elegido (clienteInicial).
                  key: ValueKey('buscador-$_versionBuscador'),
                  clienteInicial: _cliente,
                  onSeleccionado: (c) => setState(() {
                    _cliente = c;
                    _resultado = null;
                  }),
                ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: IconButton.filledTonal(
                  tooltip: 'Nuevo cliente',
                  icon: const Icon(Icons.person_add_alt_1),
                  onPressed: _procesando ? null : _nuevoCliente,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _cuentaId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Cuenta'),
            items: [
              for (final (p, c) in _cuentas)
                DropdownMenuItem(value: c.id, child: Text('${p.nombre} — ${c.alias} (${c.modoCosteo.etiqueta})')),
            ],
            onChanged: (v) async {
              setState(() {
                _cuentaId = v;
                _resultado = null;
              });
              if (v != null) {
                await _cargarServiciosDeCuenta(v);
              }
            },
          ),
          const SizedBox(height: 12),
          // Dropdown de servicio (2026-10-05):
          //  - Si la cuenta tiene 1 solo servicio → se autoselecciona y no se muestra.
          //  - Si tiene N → dropdown obligatorio.
          //  - Si está cargando → spinner.
          if (_cargandoServicios)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 12),
                  Text('Cargando servicios de la cuenta…'),
                ],
              ),
            )
          else if (_serviciosDeCuenta.length > 1) ...[
            DropdownButtonFormField<String>(
              initialValue: _servicioId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Servicio de paquetería',
                helperText: 'La cuenta tiene varios servicios habilitados. Elige cuál usar.',
              ),
              items: [
                for (final s in _serviciosDeCuenta)
                  DropdownMenuItem(value: s.id, child: Text(s.nombre)),
              ],
              onChanged: (v) => setState(() {
                _servicioId = v;
                _resultado = null;
              }),
            ),
            const SizedBox(height: 12),
          ] else if (_serviciosDeCuenta.length == 1) ...[
            InputDecorator(
              decoration: const InputDecoration(
                labelText: 'Servicio de paquetería',
                helperText: 'La cuenta tiene un solo servicio habilitado. Se usa automáticamente.',
              ),
              child: Text(_serviciosDeCuenta.first.nombre),
            ),
            const SizedBox(height: 12),
          ] else if (_cuentaId != null && !_cargandoServicios) ...[
            const Card(
              color: Color(0xFFFFE0B2),
              child: Padding(
                padding: EdgeInsets.all(12),
                child: Row(
                  children: [
                    Icon(Icons.warning_amber_outlined, color: Color(0xFF8A4B00)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'La cuenta no tiene servicios habilitados. Ve a /admin/proveedores y sincroniza/habilita alguno.',
                        style: TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          OutlinedButton.icon(
            onPressed: _procesando ? null : _elegirArchivo,
            icon: const Icon(Icons.attach_file),
            label: Text(_archivoNombre ?? 'Elegir Excel (.xlsx)'),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _procesando ? null : _cotizar,
            icon: _procesando
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.calculate_outlined),
            label: Text(_procesando ? 'Cotizando lote…' : 'Cotizar lote'),
          ),
          const SizedBox(height: 16),
          if (_error != null) ErrorBanner(mensaje: _error!),
          if (r != null) ...[
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.resumen.cliente, style: Theme.of(context).textTheme.titleMedium),
                    Text('${r.resumen.cuenta} · ${r.resumen.matriz}', style: Theme.of(context).textTheme.bodySmall),
                    Text(r.resumen.origenPrecio, style: Theme.of(context).textTheme.bodySmall),
                    const Divider(),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        Chip(label: Text('${r.resumen.totalFilas} renglones')),
                        Chip(label: Text('${r.resumen.filasValidas} válidos'), backgroundColor: Colors.green.withValues(alpha: 0.15)),
                        Chip(
                          label: Text('${r.resumen.filasConError} con error'),
                          backgroundColor: (r.resumen.filasConError > 0 ? Colors.red : Colors.grey).withValues(alpha: 0.15),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _fila(context, 'Costo total (sin IVA)', r.resumen.costoTotalSinIva),
                    _fila(context, 'Venta (sin IVA)', r.resumen.ventaSinIva),
                    _fila(context, 'IVA (${(r.resumen.tasaIva * 100).toStringAsFixed(0)}%)', r.resumen.iva),
                    _fila(context, 'Venta con IVA', r.resumen.ventaConIva, negrita: true),
                    _fila(context, 'Utilidad (sin IVA)', r.resumen.utilidadSinIva),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          onPressed: _descargar,
                          icon: const Icon(Icons.download),
                          label: const Text('Descargar Excel con resultados'),
                        ),
                        if (r.resumen.filasValidas > 0)
                          FilledButton.icon(
                            onPressed: _procesando ? null : _generar,
                            icon: const Icon(Icons.local_shipping_outlined),
                            label: Text('Generar ${r.resumen.filasValidas} guías'),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
            if (errores.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text('Renglones con error', style: Theme.of(context).textTheme.titleMedium),
              for (final f in errores)
                ListTile(
                  dense: true,
                  leading: Text('${f.numeroFila}', style: const TextStyle(fontWeight: FontWeight.bold)),
                  title: Text(f.observaciones ?? 'Error'),
                  subtitle: f.destinoCp == null ? null : Text('CP destino: ${f.destinoCp}'),
                ),
            ],
          ],
        ],
      ),
    );
  }

  Widget _fila(BuildContext context, String etiqueta, double valor, {bool negrita = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(child: Text(etiqueta)),
            Text(_moneda.format(valor), style: negrita ? const TextStyle(fontWeight: FontWeight.bold) : null),
          ],
        ),
      );
}

import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/historico_guias.dart';
import '../../models/proveedor.dart';
import '../../models/segmento_comercial.dart';
import '../../models/usuario.dart';
import '../../services/historico_guias_service.dart';
import '../../services/proveedores_service.dart';
import '../../services/segmentos_comerciales_service.dart';
import '../../services/usuarios_service.dart';

final _moneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _fecha = DateFormat('dd/MM/yyyy');
const _mimeXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

/// Importación de guías generadas FUERA de la app (histórico), para que el
/// mes quede completo en la plataforma: cobranza, reportes y auditoría de
/// proveedor. Flujo guiado: plantilla → Excel → opciones → Simular (no
/// guarda) → revisar/descargar resultados → Importar (solo renglones
/// válidos). Ver HistoricoGuiasController en el backend.
class HistoricoGuiasPage extends ConsumerStatefulWidget {
  const HistoricoGuiasPage({super.key});

  @override
  ConsumerState<HistoricoGuiasPage> createState() => _HistoricoGuiasPageState();
}

class _HistoricoGuiasPageState extends ConsumerState<HistoricoGuiasPage> {
  // Catálogos
  List<(ProveedorDto, CuentaDto)> _cuentas = const [];
  List<UsuarioDto> _vendedores = const [];
  List<ImportacionGuiasDto> _importaciones = const [];

  // Archivo y opciones
  Uint8List? _archivo;
  String? _archivoNombre;
  String? _cuentaPorDefectoId;
  String? _vendedorPorDefectoId;
  bool _crearClientes = true;
  String _segmentoNuevos = SegmentosDeSistema.l5Credito;
  final _diasCreditoCtrl = TextEditingController();
  bool _incluyenIva = false;

  // Estado
  bool _procesando = false;
  String? _error;
  ResultadoImportacionHistoricaDto? _resultado;

  @override
  void initState() {
    super.initState();
    _cargarCatalogos();
    _cargarImportaciones();
  }

  @override
  void dispose() {
    _diasCreditoCtrl.dispose();
    super.dispose();
  }

  Future<void> _cargarCatalogos() async {
    try {
      final proveedores = await ref.read(proveedoresServiceProvider).listar(soloActivos: false);
      final vendedores = await ref.read(usuariosServiceProvider).listarVendedores();
      vendedores.sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
      if (!mounted) return;
      setState(() {
        _cuentas = [for (final p in proveedores) for (final c in p.cuentas) (p, c)];
        _vendedores = vendedores;
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _cargarImportaciones() async {
    try {
      final lista = await ref.read(historicoGuiasServiceProvider).listar();
      if (mounted) setState(() => _importaciones = lista);
    } on ApiException {
      // Secundario: si falla, la pantalla sigue sirviendo.
    }
  }

  /// Cualquier cambio de archivo u opciones invalida la simulación anterior.
  void _invalidar(VoidCallback cambio) => setState(() {
        cambio();
        _resultado = null;
        _error = null;
      });

  OpcionesImportacionHistorico get _opciones => OpcionesImportacionHistorico(
        cuentaPorDefectoId: _cuentaPorDefectoId,
        vendedorPorDefectoId: _vendedorPorDefectoId,
        crearClientesFaltantes: _crearClientes,
        segmentoClientesNuevos: _segmentoNuevos,
        diasCreditoClientesNuevos: int.tryParse(_diasCreditoCtrl.text.trim()),
        preciosIncluyenIva: _incluyenIva,
      );

  Future<void> _descargarPlantilla() async {
    try {
      final bytes = await ref.read(historicoGuiasServiceProvider).descargarPlantilla();
      await _compartir(bytes, 'plantilla_historico_guias.xlsx');
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _compartir(Uint8List bytes, String nombre) => SharePlus.instance.share(
        ShareParams(files: [XFile.fromData(bytes, mimeType: _mimeXlsx)], fileNameOverrides: [nombre]),
      );

  Future<void> _elegirArchivo() async {
    final r = await FilePicker.platform.pickFiles(withData: true, type: FileType.custom, allowedExtensions: ['xlsx']);
    final f = r?.files.single;
    if (f?.bytes == null) return;
    _invalidar(() {
      _archivo = f!.bytes;
      _archivoNombre = f.name;
    });
  }

  String? _validarOpciones() {
    if (_archivo == null) return 'Elige el Excel del histórico.';
    final dias = _diasCreditoCtrl.text.trim();
    if (dias.isNotEmpty && (int.tryParse(dias) == null || int.parse(dias) <= 0)) {
      return 'Días de crédito: número entero mayor a 0 (o déjalo vacío).';
    }
    return null;
  }

  Future<void> _simular() async {
    final problema = _validarOpciones();
    if (problema != null) {
      setState(() => _error = problema);
      return;
    }
    setState(() {
      _procesando = true;
      _error = null;
      _resultado = null;
    });
    try {
      final r = await ref.read(historicoGuiasServiceProvider).simular(
            archivo: _archivo!,
            nombreArchivo: _archivoNombre ?? 'historico.xlsx',
            opciones: _opciones,
          );
      if (mounted) setState(() => _resultado = r);
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  Future<void> _importar() async {
    final r = _resultado;
    if (r == null || r.importado) return;
    final s = r.resumen;

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Importar ${s.filasValidas} guías'),
        content: Text(
          'Se registrarán ${s.filasValidas} guías históricas'
          '${s.fechaDesde != null ? ' del ${_fecha.format(s.fechaDesde!)} al ${_fecha.format(s.fechaHasta!)}' : ''}.\n\n'
          '• Clientes nuevos a dar de alta: ${s.clientesNuevos}\n'
          '• Cargos a cuenta corriente: ${s.guiasPendientesDePago} por ${_moneda.format(s.montoPorCobrar)} (sin IVA)\n'
          '• Los ${s.filasConError} renglones con error NO se importan.\n\n'
          'No genera comisiones ni llama a los proveedores. Si vuelves a cargar el mismo archivo, las guías ya importadas se rechazan.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Importar')),
        ],
      ),
    );
    if (confirmado != true) return;

    setState(() {
      _procesando = true;
      _error = null;
    });
    try {
      final importado = await ref.read(historicoGuiasServiceProvider).importar(
            archivo: _archivo!,
            nombreArchivo: _archivoNombre ?? 'historico.xlsx',
            opciones: _opciones,
          );
      if (!mounted) return;
      setState(() => _resultado = importado);
      _cargarImportaciones();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Listo: ${importado.resumen.filasValidas} guías importadas.')),
      );
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final segmentos = ref.watch(segmentosComercialesProvider).valueOrNull ?? const <SegmentoComercialDto>[];
    final r = _resultado;

    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          Text('Importar histórico de guías', style: tema.textTheme.titleLarge),
          const SizedBox(height: 4),
          Text(
            'Registra guías generadas fuera de la app (portal del proveedor, otro sistema) para que el mes quede completo '
            'en cobranza, reportes y auditoría de proveedor. No genera comisiones ni llama al proveedor. '
            'Importes SIN IVA, como en toda la plataforma.',
            style: tema.textTheme.bodySmall,
          ),
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _descargarPlantilla,
              icon: const Icon(Icons.download_outlined),
              label: const Text('Descargar plantilla de Excel'),
            ),
          ),
          const Divider(height: 24),

          // 1. Archivo
          Text('1. Archivo', style: tema.textTheme.titleMedium),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _procesando ? null : _elegirArchivo,
            icon: const Icon(Icons.attach_file),
            label: Text(_archivoNombre ?? 'Elegir Excel (.xlsx)'),
          ),
          const SizedBox(height: 16),

          // 2. Opciones
          Text('2. Opciones', style: tema.textTheme.titleMedium),
          const SizedBox(height: 8),
          DropdownButtonFormField<String?>(
            initialValue: _cuentaPorDefectoId,
            isExpanded: true,
            decoration: const InputDecoration(
              labelText: 'Cuenta del proveedor',
              helperText: 'Si el Excel no trae la columna "cuenta", elige aquí la cuenta de todas las guías.',
            ),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Tomar de la columna "cuenta" del Excel')),
              for (final (p, c) in _cuentas)
                DropdownMenuItem<String?>(
                  value: c.id,
                  child: Text('${p.nombre} — ${c.alias}${c.activa ? '' : ' (inactiva)'}', overflow: TextOverflow.ellipsis),
                ),
            ],
            onChanged: _procesando ? null : (v) => _invalidar(() => _cuentaPorDefectoId = v),
          ),
          const SizedBox(height: 12),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Dar de alta los clientes que no existan'),
            subtitle: const Text('Se buscan por RFC y luego por razón social. Si lo apagas, esos renglones salen con error.'),
            value: _crearClientes,
            onChanged: _procesando ? null : (v) => _invalidar(() => _crearClientes = v),
          ),
          if (_crearClientes) ...[
            DropdownButtonFormField<String?>(
              initialValue: _vendedorPorDefectoId,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Vendedor para clientes nuevos',
                helperText: 'Se usa cuando el renglón no trae la columna "vendedor".',
              ),
              items: [
                const DropdownMenuItem<String?>(value: null, child: Text('Solo el de la columna "vendedor"')),
                for (final v in _vendedores)
                  DropdownMenuItem<String?>(value: v.id, child: Text('${v.nombre} · ${v.email}', overflow: TextOverflow.ellipsis)),
              ],
              onChanged: _procesando ? null : (v) => _invalidar(() => _vendedorPorDefectoId = v),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _segmentoNuevos,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Segmento de clientes nuevos'),
                    items: segmentosParaSeleccionar(segmentos, _segmentoNuevos)
                        .map((s) => DropdownMenuItem(value: s.codigo, child: Text(s.nombre)))
                        .toList(),
                    onChanged: _procesando ? null : (v) => _invalidar(() => _segmentoNuevos = v ?? _segmentoNuevos),
                  ),
                ),
                const SizedBox(width: 12),
                SizedBox(
                  width: 150,
                  child: TextField(
                    controller: _diasCreditoCtrl,
                    enabled: !_procesando,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Días de crédito', helperText: 'Opcional'),
                    onChanged: (_) => _invalidar(() {}),
                  ),
                ),
              ],
            ),
          ],
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Los importes del Excel incluyen IVA'),
            subtitle: const Text('Se desglosa con la tasa de IVA configurada en Datos de la empresa.'),
            value: _incluyenIva,
            onChanged: _procesando ? null : (v) => _invalidar(() => _incluyenIva = v),
          ),
          const SizedBox(height: 16),

          // 3. Simular / importar
          Text('3. Simular e importar', style: tema.textTheme.titleMedium),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            onPressed: _procesando ? null : _simular,
            icon: _procesando && r == null
                ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.fact_check_outlined),
            label: Text(_procesando && r == null ? 'Revisando archivo…' : 'Simular (no guarda nada)'),
          ),
          const SizedBox(height: 16),
          if (_error != null) ErrorBanner(mensaje: _error!),
          if (r != null) _resultadoCard(context, r),
          if (_importaciones.isNotEmpty) ...[
            const Divider(height: 32),
            Text('Importaciones anteriores', style: tema.textTheme.titleMedium),
            for (final i in _importaciones)
              ListTile(
                dense: true,
                leading: const Icon(Icons.history),
                title: Text(i.nombreArchivo),
                subtitle: Text(
                  '${_fecha.format(i.fecha)} · ${i.usuario} · ${i.totalGuias} guías'
                  '${i.fechaGuiaDesde != null ? ' (${_fecha.format(i.fechaGuiaDesde!)}–${_fecha.format(i.fechaGuiaHasta!)})' : ''}'
                  ' · ${i.clientesCreados} clientes nuevos · ${_moneda.format(i.montoCargado)} a cuenta corriente',
                ),
              ),
          ],
        ],
      ),
    );
  }

  Widget _resultadoCard(BuildContext context, ResultadoImportacionHistoricaDto r) {
    final tema = Theme.of(context);
    final s = r.resumen;
    final errores = r.filas.where((f) => !f.valida).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          color: r.importado ? Colors.green.withValues(alpha: 0.08) : null,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  r.importado ? 'Importación terminada' : 'Resultado de la simulación (no se guardó nada)',
                  style: tema.textTheme.titleMedium,
                ),
                if (s.fechaDesde != null)
                  Text('Periodo: ${_fecha.format(s.fechaDesde!)} al ${_fecha.format(s.fechaHasta!)}', style: tema.textTheme.bodySmall),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(label: Text('${s.totalFilas} renglones')),
                    Chip(label: Text('${s.filasValidas} válidos'), backgroundColor: Colors.green.withValues(alpha: 0.15)),
                    Chip(
                      label: Text('${s.filasConError} con error'),
                      backgroundColor: (s.filasConError > 0 ? Colors.red : Colors.grey).withValues(alpha: 0.15),
                    ),
                    Chip(label: Text('${s.clientesExistentes} clientes existentes')),
                    Chip(label: Text('${s.clientesNuevos} clientes nuevos')),
                  ],
                ),
                const Divider(),
                _fila('Guías pendientes de pago', '${s.guiasPendientesDePago}'),
                _fila('Monto por cobrar (sin IVA)', _moneda.format(s.montoPorCobrar), negrita: true),
                _fila('Costo total (sin IVA)', _moneda.format(s.costoTotal)),
                _fila('Venta total (sin IVA)', _moneda.format(s.ventaTotal)),
                _fila('Utilidad (sin IVA)', _moneda.format(s.utilidad)),
                if (s.preciosIncluianIva)
                  Text('IVA desglosado al ${(s.tasaIva * 100).toStringAsFixed(0)}%', style: tema.textTheme.bodySmall),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    FilledButton.tonalIcon(
                      onPressed: () => _compartir(r.archivo, r.nombreArchivo),
                      icon: const Icon(Icons.download),
                      label: const Text('Descargar Excel con resultados'),
                    ),
                    if (!r.importado && s.filasValidas > 0)
                      FilledButton.icon(
                        onPressed: _procesando ? null : _importar,
                        icon: _procesando
                            ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Icon(Icons.cloud_upload_outlined),
                        label: Text(_procesando ? 'Importando…' : 'Importar ${s.filasValidas} guías'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
        if (r.clientesNuevos.isNotEmpty)
          Card(
            child: ExpansionTile(
              title: Text('Clientes nuevos (${r.clientesNuevos.length})'),
              subtitle: r.clientesNuevos.any((c) => c.correoProvisional)
                  ? const Text('Los que no traen correo quedan con uno provisional; corrígelo después en Clientes.')
                  : null,
              children: [
                for (final c in r.clientesNuevos)
                  ListTile(
                    dense: true,
                    title: Text(c.razonSocial),
                    subtitle: Text([
                      if (c.rfc != null) c.rfc!,
                      c.correoProvisional ? 'sin correo' : c.email,
                      c.vendedor,
                      c.segmento,
                    ].join(' · ')),
                    trailing: Text('${c.guias} guías'),
                  ),
              ],
            ),
          ),
        if (errores.isNotEmpty)
          Card(
            child: ExpansionTile(
              initiallyExpanded: errores.length <= 20,
              title: Text('Renglones con error (${errores.length})'),
              subtitle: const Text('Corrígelos en el Excel y vuelve a simular. El detalle completo va en el Excel de resultados.'),
              children: [
                for (final f in errores.take(100))
                  ListTile(
                    dense: true,
                    leading: Text('${f.numeroFila}', style: const TextStyle(fontWeight: FontWeight.bold)),
                    title: Text(f.observaciones ?? 'Error'),
                    subtitle: f.numeroGuia == null ? null : Text('Guía ${f.numeroGuia}'),
                  ),
                if (errores.length > 100)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text('…y ${errores.length - 100} más (ver Excel de resultados).'),
                  ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _fila(String etiqueta, String valor, {bool negrita = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          children: [
            Expanded(child: Text(etiqueta)),
            Text(valor, style: negrita ? const TextStyle(fontWeight: FontWeight.bold) : null),
          ],
        ),
      );
}

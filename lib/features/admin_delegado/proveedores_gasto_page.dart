import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor_gasto.dart';
import '../../services/proveedores_gasto_service.dart';
import 'alta_proveedor_gasto_dialog.dart';
import 'auditar_soporte_gasto_dialog.dart';
import 'editar_proveedor_gasto_dialog.dart';
import 'pagar_soporte_gasto_dialog.dart';
import 'registrar_soporte_gasto_dialog.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Módulo delegable "Proveedores de gasto" (ProveedoresGastoController):
/// catálogo de proveedores de gasto (cuentas por pagar de la empresa —
/// renta, insumos, servicios) y la auditoría de sus comprobantes, con el
/// mismo flujo Pendiente → Aprobado/Rechazado → Pagado que Conciliación ya
/// usa para el lado de paqueterías.
class ProveedoresGastoPage extends ConsumerStatefulWidget {
  const ProveedoresGastoPage({super.key});

  @override
  ConsumerState<ProveedoresGastoPage> createState() => _ProveedoresGastoPageState();
}

class _ProveedoresGastoPageState extends ConsumerState<ProveedoresGastoPage> with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(length: 2, vsync: this);

  bool _incluirInactivos = false;
  bool _cargandoProveedores = true;
  String? _errorProveedores;
  List<ProveedorGastoDto> _proveedores = [];
  final Set<String> _procesandoProveedor = {};

  EstadoSoporteGasto? _filtroEstado = EstadoSoporteGasto.pendiente;
  bool _cargandoSoportes = true;
  String? _errorSoportes;
  List<SoporteGastoDto> _soportes = [];

  @override
  void initState() {
    super.initState();
    _cargarProveedores();
    _cargarSoportes();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  String _nombreProveedor(String id) {
    for (final proveedor in _proveedores) {
      if (proveedor.id == id) return proveedor.razonSocial;
    }
    return '#${id.substring(0, 8)}';
  }

  Future<void> _cargarProveedores() async {
    setState(() {
      _cargandoProveedores = true;
      _errorProveedores = null;
    });
    try {
      final proveedores = await ref.read(proveedoresGastoServiceProvider).listarProveedores(
            soloActivos: !_incluirInactivos,
          );
      if (mounted) setState(() => _proveedores = proveedores);
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorProveedores = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoProveedores = false);
    }
  }

  /// El selector de proveedor en "Registrar comprobante" necesita el
  /// catálogo completo (activos e inactivos no deberían recibir gasto
  /// nuevo, pero un proveedor recién desactivado puede seguir teniendo
  /// comprobantes pendientes de auditar) — se resuelve aparte para no
  /// depender de qué filtro tenga elegido la pestaña de Proveedores.
  Future<List<ProveedorGastoDto>> _proveedoresParaSoporte() async {
    try {
      return await ref.read(proveedoresGastoServiceProvider).listarProveedores(soloActivos: true);
    } on ApiException {
      return _proveedores.where((p) => p.activo).toList();
    }
  }

  Future<void> _cargarSoportes() async {
    setState(() {
      _cargandoSoportes = true;
      _errorSoportes = null;
    });
    try {
      final soportes = await ref.read(proveedoresGastoServiceProvider).listarSoportes(estado: _filtroEstado);
      soportes.sort((a, b) => b.fechaEmision.compareTo(a.fechaEmision));
      if (mounted) setState(() => _soportes = soportes);
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorSoportes = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoSoportes = false);
    }
  }

  Future<void> _abrirAltaProveedor() async {
    final nuevo = await showDialog<ProveedorGastoDto>(
      context: context,
      builder: (_) => const AltaProveedorGastoDialog(),
    );
    if (nuevo == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${nuevo.razonSocial} se dio de alta.')));
    }
    _cargarProveedores();
  }

  Future<void> _editarProveedor(ProveedorGastoDto proveedor) async {
    final actualizado = await showDialog<ProveedorGastoDto>(
      context: context,
      builder: (_) => EditarProveedorGastoDialog(proveedor: proveedor),
    );
    if (actualizado == null) return;
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Datos actualizados.')));
    _cargarProveedores();
  }

  Future<void> _cambiarEstadoProveedor(ProveedorGastoDto proveedor) async {
    setState(() => _procesandoProveedor.add(proveedor.id));
    try {
      final servicio = ref.read(proveedoresGastoServiceProvider);
      if (proveedor.activo) {
        await servicio.desactivarProveedor(proveedor.id);
      } else {
        await servicio.reactivarProveedor(proveedor.id);
      }
      await _cargarProveedores();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesandoProveedor.remove(proveedor.id));
    }
  }

  Future<void> _abrirRegistrarSoporte() async {
    final proveedores = await _proveedoresParaSoporte();
    if (proveedores.isEmpty) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Da de alta un proveedor de gasto activo antes de registrar un comprobante.')),
        );
      }
      return;
    }
    if (!mounted) return;
    final nuevo = await showDialog<SoporteGastoDto>(
      context: context,
      builder: (_) => RegistrarSoporteGastoDialog(proveedores: proveedores),
    );
    if (nuevo == null) return;
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Comprobante registrado.')));
    _cargarSoportes();
  }

  Future<void> _auditarSoporte(SoporteGastoDto soporte, {required bool aprobar}) async {
    final actualizado = await showDialog<SoporteGastoDto>(
      context: context,
      builder: (_) => AuditarSoporteGastoDialog(soporte: soporte, aprobar: aprobar),
    );
    if (actualizado == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(aprobar ? 'Comprobante aprobado.' : 'Comprobante rechazado.')));
    }
    _cargarSoportes();
  }

  Future<void> _pagarSoporte(SoporteGastoDto soporte) async {
    final actualizado = await showDialog<SoporteGastoDto>(
      context: context,
      builder: (_) => PagarSoporteGastoDialog(soporte: soporte),
    );
    if (actualizado == null) return;
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Comprobante marcado como pagado.')));
    _cargarSoportes();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(48),
        child: Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: TabBar(
            controller: _tabController,
            labelColor: Theme.of(context).colorScheme.primary,
            tabs: const [
              Tab(text: 'Proveedores'),
              Tab(text: 'Comprobantes'),
            ],
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_pestanaProveedores(context), _pestanaSoportes(context)],
      ),
      floatingActionButton: AnimatedBuilder(
        animation: _tabController,
        builder: (context, _) => FloatingActionButton.extended(
          onPressed: _tabController.index == 0 ? _abrirAltaProveedor : _abrirRegistrarSoporte,
          icon: Icon(_tabController.index == 0 ? Icons.add_business_outlined : Icons.attach_file),
          label: Text(_tabController.index == 0 ? 'Nuevo proveedor' : 'Registrar comprobante'),
        ),
      ),
    );
  }

  Widget _pestanaProveedores(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _cargarProveedores,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_errorProveedores != null) ErrorBanner(mensaje: _errorProveedores!),
          SwitchListTile(
            value: _incluirInactivos,
            onChanged: (valor) {
              setState(() => _incluirInactivos = valor);
              _cargarProveedores();
            },
            contentPadding: EdgeInsets.zero,
            title: const Text('Incluir proveedores inactivos'),
          ),
          const SizedBox(height: 8),
          if (_cargandoProveedores)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_proveedores.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('Todavía no hay proveedores de gasto registrados.')),
            )
          else
            for (final proveedor in _proveedores) _tarjetaProveedor(context, proveedor),
        ],
      ),
    );
  }

  Widget _tarjetaProveedor(BuildContext context, ProveedorGastoDto proveedor) {
    final procesando = _procesandoProveedor.contains(proveedor.id);
    final detalle = [proveedor.contacto, proveedor.telefono, proveedor.email].whereType<String>().join(' · ');

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  child: Text(proveedor.razonSocial.trim().isNotEmpty ? proveedor.razonSocial.trim()[0].toUpperCase() : '?'),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(proveedor.razonSocial, style: Theme.of(context).textTheme.titleMedium),
                      if (detalle.isNotEmpty) Text(detalle, style: Theme.of(context).textTheme.bodySmall),
                      if (proveedor.rfc != null)
                        Text('RFC: ${proveedor.rfc}', style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Chip(
                  label: Text(proveedor.activo ? 'Activo' : 'Inactivo'),
                  backgroundColor: (proveedor.activo ? Colors.green : Theme.of(context).colorScheme.error).withValues(alpha: 0.15),
                  labelStyle: TextStyle(color: proveedor.activo ? Colors.green : Theme.of(context).colorScheme.error),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: procesando ? null : () => _editarProveedor(proveedor),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: procesando ? null : () => _cambiarEstadoProveedor(proveedor),
                  icon: procesando
                      ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(proveedor.activo ? Icons.block_outlined : Icons.check_circle_outline, size: 18),
                  label: Text(proveedor.activo ? 'Desactivar' : 'Reactivar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _pestanaSoportes(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _cargarSoportes,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_errorSoportes != null) ErrorBanner(mensaje: _errorSoportes!),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('Todos'),
                selected: _filtroEstado == null,
                onSelected: (_) {
                  setState(() => _filtroEstado = null);
                  _cargarSoportes();
                },
              ),
              for (final estado in EstadoSoporteGasto.values)
                ChoiceChip(
                  label: Text(estado.etiqueta),
                  selected: _filtroEstado == estado,
                  onSelected: (_) {
                    setState(() => _filtroEstado = estado);
                    _cargarSoportes();
                  },
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (_cargandoSoportes)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_soportes.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('No hay comprobantes con este filtro.')),
            )
          else
            for (final soporte in _soportes) _tarjetaSoporte(context, soporte),
        ],
      ),
    );
  }

  Widget _tarjetaSoporte(BuildContext context, SoporteGastoDto soporte) {
    final colorEstado = switch (soporte.estado) {
      EstadoSoporteGasto.pendiente => Colors.orange,
      EstadoSoporteGasto.aprobado => Colors.blue,
      EstadoSoporteGasto.rechazado => Theme.of(context).colorScheme.error,
      EstadoSoporteGasto.pagado => Colors.green,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(soporte.concepto, style: Theme.of(context).textTheme.titleMedium),
                      Text(
                        '${_nombreProveedor(soporte.proveedorGastoId)} · ${soporte.categoria} · ${_formatoFecha.format(soporte.fechaEmision)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(_formatoMoneda.format(soporte.monto), style: Theme.of(context).textTheme.titleMedium),
                    Chip(
                      label: Text(soporte.estado.etiqueta),
                      backgroundColor: colorEstado.withValues(alpha: 0.15),
                      labelStyle: TextStyle(color: colorEstado),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ],
            ),
            if (soporte.comentarioAuditoria != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Auditoría: ${soporte.comentarioAuditoria}', style: Theme.of(context).textTheme.bodySmall),
              ),
            if (soporte.referenciaPago != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text('Pago: ${soporte.referenciaPago}', style: Theme.of(context).textTheme.bodySmall),
              ),
            if (soporte.estado == EstadoSoporteGasto.pendiente || soporte.estado == EstadoSoporteGasto.aprobado)
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (soporte.estado == EstadoSoporteGasto.pendiente) ...[
                    TextButton.icon(
                      onPressed: () => _auditarSoporte(soporte, aprobar: false),
                      icon: const Icon(Icons.close, size: 18),
                      label: const Text('Rechazar'),
                      style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                    ),
                    const SizedBox(width: 4),
                    FilledButton.icon(
                      onPressed: () => _auditarSoporte(soporte, aprobar: true),
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Aprobar'),
                    ),
                  ],
                  if (soporte.estado == EstadoSoporteGasto.aprobado)
                    FilledButton.icon(
                      onPressed: () => _pagarSoporte(soporte),
                      icon: const Icon(Icons.payments_outlined, size: 18),
                      label: const Text('Marcar pagado'),
                    ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

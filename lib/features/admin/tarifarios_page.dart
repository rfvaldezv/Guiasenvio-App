import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor.dart';
import '../../models/segmento_comercial.dart';
import '../../models/tarifario.dart';
import '../../services/proveedores_service.dart';
import '../../services/segmentos_comerciales_service.dart';
import '../../services/tarifarios_service.dart';
import 'crear_tarifario_dialog.dart';
import 'editar_tarifario_dialog.dart';
import 'rango_tarifa_dialog.dart';

final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Pantalla exclusiva de Administrador: tarifarios (listas de precios) por
/// CUENTA de un proveedor (dos cuentas del mismo proveedor pueden tener
/// condiciones negociadas distintas), y sus rangos de peso
/// (TarifariosController). Junto con "Proveedores", esta es la base para
/// poder cotizar — ver CotizarOpcionesQuery, que resuelve el tarifario
/// aplicable a cada envío según la cuenta.
class TarifariosPage extends ConsumerStatefulWidget {
  const TarifariosPage({super.key});

  @override
  ConsumerState<TarifariosPage> createState() => _TarifariosPageState();
}

class _TarifariosPageState extends ConsumerState<TarifariosPage> {
  bool _cargandoProveedores = true;
  String? _mensajeError;
  List<ProveedorDto> _proveedores = [];
  String? _proveedorId;

  /// Cuenta puntual del proveedor elegido — obligatoria para listar/crear
  /// tarifarios: dos cuentas del mismo proveedor pueden tener precios
  /// distintos (ver Tarifario.CuentaId en el backend).
  String? _cuentaId;

  bool _cargandoTarifarios = false;
  List<TarifarioDto> _tarifarios = [];
  final Set<String> _procesando = {};

  List<CuentaDto> get _cuentasDelProveedor {
    final proveedorId = _proveedorId;
    if (proveedorId == null) return const [];
    for (final proveedor in _proveedores) {
      if (proveedor.id == proveedorId) return proveedor.cuentas;
    }
    return const [];
  }

  @override
  void initState() {
    super.initState();
    _cargarProveedores();
  }

  Future<void> _cargarProveedores() async {
    setState(() {
      _cargandoProveedores = true;
      _mensajeError = null;
    });
    try {
      final proveedores = await ref.read(proveedoresServiceProvider).listar();
      if (mounted) {
        setState(() {
          _proveedores = proveedores;
          _proveedorId ??= proveedores.isEmpty ? null : proveedores.first.id;
          _cuentaId ??= _cuentasDelProveedor.isEmpty ? null : _cuentasDelProveedor.first.id;
        });
      }
      if (_cuentaId != null) await _cargarTarifarios();
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoProveedores = false);
    }
  }

  void _cambiarProveedor(String? proveedorId) {
    setState(() {
      _proveedorId = proveedorId;
      _cuentaId = _cuentasDelProveedor.isEmpty ? null : _cuentasDelProveedor.first.id;
      _tarifarios = [];
    });
    if (_cuentaId != null) _cargarTarifarios();
  }

  Future<void> _cargarTarifarios() async {
    final cuentaId = _cuentaId;
    if (cuentaId == null) return;

    setState(() {
      _cargandoTarifarios = true;
      _mensajeError = null;
    });
    try {
      final tarifarios = await ref.read(tarifariosServiceProvider).listarPorCuenta(cuentaId);
      if (mounted) setState(() => _tarifarios = tarifarios);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoTarifarios = false);
    }
  }

  Future<void> _abrirAlta() async {
    final proveedorId = _proveedorId;
    final cuentaId = _cuentaId;
    if (proveedorId == null || cuentaId == null) return;

    final nuevo = await showDialog<TarifarioDto>(
      context: context,
      builder: (_) => CrearTarifarioDialog(proveedorId: proveedorId, cuentaId: cuentaId),
    );
    if (nuevo == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Tarifario "${nuevo.nombre}" creado.')),
      );
    }
    _cargarTarifarios();
  }

  Future<void> _editar(TarifarioDto tarifario) async {
    final actualizado = await showDialog<TarifarioDto>(
      context: context,
      builder: (_) => EditarTarifarioDialog(tarifario: tarifario),
    );
    if (actualizado == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tarifario actualizado.')));
    }
    _cargarTarifarios();
  }

  Future<void> _cambiarEstado(TarifarioDto tarifario) async {
    setState(() => _procesando.add(tarifario.id));
    try {
      if (tarifario.activo) {
        await ref.read(tarifariosServiceProvider).desactivar(tarifario.id);
      } else {
        await ref.read(tarifariosServiceProvider).reactivar(tarifario.id);
      }
      await _cargarTarifarios();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(tarifario.id));
    }
  }

  Future<void> _agregarRango(TarifarioDto tarifario) async {
    final resultado = await showDialog<RangoTarifaDto>(
      context: context,
      builder: (_) => RangoTarifaDialog(tarifarioId: tarifario.id),
    );
    if (resultado == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rango agregado.')));
    }
    _cargarTarifarios();
  }

  Future<void> _editarRango(TarifarioDto tarifario, RangoTarifaDto rango) async {
    final resultado = await showDialog<RangoTarifaDto>(
      context: context,
      builder: (_) => RangoTarifaDialog(tarifarioId: tarifario.id, rango: rango),
    );
    if (resultado == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Rango actualizado.')));
    }
    _cargarTarifarios();
  }

  Future<void> _eliminarRango(TarifarioDto tarifario, RangoTarifaDto rango) async {
    setState(() => _procesando.add(rango.id));
    try {
      await ref.read(tarifariosServiceProvider).eliminarRango(tarifario.id, rango.id);
      await _cargarTarifarios();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(rango.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    // Catálogo administrable (ver segmentosComercialesProvider) — para
    // mostrar el nombre del segmento de cada tarifario.
    final segmentosComerciales = ref.watch(segmentosComercialesProvider).valueOrNull ?? const <SegmentoComercialDto>[];
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
          if (_cargandoProveedores)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_proveedores.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('Da de alta un proveedor primero, en "Proveedores".')),
            )
          else ...[
            DropdownButtonFormField<String>(
              initialValue: _proveedorId,
              decoration: const InputDecoration(labelText: 'Proveedor'),
              items: _proveedores.map((p) => DropdownMenuItem(value: p.id, child: Text(p.nombre))).toList(),
              onChanged: _cambiarProveedor,
            ),
            const SizedBox(height: 12),
            // Obligatoria: el precio depende de la cuenta puntual, no solo
            // del proveedor (dos cuentas del mismo proveedor pueden tener
            // condiciones negociadas distintas — ver Tarifario.CuentaId).
            if (_cuentasDelProveedor.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text('Este proveedor todavía no tiene cuentas — da de alta una en "Proveedores".'),
              )
            else
              DropdownButtonFormField<String>(
                initialValue: _cuentaId,
                decoration: const InputDecoration(labelText: 'Cuenta'),
                items: _cuentasDelProveedor.map((c) => DropdownMenuItem(value: c.id, child: Text(c.alias))).toList(),
                onChanged: (valor) {
                  setState(() => _cuentaId = valor);
                  _cargarTarifarios();
                },
              ),
            const SizedBox(height: 16),
            if (_cuentaId == null)
              const SizedBox.shrink()
            else if (_cargandoTarifarios)
              const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
            else if (_tarifarios.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: Text('Esta cuenta todavía no tiene tarifarios.')),
              )
            else
              for (final tarifario in _tarifarios) _tarjetaTarifario(context, tarifario, segmentosComerciales),
          ],
        ],
      ),
      floatingActionButton: _cuentaId == null
          ? null
          : FloatingActionButton.extended(
              onPressed: _abrirAlta,
              icon: const Icon(Icons.add),
              label: const Text('Nuevo tarifario'),
            ),
    );
  }

  Widget _tarjetaTarifario(
      BuildContext context, TarifarioDto tarifario, List<SegmentoComercialDto> segmentosComerciales) {
    final procesando = _procesando.contains(tarifario.id);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(tarifario.nombre, style: Theme.of(context).textTheme.titleMedium),
                      Text(
                        'Vigente desde ${_formatoFecha.format(tarifario.vigenciaInicio)}'
                        '${tarifario.vigenciaFin != null ? ' hasta ${_formatoFecha.format(tarifario.vigenciaFin!)}' : ''}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      if (tarifario.porcentajeMargen != null)
                        Text(
                          'Margen: ${tarifario.porcentajeMargen}% sobre el costo del proveedor (fuera de los rangos de abajo)',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Chip(label: Text(tarifario.etiquetaTipo(segmentosComerciales)), visualDensity: VisualDensity.compact),
                    const SizedBox(height: 4),
                    Chip(
                      label: Text(tarifario.activo ? 'Activo' : 'Inactivo'),
                      backgroundColor:
                          (tarifario.activo ? Colors.green : Theme.of(context).colorScheme.error).withValues(alpha: 0.15),
                      labelStyle:
                          TextStyle(color: tarifario.activo ? Colors.green : Theme.of(context).colorScheme.error),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: procesando ? null : () => _editar(tarifario),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: procesando ? null : () => _cambiarEstado(tarifario),
                  icon: procesando
                      ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(tarifario.activo ? Icons.block_outlined : Icons.check_circle_outline, size: 18),
                  label: Text(tarifario.activo ? 'Desactivar' : 'Reactivar'),
                ),
              ],
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Rangos de peso (${tarifario.rangos.length})'),
              children: [
                for (final rango in tarifario.rangos) _filaRango(context, tarifario, rango),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _agregarRango(tarifario),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Agregar rango'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _filaRango(BuildContext context, TarifarioDto tarifario, RangoTarifaDto rango) {
    final procesando = _procesando.contains(rango.id);
    final cobertura = [
      if (rango.origen != null) 'Origen: ${rango.origen}',
      if (rango.destino != null) 'Destino: ${rango.destino}',
    ].join(' · ');

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${rango.pesoDesdeKg} – ${rango.pesoHastaKg} kg · \$${rango.precio}'),
                if (cobertura.isNotEmpty)
                  Text(cobertura, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          IconButton(
            onPressed: procesando ? null : () => _editarRango(tarifario, rango),
            icon: const Icon(Icons.edit_outlined, size: 18),
            tooltip: 'Editar rango',
          ),
          IconButton(
            onPressed: procesando ? null : () => _eliminarRango(tarifario, rango),
            icon: procesando
                ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.delete_outline, size: 18),
            tooltip: 'Quitar rango',
          ),
        ],
      ),
    );
  }
}

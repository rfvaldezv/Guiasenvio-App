import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor.dart';
import '../../services/proveedores_service.dart';
import 'actualizar_credenciales_cuenta_dialog.dart';
import 'alta_cuenta_dialog.dart';
import 'alta_proveedor_dialog.dart';
import 'editar_cuenta_dialog.dart';
import 'editar_proveedor_dialog.dart';

/// Pantalla exclusiva de Administrador: catálogo de proveedores/paqueterías
/// (ProveedoresController) y, dentro de cada uno, sus cuentas contratadas.
/// Esta es la base para poder cotizar y generar guías — un tarifario
/// siempre pertenece a un proveedor, y una guía siempre se genera contra
/// una cuenta puntual.
class ProveedoresPage extends ConsumerStatefulWidget {
  const ProveedoresPage({super.key});

  @override
  ConsumerState<ProveedoresPage> createState() => _ProveedoresPageState();
}

class _ProveedoresPageState extends ConsumerState<ProveedoresPage> {
  bool _incluirInactivos = false;
  bool _cargando = true;
  String? _mensajeError;
  List<ProveedorDto> _proveedores = [];
  final Set<String> _procesando = {};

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
      final proveedores = await ref.read(proveedoresServiceProvider).listar(soloActivos: !_incluirInactivos);
      if (mounted) setState(() => _proveedores = proveedores);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _abrirAlta() async {
    final nuevo = await showDialog<ProveedorDto>(
      context: context,
      builder: (_) => const AltaProveedorDialog(),
    );
    if (nuevo == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${nuevo.nombre} se dio de alta.')),
      );
    }
    _cargar();
  }

  Future<void> _editar(ProveedorDto proveedor) async {
    final actualizado = await showDialog<ProveedorDto>(
      context: context,
      builder: (_) => EditarProveedorDialog(proveedor: proveedor),
    );
    if (actualizado == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Datos actualizados.')));
    }
    _cargar();
  }

  Future<void> _cambiarEstado(ProveedorDto proveedor) async {
    setState(() => _procesando.add(proveedor.id));
    try {
      if (proveedor.activo) {
        await ref.read(proveedoresServiceProvider).desactivar(proveedor.id);
      } else {
        await ref.read(proveedoresServiceProvider).reactivar(proveedor.id);
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(proveedor.id));
    }
  }

  /// Ver Proveedor.SoportaRecoleccion en el backend — prende/apaga si este
  /// proveedor ofrece "solicitar recolección a domicilio" al generar una
  /// guía. Independiente de si el adapter ya tiene la llamada real
  /// implementada (por ahora ninguno la tiene): mientras tanto, la guía solo
  /// registra la intención (ver Guia.RecoleccionSolicitada).
  Future<void> _alternarSoportaRecoleccion(ProveedorDto proveedor) async {
    setState(() => _procesando.add(proveedor.id));
    try {
      await ref
          .read(proveedoresServiceProvider)
          .establecerSoportaRecoleccion(proveedor.id, !proveedor.soportaRecoleccion);
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(proveedor.id));
    }
  }

  /// Ver Proveedor.FactorVolumetrico en el backend: divisor del peso
  /// volumétrico (largo × ancho × alto / factor). Solo afecta cotizaciones
  /// nuevas.
  Future<void> _editarFactorVolumetrico(ProveedorDto proveedor) async {
    final controller = TextEditingController(text: proveedor.factorVolumetrico.toString());
    final formKey = GlobalKey<FormState>();
    final factor = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Factor volumétrico — ${proveedor.nombre}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Factor',
              helperText: 'Peso volumétrico = largo × ancho × alto (cm) / factor. Estándar nacional: 5000.',
              helperMaxLines: 2,
            ),
            validator: (v) {
              final n = int.tryParse((v ?? '').trim());
              if (n == null) return 'Captura un número entero.';
              if (n < 1000 || n > 10000) return 'Debe estar entre 1000 y 10000.';
              return null;
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(dialogContext).pop(int.parse(controller.text.trim()));
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (factor == null || factor == proveedor.factorVolumetrico) return;

    setState(() => _procesando.add(proveedor.id));
    try {
      await ref.read(proveedoresServiceProvider).establecerFactorVolumetrico(proveedor.id, factor);
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(proveedor.id));
    }
  }

  Future<void> _agregarCuenta(ProveedorDto proveedor) async {
    final nueva = await showDialog<CuentaDto>(
      context: context,
      builder: (_) => AltaCuentaDialog(proveedorId: proveedor.id),
    );
    if (nueva == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cuenta "${nueva.alias}" agregada a ${proveedor.nombre}.')),
      );
    }
    _cargar();
  }

  Future<void> _editarCuenta(ProveedorDto proveedor, CuentaDto cuenta) async {
    final actualizada = await showDialog<CuentaDto>(
      context: context,
      builder: (_) => EditarCuentaDialog(proveedorId: proveedor.id, cuenta: cuenta),
    );
    if (actualizada == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cuenta actualizada.')));
    }
    _cargar();
  }

  Future<void> _actualizarCredencialesCuenta(ProveedorDto proveedor, CuentaDto cuenta) async {
    final actualizada = await showDialog<CuentaDto>(
      context: context,
      builder: (_) => ActualizarCredencialesCuentaDialog(proveedorId: proveedor.id, cuenta: cuenta),
    );
    if (actualizada == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Credenciales actualizadas.')));
    }
    _cargar();
  }

  Future<void> _cambiarEstadoCuenta(ProveedorDto proveedor, CuentaDto cuenta) async {
    setState(() => _procesando.add(cuenta.id));
    try {
      if (cuenta.activa) {
        await ref.read(proveedoresServiceProvider).desactivarCuenta(proveedor.id, cuenta.id);
      } else {
        await ref.read(proveedoresServiceProvider).reactivarCuenta(proveedor.id, cuenta.id);
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(cuenta.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
          SwitchListTile(
            value: _incluirInactivos,
            onChanged: (valor) {
              setState(() => _incluirInactivos = valor);
              _cargar();
            },
            contentPadding: EdgeInsets.zero,
            title: const Text('Incluir proveedores inactivos'),
          ),
          const SizedBox(height: 8),
          if (_cargando)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_proveedores.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('Todavía no hay proveedores registrados.')),
            )
          else
            for (final proveedor in _proveedores) _tarjetaProveedor(context, proveedor),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirAlta,
        icon: const Icon(Icons.add_business_outlined),
        label: const Text('Nuevo proveedor'),
      ),
    );
  }

  Widget _tarjetaProveedor(BuildContext context, ProveedorDto proveedor) {
    final procesando = _procesando.contains(proveedor.id);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(child: Text(proveedor.nombre.trim().isNotEmpty ? proveedor.nombre.trim()[0].toUpperCase() : '?')),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(proveedor.nombre, style: Theme.of(context).textTheme.titleMedium),
                      Text(proveedor.codigo, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Chip(label: Text(proveedor.tipoIntegracion.etiqueta), visualDensity: VisualDensity.compact),
                    const SizedBox(height: 4),
                    Chip(
                      label: Text(proveedor.activo ? 'Activo' : 'Inactivo'),
                      backgroundColor:
                          (proveedor.activo ? Colors.green : Theme.of(context).colorScheme.error).withValues(alpha: 0.15),
                      labelStyle:
                          TextStyle(color: proveedor.activo ? Colors.green : Theme.of(context).colorScheme.error),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              value: proveedor.soportaRecoleccion,
              onChanged: procesando ? null : (_) => _alternarSoportaRecoleccion(proveedor),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Solicitar recolección a domicilio'),
              subtitle: const Text('Muestra la opción al vendedor al generar una guía con este proveedor.'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.view_in_ar_outlined),
              title: Text('Factor volumétrico: ${proveedor.factorVolumetrico}'),
              subtitle: const Text('Se cobra el mayor entre peso real y (largo × ancho × alto) / factor.'),
              trailing: IconButton(
                tooltip: 'Cambiar factor',
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: procesando ? null : () => _editarFactorVolumetrico(proveedor),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: procesando ? null : () => _editar(proveedor),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: procesando ? null : () => _cambiarEstado(proveedor),
                  icon: procesando
                      ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(proveedor.activo ? Icons.block_outlined : Icons.check_circle_outline, size: 18),
                  label: Text(proveedor.activo ? 'Desactivar' : 'Reactivar'),
                ),
              ],
            ),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Cuentas (${proveedor.cuentas.length})'),
              children: [
                for (final cuenta in proveedor.cuentas) _filaCuenta(context, proveedor, cuenta),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _agregarCuenta(proveedor),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Agregar cuenta'),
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

  /// Ver Cuenta.ModoCosteo en el backend — de dónde sale el costo al cotizar.
  Future<void> _cambiarModoCosteo(ProveedorDto proveedor, CuentaDto cuenta, ModoCosteo modo) async {
    if (modo == cuenta.modoCosteo) return;
    setState(() => _procesando.add(cuenta.id));
    try {
      await ref.read(proveedoresServiceProvider).establecerModoCosteo(proveedor.id, cuenta.id, modo);
      await _cargar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${cuenta.alias}: ${modo.etiqueta}.')));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(cuenta.id));
    }
  }

  /// Renglón de una cuenta: nombre + acciones arriba, y abajo los chips de
  /// estado en un Wrap para que en celular se acomoden en varias líneas en
  /// vez de aplastar el nombre (antes todo iba en una sola Row).
  Widget _filaCuenta(BuildContext context, ProveedorDto proveedor, CuentaDto cuenta) {
    final procesando = _procesando.contains(cuenta.id);
    final tema = Theme.of(context);
    final esMatriz = cuenta.modoCosteo != ModoCosteo.api;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
      decoration: BoxDecoration(
        border: Border.all(color: tema.dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cuenta.alias, style: tema.textTheme.titleSmall, overflow: TextOverflow.ellipsis),
                    Text('No. ${cuenta.numeroCuenta}', style: tema.textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              IconButton(
                onPressed: procesando ? null : () => _editarCuenta(proveedor, cuenta),
                icon: const Icon(Icons.edit_outlined, size: 20),
                tooltip: 'Editar cuenta',
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                onPressed: procesando ? null : () => _actualizarCredencialesCuenta(proveedor, cuenta),
                icon: const Icon(Icons.key_outlined, size: 20),
                tooltip: cuenta.tieneCredenciales ? 'Reemplazar credenciales' : 'Configurar credenciales',
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                onPressed: procesando ? null : () => _cambiarEstadoCuenta(proveedor, cuenta),
                icon: procesando
                    ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(cuenta.activa ? Icons.block_outlined : Icons.check_circle_outline, size: 20),
                tooltip: cuenta.activa ? 'Desactivar cuenta' : 'Reactivar cuenta',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              // Modo de costeo: se toca para cambiarlo (menú con descripción).
              PopupMenuButton<ModoCosteo>(
                enabled: !procesando,
                tooltip: 'Cambiar modo de costeo',
                initialValue: cuenta.modoCosteo,
                onSelected: (modo) => _cambiarModoCosteo(proveedor, cuenta, modo),
                itemBuilder: (_) => [
                  for (final modo in ModoCosteo.values)
                    PopupMenuItem(
                      value: modo,
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(modo.etiqueta),
                        subtitle: Text(modo.descripcion),
                      ),
                    ),
                ],
                child: Chip(
                  avatar: Icon(esMatriz ? Icons.grid_on_outlined : Icons.cloud_outlined, size: 16),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [Text(cuenta.modoCosteo.etiqueta), const Icon(Icons.arrow_drop_down, size: 18)],
                  ),
                  backgroundColor: esMatriz ? tema.colorScheme.primary.withValues(alpha: 0.10) : null,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              Chip(
                label: Text(cuenta.activa ? 'Activa' : 'Inactiva'),
                backgroundColor: (cuenta.activa ? Colors.green : tema.colorScheme.error).withValues(alpha: 0.15),
                labelStyle: TextStyle(color: cuenta.activa ? Colors.green : tema.colorScheme.error),
                visualDensity: VisualDensity.compact,
              ),
              Chip(
                label: Text(cuenta.tieneCredenciales ? 'Credenciales OK' : 'Credenciales pendientes'),
                backgroundColor: (cuenta.tieneCredenciales ? Colors.green : Colors.orange).withValues(alpha: 0.15),
                labelStyle: TextStyle(color: cuenta.tieneCredenciales ? Colors.green : Colors.orange),
                visualDensity: VisualDensity.compact,
              ),
              ActionChip(
                avatar: const Icon(Icons.table_chart_outlined, size: 16),
                label: const Text('Matriz de costos'),
                onPressed: () => context.push('/admin/costeo?cuentaId=${cuenta.id}'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

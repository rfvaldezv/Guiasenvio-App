import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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

  Widget _filaCuenta(BuildContext context, ProveedorDto proveedor, CuentaDto cuenta) {
    final procesando = _procesando.contains(cuenta.id);

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(cuenta.alias, style: Theme.of(context).textTheme.bodyMedium),
                Text(cuenta.numeroCuenta, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
          Chip(
            label: Text(cuenta.activa ? 'Activa' : 'Inactiva'),
            backgroundColor: (cuenta.activa ? Colors.green : Theme.of(context).colorScheme.error).withValues(alpha: 0.15),
            labelStyle: TextStyle(color: cuenta.activa ? Colors.green : Theme.of(context).colorScheme.error),
            visualDensity: VisualDensity.compact,
          ),
          const SizedBox(width: 4),
          Chip(
            label: Text(cuenta.tieneCredenciales ? 'Credenciales configuradas' : 'Credenciales pendientes'),
            backgroundColor:
                (cuenta.tieneCredenciales ? Colors.green : Colors.orange).withValues(alpha: 0.15),
            labelStyle: TextStyle(color: cuenta.tieneCredenciales ? Colors.green : Colors.orange),
            visualDensity: VisualDensity.compact,
          ),
          IconButton(
            onPressed: procesando ? null : () => _editarCuenta(proveedor, cuenta),
            icon: const Icon(Icons.edit_outlined, size: 18),
            tooltip: 'Editar cuenta',
          ),
          IconButton(
            onPressed: procesando ? null : () => _actualizarCredencialesCuenta(proveedor, cuenta),
            icon: const Icon(Icons.key_outlined, size: 18),
            tooltip: cuenta.tieneCredenciales ? 'Reemplazar credenciales' : 'Configurar credenciales',
          ),
          IconButton(
            onPressed: procesando ? null : () => _cambiarEstadoCuenta(proveedor, cuenta),
            icon: procesando
                ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : Icon(cuenta.activa ? Icons.block_outlined : Icons.check_circle_outline, size: 18),
            tooltip: cuenta.activa ? 'Desactivar cuenta' : 'Reactivar cuenta',
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor.dart';
import '../../services/proveedores_service.dart';

/// Diálogo para editar el alias y número de una cuenta ya existente — nunca
/// activa/inactiva, que tiene su propia acción en "Proveedores" (ver
/// ProveedoresController.ActualizarCuenta). Al confirmarse, hace pop con el
/// [CuentaDto] actualizado; si se cancela, hace pop con null.
class EditarCuentaDialog extends ConsumerStatefulWidget {
  const EditarCuentaDialog({super.key, required this.proveedorId, required this.cuenta});

  final String proveedorId;
  final CuentaDto cuenta;

  @override
  ConsumerState<EditarCuentaDialog> createState() => _EditarCuentaDialogState();
}

class _EditarCuentaDialogState extends ConsumerState<EditarCuentaDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _aliasController = TextEditingController(text: widget.cuenta.alias);
  late final _numeroCuentaController = TextEditingController(text: widget.cuenta.numeroCuenta);
  bool _guardando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _aliasController.dispose();
    _numeroCuentaController.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final actualizada = await ref.read(proveedoresServiceProvider).actualizarCuenta(
            widget.proveedorId,
            widget.cuenta.id,
            ActualizarCuentaRequest(
              alias: _aliasController.text.trim(),
              numeroCuenta: _numeroCuentaController.text.trim(),
            ),
          );
      if (mounted) Navigator.of(context).pop(actualizada);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar cuenta'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 380,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_mensajeError != null) ...[
                  ErrorBanner(mensaje: _mensajeError!),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _aliasController,
                  decoration: const InputDecoration(labelText: 'Alias'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _numeroCuentaController,
                  decoration: const InputDecoration(labelText: 'Número de cuenta'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: _guardando
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Guardar'),
        ),
      ],
    );
  }
}

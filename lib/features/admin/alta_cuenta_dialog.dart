import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor.dart';
import '../../services/proveedores_service.dart';

/// Diálogo de alta de una cuenta contratada con un proveedor
/// (ProveedoresController.AgregarCuenta). Al confirmarse, hace pop con el
/// [CuentaDto] recién creado; si se cancela, hace pop con null.
class AltaCuentaDialog extends ConsumerStatefulWidget {
  const AltaCuentaDialog({super.key, required this.proveedorId});

  final String proveedorId;

  @override
  ConsumerState<AltaCuentaDialog> createState() => _AltaCuentaDialogState();
}

class _AltaCuentaDialogState extends ConsumerState<AltaCuentaDialog> {
  final _formKey = GlobalKey<FormState>();
  final _aliasController = TextEditingController();
  final _numeroCuentaController = TextEditingController();
  final _credencialesController = TextEditingController();
  bool _registrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _aliasController.dispose();
    _numeroCuentaController.dispose();
    _credencialesController.dispose();
    super.dispose();
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final nueva = await ref.read(proveedoresServiceProvider).agregarCuenta(
            widget.proveedorId,
            AgregarCuentaRequest(
              alias: _aliasController.text.trim(),
              numeroCuenta: _numeroCuentaController.text.trim(),
              credencialesReferencia:
                  _credencialesController.text.trim().isEmpty ? null : _credencialesController.text.trim(),
            ),
          );
      if (mounted) Navigator.of(context).pop(nueva);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _registrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nueva cuenta'),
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
                  decoration: const InputDecoration(labelText: 'Alias (p. ej. "FedEx - Sucursal Centro")'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _numeroCuentaController,
                  decoration: const InputDecoration(labelText: 'Número de cuenta'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _credencialesController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Credenciales (opcional)',
                    helperText: 'JSON con las llaves que pida el adapter de este proveedor — ver README.',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _registrando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _registrando ? null : _registrar,
          child: _registrando
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Registrar'),
        ),
      ],
    );
  }
}

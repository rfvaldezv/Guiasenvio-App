import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor_gasto.dart';
import '../../services/proveedores_gasto_service.dart';

/// Diálogo de alta de un proveedor de gasto (renta, insumos, servicios —
/// el lado de cuentas por pagar de la empresa, ver
/// ProveedoresGastoController.RegistrarProveedor). Al confirmarse, hace pop
/// con el [ProveedorGastoDto] recién creado; si se cancela, hace pop con null.
class AltaProveedorGastoDialog extends ConsumerStatefulWidget {
  const AltaProveedorGastoDialog({super.key});

  @override
  ConsumerState<AltaProveedorGastoDialog> createState() => _AltaProveedorGastoDialogState();
}

class _AltaProveedorGastoDialogState extends ConsumerState<AltaProveedorGastoDialog> {
  final _formKey = GlobalKey<FormState>();
  final _razonSocialController = TextEditingController();
  final _rfcController = TextEditingController();
  final _contactoController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _emailController = TextEditingController();
  bool _registrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _razonSocialController.dispose();
    _rfcController.dispose();
    _contactoController.dispose();
    _telefonoController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final nuevo = await ref.read(proveedoresGastoServiceProvider).registrarProveedor(
            RegistrarProveedorGastoRequest(
              razonSocial: _razonSocialController.text.trim(),
              rfc: _rfcController.text.trim().isEmpty ? null : _rfcController.text.trim(),
              contacto: _contactoController.text.trim().isEmpty ? null : _contactoController.text.trim(),
              telefono: _telefonoController.text.trim().isEmpty ? null : _telefonoController.text.trim(),
              email: _emailController.text.trim().isEmpty ? null : _emailController.text.trim(),
            ),
          );
      if (mounted) Navigator.of(context).pop(nuevo);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _registrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Nuevo proveedor de gasto'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 420,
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
                  controller: _razonSocialController,
                  decoration: const InputDecoration(labelText: 'Razón social'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rfcController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'RFC (opcional)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _contactoController,
                  decoration: const InputDecoration(labelText: 'Contacto (opcional)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _telefonoController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Teléfono (opcional)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Email (opcional)'),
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

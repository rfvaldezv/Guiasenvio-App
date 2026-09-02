import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor_gasto.dart';
import '../../services/proveedores_gasto_service.dart';

/// Diálogo para editar los datos capturados en el alta de un proveedor de
/// gasto ya existente — nunca activo/inactivo, que tiene su propia acción
/// en la pantalla (ver ProveedoresGastoController.ActualizarProveedor). Al
/// confirmarse, hace pop con el [ProveedorGastoDto] actualizado; si se
/// cancela, hace pop con null.
class EditarProveedorGastoDialog extends ConsumerStatefulWidget {
  const EditarProveedorGastoDialog({super.key, required this.proveedor});

  final ProveedorGastoDto proveedor;

  @override
  ConsumerState<EditarProveedorGastoDialog> createState() => _EditarProveedorGastoDialogState();
}

class _EditarProveedorGastoDialogState extends ConsumerState<EditarProveedorGastoDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _razonSocialController = TextEditingController(text: widget.proveedor.razonSocial);
  late final _rfcController = TextEditingController(text: widget.proveedor.rfc ?? '');
  late final _contactoController = TextEditingController(text: widget.proveedor.contacto ?? '');
  late final _telefonoController = TextEditingController(text: widget.proveedor.telefono ?? '');
  late final _emailController = TextEditingController(text: widget.proveedor.email ?? '');
  bool _guardando = false;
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

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final actualizado = await ref.read(proveedoresGastoServiceProvider).actualizarProveedor(
            widget.proveedor.id,
            RegistrarProveedorGastoRequest(
              razonSocial: _razonSocialController.text.trim(),
              rfc: _rfcController.text.trim().isEmpty ? null : _rfcController.text.trim(),
              contacto: _contactoController.text.trim().isEmpty ? null : _contactoController.text.trim(),
              telefono: _telefonoController.text.trim().isEmpty ? null : _telefonoController.text.trim(),
              email: _emailController.text.trim().isEmpty ? null : _emailController.text.trim(),
            ),
          );
      if (mounted) Navigator.of(context).pop(actualizado);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar proveedor de gasto'),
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

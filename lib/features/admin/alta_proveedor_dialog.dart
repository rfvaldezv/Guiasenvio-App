import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor.dart';
import '../../services/proveedores_service.dart';

/// Diálogo de alta de un proveedor/paquetería (ProveedoresController.Registrar).
/// Al confirmarse, hace pop con el [ProveedorDto] recién creado; si se
/// cancela, hace pop con null.
class AltaProveedorDialog extends ConsumerStatefulWidget {
  const AltaProveedorDialog({super.key});

  @override
  ConsumerState<AltaProveedorDialog> createState() => _AltaProveedorDialogState();
}

class _AltaProveedorDialogState extends ConsumerState<AltaProveedorDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nombreController = TextEditingController();
  final _codigoController = TextEditingController();
  TipoIntegracionProveedor _tipoIntegracion = TipoIntegracionProveedor.apiDirecta;
  bool _registrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _nombreController.dispose();
    _codigoController.dispose();
    super.dispose();
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final nuevo = await ref.read(proveedoresServiceProvider).registrar(
            RegistrarProveedorRequest(
              nombre: _nombreController.text.trim(),
              codigo: _codigoController.text.trim(),
              tipoIntegracion: _tipoIntegracion,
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
      title: const Text('Nuevo proveedor'),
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
                  controller: _nombreController,
                  decoration: const InputDecoration(labelText: 'Nombre (p. ej. FedEx, DHL, Estafeta)'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _codigoController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Código corto (p. ej. FEDEX)'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<TipoIntegracionProveedor>(
                  initialValue: _tipoIntegracion,
                  decoration: const InputDecoration(labelText: 'Tipo de integración'),
                  items: TipoIntegracionProveedor.values
                      .map((t) => DropdownMenuItem(value: t, child: Text(t.etiqueta)))
                      .toList(),
                  onChanged: (valor) => setState(() => _tipoIntegracion = valor ?? _tipoIntegracion),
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

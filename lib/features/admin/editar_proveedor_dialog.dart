import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor.dart';
import '../../services/proveedores_service.dart';

/// Diálogo para editar los datos capturados en el alta de un proveedor ya
/// existente — nunca activo/inactivo, que tiene sus propias acciones en
/// "Proveedores" (ver ProveedoresController.Actualizar). Al confirmarse,
/// hace pop con el [ProveedorDto] actualizado; si se cancela, hace pop con null.
class EditarProveedorDialog extends ConsumerStatefulWidget {
  const EditarProveedorDialog({super.key, required this.proveedor});

  final ProveedorDto proveedor;

  @override
  ConsumerState<EditarProveedorDialog> createState() => _EditarProveedorDialogState();
}

class _EditarProveedorDialogState extends ConsumerState<EditarProveedorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _nombreController = TextEditingController(text: widget.proveedor.nombre);
  late final _codigoController = TextEditingController(text: widget.proveedor.codigo);
  late TipoIntegracionProveedor _tipoIntegracion = widget.proveedor.tipoIntegracion;
  bool _guardando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _nombreController.dispose();
    _codigoController.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final actualizado = await ref.read(proveedoresServiceProvider).actualizar(
            widget.proveedor.id,
            ActualizarProveedorRequest(
              nombre: _nombreController.text.trim(),
              codigo: _codigoController.text.trim(),
              tipoIntegracion: _tipoIntegracion,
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
      title: const Text('Editar proveedor'),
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
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _codigoController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Código corto'),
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

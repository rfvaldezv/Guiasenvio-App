import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor.dart';
import '../../services/proveedores_service.dart';

/// Diálogo para capturar/reemplazar las credenciales de proveedor de una
/// cuenta (ver ProveedoresController.ActualizarCredencialesCuenta). El campo
/// siempre empieza vacío — las credenciales nunca se regresan en texto plano,
/// solo la bandera [CuentaDto.tieneCredenciales] — así que este es el único
/// lugar para corregirlas una vez guardadas. Al confirmarse, hace pop con el
/// [CuentaDto] actualizado; si se cancela, hace pop con null.
class ActualizarCredencialesCuentaDialog extends ConsumerStatefulWidget {
  const ActualizarCredencialesCuentaDialog({super.key, required this.proveedorId, required this.cuenta});

  final String proveedorId;
  final CuentaDto cuenta;

  @override
  ConsumerState<ActualizarCredencialesCuentaDialog> createState() => _ActualizarCredencialesCuentaDialogState();
}

class _ActualizarCredencialesCuentaDialogState extends ConsumerState<ActualizarCredencialesCuentaDialog> {
  final _formKey = GlobalKey<FormState>();
  final _credencialesController = TextEditingController();
  bool _guardando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _credencialesController.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final actualizada = await ref.read(proveedoresServiceProvider).actualizarCredencialesCuenta(
            widget.proveedorId,
            widget.cuenta.id,
            ActualizarCredencialesCuentaRequest(credencialesReferencia: _credencialesController.text.trim()),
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
      title: Text(widget.cuenta.tieneCredenciales ? 'Reemplazar credenciales' : 'Configurar credenciales'),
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
                Text(
                  widget.cuenta.tieneCredenciales
                      ? 'Esta cuenta ya tiene credenciales configuradas. Lo que captures aquí las reemplaza — no se muestran las anteriores.'
                      : 'Esta cuenta todavía no tiene credenciales configuradas.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _credencialesController,
                  maxLines: 4,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Credenciales',
                    helperText: 'JSON con las llaves que pida el adapter de este proveedor — ver README.',
                    alignLabelWithHint: true,
                  ),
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

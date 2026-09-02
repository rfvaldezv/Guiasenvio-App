import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/conciliacion.dart';
import '../../services/conciliaciones_service.dart';

/// Diálogo para agregar un renglón del soporte del proveedor a una
/// conciliación abierta (ConciliacionesController.AgregarDetalle) — el
/// sistema cruza el número de guía contra su costo real y calcula la
/// diferencia. Al confirmarse, hace pop con el [ConciliacionDetalleDto]
/// recién creado; si se cancela, hace pop con null.
class AgregarDetalleConciliacionDialog extends ConsumerStatefulWidget {
  const AgregarDetalleConciliacionDialog({super.key, required this.conciliacionId});

  final String conciliacionId;

  @override
  ConsumerState<AgregarDetalleConciliacionDialog> createState() => _AgregarDetalleConciliacionDialogState();
}

class _AgregarDetalleConciliacionDialogState extends ConsumerState<AgregarDetalleConciliacionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _numeroGuiaController = TextEditingController();
  final _costoController = TextEditingController();
  final _observacionController = TextEditingController();
  bool _registrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _numeroGuiaController.dispose();
    _costoController.dispose();
    _observacionController.dispose();
    super.dispose();
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final nuevo = await ref.read(conciliacionesServiceProvider).agregarDetalle(
            widget.conciliacionId,
            _numeroGuiaController.text.trim(),
            double.parse(_costoController.text.trim()),
            observacion: _observacionController.text.trim().isEmpty ? null : _observacionController.text.trim(),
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
      title: const Text('Agregar detalle'),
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
                  controller: _numeroGuiaController,
                  decoration: const InputDecoration(labelText: 'Número de guía del proveedor'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _costoController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*$'))],
                  decoration: const InputDecoration(labelText: 'Costo según el proveedor'),
                  validator: (v) => (v == null || double.tryParse(v.trim()) == null) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _observacionController,
                  decoration: const InputDecoration(labelText: 'Observación (opcional)'),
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
              : const Text('Agregar'),
        ),
      ],
    );
  }
}

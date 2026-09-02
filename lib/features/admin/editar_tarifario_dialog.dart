import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/tarifario.dart';
import '../../services/tarifarios_service.dart';

/// Diálogo para editar el nombre de un tarifario ya existente — a quién
/// pertenece (cliente/grupo/mostrador/predeterminado) y el proveedor no
/// cambian después de creado (ver Tarifario.ActualizarNombre, en el
/// dominio). Al confirmarse, hace pop con el [TarifarioDto] actualizado; si
/// se cancela, hace pop con null.
class EditarTarifarioDialog extends ConsumerStatefulWidget {
  const EditarTarifarioDialog({super.key, required this.tarifario});

  final TarifarioDto tarifario;

  @override
  ConsumerState<EditarTarifarioDialog> createState() => _EditarTarifarioDialogState();
}

class _EditarTarifarioDialogState extends ConsumerState<EditarTarifarioDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _nombreController = TextEditingController(text: widget.tarifario.nombre);
  late final _porcentajeMargenController =
      TextEditingController(text: widget.tarifario.porcentajeMargen?.toString() ?? '');
  bool _guardando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _nombreController.dispose();
    _porcentajeMargenController.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final actualizado = await ref.read(tarifariosServiceProvider).actualizar(
            widget.tarifario.id,
            ActualizarTarifarioRequest(
              nombre: _nombreController.text.trim(),
              porcentajeMargen: _porcentajeMargenController.text.trim().isEmpty
                  ? null
                  : double.parse(_porcentajeMargenController.text.trim()),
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
      title: const Text('Editar tarifario'),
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
                  controller: _nombreController,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _porcentajeMargenController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Porcentaje de margen (opcional)',
                    helperText: 'Se suma al costo del proveedor cuando el envío no cae en ningún rango capturado. Déjalo vacío para quitarlo.',
                    helperMaxLines: 2,
                    suffixText: '%',
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final valor = double.tryParse(v.trim());
                    if (valor == null) return 'Debe ser un número.';
                    if (valor < 0) return 'No puede ser negativo.';
                    return null;
                  },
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

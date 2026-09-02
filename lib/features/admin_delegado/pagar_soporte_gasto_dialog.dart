import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor_gasto.dart';
import '../../services/proveedores_gasto_service.dart';

/// Diálogo para marcar como pagado un soporte de gasto ya Aprobado
/// (ProveedoresGastoController.PagarSoporte) — este comando registra un
/// pago ya hecho, no lo dispara. Al confirmarse, hace pop con el
/// [SoporteGastoDto] actualizado; si se cancela, hace pop con null.
class PagarSoporteGastoDialog extends ConsumerStatefulWidget {
  const PagarSoporteGastoDialog({super.key, required this.soporte});

  final SoporteGastoDto soporte;

  @override
  ConsumerState<PagarSoporteGastoDialog> createState() => _PagarSoporteGastoDialogState();
}

class _PagarSoporteGastoDialogState extends ConsumerState<PagarSoporteGastoDialog> {
  final _referenciaController = TextEditingController();
  bool _procesando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _referenciaController.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    setState(() {
      _procesando = true;
      _mensajeError = null;
    });
    try {
      final actualizado = await ref.read(proveedoresGastoServiceProvider).pagarSoporte(
            widget.soporte.id,
            referenciaPago: _referenciaController.text.trim().isEmpty ? null : _referenciaController.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(actualizado);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Marcar como pagado'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_mensajeError != null) ...[
              ErrorBanner(mensaje: _mensajeError!),
              const SizedBox(height: 12),
            ],
            Text('${widget.soporte.concepto} · ${widget.soporte.categoria}'),
            const SizedBox(height: 12),
            TextField(
              controller: _referenciaController,
              decoration: const InputDecoration(labelText: 'Referencia de pago (folio, opcional)'),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _procesando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _procesando ? null : _confirmar,
          child: _procesando
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Marcar pagado'),
        ),
      ],
    );
  }
}

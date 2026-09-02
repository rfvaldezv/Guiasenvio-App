import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor_gasto.dart';
import '../../services/proveedores_gasto_service.dart';

/// Diálogo compartido para aprobar o rechazar un soporte de gasto Pendiente
/// (ProveedoresGastoController.AprobarSoporte/RechazarSoporte) — solo
/// cambia el verbo y qué endpoint llama según [aprobar]. Al confirmarse,
/// hace pop con el [SoporteGastoDto] actualizado; si se cancela, hace pop
/// con null.
class AuditarSoporteGastoDialog extends ConsumerStatefulWidget {
  const AuditarSoporteGastoDialog({super.key, required this.soporte, required this.aprobar});

  final SoporteGastoDto soporte;
  final bool aprobar;

  @override
  ConsumerState<AuditarSoporteGastoDialog> createState() => _AuditarSoporteGastoDialogState();
}

class _AuditarSoporteGastoDialogState extends ConsumerState<AuditarSoporteGastoDialog> {
  final _comentarioController = TextEditingController();
  bool _procesando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _comentarioController.dispose();
    super.dispose();
  }

  Future<void> _confirmar() async {
    setState(() {
      _procesando = true;
      _mensajeError = null;
    });
    try {
      final comentario = _comentarioController.text.trim().isEmpty ? null : _comentarioController.text.trim();
      final servicio = ref.read(proveedoresGastoServiceProvider);
      final actualizado = widget.aprobar
          ? await servicio.aprobarSoporte(widget.soporte.id, comentario: comentario)
          : await servicio.rechazarSoporte(widget.soporte.id, comentario: comentario);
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
      title: Text(widget.aprobar ? 'Aprobar comprobante' : 'Rechazar comprobante'),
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
              controller: _comentarioController,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Comentario (opcional)'),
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
          style: widget.aprobar ? null : FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error),
          child: _procesando
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(widget.aprobar ? 'Aprobar' : 'Rechazar'),
        ),
      ],
    );
  }
}

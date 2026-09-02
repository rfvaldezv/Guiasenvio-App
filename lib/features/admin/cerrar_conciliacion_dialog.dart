import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/conciliacion.dart';
import '../../services/conciliaciones_service.dart';

/// Diálogo para cerrar una conciliación abierta
/// (ConciliacionesController.Cerrar) — el responsable siempre es quien
/// hace la llamada (se toma del JWT). Al confirmarse, hace pop con la
/// [ConciliacionDto] cerrada (con su estado final: Conciliada o
/// ConDiferencias, según el detalle capturado); si se cancela, hace pop con null.
class CerrarConciliacionDialog extends ConsumerStatefulWidget {
  const CerrarConciliacionDialog({super.key, required this.conciliacion});

  final ConciliacionDto conciliacion;

  @override
  ConsumerState<CerrarConciliacionDialog> createState() => _CerrarConciliacionDialogState();
}

class _CerrarConciliacionDialogState extends ConsumerState<CerrarConciliacionDialog> {
  final _observacionesController = TextEditingController();
  bool _cerrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _observacionesController.dispose();
    super.dispose();
  }

  Future<void> _cerrar() async {
    final miId = ref.read(authControllerProvider).valueOrNull?.usuarioId;
    if (miId == null) {
      setState(() => _mensajeError = 'No se pudo determinar el usuario autenticado.');
      return;
    }

    setState(() {
      _cerrando = true;
      _mensajeError = null;
    });
    try {
      final cerrada = await ref.read(conciliacionesServiceProvider).cerrar(
            widget.conciliacion.id,
            miId,
            observaciones:
                _observacionesController.text.trim().isEmpty ? null : _observacionesController.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(cerrada);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cerrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cerrar conciliación'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 380,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_mensajeError != null) ...[
                ErrorBanner(mensaje: _mensajeError!),
                const SizedBox(height: 12),
              ],
              Text(
                widget.conciliacion.detalles.any((d) => (d.diferencia ?? 0) != 0)
                    ? 'Hay diferencias en el detalle capturado — quedará marcada "Con diferencias".'
                    : 'El detalle capturado cuadra — quedará marcada "Conciliada".',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _observacionesController,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Observaciones (opcional)'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _cerrando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _cerrando ? null : _cerrar,
          child: _cerrando
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Cerrar'),
        ),
      ],
    );
  }
}

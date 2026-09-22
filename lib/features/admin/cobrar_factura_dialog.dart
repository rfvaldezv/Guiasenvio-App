import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/factura.dart';
import '../../models/forma_pago.dart';
import '../../services/facturas_service.dart';

/// Diálogo para registrar el cobro de una factura ya emitida
/// (FacturasController.Cobrar — Fase 3 de "cuenta corriente ampliada /
/// conciliación bancaria"). Al confirmarse, hace pop con la [FacturaDto]
/// actualizada (ya en estado Cobrada); si se cancela, hace pop con null.
/// Mismo patrón que RegistrarAbonoDialog (registrar_abono_dialog.dart).
class CobrarFacturaDialog extends ConsumerStatefulWidget {
  const CobrarFacturaDialog({super.key, required this.factura});

  final FacturaDto factura;

  @override
  ConsumerState<CobrarFacturaDialog> createState() => _CobrarFacturaDialogState();
}

class _CobrarFacturaDialogState extends ConsumerState<CobrarFacturaDialog> {
  final _formKey = GlobalKey<FormState>();
  final _referenciaController = TextEditingController();
  FormaPago? _formaPago;
  bool _registrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _referenciaController.dispose();
    super.dispose();
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final actualizada = await ref.read(facturasServiceProvider).cobrar(
            widget.factura.id,
            _formaPago!,
            referencia: _referenciaController.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(actualizada);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _registrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Cobrar factura'),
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
                Text(
                  'Folio ${widget.factura.folio ?? '—'} — se marcará como cobrada y quedará '
                  'registrada en la bitácora de caja para la conciliación bancaria.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<FormaPago>(
                  initialValue: _formaPago,
                  decoration: const InputDecoration(labelText: 'Forma de pago'),
                  items: FormaPago.values.map((f) => DropdownMenuItem(value: f, child: Text(f.etiqueta))).toList(),
                  onChanged: (valor) => setState(() => _formaPago = valor),
                  validator: (v) => v == null ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _referenciaController,
                  decoration: const InputDecoration(
                    labelText: 'Referencia (opcional)',
                    hintText: 'Folio de depósito, id de transacción, etc.',
                  ),
                  maxLength: 200,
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
              : const Text('Cobrar'),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cuenta_prepago.dart';
import '../../models/forma_pago.dart';
import '../../services/pagos_service.dart';

/// Diálogo para registrar una recarga manual de saldo prepago
/// (PagosController.RegistrarRecargaPrepago) — espejo de
/// RegistrarAbonoDialog (crédito): registro manual, no pasa por ninguna
/// pasarela de pagos (ver README, decisión confirmada con el cliente). Al
/// confirmarse, hace pop con la [CuentaPrepagoDto] actualizada; si se
/// cancela, hace pop con null.
class RegistrarRecargaPrepagoDialog extends ConsumerStatefulWidget {
  const RegistrarRecargaPrepagoDialog({super.key, required this.clienteFinalId});

  final String clienteFinalId;

  @override
  ConsumerState<RegistrarRecargaPrepagoDialog> createState() => _RegistrarRecargaPrepagoDialogState();
}

class _RegistrarRecargaPrepagoDialogState extends ConsumerState<RegistrarRecargaPrepagoDialog> {
  final _formKey = GlobalKey<FormState>();
  final _montoController = TextEditingController();
  final _conceptoController = TextEditingController();
  FormaPago? _formaPago;
  bool _registrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _montoController.dispose();
    _conceptoController.dispose();
    super.dispose();
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final actualizada = await ref.read(pagosServiceProvider).registrarRecargaPrepago(
            widget.clienteFinalId,
            double.parse(_montoController.text.trim()),
            _conceptoController.text.trim(),
            _formaPago!,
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
      title: const Text('Registrar recarga'),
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
                const Text(
                  'Registra el depósito o transferencia que el cliente ya entregó — no se cobra nada desde aquí.',
                  style: TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _montoController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*$'))],
                  decoration: const InputDecoration(labelText: 'Monto'),
                  validator: (v) {
                    final valor = v == null ? null : double.tryParse(v.trim());
                    if (valor == null) return 'Requerido.';
                    if (valor <= 0) return 'Debe ser mayor a cero.';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _conceptoController,
                  decoration: const InputDecoration(labelText: 'Concepto'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<FormaPago>(
                  initialValue: _formaPago,
                  decoration: const InputDecoration(labelText: 'Forma de pago'),
                  items: FormaPago.values
                      .map((f) => DropdownMenuItem(value: f, child: Text(f.etiqueta)))
                      .toList(),
                  onChanged: (valor) => setState(() => _formaPago = valor),
                  validator: (v) => v == null ? 'Requerido.' : null,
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

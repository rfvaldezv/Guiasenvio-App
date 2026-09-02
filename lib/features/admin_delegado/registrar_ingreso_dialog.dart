import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/ingreso_externo.dart';
import '../../services/ingresos_service.dart';
import 'cliente_buscador_field.dart';

final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Diálogo para registrar un ingreso externo (IngresosController.Registrar)
/// — dinero que llegó por transferencia, depósito, cheque o efectivo,
/// fuera de la pasarela de la app. Al confirmarse, hace pop con el
/// [IngresoExternoDto] recién creado; si se cancela, hace pop con null.
class RegistrarIngresoDialog extends ConsumerStatefulWidget {
  const RegistrarIngresoDialog({super.key});

  @override
  ConsumerState<RegistrarIngresoDialog> createState() => _RegistrarIngresoDialogState();
}

class _RegistrarIngresoDialogState extends ConsumerState<RegistrarIngresoDialog> {
  final _formKey = GlobalKey<FormState>();
  final _montoController = TextEditingController();
  final _referenciaController = TextEditingController();
  final _comentarioController = TextEditingController();
  ClienteFinalDto? _cliente;
  DateTime _fechaIngreso = DateTime.now();
  MedioIngresoExterno _medioPago = MedioIngresoExterno.transferencia;
  bool _registrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _montoController.dispose();
    _referenciaController.dispose();
    _comentarioController.dispose();
    super.dispose();
  }

  Future<void> _elegirFecha() async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: _fechaIngreso,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (elegida == null) return;
    setState(() => _fechaIngreso = elegida);
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;
    if (_cliente == null) {
      setState(() => _mensajeError = 'Elige el cliente que hizo el pago.');
      return;
    }

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final nuevo = await ref.read(ingresosServiceProvider).registrar(
            clienteFinalId: _cliente!.id,
            monto: double.parse(_montoController.text.trim()),
            fechaIngreso: _fechaIngreso,
            medioPago: _medioPago,
            referencia: _referenciaController.text.trim().isEmpty ? null : _referenciaController.text.trim(),
            comentario: _comentarioController.text.trim().isEmpty ? null : _comentarioController.text.trim(),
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
      title: const Text('Registrar ingreso'),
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
                ClienteBuscadorField(onSeleccionado: (c) => setState(() => _cliente = c)),
                if (_cliente != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Esquema: ${_cliente!.tipoPago.etiqueta}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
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
                DropdownButtonFormField<MedioIngresoExterno>(
                  initialValue: _medioPago,
                  decoration: const InputDecoration(labelText: 'Medio de pago'),
                  items: MedioIngresoExterno.values
                      .map((m) => DropdownMenuItem(value: m, child: Text(m.etiqueta)))
                      .toList(),
                  onChanged: (valor) => setState(() => _medioPago = valor ?? _medioPago),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Fecha del ingreso'),
                  subtitle: Text(_formatoFecha.format(_fechaIngreso)),
                  trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                  onTap: _elegirFecha,
                ),
                const SizedBox(height: 4),
                TextFormField(
                  controller: _referenciaController,
                  decoration: const InputDecoration(labelText: 'Referencia (folio bancario, opcional)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _comentarioController,
                  maxLines: 2,
                  decoration: const InputDecoration(labelText: 'Comentario (opcional)'),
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/comision.dart';
import '../../models/proveedor.dart';
import '../../services/comisiones_service.dart';

final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Diálogo de alta de una regla de comisión para un vendedor
/// (ComisionesController.CrearRegla) — no tiene edición ni
/// desactivar/reactivar propios todavía, solo alta y consulta. Al
/// confirmarse, hace pop con la [ReglaComisionDto] recién creada; si se
/// cancela, hace pop con null.
class NuevaReglaComisionDialog extends ConsumerStatefulWidget {
  const NuevaReglaComisionDialog({super.key, required this.vendedorId, required this.proveedores});

  final String vendedorId;

  /// Para el selector "aplica solo a" — si no se elige ninguno, la regla
  /// aplica a cualquier proveedor (ver ReglaComision, en el dominio).
  final List<ProveedorDto> proveedores;

  @override
  ConsumerState<NuevaReglaComisionDialog> createState() => _NuevaReglaComisionDialogState();
}

class _NuevaReglaComisionDialogState extends ConsumerState<NuevaReglaComisionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _pesoDesdeController = TextEditingController(text: '0');
  final _pesoHastaController = TextEditingController();
  final _valorController = TextEditingController();
  TipoComision _tipo = TipoComision.porcentaje;
  PeriodoCorte _periodoCorte = PeriodoCorte.quincenal;
  String? _proveedorId;
  DateTime _vigenciaInicio = DateTime.now();
  bool _registrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _pesoDesdeController.dispose();
    _pesoHastaController.dispose();
    _valorController.dispose();
    super.dispose();
  }

  double? _numero(String texto) => texto.trim().isEmpty ? null : double.tryParse(texto.trim());

  Future<void> _elegirVigenciaInicio() async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: _vigenciaInicio,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (elegida != null) setState(() => _vigenciaInicio = elegida);
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final nueva = await ref.read(comisionesServiceProvider).crearRegla(
            CrearReglaComisionRequest(
              vendedorId: widget.vendedorId,
              pesoDesdeKg: _numero(_pesoDesdeController.text)!,
              pesoHastaKg: _numero(_pesoHastaController.text)!,
              tipo: _tipo,
              valor: _numero(_valorController.text)!,
              periodoCorte: _periodoCorte,
              vigenciaInicio: _vigenciaInicio,
              proveedorId: _proveedorId,
            ),
          );
      if (mounted) Navigator.of(context).pop(nueva);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _registrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final decimalInputs = <TextInputFormatter>[FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*$'))];

    return AlertDialog(
      title: const Text('Nueva regla de comisión'),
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
                DropdownButtonFormField<String?>(
                  initialValue: _proveedorId,
                  decoration: const InputDecoration(labelText: 'Aplica solo a (opcional)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Cualquier proveedor')),
                    for (final p in widget.proveedores) DropdownMenuItem<String?>(value: p.id, child: Text(p.nombre)),
                  ],
                  onChanged: (valor) => setState(() => _proveedorId = valor),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _pesoDesdeController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: decimalInputs,
                        decoration: const InputDecoration(labelText: 'Peso desde (kg)'),
                        validator: (v) => _numero(v ?? '') == null ? 'Requerido.' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _pesoHastaController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: decimalInputs,
                        decoration: const InputDecoration(labelText: 'Peso hasta (kg)'),
                        validator: (v) {
                          final hasta = _numero(v ?? '');
                          final desde = _numero(_pesoDesdeController.text);
                          if (hasta == null) return 'Requerido.';
                          if (desde != null && hasta <= desde) return 'Debe ser mayor al peso desde.';
                          return null;
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<TipoComision>(
                        initialValue: _tipo,
                        decoration: const InputDecoration(labelText: 'Tipo'),
                        items: TipoComision.values.map((t) => DropdownMenuItem(value: t, child: Text(t.etiqueta))).toList(),
                        onChanged: (valor) => setState(() => _tipo = valor ?? _tipo),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _valorController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: decimalInputs,
                        decoration: InputDecoration(
                          labelText: _tipo == TipoComision.porcentaje ? 'Valor (%)' : 'Valor (\$)',
                        ),
                        validator: (v) => _numero(v ?? '') == null ? 'Requerido.' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<PeriodoCorte>(
                  initialValue: _periodoCorte,
                  decoration: const InputDecoration(labelText: 'Periodo de corte'),
                  items: PeriodoCorte.values.map((p) => DropdownMenuItem(value: p, child: Text(p.etiqueta))).toList(),
                  onChanged: (valor) => setState(() => _periodoCorte = valor ?? _periodoCorte),
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Vigente a partir de'),
                  subtitle: Text(_formatoFecha.format(_vigenciaInicio)),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: _elegirVigenciaInicio,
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

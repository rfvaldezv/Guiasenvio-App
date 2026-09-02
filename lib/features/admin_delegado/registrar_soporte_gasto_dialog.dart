import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor_gasto.dart';
import '../../services/proveedores_gasto_service.dart';

final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Diálogo para registrar un comprobante de gasto contra un proveedor
/// (ProveedoresGastoController.RegistrarSoporte) — multipart/form-data
/// porque incluye el archivo del comprobante (PDF o foto/imagen). Al
/// confirmarse, hace pop con el [SoporteGastoDto] recién creado; si se
/// cancela, hace pop con null.
class RegistrarSoporteGastoDialog extends ConsumerStatefulWidget {
  const RegistrarSoporteGastoDialog({super.key, required this.proveedores});

  final List<ProveedorGastoDto> proveedores;

  @override
  ConsumerState<RegistrarSoporteGastoDialog> createState() => _RegistrarSoporteGastoDialogState();
}

class _RegistrarSoporteGastoDialogState extends ConsumerState<RegistrarSoporteGastoDialog> {
  final _formKey = GlobalKey<FormState>();
  final _conceptoController = TextEditingController();
  final _montoController = TextEditingController();
  final _categoriaController = TextEditingController();
  String? _proveedorGastoId;
  DateTime _fechaEmision = DateTime.now();
  ArchivoSeleccionado? _archivo;
  bool _registrando = false;
  String? _mensajeError;

  @override
  void initState() {
    super.initState();
    if (widget.proveedores.length == 1) _proveedorGastoId = widget.proveedores.first.id;
  }

  @override
  void dispose() {
    _conceptoController.dispose();
    _montoController.dispose();
    _categoriaController.dispose();
    super.dispose();
  }

  Future<void> _elegirFecha() async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: _fechaEmision,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (elegida == null) return;
    setState(() => _fechaEmision = elegida);
  }

  Future<void> _elegirArchivo() async {
    final resultado = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
    );
    final archivo = resultado?.files.single;
    if (archivo?.bytes == null) return;
    setState(() => _archivo = ArchivoSeleccionado(bytes: archivo!.bytes!, nombre: archivo.name));
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;
    if (_proveedorGastoId == null) {
      setState(() => _mensajeError = 'Elige el proveedor de gasto.');
      return;
    }
    if (_archivo == null) {
      setState(() => _mensajeError = 'Adjunta el comprobante (PDF o imagen).');
      return;
    }

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final nuevo = await ref.read(proveedoresGastoServiceProvider).registrarSoporte(
            proveedorGastoId: _proveedorGastoId!,
            concepto: _conceptoController.text.trim(),
            monto: double.parse(_montoController.text.trim()),
            fechaEmision: _fechaEmision,
            categoria: _categoriaController.text.trim(),
            archivo: _archivo!,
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
      title: const Text('Registrar comprobante de gasto'),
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
                DropdownButtonFormField<String>(
                  initialValue: _proveedorGastoId,
                  decoration: const InputDecoration(labelText: 'Proveedor de gasto'),
                  items: widget.proveedores
                      .map((p) => DropdownMenuItem(value: p.id, child: Text(p.razonSocial)))
                      .toList(),
                  onChanged: (valor) => setState(() => _proveedorGastoId = valor),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _conceptoController,
                  decoration: const InputDecoration(labelText: 'Concepto'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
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
                  controller: _categoriaController,
                  decoration: const InputDecoration(labelText: 'Categoría (p. ej. Renta, Insumos, Servicios)'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Fecha de emisión'),
                  subtitle: Text(_formatoFecha.format(_fechaEmision)),
                  trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                  onTap: _elegirFecha,
                ),
                const SizedBox(height: 4),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(_archivo?.nombre ?? 'Comprobante (PDF o imagen)'),
                  subtitle: _archivo == null ? const Text('Toca para adjuntar') : null,
                  trailing: const Icon(Icons.attach_file, size: 18),
                  onTap: _elegirArchivo,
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/conciliacion.dart';
import '../../models/proveedor.dart';
import '../../services/conciliaciones_service.dart';
import '../../services/proveedores_service.dart';

final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Diálogo de alta de una conciliación manual de un proveedor
/// (ConciliacionesController.Crear) — opcionalmente contra una cuenta
/// puntual, o contra todas las cuentas del proveedor si no se elige
/// ninguna. Al confirmarse, hace pop con la [ConciliacionDto] recién
/// creada; si se cancela, hace pop con null.
class NuevaConciliacionDialog extends ConsumerStatefulWidget {
  const NuevaConciliacionDialog({super.key, required this.proveedores});

  final List<ProveedorDto> proveedores;

  @override
  ConsumerState<NuevaConciliacionDialog> createState() => _NuevaConciliacionDialogState();
}

class _NuevaConciliacionDialogState extends ConsumerState<NuevaConciliacionDialog> {
  final _formKey = GlobalKey<FormState>();
  String? _proveedorId;
  String? _cuentaId;
  DateTime _periodoInicio = DateTime.now().subtract(const Duration(days: 15));
  DateTime _periodoFin = DateTime.now();
  bool _registrando = false;
  String? _mensajeError;

  List<CuentaDto> get _cuentasDisponibles =>
      widget.proveedores.firstWhere((p) => p.id == _proveedorId, orElse: () => _proveedorVacio).cuentas;

  static const _proveedorVacio = ProveedorDto(
    id: '',
    nombre: '',
    codigo: '',
    tipoIntegracion: TipoIntegracionProveedor.apiDirecta,
    activo: true,
    cuentas: [],
  );

  Future<void> _elegirPeriodo({required bool esInicio}) async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: esInicio ? _periodoInicio : _periodoFin,
      firstDate: DateTime.now().subtract(const Duration(days: 365 * 2)),
      lastDate: DateTime.now().add(const Duration(days: 30)),
    );
    if (elegida == null) return;
    setState(() {
      if (esInicio) {
        _periodoInicio = elegida;
      } else {
        _periodoFin = elegida;
      }
    });
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;
    if (_proveedorId == null) {
      setState(() => _mensajeError = 'Elige el proveedor.');
      return;
    }

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final nueva = await ref.read(conciliacionesServiceProvider).crear(
            _proveedorId!,
            _periodoInicio,
            _periodoFin,
            cuentaId: _cuentaId,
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
    return AlertDialog(
      title: const Text('Nueva conciliación'),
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
                  initialValue: _proveedorId,
                  decoration: const InputDecoration(labelText: 'Proveedor'),
                  items: widget.proveedores.map((p) => DropdownMenuItem(value: p.id, child: Text(p.nombre))).toList(),
                  onChanged: (valor) => setState(() {
                    _proveedorId = valor;
                    _cuentaId = null;
                  }),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String?>(
                  initialValue: _cuentaId,
                  decoration: const InputDecoration(labelText: 'Cuenta (opcional)'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Todas las cuentas del proveedor')),
                    for (final c in _cuentasDisponibles) DropdownMenuItem<String?>(value: c.id, child: Text(c.alias)),
                  ],
                  onChanged: (valor) => setState(() => _cuentaId = valor),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Del'),
                        subtitle: Text(_formatoFecha.format(_periodoInicio)),
                        trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                        onTap: () => _elegirPeriodo(esInicio: true),
                      ),
                    ),
                    Expanded(
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Al'),
                        subtitle: Text(_formatoFecha.format(_periodoFin)),
                        trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                        onTap: () => _elegirPeriodo(esInicio: false),
                      ),
                    ),
                  ],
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
              : const Text('Crear'),
        ),
      ],
    );
  }
}

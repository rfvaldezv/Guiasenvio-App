import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/segmento_comercial.dart';
import '../../models/tarifario.dart';
import '../../services/segmentos_comerciales_service.dart';
import '../../services/tarifarios_service.dart';

enum _TipoTarifario { predeterminado, segmento }

final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Diálogo de alta de un tarifario para una CUENTA puntual de un proveedor
/// (TarifariosController.Crear) — obligatoria: dos cuentas del mismo
/// proveedor pueden tener precios distintos (ver Tarifario.CuentaId).
/// Mutuamente excluyente — ver Tarifario, en el dominio: predeterminado (el
/// que cae por default de esa cuenta) o de un segmento comercial específico
/// (L1 Mostrador ... L5 Crédito). Al confirmarse, hace pop con el
/// [TarifarioDto] recién creado; si se cancela, hace pop con null.
class CrearTarifarioDialog extends ConsumerStatefulWidget {
  const CrearTarifarioDialog({super.key, required this.proveedorId, required this.cuentaId});

  final String proveedorId;
  final String cuentaId;

  @override
  ConsumerState<CrearTarifarioDialog> createState() => _CrearTarifarioDialogState();
}

class _CrearTarifarioDialogState extends ConsumerState<CrearTarifarioDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nombreController = TextEditingController();
  final _porcentajeMargenController = TextEditingController();
  _TipoTarifario _tipo = _TipoTarifario.predeterminado;
  Segmento _segmento = SegmentosDeSistema.l2Registrado;
  DateTime _vigenciaInicio = DateTime.now();

  bool _registrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _nombreController.dispose();
    _porcentajeMargenController.dispose();
    super.dispose();
  }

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
      final nuevo = await ref.read(tarifariosServiceProvider).crear(
            CrearTarifarioRequest(
              nombre: _nombreController.text.trim(),
              proveedorId: widget.proveedorId,
              cuentaId: widget.cuentaId,
              esPredeterminado: _tipo == _TipoTarifario.predeterminado,
              segmento: _tipo == _TipoTarifario.segmento ? _segmento : null,
              vigenciaInicio: _vigenciaInicio,
              porcentajeMargen: _porcentajeMargenController.text.trim().isEmpty
                  ? null
                  : double.parse(_porcentajeMargenController.text.trim()),
            ),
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
    // Catálogo administrable (ver segmentosComercialesProvider) — reemplaza
    // al viejo enum Segmento fijo en código.
    final segmentosComerciales = ref.watch(segmentosComercialesProvider).valueOrNull ?? const <SegmentoComercialDto>[];
    return AlertDialog(
      title: const Text('Nuevo tarifario'),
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
                TextFormField(
                  controller: _nombreController,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<_TipoTarifario>(
                  initialValue: _tipo,
                  decoration: const InputDecoration(labelText: 'Aplica a'),
                  items: const [
                    DropdownMenuItem(value: _TipoTarifario.predeterminado, child: Text('Predeterminado de la cuenta')),
                    DropdownMenuItem(value: _TipoTarifario.segmento, child: Text('Un segmento específico')),
                  ],
                  onChanged: (valor) => setState(() => _tipo = valor ?? _tipo),
                ),
                if (_tipo == _TipoTarifario.segmento) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<Segmento>(
                    initialValue: _segmento,
                    decoration: const InputDecoration(labelText: 'Segmento'),
                    items: segmentosParaSeleccionar(segmentosComerciales, _segmento)
                        .map((s) => DropdownMenuItem(value: s.codigo, child: Text(s.nombre)))
                        .toList(),
                    onChanged: (valor) => setState(() => _segmento = valor ?? _segmento),
                  ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _porcentajeMargenController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Porcentaje de margen (opcional)',
                    helperText: 'Se suma al costo del proveedor cuando el envío no cae en ningún rango capturado abajo.',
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

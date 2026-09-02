import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/tarifario.dart';
import '../../services/tarifarios_service.dart';

/// Diálogo de alta o edición de un rango de peso de un tarifario
/// (TarifariosController.AgregarRango/ActualizarRango). Si [rango] viene
/// null, da de alta uno nuevo; si no, edita el existente. Al confirmarse,
/// hace pop con el [RangoTarifaDto] resultante; si se cancela, hace pop con
/// null.
class RangoTarifaDialog extends ConsumerStatefulWidget {
  const RangoTarifaDialog({super.key, required this.tarifarioId, this.rango});

  final String tarifarioId;
  final RangoTarifaDto? rango;

  @override
  ConsumerState<RangoTarifaDialog> createState() => _RangoTarifaDialogState();
}

class _RangoTarifaDialogState extends ConsumerState<RangoTarifaDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _pesoDesdeController =
      TextEditingController(text: widget.rango == null ? '' : widget.rango!.pesoDesdeKg.toString());
  late final _pesoHastaController =
      TextEditingController(text: widget.rango == null ? '' : widget.rango!.pesoHastaKg.toString());
  late final _precioController =
      TextEditingController(text: widget.rango == null ? '' : widget.rango!.precio.toString());
  late final _origenController = TextEditingController(text: widget.rango?.origen ?? '');
  late final _destinoController = TextEditingController(text: widget.rango?.destino ?? '');
  late final _largoController =
      TextEditingController(text: widget.rango?.largoMaximoCm?.toString() ?? '');
  late final _anchoController =
      TextEditingController(text: widget.rango?.anchoMaximoCm?.toString() ?? '');
  late final _altoController =
      TextEditingController(text: widget.rango?.altoMaximoCm?.toString() ?? '');

  bool _guardando = false;
  String? _mensajeError;

  bool get _esEdicion => widget.rango != null;

  @override
  void dispose() {
    _pesoDesdeController.dispose();
    _pesoHastaController.dispose();
    _precioController.dispose();
    _origenController.dispose();
    _destinoController.dispose();
    _largoController.dispose();
    _anchoController.dispose();
    _altoController.dispose();
    super.dispose();
  }

  double? _numero(String texto) => texto.trim().isEmpty ? null : double.tryParse(texto.trim());

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final pesoDesdeKg = _numero(_pesoDesdeController.text)!;
      final pesoHastaKg = _numero(_pesoHastaController.text)!;
      final precio = _numero(_precioController.text)!;
      final origen = _origenController.text.trim().isEmpty ? null : _origenController.text.trim();
      final destino = _destinoController.text.trim().isEmpty ? null : _destinoController.text.trim();
      final largoMaximoCm = _numero(_largoController.text);
      final anchoMaximoCm = _numero(_anchoController.text);
      final altoMaximoCm = _numero(_altoController.text);

      final servicio = ref.read(tarifariosServiceProvider);
      final RangoTarifaDto rangoResultante;
      if (_esEdicion) {
        rangoResultante = await servicio.actualizarRango(
          widget.tarifarioId,
          widget.rango!.id,
          ActualizarRangoTarifaRequest(
            pesoDesdeKg: pesoDesdeKg,
            pesoHastaKg: pesoHastaKg,
            precio: precio,
            origen: origen,
            destino: destino,
            largoMaximoCm: largoMaximoCm,
            anchoMaximoCm: anchoMaximoCm,
            altoMaximoCm: altoMaximoCm,
          ),
        );
      } else {
        await servicio.agregarRango(
          widget.tarifarioId,
          AgregarRangoTarifaRequest(
            pesoDesdeKg: pesoDesdeKg,
            pesoHastaKg: pesoHastaKg,
            precio: precio,
            origen: origen,
            destino: destino,
            largoMaximoCm: largoMaximoCm,
            anchoMaximoCm: anchoMaximoCm,
            altoMaximoCm: altoMaximoCm,
          ),
        );
        // AgregarRango no regresa el rango creado con su id definitivo desde
        // aquí de forma tipada — la pantalla simplemente recarga el
        // tarifario completo tras el pop, así que basta con una señal de éxito.
        rangoResultante = RangoTarifaDto(
          id: '',
          pesoDesdeKg: pesoDesdeKg,
          pesoHastaKg: pesoHastaKg,
          origen: origen,
          destino: destino,
          largoMaximoCm: largoMaximoCm,
          anchoMaximoCm: anchoMaximoCm,
          altoMaximoCm: altoMaximoCm,
          precio: precio,
        );
      }
      if (mounted) Navigator.of(context).pop(rangoResultante);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final decimalInputs = <TextInputFormatter>[
      FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d*$')),
    ];

    return AlertDialog(
      title: Text(_esEdicion ? 'Editar rango' : 'Nuevo rango'),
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
                TextFormField(
                  controller: _precioController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: decimalInputs,
                  decoration: const InputDecoration(labelText: 'Precio'),
                  validator: (v) => _numero(v ?? '') == null ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _origenController,
                        decoration: const InputDecoration(labelText: 'Origen (opcional)'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _destinoController,
                        decoration: const InputDecoration(labelText: 'Destino (opcional)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _largoController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: decimalInputs,
                        decoration: const InputDecoration(labelText: 'Largo máx. (cm)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _anchoController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: decimalInputs,
                        decoration: const InputDecoration(labelText: 'Ancho máx. (cm)'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextFormField(
                        controller: _altoController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        inputFormatters: decimalInputs,
                        decoration: const InputDecoration(labelText: 'Alto máx. (cm)'),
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
          onPressed: _guardando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: _guardando
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(_esEdicion ? 'Guardar' : 'Agregar'),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/gestion_cobranza.dart';
import '../../services/cobranza_service.dart';
import 'cliente_buscador_field.dart';

final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Diálogo para registrar una gestión de cobro
/// (CobranzaController.RegistrarGestion). [clienteInicial]/[razonSocial]
/// vienen ya resueltos cuando se abre desde un renglón de "Saldos
/// vencidos" (ver CobranzaPage); si vienen null, el usuario elige el
/// cliente con el buscador (gestión libre, p. ej. seguimiento a una
/// promesa de pago ya cumplida que dejó de aparecer en saldos vencidos).
/// Al confirmarse, hace pop con la [GestionCobranzaDto] recién creada; si
/// se cancela, hace pop con null.
class RegistrarGestionDialog extends ConsumerStatefulWidget {
  const RegistrarGestionDialog({super.key, this.clienteInicialId, this.razonSocialInicial});

  final String? clienteInicialId;
  final String? razonSocialInicial;

  @override
  ConsumerState<RegistrarGestionDialog> createState() => _RegistrarGestionDialogState();
}

class _RegistrarGestionDialogState extends ConsumerState<RegistrarGestionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _comentarioController = TextEditingController();
  ClienteFinalDto? _cliente;
  DateTime _fechaGestion = DateTime.now();
  DateTime? _fechaPromesaPago;
  TipoContactoCobranza _tipoContacto = TipoContactoCobranza.llamada;
  ResultadoGestionCobranza _resultado = ResultadoGestionCobranza.sinRespuesta;
  bool _registrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _comentarioController.dispose();
    super.dispose();
  }

  Future<void> _elegirFecha({required bool esPromesaPago}) async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: esPromesaPago ? (_fechaPromesaPago ?? DateTime.now()) : _fechaGestion,
      firstDate: esPromesaPago ? DateTime.now() : DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (elegida == null) return;
    setState(() {
      if (esPromesaPago) {
        _fechaPromesaPago = elegida;
      } else {
        _fechaGestion = elegida;
      }
    });
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;
    final clienteId = widget.clienteInicialId ?? _cliente?.id;
    if (clienteId == null) {
      setState(() => _mensajeError = 'Elige el cliente.');
      return;
    }
    if (_resultado == ResultadoGestionCobranza.promesaPago && _fechaPromesaPago == null) {
      setState(() => _mensajeError = 'Indica la fecha de promesa de pago.');
      return;
    }

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final nueva = await ref.read(cobranzaServiceProvider).registrarGestion(
            clienteFinalId: clienteId,
            fechaGestion: _fechaGestion,
            tipoContacto: _tipoContacto,
            resultado: _resultado,
            fechaPromesaPago: _resultado == ResultadoGestionCobranza.promesaPago ? _fechaPromesaPago : null,
            comentario: _comentarioController.text.trim().isEmpty ? null : _comentarioController.text.trim(),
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
      title: const Text('Registrar gestión de cobro'),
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
                if (widget.clienteInicialId != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Cliente: ${widget.razonSocialInicial ?? widget.clienteInicialId}',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  )
                else
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: ClienteBuscadorField(onSeleccionado: (c) => setState(() => _cliente = c)),
                  ),
                DropdownButtonFormField<TipoContactoCobranza>(
                  initialValue: _tipoContacto,
                  decoration: const InputDecoration(labelText: 'Tipo de contacto'),
                  items: TipoContactoCobranza.values
                      .map((t) => DropdownMenuItem(value: t, child: Text(t.etiqueta)))
                      .toList(),
                  onChanged: (valor) => setState(() => _tipoContacto = valor ?? _tipoContacto),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<ResultadoGestionCobranza>(
                  initialValue: _resultado,
                  decoration: const InputDecoration(labelText: 'Resultado'),
                  items: ResultadoGestionCobranza.values
                      .map((r) => DropdownMenuItem(value: r, child: Text(r.etiqueta)))
                      .toList(),
                  onChanged: (valor) => setState(() => _resultado = valor ?? _resultado),
                ),
                const SizedBox(height: 8),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Fecha de la gestión'),
                  subtitle: Text(_formatoFecha.format(_fechaGestion)),
                  trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                  onTap: () => _elegirFecha(esPromesaPago: false),
                ),
                if (_resultado == ResultadoGestionCobranza.promesaPago)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Fecha de promesa de pago'),
                    subtitle: Text(
                      _fechaPromesaPago == null ? 'Toca para elegir' : _formatoFecha.format(_fechaPromesaPago!),
                    ),
                    trailing: const Icon(Icons.calendar_today_outlined, size: 18),
                    onTap: () => _elegirFecha(esPromesaPago: true),
                  ),
                const SizedBox(height: 4),
                TextFormField(
                  controller: _comentarioController,
                  maxLines: 3,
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

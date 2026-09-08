import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../services/clientes_service.dart';

/// Diálogo para corregir los datos capturados al dar de alta un cliente ya
/// existente: razón social, contacto, RFC y los 3 datos que exige CFDI 4.0
/// del receptor (régimen fiscal, uso de CFDI, código postal fiscal) — para
/// que se le pueda facturar de verdad más adelante. Nunca el esquema de
/// pago (ActualizarEsquemaPagoCommand tiene su propia acción) ni la tarjeta
/// guardada (GestionarMetodoPagoPage). Al confirmarse, hace pop con el
/// [ClienteFinalDto] actualizado (sin saldo — si hace falta, vuelve a
/// consultar con obtenerPorId); si se cancela, hace pop con null.
class EditarClienteDialog extends ConsumerStatefulWidget {
  const EditarClienteDialog({super.key, required this.cliente});

  final ClienteFinalDto cliente;

  @override
  ConsumerState<EditarClienteDialog> createState() => _EditarClienteDialogState();
}

class _EditarClienteDialogState extends ConsumerState<EditarClienteDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _razonSocialController = TextEditingController(text: widget.cliente.razonSocial);
  late final _emailController = TextEditingController(text: widget.cliente.email);
  late final _telefonoController = TextEditingController(text: widget.cliente.telefono ?? '');
  late final _rfcController = TextEditingController(text: widget.cliente.rfc ?? '');
  late final _codigoPostalController = TextEditingController(text: widget.cliente.codigoPostalFiscal ?? '');

  late String? _regimenFiscal = widget.cliente.regimenFiscalReceptor;
  late String? _usoCfdi = widget.cliente.usoCfdi;

  /// Se pone en true cuando [_alCambiarRfc] limpia el régimen fiscal
  /// seleccionado porque dejó de corresponder al tipo de persona del RFC
  /// nuevo — solo para mostrar el aviso una vez, hasta que el usuario elija
  /// uno de la lista filtrada otra vez.
  bool _regimenLimpiadoPorRfc = false;

  bool _guardando = false;
  String? _mensajeError;

  @override
  void initState() {
    super.initState();
    _rfcController.addListener(_alCambiarRfc);
  }

  /// El régimen fiscal válido depende del tipo de persona del RFC (física
  /// vs. moral — ver regimenesFiscalesPara en el modelo): si el usuario
  /// cambia el RFC y el régimen que tenía elegido ya no aplica al tipo de
  /// persona nuevo, se limpia aquí mismo en vez de dejar guardada una
  /// combinación que el PAC (Solución Factible) va a rechazar al timbrar
  /// con el error CFDI40158.
  void _alCambiarRfc() {
    final validos = regimenesFiscalesPara(_rfcController.text);
    final regimenActual = _regimenFiscal;
    if (regimenActual != null && !validos.any((r) => r.$1 == regimenActual)) {
      setState(() {
        _regimenFiscal = null;
        _regimenLimpiadoPorRfc = true;
      });
    } else {
      // Solo para refrescar la lista de opciones que se le muestra al
      // usuario mientras teclea el RFC (p. ej. al llegar a 12/13 caracteres).
      setState(() {});
    }
  }

  @override
  void dispose() {
    _rfcController.removeListener(_alCambiarRfc);
    _razonSocialController.dispose();
    _emailController.dispose();
    _telefonoController.dispose();
    _rfcController.dispose();
    _codigoPostalController.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final actualizado = await ref.read(clientesServiceProvider).actualizar(
            widget.cliente.id,
            razonSocial: _razonSocialController.text.trim(),
            email: _emailController.text.trim(),
            telefono: _telefonoController.text.trim().isEmpty ? null : _telefonoController.text.trim(),
            rfc: _rfcController.text.trim().isEmpty ? null : _rfcController.text.trim(),
            regimenFiscalReceptor: _regimenFiscal,
            usoCfdi: _usoCfdi,
            codigoPostalFiscal: _codigoPostalController.text.trim().isEmpty ? null : _codigoPostalController.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(actualizado);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar cliente'),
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
                  controller: _razonSocialController,
                  decoration: const InputDecoration(labelText: 'Razón social / nombre'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Correo electrónico'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _telefonoController,
                  keyboardType: TextInputType.phone,
                  decoration: const InputDecoration(labelText: 'Teléfono (opcional)'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rfcController,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'RFC (opcional)'),
                ),
                const SizedBox(height: 20),
                Text('Datos fiscales para factura (CFDI 4.0)', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 4),
                Text(
                  switch (personaFiscalPorRfc(_rfcController.text)) {
                    null =>
                      'Opcionales mientras no se le vaya a facturar — sin los 3, no se puede timbrar. '
                          'La lista de régimen fiscal se acota en cuanto el RFC tenga 12 o 13 caracteres.',
                    PersonaFiscal.fisica => 'RFC de persona física — solo se muestran los regímenes fiscales que le aplican.',
                    PersonaFiscal.moral => 'RFC de persona moral — solo se muestran los regímenes fiscales que le aplican.',
                    PersonaFiscal.ambas => 'Opcionales mientras no se le vaya a facturar — sin los 3, no se puede timbrar.',
                  },
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  // key distinta cuando cambia el tipo de persona del RFC:
                  // fuerza a Flutter a reconstruir el widget en vez de creer
                  // que el mismo Dropdown sigue mostrando las opciones
                  // viejas.
                  key: ValueKey(personaFiscalPorRfc(_rfcController.text)),
                  initialValue: _regimenFiscal,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Régimen fiscal (opcional)'),
                  items: [
                    const DropdownMenuItem<String>(value: null, child: Text('— Sin capturar —')),
                    ...regimenesFiscalesPara(_rfcController.text).map(
                      (r) => DropdownMenuItem(value: r.$1, child: Text(r.$2, overflow: TextOverflow.ellipsis)),
                    ),
                  ],
                  onChanged: (valor) => setState(() {
                    _regimenFiscal = valor;
                    _regimenLimpiadoPorRfc = false;
                  }),
                ),
                if (_regimenLimpiadoPorRfc) ...[
                  const SizedBox(height: 4),
                  Text(
                    'Se quitó el régimen fiscal: no corresponde al tipo de persona de este RFC. Elige uno de la lista.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _usoCfdi,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Uso de CFDI (opcional)'),
                  items: [
                    const DropdownMenuItem<String>(value: null, child: Text('— Sin capturar —')),
                    ...usosCfdi.map(
                      (u) => DropdownMenuItem(value: u.$1, child: Text(u.$2, overflow: TextOverflow.ellipsis)),
                    ),
                  ],
                  onChanged: (valor) => setState(() => _usoCfdi = valor),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _codigoPostalController,
                  keyboardType: TextInputType.number,
                  maxLength: 5,
                  decoration: const InputDecoration(labelText: 'Código postal fiscal (opcional)'),
                  validator: (v) => (v != null && v.trim().isNotEmpty && v.trim().length != 5)
                      ? 'Debe tener 5 dígitos.'
                      : null,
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
              : const Text('Guardar'),
        ),
      ],
    );
  }
}

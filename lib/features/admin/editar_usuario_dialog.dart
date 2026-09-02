import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/usuario.dart';
import '../../services/usuarios_service.dart';

/// Diálogo para editar los datos capturados en el alta de un usuario ya
/// existente (nombre, email, tipo de persona, RFC, teléfono) — nunca rol,
/// agrupador, contraseña ni activo/inactivo, que ya tienen sus propias
/// acciones en "Usuarios"/"Vendedores" (ver UsuariosController.Actualizar).
/// Compartido por ambos catálogos. Al confirmarse, hace pop con el
/// [UsuarioDto] actualizado; si se cancela, hace pop con null.
class EditarUsuarioDialog extends ConsumerStatefulWidget {
  const EditarUsuarioDialog({super.key, required this.usuario});

  final UsuarioDto usuario;

  @override
  ConsumerState<EditarUsuarioDialog> createState() => _EditarUsuarioDialogState();
}

class _EditarUsuarioDialogState extends ConsumerState<EditarUsuarioDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _nombreController = TextEditingController(text: widget.usuario.nombre);
  late final _emailController = TextEditingController(text: widget.usuario.email);
  late final _telefonoController = TextEditingController(text: widget.usuario.telefono ?? '');
  late final _rfcController = TextEditingController(text: widget.usuario.rfc ?? '');

  // Null solo en cuentas de sistema (Administrador semilla, Invitado) que no
  // pasaron por el formulario de alta — en ese caso no se muestra el resto
  // de los campos de contacto y se mantiene null al guardar (ver
  // Usuario.ActualizarDatos).
  late TipoPersona? _tipoPersona = widget.usuario.tipoPersona;

  bool _guardando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _nombreController.dispose();
    _emailController.dispose();
    _telefonoController.dispose();
    _rfcController.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final actualizado = await ref.read(usuariosServiceProvider).actualizar(
            widget.usuario.id,
            nombre: _nombreController.text.trim(),
            email: _emailController.text.trim(),
            tipoPersona: _tipoPersona,
            rfc: _rfcController.text.trim().isEmpty ? null : _rfcController.text.trim(),
            telefono: _telefonoController.text.trim().isEmpty ? null : _telefonoController.text.trim(),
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
    final tieneDatosDeContacto = widget.usuario.tipoPersona != null;

    return AlertDialog(
      title: const Text('Editar usuario'),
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
                if (tieneDatosDeContacto) ...[
                  DropdownButtonFormField<TipoPersona>(
                    initialValue: _tipoPersona,
                    decoration: const InputDecoration(labelText: 'Tipo de persona'),
                    items: TipoPersona.values.map((t) => DropdownMenuItem(value: t, child: Text(t.etiqueta))).toList(),
                    onChanged: (valor) => setState(() => _tipoPersona = valor ?? _tipoPersona),
                  ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _nombreController,
                  decoration: InputDecoration(
                    labelText: _tipoPersona == TipoPersona.moral ? 'Empresa (razón social)' : 'Nombre completo',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailController,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Correo electrónico'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                if (tieneDatosDeContacto) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _telefonoController,
                    keyboardType: TextInputType.phone,
                    decoration: const InputDecoration(labelText: 'Teléfono'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _rfcController,
                    textCapitalization: TextCapitalization.characters,
                    decoration: InputDecoration(
                      labelText: _tipoPersona == TipoPersona.moral ? 'RFC' : 'RFC (opcional)',
                    ),
                    validator: (v) => (_tipoPersona == TipoPersona.moral && (v == null || v.trim().isEmpty))
                        ? 'El RFC es obligatorio para persona moral.'
                        : null,
                  ),
                ],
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

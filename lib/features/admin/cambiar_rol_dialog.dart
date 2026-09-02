import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/usuario.dart';
import '../../services/usuarios_service.dart';

/// Diálogo para corregir el rol de un usuario ya existente — antes de esto
/// no había forma de arreglar un rol mal capturado al alta salvo desactivar
/// la cuenta y crear una nueva (ver UsuariosController.CambiarRol). Invitado
/// no aparece como opción: es la única cuenta reservada y compartida del
/// sistema, y el backend rechaza tanto asignarlo como quitarlo (ver
/// Usuario.CambiarRol) — si por algún motivo `usuario.rol` ya fuera
/// Invitado, este diálogo ni siquiera debería poder abrirse (ver el botón
/// en UsuariosPage). Al confirmarse, hace pop con el [UsuarioDto]
/// actualizado; si se cancela, hace pop con null.
class CambiarRolDialog extends ConsumerStatefulWidget {
  const CambiarRolDialog({super.key, required this.usuario});

  final UsuarioDto usuario;

  @override
  ConsumerState<CambiarRolDialog> createState() => _CambiarRolDialogState();
}

/// Cualquier rol salvo Invitado — ver el porqué en el docstring de la clase.
/// Mostrador se mantiene en la lista solo por compatibilidad con cuentas ya
/// existentes con ese rol (el auto-registro público ya no lo usa, ver
/// AuthController.Registrar) — de otro modo, abrir este diálogo sobre una de
/// esas cuentas truena porque el valor inicial del dropdown no estaría entre
/// las opciones.
const _rolesDisponibles = [
  RolUsuario.administrador,
  RolUsuario.vendedor,
  RolUsuario.agente,
  RolUsuario.mostrador,
  RolUsuario.soporte,
  RolUsuario.administrativo,
];

class _CambiarRolDialogState extends ConsumerState<CambiarRolDialog> {
  late RolUsuario _rolNuevo = widget.usuario.rol;
  bool _guardando = false;
  String? _mensajeError;

  Future<void> _guardar() async {
    if (_rolNuevo == widget.usuario.rol) {
      Navigator.of(context).pop();
      return;
    }

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final actualizado = await ref.read(usuariosServiceProvider).cambiarRol(widget.usuario.id, _rolNuevo);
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
      title: const Text('Cambiar rol'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.usuario.nombre} · rol actual: ${widget.usuario.rol.etiqueta}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            if (_mensajeError != null) ...[
              ErrorBanner(mensaje: _mensajeError!),
              const SizedBox(height: 12),
            ],
            DropdownButtonFormField<RolUsuario>(
              initialValue: _rolNuevo,
              decoration: const InputDecoration(labelText: 'Rol nuevo'),
              items: _rolesDisponibles.map((r) => DropdownMenuItem(value: r, child: Text(r.etiqueta))).toList(),
              onChanged: (valor) => setState(() => _rolNuevo = valor ?? _rolNuevo),
            ),
            const SizedBox(height: 8),
            Text(
              'Si el usuario es vendedor con grupo (agrupador propio o miembros a cargo), '
              'resuelve eso primero — el backend rechaza el cambio hasta entonces. '
              'Tampoco se puede quitar el rol de Administrador si es el único activo que queda. '
              'Al cambiar a Administrativo, sus cachuchas se asignan después, desde "Permisos".',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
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

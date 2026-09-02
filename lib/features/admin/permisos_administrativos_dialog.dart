import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/usuario.dart';
import '../../services/usuarios_service.dart';

/// Administra las "cachuchas" (ver PermisoAdministrativo) de un Usuario ya
/// existente con Rol = Administrativo — exclusivo de Administrador, igual
/// que CambiarRolDialog. A diferencia de esos diálogos (un botón Guardar que
/// manda todo junto), cada casilla aquí llama de inmediato a
/// asignar/quitarPermisoAdministrativo: son tres booleanos independientes,
/// no un solo valor que se reemplaza — evita tener que calcular el diff
/// contra lo que había al abrir el diálogo.
///
/// Al cerrarse (con la X o "Cerrar"), hace pop con `true` si se modificó
/// algo (para que UsuariosPage sepa que debe refrescar la lista), o `false`
/// si no se tocó nada.
class PermisosAdministrativosDialog extends ConsumerStatefulWidget {
  const PermisosAdministrativosDialog({super.key, required this.usuario});

  final UsuarioDto usuario;

  @override
  ConsumerState<PermisosAdministrativosDialog> createState() => _PermisosAdministrativosDialogState();
}

class _PermisosAdministrativosDialogState extends ConsumerState<PermisosAdministrativosDialog> {
  bool _cargando = true;
  String? _mensajeError;
  Set<PermisoAdministrativo> _permisos = {};
  final Set<PermisoAdministrativo> _procesando = {};
  bool _seModificoAlgo = false;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      final permisos = await ref.read(usuariosServiceProvider).listarPermisosAdministrativos(widget.usuario.id);
      if (mounted) setState(() => _permisos = permisos.toSet());
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _alternar(PermisoAdministrativo permiso, bool activar) async {
    setState(() {
      _procesando.add(permiso);
      _mensajeError = null;
    });
    try {
      if (activar) {
        await ref.read(usuariosServiceProvider).asignarPermisoAdministrativo(widget.usuario.id, permiso);
      } else {
        await ref.read(usuariosServiceProvider).quitarPermisoAdministrativo(widget.usuario.id, permiso);
      }
      if (mounted) {
        setState(() {
          activar ? _permisos.add(permiso) : _permisos.remove(permiso);
          _seModificoAlgo = true;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _procesando.remove(permiso));
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Permisos de ${widget.usuario.nombre}'),
      content: SizedBox(
        width: 420,
        child: _cargando
            ? const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: CircularProgressIndicator()),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (_mensajeError != null) ...[
                    ErrorBanner(mensaje: _mensajeError!),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    'Cada cachucha da acceso a un módulo completo. Un Administrador siempre tiene '
                    'acceso a los tres sin necesidad de asignárselos aquí.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  for (final permiso in PermisoAdministrativo.values)
                    CheckboxListTile(
                      value: _permisos.contains(permiso),
                      onChanged: _procesando.contains(permiso) ? null : (valor) => _alternar(permiso, valor ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      title: Text(permiso.etiqueta),
                      subtitle: Text(permiso.descripcion),
                      secondary: _procesando.contains(permiso)
                          ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                          : null,
                    ),
                ],
              ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(context).pop(_seModificoAlgo),
          child: const Text('Cerrar'),
        ),
      ],
    );
  }
}

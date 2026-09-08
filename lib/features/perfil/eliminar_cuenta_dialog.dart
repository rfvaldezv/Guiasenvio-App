import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../services/usuarios_service.dart';

/// Diálogo de confirmación de "Eliminar mi cuenta" (ver perfil_page.dart) —
/// autoservicio exigido por Google Play para cualquier app que permita crear
/// cuenta desde dentro de ella. Pide la contraseña vigente como comprobante
/// de identidad, igual que "Cambiar contraseña", antes de una acción que no
/// se puede deshacer desde la app. Si el backend bloquea la eliminación por
/// una regla de negocio (comisiones o saldo pendiente, equipo sin reasignar,
/// único administrador activo — ver UsuariosController.EliminarMiCuenta),
/// el mensaje se muestra dentro del propio diálogo, sin cerrarlo, para que
/// el usuario entienda qué le falta resolver.
///
/// Regresa `true` (vía Navigator.pop) si la cuenta se eliminó; `false`/`null`
/// si se canceló. Quien abre este diálogo es responsable de cerrar la sesión
/// local cuando regresa `true` (ver perfil_page.dart._abrirEliminarCuenta).
class EliminarCuentaDialog extends ConsumerStatefulWidget {
  const EliminarCuentaDialog({super.key});

  @override
  ConsumerState<EliminarCuentaDialog> createState() => _EliminarCuentaDialogState();
}

class _EliminarCuentaDialogState extends ConsumerState<EliminarCuentaDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  bool _passwordVisible = false;
  bool _confirmado = false;
  bool _enviando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _eliminar() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_confirmado) {
      setState(() => _mensajeError = 'Confirma que entiendes que esta acción no se puede deshacer.');
      return;
    }

    setState(() {
      _enviando = true;
      _mensajeError = null;
    });
    try {
      await ref.read(usuariosServiceProvider).eliminarMiCuenta(password: _passwordController.text);
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Eliminar mi cuenta'),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Esta acción elimina tus datos personales (nombre, correo, teléfono) de forma permanente y '
                'ya no podrás volver a iniciar sesión con esta cuenta.',
              ),
              const SizedBox(height: 8),
              const Text(
                'Tus guías y facturas ya generadas se conservan, como exige la ley, pero dejan de estar '
                'asociadas a tu nombre.',
                style: TextStyle(fontSize: 13, color: Colors.black54),
              ),
              const SizedBox(height: 16),
              if (_mensajeError != null) ...[
                ErrorBanner(mensaje: _mensajeError!),
                const SizedBox(height: 12),
              ],
              TextFormField(
                controller: _passwordController,
                obscureText: !_passwordVisible,
                decoration: InputDecoration(
                  labelText: 'Confirma tu contraseña',
                  suffixIcon: IconButton(
                    icon: Icon(_passwordVisible ? Icons.visibility_off : Icons.visibility),
                    onPressed: () => setState(() => _passwordVisible = !_passwordVisible),
                  ),
                ),
                validator: (v) => (v == null || v.isEmpty) ? 'Requerido.' : null,
              ),
              const SizedBox(height: 4),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                value: _confirmado,
                onChanged: (v) => setState(() => _confirmado = v ?? false),
                title: const Text('Entiendo que esta acción no se puede deshacer.'),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _enviando ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
          onPressed: _enviando ? null : _eliminar,
          child: _enviando
              ? const SizedBox(
                  height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
              : const Text('Eliminar mi cuenta'),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/usuario.dart';
import '../../services/usuarios_service.dart';
import 'eliminar_cuenta_dialog.dart';

/// "Mi perfil": autoservicio para que CUALQUIER usuario autenticado (todos
/// los roles salvo Invitado — ver app_router.dart, que a esa cuenta
/// compartida la confina solo al Cotizador) edite sus propios datos y
/// cambie su propia contraseña, sin depender de un Administrador. Antes de
/// esta pantalla no existía ningún autoservicio de este tipo — ver
/// UsuariosController.ActualizarMiPerfil/CambiarMiPassword.
class PerfilPage extends ConsumerStatefulWidget {
  const PerfilPage({super.key});

  @override
  ConsumerState<PerfilPage> createState() => _PerfilPageState();
}

class _PerfilPageState extends ConsumerState<PerfilPage> {
  final _formDatosKey = GlobalKey<FormState>();
  final _nombreController = TextEditingController();
  final _emailController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _rfcController = TextEditingController();

  final _formPasswordKey = GlobalKey<FormState>();
  final _passwordActualController = TextEditingController();
  final _passwordNuevaController = TextEditingController();
  final _passwordConfirmarController = TextEditingController();
  bool _passwordVisible = false;

  bool _cargando = true;
  UsuarioDto? _usuario;
  String? _mensajeErrorCarga;

  bool _guardandoDatos = false;
  String? _mensajeErrorDatos;
  String? _mensajeExitoDatos;

  bool _cambiandoPassword = false;
  String? _mensajeErrorPassword;
  String? _mensajeExitoPassword;

  String get _miId => ref.read(authControllerProvider).valueOrNull!.usuarioId;

  @override
  void initState() {
    super.initState();
    _cargarPerfil();
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _emailController.dispose();
    _telefonoController.dispose();
    _rfcController.dispose();
    _passwordActualController.dispose();
    _passwordNuevaController.dispose();
    _passwordConfirmarController.dispose();
    super.dispose();
  }

  Future<void> _cargarPerfil() async {
    setState(() {
      _cargando = true;
      _mensajeErrorCarga = null;
    });
    try {
      final usuario = await ref.read(usuariosServiceProvider).obtener(_miId);
      if (!mounted) return;
      setState(() {
        _usuario = usuario;
        _nombreController.text = usuario.nombre;
        _emailController.text = usuario.email;
        _telefonoController.text = usuario.telefono ?? '';
        _rfcController.text = usuario.rfc ?? '';
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeErrorCarga = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _guardarDatos() async {
    if (!_formDatosKey.currentState!.validate()) return;

    setState(() {
      _guardandoDatos = true;
      _mensajeErrorDatos = null;
      _mensajeExitoDatos = null;
    });
    try {
      final nombreNuevo = _nombreController.text.trim();
      final actualizado = await ref.read(usuariosServiceProvider).actualizarMiPerfil(
            nombre: nombreNuevo,
            email: _emailController.text.trim(),
            rfc: _rfcController.text.trim().isEmpty ? null : _rfcController.text.trim(),
            telefono: _telefonoController.text.trim().isEmpty ? null : _telefonoController.text.trim(),
          );
      // Si el nombre cambió, se refleja de inmediato en el AppBar/Drawer —
      // ver AuthController.actualizarNombreSesion.
      await ref.read(authControllerProvider.notifier).actualizarNombreSesion(nombreNuevo);
      if (!mounted) return;
      setState(() {
        _usuario = actualizado;
        _mensajeExitoDatos = 'Tus datos se guardaron correctamente.';
      });
    } on ApiException catch (e) {
      setState(() => _mensajeErrorDatos = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardandoDatos = false);
    }
  }

  /// Abre el diálogo de confirmación (ver EliminarCuentaDialog) y, si la
  /// cuenta se eliminó (regresa `true`), avisa con un diálogo bloqueante y
  /// cierra la sesión local — el router (app_router.dart) regresa solo a
  /// /login en cuanto el estado de sesión queda en null.
  Future<void> _abrirEliminarCuenta() async {
    final eliminada = await showDialog<bool>(
      context: context,
      builder: (_) => const EliminarCuentaDialog(),
    );
    if (eliminada != true || !mounted) return;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AlertDialog(
        title: const Text('Cuenta eliminada'),
        content: const Text('Tu cuenta se eliminó correctamente. Vas a cerrar sesión.'),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
    if (mounted) await ref.read(authControllerProvider.notifier).cerrarSesion();
  }

  Future<void> _cambiarPassword() async {
    if (!_formPasswordKey.currentState!.validate()) return;
    if (_passwordNuevaController.text != _passwordConfirmarController.text) {
      setState(() => _mensajeErrorPassword = 'Las dos contraseñas nuevas no coinciden.');
      return;
    }

    setState(() {
      _cambiandoPassword = true;
      _mensajeErrorPassword = null;
      _mensajeExitoPassword = null;
    });
    try {
      await ref.read(usuariosServiceProvider).cambiarMiPassword(
            passwordActual: _passwordActualController.text,
            passwordNueva: _passwordNuevaController.text,
          );
      _passwordActualController.clear();
      _passwordNuevaController.clear();
      _passwordConfirmarController.clear();
      if (!mounted) return;
      setState(() => _mensajeExitoPassword = 'Tu contraseña se actualizó correctamente.');
    } on ApiException catch (e) {
      setState(() => _mensajeErrorPassword = e.mensaje);
    } finally {
      if (mounted) setState(() => _cambiandoPassword = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_usuario == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ErrorBanner(mensaje: _mensajeErrorCarga ?? 'No se pudo cargar tu perfil.'),
              const SizedBox(height: 12),
              FilledButton(onPressed: _cargarPerfil, child: const Text('Reintentar')),
            ],
          ),
        ),
      );
    }

    // Igual que en el alta/edición de usuario: solo se piden datos de
    // contacto (teléfono/RFC) si esta cuenta los tiene capturados — las de
    // sistema (Administrador semilla) no los traen (ver Usuario.ActualizarDatos).
    final tieneDatosDeContacto = _usuario!.tipoPersona != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formDatosKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Mis datos', style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 4),
                      Text(
                        'Rol: ${_usuario!.rol.etiqueta}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      if (_mensajeErrorDatos != null) ...[
                        ErrorBanner(mensaje: _mensajeErrorDatos!),
                        const SizedBox(height: 12),
                      ],
                      if (_mensajeExitoDatos != null) ...[
                        Text(_mensajeExitoDatos!, style: TextStyle(color: Colors.green.shade700)),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _nombreController,
                        decoration: InputDecoration(
                          labelText: _usuario!.tipoPersona == TipoPersona.moral
                              ? 'Empresa (razón social)'
                              : 'Nombre completo',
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
                            labelText: _usuario!.tipoPersona == TipoPersona.moral ? 'RFC' : 'RFC (opcional)',
                          ),
                          validator: (v) => (_usuario!.tipoPersona == TipoPersona.moral && (v == null || v.trim().isEmpty))
                              ? 'El RFC es obligatorio para persona moral.'
                              : null,
                        ),
                      ],
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: _guardandoDatos ? null : _guardarDatos,
                          child: _guardandoDatos
                              ? const SizedBox(
                                  height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Guardar datos'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formPasswordKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Cambiar contraseña', style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 16),
                      if (_mensajeErrorPassword != null) ...[
                        ErrorBanner(mensaje: _mensajeErrorPassword!),
                        const SizedBox(height: 12),
                      ],
                      if (_mensajeExitoPassword != null) ...[
                        Text(_mensajeExitoPassword!, style: TextStyle(color: Colors.green.shade700)),
                        const SizedBox(height: 12),
                      ],
                      TextFormField(
                        controller: _passwordActualController,
                        obscureText: !_passwordVisible,
                        decoration: const InputDecoration(labelText: 'Contraseña actual'),
                        validator: (v) => (v == null || v.isEmpty) ? 'Requerido.' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passwordNuevaController,
                        obscureText: !_passwordVisible,
                        decoration: const InputDecoration(labelText: 'Contraseña nueva'),
                        validator: (v) =>
                            (v == null || v.length < 8) ? 'Debe tener al menos 8 caracteres.' : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passwordConfirmarController,
                        obscureText: !_passwordVisible,
                        decoration: InputDecoration(
                          labelText: 'Confirma la contraseña nueva',
                          suffixIcon: IconButton(
                            icon: Icon(_passwordVisible ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => _passwordVisible = !_passwordVisible),
                          ),
                        ),
                        validator: (v) => (v == null || v.isEmpty) ? 'Requerido.' : null,
                      ),
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton(
                          onPressed: _cambiandoPassword ? null : _cambiarPassword,
                          child: _cambiandoPassword
                              ? const SizedBox(
                                  height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                              : const Text('Cambiar contraseña'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Card(
              color: Colors.red.shade50,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Zona de riesgo',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(color: Colors.red.shade900),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Eliminar tu cuenta borra tus datos personales de forma permanente y no se puede deshacer '
                      'desde la app.',
                      style: TextStyle(color: Colors.red.shade900),
                    ),
                    const SizedBox(height: 16),
                    Align(
                      alignment: Alignment.centerRight,
                      child: OutlinedButton(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.red.shade700,
                          side: BorderSide(color: Colors.red.shade700),
                        ),
                        onPressed: _abrirEliminarCuenta,
                        child: const Text('Eliminar mi cuenta'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

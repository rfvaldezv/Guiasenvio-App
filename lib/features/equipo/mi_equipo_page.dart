import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/usuario.dart';
import '../../services/usuarios_service.dart';

/// Pantalla exclusiva de Vendedor: da de alta usuarios ligados directamente
/// a sí mismo (mismo grupo/"corporativo") y muestra quiénes ya están en su
/// equipo. El rol (Agente — acceso restringido: cotizar, sus guías, su
/// cuenta corriente y facturar, sin poder a su vez armar su propio equipo)
/// y el agrupador (el propio vendedor) los decide el backend a partir del
/// JWT — ver UsuariosController.RegistrarEnMiGrupo/ListarMiEquipo.
class MiEquipoPage extends ConsumerStatefulWidget {
  const MiEquipoPage({super.key});

  @override
  ConsumerState<MiEquipoPage> createState() => _MiEquipoPageState();
}

class _MiEquipoPageState extends ConsumerState<MiEquipoPage> {
  final _formKey = GlobalKey<FormState>();
  final _nombreController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _rfcController = TextEditingController();
  TipoPersona _tipoPersona = TipoPersona.fisica;
  bool _passwordVisible = false;

  bool _cargandoEquipo = true;
  bool _registrando = false;
  String? _mensajeError;
  List<UsuarioDto> _equipo = [];

  @override
  void initState() {
    super.initState();
    _cargarEquipo();
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _telefonoController.dispose();
    _rfcController.dispose();
    super.dispose();
  }

  Future<void> _cargarEquipo() async {
    setState(() => _cargandoEquipo = true);
    try {
      final equipo = await ref.read(usuariosServiceProvider).listarMiEquipo();
      if (mounted) setState(() => _equipo = equipo);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoEquipo = false);
    }
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final nuevo = await ref.read(usuariosServiceProvider).registrarEnMiGrupo(
            RegistrarEnMiGrupoRequest(
              nombre: _nombreController.text.trim(),
              email: _emailController.text.trim(),
              password: _passwordController.text,
              tipoPersona: _tipoPersona,
              telefono: _telefonoController.text.trim(),
              rfc: _rfcController.text.trim().isEmpty ? null : _rfcController.text.trim(),
            ),
          );
      setState(() => _equipo = [..._equipo, nuevo]);
      _nombreController.clear();
      _emailController.clear();
      _passwordController.clear();
      _telefonoController.clear();
      _rfcController.clear();
      setState(() => _tipoPersona = TipoPersona.fisica);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${nuevo.nombre} se agregó a tu equipo.')),
        );
      }
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _registrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // El Drawer ya oculta "Mi equipo" si no tienes el permiso (ver
    // app_scaffold.dart) — esto es un respaldo por si se llega aquí por otra
    // vía (p. ej. tecleando la ruta a mano): la Api de todas formas rechaza
    // el alta (ver RegistrarUsuarioCommandHandler), pero así se explica antes
    // de que la persona llene el formulario para nada.
    final puedeRegistrar = ref.watch(authControllerProvider).valueOrNull?.puedeRegistrarUsuarios ?? false;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
            if (!puedeRegistrar)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Tu cuenta todavía no tiene permiso para dar de alta usuarios. Pide a un administrador que te lo habilite.',
                  ),
                ),
              ),
            if (puedeRegistrar)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text('Agregar a mi equipo', style: Theme.of(context).textTheme.titleLarge),
                      const SizedBox(height: 4),
                      Text(
                        'Queda ligado directamente a ti: cotiza con tu misma lista de precios.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<TipoPersona>(
                        initialValue: _tipoPersona,
                        decoration: const InputDecoration(labelText: 'Tipo de persona'),
                        items: TipoPersona.values
                            .map((t) => DropdownMenuItem(value: t, child: Text(t.etiqueta)))
                            .toList(),
                        onChanged: (valor) => setState(() => _tipoPersona = valor ?? _tipoPersona),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _nombreController,
                        decoration: InputDecoration(
                          labelText:
                              _tipoPersona == TipoPersona.fisica ? 'Nombre completo' : 'Empresa (razón social)',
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
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: !_passwordVisible,
                        decoration: InputDecoration(
                          labelText: 'Contraseña',
                          suffixIcon: IconButton(
                            icon: Icon(_passwordVisible ? Icons.visibility_off : Icons.visibility),
                            onPressed: () => setState(() => _passwordVisible = !_passwordVisible),
                          ),
                        ),
                        validator: (v) => (v == null || v.length < 8) ? 'Mínimo 8 caracteres.' : null,
                      ),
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
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _registrando ? null : _registrar,
                        child: _registrando
                            ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                            : const Text('Registrar'),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Mi equipo', style: Theme.of(context).textTheme.titleLarge),
                    const SizedBox(height: 12),
                    if (_cargandoEquipo)
                      const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
                    else if (_equipo.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('Todavía no tienes a nadie en tu equipo.'),
                      )
                    else
                      for (final miembro in _equipo)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(child: Text(miembro.nombre.trim().isNotEmpty ? miembro.nombre.trim()[0].toUpperCase() : '?')),
                          title: Text(miembro.nombre),
                          subtitle: Text(miembro.email),
                          trailing: miembro.activo
                              ? null
                              : const Chip(label: Text('Inactivo'), visualDensity: VisualDensity.compact),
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

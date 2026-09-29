import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/usuario.dart';
import '../../services/usuarios_service.dart';

// Mostrador se mantiene solo por compatibilidad — el auto-registro público
// ya no lo usa (ver AuthController.Registrar), Agente es su reemplazo.
const _rolesDisponibles = [
  RolUsuario.vendedor,
  RolUsuario.agente,
  RolUsuario.mostrador,
  RolUsuario.administrador,
  RolUsuario.soporte,
  RolUsuario.administrativo,
];

/// Diálogo de alta libre de un Administrador (UsuariosController.Registrar):
/// compartido por "Usuarios" (cualquier rol, ver [rolFijo] null) y
/// "Vendedores" (rol fijo en Vendedor, oculta el selector — ver [rolFijo]).
/// Al confirmarse, hace pop con el [UsuarioDto] recién creado; si se
/// cancela, hace pop con null.
class AltaUsuarioDialog extends ConsumerStatefulWidget {
  const AltaUsuarioDialog({super.key, required this.vendedores, this.rolFijo});

  /// Candidatos a corporativo/agrupador — solo aplica cuando el rol elegido
  /// (o [rolFijo]) es Vendedor.
  final List<UsuarioDto> vendedores;

  /// Si viene distinto de null, el rol queda fijo y no se muestra su
  /// selector — usado desde el catálogo de Vendedores, donde no tiene
  /// sentido dar de alta con otro rol.
  final RolUsuario? rolFijo;

  @override
  ConsumerState<AltaUsuarioDialog> createState() => _AltaUsuarioDialogState();
}

class _AltaUsuarioDialogState extends ConsumerState<AltaUsuarioDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nombreController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _rfcController = TextEditingController();
  late RolUsuario _rol = widget.rolFijo ?? RolUsuario.vendedor;
  TipoPersona _tipoPersona = TipoPersona.fisica;
  String? _agrupadorId;
  bool _esCorporativo = false;
  bool _puedeRegistrarUsuarios = false;
  final Set<PermisoAdministrativo> _permisosAdministrativos = {};
  String? _referidoPorVendedorId;
  bool _pagaBono = false;
  TipoBonoReferido _tipoBonoReferido = TipoBonoReferido.unico;
  final _montoBonoReferidoController = TextEditingController();
  bool _passwordVisible = false;
  bool _registrando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _nombreController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _telefonoController.dispose();
    _rfcController.dispose();
    _montoBonoReferidoController.dispose();
    super.dispose();
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final usuariosService = ref.read(usuariosServiceProvider);
      var nuevo = await usuariosService.registrar(
        RegistrarUsuarioRequest(
          nombre: _nombreController.text.trim(),
          email: _emailController.text.trim(),
          password: _passwordController.text,
          rol: _rol,
          tipoPersona: _tipoPersona,
          telefono: _telefonoController.text.trim(),
          rfc: _rfcController.text.trim().isEmpty ? null : _rfcController.text.trim(),
          usuarioAgrupadorId: (_rol == RolUsuario.vendedor || _rol == RolUsuario.agente) ? _agrupadorId : null,
          esCorporativo: _rol == RolUsuario.vendedor && _esCorporativo,
          puedeRegistrarUsuarios: _rol == RolUsuario.vendedor && _puedeRegistrarUsuarios,
          referidoPorVendedorId: _rol == RolUsuario.vendedor ? _referidoPorVendedorId : null,
          tipoBonoReferido:
              (_rol == RolUsuario.vendedor && _referidoPorVendedorId != null && _pagaBono) ? _tipoBonoReferido : null,
          montoBonoReferido: (_rol == RolUsuario.vendedor && _referidoPorVendedorId != null && _pagaBono)
              ? double.tryParse(_montoBonoReferidoController.text.trim())
              : null,
        ),
      );

      // El alta no acepta permisos directamente (ver RegistrarUsuarioCommand
      // — un Administrativo nace sin ninguna cachucha) así que, si se
      // marcó alguna aquí, se asignan justo después con la misma llamada
      // que usa PermisosAdministrativosDialog, y se vuelve a pedir el
      // usuario para que el UsuarioDto que se regresa ya las traiga.
      if (_rol == RolUsuario.administrativo && _permisosAdministrativos.isNotEmpty) {
        for (final permiso in _permisosAdministrativos) {
          await usuariosService.asignarPermisoAdministrativo(nuevo.id, permiso);
        }
        nuevo = await usuariosService.obtener(nuevo.id);
      }

      if (mounted) Navigator.of(context).pop(nuevo);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _registrando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Dar de alta un usuario'),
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
                if (widget.rolFijo == null) ...[
                  DropdownButtonFormField<RolUsuario>(
                    initialValue: _rol,
                    decoration: const InputDecoration(labelText: 'Rol'),
                    items: _rolesDisponibles.map((r) => DropdownMenuItem(value: r, child: Text(r.etiqueta))).toList(),
                    onChanged: (valor) => setState(() {
                      _rol = valor ?? _rol;
                      if (_rol != RolUsuario.vendedor && _rol != RolUsuario.agente) _agrupadorId = null;
                      if (_rol != RolUsuario.administrativo) _permisosAdministrativos.clear();
                    }),
                  ),
                  const SizedBox(height: 12),
                ],
                if (_rol == RolUsuario.vendedor || _rol == RolUsuario.agente) ...[
                  DropdownButtonFormField<String?>(
                    initialValue: _agrupadorId,
                    decoration: InputDecoration(
                      labelText: _rol == RolUsuario.agente
                          ? 'Vendedor al que queda ligado (opcional)'
                          : 'Corporativo / agrupador / pool (opcional)',
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(_rol == RolUsuario.agente
                            ? 'Ninguno (queda con el vendedor mostrador por default)'
                            : 'Ninguno (vendedor independiente)'),
                      ),
                      for (final v in widget.vendedores)
                        DropdownMenuItem<String?>(value: v.id, child: Text(v.nombre)),
                    ],
                    onChanged: (valor) => setState(() => _agrupadorId = valor),
                  ),
                  const SizedBox(height: 4),
                ],
                if (_rol == RolUsuario.vendedor) ...[
                  CheckboxListTile(
                    value: _esCorporativo,
                    onChanged: (valor) => setState(() => _esCorporativo = valor ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Es corporativo / pool'),
                    subtitle: const Text('Aparece con su propia sección en "Vendedores" aunque todavía no tenga miembros.'),
                  ),
                  CheckboxListTile(
                    value: _puedeRegistrarUsuarios,
                    onChanged: (valor) => setState(() => _puedeRegistrarUsuarios = valor ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Puede dar de alta usuarios'),
                    subtitle: const Text('Permite que este vendedor registre usuarios en "Mi equipo". Por default: no.'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String?>(
                    initialValue: _referidoPorVendedorId,
                    decoration: const InputDecoration(labelText: 'Recomendado por (opcional)'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('Nadie lo recomendó')),
                      for (final v in widget.vendedores)
                        DropdownMenuItem<String?>(value: v.id, child: Text(v.nombre)),
                    ],
                    onChanged: (valor) => setState(() {
                      _referidoPorVendedorId = valor;
                      if (valor == null) _pagaBono = false;
                    }),
                  ),
                  if (_referidoPorVendedorId != null) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Si se le paga bono, la recomendación queda pendiente de aprobación — solo cuando un '
                      'Administrador la apruebe empieza a generar bono para quien lo recomendó. Si no se le paga '
                      'bono, solo queda registrado quién lo recomendó, sin nada que aprobar.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    CheckboxListTile(
                      value: _pagaBono,
                      onChanged: (valor) => setState(() => _pagaBono = valor ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('¿Se le paga bono por esta recomendación?'),
                    ),
                    if (_pagaBono) ...[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<TipoBonoReferido>(
                        initialValue: _tipoBonoReferido,
                        decoration: const InputDecoration(labelText: 'Esquema del bono'),
                        items: TipoBonoReferido.values.map((t) => DropdownMenuItem(value: t, child: Text(t.etiqueta))).toList(),
                        onChanged: (valor) => setState(() => _tipoBonoReferido = valor ?? _tipoBonoReferido),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _montoBonoReferidoController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: _tipoBonoReferido == TipoBonoReferido.porcentaje
                              ? 'Porcentaje del bono (%)'
                              : 'Monto del bono (\$)',
                        ),
                        validator: (v) {
                          if (_referidoPorVendedorId == null || !_pagaBono) return null;
                          final monto = double.tryParse((v ?? '').trim());
                          if (monto == null || monto <= 0) return 'Requerido, mayor a 0.';
                          if (_tipoBonoReferido == TipoBonoReferido.porcentaje && monto > 100) {
                            return 'No puede ser mayor a 100%.';
                          }
                          return null;
                        },
                      ),
                    ],
                  ],
                  const SizedBox(height: 8),
                ],
                if (_rol == RolUsuario.administrativo) ...[
                  Text('Cachuchas (opcional, se pueden ajustar después)', style: Theme.of(context).textTheme.bodySmall),
                  for (final permiso in PermisoAdministrativo.values)
                    CheckboxListTile(
                      value: _permisosAdministrativos.contains(permiso),
                      onChanged: (valor) => setState(() {
                        if (valor ?? false) {
                          _permisosAdministrativos.add(permiso);
                        } else {
                          _permisosAdministrativos.remove(permiso);
                        }
                      }),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: Text(permiso.etiqueta),
                    ),
                  const SizedBox(height: 8),
                ],
                DropdownButtonFormField<TipoPersona>(
                  initialValue: _tipoPersona,
                  decoration: const InputDecoration(labelText: 'Tipo de persona'),
                  items: TipoPersona.values.map((t) => DropdownMenuItem(value: t, child: Text(t.etiqueta))).toList(),
                  onChanged: (valor) => setState(() => _tipoPersona = valor ?? _tipoPersona),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _nombreController,
                  decoration: InputDecoration(
                    labelText: _tipoPersona == TipoPersona.fisica ? 'Nombre completo' : 'Empresa (razón social)',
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

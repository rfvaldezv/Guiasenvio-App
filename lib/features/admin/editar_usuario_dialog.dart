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
/// Si es Vendedor, sí muestra (de solo lectura) a qué corporativo/vendedor
/// superior pertenece — para cambiarlo, "Cambiar corporativo" en la lista,
/// no aquí (mismo motivo que rol/activo: un solo camino de escritura).
/// Si [usuario] es Vendedor, también deja ver/alternar "Es corporativo" y
/// "Puede dar de alta usuarios" (mismos endpoints que ya usaba
/// "Vendedores", MarcarCorporativo/EstablecerPuedeRegistrarUsuarios — no hay
/// dos candados distintos, solo un segundo lugar para tocar el mismo),
/// fijar/corregir quién lo recomendó y si esa recomendación paga bono (ver
/// [vendedores] y UsuariosController.EstablecerReferido) — a diferencia de
/// como nació esto (solo capturable al alta), ahora también se puede tocar
/// después, porque el bono es variable: a veces sí se pacta y a veces no —
/// y, por separado, el markup con el que revende a su equipo y la comisión
/// que cobra sobre lo que venda toda su red hacia abajo (ver
/// Usuario.PorcentajeMarkupPropio/PorcentajeComisionSobreEquipo y
/// UsuariosController.EstablecerMarkupPropio/EstablecerComisionSobreEquipo).
/// Compartido por ambos catálogos. Al confirmarse (o si se canceló pero ya
/// se alternó corporativo/puede-dar-de-alta/referido/markup/comisión), hace
/// pop con un [UsuarioDto] — quien lo abre debe recargar su lista en ambos
/// casos; si de verdad no cambió nada, hace pop con null.
class EditarUsuarioDialog extends ConsumerStatefulWidget {
  const EditarUsuarioDialog({super.key, required this.usuario, this.vendedores = const []});

  final UsuarioDto usuario;

  /// Candidatos a "quién lo recomendó" — solo se usa cuando [usuario].rol es
  /// Vendedor; se excluye al propio [usuario] de la lista (un vendedor no
  /// puede recomendarse a sí mismo, ver EstablecerReferidoCommand).
  final List<UsuarioDto> vendedores;

  @override
  ConsumerState<EditarUsuarioDialog> createState() => _EditarUsuarioDialogState();
}

class _EditarUsuarioDialogState extends ConsumerState<EditarUsuarioDialog> {
  final _formKey = GlobalKey<FormState>();
  late final _nombreController = TextEditingController(text: widget.usuario.nombre);
  late final _emailController = TextEditingController(text: widget.usuario.email);
  late final _telefonoController = TextEditingController(text: widget.usuario.telefono ?? '');
  late final _rfcController = TextEditingController(text: widget.usuario.rfc ?? '');

  // Antes esto se quedaba en null y ESCONDÍA Tipo de persona/Teléfono/RFC
  // cuando el usuario todavía no tenía esos datos capturados (cuentas viejas
  // o dadas de alta antes de que existiera el campo) — sin forma de
  // completarlos después desde aquí, aunque el backend sí lo permite
  // (ActualizarUsuarioCommand acepta TipoPersona? libremente). Ahora se
  // muestran siempre, con Física como default, igual que en el alta.
  late TipoPersona _tipoPersona = widget.usuario.tipoPersona ?? TipoPersona.fisica;

  // Es corporativo/Puede dar de alta usuarios sí se pueden ver y tocar
  // aquí (mismos endpoints que ya usaba "Vendedores", solo alternan
  // inmediatamente, no esperan a "Guardar") — el rol, el agrupador y
  // activo/inactivo siguen fuera a propósito: ya tienen su propio botón
  // dedicado ("Cambiar rol"/"Reasignar vendedor"/"Desactivar") y duplicar
  // ese candado aquí abriría dos caminos para cambiar lo mismo.
  late bool _esCorporativo = widget.usuario.esCorporativo;
  late bool _puedeRegistrarUsuarios = widget.usuario.puedeRegistrarUsuarios;
  bool _procesandoToggle = false;

  // Sección de referido/bono: tiene su propio botón "Guardar recomendación"
  // y su propia validación manual (no usa _formKey) para que un dato
  // incompleto aquí nunca bloquee el "Guardar" del resto del formulario, ni
  // al revés. _referidoPorVendedorId y el bono son independientes: puede
  // haber referidor sin bono (_pagaBono en false), pero nunca bono sin
  // referidor — el dropdown en null fuerza _pagaBono a false.
  late String? _referidoPorVendedorId = widget.usuario.referidoPorVendedorId;
  late bool _pagaBono = widget.usuario.tipoBonoReferido != null;
  late TipoBonoReferido _tipoBonoReferido = widget.usuario.tipoBonoReferido ?? TipoBonoReferido.unico;
  late final _montoBonoReferidoController = TextEditingController(text: _montoInicial());
  late EstadoReferido? _estadoReferidoActual = widget.usuario.estadoReferido;
  bool _guardandoReferido = false;
  String? _mensajeErrorReferido;

  // Precios/comisión de equipo: también su propio botón de guardado y su
  // propia validación, independiente del resto — ver
  // Usuario.PorcentajeMarkupPropio/PorcentajeComisionSobreEquipo. Ambos son
  // 0-100 o vacío (null); vacío significa "sin configurar", no cero.
  late final _markupPropioController =
      TextEditingController(text: widget.usuario.porcentajeMarkupPropio?.toStringAsFixed(2) ?? '');
  late final _comisionSobreEquipoController =
      TextEditingController(text: widget.usuario.porcentajeComisionSobreEquipo?.toStringAsFixed(2) ?? '');
  bool _guardandoJerarquiaPrecios = false;
  String? _mensajeErrorJerarquiaPrecios;

  /// Nombre del corporativo/vendedor superior al que pertenece [widget.usuario]
  /// (ver Usuario.UsuarioAgrupadorId) — null si es independiente. Solo de
  /// lectura aquí (para cambiarlo, "Cambiar corporativo" en la lista, ver
  /// usuarios_page.dart/vendedores_page.dart) para no abrir un segundo
  /// camino de escritura sobre lo mismo.
  String? get _nombreCorporativo {
    final agrupadorId = widget.usuario.usuarioAgrupadorId;
    if (agrupadorId == null) return null;
    final agrupador = widget.vendedores.where((v) => v.id == agrupadorId).toList();
    return agrupador.isEmpty ? 'Corporativo (#${agrupadorId.substring(0, 8)})' : agrupador.first.nombre;
  }

  String _montoInicial() {
    final monto = widget.usuario.montoBonoReferido;
    if (monto == null) return '';
    return widget.usuario.tipoBonoReferido == TipoBonoReferido.porcentaje
        ? monto.toStringAsFixed(0)
        : monto.toStringAsFixed(2);
  }

  /// true en cuanto se aplica algún cambio inmediato (corporativo/puede dar
  /// de alta/referido) — si el usuario después cierra con "Cancelar" sin
  /// tocar nombre/email/etc., igual hay que avisarle a quien abrió el
  /// diálogo que recargue la lista, porque esos cambios ya se guardaron en
  /// el backend.
  bool _seCambioAlgoInmediato = false;

  bool _guardando = false;
  String? _mensajeError;

  Future<void> _alternarCorporativo() async {
    setState(() => _procesandoToggle = true);
    try {
      final nuevoValor = !_esCorporativo;
      await ref.read(usuariosServiceProvider).marcarCorporativo(widget.usuario.id, nuevoValor);
      setState(() {
        _esCorporativo = nuevoValor;
        _seCambioAlgoInmediato = true;
      });
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _procesandoToggle = false);
    }
  }

  Future<void> _alternarPuedeRegistrarUsuarios() async {
    setState(() => _procesandoToggle = true);
    try {
      final nuevoValor = !_puedeRegistrarUsuarios;
      await ref.read(usuariosServiceProvider).establecerPuedeRegistrarUsuarios(widget.usuario.id, nuevoValor);
      setState(() {
        _puedeRegistrarUsuarios = nuevoValor;
        _seCambioAlgoInmediato = true;
      });
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _procesandoToggle = false);
    }
  }

  Future<void> _guardarReferido() async {
    setState(() {
      _guardandoReferido = true;
      _mensajeErrorReferido = null;
    });

    double? monto;
    if (_pagaBono) {
      monto = double.tryParse(_montoBonoReferidoController.text.trim());
      if (monto == null || monto <= 0) {
        setState(() {
          _guardandoReferido = false;
          _mensajeErrorReferido = 'El monto del bono es requerido y debe ser mayor a 0.';
        });
        return;
      }
      if (_tipoBonoReferido == TipoBonoReferido.porcentaje && monto > 100) {
        setState(() {
          _guardandoReferido = false;
          _mensajeErrorReferido = 'Un porcentaje de bono no puede ser mayor a 100.';
        });
        return;
      }
    }

    try {
      final actualizado = await ref.read(usuariosServiceProvider).establecerReferido(
            widget.usuario.id,
            referidoPorVendedorId: _referidoPorVendedorId,
            tipoBonoReferido: _pagaBono ? _tipoBonoReferido : null,
            montoBonoReferido: _pagaBono ? monto : null,
          );
      setState(() {
        _estadoReferidoActual = actualizado.estadoReferido;
        _seCambioAlgoInmediato = true;
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Recomendación guardada.')));
      }
    } on ApiException catch (e) {
      setState(() => _mensajeErrorReferido = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardandoReferido = false);
    }
  }

  /// Parsea un porcentaje 0-100 desde el texto capturado; vacío devuelve
  /// null (sin configurar). Devuelve `(valor, error)` — si `error` no es
  /// null, `valor` se ignora.
  (double?, String?) _parsearPorcentaje(String texto, String etiqueta) {
    final limpio = texto.trim();
    if (limpio.isEmpty) return (null, null);
    final valor = double.tryParse(limpio);
    if (valor == null) return (null, '$etiqueta no es un número válido.');
    if (valor < 0 || valor > 100) return (null, '$etiqueta debe estar entre 0 y 100.');
    return (valor, null);
  }

  Future<void> _guardarJerarquiaPrecios() async {
    setState(() {
      _guardandoJerarquiaPrecios = true;
      _mensajeErrorJerarquiaPrecios = null;
    });

    final (markup, errorMarkup) = _parsearPorcentaje(_markupPropioController.text, 'El markup');
    if (errorMarkup != null) {
      setState(() {
        _guardandoJerarquiaPrecios = false;
        _mensajeErrorJerarquiaPrecios = errorMarkup;
      });
      return;
    }
    final (comision, errorComision) = _parsearPorcentaje(_comisionSobreEquipoController.text, 'La comisión');
    if (errorComision != null) {
      setState(() {
        _guardandoJerarquiaPrecios = false;
        _mensajeErrorJerarquiaPrecios = errorComision;
      });
      return;
    }

    try {
      final servicio = ref.read(usuariosServiceProvider);
      await servicio.establecerMarkupPropio(widget.usuario.id, markup);
      await servicio.establecerComisionSobreEquipo(widget.usuario.id, comision);
      setState(() => _seCambioAlgoInmediato = true);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Precios y comisión de equipo guardados.')));
      }
    } on ApiException catch (e) {
      setState(() => _mensajeErrorJerarquiaPrecios = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardandoJerarquiaPrecios = false);
    }
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _emailController.dispose();
    _telefonoController.dispose();
    _rfcController.dispose();
    _montoBonoReferidoController.dispose();
    _markupPropioController.dispose();
    _comisionSobreEquipoController.dispose();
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
    final candidatosReferidor = widget.vendedores.where((v) => v.id != widget.usuario.id).toList();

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
                if (widget.usuario.rol == RolUsuario.vendedor) ...[
                  const Divider(height: 24),
                  CheckboxListTile(
                    value: _esCorporativo,
                    onChanged: _procesandoToggle ? null : (_) => _alternarCorporativo(),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Es corporativo / pool'),
                  ),
                  CheckboxListTile(
                    value: _puedeRegistrarUsuarios,
                    onChanged: _procesandoToggle ? null : (_) => _alternarPuedeRegistrarUsuarios(),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text('Puede dar de alta usuarios'),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _nombreCorporativo != null ? 'Pertenece a: $_nombreCorporativo' : 'Vendedor independiente (sin corporativo)',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const Divider(height: 24),
                  Text('Recomendado por', style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 4),
                  if (_mensajeErrorReferido != null) ...[
                    ErrorBanner(mensaje: _mensajeErrorReferido!),
                    const SizedBox(height: 8),
                  ],
                  DropdownButtonFormField<String?>(
                    initialValue: _referidoPorVendedorId,
                    decoration: const InputDecoration(labelText: 'Recomendado por'),
                    items: [
                      const DropdownMenuItem<String?>(value: null, child: Text('N/A — nadie lo recomendó')),
                      for (final v in candidatosReferidor) DropdownMenuItem<String?>(value: v.id, child: Text(v.nombre)),
                    ],
                    onChanged: (valor) => setState(() {
                      _referidoPorVendedorId = valor;
                      if (valor == null) _pagaBono = false;
                    }),
                  ),
                  if (_referidoPorVendedorId != null) ...[
                    CheckboxListTile(
                      value: _pagaBono,
                      onChanged: (valor) => setState(() => _pagaBono = valor ?? false),
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      title: const Text('¿Se le paga bono por esta recomendación?'),
                    ),
                    if (_pagaBono) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Fijar o cambiar el bono deja la recomendación pendiente de aprobación de nuevo, '
                        'aunque ya estuviera aprobada — solo entonces empieza (o vuelve) a generar bono para '
                        'quien lo recomendó.',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<TipoBonoReferido>(
                        initialValue: _tipoBonoReferido,
                        decoration: const InputDecoration(labelText: 'Esquema del bono'),
                        items: TipoBonoReferido.values
                            .map((t) => DropdownMenuItem(value: t, child: Text(t.etiqueta)))
                            .toList(),
                        onChanged: (valor) => setState(() => _tipoBonoReferido = valor ?? _tipoBonoReferido),
                      ),
                      const SizedBox(height: 12),
                      TextField(
                        controller: _montoBonoReferidoController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: InputDecoration(
                          labelText: _tipoBonoReferido == TipoBonoReferido.porcentaje
                              ? 'Porcentaje del bono (%)'
                              : 'Monto del bono (\$)',
                        ),
                      ),
                    ],
                    if (_estadoReferidoActual != null) ...[
                      const SizedBox(height: 8),
                      Text('Estado actual: ${_estadoReferidoActual!.etiqueta}',
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ],
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(
                      onPressed: _guardandoReferido ? null : _guardarReferido,
                      child: _guardandoReferido
                          ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Guardar recomendación'),
                    ),
                  ),
                  const Divider(height: 24),
                  Text('Precios y comisión de equipo', style: Theme.of(context).textTheme.labelMedium),
                  const SizedBox(height: 4),
                  Text(
                    'El markup se cobra a los vendedores que este usuario registre debajo de sí — nunca cambia '
                    'lo que este mismo usuario ve o paga. La comisión de equipo se cobra sobre TODO lo que venda '
                    'su red hacia abajo (directos o no), calculada sobre el precio de este usuario, no sobre el '
                    'precio final de quien vendió. Ninguna de las dos requiere aprobación.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 8),
                  if (_mensajeErrorJerarquiaPrecios != null) ...[
                    ErrorBanner(mensaje: _mensajeErrorJerarquiaPrecios!),
                    const SizedBox(height: 8),
                  ],
                  TextField(
                    controller: _markupPropioController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Markup para su equipo (%, vacío = sin markup)'),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _comisionSobreEquipoController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Comisión sobre su equipo (%, vacío = sin comisión)'),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: OutlinedButton(
                      onPressed: _guardandoJerarquiaPrecios ? null : _guardarJerarquiaPrecios,
                      child: _guardandoJerarquiaPrecios
                          ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                          : const Text('Guardar precios y comisión'),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed:
              _guardando ? null : () => Navigator.of(context).pop(_seCambioAlgoInmediato ? widget.usuario : null),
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

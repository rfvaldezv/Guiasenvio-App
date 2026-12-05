import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/usuario.dart';
import '../../services/usuarios_service.dart';
import 'alta_usuario_dialog.dart';
import 'cambiar_rol_dialog.dart';
import 'editar_usuario_dialog.dart';
import 'permisos_administrativos_dialog.dart';
import 'reasignar_vendedor_dialog.dart';

/// Pantalla exclusiva de Administrador: catálogo general de usuarios
/// (Administrador, Vendedor, Agente, Mostrador, Soporte, Administrativo —
/// nunca Invitado, la única cuenta reservada y compartida del sistema) con
/// búsqueda y filtros, más el alta libre de cualquier rol
/// (UsuariosController.Registrar/ListarUsuarios). A diferencia de
/// "Vendedores" (especializada en la relación de corporativo/agrupador),
/// aquí se ve y se gestiona cualquier cuenta.
class UsuariosPage extends ConsumerStatefulWidget {
  const UsuariosPage({super.key});

  @override
  ConsumerState<UsuariosPage> createState() => _UsuariosPageState();
}

const _filtrosRol = [
  null,
  RolUsuario.administrador,
  RolUsuario.vendedor,
  RolUsuario.agente,
  RolUsuario.mostrador,
  RolUsuario.soporte,
  RolUsuario.administrativo,
];
const _filtrosEstado = [null, true, false];
const _filtrosOrigen = [null, ...OrigenAlta.values];
const _filtrosVinculado = [null, true, false];
const _filtrosEmailConfirmado = [null, true, false];

class _UsuariosPageState extends ConsumerState<UsuariosPage> {
  final _busquedaController = TextEditingController();
  Timer? _debounce;
  RolUsuario? _filtroRol;
  bool? _filtroActivo;
  OrigenAlta? _filtroOrigen;
  bool? _filtroVinculadoAVendedor;
  bool? _filtroEmailConfirmado;

  /// Rango de fecha de alta — ambos extremos son inclusivos por día (ver
  /// UsuariosController.ListarUsuarios), así que no hace falta ajustar horas
  /// aquí antes de mandarlos al backend.
  DateTimeRange? _filtroRangoFechaAlta;

  bool _cargando = true;
  String? _mensajeError;
  List<UsuarioDto> _usuarios = [];
  final Set<String> _procesando = {};

  // Para el selector de corporativo del diálogo de alta — solo vendedores,
  // sin filtro, independiente de lo que esté buscando/filtrando arriba.
  List<UsuarioDto> _vendedoresParaCorporativo = [];

  String get _miId => ref.read(authControllerProvider).valueOrNull!.usuarioId;

  @override
  void initState() {
    super.initState();
    _cargar();
    _cargarVendedoresParaCorporativo();
  }

  @override
  void dispose() {
    _busquedaController.dispose();
    _debounce?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      final usuarios = await ref.read(usuariosServiceProvider).listarUsuarios(
            busqueda: _busquedaController.text.trim().isEmpty ? null : _busquedaController.text.trim(),
            rol: _filtroRol,
            activo: _filtroActivo,
            origen: _filtroOrigen,
            fechaAltaDesde: _filtroRangoFechaAlta?.start,
            fechaAltaHasta: _filtroRangoFechaAlta?.end,
            vinculadoAVendedor: _filtroVinculadoAVendedor,
            emailConfirmado: _filtroEmailConfirmado,
          );
      if (mounted) setState(() => _usuarios = usuarios);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _cargarVendedoresParaCorporativo() async {
    try {
      final vendedores = await ref.read(usuariosServiceProvider).listarVendedores();
      if (mounted) setState(() => _vendedoresParaCorporativo = vendedores);
    } on ApiException {
      // El selector de corporativo simplemente queda vacío si esto falla —
      // no es motivo para bloquear el resto de la pantalla.
    }
  }

  void _onBusquedaCambia(String _) {
    setState(() {}); // refresca de inmediato el ícono de "limpiar" del campo
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), _cargar);
  }

  Future<void> _abrirAlta() async {
    final nuevo = await showDialog<UsuarioDto>(
      context: context,
      builder: (_) => AltaUsuarioDialog(vendedores: _vendedoresParaCorporativo),
    );
    if (nuevo == null) return;
    if (nuevo.rol == RolUsuario.vendedor) {
      setState(() => _vendedoresParaCorporativo = [..._vendedoresParaCorporativo, nuevo]);
    }
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${nuevo.nombre} se dio de alta como ${nuevo.rol.etiqueta}.')),
      );
    }
    _cargar();
  }

  Future<void> _editar(UsuarioDto usuario) async {
    final actualizado = await showDialog<UsuarioDto>(
      context: context,
      builder: (_) => EditarUsuarioDialog(usuario: usuario, vendedores: _vendedoresParaCorporativo),
    );
    if (actualizado == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Datos actualizados.')));
    }
    _cargar();
  }

  /// Corrige el rol de un usuario ya existente (ver CambiarRolDialog) —
  /// antes de esto no había forma de arreglar un rol mal capturado al alta
  /// salvo desactivar y volver a dar de alta.
  Future<void> _cambiarRol(UsuarioDto usuario) async {
    final actualizado = await showDialog<UsuarioDto>(
      context: context,
      builder: (_) => CambiarRolDialog(usuario: usuario),
    );
    if (actualizado == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${actualizado.nombre} ahora es ${actualizado.rol.etiqueta}.')),
      );
    }
    _cargar();
    _cargarVendedoresParaCorporativo();
  }

  /// Administra las cachuchas de un Usuario Administrativo ya existente —
  /// ver PermisosAdministrativosDialog.
  Future<void> _abrirPermisos(UsuarioDto usuario) async {
    final seModificoAlgo = await showDialog<bool>(
      context: context,
      builder: (_) => PermisosAdministrativosDialog(usuario: usuario),
    );
    if (seModificoAlgo == true) _cargar();
  }

  /// Reasigna a qué vendedor queda ligado un Agente — típicamente para
  /// pasarlo del vendedor mostrador por default (auto-registro) a un
  /// vendedor real (ver ReasignarVendedorDialog).
  Future<void> _reasignarVendedor(UsuarioDto usuario) async {
    final actualizado = await showDialog<bool>(
      context: context,
      builder: (_) => ReasignarVendedorDialog(agente: usuario, vendedores: _vendedoresParaCorporativo),
    );
    if (actualizado != true) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${usuario.nombre} se reasignó correctamente.')),
      );
    }
    _cargar();
  }

  /// Nombre del vendedor que recomendó a [usuario] — mismo criterio que
  /// vendedores_page.dart._nombreReferidor, reusando el catálogo de
  /// vendedores ya cargado para el selector de corporativo del alta.
  String _nombreReferidor(UsuarioDto usuario) {
    final referidorId = usuario.referidoPorVendedorId;
    if (referidorId == null) return 'N/A';
    final referidor = _vendedoresParaCorporativo.where((v) => v.id == referidorId).toList();
    return referidor.isEmpty ? 'Vendedor #${referidorId.substring(0, 8)}' : referidor.first.nombre;
  }

  /// Esquema + monto del bono por recomendación — 'N/A' si [usuario] no fue
  /// recomendado por nadie (ver Usuario.TipoBonoReferido/MontoBonoReferido
  /// en el backend). El esquema no cambia después del alta (solo se
  /// aprueba/rechaza, ver AprobarReferidoCommand/RechazarReferidoCommand),
  /// así que este texto es de solo lectura.
  String _formatoBono(UsuarioDto usuario) {
    if (usuario.referidoPorVendedorId == null) return 'N/A';
    final esquema = usuario.tipoBonoReferido?.etiqueta ?? 'N/A';
    final monto = usuario.montoBonoReferido;
    final montoTexto = monto == null
        ? 'N/A'
        : (usuario.tipoBonoReferido == TipoBonoReferido.porcentaje
            ? '${monto.toStringAsFixed(0)}%'
            : '\$${monto.toStringAsFixed(2)}');
    return '$esquema · $montoTexto';
  }

  /// Complementa al checkbox del alta (ver Usuario.EsCorporativo) — antes
  /// solo se podía tocar desde "Vendedores"; ahora también desde aquí, sin
  /// duplicar el candado de dueño (mismo endpoint,
  /// UsuariosController.MarcarCorporativo).
  Future<void> _alternarCorporativo(UsuarioDto usuario) async {
    setState(() => _procesando.add(usuario.id));
    try {
      await ref.read(usuariosServiceProvider).marcarCorporativo(usuario.id, !usuario.esCorporativo);
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(usuario.id));
    }
  }

  /// Complementa al checkbox del alta (ver Usuario.PuedeRegistrarUsuarios) —
  /// ver [_alternarCorporativo].
  Future<void> _alternarPuedeRegistrarUsuarios(UsuarioDto usuario) async {
    setState(() => _procesando.add(usuario.id));
    try {
      await ref
          .read(usuariosServiceProvider)
          .establecerPuedeRegistrarUsuarios(usuario.id, !usuario.puedeRegistrarUsuarios);
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(usuario.id));
    }
  }

  /// Complementa al checkbox del alta (ver Usuario.PuedeGuiasMasivas) —
  /// ver [_alternarCorporativo]. Aplica a Vendedor y Agente.
  Future<void> _alternarPuedeGuiasMasivas(UsuarioDto usuario) async {
    setState(() => _procesando.add(usuario.id));
    try {
      await ref.read(usuariosServiceProvider).establecerPuedeGuiasMasivas(usuario.id, !usuario.puedeGuiasMasivas);
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(usuario.id));
    }
  }

  Future<void> _cambiarEstado(UsuarioDto usuario) async {
    setState(() => _procesando.add(usuario.id));
    try {
      if (usuario.activo) {
        await ref.read(usuariosServiceProvider).desactivar(usuario.id);
      } else {
        await ref.read(usuariosServiceProvider).reactivar(usuario.id);
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(usuario.id));
    }
  }

  /// Respaldo para cuando el correo de activación nunca llegó (SMTP mal
  /// configurado, typo en el correo, etc.) — solo aplica a una cuenta
  /// Mostrador todavía sin confirmar (ver Usuario.EmailConfirmado).
  Future<void> _confirmarEmailManualmente(UsuarioDto usuario) async {
    setState(() => _procesando.add(usuario.id));
    try {
      await ref.read(usuariosServiceProvider).confirmarEmailManualmente(usuario.id);
      await _cargar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Correo de ${usuario.nombre} confirmado manualmente.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(usuario.id));
    }
  }

  String _etiquetaEstado(bool? activo) => switch (activo) {
        null => 'Todos',
        true => 'Activos',
        false => 'Inactivos',
      };

  String _etiquetaVinculado(bool? vinculado) => switch (vinculado) {
        null => 'Todos',
        true => 'Con vendedor',
        false => 'Sin vendedor',
      };

  String _etiquetaEmailConfirmado(bool? confirmado) => switch (confirmado) {
        null => 'Todos',
        true => 'Confirmado',
        false => 'Sin confirmar',
      };

  String _formatoFecha(DateTime fecha) =>
      '${fecha.day.toString().padLeft(2, '0')}/${fecha.month.toString().padLeft(2, '0')}/${fecha.year}';

  String get _etiquetaRangoFechaAlta {
    final rango = _filtroRangoFechaAlta;
    if (rango == null) return 'Fecha de alta';
    return '${_formatoFecha(rango.start)} – ${_formatoFecha(rango.end)}';
  }

  Future<void> _elegirRangoFechaAlta() async {
    final ahora = DateTime.now();
    final rango = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: ahora,
      initialDateRange: _filtroRangoFechaAlta,
    );
    if (rango == null) return;
    setState(() => _filtroRangoFechaAlta = rango);
    _cargar();
  }

  void _limpiarRangoFechaAlta() {
    setState(() => _filtroRangoFechaAlta = null);
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
          TextField(
            controller: _busquedaController,
            onChanged: _onBusquedaCambia,
            decoration: InputDecoration(
              labelText: 'Buscar por nombre o correo',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _busquedaController.text.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _busquedaController.clear();
                        _cargar();
                      },
                    ),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<RolUsuario?>(
                  initialValue: _filtroRol,
                  decoration: const InputDecoration(labelText: 'Rol'),
                  items: _filtrosRol
                      .map((r) => DropdownMenuItem<RolUsuario?>(value: r, child: Text(r?.etiqueta ?? 'Todos')))
                      .toList(),
                  onChanged: (valor) {
                    setState(() => _filtroRol = valor);
                    _cargar();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<bool?>(
                  initialValue: _filtroActivo,
                  decoration: const InputDecoration(labelText: 'Estado'),
                  items: _filtrosEstado
                      .map((a) => DropdownMenuItem<bool?>(value: a, child: Text(_etiquetaEstado(a))))
                      .toList(),
                  onChanged: (valor) {
                    setState(() => _filtroActivo = valor);
                    _cargar();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<OrigenAlta?>(
                  initialValue: _filtroOrigen,
                  decoration: const InputDecoration(labelText: 'Origen del alta'),
                  items: _filtrosOrigen
                      .map((o) => DropdownMenuItem<OrigenAlta?>(value: o, child: Text(o?.etiqueta ?? 'Todos')))
                      .toList(),
                  onChanged: (valor) {
                    setState(() => _filtroOrigen = valor);
                    _cargar();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: DropdownButtonFormField<bool?>(
                  initialValue: _filtroVinculadoAVendedor,
                  decoration: const InputDecoration(labelText: 'Vendedor'),
                  items: _filtrosVinculado
                      .map((v) => DropdownMenuItem<bool?>(value: v, child: Text(_etiquetaVinculado(v))))
                      .toList(),
                  onChanged: (valor) {
                    setState(() => _filtroVinculadoAVendedor = valor);
                    _cargar();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<bool?>(
                  initialValue: _filtroEmailConfirmado,
                  decoration: const InputDecoration(labelText: 'Correo'),
                  items: _filtrosEmailConfirmado
                      .map((c) => DropdownMenuItem<bool?>(value: c, child: Text(_etiquetaEmailConfirmado(c))))
                      .toList(),
                  onChanged: (valor) {
                    setState(() => _filtroEmailConfirmado = valor);
                    _cargar();
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _elegirRangoFechaAlta,
                  icon: const Icon(Icons.date_range_outlined, size: 18),
                  label: Text(_etiquetaRangoFechaAlta, overflow: TextOverflow.ellipsis),
                ),
              ),
              if (_filtroRangoFechaAlta != null)
                IconButton(
                  onPressed: _limpiarRangoFechaAlta,
                  icon: const Icon(Icons.clear),
                  tooltip: 'Quitar filtro de fecha',
                ),
            ],
          ),
          const SizedBox(height: 16),
          if (_cargando)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_usuarios.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('No hay usuarios que coincidan con la búsqueda.')),
            )
          else
            for (final usuario in _usuarios) _tarjetaUsuario(context, usuario),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirAlta,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Nuevo usuario'),
      ),
    );
  }

  Widget _tarjetaUsuario(BuildContext context, UsuarioDto usuario) {
    final procesando = _procesando.contains(usuario.id);
    final esUnoMismo = usuario.id == _miId;

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(child: Text(usuario.nombre.trim().isNotEmpty ? usuario.nombre.trim()[0].toUpperCase() : '?')),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(usuario.nombre, style: Theme.of(context).textTheme.titleMedium),
                      Text(usuario.email, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Chip(label: Text(usuario.rol.etiqueta), visualDensity: VisualDensity.compact),
                    const SizedBox(height: 4),
                    Chip(
                      label: Text(usuario.activo ? 'Activo' : 'Inactivo'),
                      backgroundColor:
                          (usuario.activo ? Colors.green : Theme.of(context).colorScheme.error).withValues(alpha: 0.15),
                      labelStyle: TextStyle(color: usuario.activo ? Colors.green : Theme.of(context).colorScheme.error),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (usuario.esCorporativo) ...[
                      const SizedBox(height: 4),
                      const Chip(label: Text('Corporativo / pool'), visualDensity: VisualDensity.compact),
                    ],
                    if (usuario.rol == RolUsuario.vendedor && usuario.puedeRegistrarUsuarios) ...[
                      const SizedBox(height: 4),
                      const Chip(label: Text('Puede dar de alta'), visualDensity: VisualDensity.compact),
                    ],
                    if ((usuario.rol == RolUsuario.vendedor || usuario.rol == RolUsuario.agente) &&
                        usuario.puedeGuiasMasivas) ...[
                      const SizedBox(height: 4),
                      Chip(
                        label: const Text('Guías masivas'),
                        backgroundColor: Colors.blue.withValues(alpha: 0.15),
                        labelStyle: const TextStyle(color: Colors.blue),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                    if (!usuario.emailConfirmado) ...[
                      const SizedBox(height: 4),
                      Chip(
                        label: const Text('Correo sin confirmar'),
                        backgroundColor: Colors.orange.withValues(alpha: 0.15),
                        labelStyle: const TextStyle(color: Colors.orange),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (usuario.rol == RolUsuario.administrativo) ...[
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: usuario.permisosAdministrativos.isEmpty
                    ? [const Chip(label: Text('Sin cachuchas asignadas'), visualDensity: VisualDensity.compact)]
                    : [
                        for (final permiso in usuario.permisosAdministrativos)
                          Chip(label: Text(permiso.etiqueta), visualDensity: VisualDensity.compact),
                      ],
              ),
            ],
            // Recomendación (ver Usuario.ReferidoPorVendedorId) — se muestra
            // siempre para un Vendedor, con "N/A" cuando nadie lo recomendó,
            // en vez de desaparecer del todo como pasaba antes (el único
            // lugar donde se veía era el banner de "Recomendaciones
            // pendientes" en Vendedores, y solo mientras seguía pendiente).
            if (usuario.rol == RolUsuario.vendedor) ...[
              const SizedBox(height: 8),
              Text(
                'Recomendado por: ${_nombreReferidor(usuario)} · Bono: ${_formatoBono(usuario)}'
                '${usuario.estadoReferido != null ? ' · ${usuario.estadoReferido!.etiqueta}' : ''}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (esUnoMismo)
                  const Padding(
                    padding: EdgeInsets.only(right: 8),
                    child: Text('Esta es tu cuenta', style: TextStyle(fontStyle: FontStyle.italic)),
                  ),
                if (!usuario.emailConfirmado) ...[
                  TextButton.icon(
                    onPressed: procesando ? null : () => _confirmarEmailManualmente(usuario),
                    icon: const Icon(Icons.mark_email_read_outlined, size: 18),
                    label: const Text('Confirmar correo'),
                  ),
                  const SizedBox(width: 8),
                ],
                TextButton.icon(
                  onPressed: procesando ? null : () => _editar(usuario),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar'),
                ),
                if (!esUnoMismo) ...[
                  const SizedBox(width: 8),
                  TextButton.icon(
                    onPressed: procesando ? null : () => _cambiarRol(usuario),
                    icon: const Icon(Icons.swap_horiz, size: 18),
                    label: const Text('Cambiar rol'),
                  ),
                  if (usuario.rol == RolUsuario.agente) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: procesando ? null : () => _reasignarVendedor(usuario),
                      icon: const Icon(Icons.groups_outlined, size: 18),
                      label: const Text('Reasignar vendedor'),
                    ),
                  ],
                  if (usuario.rol == RolUsuario.vendedor) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: procesando ? null : () => _alternarCorporativo(usuario),
                      icon: const Icon(Icons.groups_2_outlined, size: 18),
                      label: Text(usuario.esCorporativo ? 'Quitar corporativo' : 'Marcar corporativo'),
                    ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: procesando ? null : () => _alternarPuedeRegistrarUsuarios(usuario),
                      icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                      label: Text(
                        usuario.puedeRegistrarUsuarios ? 'Quitar alta de usuarios' : 'Permitir alta de usuarios',
                      ),
                    ),
                  ],
                  // Guías masivas aplica a Vendedor Y Agente (2026-10-02).
                  if (usuario.rol == RolUsuario.vendedor || usuario.rol == RolUsuario.agente) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: procesando ? null : () => _alternarPuedeGuiasMasivas(usuario),
                      icon: const Icon(Icons.upload_file_outlined, size: 18),
                      label: Text(
                        usuario.puedeGuiasMasivas ? 'Quitar guías masivas' : 'Permitir guías masivas',
                      ),
                    ),
                  ],
                  if (usuario.rol == RolUsuario.administrativo) ...[
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: procesando ? null : () => _abrirPermisos(usuario),
                      icon: const Icon(Icons.admin_panel_settings_outlined, size: 18),
                      label: const Text('Permisos'),
                    ),
                  ],
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: procesando ? null : () => _cambiarEstado(usuario),
                    icon: procesando
                        ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : Icon(usuario.activo ? Icons.block_outlined : Icons.check_circle_outline, size: 18),
                    label: Text(usuario.activo ? 'Desactivar' : 'Reactivar'),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }
}

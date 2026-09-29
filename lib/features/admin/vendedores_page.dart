import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/segmento_comercial.dart';
import '../../models/usuario.dart';
import '../../services/segmentos_comerciales_service.dart';
import '../../services/usuarios_service.dart';
import 'alta_usuario_dialog.dart';
import 'configurar_emisor_fiscal_dialog.dart';
import 'editar_usuario_dialog.dart';

enum _AccionVendedor {
  editar,
  cambiarCorporativo,
  alternarCorporativo,
  alternarPuedeRegistrarUsuarios,
  alternarEstado,
  cambiarSegmentoPorDefecto,
  configurarEmisorFiscal,
}

/// Pantalla exclusiva de Administrador: lista todos los vendedores, muestra
/// a qué corporativo/agrupador pertenece cada uno, y permite reasignarlo o
/// quitárselo, y activar/desactivar la cuenta (ver
/// UsuariosController.AsignarAgrupador/Desactivar/Reactivar). Complementa a
/// "Usuarios" (solo alta) — esta es la de gestión de lo ya existente.
class VendedoresPage extends ConsumerStatefulWidget {
  const VendedoresPage({super.key});

  @override
  ConsumerState<VendedoresPage> createState() => _VendedoresPageState();
}

const _filtrosEstado = [null, true, false];

/// Un corporativo/agrupador junto con los vendedores que agrupa (relación de
/// un solo nivel — ver el comentario sobre jerarquía en Usuario.AsignarAgrupador).
class _GrupoVendedores {
  const _GrupoVendedores({required this.agrupador, required this.miembros});
  final UsuarioDto agrupador;
  final List<UsuarioDto> miembros;
}

class _VendedoresPageState extends ConsumerState<VendedoresPage> {
  bool _cargando = true;
  String? _mensajeError;
  List<UsuarioDto> _vendedores = [];
  List<UsuarioDto> _referidosPendientes = [];
  final Set<String> _procesando = {};
  final Set<String> _procesandoReferido = {};

  final _busquedaController = TextEditingController();
  bool? _filtroActivo;

  @override
  void initState() {
    super.initState();
    _busquedaController.addListener(() => setState(() {}));
    _cargar();
  }

  @override
  void dispose() {
    _busquedaController.dispose();
    super.dispose();
  }

  bool _coincideFiltro(UsuarioDto v) {
    final texto = _busquedaController.text.trim().toLowerCase();
    final coincideTexto =
        texto.isEmpty || v.nombre.toLowerCase().contains(texto) || v.email.toLowerCase().contains(texto);
    final coincideEstado = _filtroActivo == null || v.activo == _filtroActivo;
    return coincideTexto && coincideEstado;
  }

  /// Agrupa a los vendedores por su corporativo/agrupador (solo un nivel: un
  /// vendedor que a su vez pertenece a otro agrupador aparece también como
  /// cabeza de su propio grupo — la jerarquía no se aplana más allá de eso).
  /// Un vendedor cuenta como cabeza de grupo si ya tiene miembros O si se
  /// marcó explícitamente como corporativo/pool (Usuario.EsCorporativo) —
  /// esto último para que aparezca con su propia sección desde el alta,
  /// sin tener que esperar a que reciba su primer miembro.
  List<_GrupoVendedores> get _grupos {
    final miembrosPorAgrupador = <String, List<UsuarioDto>>{};
    for (final v in _vendedores) {
      final agrupadorId = v.usuarioAgrupadorId;
      if (agrupadorId != null) miembrosPorAgrupador.putIfAbsent(agrupadorId, () => []).add(v);
    }

    final grupos = <_GrupoVendedores>[];
    for (final v in _vendedores) {
      final miembros = miembrosPorAgrupador[v.id] ?? const <UsuarioDto>[];
      if (miembros.isNotEmpty || v.esCorporativo) {
        final ordenados = [...miembros]..sort((a, b) => a.nombre.compareTo(b.nombre));
        grupos.add(_GrupoVendedores(agrupador: v, miembros: ordenados));
      }
    }
    grupos.sort((a, b) => a.agrupador.nombre.compareTo(b.agrupador.nombre));
    return grupos;
  }

  /// Vendedores sin agrupador propio y que tampoco son agrupadores de nadie.
  List<UsuarioDto> get _independientes {
    final agrupadoresConMiembros = _grupos.map((g) => g.agrupador.id).toSet();
    final independientes = _vendedores
        .where((v) => v.usuarioAgrupadorId == null && !agrupadoresConMiembros.contains(v.id))
        .toList();
    independientes.sort((a, b) => a.nombre.compareTo(b.nombre));
    return independientes;
  }

  /// Los mismos grupos, pero solo con los que tienen algo que mostrar tras
  /// aplicar la búsqueda/filtro (a la cabeza del grupo o a alguno de sus
  /// miembros) — dentro de un grupo visible, solo se listan los miembros que
  /// individualmente coinciden.
  List<_GrupoVendedores> get _gruposFiltrados => _grupos
      .map((g) => _GrupoVendedores(agrupador: g.agrupador, miembros: g.miembros.where(_coincideFiltro).toList()))
      .where((g) => _coincideFiltro(g.agrupador) || g.miembros.isNotEmpty)
      .toList();

  List<UsuarioDto> get _independientesFiltrados => _independientes.where(_coincideFiltro).toList();

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      final usuariosService = ref.read(usuariosServiceProvider);
      final vendedores = await usuariosService.listarVendedores();
      vendedores.sort((a, b) => a.nombre.compareTo(b.nombre));
      final referidosPendientes = await usuariosService.listarReferidosPendientes();
      if (mounted) {
        setState(() {
          _vendedores = vendedores;
          _referidosPendientes = referidosPendientes;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  /// Nombre del vendedor que recomendó a [referido] — se resuelve contra el
  /// catálogo ya cargado en vez de venir en el UsuarioDto.
  String _nombreReferidor(UsuarioDto referido) {
    final referidorId = referido.referidoPorVendedorId;
    if (referidorId == null) return 'Alguien ya no disponible';
    final referidor = _vendedores.where((v) => v.id == referidorId).toList();
    return referidor.isEmpty ? 'Vendedor #${referidorId.substring(0, 8)}' : referidor.first.nombre;
  }

  Future<void> _aprobarReferido(UsuarioDto referido) async {
    setState(() => _procesandoReferido.add(referido.id));
    try {
      await ref.read(usuariosServiceProvider).aprobarReferido(referido.id);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Recomendación de ${referido.nombre} aprobada.')));
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesandoReferido.remove(referido.id));
    }
  }

  Future<void> _rechazarReferido(UsuarioDto referido) async {
    setState(() => _procesandoReferido.add(referido.id));
    try {
      await ref.read(usuariosServiceProvider).rechazarReferido(referido.id);
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Recomendación de ${referido.nombre} rechazada.')));
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesandoReferido.remove(referido.id));
    }
  }

  String? _nombreAgrupador(UsuarioDto vendedor) {
    if (vendedor.usuarioAgrupadorId == null) return null;
    final agrupador = _vendedores.where((v) => v.id == vendedor.usuarioAgrupadorId).toList();
    return agrupador.isEmpty ? 'Corporativo (#${vendedor.usuarioAgrupadorId!.substring(0, 8)})' : agrupador.first.nombre;
  }

  Future<void> _cambiarEstado(UsuarioDto vendedor) async {
    setState(() => _procesando.add(vendedor.id));
    try {
      if (vendedor.activo) {
        await ref.read(usuariosServiceProvider).desactivar(vendedor.id);
      } else {
        await ref.read(usuariosServiceProvider).reactivar(vendedor.id);
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(vendedor.id));
    }
  }

  Future<void> _editar(UsuarioDto vendedor) async {
    final actualizado = await showDialog<UsuarioDto>(
      context: context,
      builder: (_) => EditarUsuarioDialog(usuario: vendedor, vendedores: _vendedores),
    );
    if (actualizado == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Datos actualizados.')));
    }
    _cargar();
  }

  Future<void> _alternarCorporativo(UsuarioDto vendedor) async {
    setState(() => _procesando.add(vendedor.id));
    try {
      await ref.read(usuariosServiceProvider).marcarCorporativo(vendedor.id, !vendedor.esCorporativo);
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(vendedor.id));
    }
  }

  Future<void> _alternarPuedeRegistrarUsuarios(UsuarioDto vendedor) async {
    setState(() => _procesando.add(vendedor.id));
    try {
      await ref
          .read(usuariosServiceProvider)
          .establecerPuedeRegistrarUsuarios(vendedor.id, !vendedor.puedeRegistrarUsuarios);
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(vendedor.id));
    }
  }

  Future<void> _ejecutarAccion(_AccionVendedor accion, UsuarioDto vendedor) {
    return switch (accion) {
      _AccionVendedor.editar => _editar(vendedor),
      _AccionVendedor.cambiarCorporativo => _cambiarCorporativo(vendedor),
      _AccionVendedor.alternarCorporativo => _alternarCorporativo(vendedor),
      _AccionVendedor.alternarPuedeRegistrarUsuarios => _alternarPuedeRegistrarUsuarios(vendedor),
      _AccionVendedor.alternarEstado => _cambiarEstado(vendedor),
      _AccionVendedor.cambiarSegmentoPorDefecto => _cambiarSegmentoPorDefecto(vendedor),
      _AccionVendedor.configurarEmisorFiscal => _configurarEmisorFiscal(vendedor),
    };
  }

  /// CSD y credenciales del PAC propias, para que este vendedor pueda
  /// facturar a sus propios clientes con su propia razón social — ver
  /// ConfigurarEmisorFiscalDialog y EmisorFiscalVendedor en el backend.
  Future<void> _configurarEmisorFiscal(UsuarioDto vendedor) async {
    final guardado = await showDialog<bool>(
      context: context,
      builder: (_) => ConfigurarEmisorFiscalDialog(vendedor: vendedor),
    );
    if (guardado != true) return;
    if (mounted) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('Facturación propia de ${vendedor.nombre} configurada.')));
    }
  }

  Future<void> _abrirAlta() async {
    final nuevo = await showDialog<UsuarioDto>(
      context: context,
      builder: (_) => AltaUsuarioDialog(vendedores: _vendedores, rolFijo: RolUsuario.vendedor),
    );
    if (nuevo == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${nuevo.nombre} se dio de alta como vendedor.')));
    }
    _cargar();
  }

  Future<void> _cambiarCorporativo(UsuarioDto vendedor) async {
    final candidatos = _vendedores.where((v) => v.id != vendedor.id).toList();
    String? seleccion = vendedor.usuarioAgrupadorId;

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Corporativo de ${vendedor.nombre}'),
          content: DropdownButtonFormField<String?>(
            initialValue: seleccion,
            decoration: const InputDecoration(labelText: 'Corporativo / agrupador / pool'),
            items: [
              const DropdownMenuItem<String?>(value: null, child: Text('Ninguno (independiente)')),
              for (final v in candidatos) DropdownMenuItem<String?>(value: v.id, child: Text(v.nombre)),
            ],
            onChanged: (valor) => setDialogState(() => seleccion = valor),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Guardar')),
          ],
        ),
      ),
    );

    if (confirmado != true) return;

    setState(() => _procesando.add(vendedor.id));
    try {
      await ref.read(usuariosServiceProvider).asignarAgrupador(vendedorId: vendedor.id, usuarioAgrupadorId: seleccion);
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(vendedor.id));
    }
  }

  /// Segmento que se precaptura al abrir "Nuevo cliente" en el Cotizador
  /// para este vendedor — solo tiene sentido para rol Vendedor (ver
  /// Usuario.EstablecerSegmentoPorDefecto en el backend). null ("Sin
  /// definir") es válido: cotizador_page.dart usa L2 Registrado en ese caso.
  Future<void> _cambiarSegmentoPorDefecto(UsuarioDto vendedor) async {
    Segmento? seleccion = vendedor.segmentoPorDefecto;
    final segmentosComerciales = ref.read(segmentosComercialesProvider).valueOrNull ?? const <SegmentoComercialDto>[];

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Segmento por defecto de ${vendedor.nombre}'),
          content: DropdownButtonFormField<Segmento?>(
            initialValue: seleccion,
            decoration: const InputDecoration(labelText: 'Segmento por defecto'),
            items: [
              const DropdownMenuItem<Segmento?>(value: null, child: Text('Sin definir')),
              for (final s in segmentosParaSeleccionar(segmentosComerciales, seleccion))
                DropdownMenuItem<Segmento?>(value: s.codigo, child: Text(s.nombre)),
            ],
            onChanged: (valor) => setDialogState(() => seleccion = valor),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancelar')),
            FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Guardar')),
          ],
        ),
      ),
    );

    if (confirmado != true) return;

    setState(() => _procesando.add(vendedor.id));
    try {
      await ref.read(usuariosServiceProvider).establecerSegmentoPorDefecto(vendedor.id, seleccion);
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(vendedor.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final grupos = _gruposFiltrados;
    final independientes = _independientesFiltrados;
    final huboResultados = grupos.isNotEmpty || independientes.isNotEmpty;
    // Catálogo administrable (ver segmentosComercialesProvider) — para
    // mostrar el nombre del segmento por defecto de cada vendedor.
    final segmentosComerciales = ref.watch(segmentosComercialesProvider).valueOrNull ?? const <SegmentoComercialDto>[];

    return Scaffold(
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              children: [
                if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
                if (_referidosPendientes.isNotEmpty) _seccionReferidosPendientes(context),
                TextField(
                  controller: _busquedaController,
                  decoration: InputDecoration(
                    labelText: 'Buscar por nombre o correo',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _busquedaController.text.isEmpty
                        ? null
                        : IconButton(icon: const Icon(Icons.clear), onPressed: _busquedaController.clear),
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<bool?>(
                  initialValue: _filtroActivo,
                  decoration: const InputDecoration(labelText: 'Estado'),
                  items: _filtrosEstado
                      .map((a) => DropdownMenuItem<bool?>(
                            value: a,
                            child: Text(a == null ? 'Todos' : (a ? 'Activos' : 'Inactivos')),
                          ))
                      .toList(),
                  onChanged: (valor) => setState(() => _filtroActivo = valor),
                ),
                const SizedBox(height: 16),
                if (!huboResultados && _mensajeError == null)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 32),
                    child: Center(
                      child: Text(
                        _vendedores.isEmpty
                            ? 'Todavía no hay vendedores dados de alta.'
                            : 'Ningún vendedor coincide con la búsqueda.',
                      ),
                    ),
                  )
                else ...[
                  for (final grupo in grupos) _seccionGrupo(context, grupo, segmentosComerciales),
                  if (independientes.isNotEmpty)
                    _seccionIndependientes(context, independientes, segmentosComerciales),
                ],
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirAlta,
        icon: const Icon(Icons.person_add_alt_1),
        label: const Text('Nuevo vendedor'),
      ),
    );
  }

  /// Recomendaciones (alta con "Recomendado por") todavía sin aprobar o
  /// rechazar — mientras no se aprueben, ninguna guía que venda el
  /// recomendado genera bono para quien lo recomendó (ver
  /// BonoReferidoEventHandler).
  Widget _seccionReferidosPendientes(BuildContext context) {
    return Card(
      key: const ValueKey('referidos-pendientes'),
      margin: const EdgeInsets.only(bottom: 16),
      color: Theme.of(context).colorScheme.primaryContainer.withValues(alpha: 0.35),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.campaign_outlined),
                const SizedBox(width: 8),
                Text(
                  'Recomendaciones pendientes (${_referidosPendientes.length})',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final referido in _referidosPendientes) ...[
              const Divider(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(referido.nombre, style: Theme.of(context).textTheme.bodyLarge),
                        Text(
                          'Recomendado por ${_nombreReferidor(referido)} · '
                          '${referido.tipoBonoReferido?.etiqueta ?? ''}'
                          '${referido.montoBonoReferido != null ? ' · ${referido.montoBonoReferido}' : ''}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  if (_procesandoReferido.contains(referido.id))
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 12),
                      child: SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                    )
                  else ...[
                    TextButton(
                      onPressed: () => _rechazarReferido(referido),
                      child: const Text('Rechazar'),
                    ),
                    const SizedBox(width: 4),
                    FilledButton(
                      onPressed: () => _aprobarReferido(referido),
                      child: const Text('Aprobar'),
                    ),
                  ],
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  /// Sección expandible por corporativo: la tarjeta del propio agrupador
  /// (con sus acciones) seguida de las de sus miembros, indentadas.
  Widget _seccionGrupo(BuildContext context, _GrupoVendedores grupo, List<SegmentoComercialDto> segmentosComerciales) {
    return Card(
      key: ValueKey('grupo-${grupo.agrupador.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        key: PageStorageKey('grupo-${grupo.agrupador.id}'),
        initiallyExpanded: true,
        leading: const Icon(Icons.groups),
        title: Text(grupo.agrupador.nombre, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(
          'Corporativo / pool · ${grupo.miembros.length} ${grupo.miembros.length == 1 ? 'miembro' : 'miembros'}',
        ),
        children: [
          if (_coincideFiltro(grupo.agrupador))
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _tarjetaVendedor(context, grupo.agrupador, segmentosComerciales, mostrarLineaCorporativo: false),
            ),
          for (final miembro in grupo.miembros)
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 16, 12),
              child: _tarjetaVendedor(context, miembro, segmentosComerciales, mostrarLineaCorporativo: false),
            ),
        ],
      ),
    );
  }

  Widget _seccionIndependientes(
      BuildContext context, List<UsuarioDto> independientes, List<SegmentoComercialDto> segmentosComerciales) {
    return Card(
      key: const ValueKey('grupo-independientes'),
      margin: const EdgeInsets.only(bottom: 12),
      child: ExpansionTile(
        key: const PageStorageKey('grupo-independientes'),
        initiallyExpanded: true,
        leading: const Icon(Icons.person_outline),
        title: const Text('Independientes'),
        subtitle: Text(
          '${independientes.length} ${independientes.length == 1 ? 'vendedor' : 'vendedores'} sin corporativo',
        ),
        children: [
          for (final vendedor in independientes)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: _tarjetaVendedor(context, vendedor, segmentosComerciales, mostrarLineaCorporativo: false),
            ),
        ],
      ),
    );
  }

  Widget _tarjetaVendedor(BuildContext context, UsuarioDto vendedor, List<SegmentoComercialDto> segmentosComerciales,
      {bool mostrarLineaCorporativo = true}) {
    final procesando = _procesando.contains(vendedor.id);
    final agrupador = _nombreAgrupador(vendedor);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(child: Text(vendedor.nombre.trim().isNotEmpty ? vendedor.nombre.trim()[0].toUpperCase() : '?')),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(vendedor.nombre, style: Theme.of(context).textTheme.titleMedium),
                      Text(vendedor.email, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Chip(
                      label: Text(vendedor.activo ? 'Activo' : 'Inactivo'),
                      backgroundColor:
                          (vendedor.activo ? Colors.green : Theme.of(context).colorScheme.error).withValues(alpha: 0.15),
                      labelStyle:
                          TextStyle(color: vendedor.activo ? Colors.green : Theme.of(context).colorScheme.error),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (vendedor.esCorporativo) ...[
                      const SizedBox(height: 4),
                      const Chip(
                        label: Text('Corporativo / pool'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                    if (vendedor.puedeRegistrarUsuarios) ...[
                      const SizedBox(height: 4),
                      const Chip(
                        label: Text('Puede dar de alta usuarios'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                    if (vendedor.segmentoPorDefecto != null) ...[
                      const SizedBox(height: 4),
                      Chip(
                        label: Text('Segmento: ${segmentosComerciales.etiquetaDe(vendedor.segmentoPorDefecto!)}'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ],
                  ],
                ),
              ],
            ),
            if (mostrarLineaCorporativo) ...[
              const SizedBox(height: 8),
              Text(
                agrupador != null ? 'Corporativo: $agrupador' : 'Vendedor independiente (sin corporativo)',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (procesando)
                  const Padding(
                    padding: EdgeInsets.only(right: 12),
                    child: SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  ),
                PopupMenuButton<_AccionVendedor>(
                  enabled: !procesando,
                  onSelected: (accion) => _ejecutarAccion(accion, vendedor),
                  itemBuilder: (context) => [
                    const PopupMenuItem(value: _AccionVendedor.editar, child: Text('Editar')),
                    const PopupMenuItem(value: _AccionVendedor.cambiarCorporativo, child: Text('Cambiar corporativo')),
                    PopupMenuItem(
                      value: _AccionVendedor.alternarCorporativo,
                      child: Text(vendedor.esCorporativo ? 'Quitar marca de corporativo' : 'Marcar como corporativo'),
                    ),
                    PopupMenuItem(
                      value: _AccionVendedor.alternarPuedeRegistrarUsuarios,
                      child: Text(vendedor.puedeRegistrarUsuarios
                          ? 'Quitar permiso de dar de alta usuarios'
                          : 'Dar permiso de dar de alta usuarios'),
                    ),
                    PopupMenuItem(
                      value: _AccionVendedor.alternarEstado,
                      child: Text(vendedor.activo ? 'Desactivar' : 'Reactivar'),
                    ),
                    const PopupMenuItem(
                      value: _AccionVendedor.cambiarSegmentoPorDefecto,
                      child: Text('Cambiar segmento por defecto'),
                    ),
                    const PopupMenuItem(
                      value: _AccionVendedor.configurarEmisorFiscal,
                      child: Text('Facturación propia (CSD/PAC)'),
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

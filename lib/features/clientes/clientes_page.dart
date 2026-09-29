import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/proveedor.dart';
import '../../models/segmento_comercial.dart';
import '../../models/usuario.dart';
import '../../services/clientes_service.dart';
import '../../services/proveedores_service.dart';
import '../../services/segmentos_comerciales_service.dart';
import '../../services/usuarios_service.dart';
import '../pagos/editar_cliente_dialog.dart';
import '../pagos/gestionar_metodo_pago_page.dart';
import 'alta_cliente_dialog.dart';

/// Pantalla "Clientes" del menú lateral: promueve a pantalla propia la
/// edición de datos de cliente que antes solo vivía dentro del Cotizador
/// (ver EditarClienteDialog, invocada aquí igual) — a petición del negocio,
/// para no tener que pasar por una guía o cotización solo para corregir un
/// dato de un cliente ya dado de alta.
///
/// El alcance depende del rol (ver dónde se agrega el enlace en
/// AppScaffold._enlacesVendedor / _enlacesAgenteMostrador / _enlacesAdmin):
/// - Administrador: cualquier vendedor, eligiéndolo primero (mismo patrón
///   que _SelectorVendedorCliente en pagos_page.dart) — sin este paso, la
///   lista completa de la plataforma sería inmanejable.
/// - Vendedor: él mismo + todo su equipo ("hacia abajo" — ver
///   ClientesController.ListarMiEquipo/ListarClientesDeMiEquipoQuery),
///   mismo criterio que su dashboard (ObtenerDashboardVendedorQuery).
/// - Agente/Mostrador: solamente los suyos.
class ClientesPage extends ConsumerWidget {
  const ClientesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sesion = ref.watch(authControllerProvider).valueOrNull;
    if (sesion == null) return const SizedBox.shrink();

    if (sesion.esAdministrador) return const _ClientesAdmin();
    if (sesion.rol == RolUsuario.vendedor) return _ClientesAutocarga(miEquipo: true, vendedorId: sesion.usuarioId);
    // Agente/Mostrador: sus propios clientes son los que él mismo dio de
    // alta (ClienteFinal.VendedorId == su propio usuarioId — ver la nota de
    // diseño en ObtenerDashboardVendedorQuery sobre por qué un Agente nunca
    // aparece con el id de su vendedor agrupador).
    return _ClientesAutocarga(miEquipo: false, vendedorId: sesion.usuarioId);
  }
}

/// Vendedor o Agente/Mostrador: la lista se carga sola al entrar, sin elegir
/// nada primero.
class _ClientesAutocarga extends ConsumerStatefulWidget {
  const _ClientesAutocarga({required this.miEquipo, required this.vendedorId});
  /// true → Vendedor, usa listarMiEquipo() (él + su equipo). false →
  /// Agente/Mostrador, usa listarPorVendedor([vendedorId]) (siempre su
  /// propio id).
  final bool miEquipo;

  /// Siempre el usuario autenticado: se usa para listar (Agente/Mostrador)
  /// y como vendedor fijo de los clientes que dé de alta desde aquí.
  final String vendedorId;

  @override
  ConsumerState<_ClientesAutocarga> createState() => _ClientesAutocargaState();
}

class _ClientesAutocargaState extends ConsumerState<_ClientesAutocarga> {
  bool _cargando = true;
  String? _mensajeError;
  List<ClienteFinalDto> _clientes = [];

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
      final clientes = widget.miEquipo
          ? await ref.read(clientesServiceProvider).listarMiEquipo()
          : await ref.read(clientesServiceProvider).listarPorVendedor(widget.vendedorId);
      if (mounted) setState(() => _clientes = clientes);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    if (_mensajeError != null) {
      return Padding(padding: const EdgeInsets.all(16), child: ErrorBanner(mensaje: _mensajeError!));
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton.tonalIcon(
              onPressed: _nuevoCliente,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Nuevo cliente'),
            ),
          ),
        ),
        Expanded(
          child: _ListaClientes(
            clientes: _clientes,
            onRefrescar: _cargar,
            onClienteActualizado: (actualizado) => setState(() {
              _clientes = _clientes.map((c) => c.id == actualizado.id ? actualizado : c).toList();
            }),
          ),
        ),
      ],
    );
  }

  Future<void> _nuevoCliente() async {
    final creado = await mostrarAltaClienteDialog(context, vendedorIdFijo: widget.vendedorId);
    if (creado == null || !mounted) return;
    setState(() => _clientes = [..._clientes, creado]);
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cliente "${creado.razonSocial}" dado de alta.')));
  }
}

/// Administrador: primero elige el vendedor (igual patrón que
/// _SelectorVendedorCliente en pagos_page.dart) — sin este paso, la lista de
/// TODOS los clientes de la plataforma sería inmanejable.
class _ClientesAdmin extends ConsumerStatefulWidget {
  const _ClientesAdmin();

  @override
  ConsumerState<_ClientesAdmin> createState() => _ClientesAdminState();
}

class _ClientesAdminState extends ConsumerState<_ClientesAdmin> {
  bool _cargandoVendedores = true;
  String? _mensajeError;
  List<UsuarioDto> _vendedores = [];
  String? _vendedorId;

  bool _cargandoClientes = false;
  List<ClienteFinalDto> _clientes = [];

  @override
  void initState() {
    super.initState();
    _cargarVendedores();
  }

  Future<void> _cargarVendedores() async {
    setState(() {
      _cargandoVendedores = true;
      _mensajeError = null;
    });
    try {
      final vendedores = await ref.read(usuariosServiceProvider).listarVendedores();
      if (mounted) setState(() => _vendedores = vendedores);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoVendedores = false);
    }
  }

  Future<void> _cargarClientes(String vendedorId) async {
    setState(() {
      _cargandoClientes = true;
      _mensajeError = null;
      _clientes = [];
    });
    try {
      final clientes = await ref.read(clientesServiceProvider).listarPorVendedor(vendedorId);
      if (mounted) setState(() => _clientes = clientes);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoClientes = false);
    }
  }

  /// Alta de cliente eligiendo el vendedor en el diálogo (preseleccionado el
  /// que se está viendo). Si se liga a otro vendedor, se cambia a su cartera
  /// para que el cliente nuevo quede a la vista.
  Future<void> _nuevoCliente() async {
    final creado = await mostrarAltaClienteDialog(context, vendedorInicialId: _vendedorId);
    if (creado == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Cliente "${creado.razonSocial}" dado de alta.')));
    if (creado.vendedorId == _vendedorId) {
      setState(() => _clientes = [..._clientes, creado]);
    } else {
      setState(() => _vendedorId = creado.vendedorId);
      await _cargarClientes(creado.vendedorId);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: _cargandoVendedores
              ? const LinearProgressIndicator()
              : _vendedores.isEmpty
                  ? const Text('Todavía no hay vendedores registrados.')
                  : Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            // La key obliga a redibujar cuando _vendedorId
                            // cambia por código (alta de un cliente de otro
                            // vendedor, ver _nuevoCliente).
                            key: ValueKey('vendedor-$_vendedorId'),
                            initialValue: _vendedorId,
                            isExpanded: true,
                            decoration: const InputDecoration(labelText: 'Vendedor', prefixIcon: Icon(Icons.groups_outlined)),
                            items: _vendedores.map((v) => DropdownMenuItem(value: v.id, child: Text(v.nombre))).toList(),
                            onChanged: (valor) {
                              setState(() => _vendedorId = valor);
                              if (valor != null) _cargarClientes(valor);
                            },
                          ),
                        ),
                        const SizedBox(width: 12),
                        FilledButton.tonalIcon(
                          onPressed: _nuevoCliente,
                          icon: const Icon(Icons.person_add_alt_1),
                          label: const Text('Nuevo cliente'),
                        ),
                      ],
                    ),
        ),
        if (_mensajeError != null) Padding(padding: const EdgeInsets.symmetric(horizontal: 16), child: ErrorBanner(mensaje: _mensajeError!)),
        Expanded(
          child: _cargandoClientes
              ? const Center(child: CircularProgressIndicator())
              : _vendedorId == null
                  ? const Center(child: Text('Elige un vendedor para ver sus clientes.'))
                  : _ListaClientes(
                      clientes: _clientes,
                      onRefrescar: () => _cargarClientes(_vendedorId!),
                      onClienteActualizado: (actualizado) => setState(() {
                        _clientes = _clientes.map((c) => c.id == actualizado.id ? actualizado : c).toList();
                      }),
                    ),
        ),
      ],
    );
  }
}

/// Buscador + filtros (esquema de pago, solo activos) + la lista propiamente
/// — comparte entre los 3 casos de uso de arriba. Filtra en memoria sobre lo
/// que ya se cargó (no vuelve a pedir al backend por cada tecleo); "buenos
/// filtros" fue justo lo que se pidió para que esta pantalla facilite el
/// trabajo en vez de ser una lista larga sin forma de encontrar algo.
class _ListaClientes extends ConsumerStatefulWidget {
  const _ListaClientes({
    required this.clientes,
    required this.onRefrescar,
    required this.onClienteActualizado,
  });

  final List<ClienteFinalDto> clientes;
  final Future<void> Function() onRefrescar;
  final ValueChanged<ClienteFinalDto> onClienteActualizado;

  @override
  ConsumerState<_ListaClientes> createState() => _ListaClientesState();
}

class _ListaClientesState extends ConsumerState<_ListaClientes> {
  final _busquedaController = TextEditingController();
  String _busqueda = '';
  Segmento? _filtroSegmento;
  bool _soloActivos = true;

  @override
  void dispose() {
    _busquedaController.dispose();
    super.dispose();
  }

  List<ClienteFinalDto> get _filtrados {
    final texto = _busqueda.trim().toLowerCase();
    final lista = widget.clientes.where((c) {
      if (_soloActivos && !c.activo) return false;
      if (_filtroSegmento != null && c.segmento != _filtroSegmento) return false;
      if (texto.isEmpty) return true;
      return c.razonSocial.toLowerCase().contains(texto) ||
          (c.rfc?.toLowerCase().contains(texto) ?? false) ||
          c.email.toLowerCase().contains(texto);
    }).toList();
    lista.sort((a, b) => a.razonSocial.compareTo(b.razonSocial));
    return lista;
  }

  Future<void> _editar(ClienteFinalDto cliente) async {
    final actualizado = await showDialog<ClienteFinalDto>(
      context: context,
      builder: (_) => EditarClienteDialog(cliente: cliente),
    );
    if (actualizado != null) widget.onClienteActualizado(actualizado);
  }

  /// Ver/agregar/quitar la tarjeta de Openpay guardada — antes solo vivía en
  /// la pestaña "Pago inmediato" de Pagos (que se quitó por no tener saldo
  /// que consultar ahí, a diferencia de Crédito/Prepago); se promueve aquí,
  /// junto al resto de las acciones del cliente, para no tener que pasar por
  /// el Cotizador solo para consultarla o cambiarla. Solo aplica a clientes
  /// L1/L2 (esquema Pago inmediato, ver TipoPagoCliente) — Crédito/Prepago no
  /// usan tarjeta guardada.
  Future<void> _gestionarTarjeta(ClienteFinalDto cliente) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => GestionarMetodoPagoPage(cliente: cliente)),
    );
    // GestionarMetodoPagoPage no regresa el cliente actualizado (ver el mismo
    // patrón en pagos_page.dart) — se vuelve a consultar para reflejar la
    // tarjeta tal como quedó guardada en el backend.
    try {
      final actualizado = await ref.read(clientesServiceProvider).obtenerPorId(cliente.id);
      widget.onClienteActualizado(actualizado);
    } on ApiException {
      // No es crítico: si falla el refresco, el usuario puede volver a
      // entrar para verla actualizada.
    }
  }

  @override
  Widget build(BuildContext context) {
    // Catálogo administrable (ver segmentosComercialesProvider) — se usa
    // para el filtro por segmento y para mostrar el nombre de cada cliente,
    // en vez de un switch fijo por enum.
    final segmentosComerciales = ref.watch(segmentosComercialesProvider).valueOrNull ?? const <SegmentoComercialDto>[];
    // El endpoint de porcentaje-reventa autoriza solo Vendedor/Administrador
    // (ver ClientesController.ActualizarPorcentajeReventa) — un
    // Agente/Mostrador no debe ver la acción, o el tap terminaría en un 403.
    final rol = ref.watch(authControllerProvider).valueOrNull?.rol;
    final puedeEditarReventa = rol == RolUsuario.vendedor || rol == RolUsuario.administrador;
    // % de utilidad propio del cliente: cambia lo que se le cobra, por eso
    // solo Administrador (ver ClientesController.EstablecerPorcentajeMargen).
    final puedeEditarMargen = rol == RolUsuario.administrador;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: TextField(
            controller: _busquedaController,
            decoration: InputDecoration(
              labelText: 'Buscar por nombre, RFC o correo',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _busqueda.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () {
                        _busquedaController.clear();
                        setState(() => _busqueda = '');
                      },
                    ),
              border: const OutlineInputBorder(),
              isDense: true,
            ),
            onChanged: (valor) => setState(() => _busqueda = valor),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                FilterChip(
                  label: const Text('Solo activos'),
                  selected: _soloActivos,
                  onSelected: (v) => setState(() => _soloActivos = v),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: const Text('Todos'),
                  selected: _filtroSegmento == null,
                  onSelected: (_) => setState(() => _filtroSegmento = null),
                ),
                for (final segmento in segmentosComerciales) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(segmento.nombre),
                    selected: _filtroSegmento == segmento.codigo,
                    onSelected: (_) => setState(() => _filtroSegmento = segmento.codigo),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: RefreshIndicator(
            onRefresh: widget.onRefrescar,
            child: _filtrados.isEmpty
                ? ListView(
                    children: const [
                      Padding(
                        padding: EdgeInsets.symmetric(vertical: 48),
                        child: Center(child: Text('No hay clientes que coincidan con el filtro.')),
                      ),
                    ],
                  )
                : ListView.separated(
                    padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
                    itemCount: _filtrados.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, i) {
                      final cliente = _filtrados[i];
                      final saldo = _saldoWidget(context, cliente);
                      return ListTile(
                        title: Text(cliente.razonSocial),
                        subtitle: Text([
                          segmentosComerciales.etiquetaDe(cliente.segmento),
                          if (cliente.rfc != null && cliente.rfc!.isNotEmpty) cliente.rfc!,
                          cliente.email,
                        ].join(' · ')),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (saldo != null) ...[saldo, const SizedBox(width: 4)],
                            if (!cliente.activo) const Icon(Icons.block, color: Colors.grey),
                            if (cliente.esquemaLiquidacion == TipoPagoCliente.pagoInmediato)
                              IconButton(
                                icon: Icon(
                                  cliente.tieneTarjetaGuardada ? Icons.credit_card : Icons.credit_card_off_outlined,
                                  color: cliente.tieneTarjetaGuardada ? Colors.green : Colors.grey,
                                ),
                                tooltip: 'Gestionar tarjeta',
                                onPressed: () => _gestionarTarjeta(cliente),
                              ),
                            IconButton(
                              icon: const Icon(Icons.sync_alt),
                              tooltip: 'Cambiar segmento',
                              onPressed: () => _cambiarSegmento(cliente),
                            ),
                            IconButton(
                              icon: Icon(
                                cliente.cuentaExclusivaId != null ? Icons.link : Icons.link_off,
                                color: cliente.cuentaExclusivaId != null
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.grey,
                              ),
                              tooltip: cliente.cuentaExclusivaId != null
                                  ? 'Cuenta exclusiva asignada'
                                  : 'Cuenta exclusiva (ninguna)',
                              onPressed: () => _asignarCuentaExclusiva(cliente),
                            ),
                            if (puedeEditarReventa)
                              IconButton(
                                icon: Icon(
                                  Icons.percent,
                                  color: cliente.porcentajeReventa != null
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.grey,
                                ),
                                tooltip: cliente.porcentajeReventa != null
                                    ? 'Reventa: ${cliente.porcentajeReventa!.toStringAsFixed(0)}%'
                                    : 'Porcentaje de reventa (sin capturar)',
                                onPressed: () => _porcentajeReventa(cliente),
                              ),
                            if (puedeEditarMargen)
                              IconButton(
                                icon: Icon(
                                  Icons.trending_up,
                                  color: cliente.porcentajeMargenPersonalizado != null
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.grey,
                                ),
                                tooltip: cliente.porcentajeMargenPersonalizado != null
                                    ? 'Utilidad propia: ${_formatearPorcentaje(cliente.porcentajeMargenPersonalizado!)}% sobre costo'
                                    : 'Utilidad propia (usa la de su segmento)',
                                onPressed: () => _porcentajeMargen(cliente),
                              ),
                          ],
                        ),
                        onTap: () => _editar(cliente),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  /// Diálogo simple para cambiar el segmento (y, si aplica, límite/días de
  /// crédito) de un cliente ya dado de alta — ver
  /// ClientesService.cambiarSegmento y ActualizarEsquemaPagoCommand en el
  /// backend. La respuesta es 204 sin cuerpo, así que al confirmar se vuelve
  /// a consultar el cliente para refrescar la lista con el valor real.
  Future<void> _cambiarSegmento(ClienteFinalDto cliente) async {
    Segmento segmento = cliente.segmento;
    final segmentosComerciales = ref.read(segmentosComercialesProvider).valueOrNull ?? const <SegmentoComercialDto>[];
    final limiteCreditoController =
        TextEditingController(text: cliente.limiteCredito?.toStringAsFixed(2) ?? '');
    final diasCreditoController = TextEditingController(text: cliente.diasCredito?.toString() ?? '');
    bool guardando = false;
    String? error;

    final cambio = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Segmento — ${cliente.razonSocial}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) ErrorBanner(mensaje: error!),
                DropdownButtonFormField<Segmento>(
                  initialValue: segmento,
                  decoration: const InputDecoration(labelText: 'Segmento'),
                  items: segmentosParaSeleccionar(segmentosComerciales, segmento)
                      .map((s) => DropdownMenuItem(value: s.codigo, child: Text(s.nombre)))
                      .toList(),
                  onChanged: (valor) => setDialogState(() => segmento = valor ?? segmento),
                ),
                if (segmentosComerciales.porCodigo(segmento)?.esquemaLiquidacion == TipoPagoCliente.credito) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: limiteCreditoController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Límite de crédito (MXN)'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: diasCreditoController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Días de crédito'),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: guardando
                  ? null
                  : () async {
                      setDialogState(() {
                        guardando = true;
                        error = null;
                      });
                      try {
                        await ref.read(clientesServiceProvider).cambiarSegmento(
                              cliente.id,
                              segmento: segmento,
                              limiteCredito: limiteCreditoController.text.trim().isEmpty
                                  ? null
                                  : double.tryParse(limiteCreditoController.text.trim()),
                              diasCredito: diasCreditoController.text.trim().isEmpty
                                  ? null
                                  : int.tryParse(diasCreditoController.text.trim()),
                            );
                        if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
                      } on ApiException catch (e) {
                        setDialogState(() {
                          guardando = false;
                          error = e.mensaje;
                        });
                      }
                    },
              child: guardando
                  ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    limiteCreditoController.dispose();
    diasCreditoController.dispose();

    if (cambio == true) {
      try {
        final actualizado = await ref.read(clientesServiceProvider).obtenerPorId(cliente.id);
        widget.onClienteActualizado(actualizado);
      } on ApiException catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
        }
      }
    }
  }

  /// Liga (o quita) la cuenta exclusiva del cliente — ver
  /// ClientesService.asignarCuentaExclusiva y ClienteFinal.CuentaExclusivaId
  /// en el backend. Usado para clientes que solo trabajan con una cuenta en
  /// particular (p. ej. una cuenta propia con Ventromoda): a partir de esto,
  /// aceptar una cotización de este cliente contra otra cuenta se rechaza, y
  /// es lo que usa el generador masivo de guías para saber contra qué cuenta
  /// generar las suyas. Primero carga el catálogo de proveedores/cuentas
  /// (para armar el selector), luego muestra el diálogo.
  Future<void> _asignarCuentaExclusiva(ClienteFinalDto cliente) async {
    List<ProveedorDto> proveedores;
    try {
      proveedores = await ref.read(proveedoresServiceProvider).listar(soloActivos: false);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      return;
    }

    // (proveedor, cuenta) aplanado — una fila por cuenta, con su proveedor
    // dueño a la mano para armar la etiqueta ("Ventromoda — Cuenta cliente
    // X"). Incluye cuentas inactivas (con una marca) para no "perder" de
    // vista una ya asignada si se desactivó temporalmente — ver el
    // comentario en AsignarCuentaExclusivaCommandHandler sobre por qué no se
    // exige que esté activa.
    final opciones = <(ProveedorDto proveedor, CuentaDto cuenta)>[
      for (final proveedor in proveedores)
        for (final cuenta in proveedor.cuentas) (proveedor, cuenta),
    ];

    if (!mounted) return;
    if (opciones.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Todavía no hay ninguna cuenta dada de alta en Proveedores.')),
      );
      return;
    }

    String? cuentaIdSeleccionada = cliente.cuentaExclusivaId;
    bool guardando = false;
    String? error;

    final cambio = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Cuenta exclusiva — ${cliente.razonSocial}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) ErrorBanner(mensaje: error!),
                const Text(
                  'Si eliges una cuenta, este cliente solo podrá facturarse contra ella — el cotizador seguirá '
                  'mostrando todas las opciones, pero al aceptar la cotización se rechazará cualquier cuenta '
                  'distinta a la elegida aquí.',
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String?>(
                  initialValue: cuentaIdSeleccionada,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Cuenta exclusiva'),
                  items: [
                    const DropdownMenuItem<String?>(value: null, child: Text('Sin restricción (cualquier cuenta)')),
                    ...opciones.map(
                      (o) => DropdownMenuItem<String?>(
                        value: o.$2.id,
                        child: Text(
                          '${o.$1.nombre} — ${o.$2.alias}${o.$2.activa ? '' : ' (inactiva)'}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (valor) => setDialogState(() => cuentaIdSeleccionada = valor),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: guardando
                  ? null
                  : () async {
                      setDialogState(() {
                        guardando = true;
                        error = null;
                      });
                      try {
                        await ref.read(clientesServiceProvider).asignarCuentaExclusiva(
                              cliente.id,
                              cuentaId: cuentaIdSeleccionada,
                            );
                        if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
                      } on ApiException catch (e) {
                        setDialogState(() {
                          guardando = false;
                          error = e.mensaje;
                        });
                      }
                    },
              child: guardando
                  ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    if (cambio == true) {
      try {
        final actualizado = await ref.read(clientesServiceProvider).obtenerPorId(cliente.id);
        widget.onClienteActualizado(actualizado);
      } on ApiException catch (e) {
        if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      }
    }
  }

  /// Fija (o quita) el % de reventa que este cliente aplica sobre lo que se
  /// le cobra, para poder mostrarle su propio precio de reventa y utilidad
  /// desde su app — ver ClientesService.actualizarPorcentajeReventa y
  /// ClienteFinal.EstablecerPorcentajeReventa en el backend. Puramente
  /// informativo: no cambia el Tarifario/Segmento de este cliente ni lo que
  /// se le factura. A diferencia de [_cambiarSegmento]/[_asignarCuentaExclusiva],
  /// el endpoint regresa el cliente ya actualizado, así que no hace falta
  /// volver a consultarlo después.
  Future<void> _porcentajeReventa(ClienteFinalDto cliente) async {
    final porcentajeController = TextEditingController(
      text: cliente.porcentajeReventa == null ? '' : _formatearPorcentaje(cliente.porcentajeReventa!),
    );
    bool guardando = false;
    String? error;

    final actualizado = await showDialog<ClienteFinalDto>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Porcentaje de reventa — ${cliente.razonSocial}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) ErrorBanner(mensaje: error!),
                const Text(
                  'Para clientes que a su vez revenden el servicio a sus propios clientes. No afecta el segmento '
                  'ni lo que se le cobra a este cliente — solo es el dato que su propia app usa para sugerirle un '
                  'precio de reventa y su utilidad. Déjalo vacío si este cliente no revende.',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: porcentajeController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Porcentaje de reventa (opcional)', suffixText: '%'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: guardando
                  ? null
                  : () async {
                      final texto = porcentajeController.text.trim();
                      double? porcentaje;
                      if (texto.isNotEmpty) {
                        porcentaje = double.tryParse(texto);
                        if (porcentaje == null || porcentaje < 0 || porcentaje > 100) {
                          setDialogState(() => error = 'Debe ser un número entre 0 y 100.');
                          return;
                        }
                      }
                      setDialogState(() {
                        guardando = true;
                        error = null;
                      });
                      try {
                        final resultado = await ref
                            .read(clientesServiceProvider)
                            .actualizarPorcentajeReventa(cliente.id, porcentaje: porcentaje);
                        if (dialogContext.mounted) Navigator.of(dialogContext).pop(resultado);
                      } on ApiException catch (e) {
                        setDialogState(() {
                          guardando = false;
                          error = e.mensaje;
                        });
                      }
                    },
              child: guardando
                  ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    porcentajeController.dispose();
    if (actualizado != null) widget.onClienteActualizado(actualizado);
  }

  /// Fija (o quita) el % de utilidad propio del cliente sobre el costo del
  /// proveedor sin IVA — gana sobre el de su segmento al aceptar la
  /// cotización. Ver ClienteFinal.PorcentajeMargenPersonalizado en el backend.
  Future<void> _porcentajeMargen(ClienteFinalDto cliente) async {
    final controller = TextEditingController(
      text: cliente.porcentajeMargenPersonalizado == null ? '' : _formatearPorcentaje(cliente.porcentajeMargenPersonalizado!),
    );
    bool guardando = false;
    String? error;

    final actualizado = await showDialog<ClienteFinalDto>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Utilidad propia — ${cliente.razonSocial}'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) ErrorBanner(mensaje: error!),
                const Text(
                  'Porcentaje que se suma al costo del proveedor (sin IVA) para ESTE cliente. Si lo capturas, '
                  'gana sobre el porcentaje de su segmento; déjalo vacío para usar el de su segmento. '
                  'Sí cambia lo que se le cobra.',
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: controller,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Utilidad sobre costo (opcional)', suffixText: '%'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: guardando
                  ? null
                  : () async {
                      final texto = controller.text.trim();
                      double? porcentaje;
                      if (texto.isNotEmpty) {
                        porcentaje = double.tryParse(texto);
                        if (porcentaje == null || porcentaje < 0 || porcentaje > 500) {
                          setDialogState(() => error = 'Debe ser un número entre 0 y 500.');
                          return;
                        }
                      }
                      setDialogState(() {
                        guardando = true;
                        error = null;
                      });
                      try {
                        final resultado = await ref
                            .read(clientesServiceProvider)
                            .establecerPorcentajeMargen(cliente.id, porcentaje: porcentaje);
                        if (dialogContext.mounted) Navigator.of(dialogContext).pop(resultado);
                      } on ApiException catch (e) {
                        setDialogState(() {
                          guardando = false;
                          error = e.mensaje;
                        });
                      }
                    },
              child: guardando
                  ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    controller.dispose();
    if (actualizado != null) widget.onClienteActualizado(actualizado);
  }

  static String _formatearPorcentaje(double valor) =>
      valor == valor.roundToDouble() ? valor.toStringAsFixed(0) : valor.toString();

  Widget? _saldoWidget(BuildContext context, ClienteFinalDto cliente) {
    if (cliente.tipoPago == TipoPagoCliente.credito && cliente.saldoActual != null) {
      return Text(
        'Debe \$${cliente.saldoActual!.toStringAsFixed(2)}',
        style: TextStyle(color: Theme.of(context).colorScheme.error),
      );
    }
    if (cliente.tipoPago == TipoPagoCliente.prepago && cliente.saldoDisponiblePrepago != null) {
      return Text('\$${cliente.saldoDisponiblePrepago!.toStringAsFixed(2)}', style: const TextStyle(color: Colors.green));
    }
    return null;
  }
}

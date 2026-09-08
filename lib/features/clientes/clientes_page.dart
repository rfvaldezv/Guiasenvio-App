import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/usuario.dart';
import '../../services/clientes_service.dart';
import '../../services/usuarios_service.dart';
import '../pagos/editar_cliente_dialog.dart';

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
    if (sesion.rol == RolUsuario.vendedor) return const _ClientesAutocarga(miEquipo: true);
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
  const _ClientesAutocarga({required this.miEquipo, this.vendedorId});

  /// true → Vendedor, usa listarMiEquipo() (él + su equipo). false →
  /// Agente/Mostrador, usa listarPorVendedor([vendedorId]) (siempre su
  /// propio id).
  final bool miEquipo;
  final String? vendedorId;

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
          : await ref.read(clientesServiceProvider).listarPorVendedor(widget.vendedorId!);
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
    return _ListaClientes(
      clientes: _clientes,
      onRefrescar: _cargar,
      onClienteActualizado: (actualizado) => setState(() {
        _clientes = _clientes.map((c) => c.id == actualizado.id ? actualizado : c).toList();
      }),
    );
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
                  : DropdownButtonFormField<String>(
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
class _ListaClientes extends StatefulWidget {
  const _ListaClientes({
    required this.clientes,
    required this.onRefrescar,
    required this.onClienteActualizado,
  });

  final List<ClienteFinalDto> clientes;
  final Future<void> Function() onRefrescar;
  final ValueChanged<ClienteFinalDto> onClienteActualizado;

  @override
  State<_ListaClientes> createState() => _ListaClientesState();
}

class _ListaClientesState extends State<_ListaClientes> {
  final _busquedaController = TextEditingController();
  String _busqueda = '';
  TipoPagoCliente? _filtroEsquema;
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
      if (_filtroEsquema != null && c.tipoPago != _filtroEsquema) return false;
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

  @override
  Widget build(BuildContext context) {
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
                  selected: _filtroEsquema == null,
                  onSelected: (_) => setState(() => _filtroEsquema = null),
                ),
                for (final esquema in TipoPagoCliente.values) ...[
                  const SizedBox(width: 8),
                  ChoiceChip(
                    label: Text(esquema.etiqueta),
                    selected: _filtroEsquema == esquema,
                    onSelected: (_) => setState(() => _filtroEsquema = esquema),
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
                      return ListTile(
                        title: Text(cliente.razonSocial),
                        subtitle: Text([
                          cliente.tipoPago.etiqueta,
                          if (cliente.rfc != null && cliente.rfc!.isNotEmpty) cliente.rfc!,
                          cliente.email,
                        ].join(' · ')),
                        trailing: _saldoWidget(context, cliente) ??
                            (cliente.activo ? null : const Icon(Icons.block, color: Colors.grey)),
                        onTap: () => _editar(cliente),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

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

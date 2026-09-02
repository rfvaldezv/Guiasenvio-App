import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/tarifario.dart';
import '../../models/usuario.dart';
import '../../services/clientes_service.dart';
import '../../services/tarifarios_service.dart';
import '../../services/usuarios_service.dart';

enum _TipoTarifario { predeterminado, mostrador, grupo, cliente }

final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Diálogo de alta de un tarifario para una CUENTA puntual de un proveedor
/// (TarifariosController.Crear) — obligatoria: dos cuentas del mismo
/// proveedor pueden tener precios distintos (ver Tarifario.CuentaId).
/// Exactamente una de estas cuatro condiciones debe cumplirse — ver
/// Tarifario, en el dominio: predeterminado (el que cae por default), de
/// mostrador (usuarios auto-registrados sin vendedor ligado), de un
/// grupo/vendedor agrupador, o de un cliente final específico (requiere
/// elegir primero el vendedor dueño de ese cliente). Al confirmarse, hace
/// pop con el [TarifarioDto] recién creado; si se cancela, hace pop con null.
class CrearTarifarioDialog extends ConsumerStatefulWidget {
  const CrearTarifarioDialog({super.key, required this.proveedorId, required this.cuentaId});

  final String proveedorId;
  final String cuentaId;

  @override
  ConsumerState<CrearTarifarioDialog> createState() => _CrearTarifarioDialogState();
}

class _CrearTarifarioDialogState extends ConsumerState<CrearTarifarioDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nombreController = TextEditingController();
  final _porcentajeMargenController = TextEditingController();
  _TipoTarifario _tipo = _TipoTarifario.predeterminado;
  DateTime _vigenciaInicio = DateTime.now();

  List<UsuarioDto> _vendedores = [];
  String? _vendedorId;
  List<ClienteFinalDto> _clientes = [];
  String? _clienteFinalId;
  bool _cargandoClientes = false;

  bool _registrando = false;
  String? _mensajeError;

  @override
  void initState() {
    super.initState();
    _cargarVendedores();
  }

  @override
  void dispose() {
    _nombreController.dispose();
    _porcentajeMargenController.dispose();
    super.dispose();
  }

  Future<void> _cargarVendedores() async {
    try {
      final vendedores = await ref.read(usuariosServiceProvider).listarVendedores();
      if (mounted) setState(() => _vendedores = vendedores);
    } on ApiException {
      // Si falla, los selectores de grupo/cliente simplemente quedan vacíos.
    }
  }

  Future<void> _cargarClientes(String vendedorId) async {
    setState(() {
      _cargandoClientes = true;
      _clientes = [];
      _clienteFinalId = null;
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

  Future<void> _elegirVigenciaInicio() async {
    final elegida = await showDatePicker(
      context: context,
      initialDate: _vigenciaInicio,
      firstDate: DateTime.now().subtract(const Duration(days: 365)),
      lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
    );
    if (elegida != null) setState(() => _vigenciaInicio = elegida);
  }

  Future<void> _registrar() async {
    if (!_formKey.currentState!.validate()) return;
    if (_tipo == _TipoTarifario.grupo && _vendedorId == null) {
      setState(() => _mensajeError = 'Elige el vendedor/grupo.');
      return;
    }
    if (_tipo == _TipoTarifario.cliente && _clienteFinalId == null) {
      setState(() => _mensajeError = 'Elige el cliente final.');
      return;
    }

    setState(() {
      _registrando = true;
      _mensajeError = null;
    });
    try {
      final nuevo = await ref.read(tarifariosServiceProvider).crear(
            CrearTarifarioRequest(
              nombre: _nombreController.text.trim(),
              proveedorId: widget.proveedorId,
              cuentaId: widget.cuentaId,
              esPredeterminado: _tipo == _TipoTarifario.predeterminado,
              esMostrador: _tipo == _TipoTarifario.mostrador,
              usuarioAgrupadorId: _tipo == _TipoTarifario.grupo ? _vendedorId : null,
              clienteFinalId: _tipo == _TipoTarifario.cliente ? _clienteFinalId : null,
              vigenciaInicio: _vigenciaInicio,
              porcentajeMargen: _porcentajeMargenController.text.trim().isEmpty
                  ? null
                  : double.parse(_porcentajeMargenController.text.trim()),
            ),
          );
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
      title: const Text('Nuevo tarifario'),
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
                TextFormField(
                  controller: _nombreController,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<_TipoTarifario>(
                  initialValue: _tipo,
                  decoration: const InputDecoration(labelText: 'Aplica a'),
                  items: const [
                    DropdownMenuItem(value: _TipoTarifario.predeterminado, child: Text('Predeterminado del proveedor')),
                    DropdownMenuItem(value: _TipoTarifario.mostrador, child: Text('Mostrador (autoregistrados)')),
                    DropdownMenuItem(value: _TipoTarifario.grupo, child: Text('Un grupo/vendedor específico')),
                    DropdownMenuItem(value: _TipoTarifario.cliente, child: Text('Un cliente final específico')),
                  ],
                  onChanged: (valor) => setState(() {
                    _tipo = valor ?? _tipo;
                    _vendedorId = null;
                    _clienteFinalId = null;
                    _clientes = [];
                  }),
                ),
                if (_tipo == _TipoTarifario.grupo) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _vendedorId,
                    decoration: const InputDecoration(labelText: 'Vendedor / grupo'),
                    items: _vendedores.map((v) => DropdownMenuItem(value: v.id, child: Text(v.nombre))).toList(),
                    onChanged: (valor) => setState(() => _vendedorId = valor),
                  ),
                ],
                if (_tipo == _TipoTarifario.cliente) ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: _vendedorId,
                    decoration: const InputDecoration(labelText: 'Vendedor dueño del cliente'),
                    items: _vendedores.map((v) => DropdownMenuItem(value: v.id, child: Text(v.nombre))).toList(),
                    onChanged: (valor) {
                      setState(() => _vendedorId = valor);
                      if (valor != null) _cargarClientes(valor);
                    },
                  ),
                  const SizedBox(height: 12),
                  if (_cargandoClientes)
                    const Center(child: Padding(padding: EdgeInsets.all(8), child: CircularProgressIndicator()))
                  else
                    DropdownButtonFormField<String>(
                      initialValue: _clienteFinalId,
                      decoration: const InputDecoration(labelText: 'Cliente final'),
                      items: _clientes
                          .map((c) => DropdownMenuItem(value: c.id, child: Text(c.razonSocial)))
                          .toList(),
                      onChanged: (valor) => setState(() => _clienteFinalId = valor),
                    ),
                ],
                const SizedBox(height: 12),
                TextFormField(
                  controller: _porcentajeMargenController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Porcentaje de margen (opcional)',
                    helperText: 'Se suma al costo del proveedor cuando el envío no cae en ningún rango capturado abajo.',
                    helperMaxLines: 2,
                    suffixText: '%',
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return null;
                    final valor = double.tryParse(v.trim());
                    if (valor == null) return 'Debe ser un número.';
                    if (valor < 0) return 'No puede ser negativo.';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Vigente a partir de'),
                  subtitle: Text(_formatoFecha.format(_vigenciaInicio)),
                  trailing: const Icon(Icons.calendar_today_outlined),
                  onTap: _elegirVigenciaInicio,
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

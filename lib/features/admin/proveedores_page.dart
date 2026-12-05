import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/proveedor.dart';
import '../../models/servicio_paqueteria.dart';
import '../../services/proveedores_service.dart';
import '../../services/servicios_paqueteria_service.dart';
import 'actualizar_credenciales_cuenta_dialog.dart';
import 'alta_cuenta_dialog.dart';
import 'alta_proveedor_dialog.dart';
import 'editar_cuenta_dialog.dart';
import 'editar_proveedor_dialog.dart';

/// Pantalla exclusiva de Administrador: catálogo de proveedores/paqueterías
/// (ProveedoresController) y, dentro de cada uno, sus cuentas contratadas.
/// Esta es la base para poder cotizar y generar guías — un tarifario
/// siempre pertenece a un proveedor, y una guía siempre se genera contra
/// una cuenta puntual.
///
/// Servicios de paquetería (2026-10-05): cada proveedor puede tener N
/// servicios (Manuable: 8; FedEx: 1). Se administran desde aquí con:
///  - "Sincronizar servicios": consulta el adapter del proveedor y hace upsert
///    en el catálogo. Útil cuando el broker agrega/quita paqueterías.
///  - Toggle por servicio: prende/apaga cada uno individualmente.
class ProveedoresPage extends ConsumerStatefulWidget {
  const ProveedoresPage({super.key});

  @override
  ConsumerState<ProveedoresPage> createState() => _ProveedoresPageState();
}

class _ProveedoresPageState extends ConsumerState<ProveedoresPage> {
  bool _incluirInactivos = false;
  bool _cargando = true;
  String? _mensajeError;
  List<ProveedorDto> _proveedores = [];
  final Set<String> _procesando = {};

  /// Servicios por proveedor (2026-10-05) — se cargan cuando el usuario
  /// expande el ExpansionTile de "Servicios" de un proveedor puntual.
  final Map<String, List<ServicioPaqueteriaDto>> _serviciosPorProveedor = {};
  final Set<String> _cargandoServicios = {};
  final Set<String> _sincronizando = {};
  final Set<String> _cambiandoServicio = {};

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
      final proveedores = await ref.read(proveedoresServiceProvider).listar(soloActivos: !_incluirInactivos);
      if (mounted) setState(() => _proveedores = proveedores);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _abrirAlta() async {
    final nuevo = await showDialog<ProveedorDto>(
      context: context,
      builder: (_) => const AltaProveedorDialog(),
    );
    if (nuevo == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${nuevo.nombre} se dio de alta.')),
      );
    }
    _cargar();
  }

  Future<void> _editar(ProveedorDto proveedor) async {
    final actualizado = await showDialog<ProveedorDto>(
      context: context,
      builder: (_) => EditarProveedorDialog(proveedor: proveedor),
    );
    if (actualizado == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Datos actualizados.')));
    }
    _cargar();
  }

  Future<void> _cambiarEstado(ProveedorDto proveedor) async {
    setState(() => _procesando.add(proveedor.id));
    try {
      if (proveedor.activo) {
        await ref.read(proveedoresServiceProvider).desactivar(proveedor.id);
      } else {
        await ref.read(proveedoresServiceProvider).reactivar(proveedor.id);
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(proveedor.id));
    }
  }

  /// Ver Proveedor.SoportaRecoleccion en el backend — prende/apaga si este
  /// proveedor ofrece "solicitar recolección a domicilio" al generar una
  /// guía. Independiente de si el adapter ya tiene la llamada real
  /// implementada (por ahora ninguno la tiene): mientras tanto, la guía solo
  /// registra la intención (ver Guia.RecoleccionSolicitada).
  Future<void> _alternarSoportaRecoleccion(ProveedorDto proveedor) async {
    setState(() => _procesando.add(proveedor.id));
    try {
      await ref
          .read(proveedoresServiceProvider)
          .establecerSoportaRecoleccion(proveedor.id, !proveedor.soportaRecoleccion);
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(proveedor.id));
    }
  }

  /// Ver Proveedor.FactorVolumetrico en el backend: divisor del peso
  /// volumétrico (largo × ancho × alto / factor). Solo afecta cotizaciones
  /// nuevas.
  Future<void> _editarFactorVolumetrico(ProveedorDto proveedor) async {
    final controller = TextEditingController(text: proveedor.factorVolumetrico.toString());
    final formKey = GlobalKey<FormState>();
    final factor = await showDialog<int>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Factor volumétrico — ${proveedor.nombre}'),
        content: Form(
          key: formKey,
          child: TextFormField(
            controller: controller,
            autofocus: true,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Factor',
              helperText: 'Peso volumétrico = largo × ancho × alto (cm) / factor. Estándar nacional: 5000.',
              helperMaxLines: 2,
            ),
            validator: (v) {
              final n = int.tryParse((v ?? '').trim());
              if (n == null) return 'Captura un número entero.';
              if (n < 1000 || n > 10000) return 'Debe estar entre 1000 y 10000.';
              return null;
            },
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(dialogContext).pop(int.parse(controller.text.trim()));
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (factor == null || factor == proveedor.factorVolumetrico) return;

    setState(() => _procesando.add(proveedor.id));
    try {
      await ref.read(proveedoresServiceProvider).establecerFactorVolumetrico(proveedor.id, factor);
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(proveedor.id));
    }
  }

  Future<void> _agregarCuenta(ProveedorDto proveedor) async {
    final nueva = await showDialog<CuentaDto>(
      context: context,
      builder: (_) => AltaCuentaDialog(proveedorId: proveedor.id),
    );
    if (nueva == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Cuenta "${nueva.alias}" agregada a ${proveedor.nombre}.')),
      );
    }
    _cargar();
  }

  Future<void> _editarCuenta(ProveedorDto proveedor, CuentaDto cuenta) async {
    final actualizada = await showDialog<CuentaDto>(
      context: context,
      builder: (_) => EditarCuentaDialog(proveedorId: proveedor.id, cuenta: cuenta),
    );
    if (actualizada == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Cuenta actualizada.')));
    }
    _cargar();
  }

  Future<void> _actualizarCredencialesCuenta(ProveedorDto proveedor, CuentaDto cuenta) async {
    final actualizada = await showDialog<CuentaDto>(
      context: context,
      builder: (_) => ActualizarCredencialesCuentaDialog(proveedorId: proveedor.id, cuenta: cuenta),
    );
    if (actualizada == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Credenciales actualizadas.')));
    }
    _cargar();
  }

  Future<void> _cambiarEstadoCuenta(ProveedorDto proveedor, CuentaDto cuenta) async {
    setState(() => _procesando.add(cuenta.id));
    try {
      if (cuenta.activa) {
        await ref.read(proveedoresServiceProvider).desactivarCuenta(proveedor.id, cuenta.id);
      } else {
        await ref.read(proveedoresServiceProvider).reactivarCuenta(proveedor.id, cuenta.id);
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(cuenta.id));
    }
  }

  // ─────────────────────────────────────────────────────────────
  //  Servicios de paquetería (2026-10-05)
  // ─────────────────────────────────────────────────────────────

  /// Carga los servicios de un proveedor (si no están cacheados).
  Future<void> _cargarServicios(String proveedorId) async {
    setState(() => _cargandoServicios.add(proveedorId));
    try {
      final servicios = await ref.read(serviciosPaqueteriaServiceProvider).listarPorProveedor(proveedorId);
      if (mounted) setState(() => _serviciosPorProveedor[proveedorId] = servicios);
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('No se pudieron cargar los servicios: ${e.mensaje}')),
        );
      }
    } finally {
      if (mounted) setState(() => _cargandoServicios.remove(proveedorId));
    }
  }

  /// Sincroniza los servicios consultando el adapter del proveedor.
  Future<void> _sincronizarServicios(ProveedorDto proveedor) async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Sincronizar servicios — ${proveedor.nombre}'),
        content: const Text(
          'Se consultará el adapter del proveedor para descubrir sus servicios actuales. '
          'Los que no existan en el catálogo se crearán; los que ya existan se actualizarán. '
          'NO se cambia el estado (habilitado/deshabilitado) de los existentes.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Sincronizar')),
        ],
      ),
    );
    if (confirmar != true) return;

    setState(() => _sincronizando.add(proveedor.id));
    try {
      final servicios = await ref.read(serviciosPaqueteriaServiceProvider).sincronizar(proveedor.id);
      if (mounted) {
        setState(() => _serviciosPorProveedor[proveedor.id] = servicios);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${servicios.length} servicio(s) sincronizado(s).')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      }
    } finally {
      if (mounted) setState(() => _sincronizando.remove(proveedor.id));
    }
  }

  /// Prende/apaga un servicio puntual.
  Future<void> _cambiarHabilitadoServicio(ServicioPaqueteriaDto servicio) async {
    setState(() => _cambiandoServicio.add(servicio.id));
    try {
      final actualizado = await ref
          .read(serviciosPaqueteriaServiceProvider)
          .habilitar(servicio.id, habilitado: !servicio.habilitado);
      // Reemplazar el servicio en la lista cacheada.
      if (mounted) {
        setState(() {
          final lista = _serviciosPorProveedor[servicio.proveedorId];
          if (lista != null) {
            final indice = lista.indexWhere((s) => s.id == servicio.id);
            if (indice != -1) lista[indice] = actualizado;
          }
        });
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _cambiandoServicio.remove(servicio.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
          SwitchListTile(
            value: _incluirInactivos,
            onChanged: (valor) {
              setState(() => _incluirInactivos = valor);
              _cargar();
            },
            contentPadding: EdgeInsets.zero,
            title: const Text('Incluir proveedores inactivos'),
          ),
          const SizedBox(height: 8),
          if (_cargando)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_proveedores.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('Todavía no hay proveedores registrados.')),
            )
          else
            for (final proveedor in _proveedores) _tarjetaProveedor(context, proveedor),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirAlta,
        icon: const Icon(Icons.add_business_outlined),
        label: const Text('Nuevo proveedor'),
      ),
    );
  }

  Widget _tarjetaProveedor(BuildContext context, ProveedorDto proveedor) {
    final procesando = _procesando.contains(proveedor.id);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(child: Text(proveedor.nombre.trim().isNotEmpty ? proveedor.nombre.trim()[0].toUpperCase() : '?')),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(proveedor.nombre, style: Theme.of(context).textTheme.titleMedium),
                      Text(proveedor.codigo, style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Chip(label: Text(proveedor.tipoIntegracion.etiqueta), visualDensity: VisualDensity.compact),
                    const SizedBox(height: 4),
                    Chip(
                      label: Text(proveedor.activo ? 'Activo' : 'Inactivo'),
                      backgroundColor:
                          (proveedor.activo ? Colors.green : Theme.of(context).colorScheme.error).withValues(alpha: 0.15),
                      labelStyle:
                          TextStyle(color: proveedor.activo ? Colors.green : Theme.of(context).colorScheme.error),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              value: proveedor.soportaRecoleccion,
              onChanged: procesando ? null : (_) => _alternarSoportaRecoleccion(proveedor),
              contentPadding: EdgeInsets.zero,
              dense: true,
              title: const Text('Solicitar recolección a domicilio'),
              subtitle: const Text('Muestra la opción al vendedor al generar una guía con este proveedor.'),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              dense: true,
              leading: const Icon(Icons.view_in_ar_outlined),
              title: Text('Factor volumétrico: ${proveedor.factorVolumetrico}'),
              subtitle: const Text('Se cobra el mayor entre peso real y (largo × ancho × alto) / factor.'),
              trailing: IconButton(
                tooltip: 'Cambiar factor',
                icon: const Icon(Icons.edit_outlined, size: 18),
                onPressed: procesando ? null : () => _editarFactorVolumetrico(proveedor),
              ),
            ),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: procesando ? null : () => _editar(proveedor),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: procesando ? null : () => _cambiarEstado(proveedor),
                  icon: procesando
                      ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                      : Icon(proveedor.activo ? Icons.block_outlined : Icons.check_circle_outline, size: 18),
                  label: Text(proveedor.activo ? 'Desactivar' : 'Reactivar'),
                ),
              ],
            ),
            // ─── Servicios de paquetería (2026-10-05) ───
            _expansionServicios(context, proveedor),
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text('Cuentas (${proveedor.cuentas.length})'),
              children: [
                for (final cuenta in proveedor.cuentas) _filaCuenta(context, proveedor, cuenta),
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _agregarCuenta(proveedor),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Agregar cuenta'),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// ExpansionTile con los servicios del proveedor (2026-10-05).
  /// Al expandir, carga los servicios del backend (lazy load).
  Widget _expansionServicios(BuildContext context, ProveedorDto proveedor) {
    final servicios = _serviciosPorProveedor[proveedor.id];
    final cargando = _cargandoServicios.contains(proveedor.id);
    final sincronizando = _sincronizando.contains(proveedor.id);

    return ExpansionTile(
      tilePadding: EdgeInsets.zero,
      onExpansionChanged: (abierto) {
        // Lazy load: solo carga los servicios la primera vez.
        if (abierto && servicios == null && !cargando) {
          _cargarServicios(proveedor.id);
        }
      },
      title: Row(
        children: [
          const Icon(Icons.category_outlined, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              servicios == null ? 'Servicios' : 'Servicios (${servicios.length})',
              style: Theme.of(context).textTheme.titleSmall,
            ),
          ),
          if (servicios != null)
            Chip(
              label: Text('${servicios.where((s) => s.habilitado).length} activos'),
              visualDensity: VisualDensity.compact,
              backgroundColor: Colors.green.withValues(alpha: 0.15),
            ),
        ],
      ),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Servicios que ofrece este proveedor. Los deshabilitados no se cotizan ni se ofrecen en masivas.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: sincronizando ? null : () => _sincronizarServicios(proveedor),
                icon: sincronizando
                    ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.sync, size: 18),
                label: Text(sincronizando ? 'Sincronizando…' : 'Sincronizar'),
              ),
            ],
          ),
        ),
        if (cargando)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (servicios == null || servicios.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Text('Todavía no hay servicios. Presiona "Sincronizar" para descubrirlos.'),
          )
        else
          for (final servicio in servicios) _filaServicio(context, servicio),
      ],
    );
  }

  Widget _filaServicio(BuildContext context, ServicioPaqueteriaDto servicio) {
    final cambiando = _cambiandoServicio.contains(servicio.id);
    final tema = Theme.of(context);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        border: Border.all(
          color: servicio.habilitado ? tema.colorScheme.primary.withValues(alpha: 0.3) : tema.dividerColor,
        ),
        borderRadius: BorderRadius.circular(8),
        color: servicio.habilitado ? tema.colorScheme.primary.withValues(alpha: 0.03) : null,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  servicio.nombre,
                  style: tema.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: servicio.habilitado ? null : tema.colorScheme.outline,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  servicio.codigo,
                  style: tema.textTheme.bodySmall?.copyWith(
                    color: tema.colorScheme.outline,
                    fontFamily: 'monospace',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          if (cambiando)
            const SizedBox(height: 24, width: 24, child: CircularProgressIndicator(strokeWidth: 2))
          else
            Switch(
              value: servicio.habilitado,
              onChanged: (_) => _cambiarHabilitadoServicio(servicio),
            ),
        ],
      ),
    );
  }

  /// Ver Cuenta.ModoCosteo en el backend — de dónde sale el costo al cotizar.
  Future<void> _cambiarModoCosteo(ProveedorDto proveedor, CuentaDto cuenta, ModoCosteo modo) async {
    if (modo == cuenta.modoCosteo) return;
    setState(() => _procesando.add(cuenta.id));
    try {
      await ref.read(proveedoresServiceProvider).establecerModoCosteo(proveedor.id, cuenta.id, modo);
      await _cargar();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('${cuenta.alias}: ${modo.etiqueta}.')));
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _procesando.remove(cuenta.id));
    }
  }

  /// Renglón de una cuenta: nombre + acciones arriba, y abajo los chips de
  /// estado en un Wrap para que en celular se acomoden en varias líneas en
  /// vez de aplastar el nombre.
  Widget _filaCuenta(BuildContext context, ProveedorDto proveedor, CuentaDto cuenta) {
    final procesando = _procesando.contains(cuenta.id);
    final tema = Theme.of(context);
    final esMatriz = cuenta.modoCosteo != ModoCosteo.api;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 8, 4, 10),
      decoration: BoxDecoration(
        border: Border.all(color: tema.dividerColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(cuenta.alias, style: tema.textTheme.titleSmall, overflow: TextOverflow.ellipsis),
                    Text('No. ${cuenta.numeroCuenta}', style: tema.textTheme.bodySmall, overflow: TextOverflow.ellipsis),
                  ],
                ),
              ),
              IconButton(
                onPressed: procesando ? null : () => _editarCuenta(proveedor, cuenta),
                icon: const Icon(Icons.edit_outlined, size: 20),
                tooltip: 'Editar cuenta',
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                onPressed: procesando ? null : () => _actualizarCredencialesCuenta(proveedor, cuenta),
                icon: const Icon(Icons.key_outlined, size: 20),
                tooltip: cuenta.tieneCredenciales ? 'Reemplazar credenciales' : 'Configurar credenciales',
                visualDensity: VisualDensity.compact,
              ),
              IconButton(
                onPressed: procesando ? null : () => _cambiarEstadoCuenta(proveedor, cuenta),
                icon: procesando
                    ? const SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2))
                    : Icon(cuenta.activa ? Icons.block_outlined : Icons.check_circle_outline, size: 20),
                tooltip: cuenta.activa ? 'Desactivar cuenta' : 'Reactivar cuenta',
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              PopupMenuButton<ModoCosteo>(
                enabled: !procesando,
                tooltip: 'Cambiar modo de costeo',
                initialValue: cuenta.modoCosteo,
                onSelected: (modo) => _cambiarModoCosteo(proveedor, cuenta, modo),
                itemBuilder: (_) => [
                  for (final modo in ModoCosteo.values)
                    PopupMenuItem(
                      value: modo,
                      child: ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(modo.etiqueta),
                        subtitle: Text(modo.descripcion),
                      ),
                    ),
                ],
                child: Chip(
                  avatar: Icon(esMatriz ? Icons.grid_on_outlined : Icons.cloud_outlined, size: 16),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [Text(cuenta.modoCosteo.etiqueta), const Icon(Icons.arrow_drop_down, size: 18)],
                  ),
                  backgroundColor: esMatriz ? tema.colorScheme.primary.withValues(alpha: 0.10) : null,
                  visualDensity: VisualDensity.compact,
                ),
              ),
              Chip(
                label: Text(cuenta.activa ? 'Activa' : 'Inactiva'),
                backgroundColor: (cuenta.activa ? Colors.green : tema.colorScheme.error).withValues(alpha: 0.15),
                labelStyle: TextStyle(color: cuenta.activa ? Colors.green : tema.colorScheme.error),
                visualDensity: VisualDensity.compact,
              ),
              Chip(
                label: Text(cuenta.tieneCredenciales ? 'Credenciales OK' : 'Credenciales pendientes'),
                backgroundColor: (cuenta.tieneCredenciales ? Colors.green : Colors.orange).withValues(alpha: 0.15),
                labelStyle: TextStyle(color: cuenta.tieneCredenciales ? Colors.green : Colors.orange),
                visualDensity: VisualDensity.compact,
              ),
              ActionChip(
                avatar: const Icon(Icons.table_chart_outlined, size: 16),
                label: const Text('Matriz de costos'),
                onPressed: () => context.push('/admin/costeo?cuentaId=${cuenta.id}'),
                visualDensity: VisualDensity.compact,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

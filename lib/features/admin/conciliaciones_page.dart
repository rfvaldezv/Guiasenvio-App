import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/conciliacion.dart';
import '../../models/proveedor.dart';
import '../../services/conciliaciones_service.dart';
import '../../services/proveedores_service.dart';
import 'agregar_detalle_conciliacion_dialog.dart';
import 'cerrar_conciliacion_dialog.dart';
import 'nueva_conciliacion_dialog.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Pantalla exclusiva de Administrador: conciliación manual (MVP) del
/// soporte del proveedor contra los consumos del sistema
/// (ConciliacionesController) — abrir una conciliación por periodo, ir
/// agregando el detalle de cada guía del soporte del proveedor, y cerrarla.
class ConciliacionesPage extends ConsumerStatefulWidget {
  const ConciliacionesPage({super.key});

  @override
  ConsumerState<ConciliacionesPage> createState() => _ConciliacionesPageState();
}

class _ConciliacionesPageState extends ConsumerState<ConciliacionesPage> {
  bool _cargando = true;
  String? _mensajeError;
  List<ConciliacionDto> _conciliaciones = [];
  List<ProveedorDto> _proveedores = [];
  final Set<String> _procesando = {};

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
      final resultados = await Future.wait([
        ref.read(conciliacionesServiceProvider).listarPendientes(),
        ref.read(proveedoresServiceProvider).listar(soloActivos: false),
      ]);
      if (mounted) {
        setState(() {
          _conciliaciones = resultados[0] as List<ConciliacionDto>;
          _proveedores = resultados[1] as List<ProveedorDto>;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  String _nombreProveedor(String proveedorId) => _proveedores
      .firstWhere(
        (p) => p.id == proveedorId,
        orElse: () => const ProveedorDto(
          id: '',
          nombre: 'Proveedor',
          codigo: '',
          tipoIntegracion: TipoIntegracionProveedor.apiDirecta,
          activo: true,
          cuentas: [],
        ),
      )
      .nombre;

  Future<void> _abrirAlta() async {
    final nueva = await showDialog<ConciliacionDto>(
      context: context,
      builder: (_) => NuevaConciliacionDialog(proveedores: _proveedores),
    );
    if (nueva == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Conciliación creada.')));
    }
    _cargar();
  }

  Future<void> _agregarDetalle(ConciliacionDto conciliacion) async {
    final detalle = await showDialog<ConciliacionDetalleDto>(
      context: context,
      builder: (_) => AgregarDetalleConciliacionDialog(conciliacionId: conciliacion.id),
    );
    if (detalle == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Detalle agregado.')));
    }
    _cargar();
  }

  Future<void> _cerrar(ConciliacionDto conciliacion) async {
    final cerrada = await showDialog<ConciliacionDto>(
      context: context,
      builder: (_) => CerrarConciliacionDialog(conciliacion: conciliacion),
    );
    if (cerrada == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Conciliación cerrada: ${cerrada.estado.etiqueta}.')),
      );
    }
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: _cargando
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              children: [
                if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
                if (_conciliaciones.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(child: Text('No hay conciliaciones pendientes.')),
                  )
                else
                  for (final conciliacion in _conciliaciones) _tarjetaConciliacion(context, conciliacion),
              ],
            ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirAlta,
        icon: const Icon(Icons.add),
        label: const Text('Nueva conciliación'),
      ),
    );
  }

  Widget _tarjetaConciliacion(BuildContext context, ConciliacionDto conciliacion) {
    final procesando = _procesando.contains(conciliacion.id);
    final colorEstado = switch (conciliacion.estado) {
      EstadoConciliacion.pendiente => Colors.orange,
      EstadoConciliacion.enRevision => Colors.blue,
      EstadoConciliacion.conciliada => Colors.green,
      EstadoConciliacion.conDiferencias => Theme.of(context).colorScheme.error,
    };

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_nombreProveedor(conciliacion.proveedorId), style: Theme.of(context).textTheme.titleMedium),
                      Text(
                        '${_formatoFecha.format(conciliacion.periodoInicio)} – ${_formatoFecha.format(conciliacion.periodoFin)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                Chip(
                  label: Text(conciliacion.estado.etiqueta),
                  backgroundColor: colorEstado.withValues(alpha: 0.15),
                  labelStyle: TextStyle(color: colorEstado),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 8),
            for (final detalle in conciliacion.detalles) _filaDetalle(context, detalle),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: procesando ? null : () => _agregarDetalle(conciliacion),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Agregar detalle'),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  onPressed: procesando ? null : () => _cerrar(conciliacion),
                  icon: const Icon(Icons.lock_outline, size: 18),
                  label: const Text('Cerrar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _filaDetalle(BuildContext context, ConciliacionDetalleDto detalle) {
    final diferencia = detalle.diferencia;
    final costoSistema = detalle.costoSistema;
    final tieneDiferencia = diferencia != null && diferencia != 0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              '${detalle.numeroGuiaProveedor} · Proveedor: ${_formatoMoneda.format(detalle.costoProveedor)}'
              '${costoSistema != null ? ' · Sistema: ${_formatoMoneda.format(costoSistema)}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          if (diferencia != null)
            Text(
              _formatoMoneda.format(diferencia),
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tieneDiferencia ? Theme.of(context).colorScheme.error : Colors.green,
                    fontWeight: FontWeight.bold,
                  ),
            ),
        ],
      ),
    );
  }
}

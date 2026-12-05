import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/factura.dart';
import '../../models/forma_pago.dart';
import '../../services/facturas_service.dart';
import '../admin/descargar_factura.dart';


final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Pantalla "Mis facturas" para Vendedor / Agente / Mostrador.
///
/// A diferencia de FacturasPage (panel de Administrador, con
/// Pendientes/Emitidas/Canceladas/Buscar y acciones de emitir/cancelar/cobrar),
/// esta es una vista de CONSULTA: el vendedor ve las facturas que le
/// corresponden (propias o de su equipo) y puede descargar el PDF/XML.
///
/// Toggle "Solo míos" / "Todo mi equipo" (mismo patrón que MisGuiasPage):
///  - Solo míos → GET /api/facturas/mis-facturas (solo VendedorId = él).
///  - Todo mi equipo → GET /api/facturas/buscar (scope piramidal resuelto
///    del JWT en el backend; el frontend no manda vendedorId).
///
/// Filtros: texto (folio/UUID), estado, tipo, rango de fechas.
class MisFacturasPage extends ConsumerStatefulWidget {
  const MisFacturasPage({super.key});

  @override
  ConsumerState<MisFacturasPage> createState() => _MisFacturasPageState();
}

class _MisFacturasPageState extends ConsumerState<MisFacturasPage> {
  bool _cargando = true;
  String? _mensajeError;
  List<FacturaDto> _facturas = [];

  /// Toggle "Solo míos" / "Todo mi equipo". Default: solo míos.
  bool _verEquipo = false;

  // Filtros
  final _textoController = TextEditingController();
  EstadoFactura? _estadoFiltro;
  TipoFactura? _tipoFiltro;
  DateTime? _desde;
  DateTime? _hasta;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _textoController.dispose();
    super.dispose();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      final service = ref.read(facturasServiceProvider);
      final texto = _textoController.text.trim();

      final facturas = _verEquipo
          ? await service.buscar(
              texto: texto.isEmpty ? null : texto,
              estado: _estadoFiltro,
              tipo: _tipoFiltro,
              desde: _desde,
              hasta: _hasta,
            )
          : await service.listarMisFacturas(
              texto: texto.isEmpty ? null : texto,
              estado: _estadoFiltro,
              tipo: _tipoFiltro,
              desde: _desde,
              hasta: _hasta,
            );

      // Más recientes primero.
      facturas.sort((a, b) {
        final fa = a.fechaEmision ?? a.periodoFin;
        final fb = b.fechaEmision ?? b.periodoFin;
        return fb.compareTo(fa);
      });

      if (mounted) setState(() => _facturas = facturas);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _elegirFecha({required bool esDesde}) async {
    final inicial = (esDesde ? _desde : _hasta) ?? DateTime.now();
    final elegida = await showDatePicker(
      context: context,
      initialDate: inicial,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (elegida == null) return;
    setState(() {
      if (esDesde) {
        _desde = elegida;
      } else {
        _hasta = elegida;
      }
    });
    await _cargar();
  }

  void _limpiarFiltros() {
    setState(() {
      _textoController.clear();
      _estadoFiltro = null;
      _tipoFiltro = null;
      _desde = null;
      _hasta = null;
    });
    _cargar();
  }

  Color _colorEstado(EstadoFactura estado, ColorScheme esquema) => switch (estado) {
        EstadoFactura.pendiente => Colors.amber,
        EstadoFactura.emitida => Colors.green,
        EstadoFactura.cancelada => esquema.error,
        EstadoFactura.cobrada => esquema.primary,
      };

  /// "Cliente Fulano" / "Vendedor Fulano" — el backend ya resuelve
  /// clienteNombre/vendedorNombre (ver FacturaDto).
  String _receptorFactura(FacturaDto factura) => factura.tipo == TipoFactura.consumoCliente
      ? 'Cliente ${factura.clienteNombre ?? factura.clienteFinalId?.substring(0, 8) ?? '—'}'
      : 'Vendedor ${factura.vendedorNombre ?? factura.vendedorId?.substring(0, 8) ?? '—'}';

  bool get _hayFiltrosActivos =>
      _textoController.text.isNotEmpty ||
      _estadoFiltro != null ||
      _tipoFiltro != null ||
      _desde != null ||
      _hasta != null;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // ── Toggle + filtros ───────────────────────────────────────
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
          child: Column(
            children: [
              // Toggle "Solo míos" / "Todo mi equipo".
              Card(
                margin: const EdgeInsets.only(bottom: 12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.filter_alt_outlined, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('Ver facturas de:', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment<bool>(
                            value: false,
                            label: Text('Solo míos'),
                            icon: Icon(Icons.person_outline, size: 18),
                          ),
                          ButtonSegment<bool>(
                            value: true,
                            label: Text('Todo mi equipo'),
                            icon: Icon(Icons.groups_outlined, size: 18),
                          ),
                        ],
                        selected: {_verEquipo},
                        onSelectionChanged: (seleccion) {
                          setState(() => _verEquipo = seleccion.first);
                          _cargar();
                        },
                      ),
                    ],
                  ),
                ),
              ),

              // Búsqueda por texto.
              TextField(
                controller: _textoController,
                decoration: const InputDecoration(
                  labelText: 'Folio o UUID',
                  prefixIcon: Icon(Icons.search),
                  isDense: true,
                ),
                onSubmitted: (_) => _cargar(),
              ),
              const SizedBox(height: 12),

              // Estado / Tipo.
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<EstadoFactura?>(
                      initialValue: _estadoFiltro,
                      decoration: const InputDecoration(labelText: 'Estado', isDense: true),
                      items: [
                        const DropdownMenuItem<EstadoFactura?>(value: null, child: Text('Todos')),
                        for (final e in EstadoFactura.values)
                          DropdownMenuItem<EstadoFactura?>(value: e, child: Text(e.etiqueta)),
                      ],
                      onChanged: (valor) {
                        setState(() => _estadoFiltro = valor);
                        _cargar();
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<TipoFactura?>(
                      initialValue: _tipoFiltro,
                      decoration: const InputDecoration(labelText: 'Tipo', isDense: true),
                      items: [
                        const DropdownMenuItem<TipoFactura?>(value: null, child: Text('Todos')),
                        for (final t in TipoFactura.values)
                          DropdownMenuItem<TipoFactura?>(value: t, child: Text(t.etiqueta)),
                      ],
                      onChanged: (valor) {
                        setState(() => _tipoFiltro = valor);
                        _cargar();
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Rango de fechas.
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _elegirFecha(esDesde: true),
                      child: Text(_desde == null ? 'Desde' : _formatoFecha.format(_desde!)),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => _elegirFecha(esDesde: false),
                      child: Text(_hasta == null ? 'Hasta' : _formatoFecha.format(_hasta!)),
                    ),
                  ),
                  if (_hayFiltrosActivos)
                    IconButton(
                      tooltip: 'Limpiar filtros',
                      icon: const Icon(Icons.clear),
                      onPressed: _limpiarFiltros,
                    ),
                ],
              ),
            ],
          ),
        ),

        // ── Error ─────────────────────────────────────────────────
        if (_mensajeError != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: ErrorBanner(mensaje: _mensajeError!),
          ),

        // ── Lista ─────────────────────────────────────────────────
        Expanded(
          child: _cargando
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: _cargar,
                  child: _facturas.isEmpty
                      ? ListView(
                          // Necesario para que RefreshIndicator funcione aún
                          // cuando la lista está vacía.
                          children: const [
                            Padding(
                              padding: EdgeInsets.symmetric(vertical: 48),
                              child: Center(
                                child: Text('No hay facturas que coincidan con los filtros.'),
                              ),
                            ),
                          ],
                        )
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                          itemCount: _facturas.length,
                          itemBuilder: (context, i) => _tarjetaFactura(context, _facturas[i]),
                        ),
                ),
        ),
      ],
    );
  }

  Widget _tarjetaFactura(BuildContext context, FacturaDto factura) {
    final esquema = Theme.of(context).colorScheme;
    final receptor = _receptorFactura(factura);
    final color = _colorEstado(factura.estado, esquema);
    final puedeDescargar = factura.estado != EstadoFactura.pendiente;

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
                  child: Text(
                    'Folio ${factura.folio ?? '—'} · $receptor',
                    style: Theme.of(context).textTheme.titleMedium,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Chip(
                  label: Text(factura.estado.etiqueta),
                  backgroundColor: color.withValues(alpha: 0.15),
                  labelStyle: TextStyle(color: color),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(factura.tipo.etiqueta, style: Theme.of(context).textTheme.bodySmall),
            if (factura.uuidCfdi != null && factura.uuidCfdi!.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'UUID ${factura.uuidCfdi}',
                  style: Theme.of(context).textTheme.bodySmall,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              '${_formatoFecha.format(factura.periodoInicio)} – ${_formatoFecha.format(factura.periodoFin)}'
              '${factura.fechaEmision != null ? ' · emitida ${_formatoFecha.format(factura.fechaEmision!)}' : ''}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (factura.estado == EstadoFactura.cobrada && factura.fechaCobro != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  'Cobrada ${_formatoFecha.format(factura.fechaCobro!)}'
                  '${factura.formaPagoCobro != null ? ' · ${factura.formaPagoCobro!.toJson()}' : ''}'
                  '${factura.referenciaCobro != null ? ' · ref. ${factura.referenciaCobro}' : ''}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            const SizedBox(height: 8),
            Text(
              'Total ${_formatoMoneda.format(factura.total)}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: puedeDescargar
                  ? OutlinedButton.icon(
                      onPressed: () => descargarFactura(context, ref, factura.id, factura.folio),
                      icon: const Icon(Icons.download_outlined, size: 18),
                      label: const Text('Descargar'),
                    )
                  : const Chip(
                      avatar: Icon(Icons.hourglass_empty, size: 18),
                      label: Text('Pendiente de emitir'),
                      visualDensity: VisualDensity.compact,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

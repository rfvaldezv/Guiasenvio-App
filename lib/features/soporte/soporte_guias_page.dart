import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cotizacion.dart';
import '../../services/cotizaciones_service.dart';
import '../../services/usuarios_service.dart';
import 'buscar_guias_tab.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y, HH:mm', 'es_MX');

/// Panel de Soporte/Administrador: a diferencia de "Mis guías" (solo las del
/// vendedor autenticado), aquí se puede buscar y actuar sobre la guía o
/// cotización de CUALQUIER vendedor — pensado para servicio a cliente:
/// alguien llama con un folio o una ruta, sin que quien atiende sepa (o
/// necesite saber) a qué vendedor pertenece.
///
/// Dos pestañas:
/// - "Buscar guías": folio/origen/destino/estado/fechas → ver/compartir PDF,
///   solicitar factura, solicitar cancelación (ver BuscarGuiasTab).
/// - "Cotizaciones pendientes": cotizaciones ya aceptadas por el cliente que
///   nunca llegaron a convertirse en guía (el proveedor las rechazó, faltaron
///   datos, etc.) — el caso "se quedó pendiente por un error" que no se veía
///   en ningún lado antes de esta pantalla.
///
/// La bandeja de "Cancelaciones pendientes" (solicitudes del vendedor sin
/// resolver) y el historial de guías/facturas ya canceladas se movieron a su
/// propia sección del menú — ver CancelacionesPage — para que no quedaran
/// escondidas como una pestaña más de esta pantalla (pedido del usuario
/// 2026-09-14).
class SoporteGuiasPage extends ConsumerStatefulWidget {
  const SoporteGuiasPage({super.key});

  @override
  ConsumerState<SoporteGuiasPage> createState() => _SoporteGuiasPageState();
}

class _SoporteGuiasPageState extends ConsumerState<SoporteGuiasPage> with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(length: 2, vsync: this);

  /// id de usuario → nombre, para mostrar "vendedor: Fulano" en vez de un
  /// GUID en ambas pestañas — se carga una sola vez aquí y se comparte.
  Map<String, String> _nombresPorId = {};
  bool _cargandoUsuarios = true;

  @override
  void initState() {
    super.initState();
    _cargarUsuarios();
  }

  Future<void> _cargarUsuarios() async {
    try {
      final usuarios = await ref.read(usuariosServiceProvider).listarUsuarios();
      if (mounted) setState(() => _nombresPorId = {for (final u in usuarios) u.id: u.nombre});
    } on ApiException {
      // No es crítico: si falla, las pantallas simplemente muestran el id
      // crudo del vendedor en vez de su nombre.
    } finally {
      if (mounted) setState(() => _cargandoUsuarios = false);
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_cargandoUsuarios) {
      return const Center(child: CircularProgressIndicator());
    }

    return Column(
      children: [
        Material(
          color: Theme.of(context).colorScheme.surface,
          child: TabBar(
            controller: _tabController,
            tabs: const [
              Tab(text: 'Buscar guías'),
              Tab(text: 'Cotizaciones pendientes'),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              BuscarGuiasTab(nombresPorId: _nombresPorId),
              _CotizacionesPendientesTab(nombresPorId: _nombresPorId),
            ],
          ),
        ),
      ],
    );
  }
}

class _CotizacionesPendientesTab extends ConsumerStatefulWidget {
  const _CotizacionesPendientesTab({required this.nombresPorId});
  final Map<String, String> nombresPorId;

  @override
  ConsumerState<_CotizacionesPendientesTab> createState() => _CotizacionesPendientesTabState();
}

class _CotizacionesPendientesTabState extends ConsumerState<_CotizacionesPendientesTab> {
  bool _cargando = true;
  String? _mensajeError;
  List<CotizacionDto> _cotizaciones = [];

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
      final cotizaciones = await ref.read(cotizacionesServiceProvider).listarAceptadasSinGuia();
      if (mounted) setState(() => _cotizaciones = cotizaciones);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }

    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Cotizaciones que el cliente ya aceptó pero que nunca se convirtieron en guía '
            '(el proveedor la rechazó, faltaron datos, etc.) — desliza hacia abajo para actualizar.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
          if (_cotizaciones.isEmpty && _mensajeError == null)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('No hay ninguna cotización aceptada pendiente de convertirse en guía.')),
            ),
          for (final cotizacion in _cotizaciones) _tarjetaCotizacion(context, cotizacion),
        ],
      ),
    );
  }

  Widget _tarjetaCotizacion(BuildContext context, CotizacionDto cotizacion) {
    final vendedorNombre =
        widget.nombresPorId[cotizacion.vendedorId] ?? 'vendedor ${cotizacion.vendedorId.substring(0, 8)}';

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${cotizacion.origen} → ${cotizacion.destino}', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text('Vendedor: $vendedorNombre', style: Theme.of(context).textTheme.bodySmall),
            Text(
              'Cotizada: ${_formatoFecha.format(cotizacion.fechaCreacion)} · ${_formatoMoneda.format(cotizacion.precioCotizado)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

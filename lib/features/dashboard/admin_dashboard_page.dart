import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/dashboard.dart';
import '../../models/sla_dashboard.dart';
import '../../models/usuario.dart';
import '../../services/dashboards_service.dart';
import '../../services/sla_service.dart';
import '../../services/usuarios_service.dart';
import 'widgets/dashboard_widgets.dart';

/// Dashboard global de Administrador — ingresos/margen, conversión de
/// cotizaciones, guías por estado/proveedor, top vendedores, comisiones,
/// facturación y alertas, con comparación contra el periodo anterior — ver
/// DashboardsController.Administrador. Panel de Reportes (`/admin/reportes`)
/// sigue existiendo aparte para el detalle tabular con filtros; este
/// dashboard es la vista rápida de "cómo va el negocio ahora".
///
/// "Ver como vendedor" (2026-10-05): un dropdown permite al Admin acotar
/// el dashboard a un vendedor específico + su equipo (scope piramidal),
/// sin tener que loguearse como él. Útil para auditoría / soporte.
///
/// SLA (2026-10-03): se carga también el dashboard de SLA en paralelo y se
/// muestra un SlaCard resumen. Click → navega a /sla.
class AdminDashboardPage extends ConsumerStatefulWidget {
  const AdminDashboardPage({super.key});

  @override
  ConsumerState<AdminDashboardPage> createState() => _AdminDashboardPageState();
}

class _AdminDashboardPageState extends ConsumerState<AdminDashboardPage> {
  PeriodoDashboard _periodo = PeriodoDashboard.mesActual;
  bool _cargando = true;
  String? _mensajeError;
  DashboardAdministradorDto? _dashboard;
  SlaDashboardDto? _sla;

  /// "Ver como vendedor" (2026-10-05): null = ver todo el proyecto
  /// (comportamiento histórico). Si tiene valor, el dashboard se acota a
  /// ese vendedor + su equipo.
  String? _vendedorIdSeleccionado;

  /// Lista de vendedores para el dropdown.
  List<UsuarioDto> _vendedores = [];

  @override
  void initState() {
    super.initState();
    _cargarVendedores();
    _cargar();
  }

  Future<void> _cargarVendedores() async {
    try {
      final vendedores = await ref.read(usuariosServiceProvider).listarVendedores();
      if (mounted) setState(() => _vendedores = vendedores);
    } on ApiException {
      // Silencioso — si falla, el dropdown simplemente queda con la opción
      // "Todos los vendedores" únicamente. No es crítico para el dashboard.
    }
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      // Cargamos dashboard + SLA en paralelo — el segundo es rápido (en
      // vivo, sin caché) y mejora la UX al mostrarlos juntos.
      final resultados = await Future.wait([
        ref.read(dashboardsServiceProvider).administrador(
              _periodo,
              vendedorId: _vendedorIdSeleccionado,
            ),
        ref.read(slaServiceProvider).dashboard(periodo: _periodo, soloMios: false),
      ]);
      if (mounted) {
        setState(() {
          _dashboard = resultados[0] as DashboardAdministradorDto;
          _sla = resultados[1] as SlaDashboardDto;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  void _cambiarPeriodo(PeriodoDashboard periodo) {
    setState(() => _periodo = periodo);
    _cargar();
  }

  void _cambiarVendedor(String? vendedorId) {
    setState(() => _vendedorIdSeleccionado = vendedorId);
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = _dashboard;

    return RefreshIndicator(
      onRefresh: _cargar,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),

            // "Ver como vendedor" (2026-10-05): solo el Admin tiene este
            // dropdown. Si elige un vendedor, todo el dashboard se acota a
            // ese vendedor + su equipo.
            DropdownButtonFormField<String?>(
              initialValue: _vendedorIdSeleccionado,
              isExpanded: true,
              decoration: const InputDecoration(
                labelText: 'Ver como',
                helperText: 'Vacío = ver todo el proyecto',
                isDense: true,
              ),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Todos los vendedores (proyecto completo)'),
                ),
                for (final v in _vendedores)
                  DropdownMenuItem<String?>(
                    value: v.id,
                    child: Text(v.nombre, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: _cambiarVendedor,
            ),
            const SizedBox(height: 12),

            PeriodoSelector(periodo: _periodo, onChanged: _cambiarPeriodo),
            const SizedBox(height: 16),
            if (_cargando && dashboard == null)
              const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: Center(child: CircularProgressIndicator()))
            else if (dashboard != null) ...[
              Text(dashboard.rangoPeriodo.etiqueta, style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.outline)),
              const SizedBox(height: 12),
              // SLA (2026-10-03): resumen arriba — Admin ve todo (sin toggle).
              if (_sla != null) ...[
                SlaCard(
                  porcentajeIncidencias: _sla!.porcentajeIncidencias,
                  estandar: _sla!.estandar,
                  estatus: _sla!.estatus,
                  onTap: () => context.go('/sla'),
                ),
                const SizedBox(height: 16),
              ],
              AlertasCard(alertas: dashboard.alertas),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(width: 220, child: KpiCard(titulo: 'Ingresos', kpi: dashboard.ingresos)),
                  SizedBox(width: 220, child: KpiCard(titulo: 'Margen', kpi: dashboard.margen)),
                  SizedBox(width: 220, child: KpiCard(titulo: 'Guías generadas', kpi: dashboard.guiasGeneradas, esEntero: true)),
                  SizedBox(width: 220, child: KpiCard(titulo: 'Conversión de cotizaciones', kpi: dashboard.tasaConversionCotizaciones, esPorcentaje: true)),
                ],
              ),
              const SizedBox(height: 16),
              SerieLineChartCard(titulo: 'Ingresos por día', puntos: dashboard.ingresosPorDia),
              const SizedBox(height: 16),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: DistribucionDonutCard(titulo: 'Guías por estado', datos: dashboard.guiasPorEstado)),
                  const SizedBox(width: 16),
                  Expanded(child: DistribucionDonutCard(titulo: 'Guías por proveedor', datos: dashboard.guiasPorProveedor)),
                ],
              ),
              const SizedBox(height: 16),
              RankingCard(titulo: 'Top 5 vendedores', items: dashboard.topVendedores),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Comisiones del periodo', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      _filaMonto(context, 'Pendientes', dashboard.comisionesPendientes),
                      _filaMonto(context, 'Autorizadas', dashboard.comisionesAutorizadas),
                      _filaMonto(context, 'Pagadas', dashboard.comisionesPagadas),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Facturación del periodo', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      _filaMonto(context, 'Emitida', dashboard.facturacionEmitida),
                      _filaMonto(context, 'Pendiente', dashboard.facturacionPendiente),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              ClientesRiesgoCard(clientes: dashboard.clientesEnRiesgo),
              const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    );
  }

  Widget _filaMonto(BuildContext context, String etiqueta, double monto) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(etiqueta, style: Theme.of(context).textTheme.bodyMedium),
            Text(formatoMonedaDashboard.format(monto), style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
        ),
      );
}

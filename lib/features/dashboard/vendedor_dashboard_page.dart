import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/dashboard.dart';
import '../../models/sla_dashboard.dart';
import '../../services/dashboards_service.dart';
import '../../services/sla_service.dart';
import 'widgets/dashboard_widgets.dart';

/// Dashboard de autoservicio de un Vendedor — ingresos/margen/conversión
/// del negocio completo que administra (él mismo + los Agentes de su
/// equipo, ver DashboardsController.Vendedor), sus comisiones y un
/// desglose de quién de su equipo está generando más.
///
/// Toggle "Solo míos / Todo mi equipo" (2026-10-02): mismo patrón que ya
/// usan Mis Guías, Mis Facturas y Cancelaciones. Cuando es "Solo míos" se
/// manda scope=Mio al backend y se oculta el card "Tu equipo" (no aplica).
///
/// SLA (2026-10-03): se carga en paralelo el SLA con el mismo scope que el
/// dashboard (Solo míos / Todo mi equipo) y se muestra un SlaCard resumen.
/// Click → navega a /sla.
class VendedorDashboardPage extends ConsumerStatefulWidget {
  const VendedorDashboardPage({super.key});

  @override
  ConsumerState<VendedorDashboardPage> createState() => _VendedorDashboardPageState();
}

class _VendedorDashboardPageState extends ConsumerState<VendedorDashboardPage> {
  PeriodoDashboard _periodo = PeriodoDashboard.mesActual;
  ScopeDashboard _scope = ScopeDashboard.equipo;
  bool _cargando = true;
  String? _mensajeError;
  DashboardVendedorDto? _dashboard;
  SlaDashboardDto? _sla;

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
      // El SLA respeta el mismo scope (Mio/Equipo) que el dashboard.
      final soloMios = _scope == ScopeDashboard.mio;
      final resultados = await Future.wait([
        ref.read(dashboardsServiceProvider).vendedor(_periodo, scope: _scope),
        ref.read(slaServiceProvider).dashboard(periodo: _periodo, soloMios: soloMios),
      ]);
      if (mounted) {
        setState(() {
          _dashboard = resultados[0] as DashboardVendedorDto;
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

  void _cambiarScope(ScopeDashboard scope) {
    setState(() => _scope = scope);
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = _dashboard;
    final verEquipo = _scope == ScopeDashboard.equipo;

    return RefreshIndicator(
      onRefresh: _cargar,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
            PeriodoSelector(periodo: _periodo, onChanged: _cambiarPeriodo),
            const SizedBox(height: 12),
            // Toggle "Solo míos / Todo mi equipo".
            Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: [
                    const Icon(Icons.filter_alt_outlined, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text('Ver dashboard de:', style: TextStyle(fontWeight: FontWeight.w600)),
                    ),
                    SegmentedButton<ScopeDashboard>(
                      segments: const [
                        ButtonSegment<ScopeDashboard>(
                          value: ScopeDashboard.mio,
                          label: Text('Solo míos'),
                          icon: Icon(Icons.person_outline, size: 18),
                        ),
                        ButtonSegment<ScopeDashboard>(
                          value: ScopeDashboard.equipo,
                          label: Text('Todo mi equipo'),
                          icon: Icon(Icons.groups_outlined, size: 18),
                        ),
                      ],
                      selected: {_scope},
                      onSelectionChanged: (seleccion) => _cambiarScope(seleccion.first),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            if (_cargando && dashboard == null)
              const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: Center(child: CircularProgressIndicator()))
            else if (dashboard != null) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      dashboard.rangoPeriodo.etiqueta,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.outline),
                    ),
                  ),
                  if (verEquipo)
                    Text(
                      '${dashboard.tamanoEquipo} en tu equipo',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.outline),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              // SLA (2026-10-03): respeta el scope actual (Mio/Equipo).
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
                  SizedBox(
                    width: 220,
                    child: KpiCard(
                      titulo: verEquipo ? 'Ingresos (tú + tu equipo)' : 'Ingresos (solo míos)',
                      kpi: dashboard.ingresos,
                    ),
                  ),
                  SizedBox(width: 220, child: KpiCard(titulo: 'Margen', kpi: dashboard.margen)),
                  SizedBox(width: 220, child: KpiCard(titulo: 'Guías generadas', kpi: dashboard.guiasGeneradas, esEntero: true)),
                  SizedBox(width: 220, child: KpiCard(titulo: 'Conversión de cotizaciones', kpi: dashboard.tasaConversionCotizaciones, esPorcentaje: true)),
                ],
              ),
              const SizedBox(height: 16),
              SerieLineChartCard(titulo: 'Ingresos por día', puntos: dashboard.ingresosPorDia),
              const SizedBox(height: 16),
              DistribucionDonutCard(titulo: 'Guías por estado', datos: dashboard.guiasPorEstado),
              const SizedBox(height: 16),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        verEquipo ? 'Tus comisiones del periodo (equipo)' : 'Tus comisiones del periodo',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      _filaMonto(context, 'Pendientes', dashboard.comisionesPendientes),
                      _filaMonto(context, 'Autorizadas', dashboard.comisionesAutorizadas),
                      _filaMonto(context, 'Pagadas', dashboard.comisionesPagadas),
                    ],
                  ),
                ),
              ),
              // RankingCard de equipo solo aplica si estamos viendo al
              // equipo — en "Solo míos" no tiene sentido.
              if (verEquipo) ...[
                const SizedBox(height: 16),
                RankingCard(
                  titulo: 'Tu equipo',
                  items: dashboard.topAgentesEquipo,
                  subtituloVacio: dashboard.tamanoEquipo == 0
                      ? 'Todavía no tienes a nadie en tu equipo — ver "Mi equipo".'
                      : 'Nadie de tu equipo generó guías en este periodo.',
                ),
              ],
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

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/dashboard.dart';
import '../../services/dashboards_service.dart';
import 'widgets/dashboard_widgets.dart';

/// Dashboard de autoservicio de un Vendedor — ingresos/margen/conversión
/// del negocio completo que administra (él mismo + los Agentes de su
/// equipo, ver DashboardsController.Vendedor), sus comisiones y un
/// desglose de quién de su equipo está generando más.
class VendedorDashboardPage extends ConsumerStatefulWidget {
  const VendedorDashboardPage({super.key});

  @override
  ConsumerState<VendedorDashboardPage> createState() => _VendedorDashboardPageState();
}

class _VendedorDashboardPageState extends ConsumerState<VendedorDashboardPage> {
  PeriodoDashboard _periodo = PeriodoDashboard.mesActual;
  bool _cargando = true;
  String? _mensajeError;
  DashboardVendedorDto? _dashboard;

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
      final dashboard = await ref.read(dashboardsServiceProvider).vendedor(_periodo);
      if (mounted) setState(() => _dashboard = dashboard);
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
            PeriodoSelector(periodo: _periodo, onChanged: _cambiarPeriodo),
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
                  Text(
                    '${dashboard.tamanoEquipo} en tu equipo',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.outline),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AlertasCard(alertas: dashboard.alertas),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(width: 220, child: KpiCard(titulo: 'Ingresos (tú + tu equipo)', kpi: dashboard.ingresos)),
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
                      Text('Tus comisiones del periodo', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 12),
                      _filaMonto(context, 'Pendientes', dashboard.comisionesPendientes),
                      _filaMonto(context, 'Autorizadas', dashboard.comisionesAutorizadas),
                      _filaMonto(context, 'Pagadas', dashboard.comisionesPagadas),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              RankingCard(
                titulo: 'Tu equipo',
                items: dashboard.topAgentesEquipo,
                subtituloVacio: dashboard.tamanoEquipo == 0
                    ? 'Todavía no tienes a nadie en tu equipo — ver "Mi equipo".'
                    : 'Nadie de tu equipo generó guías en este periodo.',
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

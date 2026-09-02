import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/dashboard.dart';
import '../../services/dashboards_service.dart';
import 'widgets/dashboard_widgets.dart';

/// Dashboard de autoservicio para Agente/Mostrador: su gasto/guías del
/// periodo, su saldo de cuenta corriente (cuando aplica) y sus cotizaciones
/// por vencer — ver DashboardsController.MiDashboard.
class MiDashboardPage extends ConsumerStatefulWidget {
  const MiDashboardPage({super.key});

  @override
  ConsumerState<MiDashboardPage> createState() => _MiDashboardPageState();
}

class _MiDashboardPageState extends ConsumerState<MiDashboardPage> {
  PeriodoDashboard _periodo = PeriodoDashboard.mesActual;
  bool _cargando = true;
  String? _mensajeError;
  MiDashboardDto? _dashboard;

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
      final dashboard = await ref.read(dashboardsServiceProvider).miDashboard(_periodo);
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
              Text(
                dashboard.rangoPeriodo.etiqueta,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.outline),
              ),
              const SizedBox(height: 12),
              AlertasCard(alertas: dashboard.alertas),
              const SizedBox(height: 16),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(width: 220, child: KpiCard(titulo: 'Gasto total', kpi: dashboard.gastoTotal)),
                  SizedBox(width: 220, child: KpiCard(titulo: 'Guías generadas', kpi: dashboard.guiasGeneradas, esEntero: true)),
                ],
              ),
              const SizedBox(height: 16),
              if (dashboard.tieneCuentaPropia) ...[
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Mi cuenta corriente', style: Theme.of(context).textTheme.titleMedium),
                            SemaforoChip(
                              nivel: dashboard.semaforoCuenta,
                              texto: dashboard.porcentajeUtilizado != null
                                  ? '${dashboard.porcentajeUtilizado!.toStringAsFixed(0)}% usado'
                                  : (dashboard.semaforoCuenta == SemaforoNivel.verde ? 'Al corriente' : 'Revisar'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text('Saldo actual: ${formatoMonedaDashboard.format(dashboard.saldoActual)}'),
                        if (dashboard.limiteCredito != null)
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: Text('Límite de crédito: ${formatoMonedaDashboard.format(dashboard.limiteCredito!)}'),
                          ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
              ],
              SerieLineChartCard(titulo: 'Gasto mensual (últimos 6 meses)', puntos: dashboard.gastoMensual6Meses),
              const SizedBox(height: 16),
              DistribucionDonutCard(titulo: 'Mis guías por estado', datos: dashboard.guiasPorEstado),
              const SizedBox(height: 16),
              UltimasGuiasCard(guias: dashboard.ultimasGuias),
              const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    );
  }
}

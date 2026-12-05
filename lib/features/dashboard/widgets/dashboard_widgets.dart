import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../models/dashboard.dart';

/// Formato de moneda compartido por los 3 dashboards — mismo patrón que
/// `_formatoMoneda` en reportes_page.dart, aquí público porque lo usan
/// varios widgets y las 3 pantallas.
final formatoMonedaDashboard = NumberFormat.currency(locale: 'es_MX', symbol: r'$');

Color colorSemaforo(SemaforoNivel nivel) => switch (nivel) {
      SemaforoNivel.verde => const Color(0xFF1B5E20),
      SemaforoNivel.amarillo => const Color(0xFF8A4B00),
      SemaforoNivel.rojo => const Color(0xFF842029),
    };

Color fondoSemaforo(SemaforoNivel nivel) => switch (nivel) {
      SemaforoNivel.verde => const Color(0xFFD9F2D9),
      SemaforoNivel.amarillo => const Color(0xFFFFE0B2),
      SemaforoNivel.rojo => const Color(0xFFF8D7DA),
    };

/// Selector de periodo (mes actual / mes anterior / año actual) — igual en
/// los 3 dashboards.
class PeriodoSelector extends StatelessWidget {
  const PeriodoSelector({super.key, required this.periodo, required this.onChanged});

  final PeriodoDashboard periodo;
  final ValueChanged<PeriodoDashboard> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<PeriodoDashboard>(
        segments: [for (final p in PeriodoDashboard.values) ButtonSegment(value: p, label: Text(p.etiqueta))],
        selected: {periodo},
        onSelectionChanged: (seleccion) => onChanged(seleccion.first),
      );
}

/// Tarjeta de un KPI con su flecha ▲/▼ contra el periodo anterior —
/// `porcentajeCambio == null` (periodo anterior en cero) se muestra como
/// "sin datos del periodo anterior" en vez de una flecha sin sentido.
class KpiCard extends StatelessWidget {
  const KpiCard({
    super.key,
    required this.titulo,
    required this.kpi,
    this.esPorcentaje = false,
    this.esEntero = false,
    this.invertirColorCambio = false,
  });

  final String titulo;
  final KpiComparativoDto kpi;

  /// El valor se muestra como "NN.N%" en vez de moneda (p. ej. tasa de conversión).
  final bool esPorcentaje;

  /// El valor se muestra como entero sin decimales (p. ej. conteo de guías).
  final bool esEntero;

  /// Para un KPI donde "menos" es mejor — hoy ninguno de los definidos lo
  /// necesita, pero deja listo el gancho para uno futuro (p. ej. "guías en
  /// excepción") sin tener que tocar el widget otra vez.
  final bool invertirColorCambio;

  String _formatearValor(double valor) {
    if (esPorcentaje) return '${valor.toStringAsFixed(1)}%';
    if (esEntero) return valor.toStringAsFixed(0);
    return formatoMonedaDashboard.format(valor);
  }

  @override
  Widget build(BuildContext context) {
    final cambio = kpi.porcentajeCambio;
    final Widget filaCambio;
    if (cambio == null) {
      filaCambio = Text(
        'Sin datos del periodo anterior',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.outline),
      );
    } else {
      final esPositivo = cambio >= 0;
      final mejora = invertirColorCambio ? !esPositivo : esPositivo;
      final color = mejora ? const Color(0xFF1B5E20) : const Color(0xFF842029);
      filaCambio = Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(esPositivo ? Icons.arrow_upward : Icons.arrow_downward, size: 16, color: color),
          const SizedBox(width: 2),
          Text(
            '${cambio.abs().toStringAsFixed(1)}% vs. periodo anterior',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(color: color),
          ),
        ],
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: Theme.of(context).colorScheme.outline)),
            const SizedBox(height: 6),
            Text(
              _formatearValor(kpi.valorActual),
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 4),
            filaCambio,
          ],
        ),
      ),
    );
  }
}

/// Un chip con punto de color + texto — usado para el semáforo de un
/// cliente en riesgo o cualquier otro indicador puntual.
class SemaforoChip extends StatelessWidget {
  const SemaforoChip({super.key, required this.nivel, required this.texto});

  final SemaforoNivel nivel;
  final String texto;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: fondoSemaforo(nivel), borderRadius: BorderRadius.circular(20)),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.circle, size: 8, color: colorSemaforo(nivel)),
            const SizedBox(width: 6),
            Text(texto, style: TextStyle(color: colorSemaforo(nivel), fontWeight: FontWeight.w600, fontSize: 12)),
          ],
        ),
      );
}

/// Lista de alertas del periodo — si viene vacía, muestra un aviso positivo
/// en vez de una tarjeta vacía sin explicación.
class AlertasCard extends StatelessWidget {
  const AlertasCard({super.key, required this.alertas});

  final List<AlertaDto> alertas;

  @override
  Widget build(BuildContext context) {
    if (alertas.isEmpty) {
      return const Card(
        color: Color(0xFFD9F2D9),
        child: Padding(
          padding: EdgeInsets.all(16),
          child: Row(
            children: [
              Icon(Icons.check_circle_outline, color: Color(0xFF1B5E20)),
              SizedBox(width: 12),
              Expanded(
                child: Text('Sin alertas — todo en orden.', style: TextStyle(color: Color(0xFF1B5E20), fontWeight: FontWeight.w600)),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Alertas', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            for (final alerta in alertas)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Icon(Icons.circle, size: 10, color: colorSemaforo(alerta.nivel)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(child: Text(alerta.mensaje)),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Gráfica de línea para una serie temporal (ingresos por día, gasto
/// mensual de los últimos 6 meses) — sin ejes ni tooltip personalizados
/// (se deja el comportamiento por default de fl_chart) para mantenerla
/// simple y confiable.
class SerieLineChartCard extends StatelessWidget {
  const SerieLineChartCard({super.key, required this.titulo, required this.puntos});

  final String titulo;
  final List<PuntoSerieDto> puntos;

  @override
  Widget build(BuildContext context) {
    final hayDatos = puntos.isNotEmpty && puntos.any((p) => p.valor != 0);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            if (!hayDatos)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text('Sin movimientos en este periodo.', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                ),
              )
            else
              SizedBox(
                height: 160,
                child: LineChart(
                  LineChartData(
                    gridData: const FlGridData(show: false),
                    titlesData: const FlTitlesData(show: false),
                    borderData: FlBorderData(show: false),
                    minY: 0,
                    maxY: _maxY(),
                    lineBarsData: [
                      LineChartBarData(
                        spots: [for (var i = 0; i < puntos.length; i++) FlSpot(i.toDouble(), puntos[i].valor)],
                        isCurved: true,
                        color: AppTheme.colorIcono,
                        barWidth: 3,
                        dotData: const FlDotData(show: false),
                        belowBarData: BarAreaData(show: true, color: AppTheme.colorIcono.withValues(alpha: 0.15)),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  double _maxY() {
    final maximo = puntos.map((p) => p.valor).fold<double>(0, (a, b) => b > a ? b : a);
    return maximo <= 0 ? 1 : maximo * 1.15;
  }
}

/// Dona con leyenda para una distribución (guías por estado / por
/// proveedor) — la leyenda muestra etiqueta y conteo, más útil aquí que los
/// títulos dentro de cada sección (que no caben bien en secciones pequeñas).
class DistribucionDonutCard extends StatelessWidget {
  const DistribucionDonutCard({super.key, required this.titulo, required this.datos});

  final String titulo;
  final List<DistribucionDto> datos;

  static const _paleta = [
    AppTheme.colorPrimario,
    AppTheme.colorAcento,
    AppTheme.colorIcono,
    AppTheme.colorNeutro,
    Color(0xFF842029),
    Color(0xFF8A4B00),
  ];

  Color _colorPara(int indice) => _paleta[indice % _paleta.length];

  @override
  Widget build(BuildContext context) {
    final total = datos.fold<int>(0, (acc, d) => acc + d.cantidad);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(titulo, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 16),
            if (datos.isEmpty || total == 0)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Center(
                  child: Text('Sin datos en este periodo.', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                ),
              )
            else
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  SizedBox(
                    height: 130,
                    width: 130,
                    child: PieChart(
                      PieChartData(
                        sections: [
                          for (var i = 0; i < datos.length; i++)
                            PieChartSectionData(
                              value: datos[i].cantidad.toDouble(),
                              color: _colorPara(i),
                              title: '',
                              radius: 26,
                            ),
                        ],
                        centerSpaceRadius: 34,
                        sectionsSpace: 2,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (var i = 0; i < datos.length; i++)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 3),
                            child: Row(
                              children: [
                                Container(width: 10, height: 10, decoration: BoxDecoration(color: _colorPara(i), shape: BoxShape.circle)),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${datos[i].etiqueta} (${datos[i].cantidad})',
                                    style: Theme.of(context).textTheme.bodySmall,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

/// Ranking (top vendedores del Administrador, o Agentes de un equipo).
class RankingCard extends StatelessWidget {
  const RankingCard({super.key, required this.titulo, required this.items, this.subtituloVacio = 'Sin datos en este periodo.'});

  final String titulo;
  final List<RankingItemDto> items;
  final String subtituloVacio;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (items.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(subtituloVacio, style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                )
              else
                for (var i = 0; i < items.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 12,
                          backgroundColor: AppTheme.colorPrimario.withValues(alpha: 0.1),
                          child: Text('${i + 1}', style: const TextStyle(fontSize: 12, color: AppTheme.colorPrimario, fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(child: Text(items[i].nombre, overflow: TextOverflow.ellipsis)),
                        Text('${items[i].cantidadGuias} guías', style: Theme.of(context).textTheme.bodySmall),
                        const SizedBox(width: 10),
                        Text(formatoMonedaDashboard.format(items[i].monto), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      );
}

/// Clientes cerca o por encima de su límite de crédito, con barra de
/// progreso + semáforo — ya vienen filtrados por el backend (solo
/// Amarillo/Rojo, ver ClienteRiesgoHelper).
class ClientesRiesgoCard extends StatelessWidget {
  const ClientesRiesgoCard({super.key, required this.clientes});

  final List<ClienteRiesgoDto> clientes;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Clientes cerca de su límite de crédito', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (clientes.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('Ningún cliente por encima del 70% de su límite.', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                )
              else
                for (final cliente in clientes)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(cliente.razonSocial, overflow: TextOverflow.ellipsis),
                              const SizedBox(height: 4),
                              ClipRRect(
                                borderRadius: BorderRadius.circular(4),
                                child: LinearProgressIndicator(
                                  value: (cliente.porcentajeUtilizado / 100).clamp(0.0, 1.0).toDouble(),
                                  minHeight: 6,
                                  backgroundColor: const Color(0xFFE2E3E5),
                                  color: colorSemaforo(cliente.nivel),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        SemaforoChip(nivel: cliente.nivel, texto: '${cliente.porcentajeUtilizado.toStringAsFixed(0)}%'),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      );
}

/// Últimas guías generadas — usado en "Mi dashboard" (Agente/Mostrador).
class UltimasGuiasCard extends StatelessWidget {
  const UltimasGuiasCard({super.key, required this.guias});

  final List<UltimaGuiaDto> guias;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Últimas guías', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (guias.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('Sin guías en este periodo.', style: TextStyle(color: Theme.of(context).colorScheme.outline)),
                )
              else
                for (final guia in guias)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(guia.numeroGuia ?? '(sin número aún)', style: const TextStyle(fontWeight: FontWeight.w600)),
                              Text('${guia.origen} → ${guia.destino}', style: Theme.of(context).textTheme.bodySmall),
                            ],
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(color: EstadoColores.fondoPara(guia.estado), borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            guia.estado,
                            style: TextStyle(color: EstadoColores.textoPara(guia.estado), fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(formatoMonedaDashboard.format(guia.precioVenta), style: const TextStyle(fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
            ],
          ),
        ),
      );
}

// ═══════════════════════════════════════════════════════════════════════
//  SLA Card (2026-10-03)
// ═══════════════════════════════════════════════════════════════════════

/// Tarjeta resumen del SLA de Soporte — se inserta en los 3 dashboards.
/// Muestra el % de incidencias + semáforo + barra de progreso contra el
/// estándar configurado. Al hacer tap navega a la pantalla completa /sla.
///
/// Diseño: reutiliza `colorSemaforo`/`fondoSemaforo` del resto del archivo
/// para que quede visualmente consistente con los demás semáforos.
class SlaCard extends StatelessWidget {
  const SlaCard({
    super.key,
    required this.porcentajeIncidencias,
    required this.estandar,
    required this.estatus,
    this.onTap,
  });

  final double porcentajeIncidencias;
  final double estandar;
  final SemaforoNivel estatus;
  final VoidCallback? onTap;

  String get _etiquetaSemaforo => switch (estatus) {
        SemaforoNivel.verde => 'OK',
        SemaforoNivel.amarillo => 'Atención',
        SemaforoNivel.rojo => 'Alerta',
      };

  @override
  Widget build(BuildContext context) {
    final color = colorSemaforo(estatus);
    // Normaliza la barra contra el estándar * 1.5 para que se vea el "exceso"
    // cuando se pasa del estándar (sin llegar a desbordar visualmente).
    final porcentajeBarra = estandar <= 0
        ? 0.0
        : (porcentajeIncidencias / (estandar * 1.5)).clamp(0.0, 1.0).toDouble();

    return Card(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.support_agent_outlined, color: color, size: 22),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'SLA de Soporte',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
                    ),
                  ),
                  if (onTap != null)
                    Row(
                      children: [
                        Text('Ver detalle', style: Theme.of(context).textTheme.bodySmall),
                        const Icon(Icons.chevron_right, size: 18),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${porcentajeIncidencias.toStringAsFixed(2)}%',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          color: color,
                          fontWeight: FontWeight.bold,
                        ),
                  ),
                  const SizedBox(width: 12),
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      'incidencias · estándar ${estandar.toStringAsFixed(2)}%',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ),
                  const Spacer(),
                  SemaforoChip(nivel: estatus, texto: _etiquetaSemaforo),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: porcentajeBarra,
                  minHeight: 8,
                  color: color,
                  backgroundColor: color.withValues(alpha: 0.15),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

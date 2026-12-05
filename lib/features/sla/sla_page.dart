import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/dashboard.dart';
import '../../models/sla_dashboard.dart';
import '../../models/usuario.dart';
import '../../services/sla_service.dart';
import '../dashboard/widgets/dashboard_widgets.dart';

/// Pantalla completa de SLA de Soporte (2026-10-03).
///
/// Muestra:
///  - Métrica principal: % de incidencias vs. estándar + semáforo.
///  - Contadores: total guías, con ticket, tickets abiertos, críticos.
///  - SLA de tiempo: tiempo prom. primera respuesta y resolución.
///  - Gráfica de tendencia diaria.
///  - Desgloses por vendedor y por paquetería (con semáforo individual).
///  - Botón "Configurar" (solo Admin) con dialog para editar el estándar.
///
/// Scope piramidal: Admin/Administrativo/Soporte ven todo (sin toggle);
/// Vendedor/Agente/Mostrador ven su scope con toggle.
class SlaPage extends ConsumerStatefulWidget {
  const SlaPage({super.key});

  @override
  ConsumerState<SlaPage> createState() => _SlaPageState();
}

class _SlaPageState extends ConsumerState<SlaPage> {
  PeriodoDashboard _periodo = PeriodoDashboard.mesActual;
  bool _soloMios = false;
  bool _cargando = true;
  String? _mensajeError;
  SlaDashboardDto? _dashboard;

  /// Si el usuario es Admin, ve todo y puede configurar. Si no, ve su scope
  /// piramidal con toggle.
  bool get _esAdministrador =>
      ref.read(authControllerProvider).valueOrNull?.esAdministrador ?? false;

  /// Vendedor/Agente/Mostrador — tienen toggle "Solo míos / Todo mi equipo".
  bool get _puedeVerEquipo {
    final sesion = ref.read(authControllerProvider).valueOrNull;
    if (sesion == null) return false;
    return sesion.rol == RolUsuario.vendedor ||
        sesion.rol == RolUsuario.agente ||
        sesion.rol == RolUsuario.mostrador;
  }

  @override
  void initState() {
    super.initState();
    // Por default en "Todo mi equipo" — coherente con el resto de la app.
    _soloMios = false;
    _cargar();
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      final dashboard = await ref.read(slaServiceProvider).dashboard(
            periodo: _periodo,
            soloMios: _soloMios,
          );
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

  void _cambiarScope(bool soloMios) {
    setState(() => _soloMios = soloMios);
    _cargar();
  }

  /// Dialog de configuración del SLA (solo Admin).
  Future<void> _abrirConfiguracion() async {
    final dashboard = _dashboard;
    if (dashboard == null) return;

    final maxIncidenciasCtrl = TextEditingController(
      text: dashboard.estandar.toStringAsFixed(2),
    );
    final umbralAmarilloCtrl = TextEditingController(
      text: dashboard.umbralAmarillo.toStringAsFixed(2),
    );
    final maxHorasPrimeraCtrl = TextEditingController(
      text: dashboard.maxHorasPrimeraRespuesta.toString(),
    );
    final maxHorasResolucionCtrl = TextEditingController(
      text: dashboard.maxHorasResolucion.toString(),
    );

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Configurar SLA'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: maxIncidenciasCtrl,
                decoration: const InputDecoration(
                  labelText: '% máximo de incidencias (estándar)',
                  suffixText: '%',
                  helperText: 'Ejemplo: 5.0 para empresa chica, 2.0 para grande',
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: umbralAmarilloCtrl,
                decoration: const InputDecoration(
                  labelText: 'Umbral amarillo (fracción del estándar)',
                  helperText: 'Ejemplo: 0.80 → amarillo al 80% del estándar',
                ),
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: maxHorasPrimeraCtrl,
                decoration: const InputDecoration(
                  labelText: 'Horas máx. primera respuesta',
                  suffixText: 'h',
                ),
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 12),
              TextField(
                controller: maxHorasResolucionCtrl,
                decoration: const InputDecoration(
                  labelText: 'Horas máx. resolución',
                  suffixText: 'h',
                ),
                keyboardType: TextInputType.number,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Guardar'),
          ),
        ],
      ),
    );

    if (confirmado != true) return;

    try {
      await ref.read(slaServiceProvider).actualizarConfiguracion(
            maxPorcentajeIncidencias: double.parse(maxIncidenciasCtrl.text.trim()),
            umbralAmarillo: double.parse(umbralAmarilloCtrl.text.trim()),
            maxHorasPrimeraRespuesta: int.parse(maxHorasPrimeraCtrl.text.trim()),
            maxHorasResolucion: int.parse(maxHorasResolucionCtrl.text.trim()),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Configuración del SLA actualizada.')),
        );
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      }
    } on FormatException {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Verifica que los valores sean números válidos.')),
        );
      }
    }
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
            const SizedBox(height: 12),
            // Toggle "Solo míos / Todo mi equipo" — solo para roles piramidales.
            if (_puedeVerEquipo)
              Card(
                margin: EdgeInsets.zero,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  child: Row(
                    children: [
                      const Icon(Icons.filter_alt_outlined, size: 20),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('Ver SLA de:', style: TextStyle(fontWeight: FontWeight.w600)),
                      ),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment<bool>(
                            value: true,
                            label: Text('Solo míos'),
                            icon: Icon(Icons.person_outline, size: 18),
                          ),
                          ButtonSegment<bool>(
                            value: false,
                            label: Text('Todo mi equipo'),
                            icon: Icon(Icons.groups_outlined, size: 18),
                          ),
                        ],
                        selected: {_soloMios},
                        onSelectionChanged: (seleccion) => _cambiarScope(seleccion.first),
                      ),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 16),
            if (_cargando && dashboard == null)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (dashboard != null) ...[
              // ─── Métrica principal ──────────────────────────────
              SlaCard(
                porcentajeIncidencias: dashboard.porcentajeIncidencias,
                estandar: dashboard.estandar,
                estatus: dashboard.estatus,
              ),
              const SizedBox(height: 16),

              // ─── Contadores ─────────────────────────────────────
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _ContadorCard(
                    titulo: 'Total de guías',
                    valor: '${dashboard.totalGuias}',
                    icono: Icons.local_shipping_outlined,
                    color: Colors.blue,
                  ),
                  _ContadorCard(
                    titulo: 'Guías con ticket',
                    valor: '${dashboard.guiasConTicket}',
                    icono: Icons.receipt_long_outlined,
                    color: Colors.orange,
                  ),
                  _ContadorCard(
                    titulo: 'Tickets abiertos',
                    valor: '${dashboard.ticketsAbiertos}',
                    icono: Icons.pending_outlined,
                    color: Colors.amber,
                  ),
                  _ContadorCard(
                    titulo: 'Tickets críticos',
                    valor: '${dashboard.ticketsCriticosAbiertos}',
                    icono: Icons.priority_high_outlined,
                    color: dashboard.ticketsCriticosAbiertos > 0 ? Colors.red : Colors.grey,
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ─── SLA de tiempo ──────────────────────────────────
              _SlaTiempoCard(
                tiempoPromPrimeraRespuesta: dashboard.tiempoPromPrimeraRespuestaHoras,
                tiempoPromResolucion: dashboard.tiempoPromResolucionHoras,
                porcentajeDentroSla: dashboard.porcentajeDentroSla,
                maxHorasPrimeraRespuesta: dashboard.maxHorasPrimeraRespuesta,
                maxHorasResolucion: dashboard.maxHorasResolucion,
              ),
              const SizedBox(height: 16),

              // ─── Tendencia diaria ───────────────────────────────
              SerieLineChartCard(
                titulo: 'Tendencia diaria (% incidencias)',
                puntos: dashboard.tendenciaDiaria,
              ),
              const SizedBox(height: 16),

              // ─── Desglose por vendedor ──────────────────────────
              if (dashboard.desglosePorVendedor.isNotEmpty) ...[
                _DesgloseCard(
                  titulo: 'Desglose por vendedor',
                  items: dashboard.desglosePorVendedor,
                ),
                const SizedBox(height: 16),
              ],

              // ─── Desglose por paquetería ────────────────────────
              if (dashboard.desglosePorPaqueteria.isNotEmpty) ...[
                _DesgloseCard(
                  titulo: 'Desglose por paquetería',
                  items: dashboard.desglosePorPaqueteria,
                ),
                const SizedBox(height: 16),
              ],

              // ─── Botón configurar (solo Admin) ──────────────────
              if (_esAdministrador)
                OutlinedButton.icon(
                  onPressed: _abrirConfiguracion,
                  icon: const Icon(Icons.settings_outlined, size: 18),
                  label: const Text('Configurar SLA'),
                ),
              const SizedBox(height: 24),
            ],
          ],
        ),
      ),
    );
  }
}

// ─── Widgets privados de la pantalla ─────────────────────────────────

class _ContadorCard extends StatelessWidget {
  const _ContadorCard({
    required this.titulo,
    required this.valor,
    required this.icono,
    required this.color,
  });

  final String titulo;
  final String valor;
  final IconData icono;
  final Color color;

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 180,
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icono, size: 20, color: color),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        titulo,
                        style: Theme.of(context).textTheme.bodySmall,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  valor,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: color,
                      ),
                ),
              ],
            ),
          ),
        ),
      );
}

class _SlaTiempoCard extends StatelessWidget {
  const _SlaTiempoCard({
    required this.tiempoPromPrimeraRespuesta,
    required this.tiempoPromResolucion,
    required this.porcentajeDentroSla,
    required this.maxHorasPrimeraRespuesta,
    required this.maxHorasResolucion,
  });

  final double? tiempoPromPrimeraRespuesta;
  final double? tiempoPromResolucion;
  final double porcentajeDentroSla;
  final int maxHorasPrimeraRespuesta;
  final int maxHorasResolucion;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'SLA de tiempo',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              _fila(
                context,
                'Primera respuesta (prom.)',
                tiempoPromPrimeraRespuesta == null
                    ? '—'
                    : '${tiempoPromPrimeraRespuesta!.toStringAsFixed(1)} h',
                'Máx. $maxHorasPrimeraRespuesta h',
                tiempoPromPrimeraRespuesta != null &&
                    tiempoPromPrimeraRespuesta! <= maxHorasPrimeraRespuesta,
              ),
              const SizedBox(height: 8),
              _fila(
                context,
                'Resolución (prom.)',
                tiempoPromResolucion == null
                    ? '—'
                    : '${tiempoPromResolucion!.toStringAsFixed(1)} h',
                'Máx. $maxHorasResolucion h',
                tiempoPromResolucion != null &&
                    tiempoPromResolucion! <= maxHorasResolucion,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text(
                    'Tickets dentro del SLA: ',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  Text(
                    '${porcentajeDentroSla.toStringAsFixed(1)}%',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      color: porcentajeDentroSla >= 90 ? Colors.green : Colors.orange,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      );

  Widget _fila(
    BuildContext context,
    String etiqueta,
    String valor,
    String maximo,
    bool dentro,
  ) =>
      Row(
        children: [
          Expanded(
            child: Text(etiqueta, style: Theme.of(context).textTheme.bodyMedium),
          ),
          Text(valor, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(width: 8),
          Icon(
            dentro ? Icons.check_circle_outline : Icons.warning_amber_outlined,
            size: 18,
            color: dentro ? Colors.green : Colors.orange,
          ),
          const SizedBox(width: 4),
          Text(maximo, style: Theme.of(context).textTheme.bodySmall),
        ],
      );
}

class _DesgloseCard extends StatelessWidget {
  const _DesgloseCard({required this.titulo, required this.items});

  final String titulo;
  final List<SlaDesgloseDto> items;

  @override
  Widget build(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(titulo, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              for (final item in items)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(item.nombre, overflow: TextOverflow.ellipsis),
                      ),
                      Text(
                        '${item.guiasConTicket}/${item.totalGuias}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      const SizedBox(width: 10),
                      Text(
                        '${item.porcentajeIncidencias.toStringAsFixed(2)}%',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(width: 10),
                      SemaforoChip(
                        nivel: item.estatus,
                        texto: switch (item.estatus) {
                          SemaforoNivel.verde => 'OK',
                          SemaforoNivel.amarillo => 'Atención',
                          SemaforoNivel.rojo => 'Alerta',
                        },
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );
}

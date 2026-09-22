import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/gestion_cobranza.dart';
import '../../services/cobranza_service.dart';
import 'registrar_gestion_dialog.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Módulo delegable "Cobranza" (CobranzaController): dashboard de cartera
/// vencida ("Saldos vencidos", lo que dispara la mayoría de las gestiones)
/// y la bitácora completa de gestiones ya registradas.
class CobranzaPage extends ConsumerStatefulWidget {
  const CobranzaPage({super.key});

  @override
  ConsumerState<CobranzaPage> createState() => _CobranzaPageState();
}

class _CobranzaPageState extends ConsumerState<CobranzaPage> with SingleTickerProviderStateMixin {
  late final TabController _tabController = TabController(length: 2, vsync: this);

  bool _cargandoSaldos = true;
  String? _errorSaldos;
  List<SaldoVencidoClienteDto> _saldosVencidos = [];

  bool _cargandoBitacora = true;
  String? _errorBitacora;
  List<GestionCobranzaDto> _gestiones = [];

  /// Nombre resuelto de cada cliente visto hasta ahora — se alimenta de
  /// "Saldos vencidos" (el único endpoint que trae razón social junto con
  /// el id, ver SaldoVencidoClienteDto) para poder mostrar un nombre en la
  /// bitácora en vez de solo el id (GestionCobranzaDto no trae razón
  /// social). Un cliente que ya se puso al corriente y salió de saldos
  /// vencidos, o cuya gestión es de antes de esta sesión, se muestra con
  /// su id corto como respaldo.
  final Map<String, String> _nombresClientes = {};

  @override
  void initState() {
    super.initState();
    _cargarSaldos();
    _cargarBitacora();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _cargarSaldos() async {
    setState(() {
      _cargandoSaldos = true;
      _errorSaldos = null;
    });
    try {
      final saldos = await ref.read(cobranzaServiceProvider).listarSaldosVencidos();
      for (final s in saldos) {
        _nombresClientes[s.clienteFinalId] = s.razonSocial;
      }
      if (mounted) setState(() => _saldosVencidos = saldos);
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorSaldos = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoSaldos = false);
    }
  }

  Future<void> _cargarBitacora() async {
    setState(() {
      _cargandoBitacora = true;
      _errorBitacora = null;
    });
    try {
      final gestiones = await ref.read(cobranzaServiceProvider).listarGestiones();
      gestiones.sort((a, b) => b.fechaGestion.compareTo(a.fechaGestion));
      if (mounted) setState(() => _gestiones = gestiones);
    } on ApiException catch (e) {
      if (mounted) setState(() => _errorBitacora = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoBitacora = false);
    }
  }

  Future<void> _registrarGestion({String? clienteId, String? razonSocial}) async {
    final nueva = await showDialog<GestionCobranzaDto>(
      context: context,
      builder: (_) => RegistrarGestionDialog(clienteInicialId: clienteId, razonSocialInicial: razonSocial),
    );
    if (nueva == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Gestión registrada.')));
    }
    _cargarSaldos();
    _cargarBitacora();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(48),
        child: Material(
          color: Theme.of(context).scaffoldBackgroundColor,
          child: TabBar(
            controller: _tabController,
            labelColor: Theme.of(context).colorScheme.primary,
            tabs: const [
              Tab(text: 'Saldos vencidos'),
              Tab(text: 'Bitácora'),
            ],
          ),
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [_pestanaSaldosVencidos(context), _pestanaBitacora(context)],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _registrarGestion(),
        icon: const Icon(Icons.add),
        label: const Text('Registrar gestión'),
      ),
    );
  }

  Widget _pestanaSaldosVencidos(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _cargarSaldos,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_errorSaldos != null) ErrorBanner(mensaje: _errorSaldos!),
          Text(
            'Clientes de crédito con algún cargo vencido — toca uno para registrar la gestión de cobro.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          if (_cargandoSaldos)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_saldosVencidos.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('Ningún cliente tiene saldo vencido en este momento.')),
            )
          else
            for (final saldo in _saldosVencidos) _tarjetaSaldoVencido(context, saldo),
        ],
      ),
    );
  }

  Widget _tarjetaSaldoVencido(BuildContext context, SaldoVencidoClienteDto saldo) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Theme.of(context).colorScheme.error.withValues(alpha: 0.15),
          child: Icon(Icons.warning_amber_outlined, color: Theme.of(context).colorScheme.error),
        ),
        title: Text(saldo.razonSocial),
        subtitle: Text(
          'Vencido: ${_formatoMoneda.format(saldo.montoVencido)} · Saldo total: ${_formatoMoneda.format(saldo.saldoActual)}\n'
          'Vence desde: ${_formatoFecha.format(saldo.fechaVencimientoMasAntigua)}',
        ),
        isThreeLine: true,
        trailing: IconButton(
          icon: const Icon(Icons.add_comment_outlined),
          tooltip: 'Registrar gestión',
          onPressed: () => _registrarGestion(clienteId: saldo.clienteFinalId, razonSocial: saldo.razonSocial),
        ),
        onTap: () => _registrarGestion(clienteId: saldo.clienteFinalId, razonSocial: saldo.razonSocial),
      ),
    );
  }

  Widget _pestanaBitacora(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _cargarBitacora,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
        children: [
          if (_errorBitacora != null) ErrorBanner(mensaje: _errorBitacora!),
          if (_cargandoBitacora)
            const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
          else if (_gestiones.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 32),
              child: Center(child: Text('Todavía no hay gestiones de cobro registradas.')),
            )
          else
            for (final gestion in _gestiones) _tarjetaGestion(context, gestion),
        ],
      ),
    );
  }

  Widget _tarjetaGestion(BuildContext context, GestionCobranzaDto gestion) {
    final nombre = _nombresClientes[gestion.clienteFinalId] ?? '#${gestion.clienteFinalId.substring(0, 8)}';
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.support_agent_outlined)),
        title: Text(nombre),
        subtitle: Text(
          '${gestion.tipoContacto.etiqueta} · ${_formatoFecha.format(gestion.fechaGestion)}'
          '${gestion.fechaPromesaPago != null ? ' · Promesa: ${_formatoFecha.format(gestion.fechaPromesaPago!)}' : ''}'
          '${gestion.comentario != null ? '\n${gestion.comentario}' : ''}',
        ),
        isThreeLine: gestion.comentario != null || gestion.fechaPromesaPago != null,
        trailing: Chip(
          label: Text(gestion.resultado.etiqueta),
          visualDensity: VisualDensity.compact,
          backgroundColor: (gestion.resultado == ResultadoGestionCobranza.pagado
                  ? Colors.green
                  : (gestion.resultado == ResultadoGestionCobranza.disputa ? Theme.of(context).colorScheme.error : Colors.orange))
              .withValues(alpha: 0.15),
        ),
      ),
    );
  }
}

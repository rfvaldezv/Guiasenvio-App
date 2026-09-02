import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/ingreso_externo.dart';
import '../../services/ingresos_service.dart';
import 'registrar_ingreso_dialog.dart';

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y', 'es_MX');

/// Módulo delegable "Ingresos" (IngresosController) — registro de dinero
/// que llega por un medio distinto a la pasarela de la app. Muestra la
/// bitácora completa (más reciente primero); "Registrar ingreso" abre el
/// buscador de cliente + formulario.
class IngresosPage extends ConsumerStatefulWidget {
  const IngresosPage({super.key});

  @override
  ConsumerState<IngresosPage> createState() => _IngresosPageState();
}

class _IngresosPageState extends ConsumerState<IngresosPage> {
  bool _cargando = true;
  String? _mensajeError;
  List<IngresoExternoDto> _ingresos = [];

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
      final ingresos = await ref.read(ingresosServiceProvider).listar();
      // Más reciente primero — el backend no garantiza el orden.
      ingresos.sort((a, b) => b.fechaIngreso.compareTo(a.fechaIngreso));
      if (mounted) setState(() => _ingresos = ingresos);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _abrirRegistrar() async {
    final nuevo = await showDialog<IngresoExternoDto>(
      context: context,
      builder: (_) => const RegistrarIngresoDialog(),
    );
    if (nuevo == null) return;
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Ingreso de ${_formatoMoneda.format(nuevo.monto)} registrado.')),
      );
    }
    _cargar();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _cargar,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
          children: [
            if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
            Text(
              'Registra dinero que llegó por transferencia, depósito, cheque o efectivo — '
              'se abona directo a la cuenta corriente o al saldo prepago del cliente elegido.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            if (_cargando)
              const Center(child: Padding(padding: EdgeInsets.all(32), child: CircularProgressIndicator()))
            else if (_ingresos.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 32),
                child: Center(child: Text('Todavía no hay ingresos registrados.')),
              )
            else
              for (final ingreso in _ingresos) _tarjetaIngreso(context, ingreso),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _abrirRegistrar,
        icon: const Icon(Icons.add),
        label: const Text('Registrar ingreso'),
      ),
    );
  }

  Widget _tarjetaIngreso(BuildContext context, IngresoExternoDto ingreso) {
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: const CircleAvatar(child: Icon(Icons.payments_outlined)),
        title: Text(_formatoMoneda.format(ingreso.monto)),
        subtitle: Text(
          '${ingreso.medioPago.etiqueta} · ${_formatoFecha.format(ingreso.fechaIngreso)}'
          '${ingreso.referencia != null ? ' · Ref. ${ingreso.referencia}' : ''}'
          '${ingreso.comentario != null ? '\n${ingreso.comentario}' : ''}',
        ),
        isThreeLine: ingreso.comentario != null,
        trailing: Text(
          // Solo se conoce el id del cliente desde aquí (ver
          // IngresoExternoDto) — mostrar el nombre completo requeriría
          // resolverlo con ClientesService.obtenerPorId por cada renglón.
          // Se deja el id corto como referencia de auditoría.
          '#${ingreso.clienteFinalId.substring(0, 8)}',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ),
    );
  }
}

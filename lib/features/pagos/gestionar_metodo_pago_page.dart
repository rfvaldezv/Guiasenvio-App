import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../services/clientes_service.dart';
import 'tarjeta_openpay_webview.dart';

final _formatoFecha = DateFormat('d MMM y, HH:mm', 'es_MX');

/// Pantalla para agregar, cambiar o quitar la tarjeta guardada de un
/// cliente con esquema PagoInmediato (Openpay). Requisitos confirmados con
/// el cliente (ver README):
///   - se cobra siempre con la tarjeta guardada, pero para GUARDARLA hay
///     que pedir autorización explícita;
///   - sin importar si ya tiene tarjeta o no, siempre debe quedar la
///     posibilidad de cambiarla o integrar una nueva.
/// Hace `Navigator.pop` con el [ClienteFinalDto] actualizado si hubo algún
/// cambio, o con `null` si se sale sin tocar nada.
class GestionarMetodoPagoPage extends ConsumerStatefulWidget {
  const GestionarMetodoPagoPage({super.key, required this.cliente});

  final ClienteFinalDto cliente;

  @override
  ConsumerState<GestionarMetodoPagoPage> createState() => _GestionarMetodoPagoPageState();
}

class _GestionarMetodoPagoPageState extends ConsumerState<GestionarMetodoPagoPage> {
  late ClienteFinalDto _cliente;
  bool _procesando = false;
  String? _mensajeError;
  bool _huboCambios = false;

  @override
  void initState() {
    super.initState();
    _cliente = widget.cliente;
  }

  Future<void> _agregarOCambiarTarjeta() async {
    final resultado = await TarjetaOpenpayWebView.abrir(context);
    if (resultado == null || !mounted) return;

    final descripcionTarjeta = [
      if (resultado.marca != null) resultado.marca,
      if (resultado.ultimosDigitos != null) 'terminación ${resultado.ultimosDigitos}',
    ].join(' — ');

    final autorizado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Autorización requerida'),
        content: Text(
          'El cliente autoriza guardar la tarjeta${descripcionTarjeta.isEmpty ? '' : ' ($descripcionTarjeta)'} '
          'para que se use en los cobros de sus guías por pago inmediato?',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Autorizo, guardar')),
        ],
      ),
    );
    if (autorizado != true || !mounted) return;

    setState(() {
      _procesando = true;
      _mensajeError = null;
    });
    try {
      final actualizado = await ref.read(clientesServiceProvider).registrarMetodoPago(
            _cliente.id,
            tokenTarjeta: resultado.tokenTarjeta,
            deviceSessionId: resultado.deviceSessionId,
            autorizado: true,
          );
      if (mounted) {
        setState(() {
          _cliente = actualizado;
          _huboCambios = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tarjeta guardada.')));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  Future<void> _quitarTarjeta() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Quitar tarjeta'),
        content: const Text(
          '¿Quitar la tarjeta guardada de este cliente? Mientras no tenga otra, no va a poder generar guías '
          'con esquema de pago inmediato.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancelar')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Quitar')),
        ],
      ),
    );
    if (confirmar != true) return;

    setState(() {
      _procesando = true;
      _mensajeError = null;
    });
    try {
      await ref.read(clientesServiceProvider).eliminarMetodoPago(_cliente.id);
      if (mounted) {
        setState(() {
          _cliente = ClienteFinalDto(
            id: _cliente.id,
            razonSocial: _cliente.razonSocial,
            rfc: _cliente.rfc,
            email: _cliente.email,
            telefono: _cliente.telefono,
            tipoPago: _cliente.tipoPago,
            limiteCredito: _cliente.limiteCredito,
            vendedorId: _cliente.vendedorId,
            activo: _cliente.activo,
            tieneTarjetaGuardada: false,
            tarjetaMarca: null,
            tarjetaUltimosDigitos: null,
            tarjetaAutorizadaEn: null,
          );
          _huboCambios = true;
        });
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Tarjeta eliminada.')));
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _procesando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Sin PopScope a propósito: cada acción (agregar/cambiar/quitar) ya
    // actualiza _cliente en esta misma pantalla y confirma con un
    // SnackBar, así que no hace falta interceptar el botón de regreso ni
    // regresar nada al Navigator — quien haya llegado hasta acá vuelve a
    // consultar al cliente/su cartera al regresar, igual que el resto de
    // esta app (ver PagosPage._cargarClientes tras cerrar un diálogo).
    return Scaffold(
      appBar: AppBar(title: Text('Tarjeta — ${_cliente.razonSocial}')),
      body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_mensajeError != null) ...[
              ErrorBanner(mensaje: _mensajeError!),
              const SizedBox(height: 12),
            ],
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          _cliente.tieneTarjetaGuardada ? Icons.credit_card : Icons.credit_card_off_outlined,
                          color: _cliente.tieneTarjetaGuardada ? Colors.green : Colors.grey,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _cliente.tieneTarjetaGuardada
                                ? '${_cliente.tarjetaMarca ?? 'Tarjeta'} terminación ${_cliente.tarjetaUltimosDigitos ?? '----'}'
                                : 'Sin tarjeta guardada',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                      ],
                    ),
                    if (_cliente.tieneTarjetaGuardada && _cliente.tarjetaAutorizadaEn != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Autorizada: ${_formatoFecha.format(_cliente.tarjetaAutorizadaEn!)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 20),
            // Siempre visible, tenga o no tarjeta ya guardada — ver el
            // requisito confirmado con el cliente en el encabezado de esta
            // pantalla.
            FilledButton.icon(
              onPressed: _procesando ? null : _agregarOCambiarTarjeta,
              icon: const Icon(Icons.add_card_outlined),
              label: Text(_cliente.tieneTarjetaGuardada ? 'Cambiar tarjeta' : 'Agregar tarjeta'),
            ),
            if (_cliente.tieneTarjetaGuardada) ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _procesando ? null : _quitarTarjeta,
                icon: const Icon(Icons.delete_outline),
                label: const Text('Quitar tarjeta'),
              ),
            ],
            if (_procesando) ...[
              const SizedBox(height: 20),
              const Center(child: CircularProgressIndicator()),
            ],
          ],
        ),
    );
  }
}


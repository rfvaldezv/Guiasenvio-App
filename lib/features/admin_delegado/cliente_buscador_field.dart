import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../models/cliente_final.dart';
import '../../services/clientes_service.dart';

/// Buscador de un [ClienteFinalDto] por razón social/RFC/email
/// (ClientesService.buscar) — usado por los diálogos de registro de
/// Ingresos y Cobranza, donde el usuario administrativo necesita encontrar
/// un cliente sin conocer su vendedor de antemano. Muestra los resultados
/// en una lista bajo el campo de texto; al elegir uno, llama
/// [onSeleccionado] y colapsa la lista. Si [clienteInicial] viene distinto
/// de null, arranca ya con ese cliente elegido (p. ej. al abrir "Registrar
/// gestión" desde un renglón de la lista de saldos vencidos).
class ClienteBuscadorField extends ConsumerStatefulWidget {
  const ClienteBuscadorField({
    super.key,
    required this.onSeleccionado,
    this.clienteInicial,
    this.label = 'Cliente',
  });

  final ValueChanged<ClienteFinalDto?> onSeleccionado;
  final ClienteFinalDto? clienteInicial;
  final String label;

  @override
  ConsumerState<ClienteBuscadorField> createState() => _ClienteBuscadorFieldState();
}

class _ClienteBuscadorFieldState extends ConsumerState<ClienteBuscadorField> {
  final _controller = TextEditingController();
  Timer? _debounce;
  bool _buscando = false;
  String? _mensajeError;
  List<ClienteFinalDto> _resultados = [];
  ClienteFinalDto? _elegido;

  @override
  void initState() {
    super.initState();
    _elegido = widget.clienteInicial;
    if (_elegido != null) _controller.text = _elegido!.razonSocial;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onCambio(String texto) {
    if (_elegido != null) {
      setState(() {
        _elegido = null;
        widget.onSeleccionado(null);
      });
    }

    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 350), () => _buscar(texto));
  }

  Future<void> _buscar(String texto) async {
    setState(() {
      _buscando = true;
      _mensajeError = null;
    });
    try {
      final resultados = await ref.read(clientesServiceProvider).buscar(texto: texto);
      if (mounted) setState(() => _resultados = resultados);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _buscando = false);
    }
  }

  void _elegir(ClienteFinalDto cliente) {
    setState(() {
      _elegido = cliente;
      _resultados = [];
      _controller.text = cliente.razonSocial;
    });
    widget.onSeleccionado(cliente);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          decoration: InputDecoration(
            labelText: widget.label,
            hintText: 'Busca por razón social, RFC o email',
            suffixIcon: _buscando
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(height: 16, width: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                  )
                : (_elegido != null
                    ? IconButton(
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () {
                          _controller.clear();
                          setState(() {
                            _elegido = null;
                            _resultados = [];
                          });
                          widget.onSeleccionado(null);
                        },
                      )
                    : const Icon(Icons.search)),
          ),
          onChanged: _onCambio,
          onTap: () {
            // Reabrir la búsqueda si ya había un cliente elegido y el
            // usuario toca el campo de nuevo — sin esto, tocar el campo con
            // un cliente ya elegido no muestra ninguna sugerencia.
            if (_elegido != null && _resultados.isEmpty) _buscar('');
          },
        ),
        if (_mensajeError != null)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(_mensajeError!, style: TextStyle(color: Theme.of(context).colorScheme.error, fontSize: 12)),
          ),
        if (_elegido == null && _resultados.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 4),
            constraints: const BoxConstraints(maxHeight: 220),
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(4),
            ),
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: _resultados.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final cliente = _resultados[i];
                return ListTile(
                  dense: true,
                  title: Text(cliente.razonSocial),
                  subtitle: Text('${cliente.tipoPago.etiqueta} · ${cliente.email}'),
                  onTap: () => _elegir(cliente),
                );
              },
            ),
          ),
      ],
    );
  }
}

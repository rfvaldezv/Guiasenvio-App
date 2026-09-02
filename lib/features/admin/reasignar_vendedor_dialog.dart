import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/usuario.dart';
import '../../services/usuarios_service.dart';

/// Diálogo para reasignar a qué vendedor queda ligado un Agente — el caso
/// típico es un Agente auto-registrado desde el login, que nace dependiendo
/// del vendedor mostrador reservado del sistema por default (ver
/// RegistrarUsuarioCommandHandler) y que un Administrador quiere pasar
/// después a un vendedor real en particular. A diferencia de
/// [CambiarRolDialog], aquí no hay opción de "ninguno": un Agente siempre
/// pertenece a algún vendedor (real o el mostrador reservado), nunca queda
/// independiente — reutiliza el mismo endpoint que "Vendedores" usa para
/// reasignar corporativo/agrupador (AsignarAgrupadorCommand), que ya acepta
/// tanto Vendedor como Agente como destino (ver Usuario.AsignarAgrupador).
/// Al confirmarse, hace pop con `true`; si se cancela, hace pop con null.
class ReasignarVendedorDialog extends ConsumerStatefulWidget {
  const ReasignarVendedorDialog({super.key, required this.agente, required this.vendedores});

  final UsuarioDto agente;

  /// Candidatos a vendedor — el mismo catálogo de Vendedores que alimenta el
  /// selector de corporativo del alta.
  final List<UsuarioDto> vendedores;

  @override
  ConsumerState<ReasignarVendedorDialog> createState() => _ReasignarVendedorDialogState();
}

class _ReasignarVendedorDialogState extends ConsumerState<ReasignarVendedorDialog> {
  String? _vendedorId;
  bool _guardando = false;
  String? _mensajeError;

  Future<void> _guardar() async {
    if (_vendedorId == null) {
      setState(() => _mensajeError = 'Elige un vendedor.');
      return;
    }

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      await ref.read(usuariosServiceProvider).asignarAgrupador(
            vendedorId: widget.agente.id,
            usuarioAgrupadorId: _vendedorId,
          );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Reasignar vendedor'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${widget.agente.nombre} · ${widget.agente.rol.etiqueta}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            if (_mensajeError != null) ...[
              ErrorBanner(mensaje: _mensajeError!),
              const SizedBox(height: 12),
            ],
            DropdownButtonFormField<String>(
              initialValue: _vendedorId,
              decoration: const InputDecoration(labelText: 'Vendedor'),
              items: [
                for (final v in widget.vendedores) DropdownMenuItem(value: v.id, child: Text(v.nombre)),
              ],
              onChanged: (valor) => setState(() => _vendedorId = valor),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardando ? null : _guardar,
          child: _guardando
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Guardar'),
        ),
      ],
    );
  }
}

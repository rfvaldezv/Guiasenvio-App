import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/llave_api.dart';
import '../../models/usuario.dart';
import '../../services/llaves_api_service.dart';
import '../../services/usuarios_service.dart';

/// Panel exclusivo de Administrador: da de alta y revoca las llaves con las
/// que un vendedor integra su propio sistema contra la API pública
/// (api/publica/v1/... — cotizar, registrar/consultar/cancelar guías,
/// clientes) con exactamente los mismos precios que ese vendedor ya ve en la
/// app. Dar de alta una llave aquí es equivalente a darle a un tercero
/// acceso para generar guías reales (costo real) a nombre de ese vendedor —
/// solo Administrador puede hacerlo.
class LlavesApiPage extends ConsumerStatefulWidget {
  const LlavesApiPage({super.key});

  @override
  ConsumerState<LlavesApiPage> createState() => _LlavesApiPageState();
}

class _LlavesApiPageState extends ConsumerState<LlavesApiPage> {
  bool _cargando = true;
  String? _mensajeError;
  List<LlaveApiDto> _llaves = [];
  List<UsuarioDto> _vendedores = [];
  final Set<String> _procesando = {};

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
      final resultados = await Future.wait([
        ref.read(llavesApiServiceProvider).listar(),
        ref.read(usuariosServiceProvider).listarVendedores(),
      ]);
      if (mounted) {
        setState(() {
          _llaves = resultados[0] as List<LlaveApiDto>;
          _vendedores = resultados[1] as List<UsuarioDto>;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _generar() async {
    final resultado = await showDialog<ParLlavesApiGeneradasDto>(
      context: context,
      builder: (_) => _GenerarLlaveDialog(vendedores: _vendedores),
    );
    if (resultado == null) return;
    if (mounted) await _mostrarLlavesGeneradas(resultado);
    _cargar();
  }

  Future<void> _mostrarLlavesGeneradas(ParLlavesApiGeneradasDto par) {
    return showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        title: const Text('Llaves generadas'),
        content: SizedBox(
          width: 460,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Cópialas ahora: esta es la ÚNICA vez que se muestran completas. Si se '
                    'pierden, tendrás que revocar esta llave y generar un par nuevo.',
                    style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Empieza integrando con la llave de PRUEBA — no tiene ningún efecto real '
                  '(no llama a ningún proveedor, no genera comisión ni cargo a cuenta '
                  'corriente). Cuando ya estés seguro, cambia a la de PRODUCCIÓN.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 16),
                _BloqueLlaveGenerada(generada: par.prueba, etiqueta: 'Prueba'),
                const SizedBox(height: 16),
                _BloqueLlaveGenerada(generada: par.produccion, etiqueta: 'Producción'),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Ya las copié, cerrar')),
        ],
      ),
    );
  }

  Future<void> _alternarEstado(LlaveApiDto llave) async {
    setState(() => _procesando.add(llave.id));
    try {
      if (llave.activa) {
        await ref.read(llavesApiServiceProvider).revocar(llave.id);
      } else {
        await ref.read(llavesApiServiceProvider).reactivar(llave.id);
      }
      await _cargar();
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
      }
    } finally {
      if (mounted) setState(() => _procesando.remove(llave.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _cargar,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Llaves para integrar la API pública (api/publica/v1) desde el sistema de cada vendedor.',
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                onPressed: _cargando || _vendedores.isEmpty ? null : _generar,
                icon: const Icon(Icons.vpn_key_outlined),
                label: const Text('Generar llave'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
          if (_cargando)
            const Padding(padding: EdgeInsets.symmetric(vertical: 48), child: Center(child: CircularProgressIndicator()))
          else if (_llaves.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(child: Text('Todavía no se ha generado ninguna llave.')),
            )
          else
            for (final llave in _llaves) _TarjetaLlave(llave: llave, procesando: _procesando.contains(llave.id), onAlternar: () => _alternarEstado(llave)),
        ],
      ),
    );
  }
}

/// Un secreto completo (prueba o producción) dentro del diálogo de "llaves
/// generadas" — ver [_LlavesApiPageState._mostrarLlavesGeneradas].
class _BloqueLlaveGenerada extends StatelessWidget {
  const _BloqueLlaveGenerada({required this.generada, required this.etiqueta});

  final LlaveApiGeneradaDto generada;
  final String etiqueta;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Chip(
              label: Text(etiqueta),
              backgroundColor: generada.esPrueba
                  ? Theme.of(context).colorScheme.tertiaryContainer
                  : Theme.of(context).colorScheme.primaryContainer,
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
            ),
            const SizedBox(width: 8),
            Text(generada.nombre, style: Theme.of(context).textTheme.titleSmall),
          ],
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: SelectableText(generada.llaveCompleta, style: const TextStyle(fontFamily: 'monospace')),
              ),
            ),
            IconButton(
              tooltip: 'Copiar',
              icon: const Icon(Icons.copy),
              onPressed: () {
                Clipboard.setData(ClipboardData(text: generada.llaveCompleta));
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Llave de $etiqueta copiada al portapapeles.')));
              },
            ),
          ],
        ),
      ],
    );
  }
}

class _TarjetaLlave extends StatelessWidget {
  const _TarjetaLlave({required this.llave, required this.procesando, required this.onAlternar});

  final LlaveApiDto llave;
  final bool procesando;
  final VoidCallback onAlternar;

  String _fecha(DateTime? f) => f == null ? '—' : '${f.day.toString().padLeft(2, '0')}/${f.month.toString().padLeft(2, '0')}/${f.year}';

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(llave.nombre, style: Theme.of(context).textTheme.titleSmall),
                      const SizedBox(width: 8),
                      Chip(
                        label: Text(llave.esPrueba ? 'Prueba' : 'Producción'),
                        backgroundColor: llave.esPrueba
                            ? Theme.of(context).colorScheme.tertiaryContainer
                            : Theme.of(context).colorScheme.primaryContainer,
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                      ),
                      const SizedBox(width: 8),
                      Chip(
                        label: Text(llave.activa ? 'Activa' : 'Revocada'),
                        backgroundColor: llave.activa
                            ? Theme.of(context).colorScheme.primaryContainer
                            : Theme.of(context).colorScheme.errorContainer,
                        visualDensity: VisualDensity.compact,
                        padding: EdgeInsets.zero,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(llave.vendedorNombre, style: Theme.of(context).textTheme.bodyMedium),
                  const SizedBox(height: 4),
                  Text(
                    '${llave.prefijo}··· · creada ${_fecha(llave.fechaCreacion)} · último uso ${_fecha(llave.fechaUltimoUso)}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Theme.of(context).colorScheme.outline,
                          fontFamily: 'monospace',
                        ),
                  ),
                ],
              ),
            ),
            if (procesando)
              const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
            else
              OutlinedButton(
                onPressed: onAlternar,
                child: Text(llave.activa ? 'Revocar' : 'Reactivar'),
              ),
          ],
        ),
      ),
    );
  }
}

class _GenerarLlaveDialog extends ConsumerStatefulWidget {
  const _GenerarLlaveDialog({required this.vendedores});
  final List<UsuarioDto> vendedores;

  @override
  ConsumerState<_GenerarLlaveDialog> createState() => _GenerarLlaveDialogState();
}

class _GenerarLlaveDialogState extends ConsumerState<_GenerarLlaveDialog> {
  String? _vendedorId;
  final _nombreController = TextEditingController();
  bool _guardando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _nombreController.dispose();
    super.dispose();
  }

  Future<void> _generar() async {
    if (_vendedorId == null) {
      setState(() => _mensajeError = 'Elige a qué vendedor pertenece la llave.');
      return;
    }
    if (_nombreController.text.trim().isEmpty) {
      setState(() => _mensajeError = "Dale un nombre descriptivo (p. ej. 'Integración ERP').");
      return;
    }

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final par = await ref.read(llavesApiServiceProvider).generar(
            vendedorId: _vendedorId!,
            nombre: _nombreController.text.trim(),
          );
      if (mounted) Navigator.of(context).pop(par);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Generar llave de API'),
      content: SizedBox(
        width: 380,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
            const SizedBox(height: 12),
            TextField(
              controller: _nombreController,
              decoration: const InputDecoration(
                labelText: 'Nombre descriptivo',
                hintText: "Ej. 'Integración ERP', 'Tienda en línea'",
              ),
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
          onPressed: _guardando ? null : _generar,
          child: _guardando
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Generar'),
        ),
      ],
    );
  }
}

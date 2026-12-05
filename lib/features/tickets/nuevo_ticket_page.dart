import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/guia.dart';
import '../../models/ticket_categoria.dart';
import '../../services/guias_service.dart';
import '../../services/tickets_service.dart';

/// Pantalla "Nuevo ticket": formulario para crear un ticket de soporte.
///
/// Dos formas de entrar:
/// 1. Desde "Mis guías" (botón "Reportar problema"): llega con la guía ya
///    cargada por `extra` del router — no hay que buscarla.
/// 2. Desde el Drawer / botón flotante: llega sin guía — el usuario tiene
///    que buscarla entre las suyas.
class NuevoTicketPage extends ConsumerStatefulWidget {
  const NuevoTicketPage({this.guiaInicial, super.key});

  /// Si viene, se pre-carga esta guía y se oculta el buscador.
  final GuiaDto? guiaInicial;

  @override
  ConsumerState<NuevoTicketPage> createState() => _NuevoTicketPageState();
}

class _NuevoTicketPageState extends ConsumerState<NuevoTicketPage> {
  final _formKey = GlobalKey<FormState>();
  final _tituloController = TextEditingController();
  final _descripcionController = TextEditingController();

  // Selecciones
  GuiaDto? _guiaSeleccionada;
  TicketCategoriaDto? _categoriaSeleccionada;

  // Estado
  bool _guardando = false;
  String? _mensajeError;

  // Búsqueda de guías
  bool _buscandoGuias = false;
  List<GuiaDto> _guiasEncontradas = [];
  final _busquedaGuiaController = TextEditingController();
  bool _mostrarBuscadorGuias = false;

  @override
  void initState() {
    super.initState();
    // Si el router pasó la guía por `extra`, se usa directo.
    if (widget.guiaInicial != null) {
      _guiaSeleccionada = widget.guiaInicial;
    }
  }

  @override
  void dispose() {
    _tituloController.dispose();
    _descripcionController.dispose();
    _busquedaGuiaController.dispose();
    super.dispose();
  }

  Future<void> _buscarGuias(String texto) async {
    if (texto.trim().length < 3) {
      setState(() => _guiasEncontradas = []);
      return;
    }
    setState(() {
      _buscandoGuias = true;
      _mensajeError = null;
    });
    try {
      final guias = await ref.read(guiasServiceProvider).buscar(texto: texto);
      if (mounted) setState(() => _guiasEncontradas = guias);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _buscandoGuias = false);
    }
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    if (_guiaSeleccionada == null) {
      setState(() => _mensajeError = 'Debes seleccionar una guía.');
      return;
    }
    if (_categoriaSeleccionada == null) {
      setState(() => _mensajeError = 'Debes seleccionar una categoría.');
      return;
    }

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });

    try {
      final ticket = await ref.read(ticketsServiceProvider).crear(
            categoriaId: _categoriaSeleccionada!.id,
            guiaId: _guiaSeleccionada!.id,
            titulo: _tituloController.text.trim(),
            descripcion: _descripcionController.text.trim(),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Ticket ${ticket.numeroTicket} creado.')),
        );
        // pushReplacement (no go): apila el detalle EN LUGAR del formulario
        // de "Nuevo ticket" — así el usuario no puede volver a un formulario
        // ya enviado, y el "Volver" del detalle lo regresa a la pantalla
        // desde la que entró (Mis Guías, Mis Tickets, o donde sea).
        context.pushReplacement('/tickets/${ticket.id}');
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final categoriasAsync = ref.watch(_categoriasProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Nuevo ticket')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_mensajeError != null) ...[
              ErrorBanner(mensaje: _mensajeError!),
              const SizedBox(height: 16),
            ],

            // ─── Guía ────────────────────────────────────────────────
            const Text('Guía asociada', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            if (_guiaSeleccionada == null) ...[
              if (!_mostrarBuscadorGuias)
                OutlinedButton.icon(
                  onPressed: () => setState(() => _mostrarBuscadorGuias = true),
                  icon: const Icon(Icons.search),
                  label: const Text('Buscar guía'),
                )
              else ...[
                TextField(
                  controller: _busquedaGuiaController,
                  decoration: const InputDecoration(
                    labelText: 'Buscar por número, origen o destino',
                    prefixIcon: Icon(Icons.search),
                    isDense: true,
                  ),
                  onChanged: _buscarGuias,
                ),
                if (_buscandoGuias)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: LinearProgressIndicator(),
                  ),
                if (_guiasEncontradas.isNotEmpty)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    decoration: BoxDecoration(
                      border: Border.all(color: Colors.grey.shade300),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Column(
                      children: _guiasEncontradas.take(10).map((g) => ListTile(
                            dense: true,
                            title: Text(g.numeroGuia ?? '(sin número)'),
                            subtitle: Text('${g.origen} → ${g.destino}'),
                            onTap: () => setState(() {
                              _guiaSeleccionada = g;
                              _mostrarBuscadorGuias = false;
                              _guiasEncontradas = [];
                            }),
                          )).toList(),
                    ),
                  ),
                if (_guiasEncontradas.isEmpty &&
                    !_buscandoGuias &&
                    _busquedaGuiaController.text.length >= 3)
                  const Padding(
                    padding: EdgeInsets.all(8),
                    child: Text('No se encontraron guías.'),
                  ),
              ],
            ] else
              Card(
                child: ListTile(
                  leading: const Icon(Icons.local_shipping),
                  title: Text(_guiaSeleccionada!.numeroGuia ?? '(sin número)'),
                  subtitle: Text('${_guiaSeleccionada!.origen} → ${_guiaSeleccionada!.destino}'),
                  trailing: widget.guiaInicial == null
                      ? IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () => setState(() {
                            _guiaSeleccionada = null;
                            _busquedaGuiaController.clear();
                          }),
                        )
                      : null,
                ),
              ),

            const SizedBox(height: 24),

            // ─── Categoría ───────────────────────────────────────────
            const Text('Categoría', style: TextStyle(fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            categoriasAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => ErrorBanner(mensaje: 'Error al cargar categorías: $e'),
              data: (categorias) => DropdownButtonFormField<TicketCategoriaDto>(
                initialValue: _categoriaSeleccionada,
                decoration: const InputDecoration(
                  hintText: 'Selecciona una categoría',
                  isDense: true,
                ),
                items: categorias.map((c) => DropdownMenuItem(
                      value: c,
                      child: Row(
                        children: [
                          Container(
                            width: 12,
                            height: 12,
                            decoration: BoxDecoration(
                              color: _colorDesdeHex(c.sensibilidadColor),
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(child: Text(c.nombre, overflow: TextOverflow.ellipsis)),
                        ],
                      ),
                    )).toList(),
                onChanged: (c) => setState(() => _categoriaSeleccionada = c),
                validator: (c) => c == null ? 'Selecciona una categoría' : null,
              ),
            ),

            const SizedBox(height: 24),

            // ─── Título ──────────────────────────────────────────────
            TextFormField(
              controller: _tituloController,
              decoration: const InputDecoration(
                labelText: 'Título',
                hintText: 'Ej. No llegó el paquete a Guadalajara',
                isDense: true,
              ),
              maxLength: 200,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'El título es obligatorio';
                if (v.trim().length > 200) return 'Máximo 200 caracteres';
                return null;
              },
            ),

            const SizedBox(height: 8),

            // ─── Descripción ─────────────────────────────────────────
            TextFormField(
              controller: _descripcionController,
              decoration: const InputDecoration(
                labelText: 'Descripción',
                hintText: 'Describe el problema con el mayor detalle posible...',
                isDense: true,
                alignLabelWithHint: true,
              ),
              maxLines: 6,
              maxLength: 4000,
              validator: (v) {
                if (v == null || v.trim().isEmpty) return 'La descripción es obligatoria';
                if (v.trim().length < 20) return 'Mínimo 20 caracteres';
                return null;
              },
            ),

            const SizedBox(height: 24),

            // ─── Botón guardar ───────────────────────────────────────
            FilledButton.icon(
              onPressed: _guardando ? null : _guardar,
              icon: _guardando
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Icon(Icons.send),
              label: Text(_guardando ? 'Creando...' : 'Crear ticket'),
            ),
          ],
        ),
      ),
    );
  }
}

final _categoriasProvider = FutureProvider<List<TicketCategoriaDto>>((ref) async {
  return ref.watch(ticketsServiceProvider).listarCategorias();
});

// ─── Helpers ───────────────────────────────────────────────────────────

Color _colorDesdeHex(String hex) {
  final limpio = hex.replaceFirst('#', '');
  return Color(int.parse('FF$limpio', radix: 16));
}

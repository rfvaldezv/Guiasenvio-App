import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/segmento_comercial.dart';
import '../../services/segmentos_comerciales_service.dart';

/// Pantalla exclusiva de Administrador: catálogo administrable de segmentos
/// comerciales (ver SegmentoComercial en el backend) — reemplaza al viejo
/// enum Segmento fijo en código. Dar de alta un segmento nuevo (o ajustar
/// nombre/orden/% de margen, o desactivar uno que ya no se use) ya no requiere
/// tocar código ni volver a publicar la app.
class SegmentosComercialesPage extends ConsumerWidget {
  const SegmentosComercialesPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final segmentosAsync = ref.watch(segmentosComercialesProvider);

    return Scaffold(
      body: segmentosAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Padding(
          padding: const EdgeInsets.all(16),
          child: ErrorBanner(mensaje: error is ApiException ? error.mensaje : 'No se pudo cargar el catálogo.'),
        ),
        data: (segmentos) {
          final ordenados = [...segmentos]..sort((a, b) {
              final porOrden = a.orden.compareTo(b.orden);
              return porOrden != 0 ? porOrden : a.nombre.compareTo(b.nombre);
            });
          return RefreshIndicator(
            onRefresh: () => ref.refresh(segmentosComercialesProvider.future),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 12),
                  child: Text(
                    'Este catálogo es lo que ve el vendedor al dar de alta un cliente, y lo que se usa para '
                    'definir el % de margen sobre el costo de cada envío (o el override por cliente). '
                    'El código y el esquema de liquidación de un segmento ya no se pueden cambiar después de '
                    'creado; el nombre, el orden y el % de margen sí.',
                  ),
                ),
                if (ordenados.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 32),
                    child: Center(child: Text('Todavía no hay ningún segmento dado de alta.')),
                  )
                else
                  for (final segmento in ordenados) _tarjetaSegmento(context, ref, segmento),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _abrirAlta(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Nuevo segmento'),
      ),
    );
  }

  Widget _tarjetaSegmento(BuildContext context, WidgetRef ref, SegmentoComercialDto segmento) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(segmento.nombre, style: Theme.of(context).textTheme.titleMedium),
                      Text('Código: ${segmento.codigo} · Orden: ${segmento.orden}',
                          style: Theme.of(context).textTheme.bodySmall),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Chip(label: Text(segmento.esquemaLiquidacion.etiqueta), visualDensity: VisualDensity.compact),
                    const SizedBox(height: 4),
                    Chip(
                      label: Text(segmento.porcentajeMargen != null
                          ? 'Margen: ${segmento.porcentajeMargen!.toStringAsFixed(2)}%'
                          : 'Sin margen'),
                      backgroundColor: (segmento.porcentajeMargen != null
                              ? Colors.blue
                              : Theme.of(context).colorScheme.error)
                          .withValues(alpha: 0.15),
                      labelStyle: TextStyle(
                          color: segmento.porcentajeMargen != null
                              ? Colors.blue.shade900
                              : Theme.of(context).colorScheme.error),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(height: 4),
                    Chip(
                      label: Text(segmento.activo ? 'Activo' : 'Inactivo'),
                      backgroundColor:
                          (segmento.activo ? Colors.green : Theme.of(context).colorScheme.error).withValues(alpha: 0.15),
                      labelStyle: TextStyle(color: segmento.activo ? Colors.green : Theme.of(context).colorScheme.error),
                      visualDensity: VisualDensity.compact,
                    ),
                    if (segmento.esSistema) ...[
                      const SizedBox(height: 4),
                      const Chip(label: Text('De sistema'), visualDensity: VisualDensity.compact),
                    ],
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton.icon(
                  onPressed: () => _abrirEdicion(context, ref, segmento),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Editar'),
                ),
                const SizedBox(width: 4),
                TextButton.icon(
                  onPressed: () => _alternarEstado(context, ref, segmento),
                  icon: Icon(segmento.activo ? Icons.block : Icons.check_circle_outline, size: 18),
                  label: Text(segmento.activo ? 'Desactivar' : 'Reactivar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _alternarEstado(BuildContext context, WidgetRef ref, SegmentoComercialDto segmento) async {
    try {
      if (segmento.activo) {
        await ref.read(segmentosComercialesServiceProvider).desactivar(segmento.id);
      } else {
        await ref.read(segmentosComercialesServiceProvider).reactivar(segmento.id);
      }
      ref.invalidate(segmentosComercialesProvider);
    } on ApiException catch (e) {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    }
  }

  Future<void> _abrirAlta(BuildContext context, WidgetRef ref) async {
    final formKey = GlobalKey<FormState>();
    final codigoController = TextEditingController();
    final nombreController = TextEditingController();
    final ordenController = TextEditingController(text: '0');
    final porcentajeMargenController = TextEditingController();
    TipoPagoCliente esquemaLiquidacion = TipoPagoCliente.pagoInmediato;
    bool guardando = false;
    String? error;

    final creado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: const Text('Nuevo segmento comercial'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (error != null) ErrorBanner(mensaje: error!),
                  const SizedBox(height: 8),
                  TextFormField(
                    controller: codigoController,
                    decoration: const InputDecoration(
                      labelText: 'Código',
                      helperText: 'Solo letras y números, sin espacios. No se puede cambiar después.',
                      helperMaxLines: 2,
                    ),
                    validator: (v) {
                      final valor = v?.trim() ?? '';
                      if (valor.isEmpty) return 'Requerido.';
                      if (!RegExp(r'^[A-Za-z0-9]+$').hasMatch(valor)) return 'Solo letras y números, sin espacios.';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: nombreController,
                    decoration: const InputDecoration(labelText: 'Nombre'),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<TipoPagoCliente>(
                    initialValue: esquemaLiquidacion,
                    decoration: const InputDecoration(
                      labelText: 'Esquema de liquidación',
                      helperText: 'Cómo se factura a los clientes de este segmento. No se puede cambiar después.',
                      helperMaxLines: 2,
                    ),
                    items: TipoPagoCliente.values
                        .map((e) => DropdownMenuItem(value: e, child: Text(e.etiqueta)))
                        .toList(),
                    onChanged: (valor) => setDialogState(() => esquemaLiquidacion = valor ?? esquemaLiquidacion),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: ordenController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Orden',
                      helperText: 'Menor primero, en los selectores de la app.',
                    ),
                    validator: (v) => int.tryParse(v?.trim() ?? '') == null ? 'Debe ser un número entero.' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: porcentajeMargenController,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Porcentaje de margen (%)',
                      helperText: 'Sobre el costo. Ej: 55 = precio = costo × 1.55. Vacío = sin margen.',
                      helperMaxLines: 2,
                    ),
                    validator: (v) {
                      final valor = v?.trim() ?? '';
                      if (valor.isEmpty) return null;
                      final num = double.tryParse(valor);
                      if (num == null || num < 0) return 'Debe ser un número ≥ 0.';
                      return null;
                    },
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: guardando
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        guardando = true;
                        error = null;
                      });
                      try {
                        await ref.read(segmentosComercialesServiceProvider).crear(
                              CrearSegmentoComercialRequest(
                                codigo: codigoController.text.trim(),
                                nombre: nombreController.text.trim(),
                                esquemaLiquidacion: esquemaLiquidacion,
                                orden: int.parse(ordenController.text.trim()),
                                porcentajeMargen: porcentajeMargenController.text.trim().isEmpty
                                    ? null
                                    : double.parse(porcentajeMargenController.text.trim()),
                              ),
                            );
                        if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
                      } on ApiException catch (e) {
                        setDialogState(() {
                          guardando = false;
                          error = e.mensaje;
                        });
                      }
                    },
              child: guardando
                  ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Crear'),
            ),
          ],
        ),
      ),
    );

    codigoController.dispose();
    nombreController.dispose();
    ordenController.dispose();
    porcentajeMargenController.dispose();

    if (creado == true) {
      ref.invalidate(segmentosComercialesProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Segmento creado.')));
      }
    }
  }

  Future<void> _abrirEdicion(BuildContext context, WidgetRef ref, SegmentoComercialDto segmento) async {
    final formKey = GlobalKey<FormState>();
    final nombreController = TextEditingController(text: segmento.nombre);
    final ordenController = TextEditingController(text: segmento.orden.toString());
    final porcentajeMargenController = TextEditingController(
      text: segmento.porcentajeMargen?.toString() ?? '',
    );
    bool guardando = false;
    String? error;

    final actualizado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text('Editar ${segmento.nombre}'),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (error != null) ErrorBanner(mensaje: error!),
                const SizedBox(height: 8),
                TextFormField(
                  controller: nombreController,
                  decoration: const InputDecoration(labelText: 'Nombre'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: ordenController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Orden'),
                  validator: (v) => int.tryParse(v?.trim() ?? '') == null ? 'Debe ser un número entero.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: porcentajeMargenController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(
                    labelText: 'Porcentaje de margen (%)',
                    helperText: 'Sobre el costo. Vacío = sin margen.',
                  ),
                  validator: (v) {
                    final valor = v?.trim() ?? '';
                    if (valor.isEmpty) return null;
                    final num = double.tryParse(valor);
                    if (num == null || num < 0) return 'Debe ser un número ≥ 0.';
                    return null;
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: guardando ? null : () => Navigator.of(dialogContext).pop(false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: guardando
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        guardando = true;
                        error = null;
                      });
                      try {
                        await ref.read(segmentosComercialesServiceProvider).actualizar(
                              segmento.id,
                              ActualizarSegmentoComercialRequest(
                                nombre: nombreController.text.trim(),
                                orden: int.parse(ordenController.text.trim()),
                                porcentajeMargen: porcentajeMargenController.text.trim().isEmpty
                                    ? null
                                    : double.parse(porcentajeMargenController.text.trim()),
                              ),
                            );
                        if (dialogContext.mounted) Navigator.of(dialogContext).pop(true);
                      } on ApiException catch (e) {
                        setDialogState(() {
                          guardando = false;
                          error = e.mensaje;
                        });
                      }
                    },
              child: guardando
                  ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
                  : const Text('Guardar'),
            ),
          ],
        ),
      ),
    );

    nombreController.dispose();
    ordenController.dispose();
    porcentajeMargenController.dispose();

    if (actualizado == true) {
      ref.invalidate(segmentosComercialesProvider);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Segmento actualizado.')));
      }
    }
  }
}

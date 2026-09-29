import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/lote_guias.dart';
import '../../services/masivos_service.dart';

final _moneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _fecha = DateFormat('d MMM y, HH:mm', 'es_MX');

/// Avance de un lote de guías masivas: se actualiza sola cada pocos
/// segundos mientras el lote está en proceso. Permite pausar, reanudar,
/// cancelar, reintentar errores y descargar el Excel con los números de
/// guía y el ZIP con los PDFs.
class LoteGuiasDetallePage extends ConsumerStatefulWidget {
  const LoteGuiasDetallePage({super.key, required this.loteId});

  final String loteId;

  @override
  ConsumerState<LoteGuiasDetallePage> createState() => _LoteGuiasDetallePageState();
}

class _LoteGuiasDetallePageState extends ConsumerState<LoteGuiasDetallePage> {
  LoteGuiasDto? _lote;
  String? _error;
  bool _ocupado = false;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _cargar();
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (_lote?.estado == EstadoLote.enProceso) _cargar();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _cargar() async {
    try {
      final lote = await ref.read(masivosServiceProvider).obtenerLote(widget.loteId);
      if (mounted) {
        setState(() {
          _lote = lote;
          _error = null;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    }
  }

  Future<void> _accion(AccionLote accion) async {
    if (accion == AccionLote.cancelar) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Cancelar lote'),
          content: const Text('Los renglones que faltan ya no se generarán. Las guías ya generadas NO se cancelan.'),
          actions: [
            TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Volver')),
            FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Cancelar lote')),
          ],
        ),
      );
      if (ok != true) return;
    }
    setState(() => _ocupado = true);
    try {
      final lote = await ref.read(masivosServiceProvider).accion(widget.loteId, accion);
      if (mounted) setState(() => _lote = lote);
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  Future<void> _descargar({required bool pdfs}) async {
    final lote = _lote;
    if (lote == null) return;
    setState(() => _ocupado = true);
    try {
      final servicio = ref.read(masivosServiceProvider);
      final Uint8List bytes = pdfs ? await servicio.descargarPdfs(lote.id) : await servicio.descargarExcel(lote.id);
      final base = lote.nombreArchivo.replaceAll(RegExp(r'\.xlsx$', caseSensitive: false), '');
      await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(
              bytes,
              mimeType: pdfs ? 'application/zip' : 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
            ),
          ],
          fileNameOverrides: [pdfs ? '${base}_guias_pdf.zip' : '${base}_guias.xlsx'],
        ),
      );
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _lote;
    return Scaffold(
      appBar: AppBar(title: const Text('Lote de guías')),
      body: l == null
          ? Center(child: _error != null ? ErrorBanner(mensaje: _error!) : const CircularProgressIndicator())
          : RefreshIndicator(
              onRefresh: _cargar,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
                children: [
                  if (_error != null) ErrorBanner(mensaje: _error!),
                  Text(l.cliente, style: Theme.of(context).textTheme.titleLarge),
                  Text('${l.cuenta} · ${l.nombreArchivo}', style: Theme.of(context).textTheme.bodySmall),
                  Text('Creado ${_fecha.format(l.fechaCreacion.toLocal())}'
                      '${l.fechaFin != null ? ' · terminó ${_fecha.format(l.fechaFin!.toLocal())}' : ''}',
                      style: Theme.of(context).textTheme.bodySmall),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Chip(label: Text(l.estado.etiqueta)),
                      const SizedBox(width: 8),
                      Expanded(child: LinearProgressIndicator(value: l.avance, minHeight: 8)),
                      const SizedBox(width: 8),
                      Text('${(l.avance * 100).toStringAsFixed(0)}%'),
                    ],
                  ),
                  if (l.motivoPausa != null) ...[
                    const SizedBox(height: 8),
                    ErrorBanner(mensaje: l.motivoPausa!),
                  ],
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Chip(label: Text('${l.total} renglones')),
                      Chip(label: Text('${l.generadas} generadas'), backgroundColor: Colors.green.withValues(alpha: 0.15)),
                      Chip(label: Text('${l.pendientes} pendientes')),
                      if (l.errores > 0) Chip(label: Text('${l.errores} con error'), backgroundColor: Colors.red.withValues(alpha: 0.15)),
                      if (l.cancelados > 0) Chip(label: Text('${l.cancelados} cancelados')),
                    ],
                  ),
                  if (l.totalCobradoSinIva != null) ...[
                    const SizedBox(height: 8),
                    Text('Cargado al cliente (sin IVA): ${_moneda.format(l.totalCobradoSinIva)}'),
                  ],
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (l.estado == EstadoLote.enProceso)
                        OutlinedButton.icon(
                          onPressed: _ocupado ? null : () => _accion(AccionLote.pausar),
                          icon: const Icon(Icons.pause),
                          label: const Text('Pausar'),
                        ),
                      if (l.estado == EstadoLote.pausado)
                        FilledButton.icon(
                          onPressed: _ocupado ? null : () => _accion(AccionLote.reanudar),
                          icon: const Icon(Icons.play_arrow),
                          label: const Text('Reanudar'),
                        ),
                      if (l.errores > 0 && l.estado != EstadoLote.cancelado)
                        OutlinedButton.icon(
                          onPressed: _ocupado ? null : () => _accion(AccionLote.reintentarErrores),
                          icon: const Icon(Icons.refresh),
                          label: const Text('Reintentar errores'),
                        ),
                      if (l.estado == EstadoLote.enProceso || l.estado == EstadoLote.pausado)
                        TextButton.icon(
                          onPressed: _ocupado ? null : () => _accion(AccionLote.cancelar),
                          icon: const Icon(Icons.stop),
                          label: const Text('Cancelar lote'),
                        ),
                      FilledButton.tonalIcon(
                        onPressed: _ocupado ? null : () => _descargar(pdfs: false),
                        icon: const Icon(Icons.table_chart_outlined),
                        label: const Text('Excel con guías'),
                      ),
                      if (l.generadas > 0)
                        FilledButton.tonalIcon(
                          onPressed: _ocupado ? null : () => _descargar(pdfs: true),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: const Text('PDFs (ZIP)'),
                        ),
                    ],
                  ),
                  if ((l.renglones ?? const []).any((r) => r.estado == EstadoRenglonLote.error)) ...[
                    const SizedBox(height: 16),
                    Text('Renglones con error', style: Theme.of(context).textTheme.titleMedium),
                    for (final r in l.renglones!.where((r) => r.estado == EstadoRenglonLote.error))
                      ListTile(
                        dense: true,
                        leading: Text('${r.numeroFila}', style: const TextStyle(fontWeight: FontWeight.bold)),
                        title: Text(r.mensaje ?? 'Error'),
                        subtitle: Text('CP ${r.destinoCp ?? '?'} · ${r.intentos} intento(s)'),
                      ),
                  ],
                ],
              ),
            ),
    );
  }
}

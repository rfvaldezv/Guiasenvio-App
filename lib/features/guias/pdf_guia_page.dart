import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../services/guias_service.dart';

/// Pantalla para ver/compartir/imprimir el PDF de una guía ya generada.
/// Se usa tanto desde la confirmación del Cotizador (justo después de
/// generar la guía) como desde "Mis guías" (para volver a consultarla
/// después). El widget PdfPreview (paquete `printing`) ya trae su propia
/// barra de acciones con imprimir y compartir/guardar — evita tener que
/// armar eso a mano por plataforma (Android/iOS/Windows/Web).
class PdfGuiaPage extends ConsumerStatefulWidget {
  const PdfGuiaPage({super.key, required this.guiaId, required this.numeroGuia});

  final String guiaId;
  final String? numeroGuia;

  @override
  ConsumerState<PdfGuiaPage> createState() => _PdfGuiaPageState();
}

class _PdfGuiaPageState extends ConsumerState<PdfGuiaPage> {
  String? _mensajeError;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.numeroGuia == null ? 'Guía' : 'Guía ${widget.numeroGuia}')),
      body: _mensajeError != null
          ? Padding(
              padding: const EdgeInsets.all(16),
              child: ErrorBanner(mensaje: _mensajeError!),
            )
          : PdfPreview(
              // PdfPreview vuelve a llamar a build() automáticamente si el
              // usuario le da "reintentar" tras un error — no hace falta un
              // botón de recarga propio.
              build: (formato) => _obtenerPdf(),
              canChangeOrientation: false,
              canChangePageFormat: false,
              allowSharing: true,
              allowPrinting: true,
              pdfFileName: widget.numeroGuia == null ? 'guia.pdf' : 'Guia-${widget.numeroGuia}.pdf',
            ),
    );
  }

  Future<Uint8List> _obtenerPdf() async {
    try {
      final bytes = await ref.read(guiasServiceProvider).descargarPdf(widget.guiaId);
      if (mounted) setState(() => _mensajeError = null);
      return bytes;
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
      rethrow;
    }
  }
}

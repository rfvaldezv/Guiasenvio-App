import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/network/api_exception.dart';
import '../../services/facturas_service.dart';

enum _TipoComprobanteFactura { pdf, xml }

/// Punto único para "Descargar factura" (el XML del CFDI ya timbrado, o su
/// representación impresa en PDF — ver FacturasController.ObtenerXml/ObtenerPdf)
/// desde cualquier pantalla: "Mis guías" (guía ya facturada, ver
/// GuiaDto.facturaEmitidaId) y el panel de Facturación justo después de
/// emitir. Mismo patrón que descargarEstadoCuenta.dart (pagos/).
Future<void> descargarFactura(BuildContext context, WidgetRef ref, String facturaId, String? folio) async {
  final tipo = await showModalBottomSheet<_TipoComprobanteFactura>(
    context: context,
    builder: (bottomSheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text('Descargar factura', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('PDF (representación impresa)'),
            onTap: () => Navigator.of(bottomSheetContext).pop(_TipoComprobanteFactura.pdf),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('XML (comprobante fiscal)'),
            subtitle: const Text('El archivo válido ante el SAT — guárdalo para tu contabilidad.'),
            onTap: () => Navigator.of(bottomSheetContext).pop(_TipoComprobanteFactura.xml),
          ),
        ],
      ),
    ),
  );
  if (tipo == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(content: Text('Descargando...')));

  final nombreBase = 'Factura-${folio ?? facturaId.substring(0, 8)}';
  try {
    if (tipo == _TipoComprobanteFactura.pdf) {
      // Printing.sharePdf ya abre el diálogo nativo de compartir/guardar/
      // imprimir del PDF — mismo paquete que ya se usa para el PDF de guía
      // (ver pdf_guia_page.dart) y el estado de cuenta.
      final bytes = await ref.read(facturasServiceProvider).descargarPdf(facturaId);
      await Printing.sharePdf(bytes: bytes, filename: '$nombreBase.pdf');
    } else {
      final bytes = await ref.read(facturasServiceProvider).descargarXml(facturaId);
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(bytes, mimeType: 'text/xml')],
          fileNameOverrides: ['$nombreBase.xml'],
        ),
      );
    }
  } on ApiException catch (e) {
    if (context.mounted) messenger.showSnackBar(SnackBar(content: Text(e.mensaje)));
  }
}

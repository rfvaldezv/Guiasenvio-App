import 'package:cross_file/cross_file.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/network/api_exception.dart';
import '../../models/formato_estado_cuenta.dart';
import '../../services/pagos_service.dart';

/// Punto único para "Descargar estado de cuenta" (crédito o prepago, ver
/// PagosController.DescargarEstadoCuenta) desde cualquier pantalla: pide el
/// formato (el cliente pidió que las DOS opciones — CSV/Excel y PDF con
/// diseño — estén siempre disponibles, ver README), descarga los bytes y
/// abre el diálogo nativo de compartir/guardar de la plataforma.
Future<void> descargarEstadoCuenta(BuildContext context, WidgetRef ref, String clienteFinalId) async {
  final formato = await showModalBottomSheet<FormatoEstadoCuenta>(
    context: context,
    builder: (bottomSheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Text('Descargar estado de cuenta', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          for (final opcion in FormatoEstadoCuenta.values)
            ListTile(
              leading: Icon(opcion == FormatoEstadoCuenta.pdf ? Icons.picture_as_pdf_outlined : Icons.table_chart_outlined),
              title: Text(opcion.etiqueta),
              onTap: () => Navigator.of(bottomSheetContext).pop(opcion),
            ),
        ],
      ),
    ),
  );
  if (formato == null || !context.mounted) return;

  final messenger = ScaffoldMessenger.of(context);
  messenger.showSnackBar(const SnackBar(content: Text('Generando estado de cuenta...')));

  try {
    final archivo = await ref.read(pagosServiceProvider).descargarEstadoCuenta(clienteFinalId, formato);

    if (formato == FormatoEstadoCuenta.pdf) {
      // Printing.sharePdf ya abre el diálogo nativo de compartir/guardar/
      // imprimir del PDF — mismo paquete que ya se usa para el PDF de guía
      // (ver pdf_guia_page.dart), sin necesitar una dependencia nueva.
      await Printing.sharePdf(bytes: archivo.contenido, filename: archivo.nombreArchivo);
    } else {
      await SharePlus.instance.share(
        ShareParams(
          files: [XFile.fromData(archivo.contenido, mimeType: archivo.contentType)],
          fileNameOverrides: [archivo.nombreArchivo],
        ),
      );
    }
  } on ApiException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.mensaje)));
  }
}

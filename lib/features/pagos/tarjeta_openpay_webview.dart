import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/config/app_config.dart';

/// Resultado de la tokenización de una tarjeta en TarjetaOpenpayWebView.
class ResultadoTokenizacionTarjeta {
  const ResultadoTokenizacionTarjeta({
    required this.tokenTarjeta,
    required this.deviceSessionId,
    this.marca,
    this.ultimosDigitos,
  });

  final String tokenTarjeta;
  final String deviceSessionId;
  final String? marca;
  final String? ultimosDigitos;
}

/// Pantalla que carga el formulario de captura de tarjeta de Openpay.js
/// (assets/openpay/tokenizar_tarjeta.html) dentro de un WebView — la
/// tarjeta real nunca pasa por código Dart ni por nuestro backend, solo el
/// token_id + device_session_id que Openpay regresa (ver README, sección
/// Openpay, y la respuesta del cliente: "el número de tarjeta real nunca
/// pasa por aquí").
///
/// Usa `flutter_inappwebview` (no `webview_flutter`): a diferencia de ese
/// paquete, este SÍ cubre las 5 plataformas de esta app —
/// Android/iOS/macOS/**Windows**/**Web** — con una sola API (ver README,
/// confirmado con el cliente que la pantalla de tarjeta debe funcionar
/// también en Windows/Web).
///
/// Hace `Navigator.pop` con un [ResultadoTokenizacionTarjeta] si el usuario
/// completa la tokenización, o con `null` si cancela.
class TarjetaOpenpayWebView extends StatefulWidget {
  const TarjetaOpenpayWebView({super.key});

  @override
  State<TarjetaOpenpayWebView> createState() => _TarjetaOpenpayWebViewState();

  static Future<ResultadoTokenizacionTarjeta?> abrir(BuildContext context) {
    return Navigator.of(context).push<ResultadoTokenizacionTarjeta>(
      MaterialPageRoute(builder: (_) => const TarjetaOpenpayWebView()),
    );
  }
}

class _TarjetaOpenpayWebViewState extends State<TarjetaOpenpayWebView> {
  static const _nombreCanal = 'OpenpayCanal';

  String? _html;
  String? _mensajeError;

  @override
  void initState() {
    super.initState();
    _cargarHtml();
  }

  /// Carga assets/openpay/tokenizar_tarjeta.html y reemplaza sus
  /// placeholders por los valores reales de Openpay (ver AppConfig — llave
  /// PÚBLICA, pensada por Openpay para exponerse del lado del cliente;
  /// nunca la llave privada, que solo vive en el backend) antes de
  /// mostrarlo — así el .html en disco sigue siendo la única fuente de
  /// verdad de este formulario, sin duplicarlo como constante Dart.
  Future<void> _cargarHtml() async {
    try {
      final plantilla = await rootBundle.loadString('assets/openpay/tokenizar_tarjeta.html');
      final html = plantilla
          .replaceAll('__OPENPAY_MERCHANT_ID__', AppConfig.openpayMerchantId)
          .replaceAll('__OPENPAY_LLAVE_PUBLICA__', AppConfig.openpayLlavePublica)
          .replaceAll('__OPENPAY_SANDBOX__', AppConfig.openpaySandbox.toString());
      if (mounted) setState(() => _html = html);
    } catch (_) {
      if (mounted) setState(() => _mensajeError = 'No se pudo cargar el formulario de tarjeta. Intenta de nuevo.');
    }
  }

  void _registrarCanal(InAppWebViewController controller) {
    controller.addJavaScriptHandler(
      handlerName: _nombreCanal,
      callback: (args) {
        if (!mounted || args.isEmpty) return;
        _alRecibirMensaje(args.first);
      },
    );
  }

  void _alRecibirMensaje(dynamic mensajeCrudo) {
    Map<String, dynamic> payload;
    try {
      // El .html manda el payload ya serializado a texto (JSON.stringify)
      // desde window.OpenpayCanal.postMessage — se vuelve a decodificar
      // aquí igual que se hacía con el JavaScriptChannel de webview_flutter.
      payload = mensajeCrudo is String
          ? jsonDecode(mensajeCrudo) as Map<String, dynamic>
          : Map<String, dynamic>.from(mensajeCrudo as Map);
    } catch (_) {
      setState(() => _mensajeError = 'Respuesta inesperada de Openpay. Intenta de nuevo.');
      return;
    }

    if (payload['ok'] == true) {
      final resultado = ResultadoTokenizacionTarjeta(
        tokenTarjeta: payload['tokenId'] as String,
        deviceSessionId: payload['deviceSessionId'] as String,
        marca: payload['marca'] as String?,
        ultimosDigitos: payload['ultimosDigitos'] as String?,
      );
      Navigator.of(context).pop(resultado);
    } else {
      setState(() => _mensajeError = payload['mensaje'] as String? ?? 'Openpay rechazó la tarjeta.');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Nueva tarjeta')),
      body: Column(
        children: [
          if (_mensajeError != null)
            Container(
              width: double.infinity,
              color: Theme.of(context).colorScheme.errorContainer,
              padding: const EdgeInsets.all(12),
              child: Text(
                _mensajeError!,
                style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
              ),
            ),
          Expanded(
            child: _html == null
                ? const Center(child: CircularProgressIndicator())
                : InAppWebView(
                    // baseUrl con esquema https (aunque no resuelva a nada
                    // real): le da a la página un origen normal en vez de
                    // about:blank/null, que es más amigable para el SDK de
                    // Openpay.js y su antifraude — nunca se navega fuera de
                    // este HTML, así que no importa que no resuelva.
                    initialData: InAppWebViewInitialData(
                      data: _html!,
                      mimeType: 'text/html',
                      encoding: 'utf8',
                      baseUrl: WebUri('https://tokenizar.guiasenvio.local/'),
                    ),
                    initialSettings: InAppWebViewSettings(javaScriptEnabled: true),
                    onWebViewCreated: _registrarCanal,
                  ),
          ),
        ],
      ),
    );
  }
}

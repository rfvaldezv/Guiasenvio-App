import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/config/app_config.dart';
import 'web_message_bridge.dart';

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

  // Corrección (2026-09-05): `flutter_inappwebview` no soporta ninguno de
  // sus 3 mecanismos de comunicación JS→Dart en la plataforma Web (ver
  // web_message_bridge_web.dart) — `addJavaScriptHandler`/`_registrarCanal`
  // de abajo sigue siendo lo único que se usa en Android/iOS/macOS/Windows
  // (ahí sí funciona), pero en Web el aviso de éxito/error de Openpay
  // nunca llegaba. Este bridge escucha en paralelo por el mecanismo nativo
  // del navegador (window.postMessage) que tokenizar_tarjeta.html también
  // manda ahora — en las demás plataformas es un no-op (ver
  // web_message_bridge_stub.dart), así que no hay riesgo de recibir el
  // mismo mensaje dos veces ahí.
  final _webMessageBridge = WebMessageBridge();

  @override
  void initState() {
    super.initState();
    _cargarHtml();
    _webMessageBridge.escuchar(_alRecibirMensaje);
  }

  @override
  void dispose() {
    _webMessageBridge.detener();
    super.dispose();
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
    // Corrección (2026-09-05): antes esta función solo envolvía en
    // try/catch la decodificación del JSON — las conversiones de abajo
    // (payload['tokenId'] as String, etc.) quedaban SIN protección. En
    // Flutter Web, el canal de JavaScript de flutter_inappwebview puede
    // entregar el payload en una forma distinta a Android/Windows (por
    // ejemplo, un JSObject en vez de un Map plano, o valores nulos donde
    // en las otras plataformas siempre llegaban strings) — cuando eso pasa,
    // el "as String" truena con una excepción sin capturar DENTRO de un
    // callback de JS, que nunca llega al try/catch de Flutter ni a
    // setState: la pantalla se queda en "Guardando" para siempre, sin
    // mensaje de error, y lo único que se ve es un "Uncaught Error" en la
    // consola del navegador sin más detalle. Se envuelve TODO el cuerpo en
    // un solo try/catch, y se imprime el payload crudo con
    // debugPrint para poder ver, la próxima vez que truene, exactamente
    // qué forma tiene en Web y así corregir el parseo de raíz en vez de
    // seguir adivinando.
    try {
      Map<String, dynamic> payload;
      // El .html manda el payload ya serializado a texto (JSON.stringify)
      // desde window.OpenpayCanal.postMessage — se vuelve a decodificar
      // aquí igual que se hacía con el JavaScriptChannel de webview_flutter.
      payload = mensajeCrudo is String
          ? jsonDecode(mensajeCrudo) as Map<String, dynamic>
          : Map<String, dynamic>.from(mensajeCrudo as Map);

      debugPrint('TarjetaOpenpayWebView: payload recibido = $payload');

      if (payload['ok'] == true) {
        final tokenTarjeta = payload['tokenId']?.toString();
        final deviceSessionId = payload['deviceSessionId']?.toString();
        if (tokenTarjeta == null || deviceSessionId == null) {
          setState(() => _mensajeError =
              'Openpay no regresó el token de la tarjeta correctamente. Detalle: $payload');
          return;
        }
        final resultado = ResultadoTokenizacionTarjeta(
          tokenTarjeta: tokenTarjeta,
          deviceSessionId: deviceSessionId,
          marca: payload['marca']?.toString(),
          ultimosDigitos: payload['ultimosDigitos']?.toString(),
        );
        Navigator.of(context).pop(resultado);
      } else {
        setState(() => _mensajeError = payload['mensaje']?.toString() ?? 'Openpay rechazó la tarjeta.');
      }
    } catch (e, st) {
      debugPrint('TarjetaOpenpayWebView: error procesando mensaje de Openpay: $e\n$st\nmensajeCrudo=$mensajeCrudo');
      setState(() => _mensajeError = 'No se pudo procesar la respuesta de Openpay ($e). Intenta de nuevo.');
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
                    // Corrección (2026-09-05): antes el baseUrl era un
                    // dominio INVENTADO que no resuelve a nada real
                    // (https://tokenizar.guiasenvio.local/) — la idea
                    // original era darle "un origen normal" al SDK de
                    // Openpay.js en vez de about:blank/null, pero resultó
                    // contraproducente: el sistema antifraude/seguridad de
                    // Openpay detecta ese origen como sospechoso y bloquea
                    // la tokenización, regresando su página de advertencia
                    // ("Openpay Security" / "Unauthorized access...") en
                    // vez del JSON con el token — el SDK nunca recibe una
                    // respuesta que sepa interpretar, así que el botón se
                    // queda en "Guardando..." para siempre sin disparar ni
                    // onExito ni onError. Se usa ahora el dominio REAL de
                    // producción de la app (mismo origen que ya está en
                    // Cors:OrigenesPermitidos del backend) — sigue sin
                    // navegarse a ningún lado fuera de este HTML embebido,
                    // pero ya es un origen que Openpay reconoce como
                    // legítimo.
                    initialData: InAppWebViewInitialData(
                      data: _html!,
                      mimeType: 'text/html',
                      encoding: 'utf8',
                      baseUrl: WebUri('https://app.guiasenvio.com/'),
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

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';

import '../../core/config/app_config.dart';
import 'web_message_bridge.dart';

/// Certificación Openpay (2026-09-11): pantalla que abre el reto de 3D
/// Secure del banco (Openpay respondió 402 con `challengeUrl` — ver
/// ApiException.requiere3ds / Openpay3dsRequeridoException en el backend) en
/// un WebView.
///
/// A diferencia de TarjetaOpenpayWebView (que espera un mensaje de
/// JavaScript de la propia página que carga), aquí la página la sirve el
/// BANCO del cliente — no hay ningún bridge de JS que instalar ahí. En vez
/// de eso, se intercepta la navegación: cuando el banco termina el reto,
/// Openpay redirige el WebView a AppConfig.openpayRedirectUrl3ds (idéntica a
/// OpenpaySettings.RedirectUrlConfirmacion3ds del backend) con
/// "?id=<cargoId>" al final. En cuanto se detecta esa navegación, se cierra
/// la pantalla y se devuelve `true` — nunca se le confía a esta URL de
/// retorno el estatus final del cobro (podría manipularse del lado
/// cliente): quien llama debe volver a preguntarle a Openpay vía
/// GuiasService.confirmarPago3ds/ConfirmarPago3dsYGenerarGuiaCommand.
///
/// Regresa `true` si se detectó el retorno (el reto se completó, sea cual
/// sea el resultado real que solo Openpay conoce), o `false`/`null` si el
/// usuario cancela la pantalla antes de terminar el reto.
class Desafio3dsWebView extends StatefulWidget {
  const Desafio3dsWebView({super.key, required this.challengeUrl});

  final String challengeUrl;

  @override
  State<Desafio3dsWebView> createState() => _Desafio3dsWebViewState();

  static Future<bool?> abrir(BuildContext context, String challengeUrl) {
    return Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => Desafio3dsWebView(challengeUrl: challengeUrl)),
    );
  }
}

class _Desafio3dsWebViewState extends State<Desafio3dsWebView> {
  bool _cerrando = false;

  // Corrección (2026-09-12): en Flutter WEB, `shouldOverrideUrlLoading`/
  // `onLoadStart` de abajo NO alcanzan a interceptar la navegación real
  // (el WebView ahí es un <iframe>, sujeto a la política de mismo origen
  // del navegador mientras muestra el dominio del banco) — el WebView SÍ
  // llega a navegar de verdad hasta la URL de retorno. Por eso ahora esa
  // URL SÍ es una página real (ver web/openpay-3ds-retorno.html) que manda
  // window.postMessage al aterrizar ahí (mismo patrón ya usado en
  // TarjetaOpenpayWebView) — este bridge lo escucha. En Android/iOS/Windows
  // es un no-op (ver web_message_bridge_stub.dart) porque ahí
  // shouldOverrideUrlLoading ya resuelve todo antes de llegar a esa página.
  final _webMessageBridge = WebMessageBridge();

  @override
  void initState() {
    super.initState();
    _webMessageBridge.escuchar(_alRecibirMensajeWeb);
  }

  @override
  void dispose() {
    _webMessageBridge.detener();
    super.dispose();
  }

  void _alRecibirMensajeWeb(String mensajeJson) {
    try {
      final payload = jsonDecode(mensajeJson) as Map<String, dynamic>;
      // Filtra por 'tipo' para no reaccionar por accidente a un mensaje de
      // TarjetaOpenpayWebView (comparten el mismo bridge/mecanismo) si
      // ambas pantallas llegaran a coexistir.
      if (payload['tipo'] == 'openpay3ds') _completarSiEsRetorno();
    } catch (_) {
      // No era un mensaje nuestro — se ignora en silencio.
    }
  }

  bool _esRetornoDe3ds(WebUri? uri) {
    if (uri == null) return false;
    return uri.toString().startsWith(AppConfig.openpayRedirectUrl3ds);
  }

  void _completarSiEsRetorno() {
    if (_cerrando) return;
    _cerrando = true;
    // No se lee el "?id=" de la URL — el cargoId ya lo tiene quien abrió esta
    // pantalla (viene de ApiException.cargoId, no de aquí), y no hay que
    // confiar en nada que venga en la URL de un WebView que en este punto ya
    // navegó fuera de nuestro HTML.
    if (mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Confirmación del banco'),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(false),
        ),
      ),
      body: InAppWebView(
        initialUrlRequest: URLRequest(url: WebUri(widget.challengeUrl)),
        initialSettings: InAppWebViewSettings(
          javaScriptEnabled: true,
          useShouldOverrideUrlLoading: true,
        ),
        // Corrección (2026-09-12): esta es la intercepción real — se llama
        // ANTES de que el WebView navegue de verdad a la URL de retorno, así
        // que CANCELAMOS esa navegación aquí mismo. La URL de retorno nunca
        // existe como página real en el backend (ver
        // OpenpaySettings.RedirectUrlConfirmacion3ds), así que dejarla
        // navegar mostraba un 404 en vez de cerrar la pantalla — onLoadStart/
        // onUpdateVisitedHistory (lo que había antes) solo AVISAN que una
        // navegación ya inició, no la pueden detener.
        shouldOverrideUrlLoading: (controller, navigationAction) async {
          if (_esRetornoDe3ds(navigationAction.request.url)) {
            _completarSiEsRetorno();
            return NavigationActionPolicy.CANCEL;
          }
          return NavigationActionPolicy.ALLOW;
        },
        // Respaldo: si algún banco redirige de una forma que
        // shouldOverrideUrlLoading no alcanza a interceptar (p. ej. un
        // meta-refresh), se detecta aquí también — aunque para entonces la
        // navegación ya empezó.
        onLoadStart: (controller, uri) {
          if (_esRetornoDe3ds(uri)) _completarSiEsRetorno();
        },
      ),
    );
  }
}

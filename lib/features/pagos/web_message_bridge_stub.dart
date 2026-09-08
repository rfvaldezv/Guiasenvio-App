/// Implementación "vacía" de [WebMessageBridge] para las plataformas que
/// NO son Web (Android, iOS, macOS, Windows) — ahí no hace falta nada de
/// esto porque `flutter_inappwebview` sí soporta `addJavaScriptHandler` de
/// forma nativa (ver tarjeta_openpay_webview.dart, `_registrarCanal`). Esta
/// clase existe solo para que el `import` condicional en
/// web_message_bridge.dart tenga la misma API en ambos lados sin importar
/// `dart:html` (que no compila fuera de Web) en las otras 4 plataformas.
///
/// Ver web_message_bridge_web.dart para la implementación real.
class WebMessageBridge {
  void escuchar(void Function(String mensajeJson) alRecibirMensaje) {}

  void detener() {}
}

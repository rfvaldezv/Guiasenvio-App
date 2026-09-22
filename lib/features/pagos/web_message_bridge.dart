/// Punto de entrada único para [WebMessageBridge] — resuelto en tiempo de
/// compilación según la plataforma (patrón estándar de "conditional
/// import/export" de Dart): en Web usa la implementación real basada en
/// `window.postMessage` (`dart:html`, disponible solo ahí); en las demás
/// plataformas (Android/iOS/macOS/Windows, todas con `dart:io`) usa la
/// implementación vacía, porque ahí `flutter_inappwebview` ya resuelve
/// esto por su cuenta. Ver web_message_bridge_web.dart para el porqué de
/// todo esto.
library;

export 'web_message_bridge_stub.dart'
    if (dart.library.html) 'web_message_bridge_web.dart';

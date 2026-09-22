import 'dart:convert';
// ignore_for_file: deprecated_member_use, avoid_web_libraries_in_flutter
// `dart:html` es la única API que expone `window.postMessage`/'message'
// tal como esta clase los necesita (ver el porqué abajo). Migrar a
// `package:web` + `dart:js_interop` es una API distinta (JS interop) que
// habría que probar en un build Web real antes de tocar este flujo de
// pagos (Openpay) — se deja pendiente a propósito, no es un descuido.
import 'dart:html' as html;

/// Corrección (2026-09-05): investigando por qué la tarjeta se quedaba
/// pegada en "Guardando..." SOLO en Flutter Web (Android/iOS/macOS/Windows
/// sí funcionaban) se confirmó, en la documentación oficial del paquete,
/// que `flutter_inappwebview` no soporta NINGUNO de sus 3 mecanismos de
/// comunicación JS→Dart (Javascript Handlers, Web Message Channels, Web
/// Message Listeners) en la plataforma Web — su propia tabla de
/// plataformas soportadas solo lista Android/iOS/macOS/Windows para los
/// tres. Por eso `addJavaScriptHandler`/`callHandler` nunca entregaba nada
/// en Web (nunca se veía el debugPrint de diagnóstico en
/// `_alRecibirMensaje`), aunque Openpay sí hubiera generado el token
/// correctamente del otro lado (confirmado con un 201 en la pestaña
/// Network).
///
/// Esta clase evita depender del plugin para ese último tramo en Web:
/// usa `window.postMessage`, el mecanismo NATIVO de cualquier navegador
/// para que un <iframe> hijo avise algo a la ventana que lo contiene (ver
/// `window.parent.postMessage(...)` en tokenizar_tarjeta.html) — no
/// depende de qué plugin haya creado ese iframe, así que funciona sin
/// importar cómo `flutter_inappwebview` arme internamente el WebView en
/// Web.
class WebMessageBridge {
  void Function(html.Event)? _listener;

  void escuchar(void Function(String mensajeJson) alRecibirMensaje) {
    detener();
    void listener(html.Event evento) {
      final datos = (evento as html.MessageEvent).data;
      if (datos is! String) return;
      // Filtra cualquier otro `postMessage` que no sea el nuestro (pueden
      // llegar mensajes de extensiones del navegador o de otro código de
      // la propia página) — solo se reenvía si decodifica a un objeto JSON
      // con la forma que manda tokenizar_tarjeta.html (siempre trae la
      // llave 'ok').
      try {
        final decodificado = jsonDecode(datos);
        if (decodificado is Map && decodificado.containsKey('ok')) {
          alRecibirMensaje(datos);
        }
      } catch (_) {
        // No era un mensaje nuestro (no es JSON, o no tiene la forma
        // esperada) — se ignora en silencio, no es un error real.
      }
    }

    _listener = listener;
    html.window.addEventListener('message', listener);
  }

  void detener() {
    final listener = _listener;
    if (listener != null) {
      html.window.removeEventListener('message', listener);
      _listener = null;
    }
  }
}

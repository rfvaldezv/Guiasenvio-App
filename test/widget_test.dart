// Smoke test: la app (GuiasEnvioApp, en lib/main.dart) debe poder montar su
// primer frame sin lanzar ninguna excepción. No afirma nada sobre pantallas
// concretas porque la ruta inicial depende de sesión persistida (secure
// storage) / GoRouter, que no se simula aquí — solo confirma que el árbol de
// widgets (incluyendo el ProviderScope de Riverpod que main.dart siempre usa)
// construye limpio.

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guias_envio_app/main.dart';

void main() {
  testWidgets('GuiasEnvioApp arranca sin lanzar excepciones', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(child: GuiasEnvioApp()));
    await tester.pump();

    expect(tester.takeException(), isNull);
  });
}

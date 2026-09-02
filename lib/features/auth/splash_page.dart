import 'package:flutter/material.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_theme.dart';

/// Pantalla que se muestra mientras `AuthController` restaura (o no) la
/// sesión guardada en el arranque de la app. Existe solo para que el router
/// nunca intente construir una pantalla protegida (como el Cotizador) antes
/// de saber si hay sesión — evita el crash de "null check operator used on a
/// null value" que ocurría al leer el usuario actual demasiado pronto.
class SplashPage extends StatelessWidget {
  const SplashPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.colorFondoSplash,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Image.asset(AppConfig.logoSplashAsset, width: 220),
            const SizedBox(height: 32),
            const CircularProgressIndicator(color: Colors.white),
          ],
        ),
      ),
    );
  }
}

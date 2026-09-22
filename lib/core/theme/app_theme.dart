import 'package:flutter/material.dart';

/// Tema visual de la app. Colores tomados directo del "Color Palette" oficial
/// de la marca GuíasEnvío.com que compartió el cliente (navy, azul, naranja,
/// gris neutro), muestreados a pixel de esa tarjeta de marca.
class AppTheme {
  const AppTheme._();

  /// Navy actualizado (2026-09-15) a pedido del cliente: el anterior
  /// (#373C73) se sentía "pálido"; este se muestreó a pixel de la tarjeta
  /// de marca navy que envió. `ColorScheme.fromSeed` fija el tono del rol
  /// "primary" a un valor canónico (no usa el seed tal cual), así que en
  /// [claro] se fuerza con `.copyWith` para que el AppBar/botones muestren
  /// este navy exacto y no una versión más clara derivada del algoritmo.
  static const Color colorPrimario = Color(0xFF000F49); // navy oficial de marca
  static const Color colorAcento = Color(0xFFF5B55A); // naranja oficial de marca
  static const Color colorIcono = Color(0xFF51A6D4); // azul oficial de marca
  static const Color colorNeutro = Color(0xFF8C8E96); // gris oficial de marca

  /// Navy exacto del fondo del splash oficial (assets/images/splash_logo_on_navy.png)
  /// — puede diferir un poco del navy de [colorPrimario]; se usa tal cual para
  /// que el recorte del logo pegue sin borde visible contra ese fondo.
  static const Color colorFondoSplash = Color(0xFF2B3865);

  /// Degradado "hero" oscuro para el login (y cualquier otra pantalla que
  /// quiera el mismo tratamiento) — recalculado (2026-09-15) en proporción
  /// al nuevo [colorPrimario]: arranca en el navy de marca y se profundiza
  /// hasta casi negro, con resplandores naranja/azul de marca encima.
  static const Color colorFondoHeroInicio = Color(0xFF000F49);
  static const Color colorFondoHeroMedio = Color(0xFF000B34);
  static const Color colorFondoHeroFin = Color(0xFF000828);
  static const Color colorGlowNaranja = Color(0xFFF6A94A);
  static const Color colorGlowAzul = Color(0xFF4D9FD6);

  static ThemeData get claro {
    final ColorScheme esquema = ColorScheme.fromSeed(
      seedColor: colorPrimario,
      secondary: colorAcento,
      brightness: Brightness.light,
    ).copyWith(
      // Sin este copyWith, Material 3 no usaría el navy exacto de marca en
      // el rol "primary" (ver comentario en colorPrimario arriba) — con él,
      // el AppBar, botones y demás superficies "primary" sí muestran el
      // navy nuevo tal cual lo aprobó el cliente.
      primary: colorPrimario,
      onPrimary: Colors.white,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: esquema,
      scaffoldBackgroundColor: const Color(0xFFF5F7FA),
      appBarTheme: AppBarTheme(
        backgroundColor: esquema.primary,
        foregroundColor: Colors.white,
        elevation: 0,
        centerTitle: false,
      ),
      inputDecorationTheme: const InputDecorationTheme(
        border: OutlineInputBorder(),
        isDense: true,
        contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 1,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.symmetric(vertical: 8),
      ),
      navigationDrawerTheme: const NavigationDrawerThemeData(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
      ),
    );
  }

  static ThemeData get oscuro {
    final ColorScheme esquema = ColorScheme.fromSeed(
      seedColor: colorPrimario,
      secondary: colorAcento,
      brightness: Brightness.dark,
    );
    return ThemeData(useMaterial3: true, colorScheme: esquema);
  }
}

/// Colores de estado reutilizados en tablas y "badges" (cotizaciones, guías,
/// comisiones, facturas, conciliaciones) — equivalentes a las clases
/// .badge-* del frontend React original.
class EstadoColores {
  const EstadoColores._();

  static const Map<String, Color> fondos = {
    'Pendiente': Color(0xFFFFF4CC),
    'EnRevision': Color(0xFFFFE0B2),
    'Aceptada': Color(0xFFD9F2D9),
    'Autorizada': Color(0xFFD9F2D9),
    'Emitida': Color(0xFFD6E9FF),
    'Activo': Color(0xFFD9F2D9),
    'Activa': Color(0xFFD9F2D9),
    'Pagada': Color(0xFFD9F2D9),
    'Conciliada': Color(0xFFD9F2D9),
    'ConDiferencias': Color(0xFFF8D7DA),
    'Rechazada': Color(0xFFF8D7DA),
    'Cancelada': Color(0xFFF8D7DA),
    'Expirada': Color(0xFFE2E3E5),
    'Excepcion': Color(0xFFF8D7DA),
  };

  static const Map<String, Color> textos = {
    'Pendiente': Color(0xFF7A5B00),
    'EnRevision': Color(0xFF8A4B00),
    'Aceptada': Color(0xFF1B5E20),
    'Autorizada': Color(0xFF1B5E20),
    'Emitida': Color(0xFF0D47A1),
    'Activo': Color(0xFF1B5E20),
    'Activa': Color(0xFF1B5E20),
    'Pagada': Color(0xFF1B5E20),
    'Conciliada': Color(0xFF1B5E20),
    'ConDiferencias': Color(0xFF842029),
    'Rechazada': Color(0xFF842029),
    'Cancelada': Color(0xFF842029),
    'Expirada': Color(0xFF41464B),
    'Excepcion': Color(0xFF842029),
  };

  static Color fondoPara(String estado) => fondos[estado] ?? const Color(0xFFE2E3E5);
  static Color textoPara(String estado) => textos[estado] ?? const Color(0xFF41464B);
}

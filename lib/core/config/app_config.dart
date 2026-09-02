/// Configuración de entorno. La URL base de la Api se define en tiempo de
/// build/ejecución con --dart-define, para no tener que tocar código al
/// cambiar de máquina o de ambiente (dev/prod), igual que en los otros
/// proyectos (FutLiga usa el mismo patrón con --dart-define=PRODUCTION=true).
///
/// Valor por defecto pensado para correr la Api en local con
/// `dotnet run --project src/GuiasEnvio.Api` (perfil http, puerto 5145):
/// - Emulador Android: 10.0.2.2 es el alias del "localhost" de la máquina host.
/// - Simulador iOS / Flutter Web / Windows/desktop: usa localhost directamente.
/// - Dispositivo físico: usa la IP de tu máquina en la red local.
///
/// Ejemplos:
///   flutter run --dart-define=API_BASE_URL=http://localhost:5145/api
///   flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:5145/api
class AppConfig {
  const AppConfig._();

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:5145/api',
  );

  /// Nombre visible de la app (AppBar, splash, etc.) — marca oficial
  /// "GuíasEnvío.com" (logo entregado, dominio ya adquirido; producción
  /// quedaría en app.guiasenvio.com).
  static const String nombreApp = 'GuíasEnvío';

  static const String eslogan = 'Simplifica tus envíos en un clic';

  static const String logoCompletoAsset = 'assets/images/logo_full.png';
  static const String logoIconoAsset = 'assets/images/logo_icon_square.png';
  static const String logoSplashAsset = 'assets/images/splash_logo_on_navy.png';
  static const String patronFondoAsset = 'assets/images/background_pattern.jpg';

  /// Merchant id y llave PÚBLICA de Openpay (esquema PagoInmediato, ver
  /// README) — a diferencia de la llave privada (que solo vive en el
  /// backend, OpenpaySettings/appsettings), la pública está diseñada por
  /// Openpay para exponerse del lado del cliente: es la que usa
  /// Openpay.js dentro del WebView de captura de tarjeta (ver
  /// tarjeta_openpay_webview.dart) para tokenizar directo contra sus
  /// servidores. Igual que API_BASE_URL, se definen en tiempo de
  /// build/ejecución para no tener que tocar código al cambiar de
  /// ambiente:
  ///   flutter run --dart-define=OPENPAY_MERCHANT_ID=tu-merchant-id --dart-define=OPENPAY_LLAVE_PUBLICA=tu-llave-publica
  /// Los valores por defecto son placeholders — sin definirlos, el WebView
  /// de tarjeta va a fallar con un error de autenticación de Openpay (no
  /// de la app), igual que si el backend no tiene su sección "Openpay"
  /// llena en appsettings.
  static const String openpayMerchantId = String.fromEnvironment(
    'OPENPAY_MERCHANT_ID',
    defaultValue: 'CAMBIA-ESTO-merchant-id-openpay',
  );

  static const String openpayLlavePublica = String.fromEnvironment(
    'OPENPAY_LLAVE_PUBLICA',
    defaultValue: 'CAMBIA-ESTO-llave-publica-openpay',
  );

  /// true = sandbox (pruebas), false = producción — debe coincidir con
  /// Openpay.ModoPrueba del lado del backend (appsettings), o un cargo
  /// hecho en el modo equivocado no va a encontrar la tarjeta/cliente.
  static const bool openpaySandbox = bool.fromEnvironment('OPENPAY_SANDBOX', defaultValue: true);
}

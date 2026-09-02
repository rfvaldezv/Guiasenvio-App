/// Espejo de FormatoEstadoCuenta (Application) — formato en el que se puede
/// descargar el estado de cuenta (crédito o prepago, ver
/// DescargarEstadoCuentaQuery). El cliente pidió que las DOS opciones estén
/// disponibles (CSV/Excel y PDF con diseño), no solo una.
enum FormatoEstadoCuenta { csv, pdf }

extension FormatoEstadoCuentaQuery on FormatoEstadoCuenta {
  /// Valor tal cual lo espera el query string del endpoint de descarga
  /// (?formato=Csv|Pdf) — ASP.NET Core acepta el nombre del enum de .NET.
  String get valorQuery => switch (this) {
        FormatoEstadoCuenta.csv => 'Csv',
        FormatoEstadoCuenta.pdf => 'Pdf',
      };

  String get etiqueta => switch (this) {
        FormatoEstadoCuenta.csv => 'CSV / Excel',
        FormatoEstadoCuenta.pdf => 'PDF con diseño',
      };
}

/// Medio por el que entró el dinero de un abono/recarga — espejo de
/// FormaPago en el backend. Solo aplica a movimientos de tipo
/// Abono/Recarga (dinero ya recibido); un Cargo/Consumo no la tiene.
enum FormaPago { efectivo, transferencia, deposito, tarjeta, oxxo, otro }

FormaPago formaPagoFromJson(String valor) => switch (valor) {
      'Efectivo' => FormaPago.efectivo,
      'Transferencia' => FormaPago.transferencia,
      'Deposito' => FormaPago.deposito,
      'Tarjeta' => FormaPago.tarjeta,
      'Oxxo' => FormaPago.oxxo,
      'Otro' => FormaPago.otro,
      _ => throw ArgumentError('FormaPago desconocida: $valor'),
    };

extension FormaPagoJson on FormaPago {
  String toJson() => switch (this) {
        FormaPago.efectivo => 'Efectivo',
        FormaPago.transferencia => 'Transferencia',
        FormaPago.deposito => 'Deposito',
        FormaPago.tarjeta => 'Tarjeta',
        FormaPago.oxxo => 'Oxxo',
        FormaPago.otro => 'Otro',
      };

  String get etiqueta => switch (this) {
        FormaPago.efectivo => 'Efectivo',
        FormaPago.transferencia => 'Transferencia',
        FormaPago.deposito => 'Depósito',
        FormaPago.tarjeta => 'Tarjeta',
        FormaPago.oxxo => 'OXXO / tienda de conveniencia',
        FormaPago.otro => 'Otro',
      };
}

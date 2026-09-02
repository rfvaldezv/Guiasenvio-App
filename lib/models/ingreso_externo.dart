/// Medio por el que llegó un ingreso que NO pasó por la pasarela
/// (Openpay/PagoInmediato) — ver MedioIngresoExterno en el backend.
enum MedioIngresoExterno { transferencia, deposito, cheque, efectivo, otro }

MedioIngresoExterno medioIngresoExternoFromJson(String valor) => switch (valor) {
      'Transferencia' => MedioIngresoExterno.transferencia,
      'Deposito' => MedioIngresoExterno.deposito,
      'Cheque' => MedioIngresoExterno.cheque,
      'Efectivo' => MedioIngresoExterno.efectivo,
      'Otro' => MedioIngresoExterno.otro,
      _ => throw ArgumentError('MedioIngresoExterno desconocido: $valor'),
    };

extension MedioIngresoExternoJson on MedioIngresoExterno {
  String toJson() => switch (this) {
        MedioIngresoExterno.transferencia => 'Transferencia',
        MedioIngresoExterno.deposito => 'Deposito',
        MedioIngresoExterno.cheque => 'Cheque',
        MedioIngresoExterno.efectivo => 'Efectivo',
        MedioIngresoExterno.otro => 'Otro',
      };

  String get etiqueta => switch (this) {
        MedioIngresoExterno.transferencia => 'Transferencia',
        MedioIngresoExterno.deposito => 'Depósito',
        MedioIngresoExterno.cheque => 'Cheque',
        MedioIngresoExterno.efectivo => 'Efectivo',
        MedioIngresoExterno.otro => 'Otro',
      };
}

/// Registro/auditoría de que un dinero llegó por un medio distinto a la
/// pasarela de la app — al registrarse dispara el abono/recarga
/// correspondiente sobre la cuenta corriente o prepago del cliente (ver
/// RegistrarIngresoExternoCommand en el backend). Es un hecho ya ocurrido,
/// no tiene estado que cambie después. Espejo de IngresoExternoDto.
class IngresoExternoDto {
  const IngresoExternoDto({
    required this.id,
    required this.clienteFinalId,
    required this.monto,
    required this.fechaIngreso,
    required this.medioPago,
    required this.referencia,
    required this.registradoPorUsuarioId,
    required this.comentario,
  });

  final String id;
  final String clienteFinalId;
  final double monto;
  final DateTime fechaIngreso;
  final MedioIngresoExterno medioPago;

  /// Folio bancario u otra referencia del depósito/transferencia, cuando aplica.
  final String? referencia;
  final String registradoPorUsuarioId;
  final String? comentario;

  factory IngresoExternoDto.fromJson(Map<String, dynamic> json) => IngresoExternoDto(
        id: json['id'] as String,
        clienteFinalId: json['clienteFinalId'] as String,
        monto: (json['monto'] as num).toDouble(),
        fechaIngreso: DateTime.parse(json['fechaIngreso'] as String),
        medioPago: medioIngresoExternoFromJson(json['medioPago'] as String),
        referencia: json['referencia'] as String?,
        registradoPorUsuarioId: json['registradoPorUsuarioId'] as String,
        comentario: json['comentario'] as String?,
      );
}

/// Importación de guías históricas (generadas fuera de la app) — ver
/// HistoricoGuiasController / ImportarHistoricoGuiasCommand en el backend.
library;

import 'dart:convert';
import 'dart:typed_data';

double _d(dynamic v) => (v as num?)?.toDouble() ?? 0;
double? _dn(dynamic v) => (v as num?)?.toDouble();
DateTime? _f(dynamic v) => v == null ? null : DateTime.parse(v as String);

class ResumenImportacionHistoricaDto {
  const ResumenImportacionHistoricaDto({
    required this.totalFilas,
    required this.filasValidas,
    required this.filasConError,
    required this.clientesExistentes,
    required this.clientesNuevos,
    required this.guiasPendientesDePago,
    required this.montoPorCobrar,
    required this.costoTotal,
    required this.ventaTotal,
    required this.utilidad,
    required this.fechaDesde,
    required this.fechaHasta,
    required this.preciosIncluianIva,
    required this.tasaIva,
  });

  final int totalFilas;
  final int filasValidas;
  final int filasConError;
  final int clientesExistentes;
  final int clientesNuevos;
  final int guiasPendientesDePago;
  final double montoPorCobrar;
  final double costoTotal;
  final double ventaTotal;
  final double utilidad;

  /// Fechas locales (sin zona) tal como venían en el archivo.
  final DateTime? fechaDesde;
  final DateTime? fechaHasta;
  final bool preciosIncluianIva;
  final double tasaIva;

  factory ResumenImportacionHistoricaDto.fromJson(Map<String, dynamic> j) => ResumenImportacionHistoricaDto(
        totalFilas: j['totalFilas'] as int,
        filasValidas: j['filasValidas'] as int,
        filasConError: j['filasConError'] as int,
        clientesExistentes: j['clientesExistentes'] as int,
        clientesNuevos: j['clientesNuevos'] as int,
        guiasPendientesDePago: j['guiasPendientesDePago'] as int,
        montoPorCobrar: _d(j['montoPorCobrar']),
        costoTotal: _d(j['costoTotal']),
        ventaTotal: _d(j['ventaTotal']),
        utilidad: _d(j['utilidad']),
        fechaDesde: _f(j['fechaDesde']),
        fechaHasta: _f(j['fechaHasta']),
        preciosIncluianIva: j['preciosIncluianIva'] as bool? ?? false,
        tasaIva: _d(j['tasaIva']),
      );
}

class ResultadoFilaHistoricoDto {
  const ResultadoFilaHistoricoDto({
    required this.numeroFila,
    required this.valida,
    required this.numeroGuia,
    required this.cliente,
    required this.clienteNuevo,
    required this.precioSinIva,
    required this.generaCargo,
    required this.observaciones,
  });

  final int numeroFila;
  final bool valida;
  final String? numeroGuia;
  final String? cliente;
  final bool clienteNuevo;
  final double? precioSinIva;
  final bool generaCargo;
  final String? observaciones;

  factory ResultadoFilaHistoricoDto.fromJson(Map<String, dynamic> j) => ResultadoFilaHistoricoDto(
        numeroFila: j['numeroFila'] as int,
        valida: j['valida'] as bool,
        numeroGuia: j['numeroGuia'] as String?,
        cliente: j['cliente'] as String?,
        clienteNuevo: j['clienteNuevo'] as bool? ?? false,
        precioSinIva: _dn(j['precioSinIva']),
        generaCargo: j['generaCargo'] as bool? ?? false,
        observaciones: j['observaciones'] as String?,
      );
}

class ClienteNuevoHistoricoDto {
  const ClienteNuevoHistoricoDto({
    required this.razonSocial,
    required this.rfc,
    required this.email,
    required this.vendedor,
    required this.segmento,
    required this.guias,
  });

  final String razonSocial;
  final String? rfc;
  final String email;
  final String vendedor;
  final String segmento;
  final int guias;

  bool get correoProvisional => email.startsWith('sin-correo+');

  factory ClienteNuevoHistoricoDto.fromJson(Map<String, dynamic> j) => ClienteNuevoHistoricoDto(
        razonSocial: j['razonSocial'] as String,
        rfc: j['rfc'] as String?,
        email: j['email'] as String,
        vendedor: j['vendedor'] as String,
        segmento: j['segmento'] as String,
        guias: j['guias'] as int,
      );
}

class ResultadoImportacionHistoricaDto {
  const ResultadoImportacionHistoricaDto({
    required this.importado,
    required this.importacionId,
    required this.resumen,
    required this.filas,
    required this.clientesNuevos,
    required this.archivo,
    required this.nombreArchivo,
  });

  final bool importado;
  final String? importacionId;
  final ResumenImportacionHistoricaDto resumen;
  final List<ResultadoFilaHistoricoDto> filas;
  final List<ClienteNuevoHistoricoDto> clientesNuevos;
  final Uint8List archivo;
  final String nombreArchivo;

  factory ResultadoImportacionHistoricaDto.fromJson(Map<String, dynamic> j) => ResultadoImportacionHistoricaDto(
        importado: j['importado'] as bool,
        importacionId: j['importacionId'] as String?,
        resumen: ResumenImportacionHistoricaDto.fromJson(j['resumen'] as Map<String, dynamic>),
        filas: (j['filas'] as List<dynamic>).map((e) => ResultadoFilaHistoricoDto.fromJson(e as Map<String, dynamic>)).toList(),
        clientesNuevos: (j['clientesNuevos'] as List<dynamic>)
            .map((e) => ClienteNuevoHistoricoDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        archivo: base64Decode(j['archivoBase64'] as String),
        nombreArchivo: j['nombreArchivo'] as String,
      );
}

class ImportacionGuiasDto {
  const ImportacionGuiasDto({
    required this.id,
    required this.fecha,
    required this.nombreArchivo,
    required this.usuario,
    required this.totalGuias,
    required this.clientesCreados,
    required this.guiasConCargo,
    required this.montoCargado,
    required this.ventaTotal,
    required this.fechaGuiaDesde,
    required this.fechaGuiaHasta,
  });

  final String id;
  final DateTime fecha;
  final String nombreArchivo;
  final String usuario;
  final int totalGuias;
  final int clientesCreados;
  final int guiasConCargo;
  final double montoCargado;
  final double ventaTotal;
  final DateTime? fechaGuiaDesde;
  final DateTime? fechaGuiaHasta;

  factory ImportacionGuiasDto.fromJson(Map<String, dynamic> j) => ImportacionGuiasDto(
        id: j['id'] as String,
        fecha: DateTime.parse(j['fecha'] as String),
        nombreArchivo: j['nombreArchivo'] as String,
        usuario: j['usuario'] as String,
        totalGuias: j['totalGuias'] as int,
        clientesCreados: j['clientesCreados'] as int,
        guiasConCargo: j['guiasConCargo'] as int,
        montoCargado: _d(j['montoCargado']),
        ventaTotal: _d(j['ventaTotal']),
        fechaGuiaDesde: _f(j['fechaGuiaDesde']),
        fechaGuiaHasta: _f(j['fechaGuiaHasta']),
      );
}

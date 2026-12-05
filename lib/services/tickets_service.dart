import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/network/api_exception.dart';
import '../core/network/dio_client.dart';
import '../models/ticket.dart';
import '../models/ticket_categoria.dart';
import '../models/ticket_comentario.dart';

/// Cliente de TicketsController: creación, listado, detalle, comentarios,
/// cambio de estatus y catálogo de categorías. Mismo patrón que el resto
/// de los servicios del proyecto (Dio inyectado + mapearErrorDio).
///
/// El backend toma el usuario autenticado del JWT — nunca se manda en el
/// cuerpo de la request. Los filtros del scope piramidal (mío / de un
/// subordinado / de varios / de todo el equipo) se manejan con query
/// params en [listarMisTickets] y [listarTicketsEquipo].
class TicketsService {
  TicketsService(this._dio);
  final Dio _dio;

  // ─── Tickets ───────────────────────────────────────────────────────

  /// Crea un ticket. El backend genera el número de ticket y toma el
  /// creador del JWT.
  Future<TicketDto> crear({
    required String categoriaId,
    required String guiaId,
    required String titulo,
    required String descripcion,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/tickets',
        data: {
          'categoriaId': categoriaId,
          'guiaId': guiaId,
          'titulo': titulo,
          'descripcion': descripcion,
        },
      );
      return TicketDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Lista los tickets creados por el usuario autenticado.
  Future<List<TicketDto>> listarMisTickets({
    TicketEstatus? estatus,
    String? categoriaId,
    DateTime? fechaDesde,
    DateTime? fechaHasta,
    bool incluirCerrados = false,
  }) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/tickets/mios',
        queryParameters: {
          if (estatus != null) 'estatus': estatus.toJson(),
          if (categoriaId != null) 'categoriaId': categoriaId,
          if (fechaDesde != null) 'fechaDesde': fechaDesde.toIso8601String(),
          if (fechaHasta != null) 'fechaHasta': fechaHasta.toIso8601String(),
          'incluirCerrados': incluirCerrados,
        },
      );
      return respuesta.data!.map((e) => TicketDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Lista los tickets del usuario + todo su equipo (piramidal).
  /// Opcionalmente filtra a un subordinado específico o a varios.
  Future<List<TicketDto>> listarTicketsEquipo({
    TicketEstatus? estatus,
    String? categoriaId,
    DateTime? fechaDesde,
    DateTime? fechaHasta,
    bool incluirCerrados = false,
    String? subordinadoId,
    List<String>? subordinadoIds,
  }) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/tickets/equipo',
        queryParameters: {
          if (estatus != null) 'estatus': estatus.toJson(),
          if (categoriaId != null) 'categoriaId': categoriaId,
          if (fechaDesde != null) 'fechaDesde': fechaDesde.toIso8601String(),
          if (fechaHasta != null) 'fechaHasta': fechaHasta.toIso8601String(),
          'incluirCerrados': incluirCerrados,
          if (subordinadoId != null) 'subordinadoId': subordinadoId,
          if (subordinadoIds != null) 'subordinadoIds': subordinadoIds,
        },
      );
      return respuesta.data!.map((e) => TicketDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Lista TODOS los tickets (Soporte/Admin).
  Future<List<TicketDto>> listarTodos({
    TicketEstatus? estatus,
    String? categoriaId,
    SensibilidadTicket? sensibilidad,
    DateTime? fechaDesde,
    DateTime? fechaHasta,
    String? busqueda,
  }) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/tickets',
        queryParameters: {
          if (estatus != null) 'estatus': estatus.toJson(),
          if (categoriaId != null) 'categoriaId': categoriaId,
          if (sensibilidad != null) 'sensibilidad': sensibilidad.toJson(),
          if (fechaDesde != null) 'fechaDesde': fechaDesde.toIso8601String(),
          if (fechaHasta != null) 'fechaHasta': fechaHasta.toIso8601String(),
          if (busqueda != null && busqueda.isNotEmpty) 'busqueda': busqueda,
        },
      );
      return respuesta.data!.map((e) => TicketDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Lista los tickets asociados a una guía específica. Se usa desde
  /// "Mis guías" para saber si la guía ya tiene un ticket abierto.
  Future<List<TicketDto>> listarPorGuia(String guiaId) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>('/tickets/por-guia/$guiaId');
      return respuesta.data!.map((e) => TicketDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Detalle del ticket (incluye bitácora de comentarios).
  Future<TicketDto> obtener(String id) async {
    try {
      final respuesta = await _dio.get<Map<String, dynamic>>('/tickets/$id');
      return TicketDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Agrega un comentario. El backend valida que solo Soporte/Admin puedan
  /// agregar comentarios internos (`esInterno = true`).
  Future<TicketComentarioDto> agregarComentario({
    required String ticketId,
    required String mensaje,
    bool esInterno = false,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/tickets/$ticketId/comentarios',
        data: {
          'mensaje': mensaje,
          'esInterno': esInterno,
        },
      );
      return TicketComentarioDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Cambia el estatus del ticket. Solo Soporte/Admin (validado en backend).
  Future<TicketDto> cambiarEstatus({
    required String ticketId,
    required TicketEstatus nuevoEstatus,
    String? comentario,
  }) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/tickets/$ticketId/estatus',
        data: {
          'nuevoEstatus': nuevoEstatus.toJson(),
          if (comentario != null && comentario.isNotEmpty) 'comentario': comentario,
        },
      );
      return TicketDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Cancela un ticket. El creador puede cancelarlo si está Abierto;
  /// Soporte/Admin pueden cancelarlo en cualquier momento (salvo si ya
  /// está Cerrado).
  Future<TicketDto> cancelar({
    required String ticketId,
    String? motivo,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/tickets/$ticketId/cancelar',
        data: {if (motivo != null && motivo.isNotEmpty) 'motivo': motivo},
      );
      return TicketDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  // ─── Categorías ────────────────────────────────────────────────────

  /// Lista el catálogo de categorías. Por default solo las activas.
  Future<List<TicketCategoriaDto>> listarCategorias({bool soloActivas = true}) async {
    try {
      final respuesta = await _dio.get<List<dynamic>>(
        '/tickets/categorias',
        queryParameters: {'soloActivas': soloActivas},
      );
      return respuesta.data!.map((e) => TicketCategoriaDto.fromJson(e as Map<String, dynamic>)).toList();
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Crea una categoría (solo Administrador).
  Future<TicketCategoriaDto> crearCategoria({
    required String nombre,
    required SensibilidadTicket sensibilidad,
    required int orden,
    String? descripcion,
  }) async {
    try {
      final respuesta = await _dio.post<Map<String, dynamic>>(
        '/tickets/categorias',
        data: {
          'nombre': nombre,
          'sensibilidad': sensibilidad.toJson(),
          'orden': orden,
          if (descripcion != null && descripcion.isNotEmpty) 'descripcion': descripcion,
        },
      );
      return TicketCategoriaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Actualiza una categoría (solo Administrador).
  Future<TicketCategoriaDto> actualizarCategoria({
    required String id,
    required String nombre,
    required SensibilidadTicket sensibilidad,
    required int orden,
    String? descripcion,
  }) async {
    try {
      final respuesta = await _dio.put<Map<String, dynamic>>(
        '/tickets/categorias/$id',
        data: {
          'nombre': nombre,
          'sensibilidad': sensibilidad.toJson(),
          'orden': orden,
          if (descripcion != null && descripcion.isNotEmpty) 'descripcion': descripcion,
        },
      );
      return TicketCategoriaDto.fromJson(respuesta.data!);
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }

  /// Desactiva una categoría (solo Administrador).
  Future<void> desactivarCategoria(String id) async {
    try {
      await _dio.delete('/tickets/categorias/$id');
    } on DioException catch (e) {
      throw mapearErrorDio(e);
    }
  }
}

final ticketsServiceProvider = Provider<TicketsService>((ref) => TicketsService(ref.watch(dioClientProvider).dio));

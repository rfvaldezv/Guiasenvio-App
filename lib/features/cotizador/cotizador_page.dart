import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/cotizacion.dart';
import '../../models/guia.dart';
import '../../models/opcion_cotizacion.dart';
import '../../models/segmento_comercial.dart';
import '../../models/usuario.dart';
import '../../services/clientes_service.dart';
import '../../services/cotizaciones_service.dart';
import '../../services/guias_service.dart';
import '../../services/segmentos_comerciales_service.dart';
import '../../services/usuarios_service.dart';
import '../guias/pdf_guia_page.dart';
import '../pagos/desafio_3ds_webview.dart';
import '../pagos/editar_cliente_dialog.dart';
import '../pagos/gestionar_metodo_pago_page.dart';
import '../pagos/tarjeta_openpay_webview.dart';

enum _PasoCotizador { formulario, opciones, formularioGuia, confirmada }

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y, HH:mm', 'es_MX');

/// Flujo completo del cotizador: elegir cliente/paquetería-cuenta, origen y
/// destino, peso/dimensiones → cotizar (no vinculante) → aceptar o rechazar
/// → si se acepta, capturar remitente/destinatario y generar la guía real →
/// confirmación con número de guía.
///
/// Bloqueo anti-fraude (2026-10-05): un Invitado solo puede cotizar; al
/// llegar al paso de generar la guía se le muestra una tarjeta invitándolo
/// a registrarse. El backend también lo bloquea (defensa en profundidad).
class CotizadorPage extends ConsumerStatefulWidget {
  const CotizadorPage({super.key});

  @override
  ConsumerState<CotizadorPage> createState() => _CotizadorPageState();
}

class _CotizadorPageState extends ConsumerState<CotizadorPage> {
  final _formKeyCotizacion = GlobalKey<FormState>();
  final _formKeyGuia = GlobalKey<FormState>();

  final _origenController = TextEditingController();
  final _destinoController = TextEditingController();
  final _pesoController = TextEditingController();
  final _largoController = TextEditingController();
  final _anchoController = TextEditingController();
  final _altoController = TextEditingController();

  final _remitenteNombreController = TextEditingController();
  final _remitenteDireccionController = TextEditingController();
  final _remitenteNumeroExteriorController = TextEditingController();
  final _remitenteNumeroInteriorController = TextEditingController();
  final _remitenteColoniaController = TextEditingController();
  final _remitenteCiudadController = TextEditingController();
  final _remitenteEstadoController = TextEditingController();
  final _remitenteTelefonoController = TextEditingController();
  final _remitenteEmailController = TextEditingController();
  final _destinatarioNombreController = TextEditingController();
  final _destinatarioDireccionController = TextEditingController();
  final _destinatarioNumeroExteriorController = TextEditingController();
  final _destinatarioNumeroInteriorController = TextEditingController();
  final _destinatarioColoniaController = TextEditingController();
  final _destinatarioCiudadController = TextEditingController();
  final _destinatarioEstadoController = TextEditingController();
  final _destinatarioTelefonoController = TextEditingController();
  final _destinatarioEmailController = TextEditingController();
  final _contenidoController = TextEditingController();
  final _valorDeclaradoController = TextEditingController();

  /// Precio de venta capturado a mano (opcional, sin IVA) — debe ser mayor
  /// o igual al sugerido; el backend lo vuelve a validar al aceptar contra el
  /// precio del segmento real del cliente (ver AceptarCotizacionCommand).
  final _precioManualController = TextEditingController();

  _PasoCotizador _paso = _PasoCotizador.formulario;
  bool _cargandoDatosIniciales = true;
  bool _cargandoAccion = false;

  /// Clave (ver [_claveOpcion]) de la opción que se está procesando ahora
  /// mismo (mientras se llama a _elegirOpcion) — permite mostrar
  /// "Procesando..." solo en la tarjeta que el usuario tocó, en vez de
  /// dejarlo con duda sobre qué opción eligió mientras dura la llamada real
  /// a la paquetería. Ya no basta con cuentaId solo: desde que un agregador
  /// multi-paquetería (Manuable) puede devolver varias opciones para la
  /// MISMA cuenta (una por paqueteriaReal), dos tarjetas distintas pueden
  /// compartir cuentaId.
  String? _claveOpcionProcesando;
  String? _mensajeError;

  List<ClienteFinalDto> _clientes = [];
  ClienteFinalDto? _clienteSeleccionado;
  List<OpcionCotizacionDto> _opciones = [];

  /// Segmento por defecto configurado para este vendedor (ver
  /// Usuario.SegmentoPorDefecto) — null si no aplica (no es Vendedor, o un
  /// Administrador no se lo configuró). Se consulta una sola vez, junto con
  /// [_clientes], en [_cargarDatosIniciales].
  Segmento? _segmentoPorDefectoVendedor;

  /// La opción que el vendedor eligió (ver [_elegirOpcion]) — se conserva
  /// aparte de [_cotizacion] porque CotizacionDto no trae
  /// [OpcionCotizacionDto.soportaRecoleccion], y esa bandera es lo que
  /// decide si se muestra el checkbox de recolección en la pantalla de
  /// captura de guía.
  OpcionCotizacionDto? _opcionElegida;
  bool _solicitarRecoleccion = false;

  CotizacionDto? _cotizacion;
  GuiaDto? _guiaGenerada;

  @override
  void initState() {
    super.initState();
    _cargarDatosIniciales();
  }

  @override
  void dispose() {
    _origenController.dispose();
    _destinoController.dispose();
    _pesoController.dispose();
    _largoController.dispose();
    _anchoController.dispose();
    _altoController.dispose();
    _remitenteNombreController.dispose();
    _remitenteDireccionController.dispose();
    _remitenteNumeroExteriorController.dispose();
    _remitenteNumeroInteriorController.dispose();
    _remitenteColoniaController.dispose();
    _remitenteCiudadController.dispose();
    _remitenteEstadoController.dispose();
    _remitenteTelefonoController.dispose();
    _remitenteEmailController.dispose();
    _destinatarioNombreController.dispose();
    _destinatarioDireccionController.dispose();
    _destinatarioNumeroExteriorController.dispose();
    _destinatarioNumeroInteriorController.dispose();
    _destinatarioColoniaController.dispose();
    _destinatarioCiudadController.dispose();
    _destinatarioEstadoController.dispose();
    _destinatarioTelefonoController.dispose();
    _destinatarioEmailController.dispose();
    _contenidoController.dispose();
    _valorDeclaradoController.dispose();
    _precioManualController.dispose();
    super.dispose();
  }

  String get _vendedorId => ref.read(authControllerProvider).valueOrNull!.usuarioId;

  /// Un Agente nunca elige cliente: el Agente ES el cliente final
  /// (ClienteFinal.UsuarioId, ligado 1:1 desde que se registró) — por eso la
  /// sección de "Cliente" de [_construirFormularioGuia] se oculta por
  /// completo para este rol, y [_generarGuia] siempre manda clienteFinalId
  /// null (el backend lo resuelve solo a partir del JWT).
  bool get _esAgente => ref.read(authControllerProvider).valueOrNull?.esAgente == true;

  /// Invitado: solo puede cotizar, no generar guías (política anti-fraude
  /// 2026-10-05). El backend también lo bloquea, pero la UI ya lo previene
  /// aquí mostrando una tarjeta de registro en vez del formulario de guía.
  bool get _esInvitado => ref.read(authControllerProvider).valueOrNull?.esInvitado == true;

  /// Segmento comercial que la sesión asume al cotizar/registrar un cliente
  /// nuevo — el cliente final todavía no hace falta en este punto (es un
  /// dato de facturación), así que este valor es solo provisional: el
  /// vendedor/app ya sabe qué segmento está cotizando (el suyo propio, o L1
  /// Mostrador para quien no tiene cuenta), y si el cliente que finalmente
  /// se elige tiene otro segmento, el precio se vuelve a resolver al aceptar
  /// (ver AceptarCotizacionCommand en el backend, que siempre prioriza el
  /// segmento REAL del cliente). Mostrador (legacy) y Agente caen a L1
  /// Mostrador. Un Vendedor usa [_segmentoPorDefectoVendedor] si lo tiene
  /// configurado (ver Usuario.SegmentoPorDefecto), o L2 Registrado si no.
  ///
  /// Invitado (2026-10-05): cotiza con L2 Registrado — ve precios de cliente
  /// registrado típico (en vez del tarifario de "venta sin cuenta"), como
  /// incentivo a registrarse.
  Segmento get _segmentoParaCotizar {
    final sesion = ref.read(authControllerProvider).valueOrNull;
    if (sesion == null) return SegmentosDeSistema.l2Registrado;
    if (sesion.esInvitado) return SegmentosDeSistema.l2Registrado;
    if (sesion.esMostrador || sesion.esAgente) return SegmentosDeSistema.l1Mostrador;
    return _segmentoPorDefectoVendedor ?? SegmentosDeSistema.l2Registrado;
  }

  Future<void> _cargarDatosIniciales() async {
    setState(() {
      _cargandoDatosIniciales = true;
      _mensajeError = null;
    });
    try {
      final clientes = await ref.read(clientesServiceProvider).listarPorVendedor(_vendedorId);
      Segmento? segmentoPorDefecto;
      if (ref.read(authControllerProvider).valueOrNull?.rol == RolUsuario.vendedor) {
        try {
          final miUsuario = await ref.read(usuariosServiceProvider).obtener(_vendedorId);
          segmentoPorDefecto = miUsuario.segmentoPorDefecto;
        } on ApiException {
          // No es crítico: si falla, se usa el segmento por defecto genérico
          // (L2 Registrado) al precapturar/cotizar.
        }
      }
      setState(() {
        _clientes = clientes;
        _segmentoPorDefectoVendedor = segmentoPorDefecto;
      });
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoDatosIniciales = false);
    }
  }

  /// Vuelve a consultar un cliente y actualiza su copia en [_clientes] (y en
  /// [_clienteSeleccionado], si es el mismo) — se usa después de gestionar
  /// su tarjeta de Openpay (ver el botón de tarjeta y el aviso, ambos en
  /// [_construirFormularioGuia]) para reflejar tieneTarjetaGuardada tal
  /// como quedó en el backend.
  Future<void> _refrescarCliente(String clienteFinalId) async {
    try {
      final actualizado = await ref.read(clientesServiceProvider).obtenerPorId(clienteFinalId);
      if (!mounted) return;
      setState(() {
        _clientes = _clientes.map((c) => c.id == actualizado.id ? actualizado : c).toList();
        if (_clienteSeleccionado?.id == actualizado.id) _clienteSeleccionado = actualizado;
      });
    } on ApiException {
      // No es crítico: si falla, se sigue viendo el estado anterior de la
      // tarjeta y el usuario puede reintentar desde el mismo botón.
    }
  }

  Future<void> _abrirDialogoNuevoCliente() async {
    final formKey = GlobalKey<FormState>();
    final razonSocialController = TextEditingController();
    final emailController = TextEditingController();
    final rfcController = TextEditingController();
    final limiteCreditoController = TextEditingController();
    final diasCreditoController = TextEditingController();
    Segmento segmento = _segmentoPorDefectoVendedor ?? SegmentosDeSistema.l2Registrado;
    // Catálogo ya cargado (ver segmentosComercialesProvider) — solo lectura
    // puntual aquí (ref.read, no watch: este diálogo no es parte del
    // build() de la pantalla), para resolver nombre/esquemaLiquidacion de
    // cada opción sin depender de un switch fijo.
    final segmentosComerciales = ref.read(segmentosComercialesProvider).valueOrNull ?? const <SegmentoComercialDto>[];
    bool guardando = false;
    String? error;

    final creado = await showDialog<ClienteFinalDto>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: const Text('Nuevo cliente'),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (error != null) ErrorBanner(mensaje: error!),
                    TextFormField(
                      controller: razonSocialController,
                      decoration: const InputDecoration(labelText: 'Razón social'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Correo electrónico'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: rfcController,
                      decoration: const InputDecoration(labelText: 'RFC (opcional)'),
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<Segmento>(
                      initialValue: segmento,
                      decoration: const InputDecoration(labelText: 'Segmento'),
                      items: segmentosParaSeleccionar(segmentosComerciales, segmento)
                          .map((s) => DropdownMenuItem(value: s.codigo, child: Text(s.nombre)))
                          .toList(),
                      onChanged: (valor) => setDialogState(() => segmento = valor ?? segmento),
                    ),
                    if (segmentosComerciales.porCodigo(segmento)?.esquemaLiquidacion == TipoPagoCliente.credito) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: limiteCreditoController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Límite de crédito (MXN)'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: diasCreditoController,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(labelText: 'Días de crédito'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: guardando ? null : () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: guardando
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setDialogState(() {
                          guardando = true;
                          error = null;
                        });
                        try {
                          final cliente = await ref.read(clientesServiceProvider).registrar(
                                RegistrarClienteRequest(
                                  razonSocial: razonSocialController.text.trim(),
                                  email: emailController.text.trim(),
                                  segmento: segmento,
                                  vendedorId: _vendedorId,
                                  rfc: rfcController.text.trim().isEmpty ? null : rfcController.text.trim(),
                                  limiteCredito: limiteCreditoController.text.trim().isEmpty
                                      ? null
                                      : double.tryParse(limiteCreditoController.text.trim()),
                                  diasCredito: diasCreditoController.text.trim().isEmpty
                                      ? null
                                      : int.tryParse(diasCreditoController.text.trim()),
                                ),
                              );
                          if (dialogContext.mounted) Navigator.of(dialogContext).pop(cliente);
                        } on ApiException catch (e) {
                          setDialogState(() {
                            guardando = false;
                            error = e.mensaje;
                          });
                        }
                      },
                child: guardando
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('Guardar'),
              ),
            ],
          ),
        );
      },
    );

    razonSocialController.dispose();
    emailController.dispose();
    rfcController.dispose();
    limiteCreditoController.dispose();
    diasCreditoController.dispose();

    if (creado != null) {
      setState(() {
        _clientes = [..._clientes, creado];
        _clienteSeleccionado = creado;
      });
    }
  }

  Future<void> _buscarOpciones() async {
    if (!_formKeyCotizacion.currentState!.validate()) return;

    setState(() {
      _cargandoAccion = true;
      _mensajeError = null;
    });
    try {
      final opciones = await ref.read(cotizacionesServiceProvider).cotizarOpciones(
            CotizarOpcionesRequest(
              origen: _origenController.text.trim(),
              destino: _destinoController.text.trim(),
              pesoKg: double.parse(_pesoController.text.trim()),
              largoCm: double.parse(_largoController.text.trim()),
              anchoCm: double.parse(_anchoController.text.trim()),
              altoCm: double.parse(_altoController.text.trim()),
              segmento: _segmentoParaCotizar,
            ),
          );
      if (opciones.isEmpty) {
        setState(() => _mensajeError =
            'Ninguna cuenta activa pudo cotizar este envío en este momento. Intenta de nuevo más tarde o contacta al administrador.');
        return;
      }
      // Más barata primero — ayuda a comparar de un vistazo, pero elegir
      // sigue siendo decisión del vendedor (ver el texto de la pantalla):
      // no se oculta ni resalta como "recomendada" ninguna en particular.
      final opcionesOrdenadas = [...opciones]
        ..sort((a, b) => a.precioParaMostrar.compareTo(b.precioParaMostrar));
        setState(() {
        _opciones = opcionesOrdenadas;
        _paso = _PasoCotizador.opciones;
      });
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoAccion = false);
    }
  }

  void _volverAlFormulario() {
    setState(() {
      _paso = _PasoCotizador.formulario;
      _opciones = [];
      _mensajeError = null;
    });
  }

  /// Clave estable de una opción dentro de [_opciones]: cuentaId ya no
  /// alcanza por sí solo (ver [_claveOpcionProcesando]) porque Manuable
  /// puede devolver varias opciones para la misma cuenta — una por
  /// paqueteriaReal, y dentro de una misma paqueteriaReal, una por servicio
  /// (p. ej. Estafeta Terrestre vs. Estafeta Día siguiente).
  String _claveOpcion(OpcionCotizacionDto opcion) =>
      '${opcion.cuentaId}|${opcion.paqueteriaReal ?? ''}|${opcion.servicio ?? ''}';

  Future<void> _elegirOpcion(OpcionCotizacionDto opcion) async {
    setState(() {
      _cargandoAccion = true;
      _claveOpcionProcesando = _claveOpcion(opcion);
      _mensajeError = null;
    });
    try {
      final cotizacion = await ref.read(cotizacionesServiceProvider).crear(
            CrearCotizacionRequest(
              vendedorId: _vendedorId,
              proveedorId: opcion.proveedorId,
              cuentaId: opcion.cuentaId,
              origen: _origenController.text.trim(),
              destino: _destinoController.text.trim(),
              pesoKg: double.parse(_pesoController.text.trim()),
              largoCm: double.parse(_largoController.text.trim()),
              anchoCm: double.parse(_anchoController.text.trim()),
              altoCm: double.parse(_altoController.text.trim()),
              segmento: _segmentoParaCotizar,
              // Para un agregador multi-paquetería (Manuable): que se genere
              // la guía real con la MISMA paquetería (y servicio) que el
              // vendedor vio y eligió aquí, no con la más barata del momento
              // — ver CrearCotizacionCommand.PaqueteriaSeleccionada/
              // ServicioSeleccionado en el backend. Null para proveedores de
              // una sola paquetería (Ventromoda/FedEx/DHL/Stub), que los
              // ignoran.
              paqueteriaSeleccionada: opcion.paqueteriaReal,
              servicioSeleccionado: opcion.servicio,
              servicioPaqueteriaId: opcion.servicioPaqueteriaId,
              codigoServicio: opcion.codigoServicio,
            )
          );
      setState(() {
        _cotizacion = cotizacion;
        _opciones = [];
        _opcionElegida = opcion;
        _solicitarRecoleccion = false;
        _paso = _PasoCotizador.formularioGuia;
      });
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) {
        setState(() {
          _cargandoAccion = false;
          _claveOpcionProcesando = null;
        });
      }
    }
  }

  Future<void> _rechazarCotizacion() async {
    setState(() {
      _cargandoAccion = true;
      _mensajeError = null;
    });
    try {
      await ref.read(cotizacionesServiceProvider).rechazar(_cotizacion!.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Cotización rechazada.')),
        );
      }
      _reiniciarFlujo();
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoAccion = false);
    }
  }

  /// Checkout de invitado: cuando se deja "Cliente" sin tocar (nada
  /// seleccionado) esta app SIEMPRE cobra por Openpay — no existe el
  /// efectivo dentro de la app (ver ClienteFinal.EsOcasional en el
  /// backend), así que ya no hay una "venta de mostrador" silenciosa sin
  /// cobro. Pide nombre/correo del comprador, abre el WebView de tarjeta,
  /// crea un ClienteFinal marcado EsOcasional=true (oculto del selector
  /// normal — ver RegistrarClienteCommand) con esa tarjeta ya guardada
  /// (Openpay exige un customer+tarjeta para poder cobrar, no hay forma de
  /// cobrar "anónimo" con un token de un solo uso) y deja ese cliente
  /// seleccionado para que el resto de [_generarGuia] cobre exactamente
  /// igual que con cualquier cliente PagoInmediato. Regresa si debe
  /// continuar.
  Future<bool> _checkoutInvitado() async {
    final datos = await _pedirDatosComprador();
    if (datos == null || !mounted) return false;

    // El diálogo que se acaba de cerrar todavía sigue su animación de salida
    // (fade/scale, ~150ms) unos frames después de que el await de arriba
    // regresa. Empujar aquí mismo la ruta del WebView de tarjeta — que monta
    // un platform view real (flutter_inappwebview_windows) — mientras esa
    // transición sigue en curso fue justo lo que causó, en la prueba, la
    // cascada "TextEditingController used after being disposed" →
    // "'_dependents.isEmpty': is not true" → "'attached': is not true" en
    // _CustomPlatformViewState._reportWidgetPosition. Soltar el foco y
    // esperar a que la transición del diálogo termine antes de empujar evita
    // la carrera (300ms da margen de sobra sobre los ~150ms del diálogo).
    FocusManager.instance.primaryFocus?.unfocus();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    if (!mounted) return false;

    final tarjeta = await TarjetaOpenpayWebView.abrir(context);
    if (tarjeta == null || !mounted) return false;

    setState(() {
      _cargandoAccion = true;
      _mensajeError = null;
    });
    try {
      final cliente = await ref.read(clientesServiceProvider).registrar(
            RegistrarClienteRequest(
              razonSocial: datos.nombre,
              email: datos.email,
              segmento: SegmentosDeSistema.l1Mostrador,
              vendedorId: _vendedorId,
              esOcasional: true,
            ),
          );
      final clienteConTarjeta = await ref.read(clientesServiceProvider).registrarMetodoPago(
            cliente.id,
            tokenTarjeta: tarjeta.tokenTarjeta,
            deviceSessionId: tarjeta.deviceSessionId,
            // El comprador ya autorizó al llenar el formulario de tarjeta de
            // este mismo checkout — a diferencia de GestionarMetodoPagoPage,
            // no hace falta un diálogo aparte pidiéndolo otra vez.
            autorizado: true,
          );
      if (!mounted) return false;
      setState(() {
        _clientes = [..._clientes, clienteConTarjeta];
        _clienteSeleccionado = clienteConTarjeta;
      });
      return true;
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
      return false;
    } finally {
      if (mounted) setState(() => _cargandoAccion = false);
    }
  }

  /// Nombre/correo de quien paga en un checkout de invitado — Openpay exige
  /// ambos para dar de alta el customer (ver OpenpayPasarelaAdapter.RegistrarTarjetaAsync);
  /// de paso sirven para identificar después a quién pertenece esa guía.
  Future<({String nombre, String email})?> _pedirDatosComprador() async {
    final formKey = GlobalKey<FormState>();
    final nombreController = TextEditingController();
    final emailController = TextEditingController();

    final resultado = await showDialog<({String nombre, String email})>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Datos para el cobro'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('No se seleccionó un cliente — esta guía se cobrará de inmediato con tarjeta.'),
              const SizedBox(height: 12),
              TextFormField(
                controller: nombreController,
                decoration: const InputDecoration(labelText: 'Nombre de quien paga'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: emailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Correo electrónico'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (!formKey.currentState!.validate()) return;
              // Soltar el foco antes del pop — ver el comentario en
              // _checkoutInvitado sobre el assert "_dependents.isEmpty".
              FocusManager.instance.primaryFocus?.unfocus();
              Navigator.of(dialogContext).pop((nombre: nombreController.text.trim(), email: emailController.text.trim()));
            },
            child: const Text('Continuar a pago'),
          ),
        ],
      ),
    );

    // A propósito NO se llama nombreController.dispose()/emailController.dispose()
    // aquí: el AlertDialog sigue su animación de salida (fade/scale) por unos
    // frames más después de que este await regresa, y en esos frames el
    // framework todavía reconstruye los TextFormField — si el controller ya
    // está disposed en ese punto, truena con "A TextEditingController was
    // used after being disposed." (justo lo que pasó en la prueba) y arrastra
    // una cascada de asserts más (incluida la del WebView de Openpay al
    // empujarse a continuación). Son controllers locales de esta función, sin
    // ningún listener externo ni referencia larga — al salir de scope quedan
    // disponibles para el garbage collector sin necesidad de dispose()
    // explícito, así que omitirlo aquí es seguro.
    return resultado;
  }

  /// Ya generada y cobrada la guía de un checkout de invitado, le pregunta
  /// al vendedor si el comprador quiere guardar su tarjeta para la próxima
  /// — si acepta, el cliente (creado EsOcasional=true) pasa a verse como
  /// cualquier otro (ver ClientesService.convertirEnRegular). Si no, no se
  /// hace nada más: quedó como una compra aislada.
  Future<void> _preguntarSiGuardarTarjeta(ClienteFinalDto cliente) async {
    final guardar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('¿Guardar esta tarjeta?'),
        content: Text(
          'La guía ya se generó y se cobró correctamente. ¿Quieres guardar los datos de esta tarjeta para la '
          'próxima compra de "${cliente.razonSocial}"? Si no, este cobro quedó como una compra aislada.',
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('No, fue aislada')),
          FilledButton(onPressed: () => Navigator.of(dialogContext).pop(true), child: const Text('Sí, guardar')),
        ],
      ),
    );
    if (guardar != true || !mounted) return;

    try {
      await ref.read(clientesServiceProvider).convertirEnRegular(cliente.id);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Listo — "${cliente.razonSocial}" ya aparece en tu lista de clientes.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('No se pudo guardar: ${e.mensaje}')));
      }
    }
  }

  /// Acepta la cotización (si todavía no estaba aceptada) y genera la guía
  /// real en un solo paso — la pantalla de captura de remitente/destinatario
  /// (ver [_construirFormularioGuia]) es también donde se elige el cliente,
  /// y, si aplica, se pide recolección a domicilio. Separado en dos
  /// llamadas (aceptar, luego generar) para poder reintentar sin volver a
  /// aceptar si la generación falla a medio camino (p. ej. datos
  /// incompletos para el proveedor) — Cotizacion.Aceptar no se puede llamar
  /// dos veces sobre la misma cotización.
  /// Muestra un resumen del costo de la guía contra el esquema de pago del
  /// cliente ANTES de aceptar/generar, y regresa si debe continuar. Para
  /// Crédito/Prepago, si el saldo no alcanza, el diálogo solo deja "Entendido"
  /// (sin "Continuar") — evita un viaje al servidor para enterarse de lo
  /// mismo que ya sabemos aquí, aunque la validación real sigue estando del
  /// lado del servidor de todas formas (ver GenerarGuiaCommandHandler, por
  /// si el saldo cambió desde que se cargó este cliente). Para PagoInmediato
  /// no hay nada que bloquear aquí — la tarjeta guardada ya se exige más
  /// arriba en esta pantalla — solo se avisa que se va a cobrar antes de que
  /// pase, ya que el cobro real sigue pasando del lado del servidor al
  /// generar.
  Future<bool> _confirmarPagoAntesDeGenerar(ClienteFinalDto cliente) async {
    final costo = _precioACobrar;
    String titulo;
    String mensaje;
    var alcanza = true;

    switch (cliente.tipoPago) {
      case TipoPagoCliente.credito:
        final limite = cliente.limiteCredito ?? 0;
        final saldoActual = cliente.saldoActual ?? 0;
        final disponible = limite - saldoActual;
        alcanza = costo <= disponible;
        titulo = alcanza ? 'Crédito disponible' : 'Crédito insuficiente';
        mensaje = alcanza
            ? 'Este cliente tiene ${_formatoMoneda.format(disponible)} de crédito disponible. '
                'Esta guía cuesta ${_formatoMoneda.format(costo)} y se cargará a su cuenta. ¿Continuar?'
            : 'Este cliente solo tiene ${_formatoMoneda.format(disponible)} de crédito disponible y '
                'esta guía cuesta ${_formatoMoneda.format(costo)}. No se puede generar hasta que abone a '
                'su cuenta o le aumentes el límite de crédito.';
        break;
      case TipoPagoCliente.prepago:
        final saldoDisponible = cliente.saldoDisponiblePrepago ?? 0;
        alcanza = costo <= saldoDisponible;
        titulo = alcanza ? 'Saldo disponible' : 'Saldo insuficiente';
        mensaje = alcanza
            ? 'Este cliente tiene ${_formatoMoneda.format(saldoDisponible)} de saldo prepagado. '
                'Esta guía cuesta ${_formatoMoneda.format(costo)} y se descontará de su saldo. ¿Continuar?'
            : 'Este cliente solo tiene ${_formatoMoneda.format(saldoDisponible)} de saldo prepagado y '
                'esta guía cuesta ${_formatoMoneda.format(costo)} — le faltan '
                '${_formatoMoneda.format(costo - saldoDisponible)}. Recárgale saldo antes de generar la guía.';
        break;
      case TipoPagoCliente.pagoInmediato:
        titulo = 'Cobro por evento';
        final tarjeta = cliente.tarjetaUltimosDigitos != null ? ' terminada en ${cliente.tarjetaUltimosDigitos}' : '';
        mensaje = 'Se cobrará ${_formatoMoneda.format(costo)} a la tarjeta$tarjeta de este cliente al generar '
            'la guía. ¿Confirmar?';
        break;
    }

    if (!mounted) return false;
    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(titulo),
        content: Text(mensaje),
        actions: [
          if (alcanza)
            TextButton(onPressed: () => Navigator.of(dialogContext).pop(false), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(alcanza),
            child: Text(alcanza ? 'Continuar' : 'Entendido'),
          ),
        ],
      ),
    );
    return confirmado ?? false;
  }

  /// Aviso cliente-side (el backend es quien realmente lo hace cumplir, ver
  /// AceptarCotizacionCommandHandler) de que el cliente elegido tiene una
  /// cuenta exclusiva (ver ClienteFinalDto.cuentaExclusivaId) distinta a la
  /// cuenta de [_opcionElegida] — evita un viaje al servidor solo para
  /// enterarse de lo mismo que ya se puede saber aquí.
  bool get _conflictoCuentaExclusiva {
    final cuentaExclusiva = _clienteSeleccionado?.cuentaExclusivaId;
    if (cuentaExclusiva == null || _opcionElegida == null) return false;
    return cuentaExclusiva != _opcionElegida!.cuentaId;
  }

  Future<void> _generarGuia() async {
    // Bloqueo anti-fraude (2026-10-05): la UI ya previene llegar aquí (ver
    // build() → _construirTarjetaRegistro), pero por si acaso (deep link,
    // atrás del navegador, request directo) se vuelve a verificar.
    if (_esInvitado) {
      setState(() => _mensajeError =
          'Los invitados no pueden generar guías. Regístrate para continuar.');
      return;
    }

    if (!_formKeyGuia.currentState!.validate()) return;
    if (_conflictoCuentaExclusiva) {
      setState(() => _mensajeError =
          'El cliente "${_clienteSeleccionado!.razonSocial}" solo puede facturarse contra una cuenta específica, '
          'distinta a la que elegiste. Regresa y elige la opción de esa cuenta para este cliente.');
      return;
    }

    // Antes de aceptar/generar, avisarle al vendedor cómo se va a resolver
    // el pago — Crédito y Prepago no tienen NINGUNA pantalla de cobro en el
    // resto del flujo (el cargo/descuento pasa "en silencio" del lado del
    // servidor, ver GenerarGuiaCommandHandler), así que sin este paso no
    // había forma de saber, antes de intentarlo, si el saldo alcanzaba. Sin
    // cliente seleccionado (_clienteSeleccionado null) ya no existe una
    // "venta de mostrador" silenciosa — ver _checkoutInvitado, que deja
    // seleccionado un cliente PagoInmediato recién creado y así el resto de
    // este método cobra exactamente igual que con cualquier otro cliente
    // (por eso ahí no hace falta este diálogo de confirmación aparte: la
    // pantalla de captura de tarjeta que se acaba de completar ya es la
    // confirmación). Para Agente el cliente se resuelve del lado del
    // servidor a partir del JWT, así que aquí no tenemos su saldo para
    // mostrar nada.
    final esCheckoutInvitado = !_esAgente && _clienteSeleccionado == null;
    if (esCheckoutInvitado) {
      final listo = await _checkoutInvitado();
      if (!listo || !mounted) return;
    } else if (!_esAgente && _clienteSeleccionado != null) {
      final continuar = await _confirmarPagoAntesDeGenerar(_clienteSeleccionado!);
      if (!continuar) return;
    }

    setState(() {
      _cargandoAccion = true;
      _mensajeError = null;
    });
    try {
      var cotizacion = _cotizacion!;
      if (cotizacion.estado != EstadoCotizacion.aceptada) {
        final clienteFinalId = _esAgente ? null : _clienteSeleccionado?.id;
        cotizacion = await ref
            .read(cotizacionesServiceProvider)
            .aceptar(cotizacion.id, clienteFinalId, precioManual: _esAgente ? null : _precioManual);
        if (mounted) setState(() => _cotizacion = cotizacion);
      }

      final datosGuia = GenerarGuiaRequest(
        cotizacionId: cotizacion.id,
              remitenteNombre: _remitenteNombreController.text.trim(),
              remitenteDireccion: _remitenteDireccionController.text.trim(),
              remitenteTelefono: _remitenteTelefonoController.text.trim().isEmpty
                  ? null
                  : _remitenteTelefonoController.text.trim(),
              remitenteNumeroExterior: _remitenteNumeroExteriorController.text.trim().isEmpty
                  ? null
                  : _remitenteNumeroExteriorController.text.trim(),
              remitenteNumeroInterior: _remitenteNumeroInteriorController.text.trim().isEmpty
                  ? null
                  : _remitenteNumeroInteriorController.text.trim(),
              remitenteColonia: _remitenteColoniaController.text.trim().isEmpty
                  ? null
                  : _remitenteColoniaController.text.trim(),
              remitenteCiudad: _remitenteCiudadController.text.trim().isEmpty
                  ? null
                  : _remitenteCiudadController.text.trim(),
              remitenteEstado: _remitenteEstadoController.text.trim().isEmpty
                  ? null
                  : _remitenteEstadoController.text.trim(),
              remitenteEmail: _remitenteEmailController.text.trim().isEmpty
                  ? null
                  : _remitenteEmailController.text.trim(),
              destinatarioNombre: _destinatarioNombreController.text.trim(),
              destinatarioDireccion: _destinatarioDireccionController.text.trim(),
              destinatarioTelefono: _destinatarioTelefonoController.text.trim().isEmpty
                  ? null
                  : _destinatarioTelefonoController.text.trim(),
              destinatarioNumeroExterior: _destinatarioNumeroExteriorController.text.trim().isEmpty
                  ? null
                  : _destinatarioNumeroExteriorController.text.trim(),
              destinatarioNumeroInterior: _destinatarioNumeroInteriorController.text.trim().isEmpty
                  ? null
                  : _destinatarioNumeroInteriorController.text.trim(),
              destinatarioColonia: _destinatarioColoniaController.text.trim().isEmpty
                  ? null
                  : _destinatarioColoniaController.text.trim(),
              destinatarioCiudad: _destinatarioCiudadController.text.trim().isEmpty
                  ? null
                  : _destinatarioCiudadController.text.trim(),
              destinatarioEstado: _destinatarioEstadoController.text.trim().isEmpty
                  ? null
                  : _destinatarioEstadoController.text.trim(),
              destinatarioEmail: _destinatarioEmailController.text.trim().isEmpty
                  ? null
                  : _destinatarioEmailController.text.trim(),
              contenido: _contenidoController.text.trim().isEmpty ? null : _contenidoController.text.trim(),
              valorDeclarado: _valorDeclaradoController.text.trim().isEmpty
                  ? null
                  : double.tryParse(_valorDeclaradoController.text.trim().replaceAll(',', '.')),
              solicitarRecoleccion: _solicitarRecoleccion,
      );

      final guia = await _generarConManejoDe3ds(datosGuia);
      if (guia == null) {
        // null puede significar dos cosas:
        //   a) El usuario canceló el reto 3DS (no se generó nada, puede
        //      volver a intentar el mismo botón).
        //   b) El usuario canceló en el diálogo de zona extendida — en ese
        //      caso _cancelarGeneracionPorZonaExtendida YA rechazó la
        //      cotización y reinició el flujo (no hay nada más que hacer).
        return;
      }
      setState(() {
        _guiaGenerada = guia;
        _paso = _PasoCotizador.confirmada;
      });
      if (esCheckoutInvitado && mounted) {
        await _preguntarSiGuardarTarjeta(_clienteSeleccionado!);
      }
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoAccion = false);
    }
  }

  /// Certificación Openpay (2026-09-11): llama a GuiasService.generar y, si
  /// Openpay exige 3D Secure (ApiException.requiere3ds — ver
  /// Openpay3dsRequeridoException en el backend), abre el reto del banco en
  /// Desafio3dsWebView y, si el cliente lo completa, reintenta con
  /// GuiasService.confirmarPago3ds mandando el MISMO [datosGuia] más el
  /// cargoId que venía en el 402 (nunca se genera un cargo nuevo). Cualquier
  /// otro ApiException (incluido un eventual rechazo tras el reto, o un
  /// segundo requiere3ds) se deja subir tal cual para que lo capture el
  /// try/catch de [_generarGuia].
  ///
  /// Zona extendida (2026-10-06): si el backend responde 409 con
  /// requiereConfirmacionExtendida = true, se muestra un diálogo con el
  /// precio anterior/nuevo/sobreprecio. Si el usuario acepta, se reintenta
  /// con confirmadoSobreprecioExtendida = true. Si cancela (o cierra el
  /// diálogo), se rechaza la cotización y se reinicia el flujo completo
  /// (ver _mostrarAlertaZonaExtendida y _cancelarGeneracionPorZonaExtendida).
  ///
  /// Regresa `null` si el usuario cierra la pantalla del banco sin terminar
  /// el reto, o si cancela la generación en el diálogo de zona extendida
  /// (no es un error: simplemente no se generó nada todavía).
  Future<GuiaDto?> _generarConManejoDe3ds(GenerarGuiaRequest datosGuia) async {
    try {
      return await ref.read(guiasServiceProvider).generar(datosGuia);
    } on ApiException catch (e) {
      // ═══════════════════════════════════════════════════════════════
      // NUEVO 2026-10-06: ZONA EXTENDIDA → mostrar diálogo y decidir.
      // ═══════════════════════════════════════════════════════════════
      if (e.requiereConfirmacionExtendida) {
        if (!mounted) return null;
        final continuar = await _mostrarAlertaZonaExtendida(e);

        if (continuar != true) {
          // Canceló (o cerró el diálogo sin elegir): rechazar + reset.
          await _cancelarGeneracionPorZonaExtendida();
          return null;
        }

        // Aceptó: reintentar con confirmadoSobreprecioExtendida = true.
        if (!mounted) return null;
        final datosConfirmados = GenerarGuiaRequest(
          cotizacionId: datosGuia.cotizacionId,
          remitenteNombre: datosGuia.remitenteNombre,
          remitenteDireccion: datosGuia.remitenteDireccion,
          remitenteTelefono: datosGuia.remitenteTelefono,
          destinatarioNombre: datosGuia.destinatarioNombre,
          destinatarioDireccion: datosGuia.destinatarioDireccion,
          destinatarioTelefono: datosGuia.destinatarioTelefono,
          remitenteNumeroExterior: datosGuia.remitenteNumeroExterior,
          remitenteNumeroInterior: datosGuia.remitenteNumeroInterior,
          remitenteColonia: datosGuia.remitenteColonia,
          remitenteCiudad: datosGuia.remitenteCiudad,
          remitenteEstado: datosGuia.remitenteEstado,
          remitenteEmail: datosGuia.remitenteEmail,
          destinatarioNumeroExterior: datosGuia.destinatarioNumeroExterior,
          destinatarioNumeroInterior: datosGuia.destinatarioNumeroInterior,
          destinatarioColonia: datosGuia.destinatarioColonia,
          destinatarioCiudad: datosGuia.destinatarioCiudad,
          destinatarioEstado: datosGuia.destinatarioEstado,
          destinatarioEmail: datosGuia.destinatarioEmail,
          contenido: datosGuia.contenido,
          valorDeclarado: datosGuia.valorDeclarado,
          solicitarRecoleccion: datosGuia.solicitarRecoleccion,
          confirmadoSobreprecioExtendida: true,
        );

        try {
          return await ref.read(guiasServiceProvider).generar(datosConfirmados);
        } on ApiException catch (e2) {
          // Si el segundo intento también pide 3DS, reintentamos por ese lado.
          if (e2.requiere3ds && e2.challengeUrl != null && e2.cargoId != null) {
            if (!mounted) return null;
            final completado = await Desafio3dsWebView.abrir(context, e2.challengeUrl!);
            if (completado != true || !mounted) return null;
            return await ref.read(guiasServiceProvider).confirmarPago3ds(datosConfirmados, e2.cargoId!);
          }
          rethrow;
        }
      }

      // ═══════════════════════════════════════════════════════════════
      // 3D Secure (comportamiento original intacto).
      // ═══════════════════════════════════════════════════════════════
      if (!e.requiere3ds || e.challengeUrl == null || e.cargoId == null) rethrow;
      if (!mounted) return null;

      final completado = await Desafio3dsWebView.abrir(context, e.challengeUrl!);
      if (completado != true || !mounted) return null;

      return await ref.read(guiasServiceProvider).confirmarPago3ds(datosGuia, e.cargoId!);
    }
  }

  /// Diálogo modal con el detalle del sobreprecio por zona extendida.
  /// Regresa `true` si el usuario acepta el sobreprecio, `false`/`null` si
  /// cancela o cierra el diálogo (que se trata como cancelar).
  ///
  /// IMPORTANTE (2026-10-06): el backend manda los precios NETOS (sin IVA)
  /// porque toda la plataforma trabaja internamente sin IVA — el IVA solo se
  /// suma al mostrar en la UI (mismo criterio que el Cotizador, ver
  /// CotizarOpcionesQuery → PrecioConIva). Aquí se multiplica por
  /// (1 + tasaIva) para mostrar los montos con IVA al vendedor, que es como
  /// ve todos los demás precios en la app.
  /// Diálogo modal con el detalle del sobreprecio por zona extendida.
  /// Regresa `true` si el usuario acepta el sobreprecio, `false`/`null` si
  /// cancela o cierra el diálogo (que se trata como cancelar).
  ///
  /// REGLA 2026-10-06: todos los precios (incluido el sobreprecio de zona
  /// extendida) se manejan CON IVA en toda la plataforma — el backend ya
  /// manda los montos finales, aquí NO se convierte nada.
  Future<bool?> _mostrarAlertaZonaExtendida(ApiException e) {
    final formato = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
    final precioAnterior = e.precioAnterior != null ? formato.format(e.precioAnterior) : '—';
    final precioNuevo = e.precioNuevo != null ? formato.format(e.precioNuevo) : '—';
    final sobreprecio = e.sobreprecio != null ? formato.format(e.sobreprecio) : '—';

    if (!mounted) return Future.value(null);
    return showDialog<bool>(
      context: context,
      barrierDismissible: false, // ← Forzar decisión explícita.
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.location_off_outlined, color: Colors.orange),
            SizedBox(width: 8),
            Expanded(child: Text('Zona extendida')),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              e.detalleExtendida ??
                  'Esta ruta requiere un sobreprecio porque el destino está fuera '
                      'de la zona de cobertura normal de la paquetería.',
            ),
            const SizedBox(height: 16),
            _filaPrecio('Precio anterior', precioAnterior),
            _filaPrecio('Precio nuevo', precioNuevo, destacado: true),
            const Divider(height: 20),
            _filaPrecio('Diferencia', sobreprecio, color: Colors.red[700]),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancelar y empezar de nuevo'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Aceptar sobreprecio'),
          ),
        ],
      ),
    );
  }

  Widget _filaPrecio(String etiqueta, String valor, {bool destacado = false, Color? color}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(etiqueta),
          Text(
            valor,
            style: TextStyle(
              fontWeight: destacado ? FontWeight.bold : FontWeight.normal,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  /// Rechaza la cotización aceptada y reinicia el flujo completo, avisando
  /// al usuario con un snackbar. Se llama cuando el usuario cancela en el
  /// diálogo de zona extendida.
  ///
  /// NUEVO 2026-10-06.
  Future<void> _cancelarGeneracionPorZonaExtendida() async {
    setState(() {
      _cargandoAccion = true;
      _mensajeError = null;
    });
    try {
      if (_cotizacion != null) {
        await ref.read(cotizacionesServiceProvider).rechazar(_cotizacion!.id);
      }
    } on ApiException catch (e) {
      // No bloqueamos el reset por un error al rechazar: informamos pero
      // seguimos con el reset (es más importante liberar la UI).
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) {
        setState(() => _cargandoAccion = false);
        _reiniciarFlujo();
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Se canceló la generación. Empieza de nuevo.'),
          ),
        );
      }
    }
  }

  void _reiniciarFlujo() {
    setState(() {
      _paso = _PasoCotizador.formulario;
      _cotizacion = null;
      _guiaGenerada = null;
      _clienteSeleccionado = null;
      _opciones = [];
      _opcionElegida = null;
      _solicitarRecoleccion = false;
      _mensajeError = null;
    });
    _origenController.clear();
    _destinoController.clear();
    _pesoController.clear();
    _largoController.clear();
    _anchoController.clear();
    _altoController.clear();
    _remitenteNombreController.clear();
    _remitenteDireccionController.clear();
    _remitenteNumeroExteriorController.clear();
    _remitenteNumeroInteriorController.clear();
    _remitenteColoniaController.clear();
    _remitenteCiudadController.clear();
    _remitenteEstadoController.clear();
    _remitenteTelefonoController.clear();
    _remitenteEmailController.clear();
    _destinatarioNombreController.clear();
    _destinatarioDireccionController.clear();
    _destinatarioNumeroExteriorController.clear();
    _destinatarioNumeroInteriorController.clear();
    _destinatarioColoniaController.clear();
    _destinatarioCiudadController.clear();
    _destinatarioEstadoController.clear();
    _destinatarioTelefonoController.clear();
    _destinatarioEmailController.clear();
    _contenidoController.clear();
    _valorDeclaradoController.clear();
    _precioManualController.clear();
  }

  /// Precio capturado a mano, o null si el campo está vacío / no es válido.
  double? get _precioManual {
    final texto = _precioManualController.text.trim().replaceAll(',', '').replaceAll(r'$', '');
    if (texto.isEmpty) return null;
    return double.tryParse(texto);
  }

  /// Lo que se le va a cobrar al cliente: el capturado a mano o el sugerido.
  ///
  /// REGLA 2026-10-06: todos los precios de la plataforma se manejan CON
  /// IVA incluido. Este getter devuelve el total final (con IVA) directo —
  /// no se multiplica por nada al mostrarlo.
  double get _precioACobrar => _precioManual ?? _cotizacion!.precioCotizado;
  
  @override
  Widget build(BuildContext context) {
    if (_cargandoDatosIniciales) {
      return const Center(child: CircularProgressIndicator());
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
            switch (_paso) {
              _PasoCotizador.formulario => _construirFormularioCotizacion(),
              _PasoCotizador.opciones => _construirOpciones(),
              // Invitado: en vez del formulario de guía, se le muestra una
              // tarjeta invitándolo a registrarse (política anti-fraude
              // 2026-10-05).
              _PasoCotizador.formularioGuia => _esInvitado
                  ? _construirTarjetaRegistro()
                  : _construirFormularioGuia(),
              _PasoCotizador.confirmada => _construirConfirmacion(),
            },
          ],
        ),
      ),
    );
  }

  Widget _construirFormularioCotizacion() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKeyCotizacion,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('Nueva cotización', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _origenController,
                      decoration: const InputDecoration(labelText: 'Origen (código postal)'),
                      keyboardType: TextInputType.number,
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _destinoController,
                      decoration: const InputDecoration(labelText: 'Destino (código postal)'),
                      keyboardType: TextInputType.number,
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _pesoController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Peso (kg)'),
                validator: (v) {
                  final valor = double.tryParse(v?.trim() ?? '');
                  if (valor == null) return 'Ingresa un peso válido.';
                  if (valor <= 0 || valor > 100) return 'El peso debe estar entre 0 y 100 kg.';
                  return null;
                },
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _largoController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Largo (cm)'),
                      validator: _validarPositivo,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _anchoController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Ancho (cm)'),
                      validator: _validarPositivo,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _altoController,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      decoration: const InputDecoration(labelText: 'Alto (cm)'),
                      validator: _validarPositivo,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: _cargandoAccion ? null : _buscarOpciones,
                child: _cargandoAccion
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Buscar opciones'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String? _validarPositivo(String? valor) {
    final numero = double.tryParse(valor?.trim() ?? '');
    if (numero == null || numero <= 0) return 'Debe ser mayor a 0.';
    return null;
  }

  Widget _construirOpciones() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Volver',
                  icon: const Icon(Icons.arrow_back),
                  onPressed: _cargandoAccion ? null : _volverAlFormulario,
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Text('Elige una opción', style: Theme.of(context).textTheme.titleLarge),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Estos son los precios que ofrecen las cuentas activas para este envío. Elige la que más te convenga — no tiene que ser la más barata.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            for (final opcion in _opciones) _tarjetaOpcion(opcion),
          ],
        ),
      ),
    );
  }

  /// Insignia visual por paquetería REAL (Estafeta/FedEx/DHL/...): color de
  /// marca + 2-3 letras identificativas, en vez de un logo real (protegido
  /// por marca registrada, no podemos reproducirlo) o de un ícono genérico
  /// igual para todas (que no ayudaba a distinguir una paquetería de otra
  /// de un vistazo — a petición explícita, 2026-09-03). Cuando no hay
  /// paquetería real (proveedores sin integración propia,
  /// StubCarrierAdapter) cae en el ícono de camioncito genérico de siempre,
  /// sin iniciales (no hay ninguna paquetería concreta que identificar).
  (String? iniciales, Color color) _insigniaPaqueteria(String? paqueteria) {
    switch (paqueteria?.toUpperCase()) {
      case 'ESTAFETA':
        return ('ES', Colors.deepPurple);
      case 'FEDEX':
        return ('FDX', Colors.indigo);
      case 'DHL':
        return ('DHL', Colors.amber.shade800);
      case 'UPS':
        return ('UPS', Colors.brown);
      case 'IMILE':
        return ('iM', Colors.deepOrange);
      case 'AMPM':
      case 'AM PM':
        return ('AM', Colors.teal);
      case 'PAQUETEXPRESS':
      case 'PAQUETE EXPRESS':
        return ('PX', Colors.blue);
      case 'QUIKEN':
        return ('QK', Colors.pink);
      case 'SENDEX':
        return ('SX', Colors.green.shade700);
      default:
        return (null, Colors.blueGrey);
    }
  }

  /// El servicio llega tal cual lo manda el proveedor (p. ej. "next_day",
  /// "ground") — se limpia a algo presentable: guiones/guiones bajos como
  /// espacio y una mayúscula inicial por palabra. Null si el proveedor no
  /// distingue nivel de servicio.
  String? _humanizarServicio(String? servicio) {
    if (servicio == null || servicio.trim().isEmpty) return null;
    return servicio
        .replaceAll('_', ' ')
        .replaceAll('-', ' ')
        .split(' ')
        .where((palabra) => palabra.isNotEmpty)
        .map((palabra) => palabra[0].toUpperCase() + palabra.substring(1).toLowerCase())
        .join(' ');
  }

  Widget _tarjetaOpcion(OpcionCotizacionDto opcion) {
    final (iniciales, color) = _insigniaPaqueteria(opcion.paqueteriaReal);
    // proveedorNombre es el proveedor intermediario (Manuable/Ventromoda) y
    // no debe mostrarse tal cual: cuando el backend pudo determinar la
    // paquetería real (ver OpcionCotizacionDto.paqueteriaReal), se muestra
    // esa en su lugar — solo cae de vuelta a proveedorNombre para
    // proveedores sin paquetería real detrás (el servidor de prueba/Stub).
    final nombreMostrado = opcion.paqueteriaReal ?? opcion.proveedorNombre;
    // El servicio (p. ej. "Terrestre" vs. "Día siguiente") es, junto con la
    // paquetería y el precio, lo que de verdad distingue una opción de otra
    // cuando la misma paquetería aparece más de una vez (igual que en el
    // panel propio de Manuable, que muestra logo + servicio por tarjeta) —
    // se muestra como su propia línea, no oculto dentro del nombre.
    final servicioMostrado = _humanizarServicio(opcion.servicio);
    final procesandoEstaOpcion = _claveOpcionProcesando == _claveOpcion(opcion);
    // Precio sugerido de reventa para el cliente seleccionado (ver
    // ClienteFinalDto.porcentajeReventa/calcularPrecioReventa) — null para la
    // inmensa mayoría de los clientes, que no revenden nada. Puramente
    // informativo para el vendedor: no cambia opcion.precio ni lo que se le
    // cobra a este cliente.
    final precioReventa = _clienteSeleccionado?.calcularPrecioReventa(opcion.precio);
    // Corrección: esto antes era un ListTile (leading/title/subtitle/trailing)
    // — Material le impone una altura fija según si el tile es de una o dos
    // líneas, y esa altura fija se quedó corta al agregarle el ícono de la
    // paquetería (CircleAvatar) más el botón con spinner, provocando un
    // "RenderFlex overflowed" en la columna del precio/botón (la franja
    // amarilla/negra de la captura). Un Row/Column propio con su propio
    // Padding no tiene esa altura impuesta: crece según lo que su contenido
    // necesite, así que no puede haber overflow por falta de espacio vertical.
    return Card(
      key: ValueKey(_claveOpcion(opcion)),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: color,
              foregroundColor: Colors.white,
              child: iniciales != null
                  ? Text(
                      iniciales,
                      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12, letterSpacing: 0.2),
                    )
                  : const Icon(Icons.local_shipping_outlined),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nombreMostrado, style: const TextStyle(fontWeight: FontWeight.w600)),
                  if (servicioMostrado != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      servicioMostrado,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w500),
                    ),
                  ],
                  // Tiempo de entrega estimado (p. ej. "2-3 días hábiles") —
                  // igual que el servicio, es dato de decisión (no solo de
                  // precio) que el panel de Manuable también muestra por
                  // opción. Puramente informativo, no se persiste.
                  if (opcion.tiempoEntrega != null && opcion.tiempoEntrega!.trim().isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.schedule, size: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            opcion.tiempoEntrega!,
                            style: Theme.of(context).textTheme.bodySmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  // Peso por el que se cobra (el mayor entre real y
                  // volumétrico, redondeado al kilo) — así cobran las
                  // paqueterías; se muestra siempre para que el vendedor vea
                  // por qué una caja ligera pero grande cuesta más.
                  if (opcion.pesoFacturableKg != null) ...[
                    const SizedBox(height: 2),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.scale_outlined, size: 13, color: Theme.of(context).colorScheme.onSurfaceVariant),
                        const SizedBox(width: 3),
                        Flexible(
                          child: Text(
                            'Se cobra por ${_formatoKg(opcion.pesoFacturableKg!)} kg'
                            '${opcion.pesoVolumetricoKg != null ? ' · volumétrico ${_formatoKg(opcion.pesoVolumetricoKg!)} kg' : ''}',
                            style: Theme.of(context).textTheme.bodySmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 2),
                  Text(
                    procesandoEstaOpcion ? 'Procesando…' : opcion.cuentaAlias,
                    style: procesandoEstaOpcion
                        ? TextStyle(color: Theme.of(context).colorScheme.primary)
                        : Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  _formatoMoneda.format(opcion.precioParaMostrar),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
                if (precioReventa != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    'Reventa: ${_formatoMoneda.format(precioReventa)}',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w500),
                  ),
                ],
                const SizedBox(height: 6),
                SizedBox(
                  height: 32,
                  child: FilledButton(
                    onPressed: _cargandoAccion ? null : () => _elegirOpcion(opcion),
                    style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 12)),
                    child: procesandoEstaOpcion
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Text('Elegir'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Pantalla que ve el Invitado cuando intenta pasar a generar la guía.
  /// No puede generar (política anti-fraude 2026-10-05) — se le invita a
  /// registrarse. Al registrarse NO se conserva la cotización: el invitado
  /// vuelve a cotizar desde cero ya como usuario registrado.
  Widget _construirTarjetaRegistro() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Icon(Icons.person_add_alt_1,
                size: 64, color: Theme.of(context).colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              'Regístrate para generar tu guía',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(
              'Vimos que te gustó esta opción. Para proteger a todos nuestros '
              'usuarios y darte un servicio personalizado, necesitamos que te '
              'registres antes de generar tu guía.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Text(
              'Al registrarte podrás cotizar y generar tu guía en un solo flujo.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _cargandoAccion ? null : _abrirRegistroInvitado,
              icon: const Icon(Icons.person_add_alt_1),
              label: const Text('Registrarme ahora'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: _cargandoAccion ? null : _volverAlFormulario,
              child: const Text('Volver a cotizar'),
            ),
          ],
        ),
      ),
    );
  }

  /// Abre el flujo de registro para el invitado: cierra sesión y lo manda al
  /// login para que se registre. La cotización actual NO se conserva — el
  /// invitado vuelve a cotizar desde cero cuando ya está registrado.
  Future<void> _abrirRegistroInvitado() async {
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Regístrate'),
        content: const Text(
          'Te vamos a llevar al inicio de sesión para que crees tu cuenta. '
          'Una vez registrado podrás cotizar y generar tu guía en un solo flujo.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Ir a registro'),
          ),
        ],
      ),
    );

    if (confirmar != true || !mounted) return;

    // Limpiar el flujo ANTES de cerrar sesión: la cotización actual NO se
    // conserva (política 2026-10-05). El invitado vuelve a cotizar desde
    // cero cuando se registre.
    _reiniciarFlujo();

    // Cerrar sesión → el redirect del router manda al login.
    await ref.read(authControllerProvider.notifier).cerrarSesion();
  }

  Widget _construirFormularioGuia() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Form(
          key: _formKeyGuia,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text('Datos para generar la guía', style: Theme.of(context).textTheme.titleLarge),
                  ),
                  TextButton(
                    onPressed: _cargandoAccion ? null : _rechazarCotizacion,
                    child: const Text('Cancelar'),
                  ),
                ],
              ),
              Text(
                '${_formatoMoneda.format(_cotizacion!.precioCotizado)} · válida hasta '
                '${_formatoFecha.format(_cotizacion!.fechaExpiracion.toLocal())}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              if (_opcionElegida?.paqueteriaReal != null) ...[
                const SizedBox(height: 2),
                Text(
                  [
                    _opcionElegida!.paqueteriaReal!,
                    if (_humanizarServicio(_opcionElegida!.servicio) != null) _humanizarServicio(_opcionElegida!.servicio)!,
                  ].join(' · '),
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600),
                ),
              ],
              const SizedBox(height: 16),
              if (!_esAgente) ...[
                Text('Cliente', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<ClienteFinalDto?>(
                        initialValue: _clienteSeleccionado,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Cliente (opcional)'),
                        items: [
                          const DropdownMenuItem<ClienteFinalDto?>(
                            value: null,
                            child: Text('Sin cliente (cobro directo con tarjeta)'),
                          ),
                          ..._clientes.map(
                            (c) => DropdownMenuItem(value: c, child: Text(c.razonSocial, overflow: TextOverflow.ellipsis)),
                          ),
                        ],
                        onChanged: (valor) => setState(() => _clienteSeleccionado = valor),
                      ),
                    ),
                    const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'Nuevo cliente',
                      icon: const Icon(Icons.person_add_alt_1),
                      onPressed: _abrirDialogoNuevoCliente,
                    ),
                    if (_clienteSeleccionado != null) ...[
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Editar cliente',
                        icon: const Icon(Icons.edit_outlined),
                        onPressed: () async {
                          final cliente = _clienteSeleccionado!;
                          final actualizado = await showDialog<ClienteFinalDto>(
                            context: context,
                            builder: (_) => EditarClienteDialog(cliente: cliente),
                          );
                          if (actualizado == null || !mounted) return;
                          // El resultado del diálogo no trae saldo (ver
                          // ActualizarClienteCommand) — se vuelve a consultar
                          // para no perder saldoActual/saldoDisponiblePrepago
                          // que sí trae ObtenerClienteQuery y que
                          // _confirmarPagoAntesDeGenerar necesita.
                          await _refrescarCliente(actualizado.id);
                        },
                      ),
                    ],
                    // Solo para esquema de pago inmediato (Openpay) — sin
                    // esto, un cliente sin tarjeta guardada llegaría hasta
                    // "Generar guía" para enterarse ahí de que le falta (ver
                    // el aviso más abajo). Siempre visible para ese esquema,
                    // tenga o no ya una tarjeta guardada (ver README,
                    // requisito confirmado con el cliente).
                    if (_clienteSeleccionado?.tipoPago == TipoPagoCliente.pagoInmediato) ...[
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Tarjeta guardada',
                        icon: Icon(
                          _clienteSeleccionado!.tieneTarjetaGuardada
                              ? Icons.credit_card
                              : Icons.credit_card_off_outlined,
                        ),
                        onPressed: () async {
                          final cliente = _clienteSeleccionado!;
                          await Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => GestionarMetodoPagoPage(cliente: cliente)),
                          );
                          await _refrescarCliente(cliente.id);
                        },
                      ),
                    ],
                  ],
                ),
                if (_conflictoCuentaExclusiva) ...[
                  const SizedBox(height: 8),
                  Text(
                    'El cliente "${_clienteSeleccionado!.razonSocial}" solo puede facturarse contra una cuenta '
                    'específica, distinta a la que elegiste. Regresa y elige la opción de esa cuenta para este cliente.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Theme.of(context).colorScheme.error),
                  ),
                ],
                const SizedBox(height: 20),
              ],
              if (_opcionElegida?.soportaRecoleccion == true) ...[
                CheckboxListTile(
                  value: _solicitarRecoleccion,
                  onChanged: (valor) => setState(() => _solicitarRecoleccion = valor ?? false),
                  controlAffinity: ListTileControlAffinity.leading,
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Solicitar recolección a domicilio'),
                ),
                const SizedBox(height: 12),
              ],
              Text('Remitente', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              TextFormField(
                controller: _remitenteNombreController,
                decoration: const InputDecoration(labelText: 'Nombre'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _remitenteDireccionController,
                decoration: const InputDecoration(labelText: 'Calle'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _remitenteNumeroExteriorController,
                      decoration: const InputDecoration(labelText: 'Núm. exterior'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _remitenteNumeroInteriorController,
                      decoration: const InputDecoration(labelText: 'Núm. interior (opcional)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _remitenteColoniaController,
                decoration: const InputDecoration(labelText: 'Colonia'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _remitenteCiudadController,
                      decoration: const InputDecoration(labelText: 'Ciudad (opcional)'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _remitenteEstadoController,
                      decoration: const InputDecoration(labelText: 'Estado (opcional)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _remitenteTelefonoController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Teléfono (opcional, requerido por Manuable)'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _remitenteEmailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email (opcional, requerido por Manuable)'),
              ),
              const SizedBox(height: 20),
              Text('Destinatario', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              TextFormField(
                controller: _destinatarioNombreController,
                decoration: const InputDecoration(labelText: 'Nombre'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _destinatarioDireccionController,
                decoration: const InputDecoration(labelText: 'Calle'),
                validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _destinatarioNumeroExteriorController,
                      decoration: const InputDecoration(labelText: 'Núm. exterior'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _destinatarioNumeroInteriorController,
                      decoration: const InputDecoration(labelText: 'Núm. interior (opcional)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _destinatarioColoniaController,
                decoration: const InputDecoration(labelText: 'Colonia'),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: TextFormField(
                      controller: _destinatarioCiudadController,
                      decoration: const InputDecoration(labelText: 'Ciudad (opcional)'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextFormField(
                      controller: _destinatarioEstadoController,
                      decoration: const InputDecoration(labelText: 'Estado (opcional)'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _destinatarioTelefonoController,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'Teléfono (opcional, requerido por Manuable)'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _destinatarioEmailController,
                keyboardType: TextInputType.emailAddress,
                decoration: const InputDecoration(labelText: 'Email (opcional, requerido por Manuable)'),
              ),
              const SizedBox(height: 20),
              Text('Contenido del paquete', style: Theme.of(context).textTheme.titleSmall),
              const SizedBox(height: 8),
              TextFormField(
                controller: _contenidoController,
                decoration: const InputDecoration(labelText: 'Descripción breve (opcional)', hintText: 'Ej. Ropa, calzado...'),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _valorDeclaradoController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Valor declarado del paquete (opcional, requerido por Manuable)',
                  hintText: 'Para seguro/aduana — debe ser mayor a 0',
                  prefixText: '\$ ',
                ),
              ),
              if (!_esAgente) ...[
                const SizedBox(height: 20),
                Text('Precio de venta', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _precioManualController,
                  enabled: _cotizacion?.estado != EstadoCotizacion.aceptada,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  autovalidateMode: AutovalidateMode.onUserInteraction,
                  decoration: InputDecoration(
                    labelText: 'Precio a cobrar (opcional, sin IVA)',
                    prefixText: '\$ ',
                    helperText: 'Sugerido: ${_formatoMoneda.format(_cotizacion!.precioCotizado)}. '
                        'Puedes cobrar más, nunca menos. Vacío = sugerido.',
                    helperMaxLines: 2,
                  ),
                  validator: (v) {
                    final texto = (v ?? '').trim();
                    if (texto.isEmpty) return null;
                    final precio = _precioManual;
                    if (precio == null || precio <= 0) return 'Captura un número válido, p. ej. 250.00';
                    if (precio + 0.004 < _cotizacion!.precioCotizado) {
                      return 'No puede ser menor al sugerido (${_formatoMoneda.format(_cotizacion!.precioCotizado)}).';
                    }
                    return null;
                  },
                  onChanged: (_) => setState(() {}),
                ),
              ],
              const SizedBox(height: 20),
              if (_clienteSeleccionado?.tipoPago == TipoPagoCliente.pagoInmediato &&
                  _clienteSeleccionado?.tieneTarjetaGuardada != true) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.errorContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Este cliente paga por evento (Openpay) y todavía no tiene una tarjeta guardada — '
                        'hace falta para poder generar la guía.',
                        style: TextStyle(color: Theme.of(context).colorScheme.onErrorContainer),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: () async {
                          final cliente = _clienteSeleccionado!;
                          await Navigator.of(context).push(
                            MaterialPageRoute(builder: (_) => GestionarMetodoPagoPage(cliente: cliente)),
                          );
                          await _refrescarCliente(cliente.id);
                        },
                        icon: const Icon(Icons.add_card_outlined),
                        label: const Text('Agregar tarjeta'),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
              ],
              FilledButton(
                onPressed: _cargandoAccion ||
                        (_clienteSeleccionado?.tipoPago == TipoPagoCliente.pagoInmediato &&
                            _clienteSeleccionado?.tieneTarjetaGuardada != true)
                    ? null
                    : _generarGuia,
                child: _cargandoAccion
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Generar guía'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Transportistas reales confirmados (2026-09-06) que NO aceptan
  /// cancelaciones ni reembolsan el costo de un envío ya generado ante
  /// ellos — espejo, del lado de Flutter, de la misma lista en
  /// CancelarGuiaCommandHandler (ver backend). Se muestra aquí, en la
  /// pantalla de confirmación, para que quien genera la guía lo sepa DE
  /// ENTRADA — "sobre aviso no hay engaño" — en vez de enterarse hasta que
  /// intenta cancelar.
  ///
  /// Corrección (2026-09-06, segunda parte): esto comparaba por
  /// proveedorCodigo (el intermediario) — eso se le escapa a Manuable: si
  /// Manuable enruta un envío por Estafeta, proveedorCodigo es "MANUABLE",
  /// no "VENTROMODA", y el aviso nunca aparecía aunque el transportista real
  /// siga siendo el mismo que no reembolsa. Ahora se compara por el
  /// TRANSPORTISTA REAL (paqueteriaReal cuando Manuable lo reporta, o el
  /// mapeo de abajo para un proveedor de una sola paquetería como
  /// Ventromoda), sin importar el intermediario.
  static const _transportistasSinReembolsoAlCancelar = {'ESTAFETA'};

  /// Proveedores de una sola paquetería cuyo transportista real no viene en
  /// [OpcionCotizacionDto.paqueteriaReal] porque ya se sabe de antemano por
  /// el proveedor mismo (ver el comentario de ese campo en el modelo).
  static const _transportistaPorProveedorDirecto = {'VENTROMODA': 'Estafeta'};

  String? _resolverTransportistaReal(OpcionCotizacionDto? opcion) {
    if (opcion == null) return null;
    if (opcion.paqueteriaReal != null && opcion.paqueteriaReal!.isNotEmpty) return opcion.paqueteriaReal;
    return _transportistaPorProveedorDirecto[opcion.proveedorCodigo.toUpperCase()];
  }

  Widget _construirConfirmacion() {
    final guia = _guiaGenerada!;
    final transportistaReal = _resolverTransportistaReal(_opcionElegida);
    final proveedorSinReembolso = transportistaReal != null &&
        _transportistasSinReembolsoAlCancelar.contains(transportistaReal.toUpperCase());
    final nombrePaqueteria = transportistaReal ?? _opcionElegida?.proveedorNombre;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.check_circle, color: Colors.green.shade600, size: 56),
            const SizedBox(height: 12),
            Text('¡Guía generada!', style: Theme.of(context).textTheme.titleLarge),
            if (proveedorSinReembolso) ...[
              const SizedBox(height: 16),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.amber.shade50,
                  border: Border.all(color: Colors.amber.shade700),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.warning_amber_rounded, color: Colors.amber.shade900),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Aviso: ${nombrePaqueteria ?? 'esta paquetería'} no acepta cancelaciones ni '
                        'reembolsa envíos ya generados. Si el cliente cancela, ese costo no se '
                        'recupera del proveedor.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.amber.shade900),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 16),
            _filaDato('Número de guía', guia.numeroGuia ?? '—', destacado: true),
            _filaDato('Estado', guia.estado.etiqueta),
            _filaDato('De', guia.origen),
            _filaDato('A', guia.destino),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(
                  builder: (_) => PdfGuiaPage(guiaId: guia.id, numeroGuia: guia.numeroGuia),
                ),
              ),
              icon: const Icon(Icons.picture_as_pdf_outlined),
              label: const Text('Ver / compartir guía (PDF)'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _reiniciarFlujo,
              child: const Text('Nueva cotización'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filaDato(String etiqueta, String valor, {bool destacado = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(etiqueta, style: Theme.of(context).textTheme.bodyMedium),
          Text(
            valor,
            style: destacado
                ? Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold)
                : Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

/// Kilos sin decimales de más (7 → "7", 4.59 → "4.59").
String _formatoKg(double kg) => NumberFormat('#,##0.##', 'es_MX').format(kg);

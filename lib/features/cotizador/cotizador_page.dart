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
import '../../services/clientes_service.dart';
import '../../services/cotizaciones_service.dart';
import '../../services/guias_service.dart';
import '../guias/pdf_guia_page.dart';
import '../pagos/gestionar_metodo_pago_page.dart';

enum _PasoCotizador { formulario, opciones, cotizada, formularioGuia, confirmada }

final _formatoMoneda = NumberFormat.currency(locale: 'es_MX', symbol: r'$');
final _formatoFecha = DateFormat('d MMM y, HH:mm', 'es_MX');

/// Flujo completo del cotizador: elegir cliente/paquetería-cuenta, origen y
/// destino, peso/dimensiones → cotizar (no vinculante) → aceptar o rechazar
/// → si se acepta, capturar remitente/destinatario y generar la guía real →
/// confirmación con número de guía.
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

  _PasoCotizador _paso = _PasoCotizador.formulario;
  bool _cargandoDatosIniciales = true;
  bool _cargandoAccion = false;

  /// CuentaId de la opción que se está procesando ahora mismo (mientras se
  /// llama a _elegirOpcion) — permite mostrar "Procesando..." solo en la
  /// tarjeta que el usuario tocó, en vez de dejarlo con duda sobre qué
  /// opción eligió mientras dura la llamada real a la paquetería.
  String? _cuentaIdProcesando;
  String? _mensajeError;

  List<ClienteFinalDto> _clientes = [];
  ClienteFinalDto? _clienteSeleccionado;
  List<OpcionCotizacionDto> _opciones = [];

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
    super.dispose();
  }

  String get _vendedorId => ref.read(authControllerProvider).valueOrNull!.usuarioId;

  /// true si quien cotiza debe además cubrirse con el tarifario de mostrador
  /// como respaldo intermedio (ver [_usuarioAgrupadorIdParaTarifario] y
  /// ITarifarioRepository.ObtenerAplicableAsync, cuya prioridad es cliente >
  /// grupo/agrupador > mostrador > predeterminado): Mostrador (legacy) o
  /// Agente. Un Agente recién registrado depende por default del vendedor
  /// mostrador reservado, que normalmente no tiene su propio tarifario de
  /// grupo — así que en la práctica cae aquí, al de mostrador. En cuanto un
  /// Administrador lo reasigna a un vendedor real CON tarifario propio, ese
  /// tarifario de grupo gana de todos modos (mayor prioridad), así que esta
  /// bandera deja de importar para ese caso sin que haya que tocar nada aquí.
  bool get _esMostrador {
    final sesion = ref.read(authControllerProvider).valueOrNull;
    return sesion?.esMostrador == true || sesion?.esAgente == true;
  }

  /// El tarifario "de grupo" (ver ITarifarioRepository.ObtenerAplicableAsync)
  /// está ligado al id del VENDEDOR dueño de la lista de precios negociada,
  /// nunca al de quien cotiza directamente — así que la clave correcta es:
  /// el propio id si es un Vendedor independiente (o Administrador, que no
  /// tiene agrupador), o el id de [SesionUsuario.usuarioAgrupadorId] si
  /// pertenece a uno (un Agente, o un Vendedor miembro de un grupo/pool) —
  /// ambos casos heredan el tarifario de SU vendedor, no cotizan con uno
  /// propio. Mostrador e Invitado no tienen ninguna lista propia ni
  /// agrupador: Mostrador cae al tarifario de mostrador del proveedor (ver
  /// [_esMostrador], que sí se manda) e Invitado directo al predeterminado
  /// (el más costoso).
  String? get _usuarioAgrupadorIdParaTarifario {
    final sesion = ref.read(authControllerProvider).valueOrNull;
    if (sesion == null || sesion.esMostrador || sesion.esInvitado) return null;
    if (sesion.usuarioAgrupadorId != null) return sesion.usuarioAgrupadorId;
    return _vendedorId;
  }

  Future<void> _cargarDatosIniciales() async {
    setState(() {
      _cargandoDatosIniciales = true;
      _mensajeError = null;
    });
    try {
      final clientes = await ref.read(clientesServiceProvider).listarPorVendedor(_vendedorId);
      setState(() => _clientes = clientes);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoDatosIniciales = false);
    }
  }

  /// Vuelve a consultar un cliente y actualiza su copia en [_clientes] (y en
  /// [_clienteSeleccionado], si es el mismo) — se usa después de gestionar
  /// su tarjeta de Openpay (ver el botón de tarjeta en
  /// _elegirClienteYAceptar y el aviso en _construirFormularioGuia) para
  /// reflejar tieneTarjetaGuardada tal como quedó en el backend.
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
    TipoPagoCliente tipoPago = TipoPagoCliente.pagoInmediato;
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
                    DropdownButtonFormField<TipoPagoCliente>(
                      initialValue: tipoPago,
                      decoration: const InputDecoration(labelText: 'Forma de pago'),
                      items: TipoPagoCliente.values
                          .map((t) => DropdownMenuItem(value: t, child: Text(t.etiqueta)))
                          .toList(),
                      onChanged: (valor) => setDialogState(() => tipoPago = valor ?? tipoPago),
                    ),
                    if (tipoPago == TipoPagoCliente.credito) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: limiteCreditoController,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(labelText: 'Límite de crédito (MXN)'),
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
                                  tipoPago: tipoPago,
                                  vendedorId: _vendedorId,
                                  rfc: rfcController.text.trim().isEmpty ? null : rfcController.text.trim(),
                                  limiteCredito: limiteCreditoController.text.trim().isEmpty
                                      ? null
                                      : double.tryParse(limiteCreditoController.text.trim()),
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
              usuarioAgrupadorId: _usuarioAgrupadorIdParaTarifario,
              esMostrador: _esMostrador,
            ),
          );
      if (opciones.isEmpty) {
        setState(() => _mensajeError =
            'Ninguna cuenta activa pudo cotizar este envío en este momento. Intenta de nuevo más tarde o contacta al administrador.');
        return;
      }
      setState(() {
        _opciones = opciones;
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

  Future<void> _elegirOpcion(OpcionCotizacionDto opcion) async {
    setState(() {
      _cargandoAccion = true;
      _cuentaIdProcesando = opcion.cuentaId;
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
              usuarioAgrupadorId: _usuarioAgrupadorIdParaTarifario,
              esMostrador: _esMostrador,
            ),
          );
      setState(() {
        _cotizacion = cotizacion;
        _opciones = [];
        _paso = _PasoCotizador.cotizada;
      });
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) {
        setState(() {
          _cargandoAccion = false;
          _cuentaIdProcesando = null;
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

  /// Un Agente nunca elige cliente: el Agente ES el cliente final (ClienteFinal.UsuarioId,
  /// ligado 1:1 desde que se registró) — el backend lo resuelve solo a
  /// partir del JWT cuando se manda null (ver AceptarCotizacionCommand).
  /// Cualquier otro rol con cartera propia (Vendedor, Mostrador,
  /// Administrador) sí pasa por el diálogo de elegir/crear cliente.
  Future<void> _aceptarSegunRol() async {
    final sesion = ref.read(authControllerProvider).valueOrNull;
    if (sesion != null && sesion.esAgente) {
      await _aceptarCotizacion(null);
    } else {
      await _elegirClienteYAceptar();
    }
  }

  /// El cliente final es un dato de facturación: no hacía falta para
  /// cotizar, así que se pide (o se da de alta) hasta este momento, justo
  /// antes de aceptar. Muestra un diálogo para elegir uno existente o crear
  /// uno nuevo (reutilizando el mismo formulario de alta), y hasta entonces
  /// llama a aceptar. Nunca se llama para un Agente — ver [_aceptarSegunRol].
  Future<void> _elegirClienteYAceptar() async {
    final formKey = GlobalKey<FormState>();
    ClienteFinalDto? clienteElegido = _clienteSeleccionado;

    final confirmado = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: const Text('Cliente para facturación'),
            content: Form(
              key: formKey,
              child: Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<ClienteFinalDto>(
                      initialValue: clienteElegido,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Cliente'),
                      items: _clientes
                          .map((c) => DropdownMenuItem(value: c, child: Text(c.razonSocial, overflow: TextOverflow.ellipsis)))
                          .toList(),
                      onChanged: (valor) => setDialogState(() => clienteElegido = valor),
                      validator: (valor) => valor == null ? 'Elige un cliente.' : null,
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Nuevo cliente',
                    icon: const Icon(Icons.person_add_alt_1),
                    onPressed: () async {
                      await _abrirDialogoNuevoCliente();
                      setDialogState(() => clienteElegido = _clienteSeleccionado);
                    },
                  ),
                  // Solo para esquema de pago inmediato (Openpay) — sin
                  // esto, un cliente sin tarjeta guardada llegaría hasta
                  // "Generar guía" para enterarse ahí de que le falta (ver
                  // el aviso en _construirFormularioGuia). Siempre visible
                  // para ese esquema, tenga o no ya una tarjeta guardada
                  // (ver README, requisito confirmado con el cliente).
                  if (clienteElegido?.tipoPago == TipoPagoCliente.pagoInmediato) ...[
                    const SizedBox(width: 4),
                    IconButton(
                      tooltip: 'Tarjeta guardada',
                      icon: Icon(
                        clienteElegido!.tieneTarjetaGuardada ? Icons.credit_card : Icons.credit_card_off_outlined,
                      ),
                      onPressed: () async {
                        final clienteActual = clienteElegido!;
                        await Navigator.of(dialogContext).push(
                          MaterialPageRoute(builder: (_) => GestionarMetodoPagoPage(cliente: clienteActual)),
                        );
                        await _refrescarCliente(clienteActual.id);
                        setDialogState(() => clienteElegido = _clientes.firstWhere(
                              (c) => c.id == clienteActual.id,
                              orElse: () => clienteActual,
                            ));
                      },
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () {
                  if (!formKey.currentState!.validate()) return;
                  Navigator.of(dialogContext).pop(true);
                },
                child: const Text('Continuar'),
              ),
            ],
          ),
        );
      },
    );

    if (confirmado != true || clienteElegido == null) return;
    setState(() => _clienteSeleccionado = clienteElegido);
    await _aceptarCotizacion(clienteElegido!.id);
  }

  /// [clienteFinalId] null solo para un Agente (ver [_aceptarSegunRol]) — el
  /// backend lo resuelve solo a partir del JWT en ese caso.
  Future<void> _aceptarCotizacion(String? clienteFinalId) async {
    setState(() {
      _cargandoAccion = true;
      _mensajeError = null;
    });
    try {
      final cotizacion = await ref.read(cotizacionesServiceProvider).aceptar(_cotizacion!.id, clienteFinalId);
      setState(() {
        _cotizacion = cotizacion;
        _paso = _PasoCotizador.formularioGuia;
      });
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoAccion = false);
    }
  }

  Future<void> _generarGuia() async {
    if (!_formKeyGuia.currentState!.validate()) return;

    setState(() {
      _cargandoAccion = true;
      _mensajeError = null;
    });
    try {
      final guia = await ref.read(guiasServiceProvider).generar(
            GenerarGuiaRequest(
              cotizacionId: _cotizacion!.id,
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
            ),
          );
      setState(() {
        _guiaGenerada = guia;
        _paso = _PasoCotizador.confirmada;
      });
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoAccion = false);
    }
  }

  void _reiniciarFlujo() {
    setState(() {
      _paso = _PasoCotizador.formulario;
      _cotizacion = null;
      _guiaGenerada = null;
      _clienteSeleccionado = null;
      _opciones = [];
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
  }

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
              _PasoCotizador.cotizada => _construirCotizacionMostrada(),
              _PasoCotizador.formularioGuia => _construirFormularioGuia(),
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

  /// Ícono y color por paquetería REAL (Estafeta/FedEx/DHL/...), para que la
  /// tarjeta de cada opción se sienta ligada a la paquetería que de verdad
  /// hará el envío y no al proveedor intermediario (Manuable/Ventromoda),
  /// que nunca se muestra tal cual. Mientras no tengamos logos reales, esto
  /// da una identidad visual consistente por paquetería. Cuando no hay
  /// paquetería real (proveedores sin integración propia, StubCarrierAdapter)
  /// cae en el ícono genérico.
  (IconData, Color) _iconoPaqueteria(String? paqueteria) {
    switch (paqueteria?.toUpperCase()) {
      case 'ESTAFETA':
        return (Icons.local_shipping, Colors.deepPurple);
      case 'FEDEX':
        return (Icons.flight_takeoff, Colors.indigo);
      case 'DHL':
        return (Icons.public, Colors.amber.shade800);
      case 'UPS':
        return (Icons.local_shipping, Colors.brown);
      default:
        return (Icons.local_shipping_outlined, Colors.blueGrey);
    }
  }

  Widget _tarjetaOpcion(OpcionCotizacionDto opcion) {
    final (icono, color) = _iconoPaqueteria(opcion.paqueteriaReal);
    // proveedorNombre es el proveedor intermediario (Manuable/Ventromoda) y
    // no debe mostrarse tal cual: cuando el backend pudo determinar la
    // paquetería real (ver OpcionCotizacionDto.paqueteriaReal), se muestra
    // esa en su lugar — solo cae de vuelta a proveedorNombre para
    // proveedores sin paquetería real detrás (el servidor de prueba/Stub).
    final nombreMostrado = opcion.paqueteriaReal ?? opcion.proveedorNombre;
    final procesandoEstaOpcion = _cuentaIdProcesando == opcion.cuentaId;
    // Corrección: esto antes era un ListTile (leading/title/subtitle/trailing)
    // — Material le impone una altura fija según si el tile es de una o dos
    // líneas, y esa altura fija se quedó corta al agregarle el ícono de la
    // paquetería (CircleAvatar) más el botón con spinner, provocando un
    // "RenderFlex overflowed" en la columna del precio/botón (la franja
    // amarilla/negra de la captura). Un Row/Column propio con su propio
    // Padding no tiene esa altura impuesta: crece según lo que su contenido
    // necesite, así que no puede haber overflow por falta de espacio vertical.
    return Card(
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
              backgroundColor: color.withOpacity(0.15),
              foregroundColor: color,
              child: Icon(icono),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(nombreMostrado, style: const TextStyle(fontWeight: FontWeight.w600)),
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
                  _formatoMoneda.format(opcion.precio),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold),
                ),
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

  Widget _construirCotizacionMostrada() {
    final cotizacion = _cotizacion!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Cotización', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            _filaDato('De', cotizacion.origen),
            _filaDato('A', cotizacion.destino),
            _filaDato('Peso', '${cotizacion.pesoKg} kg'),
            const Divider(height: 32),
            _filaDato('Precio', _formatoMoneda.format(cotizacion.precioCotizado), destacado: true),
            if (cotizacion.costoEstimado != null)
              _filaDato('Costo estimado con el proveedor', _formatoMoneda.format(cotizacion.costoEstimado!)),
            _filaDato('Válida hasta', _formatoFecha.format(cotizacion.fechaExpiracion.toLocal())),
            const SizedBox(height: 20),
            Text(
              'Esta cotización no genera ningún compromiso. Solo si al cliente le gusta, acéptala para generar la guía real.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _cargandoAccion ? null : _rechazarCotizacion,
                    child: const Text('Rechazar'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    onPressed: _cargandoAccion ? null : _aceptarSegunRol,
                    child: _cargandoAccion
                        ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Text('Aceptar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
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
              Text('Datos para generar la guía', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 16),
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

  Widget _construirConfirmacion() {
    final guia = _guiaGenerada!;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(Icons.check_circle, color: Colors.green.shade600, size: 56),
            const SizedBox(height: 12),
            Text('¡Guía generada!', style: Theme.of(context).textTheme.titleLarge),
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

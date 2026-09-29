import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/cliente_final.dart';
import '../../models/segmento_comercial.dart';
import '../../models/usuario.dart';
import '../../services/clientes_service.dart';
import '../../services/segmentos_comerciales_service.dart';
import '../../services/usuarios_service.dart';

/// Alta de un cliente final SIN pasar por el Cotizador — desde el menú
/// "Clientes" y desde "Guías masivas" (clientes nuevos que llegan con un
/// lote o con el histórico de guías generadas fuera de la app).
///
/// Todo cliente queda ligado a un vendedor (ClienteFinal.VendedorId):
/// - [vendedorIdFijo] lleno → Vendedor/Agente/Mostrador dándose de alta un
///   cliente a sí mismo (el backend rechaza cualquier otro id, ver
///   RegistrarClienteCommandHandler). No se muestra selector.
/// - [vendedorIdFijo] null → Administrador: elige el vendedor de una lista
///   (se carga aquí mismo), preseleccionando [vendedorInicialId] si viene.
///
/// Antes de guardar busca clientes parecidos (por RFC, o por razón social si
/// no hay RFC) y, si encuentra, pide confirmar — para no duplicar clientes
/// al capturar muchos de golpe.
///
/// Regresa el [ClienteFinalDto] creado, o null si se canceló. Úsese con
/// [mostrarAltaClienteDialog].
Future<ClienteFinalDto?> mostrarAltaClienteDialog(
  BuildContext context, {
  String? vendedorIdFijo,
  String? vendedorInicialId,
  Segmento? segmentoInicial,
}) =>
    showDialog<ClienteFinalDto>(
      context: context,
      barrierDismissible: false,
      builder: (_) => AltaClienteDialog(
        vendedorIdFijo: vendedorIdFijo,
        vendedorInicialId: vendedorInicialId,
        segmentoInicial: segmentoInicial,
      ),
    );

class AltaClienteDialog extends ConsumerStatefulWidget {
  const AltaClienteDialog({
    super.key,
    this.vendedorIdFijo,
    this.vendedorInicialId,
    this.segmentoInicial,
  });

  final String? vendedorIdFijo;
  final String? vendedorInicialId;
  final Segmento? segmentoInicial;

  @override
  ConsumerState<AltaClienteDialog> createState() => _AltaClienteDialogState();
}

class _AltaClienteDialogState extends ConsumerState<AltaClienteDialog> {
  final _formKey = GlobalKey<FormState>();
  final _razonSocial = TextEditingController();
  final _email = TextEditingController();
  final _rfc = TextEditingController();
  final _limiteCredito = TextEditingController();
  final _diasCredito = TextEditingController();

  List<UsuarioDto> _vendedores = const [];
  bool _cargandoVendedores = false;
  String? _vendedorId;
  late Segmento _segmento;

  /// true cuando el usuario ya cambió el segmento a mano — a partir de ahí,
  /// cambiar de vendedor ya no le pisa el segmento con el de ese vendedor.
  bool _segmentoElegidoAMano = false;

  bool _guardando = false;
  String? _error;

  /// Clientes parecidos encontrados en el último intento de guardar; si no
  /// está vacío, el botón pasa a "Guardar de todos modos".
  List<ClienteFinalDto> _parecidos = const [];
  bool _duplicadoConfirmado = false;

  bool get _esAdmin => widget.vendedorIdFijo == null;

  @override
  void initState() {
    super.initState();
    _segmento = widget.segmentoInicial ?? SegmentosDeSistema.l2Registrado;
    if (_esAdmin) {
      _vendedorId = widget.vendedorInicialId;
      _cargarVendedores();
    } else {
      _vendedorId = widget.vendedorIdFijo;
      if (widget.segmentoInicial == null) _cargarSegmentoPropio();
    }
  }

  /// Vendedor dándose de alta un cliente a sí mismo: arranca con su
  /// Usuario.SegmentoPorDefecto (mismo criterio que el Cotizador). Si no se
  /// puede consultar (p. ej. rol sin acceso), se queda con L2 Registrado.
  Future<void> _cargarSegmentoPropio() async {
    try {
      final yo = await ref.read(usuariosServiceProvider).obtener(widget.vendedorIdFijo!);
      if (mounted && !_segmentoElegidoAMano && yo.segmentoPorDefecto != null) {
        setState(() => _segmento = yo.segmentoPorDefecto!);
      }
    } on ApiException {
      // No es crítico.
    }
  }

  @override
  void dispose() {
    _razonSocial.dispose();
    _email.dispose();
    _rfc.dispose();
    _limiteCredito.dispose();
    _diasCredito.dispose();
    super.dispose();
  }

  Future<void> _cargarVendedores() async {
    setState(() => _cargandoVendedores = true);
    try {
      final vendedores = await ref.read(usuariosServiceProvider).listarVendedores();
      vendedores.sort((a, b) => a.nombre.toLowerCase().compareTo(b.nombre.toLowerCase()));
      if (!mounted) return;
      setState(() {
        _vendedores = vendedores;
        if (_vendedorId != null && !vendedores.any((v) => v.id == _vendedorId)) _vendedorId = null;
        _aplicarSegmentoDelVendedor();
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargandoVendedores = false);
    }
  }

  void _aplicarSegmentoDelVendedor() {
    if (_segmentoElegidoAMano || widget.segmentoInicial != null) return;
    final vendedor = _vendedores.where((v) => v.id == _vendedorId).firstOrNull;
    _segmento = vendedor?.segmentoPorDefecto ?? SegmentosDeSistema.l2Registrado;
  }

  static final _regexRfc = RegExp(r'^[A-ZÑ&]{3,4}\d{6}[A-Z0-9]{3}$');

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    if (_vendedorId == null) {
      setState(() => _error = 'Elige el vendedor al que queda ligado el cliente.');
      return;
    }

    setState(() {
      _guardando = true;
      _error = null;
    });

    final razonSocial = _razonSocial.text.trim();
    final rfc = _rfc.text.trim().toUpperCase();

    // 1) Posibles duplicados (solo la primera vez; si ya los vio, sigue).
    if (!_duplicadoConfirmado) {
      try {
        final encontrados = await ref.read(clientesServiceProvider).buscar(texto: rfc.isNotEmpty ? rfc : razonSocial);
        final parecidos = encontrados.where((c) {
          if (rfc.isNotEmpty && (c.rfc ?? '').toUpperCase() == rfc) return true;
          return c.razonSocial.trim().toLowerCase() == razonSocial.toLowerCase();
        }).toList();
        if (parecidos.isNotEmpty) {
          if (!mounted) return;
          setState(() {
            _parecidos = parecidos;
            _guardando = false;
          });
          return;
        }
      } on ApiException {
        // Si la búsqueda falla (o el rol no tiene acceso al buscador
        // global, p. ej. un Vendedor) no bloquea el alta; solo se pierde el
        // aviso.
      }
    }

    // 2) Alta.
    try {
      final catalogo = ref.read(segmentosComercialesProvider).valueOrNull ?? const <SegmentoComercialDto>[];
      final esCredito = catalogo.porCodigo(_segmento)?.esquemaLiquidacion == TipoPagoCliente.credito;
      final cliente = await ref.read(clientesServiceProvider).registrar(
            RegistrarClienteRequest(
              razonSocial: razonSocial,
              email: _email.text.trim(),
              segmento: _segmento,
              vendedorId: _vendedorId!,
              rfc: rfc.isEmpty ? null : rfc,
              limiteCredito: esCredito && _limiteCredito.text.trim().isNotEmpty
                  ? double.tryParse(_limiteCredito.text.trim())
                  : null,
              diasCredito: esCredito && _diasCredito.text.trim().isNotEmpty ? int.tryParse(_diasCredito.text.trim()) : null,
            ),
          );
      if (mounted) Navigator.of(context).pop(cliente);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _guardando = false;
          _error = e.mensaje;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final catalogo = ref.watch(segmentosComercialesProvider).valueOrNull ?? const <SegmentoComercialDto>[];
    final esCredito = catalogo.porCodigo(_segmento)?.esquemaLiquidacion == TipoPagoCliente.credito;

    return AlertDialog(
      title: const Text('Nuevo cliente'),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_error != null) ErrorBanner(mensaje: _error!),
                if (_esAdmin) ...[
                  _cargandoVendedores
                      ? const LinearProgressIndicator()
                      : DropdownButtonFormField<String>(
                          initialValue: _vendedorId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Vendedor',
                            prefixIcon: Icon(Icons.groups_outlined),
                            helperText: 'El cliente queda en la cartera de este vendedor.',
                          ),
                          items: _vendedores
                              .map((v) => DropdownMenuItem(value: v.id, child: Text(v.nombre, overflow: TextOverflow.ellipsis)))
                              .toList(),
                          validator: (v) => v == null ? 'Elige el vendedor.' : null,
                          onChanged: _guardando
                              ? null
                              : (v) => setState(() {
                                    _vendedorId = v;
                                    _aplicarSegmentoDelVendedor();
                                  }),
                        ),
                  const SizedBox(height: 12),
                ],
                TextFormField(
                  controller: _razonSocial,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'Razón social / nombre'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                  onChanged: (_) => _limpiarAvisoDuplicado(),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _email,
                  keyboardType: TextInputType.emailAddress,
                  decoration: const InputDecoration(labelText: 'Correo electrónico'),
                  validator: (v) {
                    final t = (v ?? '').trim();
                    if (t.isEmpty) return 'Requerido.';
                    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(t)) return 'Correo no válido.';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _rfc,
                  textCapitalization: TextCapitalization.characters,
                  decoration: const InputDecoration(labelText: 'RFC (opcional)'),
                  validator: (v) {
                    final t = (v ?? '').trim().toUpperCase();
                    if (t.isEmpty) return null;
                    return _regexRfc.hasMatch(t) ? null : 'RFC no válido (12 o 13 caracteres).';
                  },
                  onChanged: (_) => _limpiarAvisoDuplicado(),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<Segmento>(
                  key: ValueKey('segmento-$_segmento'),
                  initialValue: _segmento,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Segmento'),
                  items: segmentosParaSeleccionar(catalogo, _segmento)
                      .map((s) => DropdownMenuItem(value: s.codigo, child: Text(s.nombre)))
                      .toList(),
                  onChanged: _guardando
                      ? null
                      : (v) => setState(() {
                            _segmento = v ?? _segmento;
                            _segmentoElegidoAMano = true;
                          }),
                ),
                if (esCredito) ...[
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _limiteCredito,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(labelText: 'Límite de crédito (MXN)'),
                    validator: (v) {
                      final t = (v ?? '').trim();
                      if (t.isEmpty) return null;
                      final n = double.tryParse(t);
                      return (n == null || n < 0) ? 'Número mayor o igual a 0.' : null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _diasCredito,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Días de crédito'),
                    validator: (v) {
                      final t = (v ?? '').trim();
                      if (t.isEmpty) return null;
                      final n = int.tryParse(t);
                      return (n == null || n <= 0) ? 'Número entero mayor a 0.' : null;
                    },
                  ),
                ],
                if (_parecidos.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.amber.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Ya existe un cliente parecido:', style: TextStyle(fontWeight: FontWeight.bold)),
                        const SizedBox(height: 4),
                        for (final c in _parecidos.take(5))
                          Text('• ${c.razonSocial}${(c.rfc ?? '').isNotEmpty ? ' · ${c.rfc}' : ''} · ${c.email}'),
                        const SizedBox(height: 4),
                        const Text('Si es el mismo, cancela y búscalo en la lista. Si de verdad es otro, guárdalo de todos modos.'),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Text(
                  'Teléfono y datos fiscales para CFDI (régimen, uso, CP) se completan después tocando al cliente en la lista.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _guardando
              ? null
              : () {
                  if (_parecidos.isNotEmpty) _duplicadoConfirmado = true;
                  _guardar();
                },
          child: _guardando
              ? const SizedBox(height: 18, width: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : Text(_parecidos.isNotEmpty ? 'Guardar de todos modos' : 'Guardar'),
        ),
      ],
    );
  }

  void _limpiarAvisoDuplicado() {
    if (_parecidos.isEmpty && !_duplicadoConfirmado) return;
    setState(() {
      _parecidos = const [];
      _duplicadoConfirmado = false;
    });
  }
}

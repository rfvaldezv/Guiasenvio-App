import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/empresa.dart';
import '../../services/empresa_service.dart';

/// Panel de Administrador: captura/edita el catálogo de empresa (una sola
/// fila) — datos generales, domicilio y los datos fiscales del emisor que
/// necesita el timbrado de CFDI (ver EmpresaController/SolucionFactibleInvoicingService
/// en el backend). La contraseña del CSD se maneja aparte (ver
/// [_ActualizarPasswordCsdDialog] más abajo), igual que las credenciales de
/// proveedor de una Cuenta: nunca se regresa en texto plano, así que ese
/// diálogo es la única forma de capturarla/corregirla.
class EmpresaPage extends ConsumerStatefulWidget {
  const EmpresaPage({super.key});

  @override
  ConsumerState<EmpresaPage> createState() => _EmpresaPageState();
}

class _EmpresaPageState extends ConsumerState<EmpresaPage> {
  final _formKey = GlobalKey<FormState>();

  final _nombreComercialCtrl = TextEditingController();
  final _telefonoCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _calleCtrl = TextEditingController();
  final _numeroExteriorCtrl = TextEditingController();
  final _numeroInteriorCtrl = TextEditingController();
  final _coloniaCtrl = TextEditingController();
  final _ciudadCtrl = TextEditingController();
  final _estadoCtrl = TextEditingController();
  final _codigoPostalCtrl = TextEditingController();
  final _razonSocialCtrl = TextEditingController();
  final _rfcCtrl = TextEditingController();
  final _regimenFiscalCtrl = TextEditingController();

  bool _cargando = true;
  bool _guardando = false;
  String? _mensajeError;
  bool _tieneCsdConfigurado = false;
  bool _empresaExiste = false;
  double _tasaIva = 0.16;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  @override
  void dispose() {
    _nombreComercialCtrl.dispose();
    _telefonoCtrl.dispose();
    _emailCtrl.dispose();
    _calleCtrl.dispose();
    _numeroExteriorCtrl.dispose();
    _numeroInteriorCtrl.dispose();
    _coloniaCtrl.dispose();
    _ciudadCtrl.dispose();
    _estadoCtrl.dispose();
    _codigoPostalCtrl.dispose();
    _razonSocialCtrl.dispose();
    _rfcCtrl.dispose();
    _regimenFiscalCtrl.dispose();
    super.dispose();
  }

  void _precargar(EmpresaDto empresa) {
    _nombreComercialCtrl.text = empresa.nombreComercial;
    _telefonoCtrl.text = empresa.telefono ?? '';
    _emailCtrl.text = empresa.email ?? '';
    _calleCtrl.text = empresa.calle;
    _numeroExteriorCtrl.text = empresa.numeroExterior ?? '';
    _numeroInteriorCtrl.text = empresa.numeroInterior ?? '';
    _coloniaCtrl.text = empresa.colonia ?? '';
    _ciudadCtrl.text = empresa.ciudad;
    _estadoCtrl.text = empresa.estado;
    _codigoPostalCtrl.text = empresa.codigoPostal;
    _razonSocialCtrl.text = empresa.razonSocial;
    _rfcCtrl.text = empresa.rfc;
    _regimenFiscalCtrl.text = empresa.regimenFiscal;
    _tieneCsdConfigurado = empresa.tieneCsdConfigurado;
    _empresaExiste = true;
    _tasaIva = empresa.tasaIva;
  }

  Future<void> _cargar() async {
    setState(() {
      _cargando = true;
      _mensajeError = null;
    });
    try {
      final empresa = await ref.read(empresaServiceProvider).obtener();
      if (empresa != null && mounted) _precargar(empresa);
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final empresa = await ref.read(empresaServiceProvider).guardar(
            GuardarEmpresaRequest(
              nombreComercial: _nombreComercialCtrl.text.trim(),
              razonSocial: _razonSocialCtrl.text.trim(),
              rfc: _rfcCtrl.text.trim(),
              regimenFiscal: _regimenFiscalCtrl.text.trim(),
              calle: _calleCtrl.text.trim(),
              ciudad: _ciudadCtrl.text.trim(),
              estado: _estadoCtrl.text.trim(),
              codigoPostal: _codigoPostalCtrl.text.trim(),
              numeroExterior: _numeroExteriorCtrl.text.trim().isEmpty ? null : _numeroExteriorCtrl.text.trim(),
              numeroInterior: _numeroInteriorCtrl.text.trim().isEmpty ? null : _numeroInteriorCtrl.text.trim(),
              colonia: _coloniaCtrl.text.trim().isEmpty ? null : _coloniaCtrl.text.trim(),
              telefono: _telefonoCtrl.text.trim().isEmpty ? null : _telefonoCtrl.text.trim(),
              email: _emailCtrl.text.trim().isEmpty ? null : _emailCtrl.text.trim(),
            ),
          );
      if (mounted) {
        setState(() {
          _tieneCsdConfigurado = empresa.tieneCsdConfigurado;
          _empresaExiste = true;
          _tasaIva = empresa.tasaIva;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Datos de la empresa guardados.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  static String _porcentaje(double fraccion) {
    final pct = fraccion * 100;
    return pct == pct.roundToDouble() ? pct.toStringAsFixed(0) : pct.toStringAsFixed(2);
  }

  /// Cambia la tasa de IVA vigente — ver Empresa.TasaIva en el backend.
  Future<void> _cambiarTasaIva() async {
    final controller = TextEditingController(text: _porcentaje(_tasaIva));
    final formKey = GlobalKey<FormState>();
    final nuevoPct = await showDialog<double>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tasa de IVA'),
        content: Form(
          key: formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Aplica a facturas y cotizaciones nuevas. Las facturas ya generadas conservan la tasa con la que se crearon.',
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: controller,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'IVA', suffixText: '%'),
                validator: (v) {
                  final n = double.tryParse((v ?? '').trim());
                  if (n == null || n < 0 || n > 50) return 'Captura un porcentaje entre 0 y 50.';
                  return null;
                },
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(dialogContext).pop(), child: const Text('Cancelar')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState!.validate()) {
                Navigator.of(dialogContext).pop(double.parse(controller.text.trim()));
              }
            },
            child: const Text('Guardar'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (nuevoPct == null) return;

    try {
      final empresa = await ref.read(empresaServiceProvider).actualizarTasaIva(nuevoPct / 100);
      if (mounted) {
        setState(() => _tasaIva = empresa.tasaIva);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('IVA actualizado a ${_porcentaje(empresa.tasaIva)}%.')),
        );
      }
    } on ApiException catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.mensaje)));
    }
  }

  Widget _seccionIva(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('IVA vigente: ${_porcentaje(_tasaIva)}%', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 4),
                  Text(
                    _empresaExiste
                        ? 'Se usa en facturas nuevas, en el timbrado del CFDI y para quitar el IVA de las listas de costos que lo traen incluido.'
                        : 'Guarda primero los datos de la empresa para poder cambiarlo.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
            OutlinedButton(onPressed: _empresaExiste ? _cambiarTasaIva : null, child: const Text('Cambiar')),
          ],
        ),
      ),
    );
  }

  Future<void> _abrirDialogoCsd() async {
    final actualizada = await showDialog<EmpresaDto>(
      context: context,
      builder: (_) => _ActualizarPasswordCsdDialog(tieneCsdConfigurado: _tieneCsdConfigurado),
    );
    if (actualizada != null && mounted) {
      setState(() => _tieneCsdConfigurado = actualizada.tieneCsdConfigurado);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_cargando) {
      return const Center(child: CircularProgressIndicator());
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_mensajeError != null) ErrorBanner(mensaje: _mensajeError!),
        Text(
          'Estos datos se usan para timbrar los CFDI de las facturas (emisor) y como contacto general de la plataforma.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _seccion(context, 'Datos generales', [
                TextFormField(
                  controller: _nombreComercialCtrl,
                  decoration: const InputDecoration(labelText: 'Nombre comercial'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _telefonoCtrl,
                        decoration: const InputDecoration(labelText: 'Teléfono (opcional)'),
                        keyboardType: TextInputType.phone,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _emailCtrl,
                        decoration: const InputDecoration(labelText: 'Email (opcional)'),
                        keyboardType: TextInputType.emailAddress,
                      ),
                    ),
                  ],
                ),
              ]),
              const SizedBox(height: 16),
              _seccion(context, 'Domicilio (también es el domicilio fiscal del CFDI)', [
                TextFormField(
                  controller: _calleCtrl,
                  decoration: const InputDecoration(labelText: 'Calle'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _numeroExteriorCtrl,
                        decoration: const InputDecoration(labelText: 'Número ext. (opcional)'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _numeroInteriorCtrl,
                        decoration: const InputDecoration(labelText: 'Número int. (opcional)'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _coloniaCtrl,
                  decoration: const InputDecoration(labelText: 'Colonia (opcional)'),
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _ciudadCtrl,
                        decoration: const InputDecoration(labelText: 'Ciudad'),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _estadoCtrl,
                        decoration: const InputDecoration(labelText: 'Estado'),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _codigoPostalCtrl,
                        decoration: const InputDecoration(labelText: 'Código postal'),
                        keyboardType: TextInputType.number,
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                      ),
                    ),
                  ],
                ),
              ]),
              const SizedBox(height: 16),
              _seccion(context, 'Datos fiscales (emisor de CFDI)', [
                TextFormField(
                  controller: _razonSocialCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Razón social',
                    helperText: 'Exacta como aparece en la constancia de situación fiscal del SAT.',
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: TextFormField(
                        controller: _rfcCtrl,
                        decoration: const InputDecoration(labelText: 'RFC'),
                        textCapitalization: TextCapitalization.characters,
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _regimenFiscalCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Régimen fiscal (clave SAT)',
                          helperText: 'P. ej. 601, 612, 621.',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                      ),
                    ),
                  ],
                ),
              ]),
              const SizedBox(height: 16),
              _seccionCsd(context),
              const SizedBox(height: 16),
              _seccionIva(context),
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _guardando ? null : _guardar,
                child: _guardando
                    ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Guardar'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _seccion(BuildContext context, String titulo, List<Widget> campos) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(titulo, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            ...campos,
          ],
        ),
      ),
    );
  }

  Widget _seccionCsd(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('CSD (Certificado de Sello Digital)', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Los archivos .cer/.key se instalan directo en el servidor (ver README) — aquí solo se captura la contraseña de la llave privada, cifrada antes de guardarse.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  _tieneCsdConfigurado ? Icons.check_circle : Icons.error_outline,
                  color: _tieneCsdConfigurado ? Colors.green : Theme.of(context).colorScheme.error,
                ),
                const SizedBox(width: 8),
                Text(_tieneCsdConfigurado ? 'Contraseña configurada' : 'Contraseña pendiente'),
                const Spacer(),
                OutlinedButton(
                  onPressed: _abrirDialogoCsd,
                  child: Text(_tieneCsdConfigurado ? 'Reemplazar' : 'Configurar'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Diálogo para capturar/reemplazar la contraseña del CSD — el campo siempre
/// empieza vacío (nunca se regresa en texto plano). Al confirmarse, hace pop
/// con el [EmpresaDto] actualizado; si se cancela, hace pop con null.
class _ActualizarPasswordCsdDialog extends ConsumerStatefulWidget {
  const _ActualizarPasswordCsdDialog({required this.tieneCsdConfigurado});

  final bool tieneCsdConfigurado;

  @override
  ConsumerState<_ActualizarPasswordCsdDialog> createState() => _ActualizarPasswordCsdDialogState();
}

class _ActualizarPasswordCsdDialogState extends ConsumerState<_ActualizarPasswordCsdDialog> {
  final _formKey = GlobalKey<FormState>();
  final _passwordCtrl = TextEditingController();
  bool _guardando = false;
  String? _mensajeError;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      final actualizada = await ref
          .read(empresaServiceProvider)
          .actualizarPasswordCsd(ActualizarPasswordCsdRequest(passwordCsd: _passwordCtrl.text));
      if (mounted) Navigator.of(context).pop(actualizada);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.tieneCsdConfigurado ? 'Reemplazar contraseña del CSD' : 'Configurar contraseña del CSD'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 420,
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_mensajeError != null) ...[
                  ErrorBanner(mensaje: _mensajeError!),
                  const SizedBox(height: 12),
                ],
                Text(
                  'La misma contraseña que capturaste al descargar el CSD del portal del SAT.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _passwordCtrl,
                  obscureText: true,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: 'Contraseña del CSD'),
                  validator: (v) => (v == null || v.isEmpty) ? 'Requerido.' : null,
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
          onPressed: _guardando ? null : _guardar,
          child: _guardando
              ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
              : const Text('Guardar'),
        ),
      ],
    );
  }
}

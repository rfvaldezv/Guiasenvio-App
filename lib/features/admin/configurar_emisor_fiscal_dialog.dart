import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/network/api_exception.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/usuario.dart';
import '../../services/emisor_fiscal_vendedor_service.dart';

/// Diálogo exclusivo de Administrador: da de alta (o reemplaza por
/// completo) el CSD y las credenciales del PAC propias de un Vendedor que
/// va a facturar a sus propios clientes con su propia razón social — ver
/// EmisorFiscalVendedor/EmisoresFiscalesVendedorController en el backend
/// (acuerdo 2026-09-21, caso de uso: Carlos, revendedor de Manuable dado de
/// alta como Vendedor bajo Tere).
///
/// A diferencia de EmpresaPage (el CSD global de la plataforma, que se
/// instala por FTP en el servidor y aquí solo se captura la contraseña),
/// aquí el certificado y la llave privada SÍ se suben desde la app: cada
/// Vendedor tiene su propio par de archivos guardado en la base de datos
/// (no en el servidor), así que no hay una carpeta fija donde instalarlos a
/// mano por cada Vendedor nuevo.
///
/// El CSD/PAC nunca se regresan de vuelta (mismo patrón que el CSD de
/// Empresa: nunca se exponen datos sensibles ya guardados) — esos campos
/// siempre empiezan vacíos, y "Configurar" y "Reemplazar" mandan el mismo
/// PUT. Los datos fiscales (razón social/RFC/régimen/CP) sí se precargan si
/// ya existían, junto con la bandera "Activo" (ver
/// [EmisorFiscalVendedorService.establecerActivo]), que se puede prender o
/// apagar aparte, sin tener que volver a subir el CSD. Al guardar el
/// formulario completo, o al cambiar solo la bandera, hace pop con `true`;
/// si se cancela sin cambios, con `null`.
class ConfigurarEmisorFiscalDialog extends ConsumerStatefulWidget {
  const ConfigurarEmisorFiscalDialog({super.key, required this.vendedor});

  final UsuarioDto vendedor;

  @override
  ConsumerState<ConfigurarEmisorFiscalDialog> createState() => _ConfigurarEmisorFiscalDialogState();
}

class _ConfigurarEmisorFiscalDialogState extends ConsumerState<ConfigurarEmisorFiscalDialog> {
  final _formKey = GlobalKey<FormState>();
  final _razonSocialCtrl = TextEditingController();
  final _rfcCtrl = TextEditingController();
  final _regimenFiscalCtrl = TextEditingController();
  final _codigoPostalCtrl = TextEditingController();
  final _passwordCsdCtrl = TextEditingController();
  final _pacUsuarioCtrl = TextEditingController();
  final _pacPasswordCtrl = TextEditingController();

  ArchivoCsdSeleccionado? _certificado;
  ArchivoCsdSeleccionado? _llavePrivada;
  bool _cargando = true;
  bool _guardando = false;
  bool _cambioAlgo = false;
  String? _mensajeError;

  /// Null mientras no hay nada capturado todavía (o mientras carga).
  EmisorFiscalVendedorDto? _existente;

  @override
  void initState() {
    super.initState();
    _cargar();
  }

  Future<void> _cargar() async {
    try {
      final existente = await ref.read(emisorFiscalVendedorServiceProvider).obtener(widget.vendedor.id);
      if (!mounted) return;
      setState(() {
        _existente = existente;
        if (existente != null) {
          _razonSocialCtrl.text = existente.razonSocial;
          _rfcCtrl.text = existente.rfc;
          _regimenFiscalCtrl.text = existente.regimenFiscal;
          _codigoPostalCtrl.text = existente.codigoPostal;
        }
      });
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _cargando = false);
    }
  }

  @override
  void dispose() {
    _razonSocialCtrl.dispose();
    _rfcCtrl.dispose();
    _regimenFiscalCtrl.dispose();
    _codigoPostalCtrl.dispose();
    _passwordCsdCtrl.dispose();
    _pacUsuarioCtrl.dispose();
    _pacPasswordCtrl.dispose();
    super.dispose();
  }

  Future<void> _alternarActivo(bool activo) async {
    setState(() => _guardando = true);
    try {
      final actualizado = await ref.read(emisorFiscalVendedorServiceProvider).establecerActivo(widget.vendedor.id, activo);
      if (mounted) setState(() => _existente = actualizado);
      _cambioAlgo = true;
    } on ApiException catch (e) {
      if (mounted) setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  Future<void> _elegirArchivo({required bool esCertificado}) async {
    final resultado = await FilePicker.platform.pickFiles(
      withData: true,
      type: FileType.custom,
      allowedExtensions: [esCertificado ? 'cer' : 'key'],
    );
    final archivo = resultado?.files.single;
    if (archivo?.bytes == null) return;
    setState(() {
      final elegido = ArchivoCsdSeleccionado(bytes: archivo!.bytes!, nombre: archivo.name);
      if (esCertificado) {
        _certificado = elegido;
      } else {
        _llavePrivada = elegido;
      }
    });
  }

  Future<void> _guardar() async {
    if (!_formKey.currentState!.validate()) return;
    if (_certificado == null || _llavePrivada == null) {
      setState(() => _mensajeError = 'Adjunta el certificado (.cer) y la llave privada (.key).');
      return;
    }

    setState(() {
      _guardando = true;
      _mensajeError = null;
    });
    try {
      await ref.read(emisorFiscalVendedorServiceProvider).registrar(
            widget.vendedor.id,
            RegistrarEmisorFiscalVendedorRequest(
              razonSocial: _razonSocialCtrl.text.trim(),
              rfc: _rfcCtrl.text.trim(),
              regimenFiscal: _regimenFiscalCtrl.text.trim(),
              codigoPostal: _codigoPostalCtrl.text.trim(),
              certificadoCsd: _certificado!,
              llavePrivadaCsd: _llavePrivada!,
              passwordCsd: _passwordCsdCtrl.text,
              pacUsuario: _pacUsuarioCtrl.text.trim(),
              pacPassword: _pacPasswordCtrl.text,
            ),
          );
      if (mounted) Navigator.of(context).pop(true);
    } on ApiException catch (e) {
      setState(() => _mensajeError = e.mensaje);
    } finally {
      if (mounted) setState(() => _guardando = false);
    }
  }

  void _cerrar() => Navigator.of(context).pop(_cambioAlgo ? true : null);

  Widget _tarjetaArchivo(String etiqueta, ArchivoCsdSeleccionado? archivo, VoidCallback onTap) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(archivo?.nombre ?? etiqueta),
      subtitle: archivo == null ? const Text('Toca para adjuntar') : null,
      trailing: const Icon(Icons.attach_file, size: 18),
      onTap: onTap,
    );
  }

  Widget _seccionEstado(BuildContext context) {
    final existente = _existente!;
    return Card(
      color: Theme.of(context)
          .colorScheme
          .surfaceContainerHighest
          .withValues(alpha: 0.4),
      child: SwitchListTile(
        value: existente.activo,
        onChanged: _guardando ? null : _alternarActivo,
        title: const Text('Factura con su propia razón social'),
        subtitle: Text(
          existente.activo
              ? '${existente.razonSocial} · ${existente.rfc}'
              : 'Apagado — sus facturas caen de vuelta al emisor de la plataforma sin borrar esta configuración.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text('Facturación propia de ${widget.vendedor.nombre}'),
      content: SingleChildScrollView(
        child: SizedBox(
          width: 460,
          child: _cargando
              ? const Padding(
                  padding: EdgeInsets.symmetric(vertical: 32),
                  child: Center(child: CircularProgressIndicator()),
                )
              : Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_mensajeError != null) ...[
                  ErrorBanner(mensaje: _mensajeError!),
                  const SizedBox(height: 12),
                ],
                if (_existente != null) ...[
                  _seccionEstado(context),
                  const SizedBox(height: 16),
                  Text(
                    'Para reemplazar el CSD, la contraseña o las credenciales del PAC, vuelve a llenar el formulario completo.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                ] else
                  Text(
                    'Para que este vendedor pueda facturar a sus propios clientes con su propia razón social '
                    '(no con la de la plataforma). Necesitas su CSD (.cer y .key, descargados del portal del SAT) '
                    'y sus credenciales del PAC (Solución Factible) para su RFC.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: _razonSocialCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Razón social',
                    helperText: 'Exacta como aparece en su constancia de situación fiscal del SAT.',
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
                          labelText: 'Régimen fiscal',
                          helperText: 'Clave SAT, p. ej. 601, 612, 621.',
                        ),
                        validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _codigoPostalCtrl,
                  decoration: const InputDecoration(labelText: 'Código postal fiscal'),
                  keyboardType: TextInputType.number,
                  validator: (v) {
                    final valor = v?.trim() ?? '';
                    if (valor.isEmpty) return 'Requerido.';
                    if (valor.length != 5) return 'Debe tener 5 dígitos.';
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                Text('CSD (Certificado de Sello Digital)', style: Theme.of(context).textTheme.titleSmall),
                _tarjetaArchivo('Certificado (.cer)', _certificado, () => _elegirArchivo(esCertificado: true)),
                _tarjetaArchivo('Llave privada (.key)', _llavePrivada, () => _elegirArchivo(esCertificado: false)),
                const SizedBox(height: 4),
                TextFormField(
                  controller: _passwordCsdCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Contraseña de la llave privada del CSD'),
                  validator: (v) => (v == null || v.isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 16),
                Text('Credenciales del PAC (Solución Factible)', style: Theme.of(context).textTheme.titleSmall),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _pacUsuarioCtrl,
                  decoration: const InputDecoration(labelText: 'Usuario del PAC'),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _pacPasswordCtrl,
                  obscureText: true,
                  decoration: const InputDecoration(labelText: 'Contraseña del PAC'),
                  validator: (v) => (v == null || v.isEmpty) ? 'Requerido.' : null,
                ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _guardando ? null : _cerrar,
          child: Text(_cambioAlgo ? 'Cerrar' : 'Cancelar'),
        ),
        if (!_cargando)
          FilledButton(
            onPressed: _guardando ? null : _guardar,
            child: _guardando
                ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : Text(_existente == null ? 'Guardar' : 'Reemplazar CSD/PAC'),
          ),
      ],
    );
  }
}

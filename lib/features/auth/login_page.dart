import 'dart:async';
import 'dart:ui' show ImageFilter, PathMetric;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/auth/auth_controller.dart';
import '../../core/config/app_config.dart';
import '../../core/network/api_exception.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/error_banner.dart';
import '../../models/usuario.dart';
import '../../services/auth_service.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _passwordVisible = false;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _iniciarSesion() async {
    if (!_formKey.currentState!.validate()) return;
    await ref
        .read(authControllerProvider.notifier)
        .iniciarSesion(_emailController.text.trim(), _passwordController.text);
    // La navegación tras un login exitoso la resuelve el redirect de
    // go_router (ver app_router.dart) al reaccionar al cambio de sesión.
  }

  /// true si el último error de login fue por correo sin confirmar — hace
  /// un match parcial y deliberadamente laxo sobre la palabra "confirma" en
  /// el mensaje (ver AutenticarUsuarioQueryHandler, que lo escribe a
  /// propósito con esa palabra) en vez de parsear el problem+json completo.
  bool _esErrorDeCorreoSinConfirmar(String? mensajeError) =>
      mensajeError != null && mensajeError.toLowerCase().contains('confirma');

  /// Abre el diálogo de confirmación cuando el login falla por correo sin
  /// confirmar — precarga el correo ya escrito para que el usuario solo
  /// tenga que capturar el código de 6 dígitos.
  Future<void> _confirmarEmailDesdeLogin() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) return;

    await showDialog<void>(
      context: context,
      builder: (_) => _DialogoConfirmarEmail(emailInicial: email),
    );
  }

  /// "Olvidé mi contraseña": diálogo de dos pasos, para no obligar a un
  /// usuario que ya perdió su contraseña a tener que contactar soporte.
  /// Paso 1 pide el correo y manda un código de 6 dígitos; paso 2 captura
  /// ese código junto con la contraseña nueva (dos veces, para evitar un
  /// typo). Sigue el mismo patrón que _confirmarEmailDesdeLogin /
  /// _abrirDialogoRegistro: un solo StatefulBuilder que cambia de contenido
  /// según el paso, en vez de navegar a pantallas separadas.
  Future<void> _abrirDialogoRecuperarPassword() async {
    final emailController = TextEditingController(text: _emailController.text.trim());
    final codigoController = TextEditingController();
    final nuevaPasswordController = TextEditingController();
    final confirmarPasswordController = TextEditingController();
    bool nuevaPasswordVisible = false;
    int paso = 1; // 1: pedir correo · 2: capturar código + contraseña nueva · 3: éxito
    bool enviando = false;
    String? error;
    String? mensajeInfo;
    String? mensajeExito;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: Text(
              paso == 3 ? 'Contraseña actualizada' : '¿Olvidaste tu contraseña?',
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (paso == 1) ...[
                    Text(
                      'Escribe tu correo y te enviamos un código para restablecer tu contraseña.',
                      style: Theme.of(dialogContext).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 16),
                    if (error != null) ErrorBanner(mensaje: error!),
                    TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      decoration: const InputDecoration(labelText: 'Correo electrónico'),
                    ),
                  ] else if (paso == 2) ...[
                    if (mensajeInfo != null) ...[
                      Text(mensajeInfo!, style: Theme.of(dialogContext).textTheme.bodySmall),
                      const SizedBox(height: 16),
                    ],
                    if (error != null) ErrorBanner(mensaje: error!),
                    TextField(
                      controller: codigoController,
                      keyboardType: TextInputType.number,
                      maxLength: 6,
                      decoration: const InputDecoration(labelText: 'Código de 6 dígitos', counterText: ''),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: nuevaPasswordController,
                      obscureText: !nuevaPasswordVisible,
                      decoration: InputDecoration(
                        labelText: 'Contraseña nueva',
                        suffixIcon: IconButton(
                          icon: Icon(nuevaPasswordVisible ? Icons.visibility_off : Icons.visibility),
                          onPressed: () => setDialogState(() => nuevaPasswordVisible = !nuevaPasswordVisible),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: confirmarPasswordController,
                      obscureText: !nuevaPasswordVisible,
                      decoration: const InputDecoration(labelText: 'Confirma tu contraseña nueva'),
                    ),
                  ] else ...[
                    Text(mensajeExito ?? 'Tu contraseña se actualizó correctamente.'),
                  ],
                ],
              ),
            ),
            actions: paso == 3
                ? [
                    FilledButton(
                      onPressed: () => Navigator.of(dialogContext).pop(),
                      child: const Text('Entendido'),
                    ),
                  ]
                : [
                    TextButton(
                      onPressed: enviando ? null : () => Navigator.of(dialogContext).pop(),
                      child: const Text('Cancelar'),
                    ),
                    FilledButton(
                      onPressed: enviando
                          ? null
                          : () async {
                              if (paso == 1) {
                                if (emailController.text.trim().isEmpty) return;
                                setDialogState(() {
                                  enviando = true;
                                  error = null;
                                });
                                try {
                                  final respuesta = await ref
                                      .read(authServiceProvider)
                                      .solicitarRecuperacionPassword(emailController.text.trim());
                                  setDialogState(() {
                                    enviando = false;
                                    paso = 2;
                                    mensajeInfo = respuesta.mensaje;
                                  });
                                } on ApiException catch (e) {
                                  setDialogState(() {
                                    enviando = false;
                                    error = e.mensaje;
                                  });
                                }
                              } else {
                                if (codigoController.text.trim().length != 6) {
                                  setDialogState(() => error = 'El código debe tener 6 dígitos.');
                                  return;
                                }
                                if (nuevaPasswordController.text.length < 8) {
                                  setDialogState(() => error = 'La contraseña nueva debe tener al menos 8 caracteres.');
                                  return;
                                }
                                if (nuevaPasswordController.text != confirmarPasswordController.text) {
                                  setDialogState(() => error = 'Las dos contraseñas no coinciden.');
                                  return;
                                }
                                setDialogState(() {
                                  enviando = true;
                                  error = null;
                                });
                                try {
                                  final respuesta = await ref.read(authServiceProvider).restablecerPassword(
                                        email: emailController.text.trim(),
                                        codigo: codigoController.text.trim(),
                                        nuevaPassword: nuevaPasswordController.text,
                                      );
                                  setDialogState(() {
                                    enviando = false;
                                    paso = 3;
                                    mensajeExito = respuesta.mensaje;
                                  });
                                } on ApiException catch (e) {
                                  setDialogState(() {
                                    enviando = false;
                                    error = e.mensaje;
                                  });
                                }
                              }
                            },
                      child: enviando
                          ? const SizedBox(
                              height: 18,
                              width: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : Text(paso == 1 ? 'Enviar código' : 'Restablecer'),
                    ),
                  ],
          ),
        );
      },
    );

    emailController.dispose();
    codigoController.dispose();
    nuevaPasswordController.dispose();
    confirmarPasswordController.dispose();
  }

  /// Botón "Continuar como invitado": sin credenciales, entra con la lista
  /// de precios más costosa (el tarifario predeterminado del proveedor) y
  /// queda restringido al Cotizador.
  Future<void> _continuarComoInvitado() async {
    await ref.read(authControllerProvider.notifier).continuarComoInvitado();
  }

  /// Auto-registro desde el propio login: crea la cuenta con rol Agente,
  /// dependiendo por default del vendedor mostrador reservado del sistema
  /// (tarifario de mostrador, hasta que un Administrador la reasigne a un
  /// vendedor real). Ya NO inicia sesión de una vez — llama directo a
  /// AuthService (no a AuthController, que es para operaciones de sesión) y,
  /// si sale bien, CIERRA este diálogo y abre el de confirmación con el
  /// correo ya pre-cargado, para que el usuario capture el código de 6
  /// dígitos que le llegó.
  Future<void> _abrirDialogoRegistro() async {
    final formKey = GlobalKey<FormState>();
    final nombreController = TextEditingController();
    final emailController = TextEditingController();
    final passwordController = TextEditingController();
    final rfcController = TextEditingController();
    final telefonoController = TextEditingController();
    TipoPersona tipoPersona = TipoPersona.fisica;
    bool passwordVisible = false;
    bool registrando = false;
    String? error;
    String? emailRegistrado;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            title: const Text('Crear cuenta'),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (error != null) ErrorBanner(mensaje: error!),
                    DropdownButtonFormField<TipoPersona>(
                      initialValue: tipoPersona,
                      decoration: const InputDecoration(labelText: 'Tipo de persona'),
                      items: TipoPersona.values
                          .map((t) => DropdownMenuItem(value: t, child: Text(t.etiqueta)))
                          .toList(),
                      onChanged: (valor) => setDialogState(() => tipoPersona = valor ?? tipoPersona),
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: nombreController,
                      decoration: InputDecoration(
                        labelText: tipoPersona == TipoPersona.fisica ? 'Nombre completo' : 'Empresa (razón social)',
                      ),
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
                      controller: passwordController,
                      obscureText: !passwordVisible,
                      decoration: InputDecoration(
                        labelText: 'Contraseña',
                        suffixIcon: IconButton(
                          icon: Icon(passwordVisible ? Icons.visibility_off : Icons.visibility),
                          onPressed: () => setDialogState(() => passwordVisible = !passwordVisible),
                        ),
                      ),
                      validator: (v) => (v == null || v.length < 8) ? 'Mínimo 8 caracteres.' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: telefonoController,
                      keyboardType: TextInputType.phone,
                      decoration: const InputDecoration(labelText: 'Teléfono'),
                      validator: (v) => (v == null || v.trim().isEmpty) ? 'Requerido.' : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: rfcController,
                      textCapitalization: TextCapitalization.characters,
                      decoration: InputDecoration(
                        labelText: tipoPersona == TipoPersona.moral ? 'RFC' : 'RFC (opcional)',
                      ),
                      validator: (v) => (tipoPersona == TipoPersona.moral && (v == null || v.trim().isEmpty))
                          ? 'El RFC es obligatorio para persona moral.'
                          : null,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: registrando ? null : () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: registrando
                    ? null
                    : () async {
                        if (!formKey.currentState!.validate()) return;
                        setDialogState(() {
                          registrando = true;
                          error = null;
                        });
                        try {
                          await ref.read(authServiceProvider).registrar(
                                nombre: nombreController.text.trim(),
                                email: emailController.text.trim(),
                                password: passwordController.text,
                                tipoPersona: tipoPersona,
                                telefono: telefonoController.text.trim(),
                                rfc: rfcController.text.trim().isEmpty ? null : rfcController.text.trim(),
                              );
                          // Registro exitoso: guardamos el email y CERRAMOS
                          // este diálogo antes de abrir el de confirmación.
                          // Sin este cierre, el diálogo de registro queda
                          // vivo detrás del de confirmación — y si el usuario
                          // vuelve a tocar "Registrarme" ahí (porque no se ve
                          // que ya se registró), el backend responde "Ya
                          // existe un usuario registrado con este email".
                          emailRegistrado = emailController.text.trim();
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop();
                          }
                        } on ApiException catch (e) {
                          setDialogState(() {
                            registrando = false;
                            error = e.mensaje;
                          });
                        }
                      },
                child: registrando
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Text('Registrarme'),
              ),
            ],
          ),
        );
      },
    );

    nombreController.dispose();
    emailController.dispose();
    passwordController.dispose();
    rfcController.dispose();
    telefonoController.dispose();

    // Si el registro salió bien, abrimos el diálogo de confirmación con el
    // correo ya pre-cargado. El diálogo de registro ya se cerró arriba, así
    // que este aparece limpio sobre el login.
    if (emailRegistrado != null && mounted) {
      await showDialog<void>(
        context: context,
        builder: (_) => _DialogoConfirmarEmail(
          emailInicial: emailRegistrado!,
          mensajeIntroduccion:
              'Tu cuenta ya fue creada. Solo falta activarla con el código de 6 dígitos que enviamos a $emailRegistrado.',
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final cargando = authState.isLoading;
    final mensajeError = authState.hasError ? _mensajeDeError(authState.error!) : null;

    return Scaffold(
      body: Stack(
        children: [
          // Fondo "hero" oscuro — mismos tonos que el feature graphic de
          // Play Store ya aprobado por el cliente (2026-09-09): degradado
          // navy con resplandores naranja/azul de marca.
          const Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: RadialGradient(
                  center: Alignment(0.7, -0.9),
                  radius: 1.6,
                  colors: [
                    AppTheme.colorFondoHeroInicio,
                    AppTheme.colorFondoHeroMedio,
                    AppTheme.colorFondoHeroFin,
                  ],
                  stops: [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
          // Resplandores decorativos (mismo tratamiento que el feature
          // graphic): un halo naranja arriba a la derecha y uno azul abajo.
          Positioned(
            top: -140,
            right: -120,
            child: _Resplandor(color: AppTheme.colorGlowNaranja.withValues(alpha: 0.35), tamano: 380),
          ),
          Positioned(
            bottom: -160,
            left: -100,
            child: _Resplandor(color: AppTheme.colorGlowAzul.withValues(alpha: 0.28), tamano: 340),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // El "cometa" — el avión de papel de la marca dejando
                      // una estela punteada, igual que en el feature graphic.
                      SizedBox(
                        height: 128,
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            const Positioned.fill(
                              child: CustomPaint(painter: _EstelaCometaPainter()),
                            ),
                            Positioned(
                              right: 4,
                              top: 0,
                              child: Transform.rotate(
                                angle: -0.2,
                                child: Image.asset(AppConfig.logoIconoAsset, width: 76, height: 76),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: AppConfig.nombreApp,
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                                height: 1.1,
                              ),
                            ),
                            TextSpan(
                              text: '.com',
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                                color: Color(0xFF8FC6EC),
                                height: 1.1,
                              ),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        AppConfig.eslogan,
                        textAlign: TextAlign.center,
                        style: TextStyle(color: Color(0xFFA8BCE0), fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 24),
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Form(
                            key: _formKey,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                            Text(
                              'Inicia sesión para continuar',
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            const SizedBox(height: 24),
                            if (mensajeError != null) ErrorBanner(mensaje: mensajeError),
                            if (_esErrorDeCorreoSinConfirmar(mensajeError))
                              Align(
                                alignment: Alignment.centerLeft,
                                child: TextButton(
                                  onPressed: _confirmarEmailDesdeLogin,
                                  child: const Text('¿No recibiste el código? Activarla ahora'),
                                ),
                              ),
                            TextFormField(
                              controller: _emailController,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              decoration: const InputDecoration(labelText: 'Correo electrónico'),
                              validator: (valor) =>
                                  (valor == null || valor.trim().isEmpty) ? 'Ingresa tu correo.' : null,
                              onFieldSubmitted: (_) => _iniciarSesion(),
                            ),
                            const SizedBox(height: 16),
                            TextFormField(
                              controller: _passwordController,
                              obscureText: !_passwordVisible,
                              autofillHints: const [AutofillHints.password],
                              decoration: InputDecoration(
                                labelText: 'Contraseña',
                                suffixIcon: IconButton(
                                  icon: Icon(_passwordVisible ? Icons.visibility_off : Icons.visibility),
                                  onPressed: () => setState(() => _passwordVisible = !_passwordVisible),
                                ),
                              ),
                              validator: (valor) =>
                                  (valor == null || valor.isEmpty) ? 'Ingresa tu contraseña.' : null,
                              onFieldSubmitted: (_) => _iniciarSesion(),
                            ),
                            Align(
                              alignment: Alignment.centerRight,
                              child: TextButton(
                                onPressed: cargando ? null : _abrirDialogoRecuperarPassword,
                                child: const Text('¿Olvidaste tu contraseña?'),
                              ),
                            ),
                            const SizedBox(height: 8),
                            FilledButton(
                              onPressed: cargando ? null : _iniciarSesion,
                              child: cargando
                                  ? const SizedBox(
                                      height: 20,
                                      width: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                    )
                                  : const Text('Entrar'),
                            ),
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: cargando ? null : _abrirDialogoRegistro,
                              child: const Text('¿No tienes cuenta? Regístrate'),
                            ),
                            const SizedBox(height: 8),
                            const Row(
                              children: [
                                Expanded(child: Divider()),
                                Padding(
                                  padding: EdgeInsets.symmetric(horizontal: 8),
                                  child: Text('o', style: TextStyle(color: Colors.black54)),
                                ),
                                Expanded(child: Divider()),
                              ],
                            ),
                            const SizedBox(height: 8),
                            OutlinedButton(
                              onPressed: cargando ? null : _continuarComoInvitado,
                              child: const Text('Continuar como invitado'),
                            ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _mensajeDeError(Object error) {
    // AuthController usa AsyncValue.guard, así que el error real (ApiException
    // con el mensaje ya extraído del problem+json de la Api) viaja tal cual.
    return error.toString();
  }
}

/// Halo de luz difuminado (naranja/azul) usado como decoración del fondo
/// "hero" del login — mismo tratamiento que los resplandores del feature
/// graphic de Play Store. ImageFiltered con blur es más barato que animar
/// nada: se pinta una vez y ya.
class _Resplandor extends StatelessWidget {
  const _Resplandor({required this.color, required this.tamano});

  final Color color;
  final double tamano;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: ImageFiltered(
        imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
        child: Container(
          width: tamano,
          height: tamano,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
      ),
    );
  }
}

/// El "cometa" de la marca: dibuja la estela punteada (curva + puntos) detrás
/// del ícono del avión de papel (que se pinta aparte, como Image.asset, para
/// aprovechar el degradado/sombra ya resueltos en el PNG oficial). Calca el
/// mismo motivo que ya usa guiasenvio.com y el feature graphic de Play
/// Store, adaptado a un lienzo vertical de app en vez del horizontal del
/// sitio/tienda.
class _EstelaCometaPainter extends CustomPainter {
  const _EstelaCometaPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final Path curva = Path()
      ..moveTo(size.width * 0.02, size.height * 0.95)
      ..cubicTo(
        size.width * 0.30,
        size.height * 0.98,
        size.width * 0.28,
        size.height * 0.35,
        size.width * 0.60,
        size.height * 0.32,
      )
      ..cubicTo(
        size.width * 0.78,
        size.height * 0.30,
        size.width * 0.84,
        size.height * 0.10,
        size.width * 0.95,
        size.height * 0.05,
      );

    final Paint trazo = Paint()
      ..color = AppTheme.colorGlowAzul.withValues(alpha: 0.55)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;

    canvas.drawPath(_dashPath(curva, dashLength: 3, gapLength: 10), trazo);

    canvas.drawCircle(
      Offset(size.width * 0.02, size.height * 0.95),
      5,
      Paint()..color = AppTheme.colorGlowAzul.withValues(alpha: 0.85),
    );
    canvas.drawCircle(
      Offset(size.width * 0.60, size.height * 0.32),
      4.5,
      Paint()..color = AppTheme.colorGlowNaranja.withValues(alpha: 0.85),
    );
    canvas.drawCircle(
      Offset(size.width * 0.95, size.height * 0.05),
      6,
      Paint()..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Convierte un trazo continuo en uno punteado — Flutter no lo trae por
/// default sin agregar un paquete (path_drawing), y para una sola curva
/// decorativa no vale la pena la dependencia nueva.
Path _dashPath(Path source, {required double dashLength, required double gapLength}) {
  final Path resultado = Path();
  for (final PathMetric metric in source.computeMetrics()) {
    double distancia = 0;
    bool dibujar = true;
    while (distancia < metric.length) {
      final double siguiente = distancia + (dibujar ? dashLength : gapLength);
      if (dibujar) {
        resultado.addPath(
          metric.extractPath(distancia, siguiente.clamp(0, metric.length)),
          Offset.zero,
        );
      }
      distancia = siguiente;
      dibujar = !dibujar;
    }
  }
  return resultado;
}

// ─────────────────────────────────────────────────────────────────────────
// Diálogo de confirmación de correo con código de 6 dígitos
// ─────────────────────────────────────────────────────────────────────────

/// Diálogo reutilizable para activar una cuenta capturando el código de 6
/// dígitos que llegó por correo. Se usa en dos puntos del flujo:
///   1. Después de un registro exitoso (ver _abrirDialogoRegistro).
///   2. Cuando el login falla por correo sin confirmar (ver _confirmarEmailDesdeLogin).
/// En ambos casos, el email ya viene pre-cargado — el usuario solo captura
/// el código y confirma. También ofrece "Reenviar código" con cuenta
/// regresiva visible para respetar el rate limit del backend (1/minuto).
class _DialogoConfirmarEmail extends ConsumerStatefulWidget {
  const _DialogoConfirmarEmail({
    required this.emailInicial,
    this.mensajeIntroduccion,
  });

  final String emailInicial;

  /// Texto de introducción opcional que se muestra arriba del campo de
  /// código (p. ej. "Tu cuenta ya fue creada. Solo falta activarla...").
  /// Si es null, se usa un texto genérico.
  final String? mensajeIntroduccion;

  @override
  ConsumerState<_DialogoConfirmarEmail> createState() => _DialogoConfirmarEmailState();
}

class _DialogoConfirmarEmailState extends ConsumerState<_DialogoConfirmarEmail> {
  final _codigoController = TextEditingController();
  final _codigoFocusNode = FocusNode();
  bool _enviando = false;
  String? _error;
  String? _mensajeExito;

  /// Segundos restantes de cooldown del reenvío. Cuando llega a 0 se puede
  /// volver a pedir un código.
  int _segundosCooldown = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // Foco automático en el campo del código al abrir el diálogo, para que
    // el teclado numérico aparezca de una vez.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _codigoFocusNode.requestFocus();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _codigoController.dispose();
    _codigoFocusNode.dispose();
    super.dispose();
  }

  void _iniciarCooldown() {
    _timer?.cancel();
    setState(() => _segundosCooldown = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      setState(() {
        _segundosCooldown--;
        if (_segundosCooldown <= 0) timer.cancel();
      });
    });
  }

  Future<void> _activar() async {
    final codigo = _codigoController.text.trim();
    if (codigo.length != 6) {
      setState(() => _error = 'Captura los 6 dígitos del código.');
      return;
    }
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      final respuesta = await ref.read(authServiceProvider).confirmarEmail(
            email: widget.emailInicial,
            codigo: codigo,
          );
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _mensajeExito = respuesta.mensaje;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _error = e.mensaje;
      });
    }
  }

  Future<void> _reenviar() async {
    if (_segundosCooldown > 0) return;
    setState(() {
      _enviando = true;
      _error = null;
    });
    try {
      final respuesta = await ref.read(authServiceProvider).reenviarConfirmacion(widget.emailInicial);
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _error = respuesta.mensaje;
      });
      _iniciarCooldown();
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _enviando = false;
        _error = e.mensaje;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Éxito: mostramos confirmación y un único botón para cerrar.
    if (_mensajeExito != null) {
      return AlertDialog(
        title: const Text('Cuenta activada'),
        content: Text(_mensajeExito!),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Entendido'),
          ),
        ],
      );
    }

    return AlertDialog(
      title: const Text('Activa tu cuenta'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.mensajeIntroduccion ??
                  'Te enviamos un código de 6 dígitos a ${widget.emailInicial}. Captúralo para activar tu cuenta.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 20),
            _CodigoSeisDigitos(
              controller: _codigoController,
              focusNode: _codigoFocusNode,
              onCompleted: _activar,
              enabled: !_enviando,
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              ErrorBanner(mensaje: _error!),
            ],
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: _enviando || _segundosCooldown > 0 ? null : _reenviar,
                child: Text(
                  _segundosCooldown > 0
                      ? 'Reenviar código en ${_segundosCooldown}s'
                      : 'Reenviar código',
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _enviando ? null : () => Navigator.of(context).pop(),
          child: const Text('Cerrar'),
        ),
        FilledButton(
          onPressed: _enviando ? null : _activar,
          child: _enviando
              ? const SizedBox(
                  height: 18,
                  width: 18,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                )
              : const Text('Activar cuenta'),
        ),
      ],
    );
  }
}

/// Campo de 6 dígitos con casillas separadas visualmente. Internamente usa
/// un solo TextField invisible que maneja el estado y el foco; encima pinta
/// 6 casillas que reflejan cada dígito. Esto evita los problemas clásicos
/// de tener 6 TextField separados (foco errático, paste roto, backspace
/// inconsistente).
class _CodigoSeisDigitos extends StatefulWidget {
  const _CodigoSeisDigitos({
    required this.controller,
    required this.focusNode,
    this.onCompleted,
    this.enabled = true,
  });

  final TextEditingController controller;
  final FocusNode focusNode;

  /// Se llama cuando el usuario completó los 6 dígitos.
  final VoidCallback? onCompleted;
  final bool enabled;

  @override
  State<_CodigoSeisDigitos> createState() => _CodigoSeisDigitosState();
}

class _CodigoSeisDigitosState extends State<_CodigoSeisDigitos> {
  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_alCambiar);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_alCambiar);
    super.dispose();
  }

  void _alCambiar() {
    setState(() {});
    if (widget.controller.text.length == 6) {
      widget.onCompleted?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    final texto = widget.controller.text;
    return Stack(
      alignment: Alignment.center,
      children: [
        // TextField invisible que captura la entrada real.
        Opacity(
          opacity: 0,
          child: TextField(
            controller: widget.controller,
            focusNode: widget.focusNode,
            enabled: widget.enabled,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.digitsOnly,
              LengthLimitingTextInputFormatter(6),
            ],
            maxLength: 6,
            decoration: const InputDecoration(counterText: ''),
          ),
        ),
        // Casillas visibles.
        GestureDetector(
          onTap: () => widget.focusNode.requestFocus(),
          behavior: HitTestBehavior.opaque,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: List.generate(6, (i) {
              final digito = i < texto.length ? texto[i] : '';
              final activo = i == texto.length && widget.focusNode.hasFocus;
              return Container(
                width: 40,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: activo
                        ? Theme.of(context).colorScheme.primary
                        : Theme.of(context).colorScheme.outlineVariant,
                    width: activo ? 2 : 1,
                  ),
                ),
                child: Text(
                  digito,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              );
            }),
          ),
        ),
      ],
    );
  }
}

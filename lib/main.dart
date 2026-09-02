import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/date_symbol_data_local.dart';

import 'core/config/app_config.dart';
import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Los DateFormat con locale explícito (usados en Cotizador, etc.) necesitan
  // que sus datos de formato estén cargados antes del primer uso.
  await initializeDateFormatting('es_MX');
  runApp(const ProviderScope(child: GuiasEnvioApp()));
}

class GuiasEnvioApp extends ConsumerWidget {
  const GuiasEnvioApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GoRouter router = ref.watch(appRouterProvider);

    return MaterialApp.router(
      title: AppConfig.nombreApp,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.claro,
      darkTheme: AppTheme.oscuro,
      routerConfig: router,
    );
  }
}

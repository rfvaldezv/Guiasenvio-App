import 'package:flutter/material.dart';

/// Placeholder para un módulo que ya tiene ruta, ícono y lugar en el menú,
/// pero cuya pantalla real todavía no se construyó (se llena módulo por
/// módulo, igual que se hizo con el andamiaje del backend/frontend React).
class ProximamentePlaceholder extends StatelessWidget {
  const ProximamentePlaceholder({
    required this.icono,
    required this.titulo,
    required this.descripcion,
    super.key,
  });

  final IconData icono;
  final String titulo;
  final String descripcion;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icono, size: 56, color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.5)),
            const SizedBox(height: 16),
            Text(titulo, style: Theme.of(context).textTheme.titleLarge, textAlign: TextAlign.center),
            const SizedBox(height: 8),
            Text(
              descripcion,
              style: Theme.of(context).textTheme.bodyMedium,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

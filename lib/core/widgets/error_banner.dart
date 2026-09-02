import 'package:flutter/material.dart';

/// Aviso de error inline (equivalente a la clase .alert-error del frontend
/// React original) — se usa para mostrar el mensaje ya extraído de una
/// ApiException justo encima de un formulario o listado.
class ErrorBanner extends StatelessWidget {
  const ErrorBanner({required this.mensaje, super.key});

  final String mensaje;

  @override
  Widget build(BuildContext context) {
    final esquema = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: esquema.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: esquema.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(child: Text(mensaje, style: TextStyle(color: esquema.onErrorContainer))),
        ],
      ),
    );
  }
}

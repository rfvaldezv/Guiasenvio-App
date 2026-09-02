import 'package:flutter/material.dart';

import '../../core/widgets/proximamente_placeholder.dart';

class MisCotizacionesPage extends StatelessWidget {
  const MisCotizacionesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const ProximamentePlaceholder(
      icono: Icons.description_outlined,
      titulo: 'Mis cotizaciones',
      descripcion: 'Aquí se listarán las cotizaciones pendientes del vendedor.',
    );
  }
}

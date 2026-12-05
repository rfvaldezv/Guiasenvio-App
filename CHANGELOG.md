\# Changelog - Guiasenvio App (Flutter)



Todos los cambios notables en este proyecto serán documentados en este archivo.



\## \[2026-12-04] - Refactorización de "Mis Guías" y Filtros Avanzados



\### 🎨 UI / UX

\- \*\*Pantalla "Mis Guías"\*\*: Refactorizada para reutilizar el widget `BuscarGuiasTab`. Se eliminó código duplicado y se redujo el archivo de \~900 a \~140 líneas.

\- \*\*Filtros Avanzados\*\*: Se agregó un panel colapsable ("Más filtros") con filtros por Canal, Tipo de Pago, Paquetería y un checkbox para "Solo sin cobro" (auditoría).

\- \*\*Información Completa\*\*: Cada tarjeta de guía ahora muestra el RFC del cliente, el tipo de pago, el canal, y los eventos de rastreo detallados (para vendedores).

\- \*\*Acciones Restauradas\*\*: Se mantienen las acciones de "Reportar problema" y "Editar cliente" exclusivas para la vista del vendedor.

\- \*\*Roles Administrativos\*\*: El toggle "Todo mi equipo" ahora refleja correctamente el scope global para administradores.




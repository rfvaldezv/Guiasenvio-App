# Entrega App — Mobile: Usuarios administrativos + Proveedores de gasto + Ingresos + Cobranza

31 archivos + `pubspec.yaml`. Esta es la entrega completa de las 4 pantallas Mobile planeadas (sección 10 del modelo de datos): ya incluye tanto la ronda de "Usuarios administrativos" como la de "Proveedores de gasto / Ingresos / Cobranza" — para que solo tengas que extraer una vez y quede la app completa al día.

## Cómo extraer

Copia la carpeta `lib/` de este paquete **encima** de `lib/` en tu proyecto `Guiasenvio_App`, respetando las rutas, y reemplaza tu `pubspec.yaml` con el de este paquete (o agrégale a mano la dependencia `file_picker`, ver abajo).

### Modelos (`lib/models/`)

| Archivo | Estado |
|---|---|
| `usuario.dart` | Modificado — agrega `RolUsuario.administrativo` y el enum `PermisoAdministrativo`. |
| `proveedor_gasto.dart` | **Nuevo** |
| `ingreso_externo.dart` | **Nuevo** |
| `gestion_cobranza.dart` | **Nuevo** |

### Servicios (`lib/services/`)

| Archivo | Estado |
|---|---|
| `auth_service.dart` | Modificado — `LoginResponse` ahora trae `permisosAdministrativos`. |
| `usuarios_service.dart` | Modificado — alta/quita de permisos administrativos. |
| `clientes_service.dart` | Modificado — nuevo método `buscar(texto)`. |
| `proveedores_gasto_service.dart` | **Nuevo** |
| `ingresos_service.dart` | **Nuevo** |
| `cobranza_service.dart` | **Nuevo** |

### Núcleo (`lib/core/`)

| Archivo | Estado |
|---|---|
| `auth/sesion_usuario.dart` | Modificado — agrega `esAdministrativo` y `tienePermiso(...)`. |
| `auth/auth_controller.dart` | Modificado — decodifica y guarda los permisos administrativos. |
| `storage/secure_storage.dart` | Modificado — persiste los permisos administrativos entre sesiones. |
| `router/app_router.dart` | Modificado — reemplaza el `ProximamentePlaceholder` de los 3 módulos delegados por las pantallas reales, y confina al rol Administrativo a sus rutas. |
| `widgets/app_scaffold.dart` | Modificado — sección "Módulos delegables" en el Drawer. |

### Pantallas de Administrador (`lib/features/admin/`)

| Archivo | Estado |
|---|---|
| `permisos_administrativos_dialog.dart` | **Nuevo** — asignar/quitar cachuchas. |
| `alta_usuario_dialog.dart` | Modificado — rol Administrativo + checkboxes de cachuchas. |
| `cambiar_rol_dialog.dart` | Modificado — agrega Administrativo como opción de rol. |
| `usuarios_page.dart` | Modificado — filtro y chips de cachuchas, botón "Permisos". |

### Módulos delegables (`lib/features/admin_delegado/` — carpeta nueva completa)

| Archivo | Módulo |
|---|---|
| `cliente_buscador_field.dart` | Compartido — buscador de cliente por nombre/RFC/email (usa `GET /clientes/buscar`). |
| `proveedores_gasto_page.dart`, `alta_proveedor_gasto_dialog.dart`, `editar_proveedor_gasto_dialog.dart`, `registrar_soporte_gasto_dialog.dart`, `auditar_soporte_gasto_dialog.dart`, `pagar_soporte_gasto_dialog.dart` | Proveedores de gasto |
| `ingresos_page.dart`, `registrar_ingreso_dialog.dart` | Ingresos |
| `cobranza_page.dart`, `registrar_gestion_dialog.dart` | Cobranza |

## Después de extraer

```
flutter pub get
```

Es indispensable: `pubspec.yaml` agrega la dependencia `file_picker` (para adjuntar el comprobante PDF/foto al registrar un soporte de gasto) — sin correr `pub get` la app no va a compilar. Después, compila/corre normal.

## Para probar

1. Como Administrador, ve a Usuarios → da de alta (o edita) un usuario con rol **Administrativo** y asígnale una o más cachuchas desde el botón **Permisos**.
2. Inicia sesión con ese usuario — debe entrar directo al primer módulo que tenga asignado, con el Drawer confinado solo a esos módulos.
3. Prueba cada módulo con los datos semilla que ya sembró `DbInitializer` (cliente de prueba de Crédito con un cargo de $1,500, proveedor de gasto de prueba).

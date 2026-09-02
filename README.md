# Guías de Envío

Plataforma para generar y vender guías de envío a través de una red de vendedores independientes, con comisiones, tarifarios por cliente/grupo, facturación, conciliación con proveedores y rastreo.

## Estructura

```
guias-envio-app/
├── GuiasEnvio.sln
├── src/
│   ├── GuiasEnvio.Domain          # Entidades y reglas de negocio (sin dependencias externas)
│   ├── GuiasEnvio.Application     # CQRS (MediatR) + validaciones (FluentValidation) + puertos
│   ├── GuiasEnvio.Infrastructure  # EF Core, repositorios, adaptador stub de paquetería
│   └── GuiasEnvio.Api             # ASP.NET Core: JWT, controladores REST, Swagger
├── tests/
│   └── GuiasEnvio.Tests
└── mobile/                        # Flutter (Riverpod + go_router + Dio) — Android/iOS/Web/Desktop
```

## Backend — cómo correrlo

Este proyecto se escribió en un entorno donde NuGet estaba bloqueado, así que el código nunca se compiló ahí más allá de la capa Domain (que no tiene paquetes). Para correrlo de verdad:

1. Instala el SDK de .NET 8.
2. Restaura y compila:
   ```
   dotnet restore
   dotnet build
   ```
3. Ajusta `src/GuiasEnvio.Api/appsettings.json`:
   - `ConnectionStrings:DefaultConnection` — cadena de conexión a tu SQL Server.
   - `Jwt:SigningKey` — cámbiala por una llave propia (32+ caracteres); en producción debe venir de un secret manager, no del archivo.
4. Genera y aplica la migración inicial (no existe ninguna todavía):
   ```
   dotnet tool install --global dotnet-ef   # si no lo tienes
   dotnet ef migrations add InitialCreate --project src/GuiasEnvio.Infrastructure --startup-project src/GuiasEnvio.Api
   ```
   Al correr la Api en modo Development, `DbInitializer` aplica la migración automáticamente y crea un usuario Administrador semilla:
   - Email: `admin@guiasenvio.com`
   - Password: `Admin123*`
5. Levanta la Api:
   ```
   dotnet run --project src/GuiasEnvio.Api
   ```
   Swagger queda disponible en `/swagger`.

## App (Flutter) — cómo correrla

Igual que FutLiga y EIE, el cliente es Flutter (Riverpod + go_router + Dio), no un frontend web separado. El código en `mobile/` nunca se compiló en este entorno (SDK de Flutter no instalado + pub.dev bloqueado, mismo problema que con NuGet), así que se escribió y se revisó a mano; falta el primer `flutter pub get`/`flutter run` real en tu máquina.

1. Instala el SDK de Flutter (si no lo tienes ya, dado que ya usas Flutter en FutLiga probablemente ya está).
2. **Genera las carpetas de plataforma** (android/ios/web/etc. no existen todavía porque aquí no se pudo correr `flutter create`):
   ```
   cd mobile
   flutter create .
   ```
   Esto respeta el `pubspec.yaml`/`lib/` ya existentes y solo agrega lo que falta.
3. Instala dependencias:
   ```
   flutter pub get
   ```
4. Corre la app apuntando a tu Api local (ajusta host/puerto según tu caso — 10.0.2.2 es el alias del localhost del host visto desde el emulador de Android; en iOS/Web/desktop usa `localhost` directo; en un dispositivo físico usa la IP de tu máquina en la red):
   ```
   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:5145/api
   ```

Estado actual del andamiaje: login real (JWT persistido con flutter_secure_storage, redirección automática por sesión/rol vía go_router, más acceso como invitado y auto-registro — ver más abajo), menú lateral con las 3 pantallas base (Cotizador, Mis cotizaciones, Mis guías; Invitado solo ve Cotizador), una cuarta ("Mi equipo") si el rol es Vendedor, y las 6 de administración si el rol es Administrador, tema visual, cliente Dio con manejo de 401, y **todos** los modelos/servicios ya escritos y listos para consumirse (`lib/models/`, `lib/services/`) — reflejan uno a uno los DTOs y endpoints reales de la Api.

**Nota (fix aplicado)**: si en Windows/Linux desktop veías 401 en *todas* las llamadas autenticadas justo después de un login exitoso (con el token bien devuelto por la Api), era una condición de carrera en `SecureStorage.guardarSesion()`: escribía las 4 claves de sesión con `Future.wait` (en paralelo), y el backend de escritorio de `flutter_secure_storage` no aísla cada clave — hace un ciclo leer-todo/modificar/escribir-todo por cada `write()`, así que con 4 en paralelo el que termina último podía pisar a los demás, perdiendo silenciosamente el token recién guardado (mientras la sesión en memoria, que no depende de releer el storage, parecía perfectamente bien logueada). Ya corregido: las escrituras (y los deletes de `limpiarSesion()`) van en serie, no en paralelo.

**Marca oficial integrada**: logotipo, splash y patrón de fondo de GuíasEnvío.com, todos recortados/optimizados a partir de lo que compartió el cliente:
- `logo_full.png` / `logo_icon_square.png` — wordmark completo y solo-ícono (fondo blanco), en login y menú lateral.
- `splash_logo_on_navy.png` — variante clara del logo sobre el navy oficial, ya cableada en `pubspec.yaml` como splash nativo vía `flutter_native_splash` (correr `dart run flutter_native_splash:create` en tu máquina después de `flutter pub get`, para generar los recursos de Android/iOS/Web).
- `background_pattern.jpg` — el patrón de íconos repetido, como fondo sutil (opacidad baja) detrás del formulario de login.

Tema visual (`AppTheme`) actualizado con la paleta oficial de 4 colores tal cual la compartió el cliente (muestreada a pixel de la tarjeta de marca, ya que los códigos hex impresos ahí salieron corruptos): navy `#373C73`, azul `#51A6D4`, naranja `#F5B55A`, gris `#8C8E96`.

También está configurado `flutter_launcher_icons`, que genera de una vez el ícono de la app instalable (Android/iOS/Windows) **y** el favicon + íconos web (favicon.png, Icon-192.png, Icon-512.png, apple-touch-icon.png) a partir de `logo_icon_square.png`. Después de `flutter pub get`, corre en tu máquina:
```
dart run flutter_native_splash:create
dart run flutter_launcher_icons
```

**Cotizador ya implementado por completo** (`lib/features/cotizador/cotizador_page.dart`): origen/destino/peso/dimensiones → **buscar opciones** (el backend cotiza contra todas las cuentas activas de todos los proveedores que logren responder, vía `POST /api/cotizaciones/opciones`, usando el tarifario del vendedor o el predeterminado del proveedor — el cliente final todavía no hace falta aquí — sin persistir nada) → el vendedor elige la opción que más le convenga (no necesariamente la más barata) → esa elección sí crea la cotización real (no vinculante) → aceptar o rechazar → **al aceptar** es cuando se pide o se da de alta el cliente final (es un dato de facturación), y ahí se revisa si ese cliente en particular tiene su propio tarifario negociado (que siempre gana sobre el del vendedor) para recalcular el precio si aplica → capturar remitente/destinatario → generar la guía real → confirmación con número de guía. Las demás pantallas (Mis cotizaciones, Mis guías, y las 6 de administración) siguen como placeholder ("Próximamente"): se llenan módulo por módulo sobre este mismo andamiaje.

**Acceso como invitado y auto-registro ("Mostrador")**: la pantalla de login (`lib/features/auth/login_page.dart`) ya tiene, además del login normal:
- **"Continuar como invitado"**: sin pedir ningún dato, llama a `POST /api/auth/invitado`, que obtiene (o crea la primera vez) la única cuenta reservada `Invitado` del sistema y regresa un JWT real para ella. Cotiza siempre con el tarifario **predeterminado** del proveedor (el más costoso). Como es una cuenta **compartida** por cualquiera que entre así, la app oculta "Mis cotizaciones"/"Mis guías" para este rol (en el Drawer y también en el `redirect` de go_router, por si alguien teclea la URL directo) — solo ve el Cotizador, pero ahí sí puede cotizar, aceptar y generar guías reales igual que un vendedor.
- **"¿No tienes cuenta? Regístrate"**: un diálogo (nombre, email, contraseña, teléfono, tipo de persona y RFC — ver más abajo) que llama a `POST /api/auth/registrar`, crea un usuario con el nuevo rol **Mostrador** (sin vendedor ligado). **Desde la entrega de confirmación de correo (ver más abajo) ya no inicia sesión de inmediato**: la cuenta queda creada pero inactiva hasta que se confirma por correo. Un usuario Mostrador, ya con la cuenta activada, ve las mismas 3 pantallas que un vendedor (Cotizador, Mis cotizaciones, Mis guías), pero al no tener vendedor ligado ni cliente propio, cotiza con el nuevo tarifario de **mostrador** del proveedor (`Tarifario.EsMostrador`) — mejor que el predeterminado, pero sin las condiciones negociadas de un vendedor.

En el backend, la jerarquía de tarifarios (`ITarifarioRepository.ObtenerAplicableAsync`) queda: **cliente** > **vendedor/grupo** > **mostrador** (nuevo, solo se considera si se pide explícitamente) > **predeterminado**. La cotización recuerda si se generó como Mostrador (`Cotizacion.EsMostrador`) para que, al aceptarla, la re-resolución del precio (ver `AceptarCotizacionCommand`) vuelva a considerar el tarifario de mostrador y no solo caiga al predeterminado.

**Tres formas de dar de alta un usuario, y los mismos campos obligatorios en las tres**: además del auto-registro desde el login (rol Mostrador, sin agrupador), un **vendedor** puede dar de alta usuarios ligados directamente a sí mismo desde **"Mi equipo"** (`lib/features/equipo/mi_equipo_page.dart`, ruta `/equipo`, solo visible/accesible para rol Vendedor), y un **administrador** puede dar de alta cualquier rol y asignar cualquier agrupador desde **"Usuarios"** (`lib/features/admin/usuarios_page.dart`, ruta `/admin/usuarios`, dentro de la sección de Administración del Drawer). Las tres formas comparten el mismo comando de Application (`RegistrarUsuarioCommand`) y las mismas reglas de campos obligatorios — lo único que cambia entre ellas es quién decide el rol y el agrupador:

| Canal | Endpoint | Rol resultante | Agrupador |
|---|---|---|---|
| Login → "Regístrate" | `POST /api/auth/registrar` (anónimo) | Mostrador | Ninguno |
| Vendedor → "Mi equipo" | `POST /api/usuarios/mi-grupo` (rol Vendedor) | Vendedor | El propio vendedor autenticado (se toma del JWT vía `ICurrentUserService`, nunca del cuerpo de la request — así un vendedor no puede ligar la cuenta nueva a otro grupo) |
| Administrador → "Usuarios" | `POST /api/usuarios` (rol Administrador) | El que el admin elija (Vendedor, Mostrador o Administrador — no incluye Invitado: es la única cuenta reservada y compartida del sistema, darla de alta aquí solo crearía una cuenta duplicada sin ningún efecto especial) | El que el admin elija — si elige Vendedor, un dropdown opcional (`GET /api/usuarios/vendedores`) para ligarlo a un corporativo/agrupador existente |

**Catálogo de "Usuarios" con búsqueda y filtros**: la pantalla ya no solo da de alta — muestra el listado completo (cualquier rol salvo Invitado, la única cuenta reservada y compartida del sistema) vía `GET /api/usuarios` (`ListarUsuariosQuery`, nuevo), con un campo de búsqueda por nombre/email (con debounce de 400ms) y filtros de rol y de estado (activo/inactivo) que recargan el listado; desde ahí mismo se puede activar/desactivar cualquier cuenta (salvo la propia, que la pantalla protege de un auto-bloqueo accidental). El alta (mismo `RegistrarUsuarioCommand` de antes) se movió a un diálogo (`alta_usuario_dialog.dart`, compartido con "Vendedores") abierto desde el botón flotante "Nuevo usuario".

**"Vendedores"** (`lib/features/admin/vendedores_page.dart`, ruta `/admin/vendedores`) complementa a "Usuarios": es la vista especializada en la relación de corporativo/agrupador — reasignarlo (o quitárselo, dejándolo independiente) y activar/desactivar la cuenta — con su propio buscador y filtro de estado (aquí, al ser una lista normalmente chica, se filtra del lado del cliente sobre lo ya cargado, sin ida y vuelta al backend). También tiene su botón flotante "Nuevo vendedor", que abre el mismo diálogo de alta que "Usuarios" pero con el rol fijo en Vendedor (oculta el selector de rol). A diferencia de "Usuarios" (lista plana), aquí los vendedores se **agrupan visualmente por corporativo**: cada agrupador aparece como una sección expandible (`ExpansionTile`, estado de expansión preservado con `PageStorageKey` para que no se pierda al filtrar) con su propia tarjeta arriba y las de sus miembros indentadas debajo, y los vendedores sin agrupador ni miembros propios caen en una sección aparte "Independientes" — el buscador/filtro de estado narrowea qué tarjetas se muestran dentro de cada sección sin ocultar la sección completa si algo dentro sigue coincidiendo. Además de ese diálogo compartido, se agregaron al backend:

- `GET /api/usuarios` (`ListarUsuariosQuery`/`IUsuarioRepository.ListarUsuariosAsync`, nuevo) — el catálogo general que le faltaba a "Usuarios"; admite `busqueda`, `rol` y `activo` como query params, siempre excluyendo Invitado.
- `POST /api/usuarios/{id}/reactivar` (`ReactivarUsuarioCommand`, nuevo) — hasta ahora solo existía `desactivar`, sin forma de revertirlo.
- `AsignarAgrupadorCommand.UsuarioAgrupadorId` ahora es nullable: antes solo servía para asignar un agrupador (nunca para quitarlo); un valor null llama a `Usuario.QuitarAgrupador()` en vez de `AsignarAgrupador(...)`, para poder dejar a un vendedor independiente desde la misma pantalla.

Lo que en el negocio le llaman "corporativo" no es una entidad nueva: sigue siendo el mismo mecanismo de agrupador ya existente (`Usuario.UsuarioAgrupadorId`) — un vendedor que agrupa a otros vendedores. Lo nuevo es que cualquier `Usuario` (vendedor, agrupador/"corporativo" o mostrador) ahora también guarda si es **persona física** o **persona moral** (`Usuario.TipoPersona`, empresa), y el campo `Nombre` ya existente se reutiliza como nombre completo o como razón social según corresponda — no se agregó un campo aparte.

Campos obligatorios del formulario de usuario, en los tres canales: **email**, **contraseña** y **teléfono** siempre; **nombre completo** (persona física) o **empresa/razón social** (persona moral) siempre; **RFC** obligatorio solo para persona moral, opcional para persona física. Esto se valida en dos capas: `RegistrarUsuarioCommandValidator` (FluentValidation, para un mensaje de error temprano) y, como segunda línea de defensa, el propio constructor de `Usuario` (lanza `DomainException` si falta el teléfono, o si es persona moral y falta el RFC). Las cuentas de sistema (el Administrador semilla y la cuenta compartida Invitado) no pasan por este formulario y quedan con `TipoPersona`/`Rfc`/`Telefono` en null — no se les exige nada de esto.

> **Nota de diseño**: la cuenta Invitado es una sola fila compartida en la base de datos — no hay una sesión por invitado. Se optó por esto (en vez de un JWT completamente anónimo, o volver `VendedorId` opcional en todo el sistema) para no tocar la lógica de comisiones/cuenta corriente, que asume un `VendedorId` válido; ambos módulos ya manejan con gracia el caso de que ese id no tenga reglas de comisión configuradas (no generan nada y solo dejan un log), así que no hay ningún efecto colateral. Como consecuencia, si varias personas entran como invitado al mismo tiempo, cualquier cliente final que registren durante esa sesión queda visible para cualquier otro invitado (comparten el mismo `VendedorId`) — aceptable para el MVP, pero probablemente no para producción con volumen real de invitados.

> **Migraciones de base de datos pendientes**: además de la ya mencionada (`Cotizaciones.ClienteFinalId` ahora nullable), esta entrega agrega columnas nuevas — `Tarifarios.EsMostrador` (bool), `Cotizaciones.EsMostrador` (bool), y `Usuarios.TipoPersona` (texto, nullable), `Usuarios.Rfc` (texto, nullable, máx. 13) y `Usuarios.Telefono` (texto, nullable, máx. 20) — que también requieren generar y aplicar una migración de EF Core en tu máquina (ver la sección de abajo). Los nuevos valores del enum `RolUsuario` (`Mostrador`, `Invitado`) **no** requieren migración: el rol se guarda como texto (`HasConversion<string>()`), así que agregar valores nuevos no cambia el esquema. La entrega de "solicitar factura" (ver abajo) agrega un índice nuevo — `FacturaDetalles.GuiaId` — que también necesita su propia migración (no agrega columnas: `GuiaDto.Facturada` es calculado al leer, no una columna). La entrega de "corporativo/pool" (ver abajo) agrega otra columna nueva — `Usuarios.EsCorporativo` (bool, `NOT NULL DEFAULT 0`) — que también necesita su propia migración; al no ser nullable pero tener un default, EF Core la aplica sin pedir nada más aunque ya existan filas. La entrega de "confirmación de correo" (ver más abajo) agrega tres columnas más — `Usuarios.EmailConfirmado` (bool, `NOT NULL DEFAULT 1`, así que las cuentas ya existentes quedan confirmadas sin que tengas que hacer nada), `Usuarios.TokenConfirmacionEmail` (texto, nullable, máx. 64) y `Usuarios.TokenConfirmacionExpira` (fecha, nullable) — otra migración nueva:
> ```
> dotnet ef migrations add ConfirmacionEmail --project src/GuiasEnvio.Infrastructure --startup-project src/GuiasEnvio.Api
> ```

**"Registro de corporativo" y edición de usuarios**: dos cosas que faltaban en los catálogos de administración.

- **Marcar un vendedor como corporativo/pool desde su alta**: hasta ahora, un vendedor solo se veía como su propia sección en "Vendedores" una vez que tenía al menos un miembro — antes de eso era indistinguible de cualquier vendedor independiente. Ahora el diálogo de alta (compartido por "Usuarios" y "Vendedores") tiene un checkbox opcional "Es corporativo / pool" que persiste esa intención (`Usuario.EsCorporativo`, nueva columna) para que aparezca con su propia sección desde el primer momento. Para los vendedores que ya existían antes de esta marca (o que no se marcaron en su alta), "Vendedores" agrega la opción "Marcar como corporativo"/"Quitar marca de corporativo" en el menú de cada tarjeta (`POST /api/usuarios/{id}/marcar-corporativo`, `MarcarCorporativoCommand`, nuevo) — la marca es puramente informativa/de catálogo, no crea ninguna relación por sí sola (para eso sigue estando "Cambiar corporativo").
- **Editar usuario**: ninguno de los dos catálogos permitía corregir nombre/email/teléfono/RFC/tipo de persona después del alta — solo rol+agrupador (`AsignarAgrupadorCommand`) y activo/inactivo (`DesactivarUsuarioCommand`/`ReactivarUsuarioCommand`) tenían su propio comando. Se agregó `PUT /api/usuarios/{id}` (`ActualizarUsuarioCommand`, nuevo — valida que el email no choque con el de otro usuario) y un diálogo compartido (`editar_usuario_dialog.dart`) con el botón "Editar" en la tarjeta de cada usuario en ambos catálogos. Las cuentas de sistema (Administrador semilla, Invitado) no muestran los campos de tipo de persona/RFC/teléfono en este diálogo (nunca los tuvieron) — solo nombre y email son editables ahí.

En "Vendedores", con ahora 4 acciones por tarjeta (Editar, Cambiar corporativo, Marcar/Quitar corporativo, Activar/Desactivar) los dos botones sueltos que había antes se consolidaron en un menú (⋮) por tarjeta, para no saturar el ancho de la fila.

## Despliegue en producción (hosting compartido Windows/IIS, p. ej. site4now)

Mismo esquema que ya usas para FutLiga: IIS + ASP.NET Core Module (ANCM), publicar y subir por FTP/Administrador de archivos, base de datos SQL Server en el mismo hosting. Tres archivos nuevos ya preparados en `src/GuiasEnvio.Api/` para esto:

- **`web.config`**: le dice a IIS cómo arrancar la Api (`AspNetCoreModuleV2`, modelo `InProcess`) y fija `ASPNETCORE_ENVIRONMENT=Production`. `dotnet publish` lo fusiona con su propia plantilla (no lo reemplaza) — así que conserva estos ajustes en cada publicación. Trae `stdoutLogEnabled="true"` a propósito para el primer arranque (para diagnosticar un 502.5/500.30 sin acceso a Event Viewer, el mismo tipo de problema que ya viviste con FutLiga en site4now) — necesita que exista una carpeta `logs` junto a los archivos publicados con permiso de escritura para la identidad del Application Pool; créala a mano si no aparece sola. Una vez que confirmes que arrancó bien, puedes poner `stdoutLogEnabled="false"` editando este archivo directo en el servidor (sin volver a publicar).
- **`appsettings.Production.json`**: se carga automáticamente encima de `appsettings.json` en cuanto `ASPNETCORE_ENVIRONMENT=Production` (que además es el valor por default de ASP.NET Core cuando la variable no está definida). Trae marcadores `CAMBIA-ESTO` para llenar con los datos reales una vez que tengas el sitio/base de datos creados en site4now: cadena de conexión SQL Server, `Jwt:SigningKey` (una llave distinta a la de desarrollo), `Cors:OrigenesPermitidos` (el dominio real de la app, p. ej. `https://app.guiasenvio.com`), la sección `Email` (SMTP real) y `UrlBaseApi` (la URL pública de esta Api, para armar el enlace del correo de confirmación).
- **`Aprovisionamiento:MigrarYSemillarAlIniciar`** (en `appsettings.json`/`Program.cs`): en Development las migraciones y el Administrador semilla siempre se aplican solos; en cualquier otro ambiente es un interruptor explícito, `false` por default. En hosting compartido no hay consola para correr `dotnet ef database update` directo contra la base de producción, así que la idea es: dejarlo en `true` en `appsettings.Production.json` **solo para el primer arranque** tras publicar (aplica las migraciones pendientes y siembra el Administrador semilla si la base está vacía), confirmar que funcionó (login con `admin@guiasenvio.com` / `Admin123*` — cámbiale la contraseña en cuanto entres), y regresarlo a `false` editando ese archivo ya en el servidor (otra vez, sin volver a publicar) para no reevaluar migraciones en cada reciclado del Application Pool.
- **`Swagger:HabilitarEnProduccion`** (en `appsettings.json`/`Program.cs`, mismo patrón que el de arriba): en Development, Swagger (`/swagger`) siempre está disponible; en cualquier otro ambiente es un interruptor explícito, `false` por default — para no dejarlo expuesto todo el tiempo en un sitio público. Enciéndelo en `appsettings.Production.json` **directo en el servidor** (`"Swagger": { "HabilitarEnProduccion": true }`) solo mientras necesites probar la Api ya desplegada, y vuelve a ponerlo en `false` cuando termines (no hace falta volver a publicar para prender/apagar este interruptor, solo para que el código que lo sabe leer llegue al servidor la primera vez).

**Pasos, en orden:**

1. ~~En el panel de site4now, crea el sitio/subdominio para la Api~~ — **ya listo**: `api.guiasenvio.com`. Confirma en la configuración del Application Pool que tiene seleccionado el **ASP.NET Core Hosting Bundle 8.x** — si todavía no lo ofrecen, usa publicación autocontenida (`dotnet publish -c Release -r win-x64 --self-contained true`) y ajusta `processPath`/`arguments` en `web.config` al `.exe` generado en vez de `dotnet .\GuiasEnvio.Api.dll`.
2. Crea ahí mismo la base de datos SQL Server para Guías de Envío (nueva, separada de la de FutLiga) y anota la cadena de conexión que te den.
3. En tu máquina, edita `src/GuiasEnvio.Api/appsettings.Production.json` con los valores que aún faltan (cadena de conexión con tu password real, `Email` con tu SMTP real) y deja `Aprovisionamiento:MigrarYSemillarAlIniciar` en `true`. `Cors:OrigenesPermitidos` (`https://app.guiasenvio.com`), `UrlBaseApi` (`https://api.guiasenvio.com`) y `Jwt:SigningKey` (una llave aleatoria de producción) ya están puestos en esta entrega.
4. Publica:
   ```
   dotnet publish src/GuiasEnvio.Api/GuiasEnvio.Api.csproj -c Release -o ./publish
   ```
5. Sube el contenido completo de `./publish` (incluye `web.config`, `appsettings.Production.json` ya con tus valores reales, y todas las DLLs) al sitio por FTP/Administrador de archivos.
6. Entra a `https://api.guiasenvio.com/api/auth/login` y prueba con el Administrador semilla — si falla, revisa `./logs/stdout*.log` en el servidor. Si además pusiste `Swagger:HabilitarEnProduccion` en `true`, puedes probar cualquier endpoint desde el navegador en `https://api.guiasenvio.com/swagger` (incluido el botón "Authorize" para pegar el token `Bearer` del login y probar endpoints protegidos).
7. Una vez confirmado: (a) cambia la contraseña del Administrador semilla, (b) edita `appsettings.Production.json` **directo en el servidor** para poner `Aprovisionamiento:MigrarYSemillarAlIniciar` en `false`, y recicla el Application Pool.
8. Configura el binding HTTPS/certificado del sitio (Let's Encrypt o el que ofrezca el panel).

> **Cuidado con `appsettings.Production.json` después del primer despliegue**: a diferencia de `appsettings.json` (que ya sabes que un zip nuevo mío puede sobrescribir con los valores placeholder — el mismo problema recurrente que ya viviste con la cadena de conexión local), este archivo con tus secretos reales de producción **vive solo en el servidor**: nunca te lo voy a poder mandar relleno porque nunca los veo. Si en una entrega futura subes de nuevo todo `./publish` sin cuidado, vas a pisar tus valores reales con los placeholders del repo — para evitarlo, guarda una copia local de tu `appsettings.Production.json` ya lleno, y en cada publicación futura exclúyelo de la subida (o vuelve a pegarlo encima) en vez de subir la carpeta completa a ciegas. Esto es una razón más para migrar a **User Secrets** en desarrollo (ver la nota más abajo) — no ayuda con este archivo de producción en sí, pero al menos separa ese problema del de tu máquina local.

### Primera carga: crear el esquema y copiar tus datos reales

Como ya tienes datos reales capturados en tu base local (proveedores, tarifarios, vendedores, etc.) que quieres llevar a producción — no arrancar con una base vacía —, esto necesita conectarse de verdad a tu SQL Server local y al de producción para leer y escribir filas reales, algo que este entorno no puede hacer (sin acceso de red a ninguno de los dos). Lo que sí puedo darte es el script para que **tu propia máquina** haga el export + import de un solo jalón, en vez de escribir yo a mano el DDL+INSERTs de las 16 tablas del sistema sin poder compilarlo ni probarlo contra tu base — así el resultado sale garantizado consistente con lo que de verdad tienes hoy, porque lo genera directo desde tu base real.

**0. Antes que nada — que tu base LOCAL tenga todas las migraciones aplicadas.** Si migras tu base local con columnas faltantes, esas mismas faltarán en producción y la Api va a fallar en cuanto las use. Corre, desde la raíz del repo:
```
dotnet ef database update --project src/GuiasEnvio.Infrastructure --startup-project src/GuiasEnvio.Api
```
Si te marca migraciones pendientes que nunca generaste (`RegistroCorporativo`, `ConfirmacionEmail` — ver más abajo en este README qué columnas agrega cada una), genera cada una primero con `dotnet ef migrations add <Nombre> --project src/GuiasEnvio.Infrastructure --startup-project src/GuiasEnvio.Api` y vuelve a correr el `database update`.

**1. Correr el script de migración** ([`scripts/migrar-a-produccion.ps1`](scripts/migrar-a-produccion.ps1), incluido en esta entrega) — un solo comando de PowerShell, desde la raíz del repo:
```powershell
.\scripts\migrar-a-produccion.ps1
```
Te pide el password de `db_a45600_guiasenviodb_admin` de forma oculta (no queda en el historial de la terminal, y nunca me lo tienes que compartir a mí). Por dentro hace dos cosas con **sqlpackage** (la herramienta oficial de Microsoft para empaquetar una base completa en un solo archivo `.bacpac`, lo instala solo la primera vez vía `dotnet tool install -g microsoft.sqlpackage` si no la tienes):
1. Exporta tu base LOCAL completa (esquema + datos) a `scripts/guiasenvio-produccion.bacpac`.
2. Importa ese `.bacpac` en `db_a45600_guiasenviodb` en `sql5110.site4now.net`.

Ventaja sobre generar el script a mano o vía SSMS: al importar un `.bacpac`, SQL Server desactiva las restricciones de llave foránea mientras carga los datos y las reactiva al final — así que el caso de `Usuarios.UsuarioAgrupadorId` (un vendedor que referencia a otro vendedor en la misma tabla) se resuelve solo, sin ningún truco manual de `NOCHECK CONSTRAINT`.

**Requisito**: la base de producción debe estar vacía (sin tablas) antes de importar — así la crea site4now por default. Si ya le corriste el interruptor de Aprovisionamiento antes y ya tiene el Administrador semilla u otras tablas, bórralas primero (o pide que te la regeneren vacía).

> **Alternativa si `sqlpackage` te da problemas en tu máquina**: hacerlo a mano por SSMS —
> 1. Clic derecho sobre `GuiasEnvioDb` (local) → **Tasks → Generate Scripts…** → "Script entire database and all database objects" → en **Advanced**, cambia **"Types of data to script"** de `Schema only` a **`Schema and data`** (el paso que más se olvida) → guarda el `.sql`.
> 2. Conéctate en SSMS a `sql5110.site4now.net` (usuario `db_a45600_guiasenviodb_admin`), abre ese `.sql` sobre la base `db_a45600_guiasenviodb`, y ejecútalo (F5).
> 3. Si truena en las inserciones de `Usuarios` por la referencia a sí misma, corre esto antes de reintentar esa parte y vuelve a activarla al final:
>    ```sql
>    ALTER TABLE dbo.Usuarios NOCHECK CONSTRAINT ALL;
>    -- (vuelve a correr los INSERT de Usuarios que fallaron)
>    ALTER TABLE dbo.Usuarios CHECK CONSTRAINT ALL;
>    ```

**2. Verificar que todo llegó completo y sin alterarse:** corre [`scripts/verificar-migracion.sql`](scripts/verificar-migracion.sql) primero contra tu base local y luego contra la de producción. No solo cuenta filas — por cada tabla saca también un `CHECKSUM_AGG(BINARY_CHECKSUM(*))`, así que si el conteo cuadra pero algún dato se truncó o perdió precisión al copiarse, el checksum lo delata (dos tablas con el mismo número de filas no necesariamente tienen el mismo contenido). Además suma por separado los montos de Facturas/Comisiones/CuentaCorriente, como una segunda confirmación independiente en las tablas donde un error de copia dolería más. Compara los dos resultados (local vs. producción): todo — conteo, checksum y sumas — debe coincidir exactamente. Mismo principio que ya usas con la herramienta VerificarMigracion de FutLiga, aquí como script suelto porque las dos bases están en servidores distintos.

**3. Con los datos ya copiados, ajusta el arranque de la Api:** como el esquema y los datos (incluida `__EFMigrationsHistory`, así que producción ya "sabe" qué migraciones tiene aplicadas) llegaron completos por este camino, deja `Aprovisionamiento:MigrarYSemillarAlIniciar` en `false` en `appsettings.Production.json` — no hace falta que la Api migre ni siembre nada al arrancar, y de paso evitas que se cree un segundo Administrador semilla duplicado además del que ya copiaste de tu base real.

### Publicar la App (Flutter Web) en `app.guiasenvio.com`

El sitio en site4now ya está listo con ese dominio. Aquí, además de no poder conectarme a ninguna base de datos, tampoco tengo el SDK de Flutter instalado — así que este build lo tienes que generar tú, en tu máquina, con estos pasos:

1. **Habilita el soporte web del proyecto** (todavía no está agregado — este repo nunca generó la carpeta `mobile/web/`). Desde `mobile/`:
   ```
   flutter create --platforms=web .
   ```
   Esto solo agrega los archivos de la plataforma web (`web/index.html`, íconos, `manifest.json`); no toca nada de tu código en `lib/`.
2. **Genera el build de producción**, apuntando ya a la Api real:
   ```
   flutter build web --release --dart-define=API_BASE_URL=https://api.guiasenvio.com/api
   ```
   El resultado queda en `mobile/build/web/` — esa carpeta completa es lo que se sube al sitio.
3. **Sube el contenido completo de `mobile/build/web/`** (no la carpeta en sí, su contenido) a la raíz del sitio de `app.guiasenvio.com` en site4now, por FTP/Administrador de archivos — igual que con la Api.
4. **No necesitas reglas de rewrite en IIS para las rutas de la app.** Este proyecto usa `go_router` sin `usePathUrlStrategy()`, así que Flutter Web navega con URLs tipo `app.guiasenvio.com/#/login` (todo después del `#` lo resuelve el navegador sin pedirle nada al servidor) — recargar la página en cualquier pantalla funciona tal cual, sin necesitar un `web.config` con reglas especiales como sí hace falta con otros esquemas de ruteo.
5. **CORS ya está configurado del lado de la Api** para aceptar exactamente `https://app.guiasenvio.com` (`Cors:OrigenesPermitidos` en `appsettings.Production.json`) — si más adelante cambias de dominio o agregas uno (por ejemplo un ambiente de pruebas), agrégalo ahí también o el navegador va a bloquear las llamadas a la Api con un error de CORS.
6. Entra a `https://app.guiasenvio.com` y prueba login con el Administrador semilla, igual que hiciste con la Api.

> El enlace de confirmación de correo del auto-registro (ver la sección de abajo) apunta directo a la Api (`UrlBaseApi`), no a esta App — así que no depende de este build ni de este dominio.

## Confirmación de correo en el auto-registro ("Mostrador")

De los tres canales de alta (ver tabla arriba), el auto-registro público desde el login era el único sin ningún control de que el correo capturado sea real — un administrador o un vendedor responden por las cuentas que dan de alta, pero nadie responde por quien se registra solo. Ahora esa cuenta nace inactiva y solo se puede usar tras abrir el enlace de activación que se le envía por correo.

- **`Usuario.EmailConfirmado`** (nueva columna, `NOT NULL DEFAULT 1`): true para cualquier cuenta que no necesite confirmarse — las de sistema, y las que da de alta un Administrador o un Vendedor — y false solo para las creadas vía `POST /api/auth/registrar`, hasta que se confirman. Mientras sea false, `AutenticarUsuarioQueryHandler` rechaza el login (mismo `AuthenticationException` que ya se usaba para cuenta desactivada) con un mensaje que menciona explícitamente "confirma tu correo" — el cliente móvil hace un match parcial sobre esa palabra para decidir si mostrar la opción de reenviar el enlace.
- **`Usuario.TokenConfirmacionEmail`/`TokenConfirmacionExpira`** (nuevas columnas): el token se genera solo (con `RandomNumberGenerator`, sin depender de ningún paquete nuevo) en el propio constructor de `Usuario` cuando se pide `requiereConfirmacionEmail: true`, y vence a las 48 horas (`Usuario.HorasExpiracionTokenConfirmacion`).
- **`POST /api/auth/registrar`** ya no regresa un JWT (antes iniciaba sesión de inmediato) — regresa un mensaje ("Te enviamos un correo a ... con un enlace para activar tu cuenta.") y la cuenta queda pendiente. Si el correo no logra enviarse (SMTP mal configurado, típico en un primer arranque) el alta **no se revierte** — la cuenta queda creada y hay dos salidas: que el usuario pida que se le reenvíe el enlace, o que el Administrador la confirme manualmente (ver abajo).
- **`GET /api/auth/confirmar-email?token=...`** (público, sin JWT): el enlace del correo apunta aquí directo — a diferencia del resto de la Api, responde una página HTML autocontenida (éxito o error legible) en vez de JSON, porque se abre directamente en cualquier navegador, no desde la app.
- **`POST /api/auth/reenviar-confirmacion`** (público, body `{ "email": "..." }`): deliberadamente anti-enumeración — siempre responde el mismo mensaje genérico, exista o no una cuenta con ese correo, o ya esté confirmada, para no delatar qué correos están registrados en el sistema.
- **`POST /api/usuarios/{id}/confirmar-email-manualmente`** (solo Administrador): respaldo para cuando el correo nunca llegó. Se agregó un chip "Correo sin confirmar" y la acción correspondiente en el catálogo de "Usuarios" (nunca aparece en "Vendedores": solo una cuenta Mostrador puede quedar sin confirmar).
- **Lado móvil** (`auth_service.dart`/`auth_controller.dart`/`login_page.dart`): el diálogo de auto-registro ya no llama a `AuthController.registrarMostrador` (que asumía login inmediato) sino directo a `AuthService.registrar`, y al terminar muestra el mensaje de "revisa tu correo" en vez de cerrar sesión iniciada; agrega un botón "Reenviar enlace" en ese mismo diálogo. La pantalla de login, cuando el error de un intento de inicio de sesión contiene "confirma" (sensible solo a esa palabra, sin parsear el problem+json completo), muestra un enlace "¿No recibiste el correo? Reenviar" que pide el correo y llama a `reenviar-confirmacion`.

Nueva sección `Email` en `appsettings.json` (host/puerto/usuario/password SMTP, remitente, y `UrlBaseApi` — la base pública de la Api con la que se arma el enlace del correo): el envío usa el `SmtpClient` incluido en .NET (`System.Net.Mail`), no una librería de terceros como MailKit, para no depender de ningún paquete NuGet nuevo. **Vas a necesitar credenciales SMTP reales** (un correo de Gmail con contraseña de aplicación, el relay de tu hosting, SendGrid/Mailgun, lo que ya tengas a la mano) — sin eso, cualquier auto-registro va a quedar atorado hasta que confirmes manualmente desde "Usuarios". Y como esta sección agrega otro secreto más a `appsettings.json` (con el mismo riesgo de que un zip nuevo lo sobrescriba que ya pasó varias veces con la cadena de conexión), este es un buen momento para migrar a **User Secrets** si todavía no lo has hecho:
```
dotnet user-secrets init --project src/GuiasEnvio.Api
dotnet user-secrets set "Email:Usuario" "tu-correo-smtp" --project src/GuiasEnvio.Api
dotnet user-secrets set "Email:Password" "tu-password-smtp" --project src/GuiasEnvio.Api
```

## "Solicitar factura": un vendedor (o Mostrador) pide facturar el consumo de su cliente

Ya existía el backend de Facturación (`Factura`/`FacturaDetalle`, `GenerarFacturaConsumoClienteCommand`, `GenerarFacturaComisionVendedorCommand`, `EmitirFacturaCommand`) desde antes de esta entrega — lo que faltaba era exponerlo: que alguien pudiera efectivamente solicitar una factura desde la app, con las salvaguardas de seguridad y de negocio que eso implica.

**"Mis guías"** (`lib/features/guias/mis_guias_page.dart`, antes un placeholder) ahora lista las guías del vendedor/Mostrador autenticado y, guía por guía, ofrece **"Solicitar factura"** — llama a `POST /api/facturas/consumo-cliente` con `guiaIds: [esa guía]` (sin periodo: el handler lo calcula solo a partir de las guías indicadas). **"Facturación"** (`lib/features/admin/facturas_page.dart`, antes un placeholder también) es el panel del administrador: lista las facturas pendientes (`GET /api/facturas/pendientes`, endpoint nuevo) y permite **"Emitir"** cada una (timbrado ante el PAC, endpoint ya existente).

Tres cosas se reforzaron en el backend para que este flujo fuera seguro y correcto, no solo "conectar el botón":

1. **Salvaguarda contra facturar la misma guía dos veces**: `IFacturaRepository.ListarGuiaIdsFacturadasAsync` busca, de un conjunto de guías, cuáles ya aparecen en el detalle de alguna factura no cancelada. `GenerarFacturaConsumoClienteCommandHandler` la usa de dos formas distintas según el caso: si se pidieron guías puntuales (el caso de "Mis guías"), que alguna ya esté facturada es un error explícito (`RulesConflictException`) — el vendedor necesita saber que ya se solicitó; si es una facturación por periodo completo (uso típico de un admin), las que ya estén facturadas simplemente se excluyen del lote en silencio, sin tumbar la operación.
2. **Un vendedor (o Mostrador) solo puede solicitar factura de sus propios clientes**: el endpoint deriva quién solicita del JWT (`ICurrentUserService`, nunca del cuerpo de la request) y, si no es Administrador, el handler verifica que `ClienteFinal.VendedorId` sea ese mismo id — si no, `ForbiddenException` (nueva, mapeada a 403). Un Mostrador cuenta para este chequeo igual que un vendedor: como no tiene vendedor propio, actúa como su propio "vendedor" de sus clientes (ver `_vendedorId` en `cotizador_page.dart`), así que también puede solicitar factura de los suyos.
3. **`GuiaDto.Facturada`** (calculado, no una columna — ver arriba) le permite a "Mis guías" ocultar el botón en las guías ya facturadas sin tener que adivinarlo del lado del cliente.

De paso, `EmitirFacturaCommandHandler` ahora usa el RFC real del vendedor (`Usuario.Rfc`, agregado en la entrega anterior) al timbrar una factura de comisión, en vez del RFC genérico de prueba `XAXX010101000` — que se conserva solo como respaldo para vendedores persona física sin RFC (para quienes es opcional).

> **Nota de seguridad pendiente**: `ClientesController.Registrar` (`POST /api/clientes`) sigue sin restricción de rol ni verificación de que el `VendedorId` del cuerpo corresponda al usuario autenticado — a diferencia de lo que ahora sí se exige en Facturación. No se tocó en esta entrega para no ampliar su alcance, pero es la misma clase de hueco que se cerró aquí y valdría la pena revisar.

## Auditoría de las capas que no se pudieron compilar aquí

Como Application, Infrastructure y Api nunca se compilaron en este entorno (NuGet bloqueado), se hizo una revisión exhaustiva línea por línea antes de darlas por terminadas: cada tipo/miembro de Domain referenciado, cada constructor de entidad, cada handler CQRS contra su propio `IRequest<T>`, cada repositorio de Infrastructure contra su interfaz de Application (miembro por miembro), cada configuración de EF Core contra las propiedades reales de la entidad, cada ruta de controlador contra el consumo real desde `mobile/lib/services/` y `mobile/lib/models/`, y el cableado de DI en ambos `DependencyInjection.cs`. No se encontró ningún error de compilación ni de mapeo. Único hallazgo real: dos búsquedas por email/código usaban `.ToUpper()`/`.ToLower()` (sensibles a la cultura del servidor) en vez de las versiones invariantes que ya usa el Domain internamente — ya corregido en `UsuarioRepository` y `ProveedorRepository`.

El cliente Flutter en `mobile/` tiene la misma limitación: nunca se corrió `flutter pub get` ni se compiló aquí (SDK de Flutter no instalado + pub.dev bloqueado), así que todo su código (modelos, servicios, router, pantallas) se escribió y se revisó a mano contra los DTOs/rutas reales de la Api, pero el primer build real queda pendiente en tu máquina.

## Qué falta (siguientes pasos naturales)

- Migraciones de EF Core reales (solo se puede generar donde haya acceso a NuGet).
- Adaptadores reales por paquetería (hoy todos usan un stub que simula cotizar/generar guía).
- Pasarela de pagos real y PAC (CFDI) real (hoy son stubs).
- `tests/GuiasEnvio.Tests` ya tiene dos capas de pruebas (siguen sin poder correr aquí por el bloqueo de NuGet, pero quedan listas para tu máquina):
  - `Domain/` — reglas de negocio puras; la lógica ya se verificó además en tiempo de ejecución real con un programa aparte (ver más abajo).
  - `Application/` — los handlers CQRS con lógica real de orquestación (no los que son simple alta/consulta), usando Moq para mockear repositorios y servicios: generar guía a partir de una cotización aceptada, la prioridad tarifario-vs-costo-del-proveedor al cotizar, los dos handlers que reaccionan a que se genere una guía (comisión y cargo a cuenta corriente), el login, el flujo de conciliación (cruce automático de guías + cierre con/sin diferencias), el alta de usuarios en sus tres canales, "solicitar factura" (la salvaguarda contra doble facturación y el chequeo de dueño del cliente), y la reasignación de corporativo/agrupador (incluyendo quitarlo).
- Un endpoint dedicado para "listar todos los clientes" (hoy el panel de Cuenta corriente pide primero elegir un vendedor y luego uno de sus clientes, para no ampliar el alcance del backend).
- Cerrar el hueco de autorización en `ClientesController.Registrar` señalado arriba (rol + verificación de dueño, igual que ya tiene Facturación).
- Llenar módulo por módulo las pantallas de `mobile/` que siguen como placeholders "Próximamente": los 5 paneles de administrador que faltan (Proveedores, Tarifarios, Comisiones, Conciliación, Cuenta corriente) — los modelos y servicios que cada una necesita ya están listos en `lib/models/`/`lib/services/`. Cotizador, Mis cotizaciones, Mis guías y Facturación ya están construidas.
- Si además de mobile/desktop se va a correr Flutter Web, agregar el origen que use (`flutter run -d chrome` imprime el puerto) a `Cors:OrigenesPermitidos` en `appsettings.json` (hoy solo tiene el puerto 5173 del Vite dev server que ya no se usa).

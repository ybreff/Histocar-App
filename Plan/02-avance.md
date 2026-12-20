# Avance de la implementación

Última actualización: 2026-12-20 (detalle de la orden alineado con el panel web; Fase 7 y refactor a Clean Architecture previos)

## Fase 0 — Fundaciones y spikes (en curso)

### Hecho

| Ítem | Resultado |
|---|---|
| Proyecto Flutter `apps/mobile` (Flutter 3.50.1 / Dart 3.14, Android + iOS, org `com.gestiontm`) | Creado |
| Dependencias base | `flutter_riverpod`, `go_router`, `dio`, `freezed`/`json_serializable`, `intl`, `flutter_secure_storage`, `decimal`, `mocktail` |
| Estructura `lib/{app,core,domain,features}` | Creada |
| Entradas por flavor (`main_dev/staging/prod.dart`) + `AppConfig` con `--dart-define=API_BASE_URL` | Hecho (URLs de staging/prod son placeholders `.invalid`) |
| Tema con tokens del panel web (primario `#1c4f82`, acento `#c2410c`, objetivo táctil 44) | Hecho |
| Locale `es_UY`, `MaterialApp.router` + `go_router` con pantalla de acceso placeholder | Hecho |
| Cliente HTTP base (`Dio`) + `ApiException` para `problem+json` (RFC 9457) y red | Hecho |
| **Dominio portado a Dart** (`lib/domain`): máquina de estados, cálculo de presupuesto (BigInt, half-up por línea), formato de dinero, matrícula, teléfono E.164 | Hecho |
| **Pruebas cruzadas TS↔Dart**: `tools/export-fixtures.mjs` genera `contract_fixtures/*.json` desde `GestionTM/packages/contracts`; los tests Dart ejecutan los mismos casos (256 combinaciones de transición, líneas/presupuestos con errores, formato, matrícula, teléfono) | 16 tests en verde |
| CI (`.github/workflows/ci.yml`): format, analyze, test | Creado (aún no ejecutado: el directorio no es un repo git) |
| `flutter analyze` | Sin issues |
| README del repo | Hecho |

### Spike A — cliente Dart generado desde `openapi.json`

Ejecutado con `openapi-generator` (imagen oficial, generador `dart-dio`, `json_serializable`) sobre `GestionTM/docs/api/openapi.json` actual.

- Genera 195 modelos y los clientes de API, **pero el resultado no compila**:
  - `build_runner` falla en varios modelos (p. ej. `update_estimate_request_dto_items_inner`, `update_evidence_request_dto`, `work_orders_controller_list_assigned_parameter`) por identificadores/enums inline inválidos y patrones regex enormes;
  - 95 errores de análisis, derivados de que los `*.g.dart` no se generan;
  - unions (`oneOf`) de login y de alta de taller quedan con imports sin usar.
- Conclusión: **el spec actual no es generable sin retoques** (confirma B8 de `01-cambios-backend-requeridos.md`: enums nombrados, `format: uuid/date-time` sin `pattern`, `ProblemDetails`, dinero como decimal, `operationId` limpios).
- **Decisión provisional:** capa de datos **escrita a mano** (Dio + modelos `freezed`/`json_serializable` solo de lo que usa cada feature) para no bloquear el avance. Revisar la generación cuando B8 esté hecho; el repositorio de cada feature queda detrás de una interfaz para poder cambiar la implementación.

### Pendiente de Fase 0

- **Spike B** (subida real de foto a GCS firmado en segundo plano, HEIC→JPEG): requiere un backend con GCS emulado/staging y dispositivos; no ejecutable aún.
- **Spike C** (auth móvil contra backend): depende de **B1** (refresh token fuera de cookie).
- Verificar build real de Android/iOS (`flutter build apk` / `ios`) y configurar identificadores definitivos y flavors nativos (`flutter_flavorizr`).
- Inicializar el repositorio git (no se hizo; sin instrucción) y activar CI.
- Cerrar las decisiones de producto (ver abajo).

## Decisiones de producto: supuestos provisionales

El plan (§14) dejaba tres decisiones abiertas. Para no frenar Fase 1–3 (que no dependen de ellas), se asumen las recomendaciones del plan **hasta que se confirmen**:

1. **Permisos del mecánico:** configuración por taller (flags) con la app leyendo `permissions[]` de `/auth/me`. La app no hardcodea roles. *Impacta F4, F5, F7.*
2. **Mensajes:** V1 = hilo interno por orden + `wa.me` para el cliente; canal con el propietario en V2. *Impacta F8.*
3. **Entrega:** acta firmada + PDF, con endpoint nuevo en backend (B5). *Impacta F8.*

## Fase 1 — Sesión, lista y detalle de solo lectura (implementada, sin validar contra backend real)

### Hecho

| Ítem | Detalle |
|---|---|
| **Sesión** | `SessionManager`: access token solo en memoria, refresh token en Keychain/Keystore (`flutter_secure_storage`), refresh *single-flight*, reintento de `REFRESH_RACE` (400 ms), sin red/5xx/429 no cierra sesión y 401/403 sí, restauración al abrir, login, selección y cambio de taller, logout con mejor esfuerzo |
| **Login móvil sin esperar B1** | **Puente de cookie** (`DioAuthApi`): se lee `__session` del `Set-Cookie` y se reenvía a mano en `Cookie`. Funciona con el backend actual porque la API no valida `Origin`/CSRF (verificado en el código; `SameSite` es solo del navegador). Cuando exista B1 solo cambia esa clase (interfaz `AuthApi`) |
| **Interceptor de auth** | Bearer + un único reintento tras 401. Si otra solicitud ya renovó el token, reintenta sin refrescar de nuevo (defecto real detectado por un test) |
| Errores | `problem+json` → `ApiException`; mapa `code → mensaje` en español rioplatense portado de `es.errors.ts` (auth y negocio) |
| Permisos | `MeData.permissions` desde `/auth/me`, `canProvider` y widget `Can`; la app no decide por rol |
| Router | `go_router` con redirección pura (`redirectForAuth`): splash / login / selección de taller / órdenes |
| Órdenes | Modelos, repositorio Dio, **unión de flujos por estado** (port fiel de `merge.ts`), `OrderListLoader`, controlador Riverpod con búsqueda (debounce 250 ms), filtros multi-estado, "Solo mías" para roles no técnicos, `assigned=me` forzado al técnico, paginación por cursor, pull-to-refresh |
| Pantallas | Splash (con reintento), Login, Selección de taller, Lista de órdenes, Detalle (cabecera con llamar/WhatsApp, Resumen, Ítems, Historial), menú de cuenta (cambiar taller, cerrar sesión) |
| 404 en detalle | Mensaje "no encontrada" sin botón de reintento (orden ajena para el técnico) |
| Formatos | Fechas en hora de Montevideo (UTC-3), `OT-000123`, cantidades y km es-UY |
| Android | Permiso `INTERNET` en release, `queries` para `tel`/`https`, `usesCleartextTraffic` solo en debug (API local), nombre "GestionTM" |

### Verificación realizada

- `flutter analyze`: sin issues · `dart format --set-exit-if-changed`: limpio · **81 tests en verde** (dominio cruzado con TS, sesión, interceptor, puente de cookie, repositorio, unión de flujos, loader, router y flujos de widgets: login con error, validación, restauración, sin red, filtros, vacío, error, detalle, 404, logout).
- `flutter build apk --debug -t lib/main_dev.dart`: **compila** (el primer build instaló en el SDK de Android local la plataforma 35 y CMake 3.22.1).

### Lo que NO está verificado (honestidad)

- ~~Nunca se ejecutó contra el backend real~~ → **resuelto en Fase 2**: login, refresh con puente de cookie, `/auth/me`, lista, detalle e historial se verificaron contra el backend local (ver abajo). Sigue pendiente correr la **UI** en emulador/dispositivo.
- iOS: Xcode no está listo en esta máquina (`flutter doctor`); no se compiló iOS.
- Sin pruebas visuales (golden) ni de accesibilidad todavía.

### Desvíos respecto al plan (a propósito)

1. **Caché de lectura en drift (N1) diferida.** El criterio de aceptación de F1 (sesión que sobrevive al reinicio, órdenes ajenas, detalle completo) se cumple sin ella. Se incorpora junto con la cola de fotos (Fase 3), que ya necesita SQLite. Sin red al abrir, la app muestra la pantalla de reintento.
2. **Modelos a mano (sin `freezed`).** Clases inmutables con `fromJson`; menos generación de código mientras el contrato siga cambiando. Se revisará al generar el cliente (B8).
3. Cabecera de cliente `X-Client: mobile` enviada desde ya (útil para B1/B9); el backend hoy la ignora.

### Riesgos detectados en esta fase

- **Zona horaria fija** (Montevideo): igual que el web, pero el plan ya lo marca como pendiente (usar `Workshop.timezone`).
- **Estados desconocidos** del servidor se muestran como "Recibida" para no romper la lista; conviene un valor "Desconocido" cuando se defina la política de enums abiertos (B8).
- **Cookie `Secure` y emulador:** el puente no depende de `Secure`, pero si el backend agrega validación de `Origin` en el futuro, habrá que adoptar B1 de inmediato.

## Fase 2 — Edición y cambio de estado (implementada y verificada contra backend local)

### Hecho

| Ítem | Detalle |
|---|---|
| **Cambio de estado** | Botón principal con el siguiente estado (de `allowedTransitions` de la API, no de la tabla local) + menú "Más" con el resto y *Cancelar orden* al final. Hoja con nota interna y nota para el cliente (≤ 1000, se recortan; vacías no se envían). Siempre `If-Match: version` |
| Errores de estado | 412 → aviso + **Recargar** (trae la orden y cierra la hoja); 422 `INVALID_TRANSITION` → recargar; 409 `WORK_ORDER_CLOSED` → recargar; 422 `APPROVAL_REQUIRED` → con permiso `work_orders.approval_override` ofrece **Registrar aprobación presencial** (doble confirmación, reenvía con `approvalOverride`), sin permiso explica que lo registre recepción; sin red → reintento sin duplicar (la versión protege) |
| **Resumen editable** | Motivo, diagnóstico (interno), nota para el cliente y fecha prometida (selector + atajos *Hoy/Mañana 18:00* en hora de Montevideo + quitar). `PATCH` solo con los campos cambiados, `''`→`null`, comparación por instante para fechas. Con 412, **Recargar conserva lo escrito** y trae lo nuevo de los campos sin tocar |
| **Ítems editables** | Filas con descripción (≤ 500), tipo, cantidad (coma o punto, > 0, ≤ 2 decimales, ≤ 99.999.999,99), *Hecho*, quitar y agregar (máx 200). `PUT` de reemplazo total conservando ids. Con 412, **Recargar descarta** lo editado (para no pisar lo de la otra persona) |
| Solo lectura | Órdenes entregadas/canceladas (banner), o sin `work_orders.update` / `edit_items` / `change_status` |
| Cambios sin guardar | Marca por sección (resumen/ítems); al volver atrás pide confirmar |
| Estado en pantalla | `OrderDetailNotifier`: tras cada escritura el estado queda con la respuesta del servidor (sin volver a pedirla), se refresca el historial y la lista |
| Repositorio | `changeStatus`, `update` (clave con `null` = borrar), `setItems`, todas con `If-Match` |

### Verificación

- `flutter analyze` limpio · formato limpio · **128 tests en verde** (+1 opcional que se omite sin backend). Nuevos: lógica de parche/validación/ítems/transiciones/clasificación de errores, escrituras del repositorio, conversión hora de pared ↔ UTC, y 18 flujos de widgets (estado, 412, override, sin red, sin permiso, orden cerrada, resumen, ítems, cambios sin guardar).
- **Prueba contra backend real** (`test/live/backend_smoke_test.dart`, opt-in con `LIVE_API_URL`): con el mismo stack de la app (puente de cookie, refresh, interceptor, repositorio) recorre login de técnico y de dueño, refresh real, `/auth/me`, lista `assigned=me`, detalle, `PATCH` parcial y `null`, `PUT` de ítems (reemplazo y conservación de id), **412 con `currentVersion`**, **422 `INVALID_TRANSITION` con `allowed`**, **403 `APPROVAL_OVERRIDE_FORBIDDEN`** para el técnico, cancelación, **409 `WORK_ORDER_CLOSED`** al editar una orden cerrada, historial y que el logout invalide la credencial. **Pasó completo.**
- Permisos reales del `TECHNICIAN` medidos en el backend (19): tiene `work_orders.update`, `edit_items`, `change_status`, `evidence.*`, `reception.read`; **no** tiene `approval_override`, `create`, `assign`, `reception.write` ni `estimates.*` (coincide con el análisis del plan).

### Efectos en el entorno local (declarados)

- Levanté `pnpm local:up --no-jobs` (Docker: Postgres, Mailpit, emulador GCS; los dejé corriendo) y detuve API/worker/web al terminar. La base ya tenía datos: **no** se reseteó.
- La prueba live creó **una orden de prueba (OT-11, "PRUEBA APP MÓVIL")** en el taller de demo y la dejó **CANCELADA**. Cada corrida crea otra: por eso es opt-in.
- Los sondeos manuales previos (428/412/422/400/403) se hicieron sin modificar datos.

### Hallazgos para el backend / el plan

- **El 412 trae `currentVersion`** en el problem+json: la app podría usarlo para detectar "versión ya refrescada" sin recargar; hoy solo se usa el mensaje. Anotado para B7.
- `POST /status` y `PUT /items` aceptan `If-Match` como opcional; la app lo envía siempre (requisito para la cola offline de Fase 9). Falta `Idempotency-Key` en esas rutas (B7): hoy el reintento sin red se protege con la versión.
- El técnico puede **cancelar y entregar** sus órdenes sin restricción por transición (ya anotado en B4): la app hoy muestra *Cancelar orden* a quien tenga `change_status`. Si el producto lo restringe, bastará con respetar `allowedTransitions`/permisos nuevos.
- `AWAITING_APPROVAL → IN_REPAIR` es **un callejón para el técnico** (no ve presupuestos ni puede registrar aprobación): la app lo explica, pero el flujo real depende de la decisión de producto sobre permisos del mecánico (§14).

### Pendiente / riesgos

- La UI sigue sin probarse en emulador ni dispositivo (solo tests de widgets y APK debug compilado en Fase 1). iOS sin compilar.
- Selector de fecha/hora usa los diálogos de Material (no probados con teclado/lector de pantalla).
- Offline: una escritura sin red falla con mensaje y reintento manual; la cola de mutaciones llega en Fase 9.

## Fase 3 — Fotos y cola de subida (implementada y verificada contra backend, GCS emulado y worker)

### Hecho

| Ítem | Detalle |
|---|---|
| **Pestaña "Fotos"** en el detalle de la orden | Barra de captura (cámara, galería, etapa, "Visible para el cliente"), subidas en curso, galería agrupada por etapa con contador, estado vacío/error, pull-to-refresh |
| **Cámara flotante** | Botón en Resumen/Ítems/Historial: saca una foto y la encola con la etapa y visibilidad recordadas de la orden |
| **Etapa por defecto** | Sigue al estado de la orden (Recibida→Recepción, Diagnóstico/Esperando aprobación→Diagnóstico, En reparación/Esperando repuestos→Reparación, Lista/Entregada/Cancelada→Final); si el usuario elige, se recuerda por orden |
| **Motor de subida** (`UploadEngine`) | Preparar → `POST upload-url` → `PUT` directo al almacenamiento con los **headers exactos** → `POST confirm`. Concurrencia 2, hasta 5 intentos con espera 1, 2, 4… s (máx 30 s, ±20 %), **sin red no gasta intentos** y retoma al volver la conexión, **403 = URL vencida → pide otra con clave de idempotencia nueva**, errores permanentes visibles con Reintentar/Descartar |
| **Cola persistente** (drift/SQLite) | Sobrevive al cierre de la app; al abrirla (con sesión) retoma solo lo del usuario/taller actual. **No se guarda la URL firmada** (credencial de escritura de 10 min): al reanudar se confirma la evidencia (idempotente) o se pide otra URL |
| Reanudación | Si el `PUT` ya había terminado, `confirm` lo detecta y no se vuelve a subir; si no, pide ticket nuevo (probado) |
| Cancelación | Descartar mientras espera red no "resucita" el trabajo |
| Compresión | `image_picker` limita a 2560 px y JPEG q80 (comportamiento documentado); **HEIC → JPEG** con `flutter_image_compress` como red de seguridad; JPEG/PNG/WebP ≤ 1,5 MB se suben tal cual; tipo no soportado o > 15 MB (imagen) se rechaza con aviso |
| Copia propia | Lo elegido se copia a `…/uploads` de la app (la caché del selector puede borrarse antes de terminar) y se borra al subir |
| Galería | Insignias *Procesando*, *Sin miniatura* (HEIC), *Cliente*; refresco **cada 3 s mientras haya `PROCESSING`**, cada 8 min si no (URLs de lectura de 10 min) y al terminar una subida de la orden |
| Visor | Desliza entre fotos, zoom, descripción (≤ 500), visibilidad individual (deshabilitada en HEIC), eliminar según permisos |
| Selección múltiple | Pulsación larga → *Compartir* / *Dejar interna* (bulk 1–100; los PDF se omiten con aviso) |
| **Regla de borrado** | `evidence.delete_any` siempre; si no, solo el autor dentro de 24 h (como el web) |
| Indicador de subidas | "Subiendo N fotos…" con progreso en la orden y **global en la lista de órdenes**; aviso de fallidas que lleva a la pestaña |
| PDF | Se listan y abren con la app del sistema; **no se pueden subir desde la app aún** (ver pendientes) |
| iOS | `NSCameraUsageDescription` y `NSPhotoLibraryUsageDescription` en español |

### Verificación

- `flutter analyze` limpio · formato limpio · **181 tests en verde** (+2 opcionales contra backend). Nuevos: motor (25 casos: feliz, HEIC, compresión, límites, PDF, sin red, backoff, agotar intentos y reintentar, 403, rechazos, confirm con `EVIDENCE_NOT_UPLOADED`, tres escenarios de reanudación, concurrencia = 2, identidad, archivo faltante, descarte, preparación fallida), cola drift (6), reglas y 22 flujos de pantalla.
- **Prueba real** (`test/live`, opt-in): con el stack de la app, el motor real y `DioUploadTransport` **sube un PNG de 64×64 al emulador de GCS**, el **worker lo procesa a miniatura WebP** (se descarga la `previewUrl` firmada y se comprueba `RIFF…WEBP`), se edita descripción, visibilidad individual y masiva, un archivo con **tipo falso es rechazado por el servidor** (`EVIDENCE_MIME_MISMATCH`, falla permanente con mensaje en español) y se borra la evidencia. **Pasó completo.**
- `flutter build apk --debug` **compila** con los plugins nativos nuevos (drift/sqlite, cámara, compresión, conectividad). Instaló además la plataforma Android 34 en tu SDK local.

### Defectos encontrados al probar (corregidos)

- **Diálogo de descripción** descartaba su `TextEditingController` mientras la animación de cierre lo usaba (caída real en la app): ahora el diálogo es un widget con estado que lo posee.
- **Avisos tapados**: dos `SnackBar` seguidos (en cola + rechazados) ocultaban el segundo: ahora es un único mensaje.
- **Motor**: tras un 403 o `EVIDENCE_NOT_UPLOADED` intentaba confirmar la evidencia anterior en vez de pedir directamente otra URL; ahora sabe que el archivo no llegó.
- **Motor**: `resume()` podía perder un trabajo encolado mientras otra pasada estaba en curso; ahora vuelve a revisar al terminar.

### Efectos en el entorno local (declarados)

- Levanté y detuve de nuevo `pnpm local:up --no-jobs` (Docker queda corriendo, la base no se reseteó). La prueba live creó **OT-12 y OT-13** ("PRUEBA …"), ambas **CANCELADAS**, y una evidencia que se borró.

### Pendiente / no verificado (honestidad)

- **Subida en segundo plano a nivel del sistema operativo NO está hecha.** El motor corre mientras el proceso de la app vive (incluso en segundo plano breve) y **retoma al reabrir**; no hay WorkManager/URLSession en background. El criterio "la app cerrada termina la subida" **no se cumple todavía**. Plan: `workmanager` (Android) + sesión en background (iOS) en Fase 9 junto con el resto de lo offline.
- **Nada de esto se probó en dispositivo/emulador**: cámara, galería, permisos, conversión HEIC, compresión real y el gesto de pulsación larga solo están cubiertos por tests con falsos y por el APK compilado. El comportamiento de `maxWidth/maxHeight` de `image_picker` y de `flutter_image_compress` se tomó de su documentación, no de una corrida. iOS sin compilar.
- **Subir PDF** no está: falta un selector de archivos (`file_picker`). Los PDF existentes sí se ven.
- **Caché de lectura N1 (lista/detalle)** sigue diferida: ahora tiene sentido hacerla junto con la cola de mutaciones (Fase 9).
- **El visor muestra la miniatura de 480 px**: el listado de staff solo expone `previewUrl` (miniatura, o el original si no hay miniatura). El portal ya tiene un derivado de 1600 px. → propuesta de backend abajo.
- Si el `PUT` termina pero nunca se confirma y la URL vence, queda una evidencia `PENDING_UPLOAD` huérfana (la limpieza diaria la descarta); el motor evita duplicados en el caso común confirmando primero.
- El indicador global se ve en la lista de órdenes; no hay aviso persistente en otras pantallas.
- `uploadJobsProvider` y el motor asumen una sola sesión a la vez; las subidas de otro usuario quedan en disco sin procesar hasta que ese usuario vuelva a ingresar (no se borran al cerrar sesión).

### Propuestas para el backend (a agregar a `Plan/01`)

- **B12 — `displayUrl` en el listado de evidencias de staff** (derivado de 1600 px) para el visor; hoy solo hay miniatura 480 px u original.
- **B7 (ampliación)**: `Idempotency-Key` ya existe en `upload-url`/`confirm` y se usa; falta en `PATCH evidence`, `DELETE` y `bulk-visibility`.
- **B10 (ampliación)**: decodificador HEIC en el worker (hoy HEIC queda sin miniatura y no es compartible); la app lo evita convirtiendo a JPEG antes de subir.

## Fase 4 — Recepción y firma (implementada y verificada contra backend, GCS emulado y worker)

> **Dependencia de producto sigue abierta (B4):** hoy la API responde **403 al mecánico** al guardar la recepción (confirmado en la prueba real). La app ya está lista: el editor y la firma aparecen en cuanto `/auth/me` incluya `reception.write` para ese rol; mientras tanto el mecánico ve la recepción en **solo lectura**. Todo lo de escritura se probó con el rol dueño/recepción.

### Hecho

| Ítem | Detalle |
|---|---|
| **Pestaña "Recepción"** | Visible con `reception.read` (el mecánico la tiene). Estados: sin registrar (con CTA), editor, solo lectura (rol sin `reception.write`, orden cerrada) y **acta firmada**. Chip en la cabecera: *Recepción: pendiente / borrador / firmada* |
| **Editor** | Kilometraje (solo dígitos, ≤ 9.999.999), combustible 0–8 (medidor de 8 celdas + niveles rápidos + quitar), **checklist de 15 ítems** (Bien/Atención/Falta/No aplica, tocar de nuevo = sin registrar, nota ≤ 200, "Marcar lo pendiente como Bien"), **daños por zona** (diagrama aéreo esquemático con 7 zonas, tipo + detalle, hasta 50), objetos (≤ 1000), acceso a las fotos de ingreso con la etapa Recepción ya elegida |
| **Guardado** | `PUT` con `If-Match` (0 la primera vez), reemplazo total (lo vacío va `null`), ítems en orden estándar, notas recortadas. Aviso si el km es menor a la última lectura (`MILEAGE_DECREASED`) |
| **Borrador local** | Autoguardado a SQLite (drift v2, con migración desde v1) cada 600 ms, **sin tocar el servidor**; sobrevive al cierre de la app; se restaura abriendo el editor directo; se borra al guardar/descartar. Guarda también la **línea base** y la versión del servidor |
| **Conflictos (412)** | "Recargar" trae la versión nueva y **fusiona por campo**: lo que el usuario no tocó toma lo nuevo; lo que tocó se conserva (checklist ítem por ítem, daños como bloque) |
| Otros errores | 409 ya firmada / orden cerrada → recarga y pasa a solo lectura; errores de campo del servidor se muestran en el campo |
| **Firma del cliente** | Pantalla completa: nombre (prellenado con el cliente, 2–120), declaración, **lienzo de firma** (trazos normalizados, reclama los gestos para no desplazar la pantalla), Deshacer/Limpiar, confirmación obligatoria. Validación: ≥ 6 puntos y recorrido ≥ 15 % del ancho; un toque no vale |
| **PNG de la firma** | Se dibuja a 800×300 sobre fondo blanco; si pasa de 300 KB reduce un 25 % por intento (mínimo 32 px por lado). El PNG temporal **se borra siempre** al terminar (dato personal) |
| **Flujo de 3 pasos** | `signature-upload-url` (idempotente) → `PUT` con los headers exactos → `sign` con `If-Match` = la versión que el cliente vio. 403 de almacenamiento → pide URL nueva (una vez). 412 al firmar → no firma, recarga y avisa en el editor. Firma inválida/PNG malo → se queda en pantalla conservando el trazo |
| **Acta firmada** | Banner de inmutabilidad, firmante, fecha, **huella corta del contenido** (`a1b2c3d4…e8f90a1b`), imagen de la firma con reintento. El editor desaparece |
| Guardas | "Firma del cliente" deshabilitada si no se guardó o hay cambios sin guardar; al salir con cambios sin guardar se pide confirmar |

### Verificación

- `flutter analyze` limpio · formato limpio · **236 tests en verde** (+3 opcionales contra backend). Nuevos: modelo y borrador (conversión a `PUT`, orden, notas, validación, fusión `keepDirtyValues`), validez y exportación de la firma (**PNG real de 800×300** renderizado en test), flujo de 3 pasos (feliz, 403→URL nueva, dos 403, sin red, 412, clasificación de errores), almacén drift incl. **migración v1→v2 con datos previos**, y 21 flujos de pantalla.
- **Prueba real contra backend** (`test/live`, opt-in): dueño guarda recepción (checklist, daños, km, combustible, objetos) y el mecánico la lee; **el mecánico recibe 403 al intentar escribirla**; segundo guardado con versión vieja → **412**; reemplazo total; **firma con PNG real subido al emulador de GCS** (`hash` de 64 hex, firma servida como PNG por URL firmada); luego guardar de nuevo → **409 `RECEPTION_ALREADY_SIGNED`**; el mecánico ve el acta firmada. **Pasó completo.**
- `flutter build apk --debug` compila.

### Defectos encontrados al probar (corregidos)

- **Caída por modificar un provider en `didUpdateWidget`** (Riverpod lo prohíbe durante la construcción): el editor dejaba la pantalla rota al recibir una versión nueva. Ahora la marca de "cambios sin guardar" se aplica al terminar el frame.
- **Pérdida de datos por cierre obsoleto:** los botones del checklist/daños operaban sobre el borrador de la última construcción, así que dos eventos en el mismo frame (escribir una nota y tocar "Marcar lo pendiente como Bien") **perdían la nota**. Ahora cada cambio se aplica sobre el borrador vigente.
- **El aviso "Daño agregado" tapaba los botones Guardar/Firma**: eliminado (la lista ya muestra el daño).

### Efectos en el entorno local (declarados)

- Levanté y detuve de nuevo `pnpm local:up --no-jobs` (Docker queda corriendo; base sin resetear). La prueba live creó **OT-14, OT-15 y OT-16**, todas **CANCELADAS** (OT-14 con una acta firmada que ya no se puede borrar por diseño).

### Pendiente / no verificado (honestidad)

- **B4 (permiso del mecánico)** y decisión de producto §14: sin eso, el mecánico solo lee la recepción.
- **Nada probado en dispositivo/emulador**: el lienzo de firma con dedo real, el rendimiento del dibujo, el teclado numérico y los selectores solo están cubiertos por tests con gestos simulados. El diagrama de daños es esquemático (botones por zona), **no** una silueta del vehículo; conviene validarlo con mecánicos.
- **PDF del acta de recepción** (ver/compartir) no está: va con la Fase 6 (PDFs y compartir).
- **Último kilometraje conocido** del vehículo no se muestra como pista (el web sí); requiere `GET /vehicles/:id/mileage-readings`.
- **Fotos de ingreso:** hay acceso directo a la pestaña Fotos con la etapa elegida, pero no una tira de miniaturas dentro de la recepción.
- Con 5 pestañas la barra se desplaza: *Fotos* y *Recepción* pueden quedar fuera de pantalla en teléfonos angostos (descubribilidad por validar).
- La edición simultánea de una recepción ya firmada desde otro dispositivo se resuelve al recargar; no hay notificación en vivo.

## Fase 5 — Crear orden y clientes/vehículos (implementada y verificada contra backend)

> **Dependencia de producto sigue abierta (B4):** hoy la API **niega al mecánico** crear clientes y órdenes (confirmado en la prueba real: `403` ya en el primer paso, "Tu rol no tiene permiso…"), y tampoco puede listar miembros para asignar. La app ya está lista: el botón **Nueva orden** aparece cuando `/auth/me` incluya `work_orders.create` para el rol. Todo se probó con el rol dueño/recepción.

### Hecho

| Ítem | Detalle |
|---|---|
| **Botón "Nueva orden"** en la lista | Solo con `work_orders.create`. Ruta `/orders/new` (admite `?plate=` para precargar la matrícula desde otras pantallas) |
| **Búsqueda del vehículo** | Matrícula normalizada **mientras se escribe** (mayúsculas, sin espacios/guiones/puntos), búsqueda a los 250 ms solo si es válida (3–10 alfanuméricos), con reintento si falla |
| **Vehículo encontrado** | Ficha (matrícula, marca/modelo/año), dueño con llamar/WhatsApp, **último kilometraje**, y **aviso si ya tiene una orden abierta** con enlace a ella. No se pide cliente ni datos del vehículo |
| **Vehículo nuevo** | Alta rápida: marca, modelo (≤ 80) y año (1900…año próximo) opcionales |
| **Cliente** | Existente (buscador en hoja con espera de 250 ms: nombre, teléfono o documento) o nuevo (nombre ≤ 200 + teléfono uruguayo/internacional validado con el dominio ya portado, normalizado a E.164) |
| **La visita** | Motivo (≤ 4000) con los **8 atajos** del panel web (sin duplicar), kilometraje (0…9.999.999), entrega prometida (Hoy/Mañana 18:00 en hora de Montevideo, selector, quitar), **asignar a** (solo con `work_orders.assign` + `members.read`) |
| **Secuencia con recuperación** (`NewOrderSubmitter`) | cliente → vehículo → orden (→ asignación). Lo ya creado **se recuerda y no se vuelve a crear**: el cliente nuevo pasa a "existente" elegido y el vehículo creado pasa a "encontrado". Un vehículo creado antes **solo se reutiliza si la matrícula no cambió** |
| **Idempotencia** | `Idempotency-Key` estable por intento (reintento tras corte de red = misma orden), clave nueva si el cuerpo cambió (evita `IDEMPOTENCY_KEY_REUSED`) y tras cada éxito. Un doble toque no lanza dos secuencias |
| Errores | `VEHICLE_PLATE_DUPLICATE` en el campo de la matrícula; errores de campo del servidor mapeados según la etapa (cliente / vehículo / orden); aviso "Ya guardamos parte de los datos" con lo creado; asignación fallida no falla la orden |
| **Éxito** | "Orden OT-000123 creada" + "El vehículo … de … ya está en el taller", aviso de kilometraje menor al último, **Registrar recepción** (con `reception.write`) que abre la orden **directo en la pestaña Recepción**, Ver orden, Nueva orden (formulario limpio con clave nueva) |
| Detalle | Admite pestaña inicial por URL (`?tab=reception\|photos`) |

### Verificación

- `flutter analyze` limpio · formato limpio · **281 tests en verde** (+4 opcionales contra backend). Nuevos: 25 de lógica (validación completa, atajos, claves de idempotencia, orquestador: vehículo existente, todo nuevo, cliente existente, matrícula duplicada, reintentos sin duplicar, matrícula cambiada, clave repetida, errores de campo por etapa, asignación, doble toque) y 20 flujos de pantalla.
- **Prueba real contra backend** (opt-in): el técnico recibe `403` al intentar crear; el dueño crea **cliente + vehículo + orden** en una secuencia (matrícula normalizada, km y motivo), la búsqueda por matrícula devuelve el vehículo con su último km (5000, registrado por la orden), la lista filtrada por vehículo muestra la orden abierta, la **matrícula duplicada** se marca en su campo, **la misma `Idempotency-Key` devuelve la misma orden** y con otro cuerpo da `422`, un km menor al último devuelve el aviso `MILEAGE_DECREASED`, se asigna al técnico, y el técnico recibe `403` al listar miembros. **Pasó completo, dos corridas seguidas** junto con las otras tres pruebas reales.
- `flutter build apk --debug` compila.

### Defectos / hallazgos al probar (corregidos)

- **Reutilizar un vehículo creado con otra matrícula:** si tras un fallo la persona cambiaba la matrícula, el reintento habría creado la orden sobre el vehículo viejo. Ahora solo se reutiliza si la matrícula coincide (con test).
- **Conflicto de nombres:** `Page` de la app chocaba con `Page` de Flutter; resuelto con import con prefijo.
- **Las pruebas reales superaban el límite de login** (5 por minuto por correo, `429 RATE_LIMITED`): comparten una sesión por usuario. La app ya traduce el `429` a "Hiciste demasiados intentos…".

### Efectos en el entorno local (declarados)

- Levanté y detuve de nuevo `pnpm local:up --no-jobs` (Docker queda corriendo; base sin resetear). Las pruebas reales crearon y **cancelaron** las órdenes OT-17 a OT-23 (algunas por corridas fallidas por el límite de login), y la de nueva orden **borró** su vehículo y cliente de prueba. OT-19 y las equivalentes de recepción conservan acta firmada.

### Pendiente / no verificado (honestidad)

- **B4:** sin `work_orders.create` y sin autoasignación en el backend, el mecánico no ve el botón. La **autoasignación** al crear (para que la orden creada por el mecánico quede suya) es del backend; la app hoy solo asigna con `work_orders.assign` + `members.read` (dueño/admin). **La recepción no puede listar técnicos** (gap B4 #8: falta `GET /workshop/assignable-members`).
- **Nada probado en dispositivo/emulador** (teclados, selectores de fecha, hoja del buscador, foco al escribir la matrícula). iOS sin compilar.
- Sin edición de clientes/vehículos (listado, detalle, editar, transferir, registrar km) ni búsqueda global: van en la Fase 6.
- La ficha del vehículo encontrado no muestra el historial de órdenes (solo el aviso de orden abierta).
- El cliente existente se busca con la API estándar; no hay alta con documento/email (solo nombre + teléfono, como el panel).
- Orden creada con `promisedAt` por selector usa la zona fija de Montevideo (igual que antes; pendiente `Workshop.timezone`).

## Fase 6 — Enlace, PDFs, compartir, búsqueda, avisos, resumen y fichas (implementada y verificada contra backend y worker)

### Hecho

| Ítem | Detalle |
|---|---|
| **Navegación inferior** | **Órdenes · Buscar · Avisos (con insignia de no leídos) · Resumen**. Cada pestaña conserva su estado; tocar la activa vuelve a su raíz. Detalle, nueva orden y fichas son pantallas completas. Se sigue entrando por Órdenes |
| **Búsqueda global** | Patente, nombre (tolera errores de tipeo), teléfono, documento o número de orden; espera de 250 ms; resultados agrupados (Órdenes / Vehículos / Clientes, hasta 10 por grupo); vacío, error con reintento; cada resultado abre su ficha |
| **Avisos** | Bandeja Todas / No leídas, insignia consultada cada 60 s, marcar una (optimista, vuelve atrás si falla) o todas, paginación, **textos en español de cada plantilla** (orden asignada/desasignada/nueva, cambio de estado con los estados traducidos, presupuesto aprobado/rechazado con canal, mantenimiento); **tocar abre la orden**. Plantilla desconocida no rompe |
| **Resumen** | Contadores por estado abierto (`100+` si hay más), **vencidas** y **se entregan hoy** (por día calendario de Montevideo), hasta 5 cada una; el técnico consulta solo lo suyo; tocar un contador abre Órdenes filtrada por ese estado |
| **PDFs** | Menú "PDF" en la orden (con `documents.read`): **ver o compartir la orden o el acta de recepción**. Descarga con la sesión (la API exige Bearer) a una carpeta temporal con el nombre del web (`OT-000123.pdf`, `OT-000123-ingreso.pdf`), y abre con el visor del sistema o la hoja de compartir. PDF vacío, sin visor o sin red → mensaje claro |
| **Enlace del cliente** | Bloque en el Resumen de la orden (con `portal_link.manage`): estado (sin enlace / activo hasta… con último acceso y aperturas / vencido / revocado), **generar**, **generar uno nuevo** (con confirmación: el anterior deja de funcionar), **revocar** (con confirmación). El enlace completo **se muestra una sola vez** con *Copiar*, *Compartir* y *Compartir por WhatsApp* (`wa.me` que arma la API con la plantilla del taller). La `Idempotency-Key` se mantiene en los reintentos (misma clave = mismo enlace) y se renueva tras un éxito |
| **Ficha del vehículo** | Datos, dueño (enlace a su ficha), **lecturas de kilometraje** con su origen, **Registrar kilometraje** (todos los roles; avisa si es menor al último), **órdenes** del vehículo y **Nueva orden** con la matrícula precargada |
| **Ficha del cliente** | Contacto con llamar/WhatsApp, documento, email, vehículos y **órdenes recientes** (la API no filtra por cliente: se arman desde sus vehículos, como el panel web) |
| Enlaces cruzados | La matrícula y el cliente de la cabecera de una orden abren sus fichas |
| Refactor | `Page` → `CursorPage` (chocaba con `Page` de Flutter) |

### Verificación

- `flutter analyze` limpio · formato limpio · **335 tests en verde** (+5 opcionales contra backend). Nuevos: textos de cada aviso, bandeja (insignia, marcar, filtrar, paginar, error, revertir), resumen (cálculo de vencidas/hoy en hora de Montevideo, contadores, navegación filtrada), búsqueda, `PdfService` y menú de PDF, enlace de seguimiento (con portapapeles simulado: se copia el enlace exacto), fichas de vehículo/cliente y registro de kilometraje.
- **Prueba real contra backend y worker** (opt-in): crea cliente + vehículo + orden asignada al mecánico y comprueba, **como mecánico**, la búsqueda por patente, por número de orden y por nombre; la ficha y las lecturas (el km de ingreso aparece como *Recepción*; registrar uno menor avisa); **el worker genera el aviso "te asignaron una orden"** con ids y patente, que se interpreta, se marca leído y baja el contador; **PDF de orden y de acta descargados** (`%PDF`); y, como dueño, el **enlace de seguimiento** (la misma clave devuelve el mismo enlace, otra clave lo reemplaza, revocar lo desactiva) mientras **el mecánico recibe 403 al generarlo**; y el resumen cuenta la orden como "Recibida". Pasó, junto con las otras cuatro pruebas reales.
- `flutter build apk --debug` compila con `share_plus` y `open_filex`.

### Hallazgos (corregidos)

- La barra inferior duplicó el texto "Órdenes" (título y etiqueta): ajusté los dos tests que lo asumían único.
- Los pickers/listas perezosas exigen pantallas altas en los tests (ya documentado en el patrón de pruebas).

### Efectos en el entorno local (declarados)

- Levanté y detuve de nuevo `pnpm local:up --no-jobs` (Docker queda corriendo; base sin resetear). Las pruebas reales crearon y **cancelaron** las órdenes OT-39 a OT-44 y **borraron** los vehículos y clientes de prueba (no se puede borrar una orden con acta firmada: OT-39 la conserva).

### Pendiente / no verificado (honestidad)

- **Nada probado en dispositivo/emulador**: abrir el PDF con un visor real, la hoja de compartir, el portapapeles real, WhatsApp, la barra inferior y las animaciones solo están cubiertos por tests con falsos y el APK compilado. `open_filex`/`share_plus` pueden requerir ajustes de `FileProvider`/permisos en Android que no se comprobaron; iOS sin compilar.
- **Avisos sin push**: se consultan al abrir y cada 60 s en primer plano; el aviso real fuera de la app es B3 + Fase 9.
- **PDF del presupuesto** no está (llega con la Fase 7). La recepción puede abrirse como PDF aunque esté pendiente de firma (la API lo permite).
- Fichas **de solo lectura** salvo registrar kilometraje: no se editan datos del cliente/vehículo ni se transfiere el dueño (el mecánico tampoco tiene `customers.write`/`vehicles.write`; sería para recepción/dueño).
- El **resumen** no incluye citas ni mantenimientos (V2) ni un bloque "mis órdenes" aparte (la pestaña Órdenes ya filtra por "Solo mías").
- La insignia se actualiza cada 60 s: un aviso nuevo puede tardar hasta ~1 min más lo que demore el worker (1–2 min).
- El enlace generado vive solo en memoria de la pantalla: si se sale sin copiarlo hay que generar otro (así lo exige el diseño del servidor).

## Fase 7 — Presupuesto (implementada y verificada contra backend)

### Hecho

| Ítem | Detalle |
|---|---|
| **Pestaña Presupuesto** | Solo con `estimates.read` (el mecánico hoy no la ve). Selector de versiones (`PRE-000123`, v1, v2…) con estado; **crear**: en blanco, con los trabajos de la orden o copiando la versión N. Si ya hay un borrador (409 `ESTIMATE_DRAFT_EXISTS`) se abre ese |
| **Editor** (borrador, con `estimates.write`) | Moneda UYU/USD, vigencia (día; vale hasta las 23:59 de Montevideo), notas, líneas (trabajo/repuesto, descripción, cantidad, precio, descuento %, IVA 22/10/0 %) con hoja de edición por línea, **totales en vivo con el mismo cálculo que la API** (BigInt centésimos, half-up por línea). Guardar borrador (`If-Match`), **Enviar al cliente** (congela el contenido), **Eliminar borrador**. Aviso 412 con *Recargar* que conserva lo escrito. Marca la orden como "con cambios sin guardar" |
| **Vista de solo lectura** | Avisos según estado (enviado, aprobado, rechazado, reemplazado, vencido), tarjeta de decisión, **PDF ver/compartir**, **Registrar respuesta del cliente** (aprobar/rechazar, canal presencial/teléfono/otro, con `Idempotency-Key`). Al enviar o decidir se recarga la orden (el aprobado copia los ítems a la orden) |
| Errores | Todos los códigos `ESTIMATE_*` con mensaje en español; los errores del PDF (llegan como bytes) ahora conservan su `code` |

### Verificación

- `flutter analyze` limpio · formato limpio · **384 tests en verde** (+6 opcionales contra backend). Nuevos: validación de campos, totales en vivo (incluye contraste con fixtures del contrato TypeScript), vigencia en hora de Montevideo, cuerpo del PUT, ida y vuelta servidor→editor→cuerpo, y UI (crear, editar, guardar, enviar, 412, decidir, permisos).
- **Prueba real** (opt-in): los totales del cliente igualan subtotal/IVA/total del servidor (incluye bordes de redondeo), guardado y relectura, 412 con versión vieja, enviar congela (`contentHash` de 64 hex; `ESTIMATE_NOT_DRAFT` después), PDF `%PDF`, versión 2 por copia reemplaza a la 1, decidir por teléfono aprueba y copia 5 ítems a la orden, la repetición con la misma clave es idempotente, la segunda decisión da `ESTIMATE_NOT_PENDING`, y el **mecánico recibe 403 `ESTIMATE_FORBIDDEN`** en listar/leer/PDF.
- `flutter build apk --debug` compila.

### Defectos encontrados al probar (corregidos)

- Los errores de PDF llegaban como bytes y se perdía el `code`: `ProblemDetailsInterceptor` decodifica cuerpos binarios (con tests).
- Una corrida fallida dejó datos de prueba (OT-45, vehículo y cliente): se limpiaron por API, y ahora las pruebas reales **limpian solas aunque fallen** (`addTearDown`).

### Efectos en el entorno local (declarados)

- Levanté y detuve `pnpm local:up --no-jobs` (Docker queda corriendo; base sin resetear). Pruebas reales crearon/cancelaron OT-46 a OT-52 y borraron sus vehículos y clientes (OT-46 conserva un acta firmada).

### Pendiente / no verificado (honestidad)

- **Nada probado en dispositivo/emulador**; iOS sin compilar. Abrir/compartir el PDF real sigue sin comprobarse.
- **Decisión de producto abierta**: el mecánico no ve presupuestos ni precios. Si producto lo habilita, solo cambia el permiso en el backend; la app ya lo respeta.
- La **edición en el editor no tiene cola offline**: sin red se conserva el borrador en pantalla pero no se guarda (Fase 9).
- Líneas opcionales (`optional`) no se editan en el móvil (se envían en `false`).
- El editor no reordena líneas.

## Refactor — Clean Architecture por feature y configuración por entorno (2026-12-14)

Sin cambios de comportamiento: `flutter analyze` limpio, formato limpio y **420 tests en verde** (los 384 previos
sin modificar su intención + 36 nuevos), más `flutter build apk --debug` correcto con `--dart-define-from-file`.

| Ítem | Resultado |
|---|---|
| Capas por feature | `domain` (entities, repositories, usecases, logic) · `data` (repositories, mappers, datasources) · `presentation` (pages, widgets, providers). Ver `docs/ARCHITECTURE.md` |
| Entidades sin JSON | El parseo pasó a `data/mappers` (`xxxFromJson`); `ReceptionDraft` se persiste con `receptionDraftToJson` |
| Contratos | Interfaces en `domain/repositories` (`AuthApi`/`EvidenceApi`/`ReceptionApi` → `*Repository`); implementaciones `Dio*` en `data` |
| Ciclos entre features | Roto: `NoticeBanner` → `core/ui`, `IdempotencyKeys` → `core/utils`, `ItemKind`/`CursorPage` → `lib/domain`, `Perm` → `auth/domain` |
| `core` sin features | Los almacenes drift salieron de `core/storage` a la `data` de cada feature; `Can`/`canProvider` a `auth/presentation` |
| Errores | `mapDioError` (data, conoce Dio) y `asApiException` (resto de capas, puro) |
| DI | `app/providers.dart` pasó a barrel de `app/di/*` (un módulo por feature) |
| Configuración | `AppConfig.parse/forFlavor`: URL de la API, timeouts de API y subida, polling de avisos, tamaño y calidad de foto. `env/*.json` + `docs/CONFIGURATION.md`; validación al arrancar |
| Tests nuevos | `test/architecture` (reglas de capas), `test/data/mappers_test`, `test/core/app_config_test`, `test/app/di_wiring_test` |

Pendiente de este refactor: la UI de `orders` sigue componiendo pestañas de otras features (`presentation` →
`presentation`, permitido); no se ejecutaron en este paso las pruebas `test/live` (requieren backend).

## Detalle de la orden alineado con el panel web (2026-12-20)

Se portaron a la app los cambios del detalle de la orden que `GestionTM` hizo entre el 14 y el 20 de diciembre
(commits `64b8acd`, `90f9112`, `a5ea60b`, `d3066f9`, `c345308`, `8a987a9`, `117b2fc`, `452afd0`, `7dae9f2`).
`flutter analyze` limpio, formato limpio y **456 tests en verde** (+36 nuevos). Sin probar en emulador ni contra el backend real.

| Cambio del web | En la app |
|---|---|
| Precio, descuento e IVA por ítem, moneda y totales (`work_orders.prices`) | Pestaña Ítems: campos de precio sin IVA, descuento (%) e IVA, total de línea y totales en vivo con `calculateEstimate` (misma función que la API); moneda editable solo mientras ningún ítem tenga precio; aviso de ítems sin precio. El mecánico no recibe ni envía dinero |
| Repuestos del inventario en la orden (módulo `INVENTORY` + `inventory.read`) | `MeData.modules`; feature `inventory` (`GET /inventory/parts`); selector de repuesto en hoja inferior que precarga nombre, precio por unidad e IVA; existencia, faltante, unidad y estado del descuento (`stockIssued`); aviso de repuestos sin descontar; `partId: null` solo si el ítem ya tenía repuesto |
| Ítems de un presupuesto aprobado de solo lectura (`fromEstimate`) | Fila bloqueada con candado: solo se marca *Hecho*; `ORDER_ITEM_LOCKED` ofrece Recargar |
| Una orden por garantía no lleva presupuesto (`warrantyId`) | Sin pestaña Presupuesto (un acceso directo cae en Resumen) y aviso de que va directo a reparación |
| Fotos: bloqueo con recepción firmada y orden cerrada | Con la recepción firmada, la etapa Recepción no se elige (la captura pasa a Diagnóstico, con aviso) y no se borran sus fotos; en orden entregada/cancelada nadie borra (ni `delete_any`) |
| Mensajes nuevos de la API | `INSUFFICIENT_STOCK`, `ITEM_PART_INVALID`, `ORDER_CURRENCY_MISMATCH`, `ORDER_ITEM_LOCKED`, `EVIDENCE_ORDER_CLOSED`, `EVIDENCE_RECEPTION_LOCKED`, `EVIDENCE_ESTIMATE_LOCKED`, garantías |

No se portó (a propósito):
- **Fotos por línea del presupuesto** (Plan/22): el web las dejó detrás de un flag apagado.
- **Papelera en cada miniatura**: la app borra desde el visor (la pulsación larga ya es selección múltiple); las reglas de bloqueo aplican igual.
- **Tarjeta de seguimiento/aviso del asistente de IA** y el resto de módulos (inventario, reportes, asistente): no son del detalle de la orden.

## Login corregido y acceso con huella (2026-12-20)

- **Login**: la API pide `identifier` (email o `usuario@taller`) en vez de `email` (commit `417f10e` del backend). `AuthUser.email` ahora puede ser nulo y se leen `username` y `mustChangePassword`. Pendiente: pantalla para cambiar la clave temporal (hoy solo se avisa con `PASSWORD_CHANGE_REQUIRED`).
- **Acceso con huella** (`local_auth`; huella, rostro o PIN del teléfono):
  - *Entrar sin escribir*: tras un login con clave se ofrece activarlo (confirma la huella y guarda las credenciales en Keystore/Keychain). Si la sesión vence, el login pide la huella solo y hay botón «Entrar con huella».
  - *Bloqueo al abrir*: con el acceso activado y sesión guardada, la app abre bloqueada hasta confirmar la huella (`AppLockGate`).
  - Las credenciales solo se leen tras una autenticación exitosa; se borran al desactivar (menú de la cuenta), al cerrar sesión a propósito, si el servidor las rechaza (cambió la clave) o si el teléfono pierde su bloqueo de pantalla.
  - Android: `USE_BIOMETRIC`, `MainActivity` pasa a `FlutterFragmentActivity` y `LaunchTheme` hereda de AppCompat; iOS: `NSFaceIDUsageDescription`.
  - Límites: no se vuelve a bloquear al volver del segundo plano (la cámara y la galería pausan la app); las credenciales no quedan atadas criptográficamente a la huella ni se detecta que se registró otra; sin probar en dispositivo.

## Siguiente: Fase 8 — Entrega y mensajes

**Bloqueada por backend (B5 entrega, B6 mensajes) y por decisiones de producto (§14)**: acta de entrega (firma, kilometraje de salida, checklist) y qué significa "mensajes" (nota interna, mensaje al cliente por WhatsApp/portal, o chat del equipo). Sin esas definiciones no se puede construir sin inventar contrato.

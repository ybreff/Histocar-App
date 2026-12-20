# Plan de implementación — App móvil para mecánicos (Flutter)

Estado: borrador para revisión · Fecha: 2026-12-05
Fuente: análisis del monorepo `../GestionTM` (API NestJS, web React, `packages/contracts`, `Plan/*`, `docs/*`, `docs/api/openapi.json`).
Documento hermano: [`01-cambios-backend-requeridos.md`](./01-cambios-backend-requeridos.md).

---

## 1. Resumen ejecutivo

La app móvil es un cliente nuevo del mismo backend (`/api/v1`), pensado para el rol **mecánico** (`TECHNICIAN`): recibe órdenes asignadas, o las crea él mismo, y desde el celular toma fotos, registra recepción con firma, arma presupuestos, comparte el enlace de seguimiento por WhatsApp, cambia estados y entrega el vehículo.

Hallazgos del análisis que condicionan el plan:

1. **El backend cubre ~70 % de lo pedido, pero el rol mecánico hoy no puede hacer varias de las cosas que se piden.** Un `TECHNICIAN` actualmente:
   - no puede crear órdenes (`work_orders.create` es solo FRONT_DESK);
   - no puede escribir ni firmar la recepción (`reception.write`);
   - recibe 403 `ESTIMATE_FORBIDDEN` en todo presupuesto (decisión explícita de producto: el técnico no ve precios);
   - no puede gestionar el enlace del portal (`portal_link.manage`);
   - no puede tomar una orden libre (solo ve las asignadas).
2. **No existen en el backend**: entrega formal (acta/firma/PDF de entrega), mensajes/chat, push (FCM/APNs), refresh de sesión apto para móvil (el refresh token viaja solo por cookie `__session` `SameSite=Strict`), sincronización incremental.
3. **El OpenAPI es utilizable pero necesita retoques** para generar un cliente Dart (sin `servers`, referencia de seguridad `__session` colgada, sin schema de error, dinero como `number`).
4. **Localización: el producto es para Uruguay**, no Chile: moneda UYU/USD, IVA 22/10/0 %, teléfono +598, zona `America/Montevideo`, "matrícula/patente" `^[A-Z0-9]{3,10}$`, documento "CI o RUT" en texto libre, voseo rioplatense en la UI. La app debe respetarlo.
5. Gran parte de la lógica de dominio ya está resuelta en TypeScript y **debe replicarse en Dart con pruebas de contrato**: máquina de estados, cálculo de presupuesto (bigint, half-up por línea), validadores de patente/teléfono, checklist de 15 ítems, límites de evidencia/firma.

**Decisiones de producto bloqueantes** (ver §14): permisos del mecánico (¿ve precios?), alcance de "mensajes", alcance de "entrega", política offline.

**Estimación orientativa**: ~22–26 semanas calendario con 2 devs Flutter + 1 dev backend en paralelo (backend crítico listo antes de F4). MVP utilizable en terreno (fotos, estados, recepción, enlace) en ~12 semanas.

---

## 2. Alcance funcional (paridad con el módulo web)

Leyenda: **Web** = ya existe en backend/web; **BE+** = requiere cambio de backend (ver doc 01); **Nuevo** = no existe en ningún lado.

| # | Funcionalidad | Origen | Prioridad |
|---|---|---|---|
| 1 | Login, selección/cambio de taller, logout, sesión persistente, biometría local | Web + BE+ (refresh móvil) | MVP |
| 2 | Lista de "mis órdenes" con filtros (estado multi, búsqueda por nº/patente), vencidas, paginación por cursor | Web | MVP |
| 3 | Detalle de orden: cabecera, vehículo, cliente (llamar / WhatsApp), asignado, fecha prometida | Web | MVP |
| 4 | Cambio de estado (siguiente sugerido + menú, notas internas/públicas, cancelar, manejo 412/422) | Web | MVP |
| 5 | Resumen editable: queja, diagnóstico (interno), nota pública, fecha prometida (`If-Match`) | Web | MVP |
| 6 | Ítems de trabajo (mano de obra / repuesto / otro, cantidad, hecho) | Web | MVP |
| 7 | Historial de estados | Web | MVP |
| 8 | **Fotos**: cámara, galería, etapa, visibilidad, cola persistente con reintentos, visor, caption, borrado, selección múltiple | Web | MVP |
| 9 | **Recepción**: checklist 15 ítems, daños por zona, combustible, km, pertenencias, fotos de recepción, guardado versionado | Web + BE+ (permiso) | MVP |
| 10 | **Firma del cliente** en pantalla (PNG ≤ 300 KB, 3 pasos) | Web + BE+ (permiso) | MVP |
| 11 | **Crear orden** (matrícula → búsqueda, alta rápida de vehículo/cliente, queja con chips, km, fecha prometida), autoasignación | Web + BE+ (permiso) | MVP |
| 12 | **Compartir enlace de seguimiento** (generar, regenerar, revocar, copiar, WhatsApp/share sheet) | Web + BE+ (permiso) | MVP |
| 13 | PDFs: orden, recepción, presupuesto (ver / compartir) | Web | MVP |
| 14 | **Presupuesto**: versiones, crear (vacío / desde ítems / copia), editor con totales en vivo, enviar, descartar, registrar respuesta del cliente (presencial/teléfono), PDF | Web + BE+ (permiso/visibilidad precios) | V1 |
| 15 | Notificaciones in-app (campana, bandeja, leer una/todas) | Web | V1 |
| 16 | **Notificaciones push** (asignación, cambio de estado, presupuesto aprobado/rechazado, mensajes) | Nuevo | V1 |
| 17 | **Entrega**: checklist de salida, km/combustible de salida, firma de conformidad, PDF de entrega, paso a `DELIVERED`, sugerencias de mantenimiento | Nuevo (BE+) | V1 |
| 18 | **Mensajes**: hilo interno por orden (taller) y, en fase posterior, canal con el propietario vía portal | Nuevo (BE+) | V1 (interno) / V2 (propietario) |
| 19 | Búsqueda global (clientes, vehículos, órdenes) | Web | V1 |
| 20 | Dashboard del mecánico (contadores por estado, vencen hoy, mis órdenes) | Web + BE+ (endpoint resumen) | V1 |
| 21 | Clientes y vehículos: listar, detalle, editar, registrar km | Web | V1 |
| 22 | Agenda (día/semana, convertir cita en orden "llegó el cliente") | Web | V2 |
| 23 | Mantenimiento: próximos vencimientos, programar, marcar hecho | Web | V2 |
| 24 | Escaneo de VIN/matrícula (OCR), notas de voz | Nuevo (brecha 3.3 #12 del análisis competitivo) | V2 |
| 25 | Modo offline robusto (lectura cacheada + cola de mutaciones) | Nuevo | V1 (parcial) / V2 |
| 26 | Cuenta: perfil, cambiar contraseña | Web | V1 |

**Fuera de alcance** (web-only, no tiene sentido en móvil): kanban, paleta Ctrl+K, administración del taller/usuarios/invitaciones, export CSV, consola de plataforma, MFA de plataforma.

---

## 3. Arquitectura

### 3.1 Principios

- **Un solo backend, un solo contrato.** La app no tiene lógica de servidor propia; todo pasa por `/api/v1`.
- **El servidor es la autoridad** de permisos, transiciones y totales. La app replica reglas solo para UX (ocultar acciones, calcular en vivo) y nunca confía en ellas.
- **Offline-tolerante, no offline-first completo** en el MVP: lecturas cacheadas, cola persistente de fotos y de mutaciones idempotentes. Resolución de conflictos con `If-Match`/`version` del servidor.
- **Feature-first**, capas `presentation / application / domain / data` por feature.

### 3.2 Stack propuesto

| Necesidad | Elección | Notas |
|---|---|---|
| Framework | Flutter estable (3.x) + Dart 3 | iOS y Android desde un código |
| Estado | **Riverpod** (`flutter_riverpod`, `riverpod_generator`) | testeable, sin `BuildContext` |
| Navegación | `go_router` | deep links (notificación → orden) |
| HTTP | `dio` + interceptors (auth, retry, idempotency, problem+json) | |
| Modelos | `freezed` + `json_serializable` | |
| Cliente API | Generado con `openapi_generator` (`dart-dio`) **tras** corregir el spec (doc 01, B8). Alternativa: repos escritos a mano sobre Dio para el núcleo | decidir en spike F0 |
| Base local | `drift` (SQLite) | caché de lectura + outbox de mutaciones + cola de fotos |
| Almacenamiento seguro | `flutter_secure_storage` | refresh token (Keychain/Keystore) |
| Biometría | `local_auth` | desbloqueo de app, no reemplaza login |
| Cámara/galería | `image_picker` (v1) → `camera` si se necesita UX propia | |
| Compresión / HEIC | `flutter_image_compress` | **HEIC → JPEG obligatorio**: el backend acepta HEIC pero no genera miniatura ni permite compartirlo |
| Subida en segundo plano | `workmanager` (Android) + `background_downloader` o URLSession background (iOS) | PUT directo a GCS firmado |
| Firma | `CustomPainter` propio (puntos normalizados, reglas del web) | sin dependencia |
| PDF | `pdfx`/`syncfusion` no; usar `open_filex` + `share_plus` con archivo temporal | descarga con bearer |
| Compartir / WhatsApp | `share_plus`, `url_launcher` (`wa.me`, `tel:`) | |
| Push | `firebase_messaging` + `flutter_local_notifications` | requiere B3 |
| Conectividad | `connectivity_plus` | |
| Dinero | `decimal` o `BigInt` en centavos | **nunca `double`** |
| i18n/formatos | `intl` con `es_UY` | diccionario tipado `es` único |
| Logs/errores | `sentry_flutter` o Crashlytics + `POST /public/client-errors` equivalente | |
| Tests | `flutter_test`, `mocktail`, `integration_test`, `golden_toolkit`/`alchemist`, `patrol` para e2e | |
| Lint | `very_good_analysis` o `flutter_lints` estricto | |

### 3.3 Estructura del repositorio (`GestionTM_App/`)

```
GestionTM_App/
├── apps/mobile/                  # app Flutter
│   ├── lib/
│   │   ├── main_dev.dart / main_staging.dart / main_prod.dart
│   │   ├── app/                  # MaterialApp, router, tema, bootstrap
│   │   ├── core/
│   │   │   ├── config/           # flavors, base URL
│   │   │   ├── network/          # dio, interceptors, problem_details, idempotency
│   │   │   ├── auth/             # session manager, token store, biometría
│   │   │   ├── storage/          # drift DB, secure storage
│   │   │   ├── sync/             # outbox, connectivity, reintentos
│   │   │   ├── permissions/      # matriz de permisos, widget Can
│   │   │   ├── i18n/             # es.dart (claves tipadas), formatos es_UY
│   │   │   └── ui/               # design system, componentes
│   │   ├── domain/               # reglas puras (espejo de packages/contracts)
│   │   │   ├── work_order_state_machine.dart
│   │   │   ├── estimate_calculator.dart
│   │   │   ├── plate.dart, phone.dart, money.dart
│   │   │   └── reception_checklist.dart
│   │   └── features/
│   │       ├── auth/ orders/ order_detail/ reception/ signature/ evidence/
│   │       ├── estimates/ delivery/ messages/ portal_link/ documents/
│   │       ├── notifications/ search/ dashboard/ customers/ vehicles/
│   │       ├── appointments/ maintenance/ account/
│   │       └── (cada una: data/ application/ presentation/)
│   ├── test/ integration_test/ android/ ios/
├── packages/
│   └── gestiontm_api/            # cliente generado (dart-dio) o escrito a mano
├── contract_fixtures/            # JSON exportado desde TS para pruebas cruzadas
├── tools/                        # scripts: generar cliente, exportar fixtures
├── Plan/
└── .github/workflows/
```

### 3.4 Contrato cruzado TS ↔ Dart (crítico)

Para que la lógica replicada no derive:

- Exportar desde `GestionTM/packages/contracts` fixtures JSON (casos de transición de la máquina de estados, casos de `calculateEstimate`, validación de patente/teléfono, límites). Script en `GestionTM_App/tools/export-fixtures`, versionado en `contract_fixtures/`.
- Tests Dart que corren **los mismos casos** y deben dar los mismos resultados (redondeo half-up por línea: `lineSubtotal → lineTax → lineTotal`).
- Check de CI: si cambia `docs/api/openapi.json` en el monorepo, el cliente Dart se regenera y falla si hay diff no commiteado (análogo a `api:client:check`).
- Fuente de verdad para el estado de la orden en UI: `WorkOrderDto.allowedTransitions[]` que ya manda la API. La máquina de estados local es solo respaldo para offline/validación previa.

---

## 4. Autenticación y sesión

Situación actual: access JWT HS256 15 min en `Authorization: Bearer`; refresh opaco rotativo **solo en cookie** `__session` (`HttpOnly`, `SameSite=Strict`, `Path=/api/v1/auth`); `SessionResponseDto` no incluye el refresh token.

Plan:

1. **Preferido:** backend implementa modo móvil (B1): refresh token en body de login/refresh/select-workshop y aceptado en body/header de `refresh`, `logout`, `switch-workshop`. La app lo guarda en `flutter_secure_storage`.
2. **Fallback (solo si B1 se retrasa):** `dio_cookie_manager` + `PersistCookieJar` cifrado. Frágil (Path restringido, `SameSite`); no recomendado para producción.
3. `SessionManager` (equivalente a `session-manager.ts`): access token solo en memoria; refresh **single-flight**; reintento único tras 401; `REFRESH_RACE` → reintentar tras 400 ms; 5xx/red/429 en refresh **no** cierra sesión; 401/403 en refresh → sesión expirada.
4. Flujos: login → `SessionResponse` | `requiresWorkshopSelection` (selectionToken 5 min → `select-workshop`) ; cambio de taller; recuperar contraseña (deep link con token en fragmento → manejar como `gestiontm://reset#token` o universal link); aceptar invitación.
5. `GET /auth/me` al arrancar y tras refresh: rol + `permissions[]` → `Can`/`useCan`.
6. Bloqueo por biometría al volver del background (opcional, configurable); logout limpia: secure storage, drift (datos sensibles), cola de mutaciones **no enviadas se avisan antes** (no se descartan silenciosamente).
7. Rate limits del servidor: 5/min por IP+email en login, bloqueo progresivo tras 10 fallos → mapear a mensajes claros (`RATE_LIMITED`, cuenta bloqueada).

---

## 5. Cliente de red

- **Base URL por flavor.** Debe apuntar al dominio de Firebase Hosting (`https://app.<dominio>/api/v1`) o a un dominio propio de la API (B2): QA-10b prevé cerrar `*.run.app`.
- **Interceptors:**
  - `AuthInterceptor`: Bearer, refresh y reintento.
  - `ProblemDetailsInterceptor`: parsea `application/problem+json` (RFC 9457) → `ApiException(status, code, requestId, fieldErrors)`; el mensaje al usuario sale de un mapa `code → texto` (~90 códigos en `apps/web/src/lib/api-errors.ts`, portar y mantener), nunca del `detail` del servidor.
  - `IdempotencyInterceptor`: `Idempotency-Key` estable por intento; regenerar tras 422 `IDEMPOTENCY_KEY_REUSED`; 409 `IDEMPOTENCY_IN_PROGRESS` → espera y reintenta.
  - `IfMatchHelper`: envía `version`/`rowVersion`; 412 → "Recargar" conservando ediciones; 428 es bug de la app.
  - `RetryInterceptor`: solo red/5xx en GET (hasta 2), nunca 4xx, nunca mutaciones sin clave de idempotencia.
- Respuestas binarias (PDF) con `ResponseType.bytes` y bearer.
- Cabecera de cliente `X-App-Version` / `X-Client: mobile` para B9 (forzar actualización) y telemetría.

---

## 6. Datos locales y offline

### 6.1 Niveles

| Nivel | Qué | Cuándo |
|---|---|---|
| N0 | Solo memoria (Riverpod) | F1 |
| N1 | **Caché de lectura en drift**: lista de mis órdenes, detalle, ítems, historial, recepción, evidencias (metadatos + miniaturas en disco), checklists | F2–F4 |
| N2 | **Cola de fotos persistente** (réplica de `upload/engine.ts`) | F3 |
| N3 | **Outbox de mutaciones** idempotentes: cambio de estado, edición de resumen/ítems, guardar recepción, crear orden, enviar firma | F9 |

### 6.2 Cola de fotos (N2) — paridad con web

Pipeline: compresión (lado máx 2560 px, JPEG q0.8, EXIF corregido; omitir si ya ≤ 2560 px y ≤ 1,5 MB; HEIC → JPEG siempre) → `POST /work-orders/:id/evidence/upload-url` (idempotente) → `PUT` directo a la URL firmada de GCS con **exactamente** los `headers` devueltos (`Content-Type`, `x-goog-content-length-range: N,N`) y `sizeBytes` exacto → `POST .../confirm`.
- Concurrencia 2; hasta 5 intentos con backoff 1, 2, 4… máx 30 s ± 20 %.
- Sin red: no gasta intentos; reanuda al volver `connectivity_plus`.
- 403 de storage = URL vencida (10 min) → pedir otra; errores permanentes (`EVIDENCE_MIME_MISMATCH`, tamaño, permisos) quedan visibles con Reintentar/Descartar.
- Persistir en drift (`upload_queue`), con archivo en directorio de la app; reanudar al abrir solo para la misma identidad taller+usuario.
- Subida en segundo plano real (la web no podía): WorkManager/URLSession background. Notificación local de progreso en Android.
- Estado en galería: PROCESSING (refrescar cada 3 s mientras haya), ACTIVE, REJECTED, "Sin miniatura".
- Reglas: PDF siempre `INTERNAL`, etapa `DOCUMENT`; etapa por defecto según estado de la orden (RECEIVED→RECEPTION, DIAGNOSING/AWAITING_APPROVAL→DIAGNOSIS, IN_REPAIR/WAITING_PARTS→REPAIR, READY/DELIVERED/CANCELLED→FINAL); borrado: autor y < 24 h (OWNER/ADMIN siempre).

### 6.3 Outbox de mutaciones (N3)

- Tabla `outbox(id, type, entityId, payload, idempotencyKey, ifMatchVersion, createdAt, attempts, state)`.
- Reglas: una mutación por entidad en orden FIFO; al recibir 412 la mutación pasa a `CONFLICT` y se pide resolución al usuario (recargar, reaplicar, descartar); 4xx de negocio → `FAILED` visible; red/5xx → reintento con backoff.
- Requiere en backend: `Idempotency-Key` en **todas** las mutaciones y `If-Match` obligatorio en estado/ítems (B7).
- **Mutaciones que nunca se encolan offline**: firmar recepción/entrega (necesita guardado previo confirmado) y enviar presupuesto (congela contenido); se bloquea con mensaje claro.

---

## 7. Diseño de pantallas y flujos

Navegación: barra inferior de 4 accesos (**Órdenes, Buscar, Avisos, Más**) + botón de cámara contextual dentro de la orden (el web ya lo hace: `CameraFab`). Objetivos táctiles ≥ 44 px, una mano. Tema claro (tokens del web: primario `#1c4f82`, acento `#c2410c`, fondo `#f5f6f8`, estados con par fondo/texto `--status-*`, WCAG AA); evaluar tema oscuro después.

### 7.1 Órdenes (lista)
- "Mis órdenes" por defecto; filtros por estado (multi) y búsqueda (debounce 250 ms, máx 100 chars, nº `123`/`OT-000123` o matrícula). API acepta un `status` por llamada: una query por estado en paralelo y merge por número desc (como web) — o pedir al backend `status[]` (B7).
- Tarjeta: nº, estado, matrícula + marca/modelo/año, cliente, asignado, fecha prometida, badge "Vencida".
- Paginación por cursor ("cargar más" / scroll infinito), pull-to-refresh, estados vacío/error.
- FAB "Nueva orden".

### 7.2 Detalle de orden (pestañas o secciones)
Resumen · Ítems · Historial · Fotos · Recepción · Presupuesto · Mensajes · Entrega.
- Cabecera: nº, estado, chip de recepción, vehículo, cliente con `tel:` y WhatsApp, asignado, prometida, recibida/entregada. Banner si DELIVERED/CANCELLED.
- Acción de estado: botón primario (siguiente sugerido) + menú "Más" (CANCELLED al final) con hoja inferior para notas interna/pública (máx 1000).
  - Siguiente sugerido: RECEIVED→DIAGNOSING, DIAGNOSING→IN_REPAIR, AWAITING_APPROVAL→IN_REPAIR, IN_REPAIR→READY_FOR_PICKUP, WAITING_PARTS→IN_REPAIR, READY→DELIVERED.
  - Errores: 412 "Recargar"; 422 `INVALID_TRANSITION` lista permitidas y recarga; 422 `APPROVAL_REQUIRED` → aviso, y "Registrar aprobación presencial" (override) solo si el rol tiene `work_orders.approval_override` (decisión §14: ¿lo tiene el mecánico?).
- Etiquetas: Recibida, En diagnóstico, Esperando aprobación, En reparación, Esperando repuestos, Lista para retirar, Entregada, Cancelada.

### 7.3 Crear orden
Matrícula (normalizada al escribir) → `GET /vehicles?plate=` → encontrado (dueño con llamar/WhatsApp, último km, aviso de orden abierta con enlace) o alta rápida (marca/modelo/año opcionales; cliente existente por `CustomerPicker` o nuevo: nombre ≤ 200 + teléfono E.164 válido). Servicio: queja (≤ 4000) con 8 chips (Service general, Ruido, Frenos, Luces, Aceite y filtros, Batería, Neumáticos, A/A), km, fecha prometida con "Hoy"/"Mañana" 18:00 (zona del taller). El mecánico **se autoasigna** (B4).
Secuencia y recuperación idéntica al web (`use-submit-new-order.ts`): `POST /customers` → `POST /vehicles` → `POST /work-orders` (clave idempotente) → asignación; entidades creadas se recuerdan en reintentos; `409 VEHICLE_PLATE_DUPLICATE` se muestra en el campo. Éxito: ir directo a recepción.

### 7.4 Recepción
Formulario: km (prefill último + aviso si baja → `MILEAGE_DECREASED`), combustible 0–8 (medidor de 8 celdas + slider), checklist de 15 ítems fijos con estado OK/ATTENTION/MISSING/NA y nota ≤ 200 ("marcar lo pendiente como Bien"), daños (diagrama de 7 zonas: FRONT, REAR, LEFT, RIGHT, ROOF, INTERIOR, WHEELS; tipo SCRATCH/DENT/BROKEN/MISSING/OTHER; máx 50), pertenencias ≤ 1000, fotos fijas etapa RECEPTION.
- Guardado explícito con `If-Match` (0 la primera vez) + **borrador local persistente** (autosave a drift, no al servidor), guard de cambios sin guardar.
- Estados: sin recepción / borrador / firmada (solo lectura con firma, firmante, fecha, hash corto) / solo lectura (orden cerrada o sin permiso).
- Errores: 412, 409 `RECEPTION_ALREADY_SIGNED`, 409 `WORK_ORDER_CLOSED`.

### 7.5 Firma (recepción y entrega)
- Lienzo a pantalla completa, horizontal opcional; trazos normalizados 0..1; mínimo ≥ 6 puntos y largo ≥ 15 % del ancho; deshacer/limpiar.
- Nombre del firmante (2–120, prefill nombre del cliente), declaración y casilla obligatoria.
- Exportar PNG opaco ≤ 800×300 px y ≤ 300 KB (reducir 25 % por intento hasta cumplir). Servidor exige 32–2048 px por lado y rechaza imagen en blanco.
- 3 pasos: `signature-upload-url` → PUT con headers exactos → `reception/sign` (`If-Match`). Clasificar errores (412, 409, `SIGNATURE_*`) conservando el trazo.

### 7.6 Fotos
Barra de captura: cámara (múltiples), galería, selector de etapa (RECEPTION, DIAGNOSIS, REPAIR, FINAL), interruptor "Visible para el cliente" (apagado por defecto); recuerdan etapa/visibilidad por orden. Galería agrupada por etapa con miniaturas firmadas (URL 10 min, renovar), insignias, selección múltiple con "Compartir"/"Dejar interna" (bulk 1–100), visor con caption (≤ 500), visibilidad, borrado según regla, "subido por". Indicador global "Subiendo N fotos…".

### 7.7 Presupuesto (condicionado a §14)
Versiones (PRE-000123, v1, v2…), estado efectivo (SENT vencido = EXPIRED), un solo DRAFT por orden. Crear: vacío / desde ítems de la orden / copia de versión. Editor adaptado a móvil: lista de líneas + hoja de edición por línea (tipo, descripción 1–500, cantidad > 0 con 2 decimales, precio sin IVA, descuento 0–100 %, IVA 22/10/0, opcional) con totales en vivo usando el mismo algoritmo bigint half-up. Moneda UYU/USD, `validUntil` futuro (23:59:59 zona Montevideo), notas ≤ 2000. Guardar (`PUT`, `If-Match rowVersion`), enviar (congela, `contentHash`, puede mover la orden a AWAITING_APPROVAL), descartar. Vista de solo lectura con decisión y PDF. "Registrar respuesta del cliente" (aprobar/rechazar, canal IN_PERSON/PHONE/OTHER, nombre 2–120, motivo ≤ 1000); al aprobar copia ítems a la orden.

### 7.8 Enlace de seguimiento y compartir
Estado (ninguno / activo con vencimiento / vencido-revocado inferido por fecha), último acceso, nº de aperturas. Generar / regenerar (confirmar) / revocar (confirmar). **La URL completa se muestra una sola vez** (el servidor guarda hash). Acciones: copiar, compartir por `share_plus`, y "WhatsApp" con el `whatsappUrl` que devuelve la API (plantilla del taller con `{cliente} {taller} {vehiculo} {orden} {enlace}`). PDFs (orden/recepción/presupuesto/entrega): descargar con bearer a archivo temporal y abrir/compartir con share sheet nativo.

### 7.9 Entrega (nuevo — requiere B5)
Checklist de salida y comparación contra recepción, km y combustible de salida, resumen de trabajos hechos, firma de conformidad del cliente, PDF "acta de entrega" compartible, luego `POST status DELIVERED`. Tras entregar: sugerencias de mantenimiento (`GET /work-orders/:id/maintenance-suggestions`, `POST .../maintenance`).

### 7.10 Mensajes (nuevo — requiere B6)
Fase A: hilo interno por orden (mecánico ↔ recepción/admin) con adjuntar foto de la evidencia, no leídos, push. Fase B (V2): mensajes al propietario a través del portal/enlace (requiere decisión legal y de canal). Mientras tanto, "enviar mensaje al cliente" = abrir WhatsApp con texto prellenado (`wa.me`).

### 7.11 Resto
Notificaciones (bandeja, leído, deep link a la orden o a `?pestana=presupuesto`), búsqueda global (grupos clientes/vehículos/órdenes, 10 por grupo), dashboard (contadores por estado, vencen hoy/vencidas, mis órdenes), clientes/vehículos (detalle, editar, km), agenda y mantenimiento (V2), cuenta (perfil, cambiar contraseña ≥ 12 caracteres).

---

## 8. Permisos en la app

- `GET /auth/me` → `permissions[]`; widget `Can(permission)` y `ref.can()`.
- Si el producto cambia la matriz del `TECHNICIAN` (§14), la app **no** hardcodea roles: solo consulta permisos.
- 404 en orden fuera de alcance = "no encontrada" (no 403); manejar en navegación y en deep links de notificaciones.
- Reglas por recurso que decide la API y la app solo refleja: técnico solo ve asignadas; borrar evidencia solo propia < 24 h.

---

## 9. Notificaciones

1. Hoy solo existe bandeja in-app por polling. App: polling de `GET /notifications?unread=true&limit=1` cada 60 s en foreground (badge).
2. Push (B3): tabla `device`, `POST/DELETE /devices`, canal `PUSH`, consumidor FCM en el worker. Eventos a notificar al mecánico: `work_order.assigned`, `work_order.status_changed` (si lo cambió otro), `estimate.approved/rejected`, mensajes nuevos, `maintenance.due`.
3. **Latencia**: el worker corre cada minuto (Cloud Scheduler → Job). Aviso con 1–2 min de retraso. Aceptable para V1; si molesta, B3 incluye evaluar disparo inmediato.
4. Payload de push **sin datos sensibles** (ids y plantilla; nunca importes, igual que las notificaciones in-app).
5. App: permisos de notificación (Android 13+/iOS), canales Android, deep link `gestiontm://orders/{id}?tab=...`, registro/rotación de token en login/logout, limpiar token al cerrar sesión.

---

## 10. Seguridad y privacidad

- Refresh token en Keychain/Keystore; access token solo en memoria; sin tokens en logs.
- Capturas de pantalla bloqueadas en pantallas con datos sensibles (opcional, Android `FLAG_SECURE`).
- Bloqueo biométrico opcional; cierre de sesión por inactividad según política del taller.
- Certificate pinning: evaluar (costo operativo de rotación); mínimo TLS ≥ 1.2.
- Datos locales: drift cifrado (SQLCipher) si se cachean datos personales; limpieza al logout/cambio de taller (identidad taller+usuario).
- Ley 18.331 (Uruguay): minimizar datos en el dispositivo; fotos de clientes/vehículos eliminadas del almacenamiento local tras confirmar subida.
- Privacidad en tiendas: declarar cámara, notificaciones, almacenamiento; textos de permisos en español.
- `POST /public/client-errors` o Sentry: nunca datos del cliente final.

---

## 11. Calidad y pruebas

| Capa | Herramienta | Cobertura mínima |
|---|---|---|
| Dominio puro | `flutter_test` | 95 % + fixtures cruzados con TS (estados, presupuesto, validadores) |
| Repos / red | `mocktail` + `http_mock_adapter` | contratos de error (412/422/409/428), refresh single-flight, idempotency |
| Outbox / cola de fotos | tests con drift in-memory + reloj falso | reintentos, backoff, reanudación, conflictos |
| Widgets | `flutter_test` + goldens | formularios (recepción, presupuesto, firma), estados vacío/error |
| Integración | `integration_test` contra API local (`pnpm local:up`, Postgres + GCS emulado) | login → crear orden → recepción → foto → firma → estado |
| E2E dispositivo | `patrol` en emulador/real | cámara, permisos, push, deep link |
| Accesibilidad | semantics, tamaño de fuente 200 %, contraste AA | pantallas principales |
| Rendimiento | DevTools; lista de 500 órdenes; subida de 20 fotos | sin jank, memoria estable |

CI (GitHub Actions): `flutter analyze`, `dart format --set-exit-if-changed`, tests + cobertura, check de cliente generado vs `openapi.json`, build APK/AAB y IPA (firma en etapas posteriores), SAST (CodeQL no cubre Dart; usar `dart pub audit`/dependabot).

---

## 12. Entornos, CI/CD y distribución

- Flavors `dev` (API local/emulador `10.0.2.2`), `staging`, `prod`; íconos y nombre distintos.
- Config por `--dart-define`/`flutter_flavorizr`; sin secretos en el repo.
- Firebase proyecto por entorno (reutilizar `as-dev/as-staging/as-prod` o proyecto móvil propio) para FCM; `google-services.json` / `GoogleService-Info.plist` por flavor.
- Distribución interna: Firebase App Distribution (Android) y TestFlight (iOS). `fastlane` para firmar y subir.
- Versionado `x.y.z+build`; changelog; **versión mínima soportada** vía B9 (`/app-config` o cabecera) para forzar actualización.
- Cuentas necesarias (acción del negocio): Apple Developer, Google Play Console, nombre y marca (PIL-07 pendiente en el backlog del monorepo).
- Dependencia operativa: el Terraform del backend **nunca se aplicó** y los dominios son placeholders (`Plan/11`, `Plan/12`). La app necesita un staging real desplegado para QA móvil (INF-12/INF-13, CI-08).

---

## 13. Roadmap por fases

Supuestos: 2 devs Flutter + 1 dev backend (en paralelo). Semanas de calendario. Cada fase termina con build instalable y criterios de aceptación.

### Fase 0 — Fundaciones y spikes (2 semanas)
- Crear proyecto Flutter, flavors, lint, CI, estructura de carpetas, tema/tokens, i18n `es_UY`, router.
- **Spike A:** generar cliente Dart del OpenAPI actual y medir qué retoques exige (decisión generado vs a mano).
- **Spike B:** subida de foto real a GCS firmado desde iOS y Android en segundo plano; HEIC→JPEG; verificar headers exactos.
- **Spike C:** auth móvil contra staging (con B1 o cookie jar).
- Exportar fixtures desde `contracts` y primer test cruzado (máquina de estados + `calculateEstimate`).
- Confirmar decisiones §14 con el producto.
- **Aceptación:** app vacía compila en ambos SO y pasa CI; spikes documentados.
- **Backend en paralelo:** B1, B2, B8 (spec), B9 mínimo.

### Fase 1 — Sesión, lista y detalle de solo lectura (2 semanas)
- Login, selección/cambio de taller, restauración, `SessionManager`, `ProblemDetails`, mapa de errores, `Can`.
- Lista de mis órdenes (filtros, búsqueda, cursor), detalle (cabecera, resumen, ítems, historial), llamadas y WhatsApp.
- Caché N1 de lista y detalle.
- **Aceptación:** un mecánico inicia sesión, ve solo sus órdenes y el detalle completo; 404 de orden ajena manejado; sesión sobrevive a reinicio.

### Fase 2 — Edición y cambio de estado (1,5 semanas)
- Cambio de estado con hoja de notas y manejo 412/422, override condicionado.
- Editar resumen (`If-Match`, banner "Recargar" conservando ediciones), editar ítems (reemplazo total, descarta en 412).
- **Aceptación:** transiciones válidas/ inválidas según tabla; conflictos de versión simulados resueltos; todas las reglas de campos (máximos) validadas.

### Fase 3 — Fotos y cola de subida (2 semanas)
- Cámara/galería, compresión, HEIC→JPEG, cola persistente, subida en segundo plano, galería, visor, caption, visibilidad (optimista con rollback), bulk, borrado con regla.
- **Aceptación:** 20 fotos en modo avión se suben solas al recuperar red; app cerrada durante la subida termina el trabajo; ninguna foto HEIC llega sin miniatura; indicador global.

### Fase 4 — Recepción y firma (2 semanas) — **requiere B4 (permiso `reception.write`)**
- Formulario completo, checklist, daños, combustible, km, borrador local, guardado versionado, firma, flujo de 3 pasos, vista firmada, PDF de recepción.
- **Aceptación:** acta firmada idéntica en web (hash/PDF); firma ≤ 300 KB siempre; firma sin guardado previo bloqueada; inmutabilidad respetada.

### Fase 5 — Crear orden y clientes/vehículos (2 semanas) — **requiere B4**
- Flujo de creación con búsqueda de matrícula, alta rápida, pickers, autoasignación, recuperación parcial, validadores de patente/teléfono, edición de cliente/vehículo, registrar km.
- **Aceptación:** crear orden de punta a punta sin duplicar cliente/vehículo ante reintentos; `409 VEHICLE_PLATE_DUPLICATE` en campo; idempotencia verificada con corte de red.

### Fase 6 — Enlace, PDFs, compartir, búsqueda, notificaciones in-app (2 semanas)
- Portal link (generar/regenerar/revocar/ver estado), copiar/compartir/WhatsApp, PDFs con share sheet, búsqueda global, bandeja de notificaciones con polling y deep links, dashboard.
- **Aceptación:** enlace completo visible una vez; texto de WhatsApp = plantilla del taller; PDFs abren y comparten en iOS/Android.
- **Hito MVP interno (~semana 12):** F0–F6 completas ⇒ el mecánico trabaja una orden de principio a fin salvo presupuesto y entrega.

### Fase 7 — Presupuesto (2 semanas) — **requiere decisión §14 y B4**
- Versiones, editor móvil, totales en vivo, enviar, descartar, decisión presencial/telefónica, PDF.
- **Aceptación:** totales idénticos al servidor en la batería de fixtures (incluye redondeo half-up); respeta visibilidad de precios acordada; `ESTIMATE_DRAFT_EXISTS` abre el borrador existente.

### Fase 8 — Entrega y mensajes (2,5 semanas) — **requiere B5, B6**
- Acta de entrega con firma y PDF; mantenimiento sugerido post-entrega; hilo interno de mensajes con no leídos.
- **Aceptación:** orden pasa a DELIVERED con acta firmada y PDF compartible; mensajes llegan a otro usuario con push.

### Fase 9 — Push y offline robusto (2–3 semanas) — **requiere B3, B7**
- FCM, canales, deep links, registro de dispositivo; outbox N3 con conflictos; ETag/`updatedSince` si B7 los entregó.
- **Aceptación:** push llega a un dispositivo real en < 2–3 min tras asignar; mutaciones hechas offline se aplican al volver la red sin duplicados; conflictos 412 resolubles.

### Fase 10 — Endurecimiento y lanzamiento piloto (2 semanas)
- Accesibilidad, rendimiento, Sentry/Crashlytics, textos de permisos, privacidad, biometría, tiendas (fichas, capturas, política), TestFlight/Play interno → producción cerrada, guion de capacitación para mecánicos (reusar `docs/piloto/*`), métricas del piloto.
- **Aceptación:** checklist de tienda aprobado, 0 crashes críticos en el piloto, SUS/usabilidad con mecánicos reales.

### V2 (después del piloto)
Agenda, mantenimiento completo, OCR de VIN/matrícula, notas de voz, mensajes al propietario, tema oscuro, tablet/landscape.

---

## 14. Decisiones pendientes (bloquean fases)

1. **Permisos del mecánico** (bloquea F4, F5, F7):
   - ¿Puede crear órdenes? (se pide: sí, con autoasignación).
   - ¿Escribe y firma recepción? (se pide: sí).
   - ¿Ve y arma presupuestos con precios? Hoy es 403 por decisión de producto. Opciones: (a) subir permisos de `TECHNICIAN` globalmente; (b) **ajuste por taller** (`workshop.technicianPermissions` o flags: `technicianCanQuote`, `technicianCanCreateOrders`); (c) nuevo rol (p. ej. `MECHANIC_LEAD`). **Recomendación: (b) con valores por defecto conservadores y la matriz leída desde `/auth/me`.**
   - ¿Puede usar el override de aprobación? ¿Cancelar o entregar (hoy puede, sin restricción por transición)?
   - ¿Puede tomar órdenes libres sin asignar? (propuesta: ver "sin asignar" del taller con permiso `work_orders.claim`).
2. **"Enviar mensajes"**: ¿interno taller (chat por orden), con el propietario por WhatsApp (solo `wa.me`), con el propietario dentro del portal, o WhatsApp Business API (brecha 3.2 #4)? **Recomendación: V1 = interno + `wa.me`; V2 = canal en portal.**
3. **Entrega**: ¿acta firmada + PDF obligatoria o solo cambio de estado? ¿Cobro/caja en la entrega? (hoy `work_order_item` no tiene precio; cobros están en el roadmap post-piloto).
4. **Offline**: ¿hasta dónde? (recomendación: N1+N2 en V1, N3 en F9).
5. **Cliente Dart generado vs a mano** (spike F0).
6. **Nombre/marca, cuentas de tienda, dominio de API para móvil** (PIL-07, B2).
7. **Zona horaria**: `promisedAt` y `validUntil` asumen Montevideo; agenda/mantenimiento usan la zona del taller. Unificar en la app con la zona del taller (`GET /workshop`).
8. ¿Un taller con varios mecánicos compartiendo dispositivo? (afecta biometría, cambio rápido de usuario y limpieza de caché por identidad).

---

## 15. Riesgos y mitigaciones

| Riesgo | Impacto | Mitigación |
|---|---|---|
| Backend sin staging desplegado (Terraform nunca aplicado) | No hay dónde probar la app | Priorizar INF-12/INF-13 y CI-08; mientras tanto desarrollar contra `pnpm local:up` |
| Refresh por cookie bloquea el login móvil | Bloqueante | B1 en Fase 0; fallback cookie jar |
| Divergencia de lógica TS↔Dart (presupuesto, estados) | Totales o transiciones incorrectos | Fixtures cruzados en CI; servidor siempre autoridad; `allowedTransitions[]` de la API |
| HEIC sin miniatura ni compartible | Fotos "rotas" para el cliente | Conversión a JPEG en cliente (obligatoria) y, opcional, decoder en el worker |
| Firma > 300 KB o URL firmada vencida (10 min, sin reanudable) | Fallos en red débil | Re-escalado iterativo; pedir nueva URL en 403; confirmar idempotente |
| Push con 1–2 min de latencia | Percepción de lentitud | Aceptar en V1; evaluar disparo inmediato (B3) |
| Cambio de permisos del técnico rompe un invariante de seguridad (precios visibles, recepción inmutable) | Fuga de datos / auditoría | Hacerlo en backend con tests de policy; `ESTIMATE_FORBIDDEN` solo por flag; RLS intacto |
| Conflictos offline (varios dispositivos editan la misma orden) | Pérdida de datos | `If-Match` obligatorio, estado `CONFLICT` visible, nunca sobrescribir en silencio |
| Dashboard con 6–7 llamadas por pantalla | Datos móviles y batería | Endpoint resumen (B7) |
| Dependencia de políticas de tienda (cámara, notificaciones, privacidad) | Retraso en publicación | Iniciar cuentas y fichas en F8; usar distribución interna en el piloto |
| `Plan/11` QA-10b cierra `*.run.app` | App deja de conectar | Usar dominio Hosting o dominio propio de API (B2) |
| README del web desactualizados (presupuesto/portal) | Información equivocada | Tomar como fuente el código y `openapi.json`, no los README |

---

## 16. Definición de "terminado" por funcionalidad

Una funcionalidad se considera completa cuando: (1) pasa pruebas unitarias y de widget; (2) pasa su escenario de integración contra la API local; (3) respeta permisos reales del rol (probado con TECHNICIAN y con un rol de front desk); (4) maneja red caída, 401, 412, 422, 409 y 429; (5) los textos están en el diccionario `es` y los formatos son es_UY; (6) cumple accesibilidad básica (targets 44 px, contraste AA, tamaño de fuente escalable); (7) está registrada en la matriz de paridad con el web.

---

## 17. Próximos pasos inmediatos

1. Revisar y cerrar las decisiones de §14 (en especial permisos del mecánico y "mensajes").
2. Abrir las tareas B1, B2, B8, B9 en el monorepo `GestionTM` (doc 01) para que estén listas al final de F0.
3. Crear el esqueleto Flutter (Fase 0) y ejecutar los tres spikes.
4. Asegurar un entorno `staging` desplegado (o `local:up` documentado) para el equipo móvil.

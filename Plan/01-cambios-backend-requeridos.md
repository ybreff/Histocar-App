# Cambios requeridos en el backend (monorepo `GestionTM`)

Documento hermano de [`00-plan-app-movil-mecanicos.md`](./00-plan-app-movil-mecanicos.md). Cada ítem indica: motivo, evidencia en código, alcance propuesto, pruebas y fase móvil que desbloquea. Rutas relativas a `GestionTM/`. `API` = `apps/api/src`, `CT` = `packages/contracts/src`, `W` = `apps/worker/src`.

Prioridad: **P0** bloquea el desarrollo móvil · **P1** bloquea una funcionalidad pedida · **P2** mejora importante · **P3** deseable.

| ID | Cambio | Prioridad | Desbloquea |
|---|---|---|---|
| B1 | Sesión móvil: refresh token por body/header | P0 | F1 |
| B2 | Dominio/base URL de API accesible para app nativa | P0 | F0–F1 |
| B3 | Push: dispositivos, canal PUSH, consumidor FCM | P1 | F9 |
| B4 | Permisos del mecánico (crear orden, recepción, presupuesto, enlace) + autoasignación + listar técnicos | P1 | F4, F5, F7 |
| B5 | Entrega: acta, firma, PDF, endpoint | P1 | F8 |
| B6 | Mensajes por orden (interno) | P1 | F8 |
| B7 | Ayudas de sincronización e idempotencia | P2 | F9 |
| B8 | Correcciones del OpenAPI para Dart | P0 | F0 |
| B9 | Versión mínima de app / `app-config` | P2 | F10 |
| B10 | HEIC y límites de archivos | P3 | F3 |
| B11 | Rate limiting y zona horaria unificada | P2 | F10 |

---

## B1 — Sesión móvil (refresh token fuera de cookie) · P0

**Motivo.** `POST /auth/refresh|logout|switch-workshop` leen solo la cookie `__session` (`HttpOnly`, `SameSite=Strict`, `Path=/api/v1/auth`); `SessionResponseDto` no devuelve el refresh token (`API/modules/identity/auth.controller.ts:83-212`, `session-cookie.ts:3-25`). Un cliente nativo no puede gestionarlo de forma confiable.

**Propuesta.**
- Cabecera `X-Client: mobile` (o endpoints `/auth/mobile/*`). Con ella:
  - `login`, `select-workshop`, `refresh`, `accept-invitation` devuelven `refreshToken` en el body y **no** setean cookie.
  - `refresh`, `logout`, `switch-workshop` aceptan `refreshToken` en el body.
- Mantener intacto: rotación, detección de reuso por familia, gracia de 10 s, 14 días de inactividad / 30 absolutos, revalidación de usuario/membresía/taller.
- Guardar `client` y (opcional) `device_id` en `refresh_token` para auditoría y revocación por dispositivo.
- No modificar el flujo web.

**Pruebas.** Integración: login móvil, refresh rotativo, reuso → familia revocada, logout, `REFRESH_RACE`; verificar que el flujo web sigue igual.

---

## B2 — Dominio de API para app nativa · P0

**Motivo.** La API se sirve detrás de un rewrite de Firebase Hosting (`/api/**` → Cloud Run); `Plan/11` QA-10b prevé cerrar `*.run.app`; los dominios son placeholders (`firebase.json`, `Plan/02`). `TRUST_PROXY=2` está calibrado para Cloud Run + Firebase (`API/config/env.ts:35-44`).

**Propuesta.** Decidir y documentar la URL pública de la API para móvil: reutilizar `https://app.<dominio>/api/v1` (Hosting) o crear un dominio propio (p. ej. `api.<dominio>`) con balanceador/Cloud Run domain mapping. Verificar `TRUST_PROXY` y rate limiting por IP real. Sin CORS necesario para nativo.

---

## B3 — Notificaciones push · P1

**Motivo.** No hay tabla de dispositivos ni canal `PUSH` (`packages/db/prisma/schema.prisma:731` solo `IN_APP|EMAIL`), ni FCM en el repo. El worker corre cada minuto (ADR-008).

**Propuesta.**
- Prisma: tabla `device` (`id`, `workshop_id`, `user_id`, `membership_id`, `platform` IOS|ANDROID, `fcm_token` único, `app_version`, `last_seen_at`, `revoked_at`) con RLS por `workshop_id`.
- Endpoints (todos los roles): `POST /devices` (upsert por token, idempotente), `DELETE /devices/:id`.
- Enum `NotificationChannel` += `PUSH`.
- Worker: consumidor `push.*` en `W/consumers/registry.ts` con `firebase-admin`; reutiliza las mismas reglas de destinatarios que `inapp.assignee` y `inapp.staff-estimate-decision`; payload **sin importes ni tokens**; clave de idempotencia `<eventId>:PUSH:<deviceId>`; limpiar tokens inválidos (`UNREGISTERED`).
- Evaluar bajar la latencia (1–2 min) disparando el despacho inmediato para eventos de alta prioridad.
- Terraform/secretos: credencial FCM en Secret Manager.
- Documentar en `docs/events/*`.

**Pruebas.** Unit del consumidor con FCM falso; integración con dispositivo simulado; idempotencia ante reintento del dispatcher.

---

## B4 — Permisos del mecánico · P1

**Motivo.** La matriz `PERMISSIONS` (`CT/enums/roles.ts:24-79`) y las policies actuales impiden al `TECHNICIAN`: `work_orders.create`, `reception.write` (PUT, signature-upload-url, sign), `estimates.*` (403 `ESTIMATE_FORBIDDEN`, `estimates.controller.ts:65`), `portal_link.manage`, `customers.write`, `vehicles.write`, `appointments.write`. El técnico solo ve órdenes con `assignedMembershipId = su membresía` (`work-order.policy.ts:12-15`). `GET /workshop/members` es solo MANAGERS, por lo que una recepcionista **tampoco puede listar técnicos para asignar** (gap ya existente).

**Propuesta (según decisión §14 del plan; recomendación: configuración por taller).**
1. Nuevos flags en `Workshop` (o tabla `workshop_role_policy`): `technician_can_create_orders`, `technician_can_write_reception`, `technician_can_quote` (ver/armar presupuestos con precios), `technician_can_share_link`, `technician_can_override_approval`, `technician_can_claim_orders`. Valores por defecto = comportamiento actual.
2. `GET /auth/me` devuelve `permissions[]` ya calculado con esos flags (la app solo consulta).
3. **Crear orden como técnico:** autoasignarse (`assignedMembershipId = mid`) dentro de la misma transacción (no depender de un segundo PUT) y emitir `work_order.created`/`assigned` coherentes.
4. **Reclamar orden libre:** `POST /work-orders/:id/claim` (idempotente, falla con 409 si ya tiene asignado) + filtro `?assigned=none` para técnicos con permiso.
5. **Alcance de lectura:** técnico ve asignadas **y** creadas por él (aunque luego se reasignen, opcional).
6. **Recepción:** permitir PUT/sign a técnico solo sobre sus órdenes asignadas.
7. **Presupuesto:** si `technician_can_quote` es falso, mantener 403 `ESTIMATE_FORBIDDEN`. Si es verdadero, definir si ve importes de recepción/PDF. Auditar que `work_order` PDF para técnico sigue sin precios.
8. **Listar técnicos asignables:** `GET /workshop/assignable-members` (id, nombre, rol) para FRONT_DESK y para técnicos con permiso de asignar.
9. Restricción por transición opcional: hoy el técnico puede `CANCELLED`/`DELIVERED` sin límite; evaluar `technician_can_cancel` / `technician_can_deliver`.

**Pruebas.** Matriz completa de policies (tabla permiso × rol × flag), RLS intacta, un técnico no accede a órdenes de otro técnico ni de otro taller (404), auditoría registra actor.

---

## B5 — Entrega (acta, firma, PDF) · P1

**Motivo.** No existe: entregar es solo `POST /work-orders/:id/status` con `DELIVERED`; el PDF admite `order|reception` (`CT/documents/documents.ts:3`); la única firma es la de recepción (`API/modules/reception/*`, ADR-018).

**Propuesta.**
- Prisma: `delivery_record` (1:1 con `work_order`): `mileage_out`, `fuel_level_out` (0–8), `checklist_out` (JSON versionado, mismos 15 ítems o subconjunto), `notes`, `signature_key`, `signature_sha256`, `content_hash`, `signed_by_name`, `signed_at`, `version`; inmutable tras firma (trigger como `reception_inspection`); RLS.
- Endpoints espejo de recepción: `GET|PUT /work-orders/:id/delivery` (`If-Match`), `POST .../delivery/signature-upload-url` (`@Idempotent`), `POST .../delivery/sign`.
- Regla: firmar entrega exige orden en `READY_FOR_PICKUP`; al firmar se puede pasar a `DELIVERED` en la misma transacción (opcional) o mantener el `POST status`.
- `GET /work-orders/:id/pdf?type=delivery` (+ ampliar `documents`), sin precios.
- Eventos: `work_order.delivery_saved`, `work_order.delivery_signed` (documentar en `docs/events`).
- Reusar `signature.ts` (PNG ≤ 300 KB, 32–2048 px, re-codificación sharp, rechazo de imagen en blanco).
- Reglas de permiso: `delivery.write` / `delivery.read`.

**Pruebas.** Inmutabilidad, hash determinista, idempotencia, errores `SIGNATURE_*`, orden cerrada → 409 `WORK_ORDER_CLOSED`.

---

## B6 — Mensajes por orden · P1

**Motivo.** No hay mensajes, comentarios ni chat; solo campos de nota (`diagnosis`, `publicNote`, `note`/`publicNote` en historial).

**Propuesta (fase A: interno).**
- Prisma: `work_order_message` (`id`, `workshop_id`, `work_order_id`, `author_membership_id`, `body` ≤ 2000, `evidence_id?` opcional, `created_at`), `work_order_message_read` (`membership_id`, `last_read_message_id`); RLS.
- Endpoints: `GET /work-orders/:id/messages` (cursor), `POST /work-orders/:id/messages` (`@Idempotent`), `POST .../messages/read`.
- Alcance: mismos permisos de lectura de la orden (técnico solo asignadas). Los mensajes **no** son visibles en el portal.
- Evento `work_order.message_created` → push/in-app a los demás participantes (asignado, front desk).
- Retención y borrado: alinear con `evidence_retention_months`; sin edición ni borrado en V1 (auditable).

**Fase B (V2, opcional).** Canal con el propietario a través del portal (`/public/portal/messages`), con límites de tasa, moderación y revisión legal (Ley 18.331). Alternativa de menor costo: WhatsApp Business API (brecha 3.2 #4 de `Plan/12`).

---

## B7 — Ayudas de sincronización e idempotencia · P2

**Motivo.** Sin `ETag`, `updatedSince` ni lote; idempotencia solo parcial; `If-Match` opcional en `POST status` y `PUT items` (`work-orders.controller.ts:115,148`); el dashboard hace 6–7 llamadas; la lista acepta un solo `status`.

**Propuesta.**
- `Idempotency-Key` (`@Idempotent`) en **todas** las mutaciones del staff: `PUT assignee`, `POST status`, `PATCH work-order`, `PUT items`, `PUT reception`, `POST reception/sign`, `PATCH evidence`, `POST estimates/:id/send`.
- `If-Match` **obligatorio** en `POST status` y `PUT items` (para colas offline); mantener opcional solo para clientes web antiguos si hace falta (con cabecera de cliente).
- `GET /work-orders`: aceptar `status` repetido o CSV (`status=A,B`) y `updatedSince=<ISO>` (incluyendo tombstones de órdenes que salen del alcance); incluir `updatedAt`.
- `GET /work-orders/summary` con contadores por estado (+ vencen hoy / vencidas) para el dashboard, respetando el alcance del rol.
- `ETag`/`If-None-Match` en `GET /work-orders/:id` y `GET /auth/me` (ahorro de datos móviles).
- Notificaciones: `GET /notifications?since=` y un contador barato (`unreadCount`) sin cargar items.

---

## B8 — Correcciones del OpenAPI para generar Dart · P0

Basado en `docs/api/openapi.json` (OpenAPI 3.0.0, 85 paths, 112 operaciones, 124 schemas).

1. `servers: []` vacío → declarar `servers` por entorno (con prefijo `/api/v1` coherente con los paths).
2. Referencias `{"__session": []}` colgadas: el esquema se llama `cookie` → corregir; añadir esquemas `bearer` (staff) y `portalBearer` (portal) separados.
3. Añadir schema **`ProblemDetails`** (RFC 9457: `type`, `title`, `status`, `detail`, `code`, `requestId`, `errors[{path,message}]`) y `content: application/problem+json` en respuestas 4xx/5xx; enumerar `code` como enum documentado.
4. **Dinero**: declarar `string` con `format: decimal` (o enteros en unidad menor) en `unitPrice`, `lineTotal`, `total`, `taxRate`, etc., para evitar `double`.
5. Enums nombrados y reutilizables (`WorkOrderStatus`, `EvidenceStage`, `Role`…) en lugar de inline anónimos; quitar el valor `None` mezclado en `role` de `SessionResponseDto`; política de enums abiertos (`x-enum-open`) o manejo de valor desconocido.
6. Eliminar `pattern` gigantes en `uuid` y `date-time`; usar `format: uuid` y `format: date-time`; añadir `format: uuid` en parámetros de path.
7. `operationId` limpios y estables (`authLogin`, no `AuthController_login`).
8. Modelar `requiresMfa` en la respuesta de login, y los headers de respuesta relevantes (`Idempotent-Replayed`, `Set-Cookie` para web).
9. `headers` de upload-url tipado como `additionalProperties: {type: string}`; 429 y 412/428 documentados; respuestas binarias `application/pdf`/`text/csv` con `format: binary`.
10. CI: `pnpm api:openapi` + validador (`redocly lint` o `openapi-generator validate`) + test que falla si el spec cambia sin regenerar el cliente Dart (en el repo de la app).

---

## B9 — Versión mínima de app / configuración remota · P2

- Cabecera `X-App-Version`, `X-Client`, `X-Platform` aceptadas y registradas (con telemetría).
- `GET /app-config` (público o autenticado): `minSupportedVersion`, `latestVersion`, `maintenanceMode`, enlaces de tienda, feature flags (`messagesEnabled`, `deliveryEnabled`, `technicianCanQuote`…).
- Respuesta `426 Upgrade Required` con `code: APP_UPGRADE_REQUIRED` cuando la versión es menor que el mínimo.

---

## B10 — Archivos: HEIC y límites · P3

- Cliente convierte a JPEG antes de subir (decisión del plan). Opcional en backend: añadir decodificador HEIC (libheif) al worker para generar `thumb`/`display` y permitir compartir.
- `confirm` no verifica si la orden está cerrada (`evidence.controller.ts`): decidir política.
- La subida firmada no es reanudable (URL de 10 min): evaluar sesión resumible de GCS para fotos grandes en red débil.
- PDFs sin URL firmada compartible: evaluar enlace corto con expiración para compartir por WhatsApp (hoy se descarga con bearer).

---

## B11 — Rate limiting y zona horaria · P2

- No hay throttle global para el staff autenticado (solo auth, portal y client-errors) y los contadores de auth son en memoria por instancia (`auth-limiter.ts`): mover a Redis/DB o limitar en el borde antes de abrir la API a un cliente móvil masivo.
- Unificar la zona horaria: `promisedAt` y `validUntil` asumen `America/Montevideo` en el web (`lib/dates.ts`), mientras agenda y mantenimiento usan `Workshop.timezone`. El contrato debe usar siempre `Workshop.timezone`.
- Endpoint de órdenes por cliente (`GET /work-orders?customerId=`): hoy el cliente lo deriva de vehículos.

---

## Orden de entrega sugerido (alineado con el plan móvil)

1. **Antes de F0 termine:** B1, B2, B8, B9 (mínimo).
2. **Antes de F4:** B4.
3. **Antes de F8:** B5, B6.
4. **Antes de F9:** B3, B7.
5. **Antes del piloto (F10):** B10, B11 y revisión del Terraform aplicado (`INF-12/INF-13`).

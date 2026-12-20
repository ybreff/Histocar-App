# Configuración por entorno

La app no tiene valores de entorno fijos en el código: se inyectan al compilar con `--dart-define`
(una variable) o `--dart-define-from-file` (varias). No hay secretos en el repo.

```bash
cd apps/mobile
flutter run -t lib/main_dev.dart --dart-define-from-file=env/dev.json
flutter run --dart-define=API_BASE_URL=http://localhost:3000/api/v1          # iOS Simulator
flutter build apk -t lib/main_prod.dart --dart-define-from-file=env/prod.json
```

## Variables

Todas son opcionales; si faltan se usa el valor por defecto. Un valor inválido hace que la app muestre
"Configuración inválida" al abrir (no falla más tarde en una llamada de red).

| Variable | Por defecto | Qué controla |
|---|---|---|
| `API_BASE_URL` | según flavor (ver abajo) | URL base de la API, con prefijo `/api/v1` |
| `API_CONNECT_TIMEOUT_SECONDS` | `15` | Timeout de conexión a la API |
| `API_RECEIVE_TIMEOUT_SECONDS` | `30` | Timeout de respuesta de la API |
| `API_SEND_TIMEOUT_SECONDS` | `30` | Timeout de envío a la API |
| `UPLOAD_CONNECT_TIMEOUT_SECONDS` | `20` | Conexión al almacenamiento al subir fotos |
| `UPLOAD_SEND_TIMEOUT_SECONDS` | `180` | Envío de un archivo al almacenamiento |
| `UPLOAD_RECEIVE_TIMEOUT_SECONDS` | `30` | Respuesta del almacenamiento |
| `NOTIFICATIONS_POLL_SECONDS` | `60` | Cada cuánto se consulta la insignia de avisos |
| `IMAGE_MAX_SIDE_PX` | `2560` | Lado máximo (px) de las fotos al capturarlas (256–8192) |
| `IMAGE_JPEG_QUALITY` | `80` | Calidad JPEG de las fotos (1–100) |

Los timeouts son enteros de 1 a 3600 segundos.

URL por defecto por flavor (solo `dev` sirve tal cual; `staging` y `prod` son marcadores `*.invalid`):

| Flavor | URL |
|---|---|
| `dev` | `http://10.0.2.2:3000/api/v1` (host visto desde el emulador Android) |
| `staging` | `https://app.staging.example.invalid/api/v1` |
| `prod` | `https://app.example.invalid/api/v1` |

Un build **release** con la URL `*.invalid` no arranca y avisa que falta `API_BASE_URL`.

## Archivos de entorno

`apps/mobile/env/` contiene las plantillas versionadas: `dev.json`, `staging.json`, `prod.json` y
`example.json` (todas las variables con sus valores por defecto). Completá `staging.json` y `prod.json`
con las URLs reales (`prod.json` ya apunta a `https://app.histocar.app/api/v1`; los valores por defecto del código siguen siendo marcadores `*.invalid` a propósito). Para valores propios sin versionar, usá `env/*.local.json` (está en `.gitignore`).

## Qué no es configurable (a propósito)

Son reglas del contrato con el backend o del producto, y cambiarlas desde el entorno rompería la
paridad con el servidor: límites de campos y de archivos (`maxItems`, 15 MB por imagen…), IVA y monedas,
país/teléfono (+598), zona horaria `America/Montevideo`, nombre de la cookie de sesión. Se cambian en
código, junto con `GestionTM/packages/contracts`.

## Código

`lib/core/config/app_config.dart`: `AppConfig.forFlavor(flavor)` lee las variables de compilación y
`AppConfig.parse(flavor, env)` las valida (testeable con un `Map`). Los consumidores reciben la
configuración por `appConfigProvider` (`app/di/core_providers.dart`).

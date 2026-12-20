# HistoCar (GestionTM App)

App móvil (Flutter) para mecánicos de taller. Cliente del backend de `../GestionTM` (`/api/v1`).

- Plan: [`Plan/00-plan-app-movil-mecanicos.md`](Plan/00-plan-app-movil-mecanicos.md)
- Cambios requeridos en el backend: [`Plan/01-cambios-backend-requeridos.md`](Plan/01-cambios-backend-requeridos.md)
- Avance: [`Plan/02-avance.md`](Plan/02-avance.md)
- Arquitectura (Clean Architecture por feature): [`docs/ARCHITECTURE.md`](docs/ARCHITECTURE.md)
- Configuración por entorno (URL de la API, timeouts…): [`docs/CONFIGURATION.md`](docs/CONFIGURATION.md)

## Estructura

```
apps/mobile/          App Flutter (lib/app, lib/core, lib/domain, lib/features/<f>/{domain,data,presentation})
apps/mobile/env/      Plantillas de variables de entorno (--dart-define-from-file)
docs/                 Arquitectura y configuración
contract_fixtures/    JSON exportado desde GestionTM/packages/contracts (pruebas cruzadas TS↔Dart)
tools/                Scripts (exportar fixtures)
Plan/                 Plan y seguimiento
```

## Comandos

```bash
cd apps/mobile
flutter pub get
dart run build_runner build --delete-conflicting-outputs   # drift (lib/core/storage/app_database.g.dart)
flutter analyze
flutter test
flutter run -t lib/main_dev.dart --dart-define-from-file=env/dev.json   # flavors: main_dev / main_staging / main_prod
flutter run --dart-define=API_BASE_URL=http://localhost:3000/api/v1       # iOS Simulator
```

### Prueba contra el backend local (opt-in)

```bash
cd ../GestionTM && pnpm local:up --no-jobs        # backend + datos de demo
cd ../GestionTM_App/apps/mobile
LIVE_API_URL=http://localhost:3000/api/v1 flutter test test/live
```

Crea órdenes de prueba en el taller de demo (las deja canceladas) y sube una foto real al emulador de GCS: necesita el backend **y el worker** corriendo. No corre en CI.

### Fixtures de contrato

La lógica de dominio replicada en Dart (`lib/domain`: máquina de estados, dinero, matrícula, teléfono) se
prueba contra los mismos casos que el TypeScript. Tras cambiar `GestionTM/packages/contracts`:

```bash
node --experimental-transform-types tools/export-fixtures.mjs   # requiere Node >= 24
cd apps/mobile && flutter test test/domain
```

Variable opcional: `CONTRACTS_SRC` (por defecto `../GestionTM/packages/contracts/src`).

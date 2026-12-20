# Arquitectura de la app móvil

La app (`apps/mobile`) sigue **Clean Architecture por feature**. Cada feature se divide en tres capas
y la dependencia apunta siempre hacia `domain`:

```
presentation ──▶ domain ◀── data
     │                        │
     └──▶ app/di (providers)  └──▶ core (red, errores, storage)
```

## Estructura de `lib/`

```
lib/
  main*.dart            Entradas por flavor (dev / staging / prod)
  app/                  Composition root: bootstrap, MaterialApp, router, shell
    di/                 Providers que atan cada contrato de domain a su implementación de data
    providers.dart      Barrel de app/di (la UI importa solo este archivo)
  core/                 Transversal, sin conocimiento de features
    config/             AppConfig (variables de entorno)
    error/              ApiException, asApiException
    network/            Dio, interceptor problem+json, mapDioError
    storage/            Base drift (tablas)
    i18n/ ui/ utils/    Formatos, widgets compartidos, utilidades
  domain/               Núcleo compartido entre features (money, phone, plate, estado de orden…)
  features/<feature>/
    domain/
      entities/         Entidades y value objects (Dart puro, sin JSON)
      repositories/     Contratos (interfaces) y puertos
      usecases/         Orquestación con estado/IO abstracto (UploadEngine, SessionManager…)
      logic/            Reglas puras: validación, formularios, clasificación de errores
    data/
      repositories/     Implementaciones de los contratos sobre Dio
      mappers/          JSON ⇄ entidad (`xxxFromJson`)
      datasources/      Drift, plugins de plataforma (cámara, conectividad, archivos)
      interceptors/     (solo auth)
    presentation/
      pages/ widgets/   Pantallas y componentes
      providers/        Controladores Riverpod (Notifier / AsyncNotifier) y su estado
```

Features: `auth`, `orders`, `customers`, `vehicles`, `workshop`, `evidence`, `reception`, `estimates`,
`documents`, `portal_link`, `notifications`, `search`, `dashboard`.

## Reglas de dependencia

Las verifica `test/architecture/layer_rules_test.dart` (corre con `flutter test`):

| Capa | Puede importar | No puede importar |
|---|---|---|
| `domain` (feature y `lib/domain`) | `domain` de cualquier feature, `core/error`, `core/utils`, `core/i18n`, `dart:*`, `flutter/foundation` | `data`, `presentation`, `app`, Dio, drift, Riverpod, widgets, `dart:io`, plugins |
| `data` | `domain`, `core` | `presentation`, `app`, la capa `data` de otra feature |
| `presentation` | `domain`, `core`, `app/providers.dart`, otras `presentation` (composición de pantallas) | `data`, Dio, drift, plugins de plataforma |
| `core` | `core`, paquetes | `features`, `app` |

## Decisiones

- **Entidades sin JSON.** Las entidades de `domain` no saben de serialización. El parseo vive en
  `data/mappers` como funciones `xxxFromJson`. Los mappers son tolerantes a un servidor más nuevo que la
  app (estados/enums desconocidos tienen un valor por defecto).
- **Contratos en `domain`, `Dio*` en `data`.** Cada `XxxRepository` es una `abstract interface class` en
  `domain/repositories`; su implementación `DioXxxRepository` está en `data/repositories`. Los tests usan
  fakes de la interfaz.
- **Casos de uso solo donde hay orquestación.** Operaciones de un solo paso (listar, obtener) se llaman
  directo al repositorio desde el controlador. Los flujos con varias llamadas, reintentos o estado
  (`NewOrderSubmitter`, `UploadEngine`, `ReceptionSigner`, `SessionManager`, `PdfService`,
  `OrderListLoader`) son casos de uso en `domain/usecases`.
- **Errores.** Los repositorios convierten todo error de Dio a `ApiException` con `mapDioError`
  (`core/network`). El resto de las capas usa `asApiException`, que no conoce Dio.
- **Excepciones menores a la pureza de `domain`.** Se permite `flutter/foundation` (`ValueNotifier`
  en `SessionManager`, `@visibleForTesting`) y `dart:ui` (geometría de la firma en
  `signature_model.dart`). Nada de widgets ni de `dart:io`.
- **Composition root.** Solo `app/di` conoce a la vez `domain` y `data`. La UI obtiene dependencias por
  Riverpod (`ref.watch(ordersRepositoryProvider)`), tipadas con la interfaz de `domain`.
- **Base local.** `core/storage/app_database.dart` define las tablas drift; cada feature implementa su
  almacén (`DriftUploadQueueStore`, `DriftReceptionDraftStore`) en su `data/datasources`.

## Cómo agregar una feature o un endpoint

1. Entidad en `domain/entities` y, si hace falta, el método en el contrato de `domain/repositories`.
2. Mapper en `data/mappers` y la implementación en `data/repositories`.
3. Provider del repositorio en `app/di/<feature>_providers.dart`.
4. Controlador en `presentation/providers` y la pantalla en `presentation/pages`.
5. Tests: mapper (`test/data`), controlador/pantalla con un fake del contrato, y
   `flutter test test/architecture` para validar las dependencias.

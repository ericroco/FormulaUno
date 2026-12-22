# Plan de implementación: Formula Uno (backend Rust de 3 capas + app Flutter offline-first + modelos 3D generados con Blender)

Carpeta raíz: `C:\Users\LENOVO\Desktop\Proyectos\FormulaUno`. Verifiqué que todavía no existe. Todas las rutas de este plan son relativas a esa raíz.

> **Documento histórico.** Describe la primera versión. El contrato HTTP, los identificadores, el visor 3D y la clasificación provisional cambiaron después: la referencia actual son los demás documentos de esta carpeta.

---

## 0. Resumen y decisiones clave

El proyecto tiene tres piezas:
- **Backend en Rust.** Un solo crate (biblioteca y binario) con tres capas: `presentation` (axum), `business` (sin axum ni sqlx) y `persistence` (sqlx/PostgreSQL). Corre en Docker Compose.
- **App Flutter para Android.** Registra vueltas simuladas en SQLite y las sincroniza por lotes con el backend.
- **Script de Blender.** Genera por código un auto F1 low-poly y un circuito con una animación de vuelta, exportados a `.glb`.

| Tema | Decisión | Motivo |
|---|---|---|
| Estructura del backend | Un crate `formula_uno_backend` (lib + bin) con `src/presentation`, `src/business` y `src/persistence`, más el test `tests/layer_boundaries.rs` | Respeta la consigna al pie de la letra. El test hace cumplir "business no importa axum ni sqlx" cada vez que se corre `cargo test` |
| Trait asíncrono | Async nativo: `fn ... -> impl Future<Output = ...> + Send`, con genéricos `RaceService<R: RaceRepository>` | No necesita crates extra (Rust 1.100, edición 2024). Plan B: `async-trait` con `Arc<dyn RaceRepository>` |
| Idempotencia | PRIMARY KEY en `laps.id` + `INSERT ... ON CONFLICT (id) DO NOTHING RETURNING` + `SELECT` si no se insertó nada. Business compara el contenido | Es atómico y no tiene condición de carrera |
| Cursor `updated_after` | El cursor es `tracks.last_change_at`, una marca lógica por circuito que el `UPDATE` de cada inserción hace estrictamente creciente (`GREATEST(clock_timestamp(), último + 1 µs)`) bajo el bloqueo de fila. Viaja con microsegundos | No se usa el reloj del celular porque no es confiable. Las confirmaciones quedan ordenadas por circuito y la marca no retrocede aunque retroceda el reloj, así que el cursor es exacto sin margen (O1) |
| Clasificación | Persistence solo devuelve las vueltas del circuito. Business elige la mejor vuelta de cada piloto, ordena, desempata y asigna puntos | Así toda la regla se puede testear sin base de datos |
| Formato de las respuestas | Sobre común `{ "success", "data", "error" }` | Lo piden las reglas globales del usuario |
| Catálogo | Tablas `drivers` y `tracks` sembradas por migración (12 pilotos ficticios, 4 circuitos). La app trae una copia fija | La app funciona sin red desde el primer arranque |
| Visor 3D | `flutter_3d_controller`. Plan B: `model_viewer_plus`. Plan C (degradado: no cumple el requisito 3D, solo evita bloquear la demo): un PNG renderizado por Blender | Tiene un controller para reproducir y pausar la animación, y carga el `.glb` desde assets |
| Estado en Flutter | `ChangeNotifier` + `ListenableBuilder`, con dependencias pasadas por constructor | No agrega dependencias. Con 3 pantallas alcanza |
| Simulación de la vuelta | Al pulsar "Iniciar" se calcula la vuelta (referencia del circuito × ritmo del piloto × variación) y se reproduce siempre en 5 s reales, con un reloj simulado cuya aceleración es `targetLapMs / 5000` | Los tiempos son siempre plausibles sin copiar la regla de 40000 en la app |
| Comentarios | Ninguno en el código. Las explicaciones van en `docs/ARQUITECTURA.md`, `docs/GUIA_DEL_CODIGO.md` y `docs/API.md` | Es la regla del usuario y manda sobre la consigna |

---

## 1. Requisitos y supuestos

### Requisitos funcionales
- **R1.** `POST /laps` es idempotente por UUID:
  - vuelta nueva → 201;
  - mismo id con el mismo contenido → 200 con la vuelta ya guardada;
  - mismo id con otro contenido válido → 409 (si el contenido es inválido, gana el 422 de validación; O9).
- **R2.** `POST /sync/batch` devuelve un resultado por cada elemento (`accepted`, `duplicate` o `rejected` con su motivo). Responde 200 aunque fallen algunos elementos.
- **R3.** `GET /leaderboard?track_id=&updated_after=` devuelve la mejor vuelta de cada piloto en orden ascendente, con desempate determinista y puntos F1 solo para el top 10.
- **R4.** Invariantes:
  - `lap_ms > 40000` (y como máximo 600000);
  - el UUID no puede repetirse con otro contenido;
  - el UUID no puede ser el nil;
  - el piloto y el circuito tienen que existir.
- **R5.** Los tests de business usan un repositorio en memoria y no necesitan PostgreSQL.
- **R6.** La app móvil:
  - guarda cada vuelta al instante en SQLite con un UUID y `sync_status='pending'`;
  - la clasificación siempre se lee de SQLite;
  - el botón "Sincronizar" hace push de las pendientes y después pull de la clasificación.
- **R7.** Se entrega un APK instalable. La URL del servidor se puede configurar en la app y queda guardada. Android permite HTTP en claro dentro de la LAN.
- **R8.** Los modelos `.glb` los genera un script `bpy` guardado en el repositorio.

### Supuestos (confirmar en la sección 11)
- "lap_ms mayor que 40000" se lee de forma estricta: 40000 se rechaza y 40001 se acepta.
- El máximo plausible es 600000 ms (10 minutos). Sirve contra datos corruptos y desbordes de `INTEGER`.
- No hay autenticación, WebSockets ni CI en la nube. Todo es local y git no hace push.

---

## 2. Árbol de carpetas completo

```
FormulaUno/
├── .gitignore                      — ignora .env, backend/target, mobile/build, .dart_tool, coverage, *.apk, *.blend1
├── .env.example                    — POSTGRES_DB, POSTGRES_USER, POSTGRES_PASSWORD, BACKEND_PORT, RUST_LOG
├── docker-compose.yml              — postgres (healthcheck + volumen) y backend (depende de postgres healthy, puerto 0.0.0.0)
├── README.md                       — guía operativa (sección 7)
├── docs/
│   ├── ARQUITECTURA.md             — capas, tabla regla→capa→por qué, diagramas mermaid, offline-first, idempotencia, cursor
│   ├── API.md                      — contrato HTTP completo con ejemplos JSON y códigos de estado
│   ├── GUIA_DEL_CODIGO.md          — reemplaza los comentarios: cada archivo, su capa, su responsabilidad y sus reglas
│   └── PRUEBAS.md                  — casos de test por capa, cobertura y checklist E2E manual en el celular
├── scripts/
│   ├── verificar_todo.ps1          — fmt, clippy, cargo test, flutter analyze y flutter test en secuencia; falla al primer error
│   ├── smoke_test_backend.ps1      — E2E del backend levantado, con curl.exe (crear, reintentar, 409, 422, lote, clasificación)
│   └── fixtures/
│       ├── vuelta.template.json    — plantilla con __LAP_ID__ y __LAP_MS__
│       └── lote_mixto.template.json
├── blender/
│   ├── generar_modelos.py          — bpy: auto F1 low-poly, circuito, animación "VueltaCompleta", export .glb
│   └── generar_modelos.ps1         — busca blender.exe y ejecuta el .py en modo background
├── backend/
│   ├── Cargo.toml
│   ├── Cargo.lock                  — se versiona porque es un binario
│   ├── build.rs                    — cargo:rerun-if-changed=migrations (lo recomienda sqlx para migrate!)
│   ├── Dockerfile                  — multi-stage con caché de BuildKit
│   ├── .dockerignore               — target/, .env
│   ├── migrations/
│   │   ├── 20261221120000_create_catalog_and_laps.sql
│   │   └── 20261221120100_seed_catalog.sql
│   ├── src/
│   │   ├── main.rs                 — punto de entrada: tracing, config, startup::run y código de salida
│   │   ├── lib.rs                  — pub mod business, persistence, presentation, config, startup; #![forbid(unsafe_code)]
│   │   ├── config.rs               — AppConfig::from_env / from_lookup (sin set_var, que es unsafe en la edición 2024)
│   │   ├── startup.rs              — raíz de composición: pool, migraciones, repositorio, servicio, router, serve y apagado ordenado
│   │   ├── business/
│   │   │   ├── mod.rs
│   │   │   ├── lap_time.rs         — LapMs y las constantes de mínimo y máximo
│   │   │   ├── lap.rs              — LapId, LapSubmission, Lap, StoredLap, has_same_content_as
│   │   │   ├── catalog.rs          — DriverId, TrackId (slugs), Driver, Track, Catalog
│   │   │   ├── f1_points.rs        — F1_POINTS_BY_POSITION, points_for_position
│   │   │   ├── leaderboard.rs      — rank_drivers, has_changes_since, LeaderboardEntry, LeaderboardView
│   │   │   ├── race_error.rs       — LapRejection, RaceError
│   │   │   ├── race_repository.rs  — trait RaceRepository, InsertOutcome, TrackActivity, RepositoryError
│   │   │   ├── race_service.rs     — RaceService: register_lap, sync_batch, leaderboard
│   │   │   ├── sync_outcome.rs     — LapRegistration, LapSyncOutcome
│   │   │   ├── in_memory_race_repository.rs   — #[cfg(test)], reloj manual y modo "no disponible"
│   │   │   └── tests/
│   │   │       ├── mod.rs
│   │   │       ├── fixtures.rs     — sample_catalog() (12 pilotos, 2 circuitos), submission(...), instantes fijos
│   │   │       ├── lap_time_tests.rs
│   │   │       ├── lap_tests.rs
│   │   │       ├── f1_points_tests.rs
│   │   │       ├── leaderboard_ranking_tests.rs
│   │   │       ├── register_lap_tests.rs
│   │   │       ├── sync_batch_tests.rs
│   │   │       └── leaderboard_service_tests.rs
│   │   ├── persistence/
│   │   │   ├── mod.rs
│   │   │   ├── database.rs         — connect_pool, run_migrations (sqlx::migrate! embebido)
│   │   │   ├── pg_race_repository.rs — PgRaceRepository: impl RaceRepository
│   │   │   ├── rows.rs             — LapRow, DriverRow, TrackRow, TrackActivityRow (FromRow) y su conversión al dominio
│   │   │   └── error_mapping.rs    — sqlx::Error → RepositoryError
│   │   └── presentation/
│   │       ├── mod.rs
│   │       ├── router.rs           — build_router<R>(RaceService<R>) -> Router, con capas de límite, timeout y trace
│   │       ├── envelope.rs         — ApiEnvelope<T>, ApiErrorBody
│   │       ├── api_error.rs        — ApiError, IntoResponse, mapeo de rejection a status y código
│   │       ├── timestamps.rs       — formato RFC 3339 en UTC con milisegundos y parseo de updated_after
│   │       ├── lap_dto.rs          — LapRequest, LapResponse, LapRegistrationResponse
│   │       ├── sync_dto.rs         — SyncBatchRequest, SyncItemResult, SyncBatchResponse, parse_batch_items
│   │       ├── leaderboard_dto.rs  — LeaderboardParams, LeaderboardResponse, LeaderboardEntryResponse
│   │       ├── health_handler.rs
│   │       ├── lap_handler.rs
│   │       ├── sync_handler.rs
│   │       ├── leaderboard_handler.rs
│   │       └── tests/
│   │           ├── mod.rs
│   │           ├── http_test_support.rs  — test_router(), send_json(), get(), read_json()
│   │           ├── lap_routes_tests.rs
│   │           ├── sync_routes_tests.rs
│   │           ├── leaderboard_routes_tests.rs
│   │           └── error_envelope_tests.rs
│   └── tests/
│       ├── layer_boundaries.rs     — test arquitectónico sobre el texto de src/
│       ├── config_from_lookup.rs   — AppConfig con una función lookup inyectada
│       └── pg_race_repository_it.rs — #[sqlx::test] + #[ignore], necesita PostgreSQL
└── mobile/                         — creado con flutter create --org com.formulauno --project-name formula_uno --platforms android
    ├── pubspec.yaml                — se reescribe sin comentarios; assets: assets/models/
    ├── analysis_options.yaml       — se reescribe sin comentarios: flutter_lints + prefer_final_locals, prefer_const_constructors, avoid_print
    ├── README.md                   — solo un puntero al README raíz
    ├── assets/models/
    │   ├── race_scene.glb          — circuito + auto + animación (lo usa la app)
    │   └── f1_car.glb              — solo el auto (inspección y plan B si la escena pesa demasiado)
    ├── android/app/src/main/
    │   ├── AndroidManifest.xml     — se modifica: INTERNET, networkSecurityConfig, label "Formula Uno"
    │   └── res/xml/network_security_config.xml — nuevo
    ├── lib/
    │   ├── main.dart               — ensureInitialized, AppDependencies.create(), runApp
    │   ├── app/
    │   │   ├── app_dependencies.dart  — raíz de composición: base de datos, stores, http.Client, SyncService, controllers
    │   │   ├── formula_uno_app.dart   — MaterialApp y tema
    │   │   └── home_shell.dart        — NavigationBar: Carrera, Clasificación, Ajustes
    │   ├── core/
    │   │   ├── catalog/catalog_models.dart   — Driver(id, name, team, paceFactor), Track(id, name, referenceLapMs)
    │   │   ├── catalog/race_catalog.dart     — const raceDrivers, raceTracks (los mismos ids que la semilla SQL)
    │   │   ├── database/local_schema.dart    — localSchemaVersion y localSchemaMigrations
    │   │   ├── database/local_database.dart  — LocalDatabase.open(factory, path)
    │   │   └── formatting/lap_time_format.dart — 78532 → "1:18.532"
    │   └── features/
    │       ├── settings/{domain/server_url.dart, data/settings_store.dart, ui/settings_controller.dart, ui/settings_screen.dart}
    │       ├── race/
    │       │   ├── domain/{lap_record.dart, lap_simulator.dart}
    │       │   ├── data/lap_local_store.dart
    │       │   └── ui/{race_controller.dart, race_ui_state.dart, race_screen.dart,
    │       │           widgets/{race_scene_controller.dart, race_scene_view.dart, driver_track_selector.dart, lap_clock.dart, recent_laps_list.dart}}
    │       ├── leaderboard/
    │       │   ├── domain/{leaderboard_entry.dart, leaderboard_snapshot.dart}
    │       │   ├── data/leaderboard_local_store.dart
    │       │   └── ui/{leaderboard_controller.dart, leaderboard_ui_state.dart, leaderboard_screen.dart,
    │       │           widgets/{leaderboard_table.dart, unsynced_laps_section.dart}}
    │       └── sync/
    │           ├── data/{sync_api_client.dart, sync_api_dtos.dart, sync_api_exception.dart}
    │           └── domain/{sync_service.dart, sync_report.dart}
    └── test/
        ├── support/{test_database.dart, fake_race_scene_controller.dart, http_fakes.dart}
        ├── core/{local_database_test.dart, lap_time_format_test.dart}
        ├── features/settings/server_url_test.dart
        ├── features/race/{lap_local_store_test.dart, lap_simulator_test.dart, race_controller_test.dart, race_screen_test.dart}
        ├── features/leaderboard/{leaderboard_local_store_test.dart, leaderboard_controller_test.dart}
        └── features/sync/{sync_api_client_test.dart, sync_service_test.dart}
```

Sobre los archivos que genera `flutter create`: `lib/main.dart`, `pubspec.yaml`, `analysis_options.yaml` y `mobile/README.md` se reescriben sin comentarios, porque son archivos propios del proyecto. `test/widget_test.dart` se borra. Los archivos de plataforma generados (`android/app/build.gradle.kts`, `MainActivity`, etc.) no se tocan; solo se modifican `AndroidManifest.xml` y el XML nuevo.

---

## 3. Backend

### 3.1 Cargo.toml (las versiones las resuelve `cargo add`)

```
[package] name = "formula_uno_backend", edition = "2024", rust-version = "1.85"
```

Comandos, ejecutados en `backend/`:
```
cargo add axum
cargo add tokio --features macros,rt-multi-thread,net,signal
cargo add serde --features derive
cargo add serde_json
cargo add sqlx --no-default-features --features runtime-tokio,postgres,uuid,chrono,migrate,macros
cargo add uuid --features serde
cargo add chrono --no-default-features --features std,clock,serde
cargo add thiserror
cargo add tower-http --features trace
cargo add tracing
cargo add tracing-subscriber --features env-filter,fmt
cargo add --dev tower --features util
```

Por qué cada elección:
- **Sin features de TLS en sqlx.** La conexión es local, dentro de Docker. Así la imagen no necesita `pkg-config` ni `libssl` y compila más rápido.
- **`macros` en sqlx.** Hace falta para `sqlx::migrate!`, `#[derive(FromRow)]` y `#[sqlx::test]`. No se usan las macros `query!`, así que no se necesita `DATABASE_URL` al compilar.
- **Sin la feature `v4` de uuid.** El servidor nunca genera ids: los tests usan `Uuid::from_u128(n)`, que además es determinista.
- **Sin CORS.** La app Flutter nativa no aplica CORS, así que no hace falta (principio YAGNI). Se agregaría `tower-http/cors` solo si apareciera un cliente web.
- **`tower` solo en dev-dependencies.** Se usa por `ServiceExt::oneshot`. Para leer cuerpos alcanza con `axum::body::to_bytes`, así que no hace falta `http-body-util`.

### 3.2 Un crate o un workspace

| Opción | A favor | En contra |
|---|---|---|
| **A (recomendada): un crate con `src/presentation`, `src/business`, `src/persistence` y `tests/layer_boundaries.rs`** | Es la estructura literal de la consigna. Un solo `Cargo.toml`. Docker simple | La garantía es textual: la da un test, no el compilador |
| B: workspace con crates `business`, `presentation`, `persistence` y `app` | El compilador hace imposible importar axum en business, porque el crate no lo tiene como dependencia | Cambia la estructura pedida (`backend/business/src/...`), cuatro `Cargo.toml` y la caché de Docker se complica |
| C: workspace con `[lib] path = "../src/business/mod.rs"` | Mantiene las rutas | Es un truco frágil y rompe `cargo package`. Descartada |

Recomiendo la opción A. El test `tests/layer_boundaries.rs` recorre `src/` con `std::fs` y verifica tres cosas:
- `business_layer_does_not_import_axum_or_sqlx`: ninguna línea `use` ni ruta `axum::` o `sqlx::` en los `.rs` bajo `src/business`. Es exactamente la prohibición de la consigna; no se escanean palabras sueltas (O15). Que business no use serde se mantiene como convención documentada, sin test.
- `persistence_layer_does_not_reference_axum_or_presentation`
- `presentation_layer_does_not_reference_sqlx_or_persistence`

`main.rs`, `startup.rs` y `config.rs` quedan fuera de esa verificación porque forman la raíz de composición. Si el profesor valora la garantía del compilador, pasar a la opción B más adelante es mecánico, porque las fronteras ya están limpias. Eso se documenta en ARQUITECTURA.md.

### 3.3 Capa business

Constantes y tipos de valor:

```rust
pub const LAP_MS_EXCLUSIVE_MINIMUM: u32 = 40_000;
pub const LAP_MS_INCLUSIVE_MAXIMUM: u32 = 600_000;

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct LapMs(u32);
impl LapMs {
    pub fn try_new(raw_ms: i64) -> Result<Self, LapRejection>;
    pub fn as_u32(self) -> u32;
}

#[derive(Debug, Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct LapId(Uuid);
impl LapId {
    pub fn try_new(raw: Uuid) -> Result<Self, LapRejection>;
    pub fn as_uuid(self) -> Uuid;
}

#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct DriverId(String);
#[derive(Debug, Clone, PartialEq, Eq, PartialOrd, Ord, Hash)]
pub struct TrackId(String);
impl DriverId { pub fn parse(raw: &str) -> Result<Self, LapRejection>; pub fn as_str(&self) -> &str; }
impl TrackId { pub fn parse(raw: &str) -> Result<Self, LapRejection>; pub fn as_str(&self) -> &str; }
```

Un slug válido tiene entre 1 y 40 caracteres de `[a-z0-9-]`. Se valida con una función `is_valid_slug` sin el crate regex.

Vueltas y catálogo:

```rust
pub struct LapSubmission {
    pub id: Uuid,
    pub driver_id: String,
    pub track_id: String,
    pub lap_ms: i64,
    pub recorded_at: DateTime<Utc>,
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct Lap { id: LapId, driver_id: DriverId, track_id: TrackId, lap_ms: LapMs, recorded_at: DateTime<Utc> }
impl Lap {
    pub fn validate(submission: LapSubmission, catalog: &Catalog) -> Result<Self, LapRejection>;
    pub fn restore(id: Uuid, driver_id: &str, track_id: &str, lap_ms: i64, recorded_at: DateTime<Utc>) -> Result<Self, LapRejection>;
    pub fn has_same_content_as(&self, other: &Lap) -> bool;
    pub fn id(&self) -> LapId;
    pub fn driver_id(&self) -> &DriverId;
    pub fn track_id(&self) -> &TrackId;
    pub fn lap_ms(&self) -> LapMs;
    pub fn recorded_at(&self) -> DateTime<Utc>;
}

#[derive(Debug, Clone, PartialEq, Eq)]
pub struct StoredLap { pub lap: Lap, pub received_at: DateTime<Utc> }

pub struct Driver { pub id: DriverId, pub display_name: String, pub team_name: String, pub car_number: u8 }
pub struct Track { pub id: TrackId, pub display_name: String }
pub struct Catalog { drivers: BTreeMap<DriverId, Driver>, tracks: BTreeMap<TrackId, Track> }
impl Catalog {
    pub fn new(drivers: Vec<Driver>, tracks: Vec<Track>) -> Self;
    pub fn driver(&self, id: &DriverId) -> Option<&Driver>;
    pub fn track(&self, id: &TrackId) -> Option<&Track>;
}
```

Cómo funciona la validación:
- **Orden fijo en `Lap::validate`:** id no nil → rango de `lap_ms` → formato del slug del piloto → formato del slug del circuito → el piloto existe → el circuito existe. El primer error encontrado es el que se informa.
- **`recorded_at` se trunca a milisegundos** con `SubsecRound::trunc_subsecs(3)`. PostgreSQL guarda microsegundos y el cliente podría mandar nanosegundos. Sin el truncado, un reintento idéntico podría compararse como distinto y producir un 409 falso.
- **`has_same_content_as`** compara piloto, circuito, `lap_ms` y `recorded_at` truncado. No compara `received_at`.
- **`recorded_at` es solo informativo.** No se rechaza aunque venga del futuro: un celular sin red con el reloj desfasado no debe perder vueltas. Todo el orden y el cursor usan `received_at`.

Errores:

```rust
#[derive(Debug, Clone, PartialEq, Eq, thiserror::Error)]
pub enum LapRejection {
    #[error("lap_ms debe ser mayor que {LAP_MS_EXCLUSIVE_MINIMUM} ms (recibido: {received})")]
    LapMsBelowMinimum { received: i64 },
    #[error("lap_ms no puede superar {LAP_MS_INCLUSIVE_MAXIMUM} ms (recibido: {received})")]
    LapMsAboveMaximum { received: i64 },
    #[error("el id de la vuelta no puede ser el UUID nulo")]
    NilLapId,
    #[error("driver_id con formato inválido: {0}")]
    InvalidDriverId(String),
    #[error("track_id con formato inválido: {0}")]
    InvalidTrackId(String),
    #[error("piloto desconocido: {0}")]
    UnknownDriver(String),
    #[error("circuito desconocido: {0}")]
    UnknownTrack(String),
    #[error("ya existe una vuelta con id {0} y contenido distinto")]
    LapIdConflict(Uuid),
}

#[derive(Debug, thiserror::Error)]
pub enum RepositoryError {
    #[error("almacenamiento no disponible: {0}")]
    Unavailable(String),
    #[error("registro inconsistente: {0}")]
    CorruptRecord(String),
}

#[derive(Debug, thiserror::Error)]
pub enum RaceError {
    #[error(transparent)]
    Rejected(#[from] LapRejection),
    #[error("circuito no encontrado: {0}")]
    TrackNotFound(String),
    #[error(transparent)]
    Repository(#[from] RepositoryError),
}
```

`RepositoryError` guarda un `String` y no un `sqlx::Error`. Así business no depende de sqlx: es inversión de dependencias.

El trait del repositorio:

```rust
pub enum InsertOutcome { Inserted(StoredLap), AlreadyExists(StoredLap) }

pub struct TrackActivity { pub last_change_at: Option<DateTime<Utc>> }

pub trait RaceRepository: Send + Sync + 'static {
    fn load_catalog(&self) -> impl Future<Output = Result<Catalog, RepositoryError>> + Send;
    fn insert_lap_if_absent(&self, lap: &Lap) -> impl Future<Output = Result<InsertOutcome, RepositoryError>> + Send;
    fn track_activity(&self, track_id: &TrackId) -> impl Future<Output = Result<TrackActivity, RepositoryError>> + Send;
    fn laps_for_track(&self, track_id: &TrackId) -> impl Future<Output = Result<Vec<StoredLap>, RepositoryError>> + Send;
}
```

Por qué está declarado así:
- **Async nativo sin crates.** Se declara como `fn -> impl Future + Send` porque axum exige que los futures de los handlers sean `Send`. Las implementaciones pueden escribir `async fn` directamente. En la edición 2024 el `impl Future` captura los lifetimes de `&self` y `&Lap`, y `Future` ya está en el prelude.
- **Inyección por genéricos.** Un trait con `impl Future` no es compatible con `dyn`, así que no se usa `Arc<dyn RaceRepository>`. El estado de axum es `Arc<RaceService<R>>` y el router se construye como `build_router<R: RaceRepository>(service: RaceService<R>)`, con handlers genéricos `register_lap::<R>`.
- **Plan B.** Si el compilador no logra probar que los futures son `Send` en el contexto genérico (por ejemplo, con un error "higher-ranked lifetime"), se cambia a `#[async_trait]` con `Arc<dyn RaceRepository>`. Solo cambia la firma del trait y del estado. Para diagnosticar, `#[axum::debug_handler]` (requiere la feature `macros` de axum y no acepta funciones genéricas) se aplica a un handler concreto temporal instanciado con `PgRaceRepository`, y se quita después (O4).

Servicio y resultados:

```rust
pub enum LapRegistration { Created(StoredLap), AlreadyRegistered(StoredLap) }

pub enum LapSyncOutcome {
    Accepted(LapId),
    Duplicate(LapId),
    Rejected { lap_id: Uuid, rejection: LapRejection },
}

pub struct RaceService<R> { repository: R }
impl<R: RaceRepository> RaceService<R> {
    pub fn new(repository: R) -> Self;
    pub async fn register_lap(&self, submission: LapSubmission) -> Result<LapRegistration, RaceError>;
    pub async fn sync_batch(&self, submissions: Vec<LapSubmission>) -> Result<Vec<LapSyncOutcome>, RaceError>;
    pub async fn leaderboard(&self, track_id: &str, updated_after: Option<DateTime<Utc>>) -> Result<LeaderboardView, RaceError>;
}
```

- **`register_lap`:** carga el catálogo, llama a `Lap::validate` y luego a la función privada `store_validated_lap`. Esa función llama a `insert_lap_if_absent` y decide:
  - `Inserted` → `Created`;
  - `AlreadyExists(existing)` con el mismo contenido → `AlreadyRegistered(existing)`;
  - `AlreadyExists` con otro contenido → `Err(Rejected(LapIdConflict))`.
- **Precedencia 422 antes que 409 (O9):** la validación corre antes de tocar el repositorio. Si llega un UUID ya existente con `lap_ms=35000`, la respuesta es 422 `lap_ms_below_minimum` y no 409: un contenido inválido nunca llega a compararse. R1 se lee como "mismo id con otro contenido **válido** → 409". Lo cubre el test `invalid_content_with_existing_id_returns_validation_error_before_conflict`.
- **`sync_batch`:** carga el catálogo una sola vez y procesa los elementos en orden, de forma secuencial. Ese orden hace determinista el caso de un mismo id repetido dentro del lote: el primero se acepta y el segundo queda como duplicado o como conflicto. Los errores de validación y los conflictos se convierten en `Rejected`. Un `RepositoryError` corta el lote con `Err`: un fallo de infraestructura nunca se marca como rechazo permanente.
- **`leaderboard`:** si el slug del circuito es inválido o no existe → `TrackNotFound`. Si existe, llama a `track_activity`. Si el circuito no tiene actividad (`last_change_at` es `None`), devuelve de inmediato `Changed` con `cursor: None` y la lista vacía, sin leer vueltas (O17). Si no, evalúa `has_changes_since`: si es falso devuelve `Unchanged`, y si es verdadero llama a `laps_for_track` y a `rank_drivers` y devuelve `Changed` con el cursor leído antes que las vueltas.

Clasificación y puntos:

```rust
pub const F1_POINTS_BY_POSITION: [u8; 10] = [25, 18, 15, 12, 10, 8, 6, 4, 2, 1];
pub fn points_for_position(position: u32) -> u8;

pub struct LeaderboardEntry {
    pub position: u32,
    pub driver_id: DriverId,
    pub driver_name: String,
    pub team_name: String,
    pub best_lap_ms: LapMs,
    pub best_lap_id: LapId,
    pub lap_count: u32,
    pub points: u8,
}

pub enum LeaderboardView {
    Unchanged { track_id: TrackId, cursor: DateTime<Utc> },
    Changed { track_id: TrackId, cursor: Option<DateTime<Utc>>, entries: Vec<LeaderboardEntry> },
}

pub fn rank_drivers(laps: &[StoredLap], catalog: &Catalog) -> Vec<LeaderboardEntry>;
pub fn has_changes_since(activity: &TrackActivity, updated_after: Option<DateTime<Utc>>) -> bool;
```

- **`points_for_position`:** la posición 1 da 25 puntos, la 10 da 1, y la 0 o la 11 en adelante dan 0.
- **`rank_drivers`:** se arma con funciones pequeñas: `best_lap_per_driver` → `ranking_order` → `to_entry`. Las reglas:
  1. Se toma la mejor vuelta de cada piloto: el `lap_ms` menor; si hay empate, la que tenga el `received_at` más antiguo; si persiste, el `LapId` menor. Así `best_lap_id` es siempre determinista (O10).
  2. Los pilotos se ordenan por `best_lap_ms` ascendente.
  3. Si dos pilotos empatan, va primero el que marcó el tiempo antes según `received_at` (como en una clasificación real de F1).
  4. Si siguen empatados, decide `driver_id` en orden ascendente, para que el resultado sea totalmente determinista.
  5. Cada piloto recibe una posición distinta. `lap_count` es el total de vueltas del piloto en ese circuito.
  6. Si un piloto no está en el catálogo (no debería pasar por la FK), se muestra su id como nombre.
- **`has_changes_since`:**
  - sin cursor → `true`;
  - con cursor pero el circuito no tiene vueltas → `true`, con la lista vacía. Si la base del servidor se reinicia (`docker compose down -v`), el móvil reemplaza su tabla vieja por la vacía en lugar de quedarse con datos obsoletos (O6). Devolver una lista vacía no cuesta nada;
  - en otro caso → `last_change_at > cursor`, comparación estricta y sin margen.
- **Por qué el cursor es exacto (O1, rondas 1 y 2):** el cursor no es la hora del servidor sino la marca lógica del último cambio confirmado del circuito (`tracks.last_change_at`). Persistence la hace estrictamente creciente bajo el bloqueo de fila del `UPDATE` (ver 3.6), así que cualquier vuelta confirmada después de entregar un cursor tiene `received_at` mayor que ese cursor, aunque el reloj del servidor retroceda. El servicio lee la actividad antes que las vueltas: si entre ambas lecturas entra otra vuelta, viaja en `entries` y se vuelve a entregar en la próxima consulta, sin perderse. El costo es serializar las inserciones de un mismo circuito, irrelevante a esta escala.

El repositorio en memoria (`#[cfg(test)]`, en `business/in_memory_race_repository.rs`):

```rust
#[derive(Clone)]
pub struct InMemoryRaceRepository { state: Arc<Mutex<InMemoryState>> }
impl InMemoryRaceRepository {
    pub fn with_catalog(catalog: Catalog, start: DateTime<Utc>) -> Self;
    pub fn advance_clock(&self, delta: TimeDelta);
    pub fn set_unavailable(&self, unavailable: bool);
    pub fn stored_lap_count(&self) -> usize;
}
```

- Usa `std::sync::Mutex` y nunca hay un `.await` mientras está tomado. Un mutex envenenado se convierte en `RepositoryError::Unavailable`.
- `received_at` sale de un reloj manual con la misma regla de monotonía por circuito (`max(reloj, último + 1 µs)`), así los tests del cursor son deterministas y pueden simular un reloj que retrocede.
- Como es `cfg(test)`, lo pueden usar los tests de business y también los de presentation, porque están en el mismo crate.

### 3.4 Contratos HTTP (se copian en docs/API.md)

Todas las respuestas usan el sobre `{"success": bool, "data": T|null, "error": {"code","message"}|null}`. Los timestamps de salida van en RFC 3339 UTC con milisegundos: `2026-12-21T18:40:12.456Z`.

**POST /laps**

Petición:
```json
{
  "id": "0f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a10",
  "driver_id": "lucia-ferran",
  "track_id": "valle-andino",
  "lap_ms": 78532,
  "recorded_at": "2026-12-21T18:25:01.123Z"
}
```

Respuesta 201 Created (vuelta nueva):
```json
{
  "success": true,
  "data": {
    "outcome": "created",
    "lap": {
      "id": "0f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a10",
      "driver_id": "lucia-ferran",
      "track_id": "valle-andino",
      "lap_ms": 78532,
      "recorded_at": "2026-12-21T18:25:01.123Z",
      "received_at": "2026-12-21T18:40:12.456Z"
    }
  },
  "error": null
}
```

Respuesta 200 OK (reintento idéntico): igual a la anterior pero con `"outcome": "already_registered"`. Devuelve la vuelta ya guardada, con su `received_at` original.

Respuesta 409 Conflict (mismo id, otro contenido):
```json
{
  "success": false,
  "data": null,
  "error": {
    "code": "lap_id_conflict",
    "message": "ya existe una vuelta con id 0f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a10 y contenido distinto"
  }
}
```

Errores de formato y de reglas:

| Caso | Status | `code` |
|---|---|---|
| JSON mal formado, campo faltante, tipo incorrecto, UUID o fecha mal escritos, campo desconocido (`deny_unknown_fields`) | 400 | `invalid_body` (si axum devuelve 422 por los datos, se normaliza a 400) |
| Falta `Content-Type: application/json` | 415 | `unsupported_media_type` |
| Cuerpo de más de 256 KiB | 413 | `payload_too_large` |
| `lap_ms` ≤ 40000 o > 600000, UUID nil, slug inválido, piloto o circuito desconocido | 422 | El código de `LapRejection`: `lap_ms_below_minimum`, `lap_ms_above_maximum`, `nil_lap_id`, `invalid_driver_id`, `invalid_track_id`, `unknown_driver`, `unknown_track` |
| Base de datos caída | 503 | `storage_unavailable` (mensaje genérico; el detalle va a `tracing::error!`) |
| Registro corrupto | 500 | `internal_error` |

**POST /sync/batch**

Límites: como máximo 200 elementos (`MAX_LAPS_PER_SYNC_BATCH`, en presentation) y 256 KiB por cuerpo. El lote se declara como `laps: Vec<serde_json::Value>` y cada elemento se parsea por separado. Así, un elemento corrupto se rechaza solo y no bloquea a los demás para siempre. En offline-first esto evita que un solo dato malo bloquee el lote entero en cada reintento.

Petición:
```json
{
  "laps": [
    { "id": "…a10", "driver_id": "lucia-ferran", "track_id": "valle-andino", "lap_ms": 78532, "recorded_at": "2026-12-21T18:25:01.123Z" },
    { "id": "…a11", "driver_id": "kenji-morioka", "track_id": "valle-andino", "lap_ms": 35000, "recorded_at": "2026-12-21T18:26:44.010Z" },
    { "id": "no-es-uuid", "driver_id": "x", "track_id": "y", "lap_ms": 1, "recorded_at": "z" }
  ]
}
```

Respuesta 200 OK:
```json
{
  "success": true,
  "data": {
    "summary": { "accepted": 1, "duplicate": 0, "rejected": 2 },
    "results": [
      { "index": 0, "id": "…a10", "status": "accepted", "reason": null },
      { "index": 1, "id": "…a11", "status": "rejected", "reason": { "code": "lap_ms_below_minimum", "message": "lap_ms debe ser mayor que 40000 ms (recibido: 35000)" } },
      { "index": 2, "id": null, "status": "rejected", "reason": { "code": "invalid_format", "message": "id: UUID inválido" } }
    ]
  },
  "error": null
}
```

- Los valores posibles de `status` son `accepted`, `duplicate` (mismo id con el mismo contenido) y `rejected` (con su `reason`). Un conflicto de contenido es `rejected` con `lap_id_conflict`.
- Los resultados vuelven en el mismo orden del lote y con `index`, para que el cliente los pueda asociar aunque falte el `id`.
- Lote vacío → 200 con `results: []`.
- Más de 200 elementos → 400 `batch_too_large`.
- Base de datos caída a mitad del lote → 503 para todo el request. Lo ya insertado queda guardado; cuando el cliente reintente, esas vueltas vuelven como `duplicate` y quedan sincronizadas. La idempotencia vuelve seguro el reintento, así que no hace falta una transacción para el lote.
- La división del trabajo:
  - presentation parsea cada `Value` como `Valid { index, submission }` o `Malformed { index, raw_id, message }`;
  - business procesa los válidos;
  - presentation vuelve a juntar todo por `index`.

**GET /leaderboard?track_id=valle-andino&updated_after=2026-12-21T18:40:12.456Z**

Respuesta 200 cuando hubo cambios (o no se mandó cursor):
```json
{
  "success": true,
  "data": {
    "track_id": "valle-andino",
    "changed": true,
    "cursor": "2026-12-21T18:40:12.456123Z",
    "entries": [
      { "position": 1, "driver_id": "lucia-ferran", "driver_name": "Lucía Ferrán", "team_name": "Escudería Cóndor", "best_lap_ms": 77210, "best_lap_id": "…b01", "lap_count": 4, "points": 25 },
      { "position": 2, "driver_id": "kenji-morioka", "driver_name": "Kenji Morioka", "team_name": "Aurora Racing", "best_lap_ms": 77950, "best_lap_id": "…b07", "lap_count": 2, "points": 18 },
      { "position": 11, "driver_id": "diego-arrieta", "driver_name": "Diego Arrieta", "team_name": "Nébula Racing", "best_lap_ms": 84002, "best_lap_id": "…b19", "lap_count": 1, "points": 0 }
    ]
  },
  "error": null
}
```

Respuesta 200 sin cambios: `{"success":true,"data":{"track_id":"valle-andino","changed":false,"cursor":"2026-12-21T18:40:12.456123Z","entries":[]},"error":null}`.

- Se eligió 200 con `changed:false` y no un 304 porque un 304 no lleva cuerpo, y así el cliente igual recibe el nuevo cursor.
- Errores:
  - falta `track_id` → 400 `missing_track_id`;
  - `updated_after` no está en RFC 3339 → 400 `invalid_updated_after`;
  - circuito desconocido → 404 `track_not_found`;
  - base de datos caída → 503.
- `cursor` es la marca lógica del último cambio del circuito, con microsegundos (O2 de la ronda 2). El cliente la guarda tal cual y la devuelve en `updated_after`. Si el circuito no tiene vueltas, `cursor` es `null`, `changed` es `true` y `entries` está vacío; el cliente borra su cursor de ese circuito.
- No hace falta paginar: la lista está acotada por el tamaño del catálogo (12 pilotos).

**GET /health** → 200 `{"success":true,"data":{"status":"ok"},"error":null}`. Es solo de liveness. La usan el botón "Probar conexión" de la app y el navegador del celular.

### 3.5 Capa presentation

- **`router.rs`:** `Router::new()` con las rutas `/health` (GET), `/laps` (POST), `/sync/batch` (POST) y `/leaderboard` (GET). Capas aplicadas:
  - `DefaultBodyLimit::max(MAX_REQUEST_BODY_BYTES)` (256 KiB);
  - sin `TimeoutLayer`: generaría respuestas fuera del sobre JSON y no aporta en un proyecto base; el `acquire_timeout` de sqlx y el timeout del cliente móvil cubren los cuelgues (O5);
  - `TraceLayer::new_for_http()`;
  - `.with_state(Arc::new(service))`.
- **Firma de los handlers:** `pub async fn register_lap<R: RaceRepository>(State(service): State<Arc<RaceService<R>>>, payload: Result<Json<LapRequest>, JsonRejection>) -> Result<(StatusCode, Json<ApiEnvelope<LapRegistrationResponse>>), ApiError>`. La query se recibe como `Result<Query<LeaderboardParams>, QueryRejection>`, para que todo error salga con el sobre común.
- **DTOs:** `LapRequest` tiene `#[serde(deny_unknown_fields)]` y los campos `id: Uuid`, `driver_id: String`, `track_id: String`, `lap_ms: i64` y `recorded_at: DateTime<Utc>`. `impl From<LapRequest> for LapSubmission`. `lap_ms` se recibe como `i64` para que un valor negativo llegue a business y reciba el error de dominio, y no un error de serde.
- **`api_error.rs`:** `pub fn status_for_rejection(&LapRejection) -> StatusCode` (409 para el conflicto, 422 para el resto) y `pub fn code_for_rejection(&LapRejection) -> &'static str`. El mismo mapeo sirve para los resultados de cada elemento del lote. Los errores 5xx se registran con `tracing::error!` y el cliente recibe un mensaje genérico.
- **`timestamps.rs`:** `format_utc_millis(DateTime<Utc>) -> String` para las vueltas, `format_cursor_micros(DateTime<Utc>) -> String` para el cursor (seis decimales, así la ida y vuelta es exacta) y `parse_updated_after(&str) -> Result<DateTime<Utc>, ApiError>`.

### 3.6 Capa persistence

Primera migración, `20261221120000_create_catalog_and_laps.sql` (sin comentarios):
```sql
CREATE TABLE drivers (
    id TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    team_name TEXT NOT NULL,
    car_number SMALLINT NOT NULL UNIQUE CHECK (car_number BETWEEN 1 AND 99)
);

CREATE TABLE tracks (
    id TEXT PRIMARY KEY,
    display_name TEXT NOT NULL,
    last_change_at TIMESTAMPTZ
);

CREATE TABLE laps (
    id UUID PRIMARY KEY,
    driver_id TEXT NOT NULL REFERENCES drivers (id),
    track_id TEXT NOT NULL REFERENCES tracks (id),
    lap_ms INTEGER NOT NULL CHECK (lap_ms > 0),
    recorded_at TIMESTAMPTZ NOT NULL,
    received_at TIMESTAMPTZ NOT NULL
);

CREATE INDEX laps_track_received_at_idx ON laps (track_id, received_at);
```

- **El `CHECK` es solo `lap_ms > 0`, a propósito.** El umbral de 40000 es una regla anti-trampa y su único dueño es business. La base solo garantiza integridad estructural. Repetir 40000 en SQL crearía dos fuentes de verdad.
- **No hay `updated_at`.** Las vueltas no se modifican nunca, así que `received_at` es la marca de cambio que usa `updated_after`.

Segunda migración, `20261221120100_seed_catalog.sql`: `INSERT ... ON CONFLICT (id) DO NOTHING` con estos datos.

| id | Piloto ficticio | Equipo | Nº |
|---|---|---|---|
| lucia-ferran | Lucía Ferrán | Escudería Cóndor | 7 |
| tomas-ibarra | Tomás Ibarra | Escudería Cóndor | 12 |
| kenji-morioka | Kenji Morioka | Aurora Racing | 21 |
| amara-nwosu | Amara Nwosu | Aurora Racing | 9 |
| elias-brandt | Elias Brandt | Volta Motorsport | 34 |
| sofia-linares | Sofía Linares | Volta Motorsport | 15 |
| rafael-quintero | Rafael Quintero | Tormenta GP | 26 |
| nadia-volkova | Nadia Volkova | Tormenta GP | 41 |
| matias-oyarzun | Matías Oyarzún | Halcón Azul | 52 |
| ingrid-haugland | Ingrid Haugland | Halcón Azul | 68 |
| diego-arrieta | Diego Arrieta | Nébula Racing | 73 |
| chloe-marchand | Chloé Marchand | Nébula Racing | 88 |

Circuitos: `valle-andino` (Circuito Valle Andino), `costa-azul` (Autódromo Costa Azul), `bosque-norte` (Circuito Bosque Norte) y `desierto-rojo` (Gran Premio Desierto Rojo). Con 12 pilotos se puede mostrar el caso de "más de 10 sin puntos".

Implementación de `PgRaceRepository` (`#[derive(Clone)]`, contiene un `PgPool`). Todas las consultas son `sqlx::query_as::<_, Row>(SQL).bind(..)` en tiempo de ejecución:
- `load_catalog`: dos `SELECT` ordenados por id.
- `insert_lap_if_absent`, dentro de una transacción (`pool.begin()`), con sentencias preparadas por separado y cada una con su propia numeración de parámetros (O16):
  ```sql
  UPDATE tracks
  SET last_change_at = GREATEST(clock_timestamp(), last_change_at + interval '1 microsecond')
  WHERE id = $1
  RETURNING last_change_at
  ```
  ```sql
  INSERT INTO laps (id, driver_id, track_id, lap_ms, recorded_at, received_at)
  VALUES ($1, $2, $3, $4, $5, $6)
  ON CONFLICT (id) DO NOTHING
  RETURNING id, driver_id, track_id, lap_ms, recorded_at, received_at
  ```
  - El `UPDATE` toma el bloqueo de la fila del circuito y calcula una marca lógica estrictamente creciente: aunque el reloj retroceda, nunca queda por debajo del último cambio confirmado más 1 µs (`GREATEST` ignora el `NULL` del primer cambio). Ese valor se enlaza como `received_at` (`$6`).
  - Si el `INSERT` devuelve fila → `commit` e `Inserted`.
  - Si no devuelve fila (el id ya existía) → `rollback`, para que un duplicado no adelante la marca del circuito, y después `SELECT ... FROM laps WHERE id = $1` → `AlreadyExists`.
  - Con inserciones concurrentes del mismo id, la PRIMARY KEY hace que exactamente una gane y la otra lea la fila ganadora. Cada transacción bloquea una sola fila de `tracks` (la FK pide `KEY SHARE` sobre esa misma fila, que la transacción ya tiene), así que no hay ciclo de interbloqueo.
- `track_activity`: `SELECT last_change_at FROM tracks WHERE id = $1`, sin bloqueo. Bajo `READ COMMITTED` devuelve la última marca confirmada. Una inserción todavía sin confirmar calculó su marca a partir de un valor confirmado igual o mayor que el que ve el lector, más 1 µs, así que al confirmarse queda estrictamente por encima del cursor entregado y la siguiente consulta la detecta. Por eso el lector ya no necesita `FOR SHARE`.
- `laps_for_track`: `SELECT ... FROM laps WHERE track_id = $1`, que usa el índice compuesto.
- `rows.rs`: `TryFrom<LapRow> for StoredLap` usando `Lap::restore`. Si una fila viola los invariantes, el error es `RepositoryError::CorruptRecord`, que se responde como 500. Si algún día cambia el umbral, una migración tiene que limpiar los datos (queda documentado).
- `error_mapping.rs`: `fn to_repository_error(error: sqlx::Error) -> RepositoryError`. Una violación de FK o de CHECK pasa a `CorruptRecord`, porque business ya valida antes. Todo lo demás pasa a `Unavailable`.
- `database.rs`: `pub async fn connect_pool(url: &str, max_connections: u32) -> Result<PgPool, sqlx::Error>` con `acquire_timeout` de 10 s, y `pub async fn run_migrations(pool: &PgPool) -> Result<(), sqlx::migrate::MigrateError>` con `sqlx::migrate!("./migrations")`.

**Test de integración de persistencia (sí conviene).** Va en `tests/pg_race_repository_it.rs`, con `#[sqlx::test]` y `#[ignore]`. `#[sqlx::test]` crea una base nueva por test, le aplica las migraciones y la limpia al terminar. Solo necesita `DATABASE_URL` al ejecutarse, no al compilar. Cubre lo que el repositorio en memoria no puede probar: la semántica real de `ON CONFLICT`, el mapeo de tipos, la marca lógica por circuito y la semilla. Se ejecuta a mano con `cargo test -- --ignored` contra el PostgreSQL de Docker publicado en `127.0.0.1:5434`.

### 3.7 Composición: config, startup y main

- **`config.rs`:**
  - `pub struct AppConfig { pub database_url: String, pub bind_addr: SocketAddr, pub database_max_connections: u32 }`
  - `pub fn from_env() -> Result<Self, ConfigError>` delega en `pub fn from_lookup(lookup: impl Fn(&str) -> Option<String>) -> Result<Self, ConfigError>`.
  - Variables: `DATABASE_URL` (obligatoria), `BIND_ADDR` (por defecto `0.0.0.0:8080`), `DATABASE_MAX_CONNECTIONS` (por defecto 5) y `RUST_LOG`.
  - Si falta `DATABASE_URL` o algún valor es inválido, el proceso falla al arrancar con un mensaje claro. `DATABASE_URL` nunca se escribe en los logs.
- **`startup.rs`:**
  - `pub fn init_tracing()` con un `EnvFilter` que cae en `info` si no hay `RUST_LOG`.
  - `pub async fn run(config: AppConfig) -> Result<(), StartupError>`: pool → migraciones → `PgRaceRepository::new(pool)` → `RaceService::new` → `build_router` → `TcpListener::bind` → `axum::serve(..).with_graceful_shutdown(shutdown_signal())`.
  - `shutdown_signal` escucha `ctrl_c` y, con `#[cfg(unix)]`, también SIGTERM, que es lo que manda `docker stop`.
  - `StartupError` se define con thiserror y envuelve `ConfigError`, `sqlx::Error`, `MigrateError` e `io::Error`.
- **`main.rs`:** `#[tokio::main] async fn main() -> ExitCode`. Registra el error con `tracing::error!` y devuelve `ExitCode::FAILURE`. No usa `println!`.
- **`build.rs`:** solo emite `cargo:rerun-if-changed=migrations`. Es una directiva de cargo, no una salida de depuración.

### 3.8 Docker

`backend/Dockerfile` no lleva la línea `# syntax=`, porque es un comentario y BuildKit de Docker Desktop ya soporta `RUN --mount`:
```dockerfile
FROM rust:1-slim-trixie AS builder
WORKDIR /app
COPY Cargo.toml Cargo.lock build.rs ./
COPY migrations ./migrations
COPY src ./src
RUN --mount=type=cache,target=/usr/local/cargo/registry \
    --mount=type=cache,target=/app/target \
    cargo build --release --locked && \
    cp target/release/formula_uno_backend /usr/local/bin/formula_uno_backend

FROM debian:trixie-slim
RUN useradd --system --uid 10001 formulauno
COPY --from=builder /usr/local/bin/formula_uno_backend /usr/local/bin/formula_uno_backend
USER formulauno
EXPOSE 8080
ENV BIND_ADDR=0.0.0.0:8080
CMD ["formula_uno_backend"]
```
Hay que verificar que existan las etiquetas de las imágenes al implementar. El builder y el runtime tienen que usar la misma versión de Debian por compatibilidad de glibc; si no existe la de trixie, usar el par `1-slim-bookworm` / `bookworm-slim`.

`docker-compose.yml` en la raíz:
```yaml
name: formula-uno
services:
  postgres:
    image: postgres:17-alpine
    environment:
      POSTGRES_DB: ${POSTGRES_DB:?define POSTGRES_DB en .env}
      POSTGRES_USER: ${POSTGRES_USER:?define POSTGRES_USER en .env}
      POSTGRES_PASSWORD: ${POSTGRES_PASSWORD:?define POSTGRES_PASSWORD en .env}
    volumes:
      - formula_uno_pgdata:/var/lib/postgresql/data
    ports:
      - "127.0.0.1:5434:5432"
    healthcheck:
      test: ["CMD-SHELL", "pg_isready -U \"$$POSTGRES_USER\" -d \"$$POSTGRES_DB\""]
      interval: 5s
      timeout: 3s
      retries: 12
  backend:
    build:
      context: ./backend
    environment:
      DATABASE_URL: postgres://${POSTGRES_USER}:${POSTGRES_PASSWORD}@postgres:5432/${POSTGRES_DB}
      BIND_ADDR: 0.0.0.0:8080
      RUST_LOG: ${RUST_LOG:-info}
    depends_on:
      postgres:
        condition: service_healthy
    ports:
      - "0.0.0.0:${BACKEND_PORT:-8080}:8080"
    restart: unless-stopped
volumes:
  formula_uno_pgdata:
```

- **Se fija `postgres:17`.** La imagen 18 cambió el directorio de datos a `/var/lib/postgresql` y el montaje clásico falla.
- **PostgreSQL solo se publica en `127.0.0.1:5434`.** Es para los tests `#[ignore]` y no queda expuesto a la LAN.
- **El backend se publica en `0.0.0.0`.** Así lo alcanza el celular.

`.env.example`:
```
POSTGRES_DB=formula_uno
POSTGRES_USER=formula_uno
POSTGRES_PASSWORD=cambiar_por_clave_local
BACKEND_PORT=8080
RUST_LOG=info,formula_uno_backend=debug
```
El README tiene que explicar que la clave sea alfanumérica, porque va dentro de una URL. Esa aclaración no puede ir en el `.env.example` porque ahí no se permiten comentarios.

### 3.9 Tabla regla → capa → por qué (núcleo de docs/ARQUITECTURA.md)

| Regla | Capa | Por qué vive ahí |
|---|---|---|
| JSON bien formado, tipos, UUID parseable, fechas RFC 3339, campos desconocidos | presentation | Es el formato del transporte HTTP. Otra interfaz (CLI o gRPC) tendría su propio formato y las mismas reglas de negocio |
| Tope de 256 KiB por cuerpo y máximo 200 vueltas por lote | presentation | Protegen los recursos del endpoint; no son reglas del juego |
| Mapeo a códigos HTTP (400/404/409/413/415/422/503) y sobre `success/data/error` | presentation | Los códigos HTTP son vocabulario del protocolo. Business expresa errores de dominio |
| Parseo de cada elemento del lote por separado (`invalid_format`) | presentation | Es un problema de formato, y evita que un dato malo bloquee el lote en cada reintento |
| `lap_ms > 40000` y `≤ 600000` | business | Es la regla anti-trampa del juego. No depende de cómo llegó el dato y se testea sin base ni HTTP |
| UUID no nulo, slugs válidos, piloto y circuito existentes en el catálogo | business | Son invariantes del dominio. La FK de la base es solo una red de seguridad |
| Idempotencia: mismo id y mismo contenido → ya registrada; contenido distinto → conflicto | business decide; persistence garantiza la atomicidad | El significado de "duplicado" es del negocio. Evitar la carrera es de la base (PRIMARY KEY + `ON CONFLICT`) |
| Normalización de `recorded_at` a milisegundos | business | Define qué es "el mismo contenido" |
| Mejor vuelta por piloto, orden ascendente, desempate por `received_at` y luego por `driver_id` | business | Es la regla de la clasificación; tiene tests puros |
| Puntos F1 25/18/15/12/10/8/6/4/2/1 solo para el top 10 | business | Es la regla de puntuación del juego |
| ¿Hubo cambios desde `updated_after`? (comparación estricta; un circuito vacío cuenta como cambio) | business | Es la semántica de sincronización |
| `received_at` y el cursor (`tracks.last_change_at`) los asigna PostgreSQL con una marca lógica estrictamente creciente por circuito | persistence | Es la única fuente de tiempo confiable; el reloj del celular no lo es. La monotonía bajo bloqueo de fila es un detalle de almacenamiento |
| Resultado por elemento (`accepted` / `duplicate` / `rejected`) | business; el 200 global lo pone presentation | La clasificación de cada resultado es de negocio; el status es del protocolo |
| Un fallo de infraestructura aborta el lote y nunca se marca como `rejected` | business (`Err`) y presentation (503) | `rejected` es permanente en el móvil; un fallo temporal no lo es |
| `lap_ms > 0`, FK, PK, índices | persistence | Integridad estructural de los datos |
| Conversión de `sqlx::Error` a `RepositoryError` | persistence | Business no conoce sqlx (inversión de dependencias) |
| Estados `pending` / `synced` / `rejected` | móvil, capa de datos | Es el estado de la réplica local |
| Tiempo de vuelta plausible | móvil, dominio (simulador) | Es la física del juego; no copia la regla del servidor |
| Puntos y posiciones en el móvil | no se recalculan | Se muestran tal como los manda el servidor, que es la fuente de verdad |

---

## 4. App móvil (Flutter)

### 4.1 Paquetes

```
flutter pub add sqflite path uuid http flutter_3d_controller
flutter pub add --dev sqflite_common_ffi
```
`flutter_lints` ya viene incluido. Para los tests de HTTP se usa `MockClient` de `package:http/testing.dart`, así que no hace falta mockito. No se usan `connectivity_plus` ni `shared_preferences`: la app simplemente intenta sincronizar y maneja el fallo, y los ajustes se guardan en SQLite.

Comparación de visores 3D:

| Criterio | flutter_3d_controller | model_viewer_plus | flutter_scene |
|---|---|---|---|
| Motor | WebView con model-viewer (three.js) | WebView con model-viewer | Flutter GPU / Impeller nativo |
| `.glb` desde assets | Sí | Sí | Hay que convertirlo con un build hook (importer) |
| Funciona sin red | Sí, si el JS viene dentro del paquete (hay que verificarlo en el spike) | Sí (verificar) | Sí |
| Control desde código | `Flutter3DController`: reproducir y pausar animaciones, rotación, órbita de cámara | Atributos declarativos (`autoPlay`, `autoRotate`) o JS inyectado | Total |
| Madurez | Media-alta | Alta | Experimental (flags y API que cambian) |
| Riesgo en un APK release | WebView del sistema desactualizado o WebGL | Lo mismo | Soporte de Impeller/GPU en el celular |

Recomendación:
- **Opción principal: `flutter_3d_controller`.** Su controller permite reproducir la animación "VueltaCompleta" exportada desde Blender mientras corre la vuelta y pausarla al cruzar la meta. Hay que verificar la API exacta en pub.dev y, en vez de escribir el nombre de la animación a mano, pedir `getAvailableAnimations()` y usar la primera.
- **Plan B: `model_viewer_plus`** con `autoPlay` y `autoRotate`.
- **Plan C:** `Image.asset` de un PNG renderizado por el mismo script de Blender.
- **Para los tres:** el `.glb` se exporta sin compresión Draco, porque model-viewer descarga el decodificador Draco de un CDN y eso rompería el modo avión.

### 4.2 Gestión de estado

Se usa `ChangeNotifier` en los controllers (`RaceController`, `LeaderboardController`, `SettingsController`) y `ListenableBuilder` en las pantallas. Las dependencias se pasan por constructor desde `AppDependencies.create()`.

Por qué: no agrega paquetes, las dependencias quedan explícitas y es fácil de testear con fakes. Para 3 pantallas, `provider` o `riverpod` no aportan nada. El plan B es `provider` si el paso de dependencias por constructor se vuelve molesto.

Para respetar la inmutabilidad, el estado de cada pantalla es una clase inmutable (`RaceUiState`, `LeaderboardUiState`) con `copyWith`, y cada cambio la reemplaza entera.

### 4.3 Capas dentro del móvil

- **ui:** pantallas, widgets y controllers.
- **domain:** `SyncService`, `LapSimulator` y los value objects (`ServerUrl`, `LapRecord`).
- **data local:** stores de sqflite.
- **data remota:** `SyncApiClient` con `http`.

La dirección de dependencias es ui → domain → data. No se crean interfaces para clases con una sola implementación (YAGNI). La excepción es `RaceSceneController`, que tiene dos implementaciones: la real con WebView y un fake para los tests.

Firmas principales en Dart:

```dart
enum SyncStatus { pending, synced, rejected }

@immutable
final class LapRecord {
  const LapRecord({required this.id, required this.driverId, required this.trackId, required this.lapMs,
      required this.recordedAt, required this.syncStatus, this.rejectCode, this.rejectMessage, this.syncedAt});
  final String id;
  final String driverId;
  final String trackId;
  final int lapMs;
  final DateTime recordedAt;
  final SyncStatus syncStatus;
  final String? rejectCode;
  final String? rejectMessage;
  final DateTime? syncedAt;
  LapRecord copyWith({SyncStatus? syncStatus, String? rejectCode, String? rejectMessage, DateTime? syncedAt});
}

final class LapLocalStore {
  LapLocalStore(Database database, {String Function()? generateId, DateTime Function()? now});
  Future<LapRecord> savePendingLap({required String driverId, required String trackId, required int lapMs});
  Future<List<LapRecord>> pendingLaps();
  Future<int> pendingCount();
  Future<List<LapRecord>> recentLaps({int limit = 20});
  Future<List<LapRecord>> unsyncedLapsForTrack(String trackId);
  Future<void> applyBatchResults(List<LapRecord> sentLaps, List<LapItemResult> results, DateTime syncedAt);
}

final class LeaderboardLocalStore {
  LeaderboardLocalStore(Database database);
  Future<List<LeaderboardEntry>> entriesForTrack(String trackId);
  Future<String?> cursorForTrack(String trackId);
  Future<DateTime?> lastSyncedAt(String trackId);
  Future<void> replaceTrackSnapshot({required LeaderboardSnapshot snapshot, required DateTime syncedAt});
  Future<void> advanceCursor({required String trackId, required String cursor, required DateTime syncedAt});
}

final class SettingsStore {
  SettingsStore(Database database);
  Future<ServerUrl?> readServerUrl();
  Future<void> saveServerUrl(ServerUrl url);
}

final class SyncApiClient {
  SyncApiClient({required http.Client httpClient, required ServerUrl serverUrl, Duration timeout = const Duration(seconds: 10)});
  Future<List<LapItemResult>> pushLapBatch(List<LapRecord> laps);
  Future<LeaderboardSnapshot> fetchLeaderboard({required String trackId, String? updatedAfter});
  Future<void> checkHealth();
}

sealed class SyncApiException implements Exception {
  const SyncApiException();
  String get userMessage;
}
final class ServerUnreachable extends SyncApiException { ... }
final class ServerRespondedWithError extends SyncApiException { final int statusCode; final String? code; ... }
final class UnexpectedServerResponse extends SyncApiException { ... }

sealed class SyncReport { const SyncReport(); }
final class SyncCompleted extends SyncReport { final int accepted; final int duplicates; final int rejected; final int tracksUpdated; final List<String> trackWarnings; ... }
final class SyncFailed extends SyncReport { final String userMessage; final int acceptedBeforeFailure; ... }
final class SyncNotConfigured extends SyncReport { const SyncNotConfigured(); }

final class SyncService {
  SyncService({required LapLocalStore laps, required LeaderboardLocalStore leaderboards, required SettingsStore settings,
      required http.Client httpClient, required List<String> trackIds, int batchSize = 50, DateTime Function() now = DateTime.now});
  Future<SyncReport> synchronize();
}

abstract interface class RaceSceneController {
  Future<void> startLapAnimation();
  Future<void> stopLapAnimation();
}
```

### 4.4 Esquema SQLite local

`local_schema.dart`: `const localSchemaVersion = 1;` y `const localSchemaMigrations = <List<String>>[[...sentencias v1...]]`. `onCreate` aplica todas las migraciones; `onUpgrade(old, new)` aplica las que van de `old` a `new - 1`. Así, agregar la versión 2 es solo sumar una lista.

```sql
CREATE TABLE laps (
  id TEXT PRIMARY KEY,
  driver_id TEXT NOT NULL,
  track_id TEXT NOT NULL,
  lap_ms INTEGER NOT NULL,
  recorded_at_ms INTEGER NOT NULL,
  sync_status TEXT NOT NULL CHECK (sync_status IN ('pending', 'synced', 'rejected')),
  reject_code TEXT,
  reject_message TEXT,
  synced_at_ms INTEGER
);
CREATE INDEX laps_sync_status_idx ON laps (sync_status, recorded_at_ms);
CREATE INDEX laps_track_idx ON laps (track_id);

CREATE TABLE leaderboard_entries (
  track_id TEXT NOT NULL,
  position INTEGER NOT NULL,
  driver_id TEXT NOT NULL,
  driver_name TEXT NOT NULL,
  team_name TEXT NOT NULL,
  best_lap_ms INTEGER NOT NULL,
  best_lap_id TEXT NOT NULL,
  lap_count INTEGER NOT NULL,
  points INTEGER NOT NULL,
  PRIMARY KEY (track_id, position)
);

CREATE TABLE sync_cursors (
  track_id TEXT PRIMARY KEY,
  cursor TEXT NOT NULL,
  last_synced_at_ms INTEGER NOT NULL
);

CREATE TABLE app_settings (
  key TEXT PRIMARY KEY,
  value TEXT NOT NULL
);
```

- **El cursor se guarda como texto opaco**, exactamente como lo mandó el servidor, para no perder precisión al reformatearlo.
- **`replaceTrackSnapshot` hace todo en una transacción:** borra las filas del circuito, inserta las nuevas y hace upsert del cursor. Si el cursor avanzara sin que se guardaran las filas, esa clasificación se perdería hasta el próximo cambio.
- **La base se abre con una factory inyectada:** `LocalDatabase.open({required DatabaseFactory factory, required String path})`. En la app es `databaseFactory` con `join(await getDatabasesPath(), 'formula_uno.db')`. En los tests es `databaseFactoryFfi` con `inMemoryDatabasePath` y `singleInstance: false`, para tener una base nueva en cada test.

### 4.5 Simulación de la vuelta (el problema de los 40000 ms)

Si el tiempo fuera real, pulsar dos veces en 3 segundos daría unos 3000 ms y el servidor lo rechazaría. La solución tiene dos partes: el tiempo de la vuelta se calcula con un modelo simple de física del juego, y se reproduce con un reloj acelerado.

- **Catálogo de la app:** cada `Track` trae `referenceLapMs`:

  | Circuito | `referenceLapMs` |
  |---|---|
  | valle-andino | 78500 |
  | costa-azul | 92300 |
  | bosque-norte | 71800 |
  | desierto-rojo | 101200 |

  Cada `Driver` trae un `paceFactor` entre 0.985 y 1.030. Estos datos son exclusivos de la simulación; el backend no los necesita.
- **Planificación:** `LapSimulator({Random? random, Duration replayDuration = const Duration(seconds: 5)})` expone `LapPlan planLap({required Driver driver, required Track track})`. `LapPlan` guarda `driverId`, `trackId` y `targetLapMs`. El objetivo se calcula como `targetLapMs = round(referenceLapMs × paceFactor × variación)`, con una variación uniforme entre 0.98 y 1.04.
  - El peor caso rápido es 71800 × 0.985 × 0.98 ≈ 69300 ms. Por construcción siempre queda muy por encima del mínimo y muy por debajo de 600000.
- **Reproducción (O12):** toda vuelta dura exactamente `replayDuration` (5 s reales), igual que la animación "VueltaCompleta" de Blender (120 cuadros a 24 fps). La aceleración del reloj es `targetLapMs / 5000`: unas ×14 en `bosque-norte` y unas ×20 en `desierto-rojo`. Así el auto cruza la meta justo cuando el reloj llega a `targetLapMs`. `LapPlan` expone `simulatedMsAt(Duration)`, `progressAt(Duration)` e `isFinishedAt(Duration)`.
- **Ciclo del botón** "Iniciar / Registrar vuelta" en `RaceController`:
  1. Estado `idle` → el botón dice "Iniciar". Al pulsarlo se planifica la vuelta, arranca un `Timer.periodic` de 50 ms y se llama a `scene.startLapAnimation()`.
  2. Estado `running` → el reloj simulado avanza en pantalla (formato "1:12.340") junto con una barra de progreso. El botón dice "Registrar vuelta" pero está deshabilitado hasta que el auto cruza la meta. Igual que en la F1 real, el tiempo lo marca la línea de meta y no el dedo del usuario.
  3. Estado `finished` → se llama a `scene.stopLapAnimation()` y el botón se habilita.
  4. Al pulsarlo, el estado pasa a `saving` **antes** del primer `await` (botón deshabilitado; un doble toque no crea dos UUID, O8) y se llama a `lapStore.savePendingLap(driverId: plan.driverId, trackId: plan.trackId, lapMs: plan.targetLapMs)` (O3). Piloto y circuito quedan fijados en el `LapPlan` al pulsar "Iniciar" y los selectores se deshabilitan en `running`, `finished` y `saving`: la vuelta pertenece al piloto y al circuito con los que se corrió. Se guarda al instante en SQLite, sin intentar usar la red. Aparece un SnackBar: "Vuelta 1:18.532 guardada (pendiente de sincronizar)". El estado vuelve a `idle`; si la escritura falla, vuelve a `finished` con un mensaje para reintentar.
- **Tiempo en los tests:** el tiempo transcurrido se calcula como `ticks × 50 ms` y no con un `Stopwatch`. Así es determinista y funciona con el `pump` de `flutter_test`.
- **La app no valida 40000 antes de guardar.** Copiar la regla crearía dos fuentes de verdad, y el servidor es la autoridad. La plausibilidad la garantiza el simulador por construcción. Si el servidor rechaza una vuelta, se ve como "Rechazada" con su motivo. Hay un test de contrato del simulador, `simulated laps stay above the server minimum documented in API.md`, que verifica 1000 vueltas con una semilla fija. Esa es la única vez que aparece el número, y es dentro de un test de contrato.

### 4.6 Pantalla de clasificación

- Siempre se lee primero de SQLite: al abrir la pantalla y al cambiar de circuito, `LeaderboardController.loadTrack(trackId)` consulta solo los stores locales.
- Qué se muestra:
  - un selector de circuito (chips);
  - la tabla descargada del servidor: posición, piloto, equipo, mejor vuelta formateada, vueltas y puntos;
  - una cabecera "Última sincronización: hh:mm" o "Sin datos del servidor: pulsa Sincronizar";
  - una sección "Tus vueltas sin sincronizar" con las pendientes de ese circuito, marcadas con un chip naranja "PENDIENTE";
  - las rechazadas, con un chip rojo y el motivo que dio el servidor.
- No se calculan puntos ni posiciones provisionales en el móvil. Son reglas del backend, y una tabla provisional podría contradecir al servidor (por ejemplo, si después rechaza la vuelta). Las vueltas pendientes se muestran aparte, sin posición.
- El botón "Sincronizar" está en la AppBar de la clasificación. Además, la pantalla Carrera muestra en su AppBar un contador con la cantidad de pendientes.

### 4.7 Algoritmo de sincronización (`SyncService.synchronize`)

1. **Una sola sincronización a la vez:** `_running ??= _run().whenComplete(() => _running = null)`. Si hay dos llamadas simultáneas, comparten el mismo Future. Además, la UI deshabilita el botón mientras `isSyncing`.
2. Se lee `ServerUrl` de `SettingsStore`. Si no hay una configurada, se devuelve `SyncNotConfigured` sin hacer ninguna llamada HTTP, y la UI ofrece ir a Ajustes.
3. **Push:** se leen las vueltas `pending` ordenadas por `recorded_at_ms` y se dividen en lotes de 50 (por debajo del tope de 200 del servidor). Para cada lote:
   - Se hace `POST /sync/batch` con un timeout de 10 s.
   - Si responde 200, se asocian los resultados por `index` con la vuelta enviada (comprobando el `id` cuando viene) y se aplican en una transacción de SQLite:
     - `accepted` o `duplicate` → `synced`, con `synced_at`;
     - `rejected` → `rejected`, con `reject_code` y `reject_message`;
     - un elemento sin resultado sigue `pending`.
   - Si hay un `SocketException`, un `ClientException`, un `TimeoutException`, un 5xx o una respuesta inesperada, la sincronización se corta y devuelve `SyncFailed` con un mensaje amigable. Los lotes ya aplicados quedan `synced` y el resto sigue `pending`. Si el servidor guardó un lote pero la respuesta se perdió, en el próximo intento esas vueltas vuelven como `duplicate` y quedan `synced`: la idempotencia lo resuelve.
4. **Pull**, para cada circuito del catálogo y después del push (así la tabla incluye las vueltas recién subidas):
   - Se hace `GET /leaderboard?track_id=X` agregando `&updated_after=<cursor>` solo si ya hay un cursor. Se arma con `Uri.replace(queryParameters:)`, que codifica los caracteres especiales.
   - Si `changed:true` → `replaceTrackSnapshot` (en una transacción). Si además `cursor` es `null` (circuito sin vueltas), se borran las filas y el cursor de ese circuito.
   - Si `changed:false` → `advanceCursor`, sin tocar las filas.
   - Si responde 404 → se registra un aviso para ese circuito y se sigue con los demás.
   - Si es un error de red → se corta con `SyncFailed`.
5. Se devuelve un `SyncCompleted` con los totales y la UI vuelve a leer SQLite. Mensajes de ejemplo:
   - Éxito: "Sincronizadas 3 vueltas (1 duplicada, 1 rechazada). Clasificación actualizada."
   - Error: "No se pudo conectar con http://192.168.1.50:8080. Revisa que el celular esté en la misma red Wi-Fi y que el backend esté encendido. Tus vueltas siguen guardadas como pendientes."

Para respetar el límite de 50 líneas por función, el algoritmo se divide en `_pushPendingLaps`, `_pushBatch`, `_pullLeaderboards` y `_pullTrack`.

### 4.8 Ajustes: URL del servidor

- `ServerUrl.parse(String raw)` devuelve un resultado sellado: `ValidServerUrl(ServerUrl)` o `InvalidServerUrl(String message)`.
- Reglas: se recortan los espacios; el esquema tiene que ser `http` o `https`; el host no puede estar vacío; el puerto, si está, va de 1 a 65535; no se admiten query, fragmento ni ruta (se acepta una `/` final, que se elimina).
- Ejemplo válido: `http://192.168.1.50:8080`.
- La pantalla tiene un `TextField` con el error en línea, un botón "Guardar" (en `app_settings`, clave `server_base_url`) y un botón "Probar conexión" (`GET /health`) que muestra "Conectado" o el mensaje de error.
- **Cambiar de servidor reinicia la réplica (O6):** si la URL guardada cambia, `SettingsStore.saveServerUrl` borra en la misma transacción `leaderboard_entries` y `sync_cursors`. Las vueltas `pending` se conservan y se envían al servidor nuevo; las `synced` quedan como historial local. Test: `changing_server_url_clears_cached_leaderboard_and_cursors`.
- **No se cambia la URL durante una sincronización (O6 de la ronda 2):** mientras `SyncService.isSyncing` es verdadero, el botón Guardar queda deshabilitado y `SettingsController.save` rechaza el cambio con un mensaje, así una respuesta del servidor anterior no puede repoblar la caché recién limpiada. Test: `server_url_cannot_change_while_sync_is_running`.

### 4.9 Android y APK

`android/app/src/main/AndroidManifest.xml`:
```xml
<uses-permission android:name="android.permission.INTERNET" />
<application
    android:label="Formula Uno"
    android:networkSecurityConfig="@xml/network_security_config"
    ...>
```

`android/app/src/main/res/xml/network_security_config.xml`:
```xml
<?xml version="1.0" encoding="utf-8"?>
<network-security-config>
    <base-config cleartextTrafficPermitted="true">
        <trust-anchors>
            <certificates src="system" />
        </trust-anchors>
    </base-config>
</network-security-config>
```

- **INTERNET tiene que ir en el manifest `main`.** `flutter create` solo lo pone en los manifests de debug y profile, así que un APK release sin este cambio no tiene red. Es un error clásico.
- **El HTTP en claro se habilita en `base-config` y no en `domain-config`.** La IP de la LAN cambia y `domain-config` no acepta rangos. Además, el visor 3D carga el modelo desde un servidor HTTP interno en `127.0.0.1`. En ARQUITECTURA.md se documenta que es un compromiso aceptable para un proyecto académico en LAN, y que en producción se usaría HTTPS.
- **Generar el APK:**
  - `flutter build apk --release` en `mobile/`. La plantilla de Flutter firma el release con la clave de debug, así que se puede instalar directamente.
  - El archivo queda en `mobile\build\app\outputs\flutter-apk\app-release.apk`. Se entrega copiado como `FormulaUno-v0.1.0.apk` (está en `.gitignore`).
  - Si el APK universal pesa demasiado, `--split-per-abi` genera `app-arm64-v8a-release.apk` para celulares modernos.
- **Instalar:** por cable USB (copiando el archivo) o con `C:\src\android-sdk\platform-tools\adb.exe install -r app-release.apk` si está activada la depuración USB. Hay que habilitar "Instalar apps desconocidas" y aceptar el aviso de Play Protect. Si se instala un APK firmado con otra clave de debug, primero hay que desinstalar la versión anterior.

---

## 5. Script de Blender (`blender/generar_modelos.py`)

Instalación: `winget install --id BlenderFoundation.Blender -e`. Después, `blender --version` para conocer la versión y ajustar los nombres de los parámetros del exportador.

Funciones, todas cortas y sin comentarios:
- `reset_scene()`: `bpy.ops.wm.read_factory_settings(use_empty=True)`.
- `create_material(name, rgba, roughness, metallic)`: Principled BSDF con "Base Color", "Roughness" y "Metallic". En Blender 5.x `use_nodes` está obsoleto, así que hay que verificar con la versión instalada.
- Materiales: chasis rojo, carbono negro (alerones y piso), gomas casi negras, llantas plateadas (metallic 0.8), halo y cockpit gris oscuro, casco amarillo, asfalto gris, pianos rojos y blancos, pasto verde y línea de meta blanca.
- `add_box(name, size, location, material)`, `add_cylinder(...)` (16 vértices), `add_sphere(...)` (12 segmentos).
- `build_chassis()`: monocasco 3.0×0.7×0.45, nariz 1.2×0.35×0.25, pontones laterales, cubierta de motor y airbox, y un piso plano de 3.6×1.4×0.04.
- `build_cockpit()`: abertura oscura, casco esférico y halo (un toro escalado).
- `build_front_wing()`: plano de 0.5×1.9×0.05 con dos placas laterales.
- `build_rear_wing()`: plano de 0.45×1.1×0.06, placas laterales y un pilar central.
- `build_wheels()`: cuatro cilindros rotados 90° (las traseras más anchas) con sus llantas.
- `join_objects(objects, name)`: aplica escala y rotación y une todo en una sola malla `F1Car` con varios materiales. Así hay menos draw calls en el celular. El objetivo es menos de 2000 triángulos.
- `build_track_ring(semi_axis_x=40, semi_axis_y=25, width=8, segments=64)`: un anillo elíptico armado con `mesh.from_pydata`, con caras quad.
- `build_kerbs()`: segmentos que alternan el `material_index` entre rojo y blanco.
- `build_ground()`: plano verde de 120×80.
- `build_start_line()`: línea de meta blanca.
- `animate_lap(car, frames=120, keyframe_step=5)`: animación de 5 s a 24 fps.
  - Antes de insertar keyframes se fija `bpy.context.preferences.edit.keyframe_new_interpolation_type = 'LINEAR'`. Así no hace falta tocar `action.fcurves`, cuya API cambió con las acciones por slots de Blender 4.4/5.0.
  - Las posiciones siguen la elipse.
  - La rotación Z se calcula con el ángulo de la tangente "desenrollado" de forma acumulativa (`unwrap_angle`). Sin eso, el salto de π a −π haría girar al auto sobre sí mismo.
  - La acción se llama "VueltaCompleta".
  - En la escena, el auto se escala ×2 para que se vea en la pantalla del celular.
- `export_glb(path, objects, include_animations)`: `bpy.ops.export_scene.gltf(filepath=..., export_format='GLB', use_selection=True, export_apply=True, export_yup=True, export_animations=include_animations)`. Se pasan solo esos parámetros, que son estables entre versiones. Draco queda apagado (es el valor por defecto, y se confirma).
- `main()`:
  1. construye el auto;
  2. exporta `mobile/assets/models/f1_car.glb` sin animación;
  3. construye el circuito y anima el auto;
  4. exporta `mobile/assets/models/race_scene.glb` con la animación;
  5. opcionalmente renderiza `mobile/assets/images/f1_car_preview.png` con Workbench (plan C).

La ruta de salida se calcula con `Path(__file__).resolve().parent.parent / "mobile" / "assets" / "models"`.

Objetivo de tamaño: menos de 150 KB para `f1_car.glb` y menos de 400 KB para `race_scene.glb`.

Ejecución en Windows, desde la raíz del repositorio:
```
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --factory-startup --python-exit-code 1 --python blender\generar_modelos.py
```
La carpeta de la versión hay que ajustarla. `winget` no agrega Blender al PATH, por eso existe `blender\generar_modelos.ps1`: busca `blender.exe` con `Get-ChildItem "C:\Program Files\Blender Foundation" -Recurse -Filter blender.exe`, se queda con la versión más alta, ejecuta el comando con `--python-exit-code 1` (sin él, una excepción en el script termina con código 0; O13), propaga `$LASTEXITCODE` y verifica que los dos `.glb` tengan fecha de modificación posterior al inicio de la ejecución. Si no encuentra Blender, falla con un mensaje claro.

---

## 6. Plan de pruebas

### Backend: business (sin PostgreSQL, con `InMemoryRaceRepository`)

`lap_time_tests.rs`:
- `rejects_lap_ms_equal_to_exclusive_minimum`
- `accepts_lap_ms_one_above_minimum`
- `rejects_negative_lap_ms`
- `rejects_lap_ms_above_plausible_maximum`
- `accepts_lap_ms_at_plausible_maximum`

`lap_tests.rs`:
- `rejects_nil_lap_id`
- `rejects_driver_id_with_uppercase_or_spaces`
- `rejects_unknown_driver_from_catalog`
- `rejects_unknown_track_from_catalog`
- `truncates_recorded_at_to_milliseconds`
- `same_content_ignores_received_at`
- `different_lap_ms_is_different_content`
- `reports_first_violation_in_fixed_order`

`f1_points_tests.rs`:
- `awards_25_18_15_12_10_8_6_4_2_1_to_top_ten`
- `awards_zero_points_from_eleventh_position`
- `awards_zero_points_for_position_zero`
- `top_ten_points_sum_to_101`

`leaderboard_ranking_tests.rs`:
- `ranks_drivers_by_best_lap_ascending`
- `uses_only_best_lap_of_each_driver`
- `breaks_equal_best_lap_by_earliest_received_at`
- `breaks_full_tie_by_driver_id`
- `picks_lowest_lap_id_when_same_driver_has_identical_time_and_received_at`
- `assigns_points_only_to_top_ten_with_twelve_drivers`
- `counts_laps_per_driver`
- `returns_empty_entries_for_track_without_laps`

`register_lap_tests.rs`:
- `registers_new_lap_as_created`
- `returns_already_registered_for_same_id_and_same_content`
- `returns_conflict_for_same_id_and_different_lap_ms`
- `returns_conflict_for_same_id_and_different_driver`
- `rejects_lap_below_minimum_without_touching_repository`
- `invalid_content_with_existing_id_returns_validation_error_before_conflict`
- `duplicate_and_conflict_do_not_advance_track_marker` (el repositorio en memoria sigue la misma regla que PostgreSQL; O18)
- `concurrent_registrations_with_same_id_store_exactly_one_lap` (con `tokio::join!`)
- `propagates_repository_unavailable_as_infrastructure_error`

`sync_batch_tests.rs`:
- `reports_accepted_duplicate_and_rejected_per_item_in_order`
- `marks_second_occurrence_of_same_id_in_batch_as_duplicate`
- `rejects_conflicting_repeat_with_lap_id_conflict`
- `resync_of_already_accepted_batch_reports_all_duplicates`
- `aborts_with_error_when_repository_unavailable`
- `empty_batch_returns_empty_outcomes`

`leaderboard_service_tests.rs`:
- `without_cursor_returns_full_classification_and_cursor`
- `cursor_never_goes_back_when_manual_clock_moves_backwards`
- `cursor_after_last_change_returns_unchanged`
- `new_lap_after_cursor_returns_changed`
- `cursor_equal_to_last_change_returns_unchanged`
- `empty_track_with_cursor_returns_changed_with_no_entries`
- `track_without_activity_returns_empty_changed_without_reading_laps`
- `laps_on_other_tracks_do_not_affect_classification`
- `unknown_track_returns_track_not_found`

### Backend: presentation (router de axum + repositorio en memoria + `tower::ServiceExt::oneshot`)

- `post_laps_returns_201_for_new_lap`
- `post_laps_returns_200_with_existing_lap_on_identical_retry`
- `post_laps_returns_409_on_same_id_with_different_content`
- `post_laps_returns_422_when_lap_ms_is_40000`
- `post_laps_returns_422_for_unknown_driver`
- `post_laps_returns_400_for_malformed_uuid`
- `post_laps_returns_400_for_invalid_json`
- `post_laps_returns_400_when_field_missing`
- `post_laps_returns_400_for_unknown_field`
- `post_laps_returns_415_without_json_content_type`
- `post_laps_returns_503_without_leaking_internal_details`
- `sync_batch_returns_200_with_mixed_item_results`
- `sync_batch_rejects_malformed_item_as_invalid_format_without_failing_others`
- `sync_batch_returns_400_when_exceeding_200_items`
- `sync_batch_returns_413_when_body_exceeds_limit`
- `leaderboard_returns_400_without_track_id`
- `leaderboard_returns_400_for_malformed_updated_after`
- `leaderboard_returns_404_for_unknown_track`
- `leaderboard_returns_positions_and_points`
- `leaderboard_returns_changed_false_when_cursor_is_current`
- `health_returns_200`
- `error_responses_use_envelope_with_success_false`

### Backend: transversales

- `tests/layer_boundaries.rs`: los tres tests de fronteras de la sección 3.2.
- `tests/config_from_lookup.rs`:
  - `fails_without_database_url`
  - `uses_default_bind_addr`
  - `rejects_invalid_bind_addr`
  - `rejects_non_numeric_max_connections`
- `tests/pg_race_repository_it.rs` (`#[ignore]`):
  - `migrations_seed_twelve_drivers_and_four_tracks`
  - `insert_then_reinsert_reports_already_exists_with_original_received_at`
  - `concurrent_inserts_with_same_id_store_exactly_one_row`
  - `insert_after_future_last_change_gets_strictly_greater_received_at` (fija `tracks.last_change_at` una hora en el futuro para simular un reloj que retrocede)
  - `duplicate_insert_does_not_advance_track_last_change`
  - `lap_committed_after_cursor_read_is_detected_by_next_query` (dos conexiones: inserción abierta, lectura del cursor, commit, nueva consulta con ese cursor)
  - `laps_for_track_returns_only_requested_track`
  - `stored_recorded_at_roundtrips_at_millisecond_precision`

### Flutter

Se usa `sqflite_common_ffi` en memoria y `MockClient`, sin red real.

- **`server_url_test`:**
  - acepta `http://192.168.1.50:8080`;
  - elimina la barra final;
  - rechaza la URL sin esquema, el esquema ftp, el host vacío, una ruta o query, y un puerto fuera de rango.
- **`lap_time_format_test`:** 78532 → `1:18.532`; 40001 → `0:40.001`.
- **`local_database_test`:**
  - crea las 4 tablas en la versión 1;
  - el CHECK rechaza un `sync_status` inválido.
- **`lap_local_store_test`:**
  - guarda la vuelta como pending con un UUID v4 y `recorded_at`;
  - en modo avión la vuelta sobrevive a cerrar y reabrir la base (base en archivo temporal);
  - `pendingLaps` devuelve solo las pendientes, ordenadas;
  - `applyBatchResults` marca accepted y duplicate como synced, y rejected con su código y mensaje;
  - asocia los resultados por index aunque falte el id.
- **`leaderboard_local_store_test`:**
  - `replaceTrackSnapshot` reemplaza solo ese circuito y guarda el cursor en la misma transacción;
  - `entriesForTrack` devuelve las filas ordenadas por posición;
  - `advanceCursor` no toca las filas.
- **`sync_api_client_test`:**
  - parsea los resultados del lote;
  - lanza `UnexpectedServerResponse` con JSON mal formado;
  - convierte un `ClientException` o un timeout en `ServerUnreachable`;
  - arma la URI de la clasificación con los parámetros codificados y sin `updated_after` en la primera vez.
- **`sync_service_test`:**
  - envía las pendientes y las marca synced;
  - marca las rechazadas con el motivo del servidor;
  - si falla la red, las vueltas quedan pending;
  - si el servidor responde 503, quedan pending;
  - 120 pendientes generan 3 POST (50, 50 y 20);
  - si falla el segundo lote, el primero queda synced y el resto pending;
  - en la primera sincronización omite `updated_after`;
  - en las siguientes usa el cursor guardado y guarda el nuevo;
  - con `changed:false` actualiza el cursor sin tocar las filas;
  - con `changed:true` reemplaza las filas;
  - dos llamadas concurrentes producen un solo POST;
  - sin URL configurada devuelve `SyncNotConfigured` sin hacer llamadas HTTP;
  - sin pendientes, igual descarga la clasificación;
  - un 404 de un circuito no detiene a los demás.
- **`lap_simulator_test`:**
  - con una semilla fija y 1000 vueltas, todos los tiempos quedan dentro de la banda del circuito y por encima del mínimo documentado en API.md;
  - el progreso llega a 1.0 exactamente en `targetLapMs`;
  - toda vuelta dura 5 s reales y el reloj simulado llega a `targetLapMs` justo al final;
  - un doble toque en "Registrar vuelta" guarda una sola vuelta.
- **`race_controller_test` / `race_screen_test`** (con `FakeRaceSceneController` y un `SizedBox` en lugar del visor, porque el WebView no funciona en los widget tests):
  - "Registrar vuelta" está deshabilitado antes de la meta;
  - al terminar, guarda la vuelta como pending y llama a start y stop de la animación.
- **`leaderboard_controller_test`:**
  - carga desde SQLite sin ninguna llamada HTTP (el contador del `MockClient` queda en 0);
  - muestra aparte las pendientes del circuito.

### E2E

- **Backend:** `scripts/smoke_test_backend.ps1` usa `curl.exe`, que funciona tanto en PowerShell 5.1 como en 7. Genera GUIDs nuevos con `[guid]::NewGuid()` sobre las plantillas y verifica la secuencia de códigos: 201 → 200 → 409 → 422 → lote con 200 y resultados mixtos → clasificación con `changed:true` → la misma consulta con el cursor devuelve `changed:false`.
- **Móvil:** checklist manual en `docs/PRUEBAS.md`, ejecutado en el celular.
  1. Abrir `/health` desde el navegador del celular.
  2. Configurar la URL y probar la conexión.
  3. Activar el modo avión con el Wi-Fi apagado y abrir la app en frío: la escena 3D tiene que cargar sin red.
  4. Registrar 3 vueltas: quedan como pendientes y el contador marca 3.
  5. Cerrar la app a la fuerza y volver a abrirla: siguen las 3 pendientes.
  6. Abrir la clasificación: muestra lo guardado en SQLite y la sección de pendientes.
  7. Pulsar Sincronizar en modo avión: aparece el mensaje amigable y las vueltas siguen pendientes.
  8. Volver a conectar el Wi-Fi y sincronizar: las vueltas pasan a synced y la tabla muestra los puntos.
  9. Sincronizar de nuevo: no hay cambios.
  10. Desde la PC, hacer un `curl` con la vuelta de otro piloto y sincronizar en el celular: aparece en la tabla (prueba de `updated_after`).

### Cobertura

- **Rust:** `rustup component add llvm-tools-preview`, `cargo install cargo-llvm-cov` y `cargo llvm-cov --summary-only`. El objetivo es 80% o más en business y presentation. main y startup no se cuentan.
- **Flutter:** `flutter test --coverage` genera `coverage/lcov.info`. El porcentaje se calcula sumando LH/LF con PowerShell, porque en Windows no está `genhtml`. El objetivo es 80% o más en domain y data. La UI queda cubierta por los widget tests principales.

---

## 7. Documentación

**README.md:**
1. Qué es el proyecto (un párrafo) y una aclaración visible: "El código no lleva comentarios por convención del equipo. La explicación de cada regla y de cada archivo está en docs/ARQUITECTURA.md y docs/GUIA_DEL_CODIGO.md."
2. Requisitos: Docker Desktop abierto, Rust, Flutter, Android SDK y Blender (este último solo para regenerar los modelos).
3. Estructura resumida del repositorio.
4. Levantar el backend: `Copy-Item .env.example .env` (y cambiar la clave), `docker compose up --build -d`, `docker compose ps`, `docker compose logs -f backend` y `curl.exe http://localhost:8080/health`.
5. Encontrar la IP de la PC con `ipconfig` o `Get-NetIPAddress -AddressFamily IPv4`.
6. Configurar la red:
   - poner la red como privada con `Set-NetConnectionProfile -NetworkCategory Private`;
   - abrir el puerto en el firewall con `New-NetFirewallRule -DisplayName "FormulaUno 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow -Profile Private` (como administrador), y aceptar el aviso de "Docker Desktop Backend";
   - probar desde el navegador del celular;
   - alternativa si la red Wi-Fi aísla a los clientes (redes de invitados o universitarias): usar el hotspot del celular.
7. Ejemplos de la API con `curl.exe` y `--data-binary "@scripts/fixtures/..."`. Se usa `curl.exe` y no `curl` porque en PowerShell 5.1 `curl` es un alias de `Invoke-WebRequest`.
8. App: `flutter pub get`, `flutter build apk --release`, dónde queda el APK, cómo instalarlo y cómo configurar la URL.
9. Guion de demostración offline-first (los 10 pasos de la sección 6).
10. Regenerar los modelos: `.\blender\generar_modelos.ps1`.
11. Tests desde la raíz: `cargo test --manifest-path backend/Cargo.toml` y lo mismo con `-- --ignored`, con `$env:DATABASE_URL` apuntando a `127.0.0.1:5434`, `flutter test`, cobertura y `scripts\verificar_todo.ps1`.
12. Solución de problemas: firewall, IP que cambió, puerto ocupado o reservado por Hyper-V (`netsh interface ipv4 show excludedportrange protocol=tcp`), Docker apagado, visor 3D en negro (actualizar Android System WebView).

**docs/ARQUITECTURA.md:**
1. Visión general, con un diagrama mermaid `flowchart`: App Flutter (UI → Controllers → SyncService → SQLite / HTTP) → presentation → business ← persistence → PostgreSQL. La flecha de persistence apunta a business porque implementa su trait: inversión de dependencias.
2. Responsabilidades de cada capa y una tabla de qué puede importar cada una.
3. La tabla regla → capa → por qué de la sección 3.9.
4. Por qué un solo crate con un test de fronteras y no un workspace.
5. El trait `RaceRepository`: async nativo con genéricos frente a `dyn` con async-trait.
6. Idempotencia, con un `sequenceDiagram` de un reintento tras perder la respuesta y de un conflicto 409.
7. Flujo offline-first, con un `sequenceDiagram` de registrar en modo avión → sincronizar → push → pull.
8. El cursor `updated_after`: la marca lógica por circuito, estrictamente creciente, que lo hace exacto aunque el reloj retroceda, y por qué no se usa el reloj del celular.
9. Modelo de datos: tablas de PostgreSQL y de SQLite.
10. Decisiones y compromisos:
    - el catálogo está duplicado en la app, y los ids tienen que coincidir con la semilla;
    - el CHECK de la base es solo `> 0`;
    - HTTP en claro en la LAN;
    - sin autenticación;
    - límites globales de tamaño y cantidad en lugar de rate limiting por IP.
11. Convención sin comentarios y cómo leer el código.

**docs/API.md:** todos los contratos de la sección 3.4.

**docs/GUIA_DEL_CODIGO.md:** una tabla por capa con las columnas archivo → responsabilidad → reglas que contiene → por qué vive aquí → tests que lo cubren. Es el documento que reemplaza al "código comentado" que pide la consigna.

**docs/PRUEBAS.md:** el catálogo de tests y el checklist E2E.

---

## 8. Fases de implementación

Orden y dependencias:
- La fase 0 va primero.
- Después de la fase 0 se pueden hacer en paralelo la fase 1 (spike 3D) y las fases 2 → 3 → 4 (backend).
- La fase 5 requiere la fase 3, porque el contrato de la API tiene que estar cerrado.
- La fase 6 requiere las fases 1 y 5.
- La fase 7 va al final.

Cada fase deja el repositorio funcionando y termina con un commit convencional, sin push.

### Fase 0: andamiaje (complejidad baja)

1. **Crear la raíz y git** (`FormulaUno/`, `.gitignore`, `.env.example`, `README.md` esqueleto).
   - Acción: `git init`.
   - Dependencias: ninguna. Riesgo: bajo.
2. **Crear el crate del backend** (`backend/`).
   - Acción: `cargo new backend --vcs none --name formula_uno_backend`, agregar `src/lib.rs` con los `mod` vacíos y ejecutar los `cargo add` de la sección 3.1.
   - Riesgo: bajo.
3. **Crear el proyecto móvil** (`mobile/`).
   - Acción: `flutter create --org com.formulauno --project-name formula_uno --platforms android mobile`. Reescribir `main.dart`, `pubspec.yaml` y `analysis_options.yaml` sin comentarios, borrar `test/widget_test.dart` y ejecutar `flutter pub add`.
   - Riesgo: bajo.
4. **Crear los esqueletos de los docs** (`docs/*.md`).

Verificación: `cargo build`, `flutter analyze` y `git status`. Commit: `chore: estructura inicial del proyecto Formula Uno`.

### Fase 1: spike de riesgo 3D en el celular (complejidad media; es lo primero porque es el mayor riesgo y no depende de nada)

1. **Instalar Blender** con `winget install --id BlenderFoundation.Blender -e` y revisar `blender --version`.
2. **Escribir el script y su lanzador** (`blender/generar_modelos.py`, `blender/generar_modelos.ps1`) y generar los dos `.glb`.
   - Riesgo: medio, porque la API de bpy y del exportador cambia entre versiones.
3. **Hacer una prueba mínima** (`lib/features/race/ui/widgets/race_scene_view.dart`): un `Flutter3DViewer` con `race_scene.glb` y un botón que reproduce y pausa la animación. En esta misma fase se aplican los cambios del manifest (INTERNET y `network_security_config.xml`, sección 4.9), porque el visor sirve el modelo por HTTP local (O11). Generar el APK release, desinstalar cualquier versión previa, instalarlo con el modo avión ya activado y abrirlo sin haber tenido nunca red.
4. **Decidir el visor:** A (`flutter_3d_controller`), B (`model_viewer_plus`) o C (PNG) según el resultado.

Verificación: los archivos existen y pesan menos de 1 MB, el APK se instala y la escena se ve y se anima sin red. Commit: `feat: modelos 3D generados por script de Blender`.

### Fase 2: capa business con TDD (complejidad media)

Para cada archivo, primero se escribe su test (falla) y después la implementación.
1. `lap_time.rs` y `lap_time_tests.rs`.
2. `catalog.rs` y `lap.rs` con `lap_tests.rs`.
3. `f1_points.rs` y `leaderboard.rs` con los tests de ranking.
4. `race_error.rs`, `race_repository.rs`, `sync_outcome.rs` y `in_memory_race_repository.rs`.
5. `race_service.rs` con los tests de registro, lote y clasificación.
6. `tests/layer_boundaries.rs`.

Dependencias: fase 0. Riesgo: medio. El punto delicado es que el compilador acepte el trait con `impl Future + Send`; si no, se aplica el plan B (async-trait).

Verificación: `cargo fmt --check`, `cargo clippy --all-targets -- -D warnings`, `cargo test` y `cargo llvm-cov --summary-only`. Commit: `feat: capa business con invariantes de vuelta, idempotencia y puntos F1`.

### Fase 3: capa presentation con TDD (complejidad media)

1. `envelope.rs`, `api_error.rs` y `timestamps.rs`.
2. Los DTO: `lap_dto.rs`, `sync_dto.rs` (con `parse_batch_items`) y `leaderboard_dto.rs`.
3. Los handlers y `router.rs`.
4. `presentation/tests/*`, con `oneshot` y el repositorio en memoria.
5. Cerrar `docs/API.md`, que es el contrato que usa el móvil.

Dependencias: fase 2. Riesgo: medio. Puntos delicados: probar que los handlers genéricos son `Send`, y normalizar `JsonRejection` a 400.

Verificación: la misma que en la fase 2. Commit: `feat: capa presentation con endpoints laps, sync/batch y leaderboard`.

### Fase 4: persistencia, composición y Docker (complejidad media-alta)

1. Las migraciones y `build.rs`.
2. `persistence/*`.
3. `config.rs`, `startup.rs` y `main.rs`, con `tests/config_from_lookup.rs`.
4. El Dockerfile, `.dockerignore` y `docker-compose.yml`.
5. `tests/pg_race_repository_it.rs`.
6. `scripts/smoke_test_backend.ps1` con sus fixtures.

Dependencias: fase 3. Riesgos: que Docker Desktop no esté abierto, el tiempo del primer build, las etiquetas de las imágenes y el firewall.

Verificación:
```
docker info
Copy-Item .env.example .env
docker compose up --build -d
docker compose ps
curl.exe -s http://localhost:8080/health
.\scripts\smoke_test_backend.ps1
$env:DATABASE_URL="postgres://formula_uno:<clave>@127.0.0.1:5434/formula_uno"; cargo test --manifest-path backend/Cargo.toml -- --ignored
```
Después, desde el navegador del celular: `http://<IP-PC>:8080/health`. Commit: `feat: persistencia PostgreSQL con sqlx y despliegue Docker Compose`.

### Fase 5: datos y sincronización del móvil con TDD (complejidad media-alta)

1. `core/database/*` y `test/support/test_database.dart`.
2. `features/settings/domain/server_url.dart` y `data/settings_store.dart`.
3. `features/race/domain/lap_record.dart`, `data/lap_local_store.dart` y `domain/lap_simulator.dart`.
4. `features/leaderboard/domain/*` y `data/leaderboard_local_store.dart`.
5. `features/sync/data/*`, `domain/sync_report.dart` y `domain/sync_service.dart`.

Dependencias: fase 3 (el contrato). No necesita el backend corriendo. Riesgo: medio. En Windows, `sqflite_common_ffi` necesita `sqlite3.dll`, que normalmente viene incluido; si falla, se descarga la DLL oficial y se apunta a ella.

Verificación: `flutter analyze` y `flutter test --coverage`. Commit: `feat: almacenamiento local SQLite y servicio de sincronización offline-first`.

### Fase 6: UI del móvil, Android y APK (complejidad media)

1. `app/app_dependencies.dart`, `formula_uno_app.dart` y `home_shell.dart`.
2. La pantalla Ajustes con su controller.
3. La pantalla Carrera: selector de piloto y circuito, reloj, botón de cuatro estados, escena 3D y lista de vueltas recientes con su chip de estado.
4. La pantalla Clasificación: tabla desde SQLite, sección de pendientes y rechazadas, y el botón Sincronizar.
5. Los widget tests de Carrera y Clasificación.
6. Revisar que el manifest y `network_security_config.xml` de la fase 1 sigan correctos.
7. `flutter build apk --release`, copiar el resultado como `FormulaUno-v0.1.0.apk` e instalarlo.

Dependencias: fases 1 y 5. Riesgos: el primer build de Gradle descarga dependencias (necesita internet en la PC y tarda), y la versión de NDK o AGP que pida algún plugin.

Verificación: `flutter analyze`, `flutter test`, que exista el APK y la prueba en el celular conectado a la red. Commit: `feat: interfaz de simulación, clasificación y ajustes; APK Android`.

### Fase 7: documentación, E2E en el celular y revisión (complejidad baja-media)

1. Completar README, ARQUITECTURA, GUIA_DEL_CODIGO y PRUEBAS.
2. Ejecutar el checklist E2E completo en modo avión en el celular.
3. Hacer las revisiones con `rust-reviewer`, `flutter-reviewer` y `security-reviewer` (los tres en Opus) y corregir lo CRITICAL y lo HIGH. Se quita `code-reviewer` por redundante (O15).
4. Revisar que no haya comentarios en ningún archivo propio. Con Grep: `^\s*//`, `/\*` y `///` en `*.rs` y `*.dart`; `^\s*#` en `*.py`, `*.yml`, `Dockerfile`, `*.ps1`; `^\s*--` en `*.sql`; `<!--` en `*.xml`.
5. Ejecutar `scripts\verificar_todo.ps1` completo.

Commit: `docs: arquitectura, guía del código, API y plan de pruebas`.

---

## 9. Riesgos y mitigaciones

| Riesgo | Mitigación |
|---|---|
| El firewall de Windows bloquea el 8080 entrante, o la red está como "Pública" | Regla `New-NetFirewallRule` para el perfil privado, `Set-NetConnectionProfile` y aceptar el aviso de Docker Desktop Backend. Probar primero `/health` desde el navegador del celular |
| La IP de la PC cambia (DHCP) | La URL se puede cambiar en Ajustes y está el botón "Probar conexión". Opcional: reservar la IP en el router |
| La Wi-Fi aísla a los clientes (redes de invitados o universitarias) | Usar el hotspot del celular. La IP de la PC cambia y hay que actualizar la URL |
| El visor 3D por WebView se ve en negro, carga lento o tiene un WebView viejo | El spike de la fase 1 antes de construir la UI. Actualizar Android System WebView. Planes B y C. Modelos low-poly de menos de 400 KB |
| El visor intenta descargar JS o el decodificador Draco de un CDN y falla en modo avión | Sin Draco. Verificar en modo avión durante la fase 1. Si el paquete no incluye el JS, pasar al plan B o C |
| El primer build de Rust en Docker tarda varios minutos | Caché de BuildKit con `--mount=type=cache`, sin features de TLS. El build local es independiente |
| Versiones de crates o paquetes distintas de lo esperado (axum, tower-http, sqlx) | Usar `cargo add` y `flutter pub add`, compilar al terminar cada paso y consultar docs.rs y pub.dev ante cualquier diferencia |
| Los handlers genéricos no son `Send` | Diagnosticar con `#[axum::debug_handler]` (feature `macros`) sobre un handler concreto temporal, porque no acepta genéricos. Plan B con async-trait y `Arc<dyn>` |
| Un 409 falso por la precisión de los timestamps | `recorded_at` se trunca a milisegundos en business y el móvil guarda epoch en milisegundos. Test de ida y vuelta en el test `#[ignore]` |
| Una vuelta se vuelve visible tarde y no entra en `updated_after` | Marca lógica por circuito estrictamente creciente bajo bloqueo de fila; tests `#[ignore]` de dos conexiones y de reloj atrasado |
| Un elemento corrupto bloquea el lote en cada reintento | Rechazo por elemento con `invalid_format`. Las vueltas rechazadas no se reintentan |
| Se corta la red a mitad de la sincronización o se cierra la app | Las vueltas quedan pending, la aplicación por lote es transaccional en SQLite y el servidor es idempotente |
| PostgreSQL 18 cambió la ruta de datos | Se fija `postgres:17-alpine` |
| El APK release no tiene permiso de INTERNET | Agregarlo en el manifest `main` y verificarlo en el celular |
| Docker Desktop cerrado o el puerto 8080 ocupado o reservado | Comprobar con `docker info`. `BACKEND_PORT` en `.env`. Ver `netsh ... excludedportrange` |
| Blender sin PATH o con cambios en bpy (acciones por slots, `use_nodes`) | El `.ps1` busca el ejecutable. Interpolación LINEAR por preferencias y no por fcurves. Parámetros mínimos al exportador |
| `sqlite3.dll` en los tests ffi en Windows | Normalmente viene incluido; si no, descargar la DLL oficial |
| La consigna pide "código comentado" y la regla del usuario lo prohíbe | `GUIA_DEL_CODIGO.md` y la tabla regla → capa, con la aclaración visible en el README |
| No hay rate limiting por IP (lo piden las reglas de seguridad del usuario) | Detrás del NAT de Docker Desktop todos los clientes llegan con la misma IP, así que limitar por IP sería en realidad un límite global. Se aplican límites globales de tamaño y cantidad, y se documenta |

---

## 10. Criterios de éxito

- [ ] `cargo test` pasa sin PostgreSQL. Incluye business con el repositorio en memoria, presentation con oneshot y el test de fronteras.
- [ ] `cargo clippy --all-targets -- -D warnings` y `cargo fmt --check` pasan sin errores.
- [ ] `cargo test -- --ignored` pasa contra el PostgreSQL de Docker.
- [ ] `docker compose up --build -d` deja el backend sano y accesible desde el celular en `http://<IP>:8080/health`.
- [ ] El smoke test confirma la secuencia 201 → 200 → 409 → 422, el lote mixto con 200 y `updated_after` con `changed:false`.
- [ ] La clasificación ordena bien, aplica los desempates y da 0 puntos desde la posición 11 en adelante.
- [ ] `flutter analyze` no tiene avisos y `flutter test` pasa. La cobertura es de 80% o más en domain y data (Flutter) y en business y presentation (Rust).
- [ ] El APK se instala. En modo avión: la escena 3D funciona, las vueltas quedan pending y siguen ahí después de reiniciar la app, y la clasificación sale de SQLite. Con red: se sincroniza, las vueltas pasan a synced y se descargan los cambios.
- [ ] Ningún archivo propio tiene comentarios. Los docs explican cada regla y su capa.
- [ ] Repositorio git local con commits convencionales por fase y sin push.

---

## 11. Puntos para confirmar con el usuario antes de implementar

1. **"Mayor que 40000" estricto.** Propuesta: 40000 se rechaza y 40001 se acepta. Con un máximo de 600000.
2. **Rate limiting.** Se omite el límite por IP y se usan límites globales, por el NAT de Docker Desktop. Hay que confirmar esta desviación de la regla de seguridad.
3. **"Código comentado" en la consigna.** Se reemplaza por `GUIA_DEL_CODIGO.md`. Hay riesgo con la nota del profesor, y el usuario ya decidió que manda su regla.
4. **Modo demostración opcional.** Un interruptor en Ajustes que agregue el botón "Registrar vuelta corrupta (demo)" con 35000 ms, para mostrar en el video un rechazo del servidor desde la app. Si no se incluye, el rechazo se muestra con `curl`.
5. **Catálogo duplicado en la app.** No se agrega un `GET /catalog` porque la consigna no lo pide. Queda como extensión futura.
6. **Archivos generados con comentarios.** `pubspec.yaml` y `analysis_options.yaml` se reescriben sin comentarios. Los archivos de plataforma generados por `flutter create` no se tocan.


---

## 12. Cambios tras el debate con Codex (ronda 1)

| Id | Objeción de Codex | Decisión |
|---|---|---|
| O1 | El margen de 2 s no evita perder una inserción que confirma tarde | Aceptada: bloqueo por circuito (`FOR UPDATE` al insertar, `FOR SHARE` al leer actividad) y `clock_timestamp()`; sin margen |
| O2 | El smoke test esperaba `changed:false` dentro del margen | Aceptada: resuelta por O1 |
| O3 | `savePendingLap` se llamaba sin piloto ni circuito | Aceptada la firma; fijar piloto y circuito al iniciar es intencional y se documenta |
| O4 | `debug_handler` necesita la feature `macros` y no acepta genéricos | Aceptada: diagnóstico sobre un handler concreto temporal |
| O5 | `TimeoutLayer` responde fuera del sobre JSON | Aceptada: se quita `TimeoutLayer` |
| O6 | Cambiar de servidor o reiniciar su base deja una réplica obsoleta | Aceptada: cambiar la URL borra caché y cursores; circuito vacío devuelve `changed:true` |
| O7 | Un lote grande corrupto daría 413 para siempre | Rechazada: la app genera vueltas de unos 250 B; 50 por lote son unos 12 KB frente a un límite de 256 KiB |
| O8 | Un doble toque podía guardar dos vueltas | Aceptada: estado `saving` antes del primer `await` |
| O9 | Precedencia ambigua entre 422 y 409 | Aceptada: validación primero (422), documentada y con test |
| O10 | `best_lap_id` indeterminado con empate total | Aceptada: desempate final por `LapId` |
| O11 | El spike 3D no incluía el manifest ni una instalación limpia en modo avión | Aceptada: manifest en la fase 1 e instalación limpia sin red |
| O12 | La animación de 5 s no coincide con vueltas de duración variable | Aceptada: toda vuelta dura 5 s reales y varía la aceleración; el PNG queda como degradado |
| O13 | Blender puede terminar con código 0 aunque el script falle | Aceptada: `--python-exit-code 1` y verificación de los `.glb` |
| O14 | `cargo test` desde la raíz necesita `--manifest-path` | Aceptada |
| O15 | Alcance excesivo | Parcial: el test de fronteras se reduce a la prohibición literal (axum/sqlx en business); se quita `code-reviewer`. Se mantiene `security-reviewer` porque el backend recibe datos de usuario |


## 13. Cambios tras el debate con Codex (ronda 2)

| Id | Objeción de Codex | Decisión |
|---|---|---|
| O1 | `clock_timestamp()` no es estrictamente monótono; un reloj que retrocede rompe el cursor | Aceptada: el cursor pasa a ser `tracks.last_change_at`, marca lógica `GREATEST(clock_timestamp(), último + 1 µs)` calculada por el `UPDATE` bajo bloqueo de fila; el lector ya no necesita `FOR SHARE`; un duplicado hace `rollback` y no adelanta la marca |
| O16 | El `SELECT` separado usaba `$3` | Aceptada: sentencias preparadas por separado, cada una con su numeración |
| O2 | El cursor con milisegundos perdía precisión y daba `changed:true` falsos | Aceptada: el cursor viaja con microsegundos (`format_cursor_micros`) |
| O6 | Cambiar la URL durante una sincronización podía repoblar la caché limpiada | Aceptada: Guardar deshabilitado mientras sincroniza |
| O7 | — | Retirada por Codex |
| O15 | Las reglas del usuario solo permitirían delegar la planificación | Rechazada: `CLAUDE.md` define qué trabajo pesado escala a Opus, no prohíbe revisores; las reglas ECC del usuario exigen revisión tras escribir código y el usuario pidió que todo el proyecto use Opus |

## 14. Cambios tras la ronda 3 (no revisados por Codex: se llegó al límite de 3 rondas)

| Id | Objeción de Codex | Decisión |
|---|---|---|
| O1 | — | Codex la da por resuelta: el diseño de marca lógica es correcto bajo `READ COMMITTED`, sin interbloqueos y sin pérdidas |
| O17 | Con el primer registro concurrente, el servidor podía responder `cursor:null` con `entries` no vacío y el móvil borraría filas | Aceptada: sin actividad se responde `Changed` con `cursor:null` y lista vacía sin leer vueltas; test `track_without_activity_returns_empty_changed_without_reading_laps` |
| O18 | El repositorio en memoria debe probar que duplicados y conflictos no adelantan la marca | Aceptada: test `duplicate_and_conflict_do_not_advance_track_marker` |
| O15 | Revisores tras escribir código | Sin acuerdo; Codex la excluye del veredicto técnico. Decide el usuario |

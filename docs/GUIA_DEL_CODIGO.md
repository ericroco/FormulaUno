# Guía del código

El código no lleva comentarios. Este documento los reemplaza: dice qué hace cada archivo, por qué está en esa capa y qué pruebas lo cubren.

**Por dónde empezar.** En el backend, sigue una vuelta: `lap_handler.rs` → `race_service.rs` → `lap.rs` → `pg_race_repository.rs`. En la app: `race_controller.dart` → `lap_local_store.dart` → `sync_service.dart`.

## Backend: `backend/src`

### Arranque

| Archivo | Responsabilidad | Pruebas |
|---|---|---|
| `main.rs` | Inicia los registros, lee la configuración y termina con código de error si algo falla | Smoke test |
| `startup.rs` | Conecta las piezas: base, migraciones, servicio, rutas y apagado ordenado | Smoke test |
| `config.rs` | Lee y valida las variables de entorno. Oculta la URL de la base al imprimirse | `config_from_lookup.rs` |

### `business`: reglas del juego

| Archivo | Responsabilidad | Pruebas |
|---|---|---|
| `lap_time.rs` | `LapMs`: tiempo mayor que 40000 y hasta 600000 ms. No se puede construir uno inválido | `lap_time_tests.rs` |
| `lap.rs` | `Lap::validate` revisa el UUID, el tiempo, los identificadores, la fecha y el catálogo, en ese orden. `has_same_content_as` define cuándo dos envíos son la misma vuelta | `lap_tests.rs` |
| `catalog.rs` | Pilotos, circuitos y formato de sus identificadores: minúsculas, números y guiones, hasta 40 caracteres | `lap_tests.rs` |
| `f1_points.rs` | Puntos por posición | `f1_points_tests.rs` |
| `leaderboard.rs` | Mejor vuelta por piloto, orden y desempates | `leaderboard_ranking_tests.rs` |
| `race_service.rs` | Casos de uso: registrar una vuelta, sincronizar un lote y consultar la clasificación con su `server_time` | `register_lap_tests.rs`, `sync_batch_tests.rs`, `leaderboard_service_tests.rs` |
| `race_repository.rs` | Trait que dice qué necesita `business` del almacenamiento | Lo ejercitan ambas implementaciones |
| `race_error.rs` | Separa los rechazos por reglas (`LapRejection`) de los fallos de almacenamiento (`RepositoryError`) | Todas las anteriores |
| `sync_outcome.rs` | Resultados posibles de registrar o sincronizar | `sync_batch_tests.rs` |
| `in_memory_race_repository.rs` | Repositorio en memoria, solo para pruebas | — |

En `race_service.rs`, `sync_one` convierte un rechazo en un resultado del lote, pero deja pasar un fallo de la base como error. Si lo marcara como rechazado, la app descartaría para siempre una vuelta válida.

En `lap.rs`, `normalize_recorded_at` pasa la fecha a milisegundos. Sin eso, una vuelta leída de la base podría diferir de su propio reintento y dar un conflicto falso.

### `presentation`: HTTP

| Archivo | Responsabilidad | Pruebas |
|---|---|---|
| `router.rs` | Rutas, límite de 256 KiB y registros de cada petición | `error_format_tests.rs` |
| `error_body.rs` | Formato común de los errores | `error_format_tests.rs` |
| `api_error.rs` | Traduce cada error a su código HTTP. Los detalles internos van solo a los registros | `lap_routes_tests.rs`, `error_format_tests.rs` |
| `lap_dto.rs`, `lap_handler.rs` | `POST /laps`. Los campos desconocidos se rechazan | `lap_routes_tests.rs` |
| `sync_dto.rs`, `sync_handler.rs` | `POST /sync/batch`. Lee cada elemento por separado y reúne los resultados en orden | `sync_routes_tests.rs` |
| `leaderboard_dto.rs`, `leaderboard_handler.rs` | `GET /leaderboard` | `leaderboard_routes_tests.rs` |
| `timestamps.rs` | Fechas con milisegundos y `server_time` con microsegundos | `leaderboard_routes_tests.rs` |
| `health_handler.rs` | `GET /health` y respuestas para rutas o métodos inexistentes | `error_format_tests.rs` |

### `persistence`: PostgreSQL

| Archivo | Responsabilidad | Pruebas |
|---|---|---|
| `database.rs` | Conexiones y migraciones | `pg_race_repository_it.rs` |
| `pg_race_repository.rs` | Implementa `RaceRepository` con consultas parametrizadas | `pg_race_repository_it.rs` |
| `rows.rs` | Convierte filas en tipos del dominio y vuelve a validarlas | `pg_race_repository_it.rs` |
| `error_mapping.rs` | Traduce los errores de `sqlx` para que `business` no lo conozca | — |

En `pg_race_repository.rs`, `insert_lap_if_absent` inserta con `ON CONFLICT DO NOTHING`. Si la vuelta ya existía, devuelve la original para que `business` decida si es un reintento o un conflicto. La base asigna `received_at`.

`backend/migrations` crea las tablas y carga los pilotos y circuitos. `backend/tests/layer_boundaries.rs` vigila las fronteras entre capas.

## App: `mobile/lib`

### Arranque y piezas comunes

| Archivo | Responsabilidad | Pruebas |
|---|---|---|
| `main.dart` | Crea las dependencias e inicia la app | Celular |
| `app/app_dependencies.dart` | Construye y conecta base, almacenes, sincronización y controladores | Celular |
| `app/formula_uno_app.dart` | Tema claro y oscuro | Celular |
| `app/home_shell.dart` | Las tres pestañas. Actualiza Carrera cuando termina una sincronización | Celular |
| `core/catalog/*` | Pilotos y circuitos disponibles sin red, con los mismos ids que la migración | `real_backend_test.dart` |
| `core/config/api_config.dart` | Lee `API_URL` | `settings_store_test.dart` |
| `core/database/*` | Esquema de SQLite y sus versiones | `local_database_test.dart` |
| `core/formatting/lap_time_format.dart` | Muestra 78532 como `1:18.532`, y fechas locales | `lap_time_format_test.dart` |

### `features/race`: correr y guardar vueltas

| Archivo | Responsabilidad | Pruebas |
|---|---|---|
| `domain/lap_simulator.dart` | Elige un tiempo al azar entre 60000 y 95000 ms, que se reproduce en 8 segundos | `lap_simulator_test.dart` |
| `domain/lap_record.dart` | Vuelta guardada y su estado | `lap_local_store_test.dart` |
| `domain/rejection_reason.dart` | Traduce el código de rechazo a un mensaje | — |
| `data/lap_local_store.dart` | Guarda vueltas y aplica los resultados del servidor en una transacción | `lap_local_store_test.dart` |
| `ui/race_ui_state.dart` | Estado inmutable de la pantalla y qué se permite en cada fase | `race_controller_test.dart` |
| `ui/race_controller.dart` | Fases: `idle`, `running`, `finished` y `saving` | `race_controller_test.dart` |
| `ui/race_screen.dart` y `ui/widgets/*` | Pantalla, selectores, reloj y lista de vueltas | `race_screen_test.dart` |
| `ui/widgets/car_model_view.dart` | Visor 3D e imagen fija de respaldo | `car_model_view_test.dart`. Visor real: celular |

En `race_controller.dart`, la fase pasa a `saving` antes de escribir en la base, para que la vuelta no se guarde dos veces. El guardado empieza solo al terminar; `finished` aparece únicamente si falla, para poder reintentar. El piloto y el circuito se fijan al pulsar **Iniciar vuelta**.

### `features/sync`: hablar con el servidor

| Archivo | Responsabilidad | Pruebas |
|---|---|---|
| `domain/sync_service.dart` | Envía las pendientes, descarga las clasificaciones y evita dos ejecuciones a la vez | `sync_service_test.dart`, `real_backend_test.dart` |
| `domain/sync_report.dart` | Resultado: completada, fallida o con una dirección inválida | `sync_service_test.dart` |
| `data/sync_api_client.dart` | Peticiones HTTP con 20 segundos de espera. Convierte los fallos de red en errores propios | `sync_api_client_test.dart` |
| `data/sync_api_dtos.dart` | Lee y escribe el JSON y desconfía de lo que llega | `sync_api_client_test.dart` |
| `data/sync_api_exception.dart` | Errores con su mensaje para el usuario | `sync_api_client_test.dart` |

### `features/leaderboard`: clasificación

| Archivo | Responsabilidad | Pruebas |
|---|---|---|
| `domain/leaderboard_*.dart` | Filas y copia descargada de la clasificación | `leaderboard_local_store_test.dart` |
| `domain/provisional_leaderboard.dart` | Combina la clasificación descargada con las vueltas locales | `provisional_leaderboard_test.dart` |
| `data/leaderboard_local_store.dart` | Reemplaza las filas y el `server_time` de un circuito en una sola transacción | `leaderboard_local_store_test.dart` |
| `ui/leaderboard_ui_state.dart`, `ui/leaderboard_controller.dart` | Lee de SQLite, inicia la sincronización y redacta su resultado | `leaderboard_controller_test.dart` |
| `ui/leaderboard_screen.dart` y `ui/widgets/*` | Tabla con las provisionales marcadas, última sincronización y pendientes | `leaderboard_screen_test.dart` |

### `features/settings`: ajustes

| Archivo | Responsabilidad | Pruebas |
|---|---|---|
| `domain/server_url.dart` | Valida la dirección del servidor. En release exige `https://` | `server_url_test.dart` |
| `data/settings_store.dart` | Guarda los ajustes y usa `API_URL` si no hay dirección guardada. Al cambiar de servidor limpia la clasificación descargada | `settings_store_test.dart` |
| `ui/settings_controller.dart` | Guarda y prueba la conexión. Impide cambiar de servidor durante una sincronización | `settings_controller_test.dart` |
| `ui/settings_screen.dart` | Pantalla de ajustes | Celular |

## Modelos y scripts

| Archivo | Responsabilidad |
|---|---|
| `blender/generar_modelos.py` | Define los materiales, exporta `car.glb`, renderiza la imagen fija y verifica el resultado |
| `blender/monoplaza.py` | Construye las piezas del auto: carrocería, halo, alerones, suspensión y ruedas |
| `blender/geometria.py` | Formas curvas reutilizables con las que se arma cada pieza |
| `blender/generar_modelos.ps1` | Busca Blender y ejecuta el script |
| `scripts/smoke_test_backend.ps1` | Prueba de extremo a extremo contra el backend levantado |
| `scripts/verificar_todo.ps1` | Ejecuta todas las comprobaciones que no necesitan la base |
| `scripts/fixtures/` | Plantillas JSON del smoke test |

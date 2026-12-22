# API HTTP

Dirección local: `http://localhost:8080`. No requiere autenticación.

| Método y ruta | Uso |
|---|---|
| `POST /laps` | Registrar una vuelta |
| `POST /sync/batch` | Registrar hasta 200 vueltas |
| `GET /leaderboard` | Clasificación de un circuito |
| `GET /health` | Comprobar que el servidor responde |

Todas las respuestas usan el sobre `{"success": bool, "data": T|null, "error": {"code","message"}|null}`. Los timestamps de salida van en RFC 3339 UTC con milisegundos: `2026-12-21T18:40:12.456Z`.

## POST /laps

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
| `lap_ms` ≤ 40000 o > 600000, UUID nil, identificador inválido, `recorded_at` anterior a 1970, piloto o circuito desconocido | 422 | El código de `LapRejection`: `lap_ms_below_minimum`, `lap_ms_above_maximum`, `nil_lap_id`, `invalid_driver_id`, `invalid_track_id`, `recorded_at_before_epoch`, `unknown_driver`, `unknown_track` |
| Base de datos caída | 503 | `storage_unavailable` (mensaje genérico; el detalle va a `tracing::error!`) |
| Registro corrupto | 500 | `internal_error` |

## POST /sync/batch

Límites: como máximo 200 elementos y 256 KiB por cuerpo. El lote se declara como `laps: Vec<serde_json::Value>` y cada elemento se parsea por separado. Así, un elemento corrupto se rechaza solo y no bloquea a los demás para siempre. En offline-first esto evita que un solo dato malo bloquee el lote entero en cada reintento.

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

## GET /leaderboard

Ejemplo: `/leaderboard?track_id=valle-andino&updated_after=2026-12-21T18:40:12.456123Z`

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
  - parámetros ilegibles → 400 `invalid_query`;
  - falta `track_id` → 400 `missing_track_id`;
  - `updated_after` no está en RFC 3339 → 400 `invalid_updated_after`;
  - circuito desconocido → 404 `track_not_found`;
  - base de datos caída → 503.
- `cursor` es la marca lógica del último cambio del circuito, con microsegundos. El cliente la guarda tal cual y la devuelve en `updated_after`. Si el circuito no tiene vueltas, `cursor` es `null`, `changed` es `true` y `entries` está vacío; el cliente borra su cursor de ese circuito.
- No hace falta paginar: la lista está acotada por el tamaño del catálogo (12 pilotos).

## GET /health

Responde 200 `{"success":true,"data":{"status":"ok"},"error":null}`. Es solo de liveness. La usan el botón "Probar conexión" de la app y el navegador del celular.

## Errores de cualquier ruta

| Caso | Status | `code` |
|---|---|---|
| La ruta no existe | 404 | `route_not_found` |
| La ruta existe, pero no con ese método | 405 | `method_not_allowed` |

## Identificadores válidos

- **Circuitos:** `valle-andino`, `costa-azul`, `bosque-norte`, `desierto-rojo`.
- **Pilotos:** `lucia-ferran`, `tomas-ibarra`, `kenji-morioka`, `amara-nwosu`, `elias-brandt`, `sofia-linares`, `rafael-quintero`, `nadia-volkova`, `matias-oyarzun`, `ingrid-haugland`, `diego-arrieta`, `chloe-marchand`.

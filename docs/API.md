# API HTTP

Dirección local: `http://localhost:8080`. No requiere autenticación.

| Método y ruta | Uso |
|---|---|
| `POST /laps` | Registrar una vuelta |
| `POST /sync/batch` | Registrar entre 1 y 500 vueltas |
| `GET /leaderboard` | Clasificación de un circuito |
| `GET /health` | Comprobar que el servidor responde |

Las respuestas correctas devuelven los datos directamente. Todos los errores usan `{ "error": { "code": "...", "message": "..." } }`. Las fechas van en RFC 3339 y UTC.

Los ejemplos son de Git Bash, macOS o Linux. En PowerShell usa `curl.exe` y guarda el JSON en un archivo: `curl.exe -H "Content-Type: application/json" --data-binary "@vuelta.json" http://localhost:8080/laps`.

## POST /laps

```bash
curl -i -X POST http://localhost:8080/laps \
  -H 'Content-Type: application/json' \
  -d '{"id":"0f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a10","driver_id":"drv-01","track_id":"trk-costa","lap_ms":71234,"recorded_at":"2026-01-01T12:00:00Z"}'
```

```json
{
  "outcome": "created",
  "lap": {
    "id": "0f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a10",
    "driver_id": "drv-01",
    "track_id": "trk-costa",
    "lap_ms": 71234,
    "recorded_at": "2026-01-01T12:00:00.000Z",
    "received_at": "2026-01-01T12:00:05.120Z"
  }
}
```

| Caso | Código HTTP | Respuesta |
|---|---|---|
| Vuelta nueva | 201 | `outcome: "created"` |
| Mismo `id` y mismos datos | 200 | `outcome: "already_registered"`, con el `received_at` original |
| Mismo `id` y datos distintos | 409 | `lap_id_conflict` |
| Incumple una regla | 422 | Código de la tabla siguiente |

| Regla incumplida | `code` |
|---|---|
| `lap_ms` es 40000 o menos | `lap_too_fast` |
| `lap_ms` supera 600000 | `lap_too_slow` |
| Piloto o circuito inexistente | `unknown_driver`, `unknown_track` |
| Identificador mal escrito | `invalid_driver_id`, `invalid_track_id` |
| UUID nulo | `nil_lap_id` |
| `recorded_at` anterior a 1970 | `recorded_at_before_epoch` |

## POST /sync/batch

```bash
curl -i -X POST http://localhost:8080/sync/batch \
  -H 'Content-Type: application/json' \
  -d '{"laps":[
    {"id":"0f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a10","driver_id":"drv-01","track_id":"trk-costa","lap_ms":71234,"recorded_at":"2026-01-01T12:00:00Z"},
    {"id":"1f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a11","driver_id":"drv-02","track_id":"trk-costa","lap_ms":35000,"recorded_at":"2026-01-01T12:01:00Z"}
  ]}'
```

```json
{
  "results": [
    { "id": "0f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a10", "status": "duplicate" },
    { "id": "1f8b6c1e-6a4d-4c2b-9a51-3c1f2d7e9a11", "status": "rejected", "reason": "lap_too_fast" }
  ]
}
```

- `status` es `accepted`, `duplicate` o `rejected`. `reason` solo aparece en los rechazos y usa los códigos de `POST /laps`, incluido `lap_id_conflict`.
- Los resultados mantienen el orden del lote.
- Una vuelta mal formada se rechaza con `invalid_format` y no afecta a las demás. Devuelve el `id` recibido, o `null` si faltaba.
- Lote vacío: 400 `empty_batch`. Más de 500 vueltas: 400 `batch_too_large`.
- Si la base falla a mitad del lote, responde 503. Lo ya guardado vuelve como `duplicate` al reintentar.

## GET /leaderboard

```bash
curl -i 'http://localhost:8080/leaderboard?track_id=trk-costa'
curl -i 'http://localhost:8080/leaderboard?track_id=trk-costa&updated_after=2026-01-01T12:00:00Z'
```

```json
{
  "track_id": "trk-costa",
  "changed": true,
  "server_time": "2026-01-01T12:00:00.000000Z",
  "entries": [
    { "position": 1, "driver_id": "drv-01", "best_lap_ms": 71234, "points": 25 }
  ]
}
```

- Sin `updated_after`, o si hay vueltas con `received_at` posterior, devuelve la clasificación completa.
- Si no hay vueltas nuevas, devuelve `"changed": false` y `entries` vacío.
- `server_time` es la hora del servidor antes de consultar, menos 5 segundos. El cliente la guarda y la envía como siguiente `updated_after`.

| Caso | Código HTTP | `code` |
|---|---|---|
| Falta `track_id` | 400 | `missing_track_id` |
| `updated_after` no es RFC 3339 | 400 | `invalid_updated_after` |
| Parámetros ilegibles | 400 | `invalid_query` |
| Circuito desconocido | 404 | `track_not_found` |

## GET /health

```bash
curl -i http://localhost:8080/health
```

Responde `{"status":"ok"}`. Solo indica que el proceso está vivo.

## Errores generales

| Caso | Código HTTP | `code` |
|---|---|---|
| JSON mal formado, campo faltante o desconocido | 400 | `invalid_body` |
| Falta `Content-Type: application/json` | 415 | `unsupported_media_type` |
| Cuerpo de más de 256 KiB | 413 | `payload_too_large` |
| Ruta inexistente | 404 | `route_not_found` |
| Método no permitido | 405 | `method_not_allowed` |
| Base de datos caída | 503 | `storage_unavailable` |
| Error interno | 500 | `internal_error` |

## Catálogo

- **Circuitos:** `trk-andes`, `trk-costa`, `trk-bosque`.
- **Pilotos:** de `drv-01` a `drv-12`.

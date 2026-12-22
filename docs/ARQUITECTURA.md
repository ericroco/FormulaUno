# Arquitectura

## Visión general

```mermaid
flowchart LR
  subgraph Celular
    UI[Pantallas] --> C[Controllers]
    C --> DB[(SQLite)]
    C --> S[SyncService]
    S --> DB
  end
  S -->|HTTP| P[presentation]
  subgraph Backend
    P --> B[business]
    R[persistence] -->|implementa RaceRepository| B
  end
  R --> PG[(PostgreSQL)]
```

`persistence` apunta a `business` y no al revés. `business` define qué necesita guardar con el trait `RaceRepository`, y `persistence` lo implementa. Eso es inversión de dependencias: las reglas del juego no saben que existe PostgreSQL.

## Capas del backend

| Capa | Responsabilidad | No puede usar |
|---|---|---|
| `presentation` | HTTP: rutas, JSON, códigos de estado | `sqlx`, `persistence` |
| `business` | Reglas del juego | `axum`, `sqlx` |
| `persistence` | SQL y transacciones | `axum`, `presentation` |

`main.rs`, `startup.rs` y `config.rs` quedan fuera de las capas: son el único lugar que las conoce a todas y las conecta.

El test `backend/tests/layer_boundaries.rs` lee el código fuente y falla si una capa menciona algo prohibido.

**Por qué un solo crate.** El workspace de la raíz tiene un único miembro, `backend`. Un crate por capa haría que el compilador impidiera los cruces, a cambio de más archivos de configuración. Para este tamaño alcanza con el test.

**Por qué genéricos y no `dyn`.** `RaceService<R: RaceRepository>` usa funciones asíncronas nativas en el trait, que no admiten `dyn` sin un crate adicional. Las pruebas pasan un repositorio en memoria en lugar del de PostgreSQL.

## Dónde vive cada regla y por qué

| Regla | Capa | Motivo |
|---|---|---|
| JSON, tipos, UUID y fechas bien escritos | presentation | Es el formato del transporte, no una regla del juego |
| Máximo 256 KiB por petición y de 1 a 500 vueltas por lote | presentation | Protege los recursos del servidor |
| Códigos HTTP y formato `error.code` / `error.message` | presentation | Es vocabulario del protocolo |
| Rechazar un elemento mal formado sin perder el resto del lote | presentation | Es un problema de formato |
| `lap_ms` mayor que 40000 y hasta 600000 | business | Regla anti-trampa; no depende de cómo llegó el dato |
| UUID no nulo; piloto y circuito existentes | business | Invariantes del dominio; las claves foráneas son una red de seguridad |
| `recorded_at` desde 1970 y normalizado a milisegundos | business | Define qué es "el mismo contenido" y descarta fechas que la base no puede guardar |
| Mismo UUID: ¿reintento o conflicto? | business decide, persistence lo hace atómico | El significado es del negocio; evitar la carrera es de la base |
| Mejor vuelta, orden y desempates | business | Regla de la clasificación |
| Puntos 25, 18, 15, 12, 10, 8, 6, 4, 2 y 1 | business | Regla de puntuación; del puesto 11 en adelante son 0 |
| Margen de 5 segundos de `server_time` y decisión de enviar o no la clasificación | business | Semántica de la sincronización |
| `received_at` y hora actual | persistence | El reloj del servidor es el único confiable |
| Claves, índices y `lap_ms > 0` | persistence | Integridad de los datos |
| `pending`, `synced` y `rejected` | app, datos | Estado de la copia local |
| Tiempo aleatorio entre 60000 y 95000 ms | app, simulador | Simulación; no copia la regla del servidor |
| Clasificación provisional | app, dominio de `leaderboard` | Tiene que funcionar sin red |

La app **no** valida el mínimo de 40000 ms: el servidor es la única autoridad. Sí repite el orden y los puntos para mostrar una clasificación sin red, pero la marca como provisional y la reemplaza por la del servidor al sincronizar.

### Desempates

Con el mismo tiempo gana la vuelta con el `recorded_at` más antiguo. Si también coincide, decide el `id`. Así el resultado es siempre el mismo.

## Idempotencia

El celular crea el UUID de cada vuelta. Si se pierde la respuesta del servidor, puede reenviarla sin duplicarla.

```mermaid
sequenceDiagram
  participant A as App
  participant S as Servidor
  A->>S: vuelta X
  S->>S: la guarda
  S--xA: la respuesta se pierde
  A->>S: vuelta X otra vez
  S-->>A: ya registrada, con los datos originales
  A->>S: UUID de X con otro tiempo
  S-->>A: conflicto
```

`INSERT ... ON CONFLICT (id) DO NOTHING` garantiza una sola fila aunque lleguen dos peticiones a la vez. Si no insertó nada, `business` compara el contenido y distingue el reintento del conflicto.

## Funcionamiento sin red

```mermaid
sequenceDiagram
  participant U as Usuario
  participant L as SQLite
  participant S as Servidor
  U->>L: registra una vuelta (pending)
  Note over U,L: funciona en modo avión
  U->>L: pulsa Sincronizar
  L->>S: envía las pendientes en lotes de 500
  S-->>L: accepted, duplicate o rejected por vuelta
  L->>S: pide la clasificación con su server_time
  S-->>L: clasificación completa o "sin cambios"
```

- Las pantallas leen solo de SQLite, nunca directamente de la red.
- Cada lote se aplica en una transacción. Si la red se corta, lo confirmado queda como `synced` y el resto sigue `pending`.
- Un fallo del servidor (5xx) nunca marca una vuelta como `rejected`. Ese estado es definitivo y se reserva para los rechazos por reglas.
- Dos pulsaciones de **Sincronizar** comparten la misma ejecución.
- Al cambiar de servidor se borran la clasificación descargada y su `server_time`. Las vueltas pendientes se conservan.

## `server_time` y `updated_after`

Antes de consultar, el servidor toma su hora, le resta 5 segundos y la devuelve como `server_time`. El celular la guarda junto con la clasificación, en la misma transacción, y la envía como `updated_after` la próxima vez.

El margen cubre las vueltas que estaban a medio guardar durante la consulta: su `received_at` es anterior, pero todavía no eran visibles. A cambio, una consulta hecha justo después de recibir una vuelta puede descargar otra vez la misma clasificación, lo que no causa ningún daño. Una inserción que tardara más de 5 segundos en confirmarse sí podría quedar fuera hasta la siguiente vuelta del circuito.

No se usa el reloj del celular porque puede estar mal.

## Modelo de datos

| PostgreSQL | Contenido |
|---|---|
| `drivers` | 12 pilotos ficticios |
| `tracks` | 3 circuitos |
| `laps` | Vueltas aceptadas, con el UUID como clave primaria |

| SQLite | Contenido |
|---|---|
| `laps` | Vueltas del celular, con su estado y el motivo de rechazo |
| `leaderboard_entries` | Última clasificación descargada |
| `track_sync_state` | `server_time` y hora de sincronización por circuito |
| `app_settings` | Dirección del servidor y modo demostración |

## El modelo 3D

`model_viewer_plus` muestra `car.glb` en un WebView, con un servidor interno en `127.0.0.1` y sin descargar nada. Mientras carga se ve una imagen fija. Si el archivo falta, el visor falla o tarda más de 20 segundos, queda la imagen. La carrera no depende del visor.

## HTTP sin cifrar

- **La app** acepta `http://` solo en desarrollo (debug y profile). `ServerUrl.parse` lo rechaza en release.
- **Android** permite texto plano en release únicamente hacia `127.0.0.1`, que es lo que necesita el visor 3D.
- **iOS** permite solo redes locales, con `NSAllowsLocalNetworking`.

## Compromisos aceptados

- **Sin autenticación, y con HTTP sin cifrar en desarrollo.** Es un proyecto académico para una red local de confianza. En producción harían falta HTTPS y usuarios.
- **Sin límite de peticiones por IP.** Detrás de Docker Desktop todos los clientes llegan con la misma IP, así que se limitan el tamaño del cuerpo y del lote.
- **Sin tiempo máximo por petición HTTP.** Hay 10 segundos de espera para obtener una conexión a la base y 20 en el cliente móvil, pero un cliente malicioso podría mantener conexiones abiertas.
- **La clasificación lee todas las vueltas del circuito.** Permite que la regla completa esté en `business`. Con muchos datos convendría que SQL devolviera solo la mejor vuelta de cada piloto.
- **El backend usa el usuario administrador de su PostgreSQL.** Es el que crea la imagen oficial. En producción tendría un rol con menos permisos. La base solo se publica en `127.0.0.1`.
- **Catálogo repetido en la app.** Permite usarla sin red desde el primer arranque. Los identificadores deben coincidir con los de la migración.
- **APK firmado con la clave de depuración.** Sirve para instalarlo a mano, no para publicarlo en una tienda.

# Formula Uno: informe técnico

## 1. Descripción

Formula Uno es un sistema de simulación de vueltas de Fórmula 1 compuesto por una aplicación móvil Android y un servidor. Las vueltas se registran en el celular aunque no haya conexión. Al sincronizar, el servidor las valida, calcula la clasificación de cada circuito y asigna los puntos.

**Problema que resuelve.** En una red inestable, un envío puede fallar o repetirse. El diseño evita que una vuelta se pierda o se registre dos veces.

**Alcance:**

- Simulación de vueltas con 12 pilotos ficticios y 3 circuitos.
- Almacenamiento local y funcionamiento sin red.
- Sincronización por lotes con resultado individual por vuelta.
- Clasificación provisional en el celular y clasificación oficial en el servidor.
- Visualización de un monoplaza en 3D sin conexión.

## 2. Tecnologías

| Componente | Tecnología | Función |
|---|---|---|
| Aplicación móvil | Flutter y Dart | Interfaz, simulación y sincronización |
| Base de datos local | SQLite (`sqflite`) | Vueltas, clasificación descargada y ajustes |
| Servidor | Rust, con `axum` y `tokio` | API HTTP y reglas del juego |
| Acceso a datos | `sqlx` | Consultas parametrizadas y migraciones |
| Base de datos central | PostgreSQL 17 | Catálogo y vueltas aceptadas |
| Despliegue | Docker Compose | Ejecución del servidor y PostgreSQL |
| Modelo 3D | Blender y `model_viewer_plus` | Generación y visualización del monoplaza |

## 3. Arquitectura general

```
CELULAR                                 SERVIDOR (Docker)

Pantallas                               presentation   HTTP y JSON
    |                                        |
Controladores                           business       reglas del juego
    |                                        ^
SQLite <--> SyncService  -- HTTP -->    persistence    SQL
                                             |
                                        PostgreSQL
```

El sistema sigue un enfoque *offline-first*: las pantallas leen siempre de SQLite y nunca directamente de la red. La conexión solo es necesaria para sincronizar.

## 4. Arquitectura del servidor

El servidor se divide en tres capas.

| Capa | Responsabilidad | Dependencias prohibidas |
|---|---|---|
| `presentation` | Rutas, formato JSON y códigos HTTP | `sqlx`, `persistence` |
| `business` | Validación, clasificación y puntos | `axum`, `sqlx` |
| `persistence` | Consultas SQL | `axum`, `presentation` |

**Inversión de dependencias.** La capa `business` define la interfaz `RaceRepository` con las operaciones de almacenamiento que necesita, y `persistence` la implementa. Por eso las reglas no dependen de PostgreSQL y se pueden probar con un repositorio en memoria.

**Control de las fronteras.** La prueba `layer_boundaries.rs` analiza el código fuente y falla si una capa usa una dependencia prohibida.

## 5. Arquitectura de la aplicación

El código se organiza por funcionalidad:

| Módulo | Contenido |
|---|---|
| `race` | Simulación, cronómetro y registro de vueltas |
| `leaderboard` | Clasificación oficial y provisional |
| `sync` | Comunicación con el servidor |
| `settings` | Dirección del servidor y modo demostración |

Según lo que necesite, cada módulo separa `ui` (pantallas y controladores), `domain` (modelos y lógica) y `data` (SQLite o HTTP).

## 6. Flujo de una vuelta

1. Se eligen el piloto y el circuito, y se inicia la vuelta.
2. Se genera un tiempo aleatorio entre 60 000 y 95 000 ms, que se reproduce en unos 8 segundos.
3. Al terminar, la vuelta se guarda en SQLite con un UUID propio y el estado `pending`.
4. La clasificación la incluye como provisional.
5. Al sincronizar, las vueltas pendientes se envían en lotes de hasta 500.
6. El servidor responde por cada una: `accepted`, `duplicate` o `rejected`.
7. Las aceptadas y las duplicadas pasan a `synced`; las rechazadas quedan como `rejected`, con su motivo.
8. Se descarga la clasificación oficial, que reemplaza a la provisional.

Si la red se interrumpe, los lotes ya confirmados se conservan y el resto sigue pendiente para el próximo intento.

## 7. Reglas de negocio

| Regla | Detalle |
|---|---|
| Tiempo válido | Mayor que 40 000 ms y hasta 600 000 ms |
| Identidad | UUID no nulo, y piloto y circuito existentes en el catálogo |
| Fecha | A partir de 1970, normalizada a milisegundos |
| Clasificación | Se toma la mejor vuelta de cada piloto en el circuito |
| Desempate | Primero la fecha de registro más antigua y luego el UUID |
| Puntos | 25, 18, 15, 12, 10, 8, 6, 4, 2 y 1; desde el puesto 11, 0 |

El límite de 40 000 ms funciona como control antitrampas. Se aplica solo en el servidor, que es la única autoridad sobre los resultados.

## 8. Decisiones de diseño

### 8.1 Idempotencia

El UUID se crea en el celular y es la clave primaria en PostgreSQL. La inserción usa `ON CONFLICT (id) DO NOTHING`, lo que garantiza una sola fila aunque lleguen dos peticiones iguales a la vez.

| Situación | Resultado |
|---|---|
| UUID nuevo | La vuelta se registra |
| Mismo UUID y mismos datos | Se trata como reintento y no se duplica |
| Mismo UUID y datos distintos | Se rechaza por conflicto |

### 8.2 Fallos y rechazos

Un rechazo por reglas es definitivo. Un fallo del servidor o de la red es temporal: la vuelta sigue pendiente. Esta separación evita descartar vueltas válidas por un error técnico.

### 8.3 Hora del servidor

El reloj del celular puede ser incorrecto, por lo que la sincronización usa la hora del servidor. Cada consulta devuelve `server_time`, que se envía en la siguiente como `updated_after`. Si no hay vueltas nuevas, la respuesta no repite la clasificación. Se restan 5 segundos a esa hora para no omitir las vueltas que se estaban guardando durante la consulta.

### 8.4 Clasificación provisional

El orden y los puntos también se calculan en la aplicación para mostrar resultados sin red. Las posiciones basadas en vueltas sin confirmar se marcan como provisionales.

## 9. API HTTP

| Método y ruta | Función |
|---|---|
| `POST /laps` | Registrar una vuelta |
| `POST /sync/batch` | Registrar entre 1 y 500 vueltas |
| `GET /leaderboard?track_id=...` | Consultar la clasificación de un circuito |
| `GET /health` | Comprobar que el servidor responde |

| Código | Significado |
|---|---|
| 201 / 200 | Vuelta creada / ya registrada |
| 400 | Petición mal formada |
| 404 | Circuito o ruta inexistente |
| 409 | UUID repetido con datos distintos |
| 422 | Incumplimiento de una regla |
| 503 | Base de datos no disponible |

En `/sync/batch`, los rechazos se informan por vuelta dentro de una respuesta 200 y no afectan al resto del lote.

## 10. Modelo de datos

**PostgreSQL**

| Tabla | Contenido |
|---|---|
| `drivers` | Pilotos: nombre, equipo y número |
| `tracks` | Circuitos |
| `laps` | Vueltas aceptadas, con claves foráneas a piloto y circuito |

**SQLite**

| Tabla | Contenido |
|---|---|
| `laps` | Vueltas locales, con su estado y el motivo de rechazo |
| `leaderboard_entries` | Última clasificación descargada |
| `track_sync_state` | Última sincronización de cada circuito |
| `app_settings` | Ajustes de la aplicación |

## 11. Pruebas

| Grupo | Cantidad | Resultado |
|---|---|---|
| Servidor: reglas, HTTP, configuración y fronteras | 89 | Aprobadas el 22/12/2026 |
| Aplicación: datos, sincronización e interfaz | 73 | Aprobadas el 22/12/2026 |
| Integración con PostgreSQL | 7 | Requieren Docker; no incluidas en esa ejecución |
| Aplicación con servidor real | 1 | Requiere Docker; no incluida en esa ejecución |

Se cubren, entre otros casos, los límites exactos de tiempo, los empates, los reintentos, los cortes de red durante la sincronización y la conservación de las vueltas al reiniciar.

## 12. Ejecución

Requisitos: Docker Desktop, Flutter y Android SDK. Comandos de PowerShell desde la raíz del proyecto:

```powershell
Copy-Item .env.example .env
docker compose up --build -d
curl.exe http://localhost:8080/health
cd mobile
flutter run --dart-define=API_URL=http://<IP-de-la-PC>:8080
```

Antes de levantar los servicios se debe definir `POSTGRES_PASSWORD` en `.env`. El celular y la computadora deben estar en la misma red.

## 13. Limitaciones y mejoras

| Limitación actual | Mejora propuesta |
|---|---|
| Sin autenticación de usuarios | Incorporar cuentas y control de acceso |
| HTTP sin cifrar en desarrollo | Desplegar con HTTPS; la versión release ya lo exige |
| Tiempo de vuelta aleatorio, sin física ni influencia del piloto | Incorporar variables de piloto, auto y circuito |
| Circuitos representados solo por su nombre | Dibujar el trazado y el avance del auto |
| La clasificación lee todas las vueltas del circuito | Calcular en SQL la mejor vuelta por piloto |
| Versión para iOS configurada, pero sin compilar | Compilar y probar en macOS |
| Lista de comprobación en un teléfono físico pendiente | Completar la lista de `docs/PRUEBAS.md` |

## 14. Conclusión

El sistema permite registrar vueltas sin conexión y sincronizarlas sin pérdidas ni duplicados causados por fallos de red. La separación en capas mantiene las reglas del juego independientes del protocolo HTTP y de la base de datos, lo que facilita probarlas y modificarlas.

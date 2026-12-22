# Formula Uno

App Android que simula vueltas de Fórmula 1 y las guarda en el celular aunque no haya red. Al sincronizar, un backend en Rust valida las vueltas, arma la clasificación de cada circuito y reparte los puntos.

> **El código no lleva comentarios por convención del equipo.** Por qué cada regla vive en su capa se explica en [docs/ARQUITECTURA.md](docs/ARQUITECTURA.md), y qué hace cada archivo en [docs/GUIA_DEL_CODIGO.md](docs/GUIA_DEL_CODIGO.md).

| Documento | Contenido |
|---|---|
| [docs/ARQUITECTURA.md](docs/ARQUITECTURA.md) | Capas, reglas de negocio, funcionamiento sin red e idempotencia |
| [docs/API.md](docs/API.md) | Contrato HTTP con un ejemplo de `curl` por endpoint |
| [docs/GUIA_DEL_CODIGO.md](docs/GUIA_DEL_CODIGO.md) | Qué hace cada archivo y qué pruebas lo cubren |
| [docs/PRUEBAS.md](docs/PRUEBAS.md) | Pruebas automáticas, cobertura y lista de comprobación en el celular |
| [docs/PLAN.md](docs/PLAN.md) | Plan original y decisiones de diseño |

## Requisitos

- Docker Desktop abierto, para el backend y PostgreSQL.
- Rust, para compilar y probar el backend fuera de Docker.
- Flutter y el Android SDK, para compilar la app.
- Blender, solo para regenerar el modelo 3D.

## Estructura

```
Cargo.toml            workspace, con backend como miembro
docker-compose.yml    PostgreSQL y backend
backend/
  src/
    main.rs           solo conecta las capas
    presentation/     rutas, JSON y códigos HTTP
    business/         reglas del juego y trait RaceRepository
    persistence/      PgRaceRepository
  migrations/         tablas y catálogo
  tests/              fronteras entre capas y PostgreSQL
mobile/
  assets/             car.glb e imagen fija
  lib/
    app/              conexión de dependencias
    core/             catálogo, SQLite y API_URL
    features/         race, leaderboard, sync y settings
  test/
blender/              genera car.glb y la imagen fija
scripts/              verificación completa y smoke test
docs/
```

Todos los comandos de esta guía son de PowerShell y se ejecutan desde la raíz del proyecto.

## 1. Levantar el backend

```powershell
Copy-Item .env.example .env
```

Cambia `POSTGRES_PASSWORD` en `.env`. Usa solo letras y números: la clave va dentro de una URL. Si ya tienes un `.env`, omite este paso.

```powershell
docker compose up --build -d
docker compose ps
curl.exe http://localhost:8080/health
```

La última orden debe responder `{"status":"ok"}`.

- Ver los registros: `docker compose logs -f backend`
- Apagar todo sin borrar datos: `docker compose down`

## 2. Conectar el celular

1. Conecta la PC y el celular a la misma Wi-Fi.
2. Busca la "Dirección IPv4" del adaptador Wi-Fi con `ipconfig`.
3. Abre `http://<IP-de-la-PC>:8080/health` en el navegador del celular.

Si no carga, abre el puerto en una PowerShell **como administrador**:

```powershell
New-NetFirewallRule -DisplayName "FormulaUno 8080" -Direction Inbound -Protocol TCP -LocalPort 8080 -Action Allow -Profile Private
```

La regla solo vale si Windows trata la red como privada. Para cambiarla:

```powershell
Get-NetConnectionProfile
Set-NetConnectionProfile -InterfaceAlias "Wi-Fi" -NetworkCategory Private
```

**Hazlo solo en la red de tu casa o en el hotspot del celular.** El backend no tiene autenticación: en una red compartida, cualquiera podría enviarle vueltas. En la universidad usa el hotspot, que además evita el bloqueo entre dispositivos de esas redes. Al terminar, ejecuta `docker compose down`.

## 3. Instalar la app

La dirección del backend se fija al compilar con `API_URL`:

| Dónde corre la app | `API_URL` |
|---|---|
| Emulador de Android | No hace falta: por defecto es `http://10.0.2.2:8080` |
| Simulador de iOS (requiere macOS) | `http://localhost:8080` |
| Teléfono físico | `http://<IP-de-la-PC>:8080` |

Para ejecutarla en un dispositivo conectado:

```powershell
cd mobile
flutter pub get
flutter run --dart-define=API_URL=http://<IP-de-la-PC>:8080
```

Para generar un APK de desarrollo:

```powershell
flutter build apk --profile --dart-define=API_URL=http://<IP-de-la-PC>:8080
```

Queda en `mobile\build\app\outputs\flutter-apk\app-profile.apk`. Usa `--profile` y no `--release`: **la versión release solo acepta `https://`**, porque HTTP sin cifrar se permite únicamente en desarrollo.

`FormulaUno-v0.1.0.apk`, en la raíz e ignorado por git, es un APK de desarrollo con la dirección por defecto. En un teléfono, escribe la dirección de la PC en **Ajustes** y pulsa **Guardar**. Lo guardado en Ajustes tiene prioridad sobre `API_URL`.

## 4. Demostración sin red

1. Activa el modo avión y abre la app: el monoplaza en 3D carga igual.
2. En **Carrera**, elige piloto y circuito y pulsa **Iniciar vuelta**. Dura unos 8 segundos y se guarda sola al terminar. Repite tres veces.
3. En **Clasificación**, las vueltas aparecen marcadas como provisionales.
4. Cierra la app a la fuerza y vuelve a abrirla: siguen ahí.
5. Pulsa **Sincronizar** sin red: aparece un aviso y no se pierde nada.
6. Quita el modo avión y sincroniza: dejan de ser provisionales.
7. Para mostrar un rechazo, activa en **Ajustes** el modo demostración, registra la vuelta corrupta de 35000 ms y sincroniza.

La lista completa está en [docs/PRUEBAS.md](docs/PRUEBAS.md).

## Probar la API a mano

```powershell
.\scripts\smoke_test_backend.ps1
curl.exe "http://localhost:8080/leaderboard?track_id=trk-andes"
```

Hay un ejemplo de `curl` por endpoint en [docs/API.md](docs/API.md). El smoke test guarda vueltas de prueba en la base local. Se usa `curl.exe` y no `curl` porque en PowerShell 5.1 `curl` es otro comando.

Para empezar una demostración con la base vacía, borra también el volumen. **Esto elimina todas las vueltas del servidor:**

```powershell
docker compose down -v
docker compose up -d
```

Después de vaciar la base, borra los datos de la app o reinstálala, para que no conserve la clasificación anterior.

## Pruebas

```powershell
.\scripts\verificar_todo.ps1
```

También por separado, desde la raíz: `cargo test`, `cargo clippy --all-targets -- -D warnings` y, dentro de `mobile`, `flutter analyze` y `flutter test`. Ninguna necesita PostgreSQL.

El script ejecuta formato, clippy y pruebas de Rust, y análisis y pruebas de Flutter. Se detiene en el primer error. Si Windows bloquea el script, usa `powershell -ExecutionPolicy Bypass -File .\scripts\verificar_todo.ps1`.

## Regenerar el modelo 3D

```powershell
.\blender\generar_modelos.ps1
```

Crea `mobile/assets/models/car.glb` y la imagen fija de respaldo.

## Problemas comunes

| Síntoma | Solución |
|---|---|
| `docker compose` no conecta | Abre Docker Desktop y espera a que termine de iniciar |
| El celular no abre `/health` | Revisa el firewall y que la red sea privada, o usa el hotspot |
| Antes conectaba y ahora no | La IP de la PC cambió: búscala de nuevo y actualízala en Ajustes |
| El puerto 8080 está ocupado | Cambia `BACKEND_PORT` en `.env` y usa ese puerto en la app. Windows también puede reservarlo: `netsh interface ipv4 show excludedportrange protocol=tcp` |
| Se ve la imagen fija y no el modelo 3D | Actualiza Android System WebView. Las vueltas se registran igual |
| "Esta versión solo acepta https://" | Es una versión release: instala la de desarrollo |
| Android no deja actualizar la app | Desinstala la versión anterior: está firmada con otra clave. Se pierden las vueltas sin sincronizar |

## Decisiones que la especificación dejaba abiertas

- **Código sin comentarios.** Las razones de cada regla están en los documentos.
- **Tiempo máximo de 600000 ms.** Descarta valores absurdos con el código `lap_too_slow`.
- **Datos mal formados.** Un JSON inválido responde 400; el 422 se reserva para las reglas. Dentro de un lote se rechaza solo la vuelta afectada.
- **Lote vacío o de más de 500 vueltas.** Responde 400.
- **Circuito desconocido en `/leaderboard`.** Responde 404.
- **Clasificación provisional.** La app aplica el mismo orden y los mismos puntos que el servidor. A igual tiempo, una vuelta confirmada va antes que una provisional.
- **Vueltas confirmadas sin descargar.** Si se suben pero falla la descarga de la clasificación, siguen como provisionales hasta la próxima sincronización.
- **Si falla el guardado al terminar la vuelta,** el botón **Registrar vuelta** permite reintentarlo.
- **Pantalla de Ajustes.** Permite cambiar de servidor sin recompilar.
- **Carpeta `ios/`.** Está generada y configurada, pero no se ha compilado: hace falta un Mac.

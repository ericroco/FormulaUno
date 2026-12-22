# Formula Uno

App Android que simula vueltas de Fórmula 1 y las guarda en el celular aunque no haya red. Al sincronizar, un backend en Rust valida las vueltas, arma la clasificación de cada circuito y reparte los puntos.

> **El código no lleva comentarios por convención del equipo.** La explicación de cada regla y de cada archivo está en [docs/ARQUITECTURA.md](docs/ARQUITECTURA.md) y [docs/GUIA_DEL_CODIGO.md](docs/GUIA_DEL_CODIGO.md).

| Documento | Contenido |
|---|---|
| [docs/ARQUITECTURA.md](docs/ARQUITECTURA.md) | Capas, reglas de negocio, funcionamiento sin red e idempotencia |
| [docs/API.md](docs/API.md) | Contrato HTTP con ejemplos y códigos de error |
| [docs/GUIA_DEL_CODIGO.md](docs/GUIA_DEL_CODIGO.md) | Qué hace cada archivo y qué pruebas lo cubren |
| [docs/PRUEBAS.md](docs/PRUEBAS.md) | Pruebas automáticas, cobertura y lista de comprobación en el celular |
| [docs/PLAN.md](docs/PLAN.md) | Plan original y decisiones de diseño |

## Requisitos

- Docker Desktop abierto, para el backend y PostgreSQL.
- Rust, para compilar y probar el backend fuera de Docker.
- Flutter y el Android SDK, para compilar la app.
- Blender, solo para regenerar los modelos 3D.

## Estructura

```
backend/   API en Rust: presentation, business y persistence
mobile/    app Flutter para Android
blender/   script que genera los modelos 3D
scripts/   verificación completa y smoke test del backend
docs/      documentación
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

La última orden debe responder `{"success":true,"data":{"status":"ok"},"error":null}`.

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

```powershell
cd mobile
flutter pub get
flutter build apk --release
cd ..
```

El APK queda en `mobile\build\app\outputs\flutter-apk\app-release.apk`. La copia para entregar se llama `FormulaUno-v0.1.0.apk`, está en la raíz y git la ignora.

Copia el archivo al celular y ábrelo, aceptando "Instalar apps desconocidas". Si tienes la depuración USB activada:

```powershell
adb install -r FormulaUno-v0.1.0.apk
```

En la app, entra a **Ajustes**, escribe `http://<IP-de-la-PC>:8080`, pulsa **Probar conexión** y después **Guardar**.

## 4. Demostración sin red

1. Activa el modo avión y abre la app: la escena 3D carga igual.
2. En **Carrera**, elige piloto y circuito, pulsa **Iniciar** y, cuando el auto cruce la meta, **Registrar vuelta**. Repite tres veces.
3. Cierra la app a la fuerza y vuelve a abrirla: las tres vueltas siguen pendientes.
4. En **Clasificación**, pulsa **Sincronizar** sin red: aparece un aviso y no se pierde nada.
5. Quita el modo avión y sincroniza: las vueltas suben y aparecen las posiciones y los puntos.
6. Para mostrar un rechazo, activa en **Ajustes** el modo demostración, registra la vuelta corrupta de 35000 ms y sincroniza: queda como rechazada con el motivo del servidor.

La lista completa está en [docs/PRUEBAS.md](docs/PRUEBAS.md).

## Probar la API a mano

```powershell
.\scripts\smoke_test_backend.ps1
curl.exe "http://localhost:8080/leaderboard?track_id=valle-andino"
```

El smoke test guarda vueltas de prueba en la base local. Se usa `curl.exe` y no `curl` porque en PowerShell 5.1 `curl` es otro comando.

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

Ejecuta formato, clippy y pruebas de Rust, y análisis y pruebas de Flutter. Se detiene en el primer error. Si Windows bloquea el script, usa `powershell -ExecutionPolicy Bypass -File .\scripts\verificar_todo.ps1`.

## Regenerar los modelos 3D

```powershell
.\blender\generar_modelos.ps1
```

## Problemas comunes

| Síntoma | Solución |
|---|---|
| `docker compose` no conecta | Abre Docker Desktop y espera a que termine de iniciar |
| El celular no abre `/health` | Revisa el firewall y que la red sea privada, o usa el hotspot |
| Antes conectaba y ahora no | La IP de la PC cambió: búscala de nuevo y actualízala en Ajustes |
| El puerto 8080 está ocupado | Cambia `BACKEND_PORT` en `.env` y usa ese puerto en la app. Windows también puede reservarlo: `netsh interface ipv4 show excludedportrange protocol=tcp` |
| "No se pudo cargar la escena 3D" | Pulsa **Reintentar**. Si sigue igual, actualiza Android System WebView |
| "No se pudo conectar" con `https://` | El backend usa `http://` |
| Android no deja actualizar la app | Desinstala la versión anterior: está firmada con otra clave. Se pierden las vueltas sin sincronizar |

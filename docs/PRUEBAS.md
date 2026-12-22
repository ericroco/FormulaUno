# Pruebas

## Automáticas

| Grupo | Cantidad | Necesita | Comando |
|---|---|---|---|
| Backend | 100 | Nada | `cargo test --manifest-path backend/Cargo.toml` |
| PostgreSQL | 8 | Docker | Ver abajo |
| App | 68 | Nada | `flutter test` dentro de `mobile` |
| Smoke test | 8 pasos | Docker | `.\scripts\smoke_test_backend.ps1` |

`.\scripts\verificar_todo.ps1` ejecuta formato, clippy, análisis y las pruebas que no necesitan Docker.

Para las pruebas de PostgreSQL, reemplaza `<clave>` por la de tu `.env`:

```powershell
$env:DATABASE_URL = "postgres://formula_uno:<clave>@127.0.0.1:5434/formula_uno"
cargo test --manifest-path backend/Cargo.toml -- --ignored
```

Cada una crea su propia base temporal y no toca las vueltas guardadas. El smoke test sí agrega vueltas a la base local.

## Qué se comprueba

**Reglas del juego.** Límites exactos de 40000 y 600000 ms, UUID nulo, pilotos y circuitos desconocidos, fechas anteriores a 1970, orden, desempates y puntos con doce pilotos.

**Idempotencia.** Reintento idéntico, mismo UUID con otro contenido, repetidos dentro de un lote y envíos simultáneos.

**HTTP.** Códigos 200, 201, 400, 404, 405, 409, 413, 415, 422 y 503, y que un elemento inválido no afecte al resto del lote.

**PostgreSQL.** Migraciones, inserciones simultáneas, y que el cursor avance aunque el reloj retroceda.

**Fronteras.** Que `business` no use `axum` ni `sqlx`, y que las otras capas no se crucen.

**App.** Vueltas que sobreviven al reinicio, cortes de red a mitad de la sincronización, doble toque, cambio de servidor, `https://` por error, fallos de SQLite y fallos de la escena 3D.

## Cobertura

Medida por líneas el 22 de diciembre de 2026. La meta es 80 %.

| Parte | Resultado |
|---|---|
| Backend, `business` | Entre 93 % y 100 % por archivo |
| Backend, `presentation` | Entre 81 % y 100 % por archivo |
| Backend completo | 74 %, sin contar las pruebas de PostgreSQL |
| App, dominio y datos | 88 % |

El total del backend baja porque `persistence`, `startup.rs` y `main.rs` solo se ejecutan con Docker: los cubren las pruebas de PostgreSQL y el smoke test. La cobertura de la app se midió antes de las últimas correcciones, que agregaron nueve pruebas.

```powershell
rustup component add llvm-tools-preview
cargo install cargo-llvm-cov
cargo llvm-cov --manifest-path backend/Cargo.toml --summary-only
cd mobile
flutter test --coverage
```

Flutter deja su resultado en `mobile/coverage/lcov.info`.

## Lista de comprobación en el celular

Las pruebas automáticas reemplazan el visor 3D por uno simulado, así que esta lista es la única que confirma que la escena se ve en un teléfono real. **Está pendiente de ejecutar.**

- [ ] 1. Abrir `http://<IP-de-la-PC>:8080/health` en el navegador del celular.
- [ ] 2. En Ajustes, escribir la dirección, probar la conexión y guardar.
- [ ] 3. Activar el modo avión, con la Wi-Fi apagada, y abrir la app desde cero: la escena 3D carga.
- [ ] 4. Pulsar Iniciar apenas se abre la app: la vuelta corre y el auto se mueve al cargar el modelo.
- [ ] 5. Registrar tres vueltas: el contador marca 3.
- [ ] 6. Cerrar la app a la fuerza y abrirla: siguen las tres pendientes.
- [ ] 7. Pulsar Sincronizar sin red: aparece el aviso y siguen pendientes.
- [ ] 8. Volver a conectar y sincronizar: pasan a sincronizadas y aparecen los puntos.
- [ ] 9. Sincronizar otra vez: avisa que no había vueltas pendientes.
- [ ] 10. Ejecutar el smoke test en la PC y sincronizar: aparecen sus vueltas en Circuito Valle Andino.
- [ ] 11. Activar el modo demostración, registrar la vuelta corrupta y sincronizar: queda rechazada con su motivo.
- [ ] 12. Dejar la app en segundo plano unos minutos y volver: la escena 3D sigue visible o se recupera con Reintentar.

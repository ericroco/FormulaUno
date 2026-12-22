# Pruebas

## Automáticas

| Grupo | Cantidad | Necesita | Comando |
|---|---|---|---|
| Backend | 89 | Nada | `cargo test` |
| PostgreSQL | 7 | Docker | Ver abajo |
| App | 73 | Nada | `flutter test` dentro de `mobile` |
| App con backend real | 1 | Docker | Ver abajo |
| Smoke test | 8 pasos | Docker | `.\scripts\smoke_test_backend.ps1` |

`.\scripts\verificar_todo.ps1` ejecuta formato, clippy, análisis y las pruebas que no necesitan Docker.

Para las pruebas de PostgreSQL, reemplaza `<clave>` por la de tu `.env`:

```powershell
$env:DATABASE_URL = "postgres://formula_uno:<clave>@127.0.0.1:5434/formula_uno"
cargo test -- --ignored
```

Para probar la app contra el backend levantado:

```powershell
cd mobile
flutter test test/features/sync/real_backend_test.dart --dart-define=E2E_API_URL=http://127.0.0.1:8080
```

Cada prueba de PostgreSQL crea su propia base temporal y no toca las vueltas guardadas. El smoke test y la prueba con backend real sí agregan vueltas a la base local.

## Qué se comprueba

**Reglas del juego.** Límites exactos de 40000 y 600000 ms, UUID nulo, pilotos y circuitos desconocidos, fechas anteriores a 1970, orden, desempates y puntos con doce pilotos.

**Idempotencia.** Reintento idéntico, mismo UUID con otro contenido, repetidos dentro de un lote y envíos simultáneos.

**HTTP.** Códigos 200, 201, 400, 404, 405, 409, 413, 415, 422 y 503, y que un elemento inválido no afecte al resto del lote.

**PostgreSQL.** Migraciones, inserciones simultáneas, el mismo lote enviado dos veces y detección de vueltas nuevas.

**Fronteras.** Que `business` no use `axum` ni `sqlx`, y que las otras capas no se crucen.

**App.** Vueltas que sobreviven al reinicio, cortes de red a mitad de la sincronización, doble toque, cambio de servidor, `https://` por error, fallos de SQLite, clasificación provisional y modelo 3D ausente o que no carga.

## Cobertura

La meta es 80 %. Para medirla:

```powershell
rustup component add llvm-tools-preview
cargo install cargo-llvm-cov
cargo llvm-cov --summary-only
cd mobile
flutter test --coverage
```

Flutter deja su resultado en `mobile/coverage/lcov.info`.

## Lista de comprobación en el celular

El modelo se comprobó en un navegador de escritorio sin internet, pero las pruebas automáticas reemplazan el visor por uno simulado. Esta lista es la única que confirma el comportamiento en un teléfono real. **Está pendiente de ejecutar.**

- [ ] 1. Abrir `http://<IP-de-la-PC>:8080/health` en el navegador del celular.
- [ ] 2. En Ajustes, escribir la dirección, probar la conexión y guardar.
- [ ] 3. Activar el modo avión, con la Wi-Fi apagada, y abrir la app desde cero: el modelo 3D carga.
- [ ] 4. Correr tres vueltas: se guardan solas y el contador marca 3.
- [ ] 5. En Clasificación aparecen como provisionales.
- [ ] 6. Cerrar la app a la fuerza y abrirla: siguen ahí.
- [ ] 7. Pulsar Sincronizar sin red: aparece el aviso y siguen pendientes.
- [ ] 8. Volver a conectar y sincronizar: dejan de ser provisionales.
- [ ] 9. Sincronizar otra vez: avisa que no había vueltas pendientes.
- [ ] 10. Ejecutar el smoke test en la PC y sincronizar: aparecen sus vueltas en Circuito Valle Andino.
- [ ] 11. Activar el modo demostración, registrar la vuelta corrupta y sincronizar: queda rechazada con su motivo.
- [ ] 12. Dejar la app en segundo plano unos minutos y volver: el modelo o la imagen siguen visibles.

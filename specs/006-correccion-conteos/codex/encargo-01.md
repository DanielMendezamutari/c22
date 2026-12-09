# Encargo para Codex · Spec 006: corrección de conteos (Fase 1)

## Dónde trabajas

- Carpeta: `/Applications/XAMPP/xamppfiles/htdocs/c22`, rama `fix/fase-1-conteos` (ya creada; no cambies de rama).
- Lee `AGENTS.md`, `CLAUDE.md` y `specs/006-correccion-conteos/spec.md` completa.
- Backend Laravel 11 / PHP 8.2 (`backend/`). App Flutter + Riverpod (`frontend/puntofrio_app/`).

## Pruebas que ya existen y hoy fallan (no las modifiques)

- `backend/tests/Feature/CorreccionConteosTest.php` — criterios 1 a 5 (7 fallan hoy, 5 ya pasan y deben seguir pasando).
- `frontend/puntofrio_app/test/core/conteo/borrador_conteo_test.dart` — criterios 8 y 9. Define la API exacta de `lib/core/conteo/borrador_conteo.dart` (lee el comentario de cabecera).
- `frontend/puntofrio_app/test/screens/corte_inventario_screen_test.dart` — criterios 6, 7 y 10 (textos exactos de la pantalla, ancho 360 px).

Deben seguir pasando: toda la suite de `backend/` (en especial `ContratoAppGarzonTest` y `AplicarReconteoTest`, que llaman `aplicar-reconteo` **sin sesión**: eso debe seguir permitido en esta fase) y todo `flutter test`.

## Qué construir

### Backend (`backend/app/Infrastructure/Http/Controllers/Api/TurnoController.php`, `backend/routes/api.php`)

1. `historialCortes`: si llega `incluir_abiertos=1`, incluir también el estado `abierto`. Sin el parámetro, igual que hoy. Solo agregar campos, nunca quitar (contrato congelado).
2. `autorizarReconteo`: sin usuario autenticado → 401 `{success:false,error}`; usuario no admin → 403 (ya existe). Quitar el fallback `?? 1` del autorizador.
3. `aplicarReconteo`: si hay usuario autenticado que no es admin y no es `turno.barman_id` → 403 `{success:false,error:'Solo el barman de este turno o un administrador puede aplicar esta corrección.'}` **antes** de cambiar nada. Sin usuario autenticado sigue permitido (lo cierra la Fase 3).
4. Nuevo `GET /api/v1/turnos/reconteo-pendiente`: exige usuario autenticado (401 si no). Devuelve el turno más reciente con `barman_id = usuario` y `permite_reconteo = true`, en **cualquier** estado: `{success:true,data:{turno_id,sucursal_id,estado,tipo_turno,reconteo_tipo,reconteo_motivo,fecha_apertura}}`, o `data:null`. Registra la ruta antes de cualquier `/turnos/{id}` que pueda capturarla.

### App Flutter

5. **`lib/core/conteo/borrador_conteo.dart`** (nuevo, Dart puro + SharedPreferences): `ClaveBorradorConteo`, `BorradorConteo`, `aplicarBorrador`, `BorradorConteoStore` (con `reloj` inyectable y vigencia de 12 h), `ResumenConteo`, exactamente como los usa la prueba. Prefijo nuevo `corte_draft_v2_`. Si `leer` encuentra JSON corrupto o vencido devuelve `null` y lo borra.
6. **`corte_inventario_screen.dart`**:
   - Reemplazar el borrador actual (`_draftKey`, `_guardarBorrador`, `_restaurarBorradorSiExiste`, `_purgarBorrador`) por `BorradorConteoStore` con clave de usuario + casa + `tipoOperacion` + `esModoReconteo` + `turnoId` (null en el conteo inicial). Guardar también `_tipoTurnoSeleccionado` y restaurarlo. Llamar `purgarFormatoAntiguo()` al cargar.
   - En modo corrección: primero los valores del servidor y después, solo si existe, el borrador **de esa misma corrección**.
   - **Quitar por completo el fallback de productos inventados** (Corona ids 1 y 2). Si falla la carga: mostrar en el centro `No se pudo cargar la lista de productos. Revisa la conexión.` y un botón `Reintentar` que vuelve a cargar; mientras tanto no se muestra el botón de grabar.
   - Conteo inicial (apertura, no corrección): antes de enviar, un diálogo con título `¿Grabar conteo inicial?` y el resumen de `ResumenConteo.de(items)` en el formato `N productos con cantidad`, `M productos en cero`, `Turno: Día` / `Turno: Noche`. Botones `Revisar` (cierra, no envía) y `Grabar conteo` (envía). Sin el diálogo, no se envía nada.
   - En el diálogo del cierre, cambiar el texto técnico por: `Una vez grabado, el conteo final solo se puede corregir con autorización del administrador.` y el botón `Grabar conteo final`.
7. **`lib/presentation/widgets/bottle_fraction_selector.dart`**: la fila −/cantidad/+ (línea ~246) no debe desbordarse a 360 px (que el centro sea flexible). No cambies su comportamiento; `test/widgets/bottle_fraction_selector_test.dart` debe seguir pasando.
8. **`dashboard_barman_screen.dart`**: además de `/turnos/activo`, consultar `GET /turnos/reconteo-pendiente`. Si trae datos, mostrar el aviso de corrección existente usando **ese** `turno_id` y `reconteo_tipo` al abrir `CorteInventarioScreen(esModoReconteo: true, turnoId: …)`. Si falla, no mostrar nada (sin romper el panel).
9. **`dashboard_admin_screen.dart`** (`_ModalReconteoSelector`): pedir `/turnos/historial-cortes?incluir_abiertos=1`. Mostrar `ABIERTO` en la etiqueta del turno abierto (ya se muestra el estado).
10. Subir versión a `1.6.1+8` en `pubspec.yaml` y `lib/core/config/app_version.dart` (`test/core/app_version_test.dart` verifica que coincidan).

## Límites

- No modifiques pruebas existentes ni las tres pruebas nuevas.
- No toques migraciones (no hacen falta), `.env*`, `scripts/`, `frontend_web/`, `backend/public/`.
- Sin dependencias nuevas.
- Sin commit ni push.
- Dart sin `dynamic` innecesario en el código nuevo; PHP con el estilo del controlador. Nada de nombres de casas ni personas quemados.

## Cómo comprobar

```sh
cd backend && php artisan test
cd frontend/puntofrio_app && flutter analyze && flutter test
```

## Qué entregar

Un resumen corto con los archivos cambiados, la salida de los comandos, dónde se resuelve cada criterio (1–10) y las decisiones propias.

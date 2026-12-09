# Encargo para Codex · Spec 009: pantalla "Corregir un conteo"

## Dónde trabajas

- Carpeta `/Applications/XAMPP/xamppfiles/htdocs/c22`, rama `feat/009-pantalla-corregir-conteo` (ya creada). Sin commit ni push.
- Lee `AGENTS.md`, `CLAUDE.md` y `specs/009-pantalla-corregir-conteo/spec.md`.

## Pruebas que hoy fallan (no las modifiques)

- `backend/tests/Feature/PantallaCorregirConteoTest.php` (9 fallan, 3 ya pasan).
- `frontend/puntofrio_app/test/core/conteo/turnos_correccion_test.dart`: define la API exacta de `lib/core/conteo/turnos_correccion.dart` (lee la cabecera).
- `frontend/puntofrio_app/test/screens/corregir_conteo_screen_test.dart`: textos exactos y comportamiento de la pantalla (lee la cabecera).

Deben seguir pasando: toda la suite de backend y de Flutter, en especial `ContratoAppGarzonTest`, `CorreccionConteosTest` y `test/screens/paneles_correccion_test.dart` (criterio 15: el panel admin ahora abre la pantalla nueva). Usan `test/helpers/api_programable.dart`.

## Qué construir

### Backend (`TurnoController.php`, `routes/api.php`)
1. `historialCortes`: agregar por turno `conteo_inicial_productos` y `conteo_final_productos` (cantidad de filas de `cortes_inventario` con `tipo_corte` en `inicial/apertura` y `final/cierre`; una consulta agrupada, nada de N+1) y `reconteo_autorizado_at` (ISO 8601 o null). Con `incluir_abiertos=1`: abiertos primero y luego `fecha_apertura` desc (desempate `id` desc). `dias=N` (entero 1..90): los no abiertos con `fecha_apertura >= now()-N días`; los abiertos siempre. Límite: 100 filas. Sin `dias` ni `incluir_abiertos`, igual que hoy.
2. `autorizarReconteo`: después de los permisos y la validación, si el turno no tiene cortes del tipo pedido → 422 `{success:false,error:'Este turno todavía no tiene conteo final.'}` (cierre) o `'Este turno no tiene conteo inicial.'` (apertura), sin cambios.
3. Nuevo `POST /turnos/{id}/cancelar-reconteo`: sin sesión 401, no admin 403, turno inexistente 404, sin permiso pendiente 409 (`'Este turno no tiene un permiso de corrección pendiente.'`). Si lo tiene: `permite_reconteo=false`, `reconteo_tipo=null`; responde `{success:true, data:{turno_id}}`.

### App Flutter
4. `lib/core/conteo/turnos_correccion.dart`: Dart puro, sin `intl` con locale (días y meses en español a mano), exactamente como lo usa la prueba. Fechas `fecha_apertura`/`fecha_cierre` llegan como `YYYY-MM-DD HH:MM:SS` en hora de Bolivia: parsear como hora local.
5. `lib/presentation/screens/admin/corregir_conteo_screen.dart`: `CorregirConteoScreen({super.key, DateTime Function()? reloj})`. Usa `apiClientProvider`. Componentes de Material ya usados en la app (tema oscuro): `ChoiceChip` para filtros, tarjetas, `showModalBottomSheet` para la hoja, `AlertDialog` para la confirmación. Textos exactos según la prueba. Debe tolerar `/sucursales` con `data: null` o error (solo muestra "Todas"). Nada de nombres de casas quemados.
6. `dashboard_admin_screen.dart`: la tarjeta "DESBLOQUEAR RECONTEO" navega a `CorregirConteoScreen`. Eliminar `_mostrarModalHabilitarReconteo`, `_ModalReconteoSelector` y su estado.
7. Versión `1.6.2+9` en `pubspec.yaml` y `lib/core/config/app_version.dart`.

## Límites

- No modifiques pruebas ni `test/helpers/`. No toques migraciones, `.env*`, `scripts/`, `frontend_web/`, `backend/public/`.
- Sin dependencias nuevas. Sin commit ni push.
- Dart sin `dynamic` nuevo innecesario; PHP con el estilo del controlador.

## Cómo comprobar

```sh
cd backend && php artisan test
cd frontend/puntofrio_app && flutter analyze --no-pub
```
`flutter test` lo corre QA (tu entorno no abre sockets).

## Qué entregar

Resumen corto: archivos cambiados, salida de los comandos, dónde se resuelve cada criterio (1–8) y decisiones propias.

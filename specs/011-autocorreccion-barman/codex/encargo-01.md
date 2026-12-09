# Encargo 01 · Spec 011 (autocorrección del conteo inicial)

Lee `CLAUDE.md`, `specs/011-autocorreccion-barman/spec.md` y las pruebas:
- `backend/tests/Feature/AutocorreccionBarmanTest.php`
- `frontend/puntofrio_app/test/screens/autocorreccion_barman_test.dart`

Hazlas pasar **sin modificarlas**, sin romper el resto (backend: `cd backend && php artisan test`, hoy 246 + 1 incompleta;
Flutter: 73 pruebas, que corre QA porque tú no puedes; `flutter analyze` sin errores ni warnings nuevos).

## Backend
1. Completa la migración `2026_12_08_000001_add_origen_to_auditorias_reconteo.php`: `origen` string(10) default 'admin'
   y `admin_id` nullable (con `->change()`; debe funcionar en SQLite y MySQL/MariaDB; `down()` reversible).
   Agrega `origen` al `$fillable` de `AuditoriaReconteo`.
2. `TurnoController` (o mejor un UseCase en `app/Application/UseCases/` si es simple de hacer limpio):
   - `autocorreccionInicial` según la spec: misma lógica de comparación que `aplicarReconteo` (reutilízala extrayendo
     un método privado, no la copies), todo en `DB::transaction` con `lockForUpdate` del turno.
   - Alertas D4: turno anterior = último turno `cerrado|cobrado|auditado` de la misma sucursal con id < turno.id
     (como `abrirTurno`), esperado = su corte `final|cierre` del producto.
   - `aplicarReconteo` guarda `origen='admin'`.
   - `correcciones` (solo admin) y `correccionesHoy` (solo admin; hoy en America/La_Paz).
   - `historialCortes`: `correcciones_barman` con un `withCount`/subconsulta (sin N+1).
3. Rutas: `GET /turnos/correcciones-hoy` **antes** de las rutas `/turnos/{id}`; `GET /turnos/{id}/correcciones`,
   `POST /turnos/{id}/autocorreccion-inicial`.

## App Flutter (`frontend/puntofrio_app`)
4. `CorteInventarioScreen`: nuevo parámetro `esAutocorreccion` (bool, default false).
   - Precarga lo grabado del turno (como el modo reconteo de apertura), botón `GRABAR CORRECCIÓN`,
     sin textos de abrir/cerrar turno.
   - Al grabar: diálogo "¿Grabar corrección del conteo inicial?" con chips de motivo
     ("Error al digitar", "Producto olvidado", "Contó otra caja") y campo de texto; botón "Grabar corrección"
     no envía nada sin motivo. POST a `/turnos/{id}/autocorreccion-inicial`.
   - Éxito: mensaje "Corrección guardada. El administrador verá esta corrección." y vuelve atrás; borra el borrador.
   - Error: mensaje del servidor (o "Sin conexión…") y conserva el borrador, igual que los otros modos.
   - Bloqueo de doble toque como los demás envíos.
5. En modo reconteo de cierre (con permiso del admin), el diálogo no debe decir "Cierre de Turno": usa
   "¿Grabar corrección del conteo final?" con botón "Grabar corrección".
6. El aviso "Borrador local recuperado" no debe tapar el botón inferior (p. ej. `SnackBarBehavior.floating`
   con margen sobre el botón, o duración corta).
7. `DashboardBarmanScreen`: en el menú de "CORTE INVENTARIO", si hay turno activo, ítem "Corregir mi conteo inicial"
   que abre `CorteInventarioScreen(tipoOperacion: apertura, turnoId: <activo>, esAutocorreccion: true)`.
8. `CorregirConteoScreen` (spec 009): si `correcciones_barman > 0`, la tarjeta muestra "✏️ El barman corrigió (N)";
   al tocarlo pide `/turnos/{id}/correcciones` y muestra cada corrección: hora (HH:mm, La Paz), motivo,
   "Corrección propia del barman" o "Con permiso de <admin_nombre>", y líneas "Producto: antes → después"
   con coma decimal y sin ",0" (3 → 5, 4 → 3,5). Pon la lógica de formato en `lib/core/conteo/turnos_correccion.dart`.
9. `DashboardAdminScreen`: pide `/turnos/correcciones-hoy` y muestra "Correcciones de hoy: N" (si falla, no muestra nada).
10. Versión 1.7.0+10 (`pubspec.yaml` y `app_version.dart`).

## Reglas
- No hagas commit. No toques pruebas. Nada de nombres de casas/personas quemados.
- Entrega: archivos cambiados y por qué, y salida resumida de `php artisan test` y `flutter analyze`.

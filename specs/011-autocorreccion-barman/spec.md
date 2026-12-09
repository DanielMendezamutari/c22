# Spec 011 · El barman corrige su conteo inicial durante su turno

**Estado:** Implementada (backend 262 ✓ + 1 incompleta en SQLite y MySQL; Flutter 82 ✓) · **Rama:** `feat/011-autocorreccion-barman` · Aprobada por el dueño el 2026-12-08.

## Por qué
Los barmans trabajan turnos de 12 h. Si se equivocan en el conteo inicial hoy tienen que pedirle permiso al admin.
El dueño quiere que lo arreglen solos mientras el turno está abierto, que una vez cerrado ya no puedan,
y ver un reporte de cada corrección.

## Decisiones
- **D1** Solo el **conteo inicial**, solo el **barman del turno**, solo con el turno **abierto**. El final cierra el turno;
  después de cerrar rige el flujo con permiso del admin (specs 006/009).
- **D2** Sin límite de veces; cada corrección con cambios queda en `auditorias_reconteo` (origen `barman`, `admin_id` null).
  Sin cambios no hay registro.
- **D3** Motivo obligatorio con atajos: "Error al digitar", "Producto olvidado", "Contó otra caja" o texto libre.
- **D4** Alertas de apertura (`alertas_discrepancias` vs. el cierre del turno anterior): no se borran. Se actualizan
  (`stock_declarado`, `diferencia`), se agrega a `observaciones` "Corregida por el barman: decía X, ahora Y",
  `resuelto=true` si la diferencia queda en 0; si la corrección crea una diferencia nueva, nace la alerta.
- **D5** Reporte: en "Corregir un conteo" cada turno muestra "✏️ El barman corrigió (N)" y su detalle
  (producto antes → después, hora, motivo, "Corrección propia del barman" / "Con permiso de <admin>").
  Panel admin: "Correcciones de hoy: N". Sin WhatsApp (bot silencioso).
- **D6** Menú "CORTE INVENTARIO" del barman con turno abierto: "Corregir mi conteo inicial".
- No consume un permiso del admin pendiente. Las correcciones con permiso quedan con origen `admin`.
- De paso: corregir con permiso un cierre ya no muestra "¿Confirmar Cierre de Turno?".

## API
- `POST /turnos/{id}/autocorreccion-inicial` `{corte_corregido:[{producto_id,cantidad,es_provisional?,nombre_provisional?}], motivo}`
  → 401 sin sesión · 403 si no es el barman del turno (incluido admin) · 404 · 409 turno no abierto
  ("Tu turno ya está cerrado. Pide al administrador que autorice la corrección.") · 422 sin motivo o lista vacía
  · 200 `{data:{turno_id, cambios_realizados:[…]}}`.
- `GET /turnos/{id}/correcciones` (solo admin) → `[{id, origen, tipo_corte, usuario_nombre, admin_nombre, motivo, fecha, cambios}]`.
- `GET /turnos/historial-cortes` agrega `correcciones_barman` (int).
- `GET /turnos/correcciones-hoy` (solo admin) → `{total, turnos}` autocorrecciones de hoy (America/La_Paz).

## Pruebas de aceptación
- `backend/tests/Feature/AutocorreccionBarmanTest.php` (16).
- `frontend/puntofrio_app/test/screens/autocorreccion_barman_test.dart` (9).

## Migración
`2026_12_08_000001_add_origen_to_auditorias_reconteo.php`: `origen` string(10) default `'admin'`, `admin_id` nullable.

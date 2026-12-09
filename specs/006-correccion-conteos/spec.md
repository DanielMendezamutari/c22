# Spec 006 · Corrección de conteos — Fase 1 (urgente)

**Estado:** implementado en local, pendiente de QA manual (2026-12-08) · **Rama:** `fix/fase-1-conteos` · **Flujo:** `/nueva-tarea` (Codex programa, Claude PM + QA)

## Problema

1. El admin no puede reabrir el **conteo inicial**: su lista para autorizar solo trae turnos cerrados, y el error del conteo inicial ocurre con el turno abierto.
2. El barman solo ve una corrección autorizada si su turno sigue activo o "cobrado": con el turno "cerrado" no la ve nunca.
3. El conteo inicial se envía sin confirmación.
4. Sin internet la pantalla de conteo carga productos inventados ("Corona", ids 1 y 2) que se pueden contar y enviar (viola "nunca inventar datos").
5. El borrador local (`corte_draft_<sucursal>_<tipo>`) no sabe de qué turno ni de qué barman es: se cuela uno viejo o ajeno, y en una corrección pisa lo grabado en el servidor. Al recuperar en el cierre cambia la cantidad inicial, pierde los ceros y no guarda Día/Noche.
6. (Encontrado en QA) A 360 px la fila −/cantidad/+ de cada producto se desborda 20 px.

## Decisiones del Product Owner (2026-12-08)

- Una corrección de un turno cerrado la aplica **solo el barman de ese turno** (o un admin).
- Autorizar exige sesión de admin.
- Los borradores del formato antiguo se descartan una vez al instalar la versión nueva.

## Criterios de aceptación

| # | Dado / Cuando / Entonces | Prueba |
|---|---|---|
| 1 | Dado un turno abierto con conteo inicial, cuando el admin abre "Desbloquear reconteo", entonces el turno aparece (`historial-cortes?incluir_abiertos=1`). Sin el parámetro, el historial del barman sigue con solo cerrados | `CorreccionConteosTest` |
| 2 | Dado un turno abierto, cuando el admin autoriza "apertura" y el barman corrige, entonces se corrige el conteo inicial, la auditoría registra al barman y al admin reales y el permiso se consume | `CorreccionConteosTest` |
| 3 | Dado un turno cerrado con corrección autorizada, cuando su barman abre el panel, entonces ve el aviso (`GET /turnos/reconteo-pendiente`); otro barman no | `CorreccionConteosTest` + QA app |
| 4 | Sin sesión o con rol barman, autorizar → 401/403; barman ajeno al turno, aplicar → 403; admin sí puede | `CorreccionConteosTest` |
| 5 | Aplicar sin permiso activo → 400 con mensaje claro y sin cambios | `CorreccionConteosTest` |
| 6 | Grabar el conteo inicial muestra "¿Grabar conteo inicial?" con resumen (con cantidad / en cero / turno); "Revisar" vuelve sin enviar | `corte_inventario_screen_test` |
| 7 | Sin internet: no hay productos inventados; "No se pudo cargar la lista de productos. Revisa la conexión." + "Reintentar"; no se puede grabar | `corte_inventario_screen_test` |
| 8 | Borrador por barman + casa + modo + turno; otro barman empieza de cero; vence a las 12 h; la corrección nunca usa el borrador del conteo normal | `borrador_conteo_test` |
| 9 | Al recuperar: los ceros vuelven en 0, el cierre no cambia la cantidad inicial, se recupera Día/Noche | `borrador_conteo_test` |
| 10 | A 360 px de ancho ninguna fila de la pantalla de conteo se desborda | `corte_inventario_screen_test` |

## Fuera de alcance (Fase 2)

Autocorrección del barman con ventana de 20 min, resumen de revisión completo, "contado/pendiente", borrador en el servidor, autorización desde la web.

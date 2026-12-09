# Encargo 02 para Codex · Spec 006: envío de conteos y paneles (criterios 10 a 15)

## Dónde trabajas

- Carpeta `/Applications/XAMPP/xamppfiles/htdocs/c22`, rama `fix/fase-1-conteos` (ya tiene tu trabajo del encargo-01 commiteado en `b017bb5`).
- Lee `specs/006-correccion-conteos/spec.md` (criterios 10 a 15) y este encargo.
- Solo app Flutter (`frontend/puntofrio_app/`). El backend no se toca.

## Pruebas nuevas que hoy fallan (no las modifiques)

- `test/screens/envio_conteo_test.dart`:
  - Criterio 12 (×3: apertura, cierre y corrección): sin conexión no aparece "Sin conexión".
  - Criterio 13 (cierre y apertura): hoy rompe por desborde de los diálogos de éxito; tras arreglarlo, debe haber **un solo** diálogo de confirmación y **un solo** POST con dos toques seguidos.
- `test/screens/paneles_correccion_test.dart`:
  - Criterio 14: si `/turnos/reconteo-pendiente` falla, el panel debe usar el permiso de `/turnos/activo`.

Ya pasan y deben seguir pasando: el resto de esos dos archivos (criterios 11, 12 con rechazo del servidor, 13 corrección, 14 y 15) y **todo** `flutter test`. Usan `test/helpers/api_programable.dart`.

## Qué construir

1. **Mensaje sin conexión** (`corte_inventario_screen.dart`, el `catch` de `_confirmarOperacion`):
   - Si el error es de red (`DioException` de tipo `connectionError`, `connectionTimeout`, `sendTimeout`, `receiveTimeout` o sin `response`): mostrar
     `Sin conexión. Tu conteo quedó guardado en el teléfono; vuelve a intentar.`
   - Si el servidor respondió con `{error: …}`: mostrar ese mensaje (ya funciona; no lo rompas).
   - Nunca mostrar el texto técnico de la excepción (`DioException…`, `Exception:`). Para otros errores: `No se pudo grabar el conteo. Tu conteo quedó guardado en el teléfono.`
   - El borrador no se borra cuando falla (ya es así; las pruebas lo verifican).
2. **Un solo diálogo y un solo envío** (`_confirmarOperacion`): el bloqueo contra doble toque debe activarse **antes** de abrir el diálogo de confirmación (no solo al enviar). Si la persona elige "Revisar", se libera. Cubre apertura, cierre y corrección.
3. **Diálogos de éxito sin desborde a 360 px** (criterio 10): las filas de `corte_inventario_screen.dart:708` (éxito de apertura) y `:860` (éxito de cierre) se desbordan 254 y 74 px. Revisa también el diálogo de éxito de la corrección y los botones "VER / IMPRIMIR PDF", "COMPARTIR EN WHATSAPP" y "VER ACTA": a 360 px nada se desborda (envolver con `Wrap`, `Expanded`/`Flexible` o apilar en columna).
4. **Respaldo en el panel del barman** (`dashboard_barman_screen.dart`):
   - Si `/turnos/reconteo-pendiente` responde `success: true`, manda él (con `data: null` no hay aviso aunque `/turnos/activo` diga `permite_reconteo: true`).
   - Si **falla** (excepción, 404, `success` distinto de true): usar `permite_reconteo`, `reconteo_tipo` y `reconteo_motivo` del turno de `/turnos/activo`, y abrir la corrección con el `id` de ese turno.
   - Si fallan los dos: sin aviso, y el panel sigue funcionando.
   - Aplica igual en la otra consulta a `/turnos/activo` del mismo archivo (~línea 736).

## Límites

- No modifiques ninguna prueba ni `test/helpers/`.
- No toques backend, `frontend_web/`, `scripts/`, migraciones ni `.env*`.
- Sin dependencias nuevas, sin commit ni push. No cambies la versión (sigue 1.6.1+8).
- Mismo estilo del archivo; nada de `dynamic` nuevo innecesario.

## Cómo comprobar

```sh
cd frontend/puntofrio_app && flutter analyze --no-pub
```
Tu entorno no deja correr `flutter test` (sin sockets): QA lo corre.

## Qué entregar

Resumen corto: archivos cambiados, salida de `flutter analyze --no-pub`, dónde se resuelve cada punto (1 a 4) y decisiones propias.

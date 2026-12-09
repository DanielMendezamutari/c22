# Spec 009 · Pantalla "Corregir un conteo" (admin)

**Estado:** en desarrollo (2026-12-08) · **Rama:** `feat/009-pantalla-corregir-conteo` · **Flujo:** `/nueva-tarea` (Codex programa, Claude PM + QA) · **App:** 1.6.2+9

## Problema

"Desbloquear reconteo" es una lista desplegable de 30 turnos con solo `#id | casa | barman [ESTADO]`: sin fecha, hora, Día/Noche ni conteos. El turno abierto (el caso típico) queda al fondo y se puede pedir corregir un conteo que no existe.

## Diseño aprobado (2026-12-08)

Pantalla completa con filtros de casa (de `/sucursales`, solo activas) y de fecha (Hoy / 7 días / 30 días), tarjetas agrupadas (EN CURSO, HOY, AYER, días) con casa · barman, Turno #, estado, horario, conteos, alerta de abierto viejo y permiso pendiente. Al tocar: solo los conteos que existen, "Ver lo contado", motivos rápidos, confirmación en palabras; con permiso pendiente, "Cancelar permiso".

Ajuste respecto del boceto: los filtros de fecha son Hoy / 7 días / 30 días (no "Ayer"), porque el grupo AYER ya se ve dentro de 7 días.

## Criterios de aceptación

| # | Criterio | Prueba |
|---|---|---|
| 1 | `historial-cortes` agrega `conteo_inicial_productos`, `conteo_final_productos` y `reconteo_autorizado_at`, sin quitar campos | `PantallaCorregirConteoTest` |
| 2 | Con `incluir_abiertos=1` los abiertos van primero (aunque sean viejos); después por fecha de apertura | ídem |
| 3 | `dias=N` limita los cerrados a N días; los abiertos siempre aparecen; `sucursal_id` filtra | ídem |
| 4 | Autorizar un conteo que no existe → 422 ("…conteo final" / "…conteo inicial") sin cambios | ídem |
| 5 | `POST /turnos/{id}/cancelar-reconteo`: admin → 200; sin permiso pendiente → 409; sin sesión 401; barman 403 | ídem |
| 6 | Textos y agrupación de las tarjetas (fechas en español, Día/Noche, alerta ≥16 h, conteos, permiso) | `turnos_correccion_test` |
| 7 | Pantalla: filtros, tarjetas, hoja con opciones válidas, ver lo contado, motivo obligatorio, confirmación, cancelar permiso, errores del servidor, sin conexión con Reintentar, sin desbordes a 360 px | `corregir_conteo_screen_test` |
| 8 | "DESBLOQUEAR RECONTEO" del panel admin abre esta pantalla (sigue pidiendo `incluir_abiertos=1` y muestra `#id` y `ABIERTO`) | `paneles_correccion_test` (existente) |

## Fuera de alcance

Solicitud de corrección desde el barman (Fase 2), versión web.

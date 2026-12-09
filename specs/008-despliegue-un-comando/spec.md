# Spec 008 · Despliegue de C22 en un comando

**Estado:** en desarrollo (2026-12-08) · **Flujo:** `/nueva-tarea` (Codex programa, Claude PM + QA)

## Problema

Desplegar C22 hoy exige: push a GitHub, entrar por SSH al cPanel y correr `./deploy.sh` a mano. No hay verificación posterior y `deploy.sh` no reinicia el worker de la cola (`queue:work` sigue con el código viejo).

Comparación: Seguimiento (donde vive Cobros) se despliega con un push a `main` porque Vercel escucha GitHub. cPanel no, así que el "un comando" lo da un script local.

## Decisión

Comando local `./desplegar.sh` (no despliegue automático desde GitHub): C22 tiene migraciones MySQL, bot y cola; el usuario lanza y mira cada despliegue.

## Criterios de aceptación (prueba: `bash scripts/qa/desplegar_test.sh`)

1. Fuera de `main` → error que menciona `main`; no toca el servidor.
2. Con cambios sin commitear → error "sin commitear"; ni push ni servidor.
3. Pruebas de backend o de la app en rojo → "Pruebas en rojo"; ni push ni servidor.
4. Camino feliz: push de `main` → `deploy.sh` en la carpeta del servidor por SSH → el servidor queda en el mismo commit que la Mac → la API responde → "Despliegue verificado".
5. Servidor en otro commit después del deploy → error "otro commit".
6. `deploy.sh` falla en el servidor → error "falló en el servidor".
7. La API no responde → error "no responde".
8. Si cambió `version:` de la app entre el commit que tenía el servidor y el nuevo → recuerda repartir el APK con la versión nueva.
9. `--simular` muestra el plan sin push ni SSH. `--sin-pruebas` avisa "sin pruebas" y sigue.
10. Si el servidor ya está en el commit local → "al día", sin correr `deploy.sh`.
11. `deploy.sh` (raíz y `backend/`) corre `php artisan queue:restart` al final.

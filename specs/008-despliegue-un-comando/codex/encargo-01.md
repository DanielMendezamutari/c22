# Encargo para Codex · Spec 008: despliegue en un comando

## Dónde trabajas

- Carpeta `/Applications/XAMPP/xamppfiles/htdocs/c22`, rama actual (`fix/fase-1-conteos`). Sin commit ni push.
- Lee `specs/008-despliegue-un-comando/spec.md`, `deploy.sh`, `backend/deploy.sh` y `.claude/skills/cpanel-laravel-deploy/SKILL.md`.

## Prueba que hoy falla (no la modifiques)

`scripts/qa/desplegar_test.sh` — 12 casos. Simula GitHub con un repo local y reemplaza `ssh` y `curl` por falsos; léela entera: fija nombres de variables, textos y orden de pasos.

## Qué construir

1. **`desplegar.sh`** en la raíz del repo (bash, `set -euo pipefail`, ejecutable), corre en la Mac del usuario:
   - Configuración por variables con estos valores por defecto; si existe `desplegar.env` en la raíz, se carga primero (y las variables del entorno mandan sobre él):
     - `C22_SSH_HOST` = `c22-hosting` (alias de `~/.ssh/config`)
     - `C22_REMOTE_DIR` = `~/c22.ribersoft.com`
     - `C22_URL` = `https://c22.ribersoft.com`
     - `C22_CMD_PRUEBAS_BACKEND` = `cd backend && php artisan test`
     - `C22_CMD_PRUEBAS_APP` = `cd frontend/puntofrio_app && flutter test`
   - Pasos, en este orden, cada uno con un título claro en español:
     1. Rama actual = `main`; si no, error.
     2. `git status --porcelain` vacío; si no, error "Hay cambios sin commitear".
     3. Salvo `--sin-pruebas` (avisa "Despliegue sin pruebas"), correr las dos pruebas con `bash -c` desde la raíz; si alguna falla: "Pruebas en rojo: no se despliega" y salir.
     4. `--simular`: imprimir el plan (push, `ssh … deploy.sh`, verificación) y salir con 0 **sin push ni ssh**.
     5. Commit del servidor antes: `ssh "$C22_SSH_HOST" "cd $C22_REMOTE_DIR && git rev-parse HEAD"`. Si es igual al HEAD local y `origin/main` ya está en HEAD: "El servidor ya está al día" y salir con 0.
     6. `git push origin main`.
     7. `ssh "$C22_SSH_HOST" "cd $C22_REMOTE_DIR && bash deploy.sh"`; si falla: "El despliegue falló en el servidor" y salir con error.
     8. Commit del servidor después (igual que el paso 5); distinto del HEAD local → "El servidor quedó en otro commit" + ambos hashes, error.
     9. `curl -fsS --max-time 20 "$C22_URL/api/v1/whatsapp/bot-status"`; si falla: "La API no responde" y error.
     10. Si `version:` de `frontend/puntofrio_app/pubspec.yaml` difiere entre el commit previo del servidor y HEAD (usa `git show <commit>:ruta`; si el commit previo no existe localmente, omítelo sin fallar): "Recuerda repartir el APK <versión nueva> (frontend/puntofrio_app/build/app/outputs/flutter-apk/app-release.apk)".
     11. "Despliegue verificado: <hash corto> en <C22_URL>".
   - Ayuda con `-h/--help`. Sin dependencias nuevas.
2. **`deploy.sh` y `backend/deploy.sh`**: agregar `$PHP_BIN artisan queue:restart || true` después de reconstruir las cachés (antes de `artisan up`). No cambies nada más de esos archivos.
3. **`.gitignore`**: agregar `desplegar.env`.
4. **`desplegar.env.example`** en la raíz con las 3 primeras variables comentadas.
5. **`.claude/skills/cpanel-laravel-deploy/SKILL.md`**: sección corta "Despliegue en un comando (desde la Mac)" con `./desplegar.sh`, `--simular`, `--sin-pruebas` y la configuración SSH necesaria (`Host c22-hosting` con `HostName`, `Port`, `User vnplktsg`, `IdentityFile ~/.ssh/c22_hosting`, valores a completar).

## Límites

- No toques la prueba, el código de la app ni del backend, migraciones ni `.env*`.
- No ejecutes `ssh` real ni `git push` real.

## Cómo comprobar

```sh
bash scripts/qa/desplegar_test.sh
bash -n desplegar.sh deploy.sh backend/deploy.sh
```

## Qué entregar

Resumen corto: archivos cambiados, salida de los dos comandos y decisiones propias.

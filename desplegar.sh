#!/usr/bin/env bash
set -euo pipefail

ayuda() {
  cat <<'EOF'
Uso: ./desplegar.sh [--simular] [--sin-pruebas]

Despliega main desde un árbol limpio y verifica el commit y la API.
  --simular      Ejecuta las comprobaciones y muestra el plan sin push ni SSH.
  --sin-pruebas  Omite las pruebas de backend y de la app.
  -h, --help     Muestra esta ayuda.

Configuración opcional en desplegar.env (raíz del repositorio).
Las variables del entorno tienen prioridad:
  C22_SSH_HOST             c22-hosting
  C22_REMOTE_DIR           ~/c22.ribersoft.com
  C22_URL                  https://c22.ribersoft.com
  C22_CMD_PRUEBAS_BACKEND   cd backend && php artisan test
  C22_CMD_PRUEBAS_APP       cd frontend/puntofrio_app && flutter test
EOF
}

SIMULAR=false
SIN_PRUEBAS=false
for argumento in "$@"; do
  case "$argumento" in
    --simular) SIMULAR=true ;;
    --sin-pruebas) SIN_PRUEBAS=true ;;
    -h|--help) ayuda; exit 0 ;;
    *) printf 'Opción desconocida: %s\n' "$argumento" >&2; ayuda >&2; exit 1 ;;
  esac
done

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$RAIZ"

# Guardar las variables recibidas antes de cargar la configuración local.
# Arrays indexados e indirección son compatibles con Bash 3.2 de macOS.
VARIABLES_ENTORNO=()
VALORES_ENTORNO=()
for variable in C22_SSH_HOST C22_REMOTE_DIR C22_URL C22_CMD_PRUEBAS_BACKEND C22_CMD_PRUEBAS_APP; do
  if [[ ${!variable+x} ]]; then
    VARIABLES_ENTORNO+=("$variable")
    VALORES_ENTORNO+=("${!variable}")
  fi
done
if [[ -f "$RAIZ/desplegar.env" ]]; then
  source "$RAIZ/desplegar.env"
fi
for ((i = 0; i < ${#VARIABLES_ENTORNO[@]}; i++)); do
  printf -v "${VARIABLES_ENTORNO[$i]}" '%s' "${VALORES_ENTORNO[$i]}"
done

C22_SSH_HOST=${C22_SSH_HOST-c22-hosting}
C22_REMOTE_DIR=${C22_REMOTE_DIR-'~/c22.ribersoft.com'}
C22_URL=${C22_URL-https://c22.ribersoft.com}
C22_CMD_PRUEBAS_BACKEND=${C22_CMD_PRUEBAS_BACKEND-'cd backend && php artisan test'}
C22_CMD_PRUEBAS_APP=${C22_CMD_PRUEBAS_APP-'cd frontend/puntofrio_app && flutter test'}

echo '=== 1. Comprobando la rama actual ==='
if [[ "$(git symbolic-ref --quiet --short HEAD || true)" != main ]]; then
  echo 'Debes estar en la rama main para desplegar' >&2
  exit 1
fi

echo '=== 2. Comprobando cambios locales ==='
if [[ -n "$(git status --porcelain)" ]]; then
  echo 'Hay cambios sin commitear' >&2
  exit 1
fi
COMMIT_LOCAL="$(git rev-parse HEAD)"

echo '=== 3. Pruebas de backend y de la app ==='
if "$SIN_PRUEBAS"; then
  echo 'Despliegue sin pruebas'
else
  if ! bash -c "$C22_CMD_PRUEBAS_BACKEND"; then
    echo 'Pruebas en rojo: no se despliega' >&2
    exit 1
  fi
  if ! bash -c "$C22_CMD_PRUEBAS_APP"; then
    echo 'Pruebas en rojo: no se despliega' >&2
    exit 1
  fi
fi

echo '=== 4. Plan de despliegue ==='
if "$SIMULAR"; then
  printf 'Consultar commit previo: ssh "%s" "cd %s && git rev-parse HEAD"\n' "$C22_SSH_HOST" "$C22_REMOTE_DIR"
  echo 'Publicar: git push origin main'
  printf 'Desplegar: ssh "%s" "cd %s && bash deploy.sh"\n' "$C22_SSH_HOST" "$C22_REMOTE_DIR"
  printf 'Verificar commit %s: ssh "%s" "cd %s && git rev-parse HEAD"\n' "$COMMIT_LOCAL" "$C22_SSH_HOST" "$C22_REMOTE_DIR"
  printf 'Verificar API: curl -fsS --max-time 20 "%s/api/v1/whatsapp/bot-status"\n' "$C22_URL"
  exit 0
fi

echo '=== 5. Consultando el commit previo del servidor ==='
COMMIT_ANTES="$(ssh "$C22_SSH_HOST" "cd $C22_REMOTE_DIR && git rev-parse HEAD")"
COMMIT_ORIGIN="$(git rev-parse --verify refs/remotes/origin/main 2>/dev/null || true)"
if [[ "$COMMIT_ANTES" == "$COMMIT_LOCAL" && "$COMMIT_ORIGIN" == "$COMMIT_LOCAL" ]]; then
  echo 'El servidor ya está al día'
  exit 0
fi

echo '=== 6. Publicando main ==='
git push origin main

echo '=== 7. Ejecutando el despliegue en el servidor ==='
if ! ssh "$C22_SSH_HOST" "cd $C22_REMOTE_DIR && bash deploy.sh"; then
  echo 'El despliegue falló en el servidor' >&2
  exit 1
fi

echo '=== 8. Verificando el commit del servidor ==='
COMMIT_DESPUES="$(ssh "$C22_SSH_HOST" "cd $C22_REMOTE_DIR && git rev-parse HEAD")"
if [[ "$COMMIT_DESPUES" != "$COMMIT_LOCAL" ]]; then
  printf 'El servidor quedó en otro commit\nLocal: %s\nServidor: %s\n' "$COMMIT_LOCAL" "$COMMIT_DESPUES" >&2
  exit 1
fi

echo '=== 9. Verificando la API ==='
if ! curl -fsS --max-time 20 "$C22_URL/api/v1/whatsapp/bot-status"; then
  echo 'La API no responde' >&2
  exit 1
fi
printf '\n'

echo '=== 10. Comprobando la versión de la app ==='
RUTA_PUBSPEC=frontend/puntofrio_app/pubspec.yaml
if PUBSPEC_ANTES="$(git show "$COMMIT_ANTES:$RUTA_PUBSPEC" 2>/dev/null)"; then
  PUBSPEC_NUEVO="$(git show "$COMMIT_LOCAL:$RUTA_PUBSPEC")"
  VERSION_ANTES="$(printf '%s\n' "$PUBSPEC_ANTES" | sed -n 's/^version:[[:space:]]*//p')"
  VERSION_NUEVA="$(printf '%s\n' "$PUBSPEC_NUEVO" | sed -n 's/^version:[[:space:]]*//p')"
  if [[ "$VERSION_ANTES" != "$VERSION_NUEVA" ]]; then
    printf 'Recuerda repartir el APK %s (frontend/puntofrio_app/build/app/outputs/flutter-apk/app-release.apk)\n' "$VERSION_NUEVA"
  fi
fi

echo '=== 11. Despliegue completado ==='
printf 'Despliegue verificado: %s en %s\n' "$(git rev-parse --short "$COMMIT_LOCAL")" "$C22_URL"

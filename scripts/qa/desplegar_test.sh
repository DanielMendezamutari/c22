#!/usr/bin/env bash
# Spec 008 · Prueba de aceptación de ./desplegar.sh (despliegue en un comando).
#
# No toca GitHub ni el servidor: crea un repo temporal con un "origin" local y reemplaza
# ssh y curl por versiones falsas que anotan cómo se las llamó. Las pruebas del proyecto
# se simulan con C22_CMD_PRUEBAS_BACKEND / C22_CMD_PRUEBAS_APP.
#
# Uso: bash scripts/qa/desplegar_test.sh        (sale con 0 solo si todo pasa)

set -u

RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
SCRIPT="$RAIZ/desplegar.sh"
PASAN=0
FALLAN=0

if [ ! -f "$SCRIPT" ]; then
  echo "FALTA: $SCRIPT no existe"
  exit 1
fi

# ── Entorno de prueba ─────────────────────────────────────────────────────────
preparar() {
  T="$(mktemp -d)"
  git init -q --bare -b main "$T/origin.git"
  git clone -q "$T/origin.git" "$T/repo" 2>/dev/null
  cd "$T/repo" || exit 1
  git checkout -q -b main 2>/dev/null || git checkout -q main
  git config user.email qa@example.test
  git config user.name QA
  mkdir -p frontend/puntofrio_app backend
  printf 'name: app\nversion: 1.6.0+7\n' > frontend/puntofrio_app/pubspec.yaml
  cp "$SCRIPT" desplegar.sh
  git add -A && git commit -q -m "base"
  git push -q origin main 2>/dev/null
  BASE="$(git rev-parse HEAD)"

  mkdir -p "$T/bin"
  # ssh falso: antes del deploy informa el commit previo del servidor; después, el commit "desplegado".
  cat > "$T/bin/ssh" <<EOF
#!/usr/bin/env bash
echo "ssh \$*" >> "$T/ssh.log"
cmd="\${@: -1}"
case "\$cmd" in
  *deploy.sh*)
    touch "$T/desplegado"
    exit "\$(cat "$T/ssh_deploy_exit" 2>/dev/null || echo 0)" ;;
  *rev-parse*)
    if [ -f "$T/desplegado" ]; then
      if [ -f "$T/servidor_despues" ]; then cat "$T/servidor_despues"; else git --git-dir="$T/origin.git" rev-parse main; fi
    else
      cat "$T/servidor_antes"
    fi ;;
esac
EOF
  cat > "$T/bin/curl" <<EOF
#!/usr/bin/env bash
echo "curl \$*" >> "$T/curl.log"
code="\$(cat "$T/curl_exit" 2>/dev/null || echo 0)"
[ "\$code" = 0 ] && echo '{"success":true}'
exit "\$code"
EOF
  chmod +x "$T/bin/ssh" "$T/bin/curl"
  echo "$BASE" > "$T/servidor_antes"
  : > "$T/ssh.log"
  : > "$T/curl.log"

  export PATH="$T/bin:$PATH"
  export C22_SSH_HOST="servidor-falso"
  export C22_REMOTE_DIR="/srv/c22"
  export C22_URL="https://c22.ejemplo.test"
  export C22_CMD_PRUEBAS_BACKEND="true"
  export C22_CMD_PRUEBAS_APP="true"
}

# Un commit nuevo listo para desplegar.
commit_nuevo() {
  echo "cambio $RANDOM" >> backend/cambio.txt
  git add -A && git commit -q -m "cambio"
}

correr() {
  SALIDA="$(bash ./desplegar.sh "$@" 2>&1)"
  CODIGO=$?
}

limpiar() {
  cd "$RAIZ" || exit 1
  rm -rf "$T"
}

ok()   { PASAN=$((PASAN + 1)); echo "  ✓ $1"; }
mal()  { FALLAN=$((FALLAN + 1)); echo "  ✗ $1"; echo "    salida: $(echo "$SALIDA" | tail -5 | tr '\n' '|')"; }
esperar() { if eval "$2"; then ok "$1"; else mal "$1"; fi; }

origin_main() { git --git-dir="$T/origin.git" rev-parse main; }

# ── Casos ─────────────────────────────────────────────────────────────────────
echo "1 · Fuera de main no despliega"
preparar; commit_nuevo; git checkout -q -b otra-rama; correr
esperar "sale con error" '[ $CODIGO -ne 0 ]'
esperar "explica que debe estar en main" 'echo "$SALIDA" | grep -qi "main"'
esperar "no llama al servidor" '[ ! -s "$T/ssh.log" ]'
limpiar

echo "2 · Con cambios sin commitear no despliega"
preparar; commit_nuevo; echo x >> backend/sucio.txt; correr
esperar "sale con error" '[ $CODIGO -ne 0 ]'
esperar "explica que hay cambios sin commitear" 'echo "$SALIDA" | grep -qi "sin commitear"'
esperar "no hace push" '[ "$(origin_main)" = "$BASE" ]'
esperar "no llama al servidor" '[ ! -s "$T/ssh.log" ]'
limpiar

echo "3 · Pruebas de backend en rojo: no sube nada"
preparar; commit_nuevo; export C22_CMD_PRUEBAS_BACKEND="false"; correr
esperar "sale con error" '[ $CODIGO -ne 0 ]'
esperar "dice Pruebas en rojo" 'echo "$SALIDA" | grep -qi "pruebas en rojo"'
esperar "no hace push" '[ "$(origin_main)" = "$BASE" ]'
esperar "no llama al servidor" '[ ! -s "$T/ssh.log" ]'
limpiar

echo "4 · Pruebas de la app en rojo: no sube nada"
preparar; commit_nuevo; export C22_CMD_PRUEBAS_APP="false"; correr
esperar "sale con error" '[ $CODIGO -ne 0 ]'
esperar "no hace push" '[ "$(origin_main)" = "$BASE" ]'
esperar "no llama al servidor" '[ ! -s "$T/ssh.log" ]'
limpiar

echo "5 · Camino feliz"
preparar; commit_nuevo; LOCAL="$(git rev-parse HEAD)"; correr
esperar "sale con 0" '[ $CODIGO -eq 0 ]'
esperar "hace push de main" '[ "$(origin_main)" = "$LOCAL" ]'
esperar "corre deploy.sh en la carpeta del servidor" 'grep -q "servidor-falso" "$T/ssh.log" && grep "deploy.sh" "$T/ssh.log" | grep -q "/srv/c22"'
esperar "verifica la API" 'grep -q "https://c22.ejemplo.test/api/v1/whatsapp/bot-status" "$T/curl.log"'
esperar "dice Despliegue verificado" 'echo "$SALIDA" | grep -qi "despliegue verificado"'
esperar "sin versión nueva de la app no pide repartir APK" '! echo "$SALIDA" | grep -q "APK"'
limpiar

echo "6 · El servidor quedó en otro commit"
preparar; commit_nuevo; echo "0000000000000000000000000000000000000000" > "$T/servidor_despues"; correr
esperar "sale con error" '[ $CODIGO -ne 0 ]'
esperar "dice que quedó en otro commit" 'echo "$SALIDA" | grep -qi "otro commit"'
limpiar

echo "7 · deploy.sh falla en el servidor"
preparar; commit_nuevo; echo 1 > "$T/ssh_deploy_exit"; correr
esperar "sale con error" '[ $CODIGO -ne 0 ]'
esperar "dice que falló en el servidor" 'echo "$SALIDA" | grep -qi "falló en el servidor"'
limpiar

echo "8 · La API no responde después del deploy"
preparar; commit_nuevo; echo 22 > "$T/curl_exit"; correr
esperar "sale con error" '[ $CODIGO -ne 0 ]'
esperar "dice que la API no responde" 'echo "$SALIDA" | grep -qi "no responde"'
limpiar

echo "9 · Cambió la versión de la app: recuerda repartir el APK"
preparar; printf 'name: app\nversion: 1.6.1+8\n' > frontend/puntofrio_app/pubspec.yaml; git add -A; git commit -q -m "version"; correr
esperar "sale con 0" '[ $CODIGO -eq 0 ]'
esperar "recuerda el APK con la versión nueva" 'echo "$SALIDA" | grep "APK" | grep -q "1.6.1+8"'
limpiar

echo "10 · --simular no sube ni toca el servidor"
preparar; commit_nuevo; correr --simular
esperar "sale con 0" '[ $CODIGO -eq 0 ]'
esperar "no hace push" '[ "$(origin_main)" = "$BASE" ]'
esperar "no llama al servidor" '[ ! -s "$T/ssh.log" ]'
esperar "muestra el plan" 'echo "$SALIDA" | grep -qi "deploy.sh"'
limpiar

echo "11 · --sin-pruebas avisa y sigue"
preparar; commit_nuevo; export C22_CMD_PRUEBAS_BACKEND="false"; export C22_CMD_PRUEBAS_APP="false"; correr --sin-pruebas
esperar "sale con 0" '[ $CODIGO -eq 0 ]'
esperar "avisa que va sin pruebas" 'echo "$SALIDA" | grep -qi "sin pruebas"'
limpiar

echo "12 · Ya desplegado (servidor = local): no repite el deploy"
preparar; correr
esperar "sale con 0" '[ $CODIGO -eq 0 ]'
esperar "dice que ya está al día" 'echo "$SALIDA" | grep -qi "al día"'
esperar "no corre deploy.sh" '! grep -q "deploy.sh" "$T/ssh.log"'
limpiar

echo
echo "Resultado: $PASAN pasan, $FALLAN fallan"
[ "$FALLAN" -eq 0 ]

#!/usr/bin/env bash
# Revisión (SOLO LECTURA) de archivos sobrantes en el servidor de C22.
#
# No borra, no mueve y no ejecuta nada de lo que revisa: solo lista, mide y muestra
# las primeras líneas de los archivos sospechosos, tapando contraseñas, claves y tokens.
#
# Uso en la Terminal del cPanel:
#   cd ~/c22.ribersoft.com && git pull origin main && bash scripts/hosting/revisar_limpieza.sh
# Pegar la salida completa a Claude para decidir qué se borra.

set -u
RAIZ="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$RAIZ" || exit 1

titulo() { printf '\n===== %s =====\n' "$1"; }

# Muestra las primeras N líneas de un archivo de texto tapando secretos.
mostrar() {
  local archivo="$1" lineas="${2:-15}"
  if [ ! -f "$archivo" ]; then echo "  (no existe)"; return; fi
  if ! grep -Iq . "$archivo" 2>/dev/null; then echo "  (binario, no se muestra)"; return; fi
  head -n "$lineas" "$archivo" \
    | sed -E 's/((pass(word)?|pwd|secret|token|api[_-]?key|key|clave)[^=:>]*[=:>][[:space:]]*).*/\1[OCULTO]/I' \
    | sed 's/^/  | /'
}

medida() { du -sh "$1" 2>/dev/null | cut -f1; }
fecha()  { date -r "$1" '+%Y-%m-%d %H:%M' 2>/dev/null || stat -c '%y' "$1" 2>/dev/null | cut -c1-16; }

titulo "1. Estado de git"
echo "Commit: $(git log --oneline -1)"
git status --short --untracked-files=normal

titulo "2. Archivos y carpetas no versionados (tamaño, última modificación)"
git status --porcelain --untracked-files=normal | awk '$1=="??"{print $2}' | while read -r ruta; do
  printf '  %-60s %8s  %s\n' "$ruta" "$(medida "$ruta")" "$(fecha "$ruta")"
done

titulo "3. Qué carpeta sirve la web (.htaccess de la raíz)"
echo "--- .htaccess"
mostrar .htaccess 40
echo "--- .htaccess.bak"
mostrar .htaccess.bak 40

titulo "4. Cambio local en backend/public/.htaccess (diferencia con el repo)"
git --no-pager diff --stat backend/public/.htaccess
git --no-pager diff backend/public/.htaccess | head -60 | sed 's/^/  | /'

titulo "5. Archivos de prueba que se pueden abrir desde internet"
for f in test.php hola.html backend/public/test.php; do
  echo "--- $f  ($(medida "$f"), $(fecha "$f"))"
  mostrar "$f" 25
done

titulo "6. Copia de Laravel en la raíz (¿la usa el sitio?)"
for f in artisan composer.json public/index.php routes/api.php; do
  echo "--- $f  ($(fecha "$f"))"
  mostrar "$f" 8
done
echo "--- .env de la raíz: solo nombres de variables, sin valores"
if [ -f .env ]; then cut -d= -f1 .env | grep -v '^#' | grep -v '^$' | tr '\n' ' '; echo; else echo "  (no existe)"; fi
echo "--- ¿Alguien referencia la raíz en vez de backend/? (cron del bot)"
grep -RIl --include='*.sh' -e 'c22.ribersoft.com/artisan' -e 'c22.ribersoft.com/public' scripts 2>/dev/null || echo "  (ninguna referencia en scripts/)"

titulo "7. Carpetas grandes y logs (cuota de disco)"
for d in frontend/node_modules scratch storage backend/storage/logs scripts/whatsapp_bot error_log backend/error_log backend/public/error_log scripts/whatsapp_bot/bot_salida.log scripts/whatsapp_bot/bot_watchdog.log; do
  [ -e "$d" ] && printf '  %-45s %8s  %s\n' "$d" "$(medida "$d")" "$(fecha "$d")"
done
echo "--- Últimas 5 líneas de error_log de la raíz"
[ -f error_log ] && tail -n 5 error_log | cut -c1-200 | sed 's/^/  | /'

titulo "8. Assets de la web no versionados (builds viejos)"
ls -la backend/public/assets 2>/dev/null | grep -c 'index-' | xargs echo "  archivos index-* en backend/public/assets:"
echo "  index.html apunta a:"
grep -oE 'assets/index-[A-Za-z0-9_-]+\.(js|css)' backend/public/index.html 2>/dev/null | sed 's/^/    /'

titulo "Fin de la revisión (no se cambió nada)"

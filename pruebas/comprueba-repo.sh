#!/usr/bin/env bash
# Comprueba el repositorio antes de publicar un cambio.
#
#   pruebas/comprueba-repo.sh
#
# Git lo ejecuta solo en cada push si se activa una vez: git config core.hooksPath .githooks
# Un cambio publicado llega a todos los equipos. Esto evita los fallos que más caros salen:
#   1. un secreto en el repositorio
#   2. un cambio sin firma, que los puestos rechazarían
#   3. una MAC repetida o mal escrita
#   4. un archivo con un error de sintaxis
# No sustituye a probar el cambio en un equipo.
set -uo pipefail
cd "$(git rev-parse --show-toplevel)" || exit 2

fallos=0
bien() { printf '  bien   %s\n' "$1"; }
mal()  { printf '  FALLO  %s\n' "$1"; fallos=$((fallos + 1)); }

echo "Comprobaciones antes de publicar"

# 1. Secretos: claves privadas y resúmenes de contraseña, o archivos que no deben salir del portátil.
# shellcheck disable=SC2016  # los $ son parte del patrón, no variables
patron='BEGIN [A-Z ]*PRIVATE KEY|\$(5|6|y|gy)\$[./A-Za-z0-9$=,]{8,}|grub\.pbkdf2\.sha512\.[0-9]+\.[0-9A-F]{8,}'
contenido=$(git grep -lE "$patron" -- . || true)
nombres=$(git ls-files -- '*.key' '*.clave' '*.iso' 'instalacion/usb.conf' ':(glob)**/secretos*.yml' \
  ':!roles/servidor/tasks/secretos.yml' || true)
if [[ -z $contenido && -z $nombres ]]; then
  bien "sin contraseñas ni claves privadas"
else
  mal "hay un secreto en: $(tr '\n' ' ' <<<"$contenido $nombres")"
  echo "         Si ya se ha publicado, borrarlo no basta: hay que cambiar esa clave o contraseña."
fi

# 2. Firma: la misma comprobación que hace cada puesto con ansible-pull --verify-commit.
if git -c gpg.format=ssh -c gpg.ssh.allowedSignersFile=roles/pull/files/firmantes \
     verify-commit HEAD 2>/dev/null; then
  bien "el último commit está firmado por alguien de 'firmantes'"
else
  mal "los puestos rechazarían el último commit: no está firmado, o la clave no está en roles/pull/files/firmantes"
fi

# 3. Inventario: formato de las MAC y repetidas. No mira las líneas comentadas.
macs=$(sed 's/#.*//' inventario/hosts.yml | grep -oE 'mac:[^},]*' | sed -E "s/mac:|[\"' ]//g" | tr 'A-F' 'a-f')
malas=$(grep -vE '^([0-9a-f]{2}:){5}[0-9a-f]{2}$' <<<"$macs" | tr '\n' ' ')
repetidas=$(sort <<<"$macs" | uniq -d | tr '\n' ' ')
if [[ -z ${malas// /} && -z ${repetidas// /} ]]; then
  bien "$(grep -c . <<<"$macs") direcciones MAC, sin errores ni repetidas"
else
  mal "inventario/hosts.yml: MAC mal escritas [ ${malas}] o repetidas [ ${repetidas}]"
fi

# 4. Sintaxis: la misma que comprobaría cada puesto, pero antes de publicar.
if command -v ansible-playbook >/dev/null; then
  if salida=$(ansible-playbook --syntax-check identidad.yml local.yml 2>&1); then
    bien "sintaxis de lo que aplican los puestos"
  else
    mal "error de sintaxis:"
    tail -n 15 <<<"$salida"
  fi
else
  echo "  --     sintaxis sin comprobar: instala ansible-core"
fi

echo
if ((fallos)); then
  echo "No publiques todavía: $fallos comprobación(es) con fallo."
  exit 1
fi
echo "Todo bien. Prueba el cambio en un equipo antes de darlo por bueno."

#!/bin/sh
# Installs the latest Quota, or replaces the one already installed:
#   curl -fsSL https://github.com/vacodoceo/quota/raw/main/install.sh | sh
set -eu

ZIP=https://github.com/vacodoceo/quota/releases/latest/download/Quota.zip
APPS=/Applications

fail() {
  echo "$1" >&2
  exit 1
}

# Runs only once the whole script has been downloaded.
main() {
  [ "$(uname)" = Darwin ] || fail "Quota es una app para Mac."
  [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 14 ] || fail "Quota necesita macOS 14 o superior."
  [ -w "$APPS" ] || fail "No tienes permiso para instalar en $APPS. Usa una cuenta de administrador."

  folder=$(mktemp -d)
  trap 'rm -rf "$folder"' EXIT

  echo "Descargando Quota…"
  curl -fsSL -o "$folder/Quota.zip" "$ZIP" || fail "No se pudo descargar. Revisa tu conexión y prueba de nuevo."
  ditto -x -k "$folder/Quota.zip" "$folder"
  codesign --verify --deep --strict "$folder/Quota.app" || fail "La descarga llegó dañada. Prueba de nuevo."

  if pkill -x Quota; then sleep 1; fi
  rm -rf "$APPS/Quota.app"
  mv "$folder/Quota.app" "$APPS/"
  open "$APPS/Quota.app"
  echo "Listo. Haz clic en los personajes de la barra de menú y aprieta Activar para recibir los avisos."
}

main

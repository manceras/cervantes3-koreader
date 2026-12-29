#!/bin/sh
# flatten.sh -- Aplana todos los .epub de la SD a una sola carpeta (para que KOReader
# los ordene por nombre = autor/saga), rescata los .sdr (progreso de lectura) junto a
# su libro, y limpia carpetas vacías.
#
# Pensado para correr EN el lector (busybox sh). Dos formas:
#   # por el servidor SSH de KOReader (puerto 2222, root sin contraseña):
#   sshpass -p '' ssh -p 2222 -o PreferredAuthentications=password \
#     -o PubkeyAuthentication=no root@<IP> 'sh -s' < flatten.sh
#   # o cópialo al lector y ejecútalo:  sh flatten.sh
#
# Variables: SD (por defecto /mnt/sd), DEST (por defecto $SD/Biblioteca).
set -e
SD="${SD:-/mnt/sd}"
DEST="${DEST:-$SD/Biblioteca}"
mkdir -p "$DEST"

# 1) Mueve cada .epub (fuera de DEST) a DEST, resolviendo colisiones de nombre.
find "$SD" -iname '*.epub' ! -path "$DEST/*" | while IFS= read -r f; do
  base=$(basename "$f")
  dest="$DEST/$base"
  if [ -e "$dest" ]; then
    par=$(basename "$(dirname "$f")")
    dest="$DEST/${par} - ${base}"
  fi
  n=1
  while [ -e "$dest" ]; do dest="$DEST/${n}_${base}"; n=$((n + 1)); done
  mv "$f" "$dest"
done

# 2) Rescata los .sdr (KOReader guarda ahí el progreso) a DEST, junto a su libro.
find "$SD" -name '*.sdr' -type d ! -path "$DEST/*" | while IFS= read -r d; do
  mv "$d" "$DEST/" 2>/dev/null || true
done

# 3) Limpia carpetas vacías (respeta DEST y "System Volume Information").
for _ in 1 2 3; do
  find "$SD" -mindepth 1 -type d ! -path "$DEST*" \
    ! -name 'System Volume Information' -empty -delete 2>/dev/null || true
done

echo "epub en $DEST: $(ls "$DEST"/*.epub 2>/dev/null | wc -l)"
echo "epub sueltos fuera: $(find "$SD" -iname '*.epub' ! -path "$DEST/*" | wc -l)"

#!/usr/bin/env python3
"""Reconstruye metadata.calibre tras mover/aplanar la biblioteca.

Calibre deja en el dispositivo un `metadata.calibre` (catálogo que lee su conexión
inalámbrica para saber qué libros hay en el lector). Si mueves los libros, las rutas
(`lpath`) quedan obsoletas y Calibre ve el lector "vacío". Este script reescribe cada
`lpath` para que apunte al fichero real en la carpeta destino, conservando el resto de
metadatos (título, autor, saga, portada, uuid...).

Empareja por NOMBRE DE FICHERO (basename), que es lo que el aplanado conserva.

Uso:
  python3 rebuild_calibre_metadata.py \
      --metadata metadata.calibre \
      --files biblioteca_ls.txt \       # listado (uno por línea) o un directorio
      --out    metadata.nuevo.calibre \
      [--prefix ""]                      # prefijo para lpath (vacío = solo el nombre)

Luego copia el `--out` como `metadata.calibre` (y el `driveinfo.calibre`) dentro de la
carpeta que configures como "inbox" de Calibre en KOReader.
"""
import argparse
import json
import os
import sys


def load_files(path):
    if os.path.isdir(path):
        return set(os.listdir(path))
    with open(path, encoding="utf-8", errors="replace") as f:
        return set(line.rstrip("\n") for line in f if line.strip())


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--metadata", required=True, help="metadata.calibre de origen")
    ap.add_argument("--files", required=True, help="directorio destino o listado de ficheros")
    ap.add_argument("--out", required=True, help="metadata.calibre de salida")
    ap.add_argument("--prefix", default="", help="prefijo para lpath (p.ej. 'Biblioteca/'); vacío = solo el nombre")
    a = ap.parse_args()

    with open(a.metadata, encoding="utf-8") as f:
        data = json.load(f)
    files = load_files(a.files)

    prefix = a.prefix
    if prefix and not prefix.endswith("/"):
        prefix += "/"

    changed, missing = 0, []
    for d in data:
        base = os.path.basename(d.get("lpath") or "")
        if base in files:
            d["lpath"] = prefix + base
            changed += 1
        else:
            missing.append(d.get("lpath"))

    with open(a.out, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)

    print(f"registros: {len(data)} | reescritos: {changed} | sin match: {len(missing)}")
    for m in missing[:10]:
        print("  (sin fichero):", m)

    meta_bases = {os.path.basename(d.get("lpath") or "") for d in data}
    extra = [x for x in files if x.lower().endswith(".epub") and x not in meta_bases]
    if extra:
        print(f"epubs en la carpeta SIN registro en metadata: {len(extra)}")
        for e in extra[:10]:
            print("   ", e)

    if missing:
        print("\nAviso: hay registros cuyo fichero no existe en la carpeta; revísalos.",
              file=sys.stderr)


if __name__ == "__main__":
    main()

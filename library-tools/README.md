# library-tools

Utilidades para ordenar la biblioteca del lector y hacer que **Calibre vea los libros
que ya hay en el Cervantes** por su conexión inalámbrica.

## El problema

- KOReader ordena por **nombre de fichero/carpeta**, no por metadatos. Si nombras los
  libros con la plantilla de Calibre `Autor - [Saga NN] Título`, tenerlos en **una
  sola carpeta** hace que salgan agrupados por autor y saga.
- Al **mover** los libros a esa carpeta, el `metadata.calibre` que Calibre dejó en la
  SD queda con **rutas viejas**. La **conexión inalámbrica** de Calibre lee ese índice
  del "inbox" y, como cada libro apunta a una ruta que ya no existe, KOReader lo
  descarta y Calibre ve el lector **vacío**.

## Flujo

1. **Aplana** los epub (en el lector):

   ```sh
   sshpass -p '' ssh -p 2222 -o PreferredAuthentications=password \
     -o PubkeyAuthentication=no root@<IP_DEL_LECTOR> 'sh -s' < flatten.sh
   ```

   Deja todos los `.epub` en `/mnt/sd/Biblioteca`, rescata los `.sdr` (progreso) y
   limpia carpetas vacías.

2. **Saca** de la SD el `metadata.calibre` viejo y el listado de la carpeta:

   ```sh
   SSH="sshpass -p '' ssh -p 2222 -o PreferredAuthentications=password -o PubkeyAuthentication=no root@<IP>"
   $SSH 'cat /mnt/sd/metadata.calibre'      > metadata.calibre
   $SSH 'ls -1 /mnt/sd/Biblioteca'          > biblioteca_ls.txt
   $SSH 'cat /mnt/sd/driveinfo.calibre'     > driveinfo.calibre
   ```

3. **Reconstruye** el índice con las rutas nuevas (lpath = solo el nombre, porque el
   inbox será la propia carpeta `Biblioteca`):

   ```sh
   python3 rebuild_calibre_metadata.py \
     --metadata metadata.calibre --files biblioteca_ls.txt \
     --out metadata.nuevo.calibre          # --prefix "" (por defecto)
   ```

4. **Copia** el índice corregido y el `driveinfo.calibre` **dentro** de la carpeta:

   ```sh
   $SSH "cat > /mnt/sd/Biblioteca/metadata.calibre"  < metadata.nuevo.calibre
   $SSH "cat > /mnt/sd/Biblioteca/driveinfo.calibre" < driveinfo.calibre
   ```

5. En **KOReader**: *Menú → Calibre → **Set inbox folder*** → elige `Biblioteca`.
   En **Calibre** (PC): *Conectar/compartir → Iniciar conexión inalámbrica*; en
   KOReader *Calibre → Wireless connection → Conectar*. Calibre ya muestra tus libros.

## Notas

- KOReader (plugin Calibre, `metadata.lua`) comprueba que cada libro existe en
  `inbox/ + lpath`; si no, lo descarta. Por eso las rutas deben ser reales.
- El `inbox_dir` se guarda en `G_reader_settings` como `inbox_dir` cuando usas
  *"Set inbox folder"*. No lo edites a mano con KOReader abierto (reescribe sus
  settings al salir).
- Si enviaste algún libro por Calibre wireless **con otra plantilla de nombre**, no
  tendrá registro en el índice viejo; el script te lista esos "huérfanos" para que les
  añadas una entrada si quieres.

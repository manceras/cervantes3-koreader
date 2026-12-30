# bq Cervantes 3 → firmware de desarrolladores + KOReader

Guía y utilidades para convertir un **bq Cervantes 3** (lector de tinta electrónica,
modelo `e60qh2`) de serie en uno con **acceso root/SSH** y **KOReader**, con la
biblioteca ordenada y las estadísticas de lectura sincronizadas a un panel propio.

Es la documentación de un proceso real, hecho sobre un Cervantes 3 con **bqOS 6.0.3**
(firmware de fábrica de 26/08/2016). Incluye los pasos, los scripts y los parches
que usé, saneados de cualquier dato personal.

> ⚠️ **Aviso.** Modificar el firmware **anula la garantía** y conlleva **riesgo de
> dejar el lector inservible (brick)**. Los servidores de autorización de bq llevan
> años caídos, así que esto depende de firmware y métodos **de la comunidad**. Hazlo
> bajo tu responsabilidad, con la batería cargada, y **prepara antes la vía de
> recuperación** (abajo). Yo no redistribuyo el firmware de bq ni binarios con
> secretos: enlazo las fuentes originales.

---

## Índice

1. [Qué necesitas](#qué-necesitas)
2. [Fase 1 — Firmware de desarrolladores (root)](#fase-1--firmware-de-desarrolladores-root)
3. [Fase 2 — Instalar KOReader](#fase-2--instalar-koreader)
4. [Fase 3 — Ordenar la biblioteca y que Calibre la vea](#fase-3--ordenar-la-biblioteca-y-que-calibre-la-vea)
5. [Fase 4 — Botón Home: 1 pulsación = inicio, 2 = suspender](#fase-4--botón-home)
6. [Fase 5 — Estadísticas de lectura en un panel propio](#fase-5--estadísticas-de-lectura-en-un-panel-propio)
7. [Recuperación y riesgos](#recuperación-y-riesgos)
8. [Fuentes y créditos](#fuentes-y-créditos)

---

## Qué necesitas

- Un **bq Cervantes 3** (`e60qh2`). Mira tu versión en *Ajustes → Información del
  dispositivo*. Esta guía se hizo sobre la **6.0.3**; otras versiones pueden variar.
- Una **microSD** (p. ej. 16 GB) y un lector de tarjetas en el PC.
- Un PC con Linux (los scripts son `bash` + `python3`; usan `nmap` y `sshpass`).
- Paciencia con la **Wi-Fi**: bajo KOReader, el lector apaga la Wi-Fi al suspender,
  así que solo es accesible por SSH en ventanas cortas (cuando abres la pantalla del
  servidor SSH). Varios scripts aquí reintentan con `nmap -p2222` hasta engancharlo.

---

## Fase 1 — Firmware de desarrolladores (root)

El Cervantes 3 corre un Linux cerrado (Debian Wheezy, kernel 3.0.35). La comunidad
publicó un **firmware "hackers"/de desarrolladores** que habilita **telnet (puerto 23)
con root sin contraseña** y permite instalar KOReader.

### 1.1. Antes de nada: la red de seguridad

Descarga y guarda **el firmware de restauración de fábrica** de tu versión
(`regular_fw_restore_Cervantes3_603.zip` para la 6.0.3). Es tu marcha atrás si algo
sale mal. Verifica su hash contra el publicado en el hilo de MobileRead.

### 1.2. Conseguir el firmware de desarrolladores

- Hilo de referencia en **MobileRead** (foro bq/Cervantes): busca
  *"Cervantes developer / hacker firmware"*. Ahí están los enlaces y los **hashes**
  oficiales — **verifica siempre el hash** de lo que descargues.
- Existe un **mirror en archive.org** (`bq-fnac-cervantes-dev-firmware`) con los
  `hackers_update_Cervantes3_<version>.zip` y las imágenes de restauración.

> No subo aquí esos ficheros: son de bq/terceros. Usa las fuentes de arriba y
> comprueba los hashes antes de flashear.

### 1.3. Flashear por microSD

1. En la microSD (FAT32), crea una carpeta `bqupdate/` y descomprime dentro el
   `hackers_update_...zip`, de modo que queden:
   ```
   bqupdate/update.img
   bqupdate/update.asc
   ```
2. Apaga el lector. Mete la microSD.
3. Enciéndelo manteniendo **Home + Power** hasta que arranque el actualizador.
4. Deja que termine (pasa por *"preparando/verificando actualización"* →
   *"actualización finalizada con éxito"*). **No lo toques durante el proceso.**
5. Reinicia. Ahora verás **"Opciones de desarrollo"** disponibles y tendrás **telnet**.

### 1.4. Primer acceso

Con el lector en la **interfaz de fábrica** (no KOReader) y la Wi-Fi conectada,
activa telnet en las opciones de desarrollo y entra desde el PC:

```bash
telnet <IP_DEL_LECTOR>      # usuario root, contraseña vacía
```

Rutas útiles: la memoria interna es `/mnt/private`, la microSD `/mnt/sd`.

---

## Fase 2 — Instalar KOReader

[KOReader](https://github.com/koreader/koreader) es un lector potentísimo (estadísticas
locales, sincronización con Calibre por Wi-Fi, diccionarios, etc.).

1. Descarga la build para Cervantes: `koreader-cervantes-<versión>.zip` de las
   [releases de KOReader](https://github.com/koreader/koreader/releases).
2. Cópiala al lector y descomprímela en `/mnt/private/koreader`:
   ```sh
   # en el lector (telnet). Si no hay 'unzip', instálalo desde los deps de la
   # comunidad (paquetes .deb de armel) o descomprime en el PC y copia la carpeta.
   cd /mnt/private && unzip /ruta/koreader-cervantes-XXXX.zip
   ```
3. **Arranque automático de KOReader.** Haz copia de `/etc/rc.local` y haz que lance
   el arranque "standalone" de KOReader:
   ```sh
   cp /etc/rc.local /etc/rc.local.backup
   # que rc.local ejecute /mnt/private/koreader/koreader.sh (o koreader-standalone.sh)
   ```
   El `koreader.sh` hace un bucle que **relanza KOReader al salir**, así que para
   aplicar cambios basta con *Menú → Exit → Restart KOReader*.

Bajo KOReader, el acceso remoto cambia: KOReader trae su **propio servidor SSH**
(dropbear) en el **puerto 2222**, root sin contraseña. Lo activas en
*Menú → red → SSH server*. (El telnet del punto anterior solo existe en la interfaz
de fábrica.)

> ⚠️ **Importante:** KOReader mantiene el Wi-Fi (y por tanto el SSH) vivo **solo
> mientras tienes abierta esa pantalla de *Menú → red***. Si la cierras, al suspender
> el lector apaga el Wi-Fi y el SSH se cae. Para trabajar por SSH durante un rato,
> deja esa sección del menú abierta; si pierdes el acceso, vuelve a abrirla. Además la
> IP suele cambiar (DHCP), por eso los scripts reintentan con `nmap -p2222` hasta
> engancharlo.

```bash
# conectarte al KOReader del lector:
sshpass -p '' ssh -p 2222 -o PreferredAuthentications=password \
  -o PubkeyAuthentication=no root@<IP_DEL_LECTOR>
```

El `statistics.sqlite3` de KOReader vive en
`/mnt/private/koreader/settings/statistics.sqlite3`.

---

## Fase 3 — Ordenar la biblioteca y que Calibre la vea

KOReader ordena por **nombre de fichero y carpeta**, no por metadatos. Si gestionas
los libros con **Calibre** y los nombras con la plantilla
`Autor - [Saga NN] Título`, basta con **tenerlos todos en una carpeta plana** para
que KOReader los muestre agrupados por autor y, dentro de cada autor, por saga.

En [`library-tools/`](library-tools/) tienes:

- **`flatten.sh`** — aplana todos los `.epub` de la SD a una sola carpeta
  `Biblioteca/`, resolviendo colisiones de nombre, y **rescata los `.sdr`** (donde
  KOReader guarda tu progreso de lectura) junto a su libro.
- **`rebuild_calibre_metadata.py`** — tras mover libros, el `metadata.calibre` que
  Calibre dejó en la SD queda con **rutas viejas** y Calibre ve el lector "vacío" por
  la **conexión inalámbrica**. Este script **reconstruye `metadata.calibre`**
  conservando todos tus metadatos (título, autor, saga, portada…) y solo **corrige
  las rutas** a la carpeta nueva.

Flujo resumido (ver [`library-tools/README.md`](library-tools/README.md) para el detalle):

1. `flatten.sh` → todos los epub en `/mnt/sd/Biblioteca`.
2. `rebuild_calibre_metadata.py` → genera un `metadata.calibre` corregido.
3. Copia `metadata.calibre` **y** `driveinfo.calibre` dentro de `/mnt/sd/Biblioteca`.
4. En KOReader: *Menú → Calibre → **Set inbox folder*** → elige `Biblioteca`.
5. En Calibre (PC): *Conectar/compartir → Iniciar conexión inalámbrica*; en KOReader
   *Calibre → Wireless connection → Conectar*. Ahora Calibre muestra tus libros.

> KOReader valida que cada libro del índice existe en `inbox/ + lpath`; si no, lo
> descarta. Por eso las rutas del `metadata.calibre` deben apuntar a ficheros reales.

---

## Fase 4 — Botón Home

El Cervantes 3 tiene **una sola tecla física** (keycode 61 → "Home"). El parche
[`koreader-patches/2-home-double-suspend.lua`](koreader-patches/2-home-double-suspend.lua)
convierte esa única tecla en tres gestos:

| Gesto | Acción |
|-------|--------|
| 1 pulsación corta | acción Home original (explorador de archivos) |
| 2 pulsaciones | suspender (se despierta con el botón de encendido) |
| mantener pulsado (≥0,5 s) | encender / apagar la luz (frontlight) |

Como el botón es `gpio-keys` **sin autorepeat**, el patch mide el tiempo entre el
evento `KeyPress` (pulsar) y `KeyRelease` (soltar) para distinguir el "mantener
pulsado", y una ventana de 0,4 s para distinguir 1 de 2 toques. Incluye una red de
seguridad: si el evento de soltar no llegara, abre el explorador igualmente.

Instalación:

```sh
# copia el .lua a la carpeta de user patches del lector y reinicia KOReader
mkdir -p /mnt/private/koreader/patches
cp 2-home-double-suspend.lua /mnt/private/koreader/patches/
# Menú → Exit → Restart KOReader
```

El prefijo `2-` hace que se aplique en prioridad *late* (tras cargar la UI). Si un
user patch falla, KOReader **no se rompe**: muestra un aviso y sigue.

> Coste: la pulsación simple tarda ~0,4 s en abrir el explorador (hay que esperar por
> si llega una segunda pulsación). Ajusta `HOLD_MS` y `DOUBLE_MS` en el `.lua` a tu gusto.

---

## Fase 5 — Estadísticas de lectura en un panel propio

KOReader registra cada sesión de lectura en `statistics.sqlite3`. Con un pequeño
panel web puedes verlas (tiempo, páginas, rachas, progreso por libro, reto anual) y
hasta comparar varias personas en una "liga".

👉 **El panel y el uploader están en su propio repositorio:**
**[manceras/cervantes3-panel](https://github.com/manceras/cervantes3-panel)**
(repositorio aparte; si está en privado, el enlace dará 404 hasta hacerlo público).

Resumen de cómo sube las stats el Cervantes (el detalle, en ese repo):

- El sistema del lector es de 2016: su `wget` **no habla el TLS moderno** de un
  certificado Let's Encrypt y **no trae `curl`**. Por eso el panel usa un **binario
  Go estático con los certificados raíz embebidos** que corre *en el propio lector* y
  sube por HTTPS desde cualquier red, disparado por un **userpatch de KOReader** cada
  15 min mientras lees. (Alternativa: un script "puente" que saca el sqlite por SSH
  desde el PC y lo sube.)

---

## Recuperación y riesgos

- **Brick recuperable:** si el lector se queda en bucle o no arranca, vuelve a flashear
  por microSD con el **firmware de restauración de fábrica** (mismo método Home+Power).
- **Copia de tu partición** antes de trastear (por telnet, con el lector de fábrica):
  puedes volcar la partición de datos con `dd` a la microSD como seguro extra.
- **Progreso de lectura:** vive en carpetas `.sdr` junto a cada libro. Si mueves
  libros, mueve también su `.sdr` (el `flatten.sh` ya lo hace).
- **Riesgo real:** el momento delicado es el flasheo. Una vez en el firmware de
  desarrolladores sobre 6.0.3, el riesgo del día a día es bajo y es recuperable.

---

## Fuentes y créditos

- **KOReader** — <https://github.com/koreader/koreader>
- **MobileRead**, foros de bq/Cervantes — firmware de desarrolladores y de
  restauración, con sus hashes (fuente autorizada; **verifica los hashes**).
- Mirror en **archive.org**: `bq-fnac-cervantes-dev-firmware`.
- **Calibre** — <https://calibre-ebook.com> (gestión de biblioteca y envío inalámbrico).
- Repo oficial de bq con fuentes del dispositivo: <https://github.com/bq/cervantes>.

Esta guía documenta un proceso concreto para que a alguien más le ahorre tiempo. No
está afiliada a bq ni a KOReader. Úsala con cabeza y haz copias de seguridad.

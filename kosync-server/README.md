# kosync-server — KOSync self-host para KOReader

Servidor **compatible con KOSync** (la sincronización de progreso de lectura de
KOReader) para alojarlo tú mismo, sin depender del servidor oficial
`sync.koreader.rocks` (que a veces está caído). Sincroniza **la posición de
lectura** de cada libro entre dispositivos (p. ej. Cervantes 3 ↔ móvil Android).

> No confundir con el **panel de estadísticas**: KOSync solo guarda *dónde vas*
> en cada documento (un porcentaje/posición), no el histórico de minutos, rachas
> ni páginas. Son cosas independientes y complementarias.

## Qué implementa

Los 4 endpoints que habla el plugin `kosync` de KOReader (ver su `api.json`):

| Método | Ruta | Para qué | Respuesta |
|--------|------|----------|-----------|
| POST | `/users/create` | registro `{username, password}` | 201 / 402 |
| GET | `/users/auth` | login (cabeceras `x-auth-*`) | 200 / 401 |
| PUT | `/syncs/progress` | subir progreso | 200 / 401 |
| GET | `/syncs/progress/:document` | bajar progreso | 200 / 401 |
| GET | `/healthcheck` | estado | 200 |

**Autenticación**: cabeceras `x-auth-user` y `x-auth-key`, donde
`x-auth-key = md5(password)`. KOReader calcula ese md5 **en el cliente**, así que
el servidor **nunca ve la contraseña real** (solo su md5). Es el esquema del
protocolo KOSync; va sobre HTTPS y solo sincroniza posiciones de lectura.

Sin dependencias externas: Python 3 stdlib + SQLite. Un fichero: `kosync_server.py`.

## Probar en local

```sh
KOSYNC_PORT=7299 python3 kosync_server.py &
KEY=$(printf '%s' 'miclave' | md5sum | cut -d' ' -f1)
curl -s -X POST localhost:7299/users/create -d "{\"username\":\"yo\",\"password\":\"$KEY\"}"
curl -s localhost:7299/users/auth -H "x-auth-user: yo" -H "x-auth-key: $KEY"
```

Variables: `KOSYNC_DB` (ruta del SQLite), `KOSYNC_HOST` (def. `127.0.0.1`),
`KOSYNC_PORT` (def. `7200`).

## Desplegar (detrás de Caddy)

1. Copia `kosync_server.py` a la VM (p. ej. `/home/USUARIO/kosync/`).
2. Instala el servicio con [`kosync.service`](kosync.service) (ajusta `User` y
   rutas), `systemctl enable --now kosync`.
3. Añade el bloque de [`Caddyfile.snippet`](Caddyfile.snippet) a tu Caddy para
   publicar `sync.TUDOMINIO` → `127.0.0.1:7200`, **sin basic_auth** y con el
   emisor **Let's Encrypt** (el CA bundle de KOReader no trae ZeroSSL).
4. Crea el registro **DNS** `sync.TUDOMINIO` → IP de la VM.

## Configurar KOReader (Cervantes y móvil)

1. Menú → Herramientas → **Progress sync** → **Custom sync server** →
   `https://sync.TUDOMINIO`
2. **Register / Login** → Register (usuario + contraseña; se crean en *tu* servidor).
3. Activa **Automatically keep documents in sync** y, en el móvil, haz **Login**
   con la misma cuenta. Abre el mismo libro en ambos.

## Copia de seguridad

Todo el estado está en el SQLite (`kosync.sqlite3`): usuarios (con md5, no la
contraseña) y la última posición por documento. Haz copia de ese fichero.

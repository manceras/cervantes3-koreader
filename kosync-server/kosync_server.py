#!/usr/bin/env python3
"""Servidor KOSync-compatible (self-host) para KOReader.

Implementa los 4 endpoints que habla el plugin `kosync` de KOReader:
  POST /users/create          registro  {username, password}        -> 201 | 402
  GET  /users/auth            login (cabeceras x-auth-*)            -> 200 | 401
  PUT  /syncs/progress        subir progreso de lectura            -> 200 | 401
  GET  /syncs/progress/:doc   bajar progreso de un documento       -> 200 | 401
  GET  /healthcheck           estado                               -> 200

Autenticación: cabeceras `x-auth-user` y `x-auth-key`, donde
`x-auth-key = md5(password)`. KOReader calcula ese md5 en el cliente, así que
este servidor NUNCA ve la contraseña real (solo su md5).

Almacenamiento: SQLite. Sin dependencias externas (solo stdlib), igual que el
servidor del panel. Pensado para ir detrás de Caddy (TLS) y SIN basic_auth
(KOReader trae su propia autenticación por cabeceras).

Variables de entorno:
  KOSYNC_DB    ruta del SQLite (por defecto junto a este fichero)
  KOSYNC_HOST  interfaz de escucha (por defecto 127.0.0.1, detrás de Caddy)
  KOSYNC_PORT  puerto (por defecto 7200)
"""
import json
import os
import sqlite3
import time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

_HERE = os.path.dirname(os.path.abspath(__file__))
DB_PATH = os.environ.get("KOSYNC_DB", os.path.join(_HERE, "kosync.sqlite3"))
HOST = os.environ.get("KOSYNC_HOST", "127.0.0.1")
PORT = int(os.environ.get("KOSYNC_PORT", "7200"))
CONTENT_TYPE = "application/json"


def db():
    conn = sqlite3.connect(DB_PATH, timeout=10)
    conn.execute("PRAGMA journal_mode=WAL")
    conn.execute("PRAGMA busy_timeout=5000")
    conn.execute(
        "CREATE TABLE IF NOT EXISTS users("
        "username TEXT PRIMARY KEY, userkey TEXT NOT NULL)"
    )
    conn.execute(
        "CREATE TABLE IF NOT EXISTS progress("
        "username TEXT NOT NULL, document TEXT NOT NULL, progress TEXT, "
        "percentage REAL, device TEXT, device_id TEXT, timestamp INTEGER, "
        "PRIMARY KEY(username, document))"
    )
    return conn


class Handler(BaseHTTPRequestHandler):
    server_version = "kosync-selfhost/1.0"
    protocol_version = "HTTP/1.1"

    def _send(self, code, obj):
        body = json.dumps(obj).encode("utf-8")
        self.send_response(code)
        self.send_header("Content-Type", CONTENT_TYPE)
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def _read_body(self):
        try:
            n = int(self.headers.get("Content-Length") or 0)
        except ValueError:
            return {}
        if n <= 0:
            return {}
        try:
            return json.loads(self.rfile.read(n) or b"{}")
        except Exception:
            return {}

    def _auth(self, conn):
        user = self.headers.get("x-auth-user")
        key = self.headers.get("x-auth-key")
        if not user or not key:
            return None
        row = conn.execute(
            "SELECT userkey FROM users WHERE username=?", (user,)
        ).fetchone()
        if row and row[0] == key:
            return user
        return None

    def log_message(self, *args):  # sin log por request
        pass

    # --- GET -------------------------------------------------------------
    def do_GET(self):
        path = self.path.split("?", 1)[0]
        if path == "/healthcheck":
            return self._send(200, {"state": "OK"})
        conn = db()
        try:
            if path == "/users/auth":
                if self._auth(conn):
                    return self._send(200, {"authorized": "OK"})
                return self._send(401, {"code": 2001, "message": "Unauthorized"})
            if path.startswith("/syncs/progress/"):
                user = self._auth(conn)
                if not user:
                    return self._send(401, {"code": 2001, "message": "Unauthorized"})
                doc = path[len("/syncs/progress/"):]
                row = conn.execute(
                    "SELECT document, progress, percentage, device, device_id, timestamp "
                    "FROM progress WHERE username=? AND document=?",
                    (user, doc),
                ).fetchone()
                if not row:
                    return self._send(200, {})
                return self._send(200, {
                    "username": user,
                    "document": row[0],
                    "progress": row[1],
                    "percentage": row[2],
                    "device": row[3],
                    "device_id": row[4],
                    "timestamp": row[5],
                })
            return self._send(404, {"code": 404, "message": "Not found"})
        finally:
            conn.close()

    # --- POST ------------------------------------------------------------
    def do_POST(self):
        path = self.path.split("?", 1)[0]
        conn = db()
        try:
            if path == "/users/create":
                b = self._read_body()
                username = (b.get("username") or "").strip()
                userkey = b.get("password") or ""   # ya es md5(password)
                if not username or not userkey:
                    return self._send(400, {"code": 2003, "message": "Invalid request"})
                exists = conn.execute(
                    "SELECT 1 FROM users WHERE username=?", (username,)
                ).fetchone()
                if exists:
                    return self._send(402, {
                        "code": 2002,
                        "message": "Username is already registered.",
                    })
                conn.execute(
                    "INSERT INTO users(username, userkey) VALUES(?, ?)",
                    (username, userkey),
                )
                conn.commit()
                return self._send(201, {"username": username})
            return self._send(404, {"code": 404, "message": "Not found"})
        finally:
            conn.close()

    # --- PUT -------------------------------------------------------------
    def do_PUT(self):
        path = self.path.split("?", 1)[0]
        conn = db()
        try:
            if path == "/syncs/progress":
                user = self._auth(conn)
                if not user:
                    return self._send(401, {"code": 2001, "message": "Unauthorized"})
                b = self._read_body()
                doc = b.get("document")
                if not doc:
                    return self._send(400, {"code": 2003, "message": "Invalid request"})
                ts = int(time.time())
                conn.execute(
                    "INSERT INTO progress("
                    "username, document, progress, percentage, device, device_id, timestamp) "
                    "VALUES(?, ?, ?, ?, ?, ?, ?) "
                    "ON CONFLICT(username, document) DO UPDATE SET "
                    "progress=excluded.progress, percentage=excluded.percentage, "
                    "device=excluded.device, device_id=excluded.device_id, "
                    "timestamp=excluded.timestamp",
                    (user, doc, str(b.get("progress") or ""), b.get("percentage"),
                     b.get("device"), b.get("device_id"), ts),
                )
                conn.commit()
                return self._send(200, {"document": doc, "timestamp": ts})
            return self._send(404, {"code": 404, "message": "Not found"})
        finally:
            conn.close()


def main():
    db().close()  # crea las tablas al arrancar
    srv = ThreadingHTTPServer((HOST, PORT), Handler)
    print("kosync-selfhost escuchando en http://%s:%d (db: %s)" % (HOST, PORT, DB_PATH))
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()

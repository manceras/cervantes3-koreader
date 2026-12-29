-- _dev_run_stats.lua  (herramienta de desarrollo, NO es un patch)
--
-- Genera el PNG del screensaver de estadísticas SIN reiniciar KOReader,
-- replicando el arranque mínimo de reader.lua. Útil para iterar el diseño:
-- editas _stats_screensaver.lua, lo copias al dispositivo, y ejecutas:
--
--   cd /mnt/private/koreader && ./luajit /tmp/_dev_run_stats.lua
--
-- Luego descargas /mnt/private/koreader/settings/stats_screensaver.png.
-- (Inicializa el device, así que puede dar un parpadeo en la pantalla.)
io.stdout:setvbuf("line")
os.setlocale("C", "numeric")
require("setupkoenv")
local DataStorage = require("datastorage")
G_defaults = require("luadefaults"):open()
G_reader_settings = require("luasettings"):open(DataStorage:getDataDir() .. "/settings.reader.lua")
local Device = require("device")
local CanvasContext = require("document/canvascontext")
CanvasContext:init(Device)
local M = dofile("/mnt/private/koreader/patches/_stats_screensaver.lua")
local Screen = Device.screen
local W, H = Screen:getWidth(), Screen:getHeight()
local ok = M.generate(W, H)
print("generate ->", tostring(ok), "W=" .. W, "H=" .. H, "OUT=" .. M.OUT_PATH)

-- 2-screensaver-stats.lua
--
-- Pantalla de suspensión con estadísticas de lectura (heatmap estilo GitHub +
-- números: libros del año, páginas, racha; y libro actual con barra).
--
-- Prefijo "2-" = etapa "late" de userpatch (tras UIManager; con G_reader_settings
-- y el device ya listos). OJO: "3-" y superiores NO se ejecutan en KOReader.
--
-- La lógica de generación está en _stats_screensaver.lua (compartida con un
-- runner standalone para iterar el diseño). Este patch solo engancha el
-- Screensaver: regenera el PNG justo antes de mostrarlo y lo usa como imagen.
--
-- Convive con 2-reading-sync.lua (del panel): NO toca Device:_beforeSuspend,
-- solo Screensaver:setup.

local ok_patch, err_patch = pcall(function()
    local Screensaver = require("ui/screensaver")
    local lfs = require("libs/libkoreader-lfs")
    local logger = require("logger")

    local M = dofile("/mnt/private/koreader/patches/_stats_screensaver.lua")

    local orig_setup = Screensaver.setup
    function Screensaver:setup(event, event_message)
        orig_setup(self, event, event_message)
        local ok = M.regenerate()
        if ok and lfs.attributes(M.OUT_PATH, "mode") == "file" then
            self.screensaver_type = "random_image"
            self.image = nil
            self.image_file = M.OUT_PATH
            self.screensaver_background =
                G_reader_settings:readSetting("screensaver_img_background") or "black"
        end
    end

    M.regenerate() -- genera una vez al cargar, para tener imagen ya disponible
    logger.info("stats-screensaver: patch cargado")
end)

if not ok_patch then
    local InfoMessage = require("ui/widget/infomessage")
    local UIManager = require("ui/uimanager")
    UIManager:show(InfoMessage:new{
        text = "Error en 2-screensaver-stats.lua:\n" .. tostring(err_patch),
    })
end

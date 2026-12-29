-- 2-home-double-suspend.lua
-- User patch para bq Cervantes 3 (KOReader v2026.07.1).
-- La tecla física Home (keycode 61) ya abre el file browser con una pulsación.
-- Este patch añade: DOBLE pulsación de Home -> suspender el lector.
--
-- Coste: una pulsación simple tarda DOUBLE_INTERVAL segundos en abrir el
-- navegador (hay que esperar por si llega una segunda pulsación).
--
-- Instalar en: /mnt/private/koreader/patches/2-home-double-suspend.lua
-- El prefijo "2-" hace que se aplique en prioridad "late" (tras UIManager listo).

local UIManager = require("ui/uimanager")
local logger = require("logger")

local DOUBLE_INTERVAL = 0.4  -- ventana (segundos) para detectar la doble pulsación

local pending = false
local scheduled = nil

local function cancelPending()
    if scheduled then
        UIManager:unschedule(scheduled)
        scheduled = nil
    end
    pending = false
end

local function suspendNow()
    cancelPending()
    local eh = UIManager.event_handlers
    if eh and eh.Suspend then
        eh.Suspend()
    end
end

local function wrapOnHome(class, name)
    if not class or type(class.onHome) ~= "function" then
        logger.warn("[home-double-suspend] " .. tostring(name) .. " no tiene onHome, se omite")
        return
    end
    local orig = class.onHome
    class.onHome = function(self, ...)
        if pending then
            -- segunda pulsacion dentro de la ventana -> suspender
            suspendNow()
            return true
        end
        pending = true
        local args = { ... }
        local n = select("#", ...)
        scheduled = function()
            scheduled = nil
            pending = false
            -- pulsacion simple: comportamiento original (abrir file browser)
            orig(self, unpack(args, 1, n))
        end
        UIManager:scheduleIn(DOUBLE_INTERVAL, scheduled)
        return true
    end
end

local ok_r, ReaderUI = pcall(require, "apps/reader/readerui")
if ok_r then wrapOnHome(ReaderUI, "ReaderUI") end

local ok_f, FileManager = pcall(require, "apps/filemanager/filemanager")
if ok_f then wrapOnHome(FileManager, "FileManager") end

logger.info("[home-double-suspend] patch aplicado (doble Home = suspender)")

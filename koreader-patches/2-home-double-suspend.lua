-- 2-home-double-suspend.lua
-- Botón Home (la única tecla física del bq Cervantes 3) bajo KOReader:
--   * 1 pulsación corta  -> acción Home original (explorador de archivos)
--   * 2 pulsaciones       -> suspender
--   * mantener pulsado     -> encender / apagar la luz (frontlight)
--
-- El botón es gpio-keys SIN autorepeat: KOReader emite un evento KeyPress al
-- pulsar y KeyRelease al soltar. Medimos la duración entre ambos para detectar
-- el "mantener pulsado", y una ventana corta para distinguir 1 vs 2 toques.
--
-- Red de seguridad: si por lo que sea el evento KeyRelease no llegara, un
-- temporizador abre el explorador igualmente (el botón nunca se queda muerto).
-- Un fallo en un user patch no rompe KOReader (solo muestra un aviso).
--
-- Instalar en: /mnt/private/koreader/patches/2-home-double-suspend.lua
-- El prefijo "2-" hace que se aplique en prioridad "late" (tras UIManager listo).

local ok, err = pcall(function()
    local ReaderUI    = require("apps/reader/readerui")
    local FileManager = require("apps/filemanager/filemanager")
    local UIManager   = require("ui/uimanager")
    local Device      = require("device")
    local time        = require("ui/time")

    local HOLD_MS     = 500    -- mantenido >= esto      -> encender/apagar luz
    local DOUBLE_MS   = 400    -- dos toques dentro de esto -> suspender
    local FALLBACK_MS = 2000   -- red de seguridad si no llega el "soltar"

    local press_time    -- time.now() de la última pulsación de Home
    local tap_pending   -- hay un toque simple esperando por si llega un segundo
    local single_fn     -- callback del toque simple (token para cancelarlo)
    local fallback_fn   -- callback de la red de seguridad (token)

    local function toggleLight()
        if UIManager.event_handlers and UIManager.event_handlers.Light then
            UIManager.event_handlers.Light()
        else
            local p = Device:getPowerDevice()
            if p and p.toggleFrontlight then p:toggleFrontlight() end
        end
    end

    local function doSuspend()
        if UIManager.event_handlers and UIManager.event_handlers.Suspend then
            UIManager.event_handlers.Suspend()
        end
    end

    local function cancelSingle()
        if single_fn then UIManager:unschedule(single_fn); single_fn = nil end
    end

    local function cancelFallback()
        if fallback_fn then UIManager:unschedule(fallback_fn); fallback_fn = nil end
    end

    local function patch(widget_class)
        local orig_home = widget_class.onHome
        if not orig_home then return end

        -- KeyPress: marca el inicio de la pulsación y arma la red de seguridad.
        widget_class.onHome = function(self)
            press_time = time.now()
            cancelFallback()
            local w = self
            local fn
            fn = function()
                -- Si llegamos aquí es que el "soltar" nunca se procesó:
                -- abrimos el explorador para no dejar el botón muerto.
                if fallback_fn == fn and press_time then
                    press_time = nil
                    tap_pending = false
                    fallback_fn = nil
                    cancelSingle()
                    orig_home(w)
                end
            end
            fallback_fn = fn
            UIManager:scheduleIn(FALLBACK_MS / 1000, fn)
            return true
        end

        -- KeyRelease: al soltar decide según la duración y el nº de toques.
        widget_class.onKeyRelease = function(self, key)
            if not (key and key.key == "Home") then return end
            if not press_time then return end
            local dt = time.to_ms(time.now() - press_time)
            press_time = nil
            cancelFallback()

            if dt >= HOLD_MS then            -- mantener pulsado -> luz
                cancelSingle(); tap_pending = false
                toggleLight()
                return true
            end

            if tap_pending then              -- segundo toque -> suspender
                cancelSingle(); tap_pending = false
                doSuspend()
            else                             -- primer toque -> esperar 2º
                tap_pending = true
                local w = self
                local fn
                fn = function()
                    if tap_pending and single_fn == fn then
                        tap_pending = false
                        single_fn = nil
                        orig_home(w)         -- acción Home original (explorador)
                    end
                end
                single_fn = fn
                UIManager:scheduleIn(DOUBLE_MS / 1000, fn)
            end
            return true
        end
    end

    patch(ReaderUI)
    patch(FileManager)
end)

if not ok then
    local UIManager = require("ui/uimanager")
    local InfoMessage = require("ui/widget/infomessage")
    UIManager:show(InfoMessage:new{ text = "Home patch error:\n" .. tostring(err) })
end

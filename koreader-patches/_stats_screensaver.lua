-- _stats_screensaver.lua
--
-- Librería (no es un patch: el nombre empieza por "_" para que userpatch NO lo
-- ejecute solo). La usa 2-screensaver-stats.lua, y también un runner standalone
-- para iterar el diseño sin reiniciar KOReader.
--
-- Genera un PNG con estadísticas de lectura (heatmap estilo GitHub + números
-- grandes + libro actual) a partir del statistics.sqlite3 local.

local Blitbuffer = require("ffi/blitbuffer")
local Font = require("ui/font")
local TextWidget = require("ui/widget/textwidget")
local SQ3 = require("lua-ljsqlite3/init")
local DataStorage = require("datastorage")
local logger = require("logger")

local M = {}

local DB_PATH = DataStorage:getSettingsDir() .. "/statistics.sqlite3"
local OUT_PATH = DataStorage:getSettingsDir() .. "/stats_screensaver.png"
local HEATMAP_WEEKS = 18
local WINDOW_DAYS = 400

M.OUT_PATH = OUT_PATH

-- Colores (BB8: 0 negro .. 255 blanco)
local C = Blitbuffer.Color8
local WHITE = Blitbuffer.COLOR_WHITE
local BLACK = Blitbuffer.COLOR_BLACK
local GRAY = C(0x70)
local LGRAY = C(0xAA)
local RULE = C(0xDD)
local SHADES = { C(0xE6), C(0xC2), C(0x8F), C(0x58), C(0x20) } -- [1]=día sin lectura

------------------------------------------------------------------
-- Datos
------------------------------------------------------------------
local function fetch_stats()
    local now = os.time()
    local nd = os.date("*t", now)
    local year_start = os.time({ year = nd.year, month = 1, day = 1, hour = 0, min = 0, sec = 0 })
    local year_end = os.time({ year = nd.year + 1, month = 1, day = 1, hour = 0, min = 0, sec = 0 })
    local window_start = now - WINDOW_DAYS * 86400

    local conn = SQ3.open(DB_PATH)

    local secs, pages, days = conn:rowexec(string.format(
        "SELECT COALESCE(SUM(duration),0), "
        .. "COUNT(DISTINCT id_book||'-'||page), "
        .. "COUNT(DISTINCT strftime('%%Y-%%m-%%d',start_time,'unixepoch','localtime')) "
        .. "FROM page_stat WHERE start_time>=%d AND start_time<%d",
        year_start, year_end))

    local libros = conn:rowexec(string.format(
        "SELECT COUNT(DISTINCT b.id) FROM book b "
        .. "JOIN page_stat p ON p.id_book=b.id "
        .. "WHERE p.start_time>=%d AND p.start_time<%d "
        .. "AND b.pages>0 AND b.total_read_pages>=b.pages*0.98",
        year_start, year_end))

    local res = conn:exec(string.format(
        "SELECT strftime('%%Y-%%m-%%d',start_time,'unixepoch','localtime') d, "
        .. "SUM(duration) s FROM page_stat WHERE start_time>=%d GROUP BY d",
        window_start))

    local btitle, bpages, bread = conn:rowexec(
        "SELECT title, pages, total_read_pages FROM book "
        .. "ORDER BY last_open DESC LIMIT 1")

    conn:close()

    local daymap = {}
    if res and res.d then
        for i = 1, #res.d do
            daymap[res.d[i]] = tonumber(res.s[i]) or 0
        end
    end

    local streak = 0
    local probe = now
    local today = os.date("%Y-%m-%d", now)
    if not daymap[today] or daymap[today] <= 0 then
        probe = now - 86400
    end
    while true do
        local d = os.date("%Y-%m-%d", probe)
        if daymap[d] and daymap[d] > 0 then
            streak = streak + 1
            probe = probe - 86400
        else
            break
        end
    end

    -- Posición real de lectura del libro actual (percent_finished del sidecar),
    -- no las páginas "pasadas": si has saltado por el índice, esto refleja dónde estás.
    local bpercent
    local lastfile = G_reader_settings and G_reader_settings:readSetting("lastfile")
    if lastfile then
        local okds, DocSettings = pcall(require, "docsettings")
        if okds and DocSettings:hasSidecarFile(lastfile) then
            local ds = DocSettings:open(lastfile)
            bpercent = ds:readSetting("percent_finished")
            local dp = ds:readSetting("doc_pages")
            if dp and (tonumber(bpages) or 0) <= 0 then bpages = dp end
        end
    end

    return {
        year = nd.year,
        libros = tonumber(libros) or 0,
        pages = tonumber(pages) or 0,
        mins = math.floor((tonumber(secs) or 0) / 60),
        days = tonumber(days) or 0,
        streak = streak,
        daymap = daymap,
        now = now,
        book = {
            title = btitle,
            pages = tonumber(bpages) or 0,
            read = tonumber(bread) or 0,
            percent = bpercent,
        },
    }
end

------------------------------------------------------------------
-- Dibujo
------------------------------------------------------------------
local function group_thousands(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1."):reverse()
    return (out:gsub("^%.", ""))
end

local function draw(st, W, H)
    local bb = Blitbuffer.new(W, H, Blitbuffer.TYPE_BB8)
    bb:fill(WHITE)

    local function rect(x, y, w, h, col)
        bb:paintRect(math.floor(x), math.floor(y), math.floor(w), math.floor(h), col)
    end
    local function text(x, y, s, size, bold, col, max_w)
        local tw = TextWidget:new{
            text = tostring(s),
            face = Font:getFace("cfont", size),
            bold = bold or false,
            fgcolor = col or BLACK,
            max_width = max_w,
        }
        tw:paintTo(bb, math.floor(x), math.floor(y))
        local sz = tw:getSize()
        tw:free()
        return sz.w, sz.h
    end
    local function measure(s, size, bold)
        local tw = TextWidget:new{ text = tostring(s), face = Font:getFace("cfont", size), bold = bold or false }
        local sz = tw:getSize()
        tw:free()
        return sz.w, sz.h
    end

    local M_ = math.floor(W * 0.07)
    local y = M_

    local _, lh = text(M_, y, "Mi lectura · " .. st.year, 20, false, GRAY)
    y = y + lh + math.floor(H * 0.012)

    local hero_sz = math.floor(H * 0.072)
    local hw, hh = text(M_, y, st.libros, hero_sz, true, BLACK)
    text(M_ + hw + math.floor(W * 0.03), y + math.floor(hh * 0.30), "libros\neste año", 20, false, GRAY)
    local hero_bottom = y + hh

    -- Columna derecha: dos pares (valor grande + etiqueta) apilados sin solaparse.
    local col_sz = math.floor(H * 0.03)
    local ry = y + math.floor(H * 0.004)
    local function right_pair(value, label)
        local vw, vh = measure(value, col_sz, true)
        text(W - M_ - vw, ry, value, col_sz, true, BLACK)
        ry = ry + math.floor(vh * 0.86)
        local lw, lh2 = measure(label, 18, false)
        text(W - M_ - lw, ry, label, 18, false, GRAY)
        ry = ry + lh2 + math.floor(H * 0.016)
    end
    right_pair(group_thousands(st.pages), "páginas")
    right_pair(tostring(st.streak), "días de racha")

    y = math.max(hero_bottom, ry) + math.floor(H * 0.02)
    rect(M_, y, W - 2 * M_, 2, RULE)
    y = y + math.floor(H * 0.03)

    local _, hm_lh = text(M_, y, "Últimos meses", 18, false, GRAY)
    y = y + hm_lh + math.floor(H * 0.02)

    local cols = HEATMAP_WEEKS
    local gap = math.max(2, math.floor(W * 0.006))
    local cell = math.floor((W - 2 * M_ - (cols - 1) * gap) / cols)
    local gx = M_
    local gy = y
    local now = st.now
    local wd = tonumber(os.date("%w", now))
    local iso = (wd + 6) % 7
    local start_t = now - iso * 86400 - (cols - 1) * 7 * 86400

    for c = 0, cols - 1 do
        for r = 0, 6 do
            local day_t = start_t + (c * 7 + r) * 86400
            if day_t <= now then
                local d = os.date("%Y-%m-%d", day_t)
                local sec = st.daymap[d] or 0
                local lvl = 1
                if sec > 0 then
                    local m = sec / 60
                    lvl = (m < 10 and 2) or (m < 25 and 3) or (m < 45 and 4) or 5
                end
                rect(gx + c * (cell + gap), gy + r * (cell + gap), cell, cell, SHADES[lvl])
            end
        end
    end
    local grid_h = 7 * (cell + gap)
    y = gy + grid_h + math.floor(H * 0.006)

    local leg = cell
    local lgap = gap
    local lx = W - M_ - (5 * (leg + lgap)) - measure("más", 16, false)
    local mw = measure("menos ", 16, false)
    text(lx - mw, y, "menos", 16, false, LGRAY)
    for i = 1, 5 do
        rect(lx + (i - 1) * (leg + lgap), y, leg, leg, SHADES[i])
    end
    text(lx + 5 * (leg + lgap) + lgap, y, "más", 16, false, LGRAY)

    y = y + leg + math.floor(H * 0.05)

    rect(M_, y, W - 2 * M_, 2, RULE)
    y = y + math.floor(H * 0.025)
    text(M_, y, "Leyendo ahora", 18, false, GRAY)
    y = y + math.floor(H * 0.03)
    if st.book.title then
        local _, th = text(M_, y, st.book.title, 26, false, BLACK, W - 2 * M_)
        y = y + th + math.floor(H * 0.018)
    end
    local barh = math.floor(H * 0.011)
    local barw = W - 2 * M_
    -- Progreso real: posición (percent_finished) si la hay; si no, páginas leídas.
    local pct
    if st.book.percent then
        pct = math.min(1, math.max(0, st.book.percent))
    elseif st.book.pages > 0 then
        pct = math.min(1, st.book.read / st.book.pages)
    else
        pct = 0
    end
    rect(M_, y, barw, barh, C(0xE6))
    rect(M_, y, barw * pct, barh, C(0x28))
    y = y + barh + math.floor(H * 0.012)
    text(M_, y, string.format("%d%%", math.floor(pct * 100 + 0.5)), 18, false, GRAY)
    if st.book.pages > 0 then
        local cur_page = math.floor(pct * st.book.pages + 0.5)
        local pg = string.format("pág. %d de %d", cur_page, st.book.pages)
        local pw = measure(pg, 18, false)
        text(W - M_ - pw, y, pg, 18, false, GRAY)
    end

    bb:writePNG(OUT_PATH)
    bb:free()
    return true
end

------------------------------------------------------------------
-- API
------------------------------------------------------------------
function M.generate(W, H)
    local ok, st = pcall(fetch_stats)
    if not ok or not st then
        logger.warn("stats-screensaver: fetch failed:", st)
        return false
    end
    local ok2, err = pcall(draw, st, W, H)
    if not ok2 then
        logger.warn("stats-screensaver: draw failed:", err)
        return false
    end
    return true
end

function M.regenerate()
    local Screen = require("device").screen
    return M.generate(Screen:getWidth(), Screen:getHeight())
end

return M

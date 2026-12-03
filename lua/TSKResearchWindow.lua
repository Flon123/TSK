---------------------------------------------------------------------------
-- TSK research tree window -- stage 1 (08.11): display + live state + tooltips.
-- v7 (user: "окантовка как у интерфейса фракции"): the engine mini-map frame
-- is hidden and replaced by the faction-skinned orders-panel texture -- the
-- same skin the unit info panel and the compact research bar already use.
-- v6 (08.11, user: "у неё своя рамка, скейл работает с любого угла"): the
-- shell is now the ENGINE Window class -- the same one the minimap uses
-- (mini-map-brd frame textures, native title drag, 8-point resize from any
-- border/corner, pin button, close button, automatic position/size prefs via
-- SaveWindowLocation). All hand-rolled chrome (title bar, corner handle,
-- manual prefs) is gone. Content (plates/lines/tooltip) lives inside
-- Win:GetClientGroup() and rebuilds on resize release (OnResizeSet).
-- Also: plates now show the REAL research icons from the lab build panel
-- (construction.lua path /icons/units/<ID>_icon.dds, faction-specific ids,
-- files shipped in hook/textures/ui/common/icons/units/).
-- v5 (08.11, playtest): straight rows instead of the honeycomb, plates
-- widened for the text; resize handle rebound; sim sync uses a plain counter
-- -- the GetGameTick() call killed the snapshot in the sim env.
-- v4 (08.11, playtest): lines under the plates; ScaleNumber for UI scale.
-- Engine gotchas honored here (see memory gaf-maui-depth-clicks): constant
-- big Depth, never GetTopmostDepth; every control gets coordinates at birth.
---------------------------------------------------------------------------
local UIUtil = import('/lua/ui/uiutil.lua')
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Window = import('/lua/maui/window.lua').Window
local Checkbox = import('/lua/maui/checkbox.lua').Checkbox
local okSlider, SliderMod = pcall(import, '/lua/maui/slider.lua')
local IntegerSlider = okSlider and SliderMod and SliderMod.IntegerSlider or false
local okEdit, EditMod = pcall(import, '/lua/maui/edit.lua')
local EditCtrl = okEdit and EditMod and EditMod.Edit or false
local okDragger, DraggerMod = pcall(import, '/lua/maui/dragger.lua')
local Dragger = okDragger and DraggerMod and DraggerMod.Dragger or false

-- ===== static tree data (verified against the code 08.11) =====
local Tiers = {
    {code = 1, name = 'Исследование T1',           cost = 2500,  desc = 'разблокировка тех T1 · 3:00'},
    {code = 2, name = 'Исследование T2',           cost = 4000,  desc = 'переход на T2 · 6:00'},
    {code = 3, name = 'Исследование T3',           cost = 8000,  desc = 'переход на T3 · 10:00'},
    {code = 4, name = 'Исследование эксп. ур. T4', cost = 22000, desc = 'переход на T4 · 15:00'},
    {code = 5, name = 'Исследование T4 (доп.)',   cost = 40000, desc = 'доп. исследование T4', },
}
local Lines = {
    {n = 1,  ru = 'Заводы',              d = 'Усиление заводов',                  c = {1200, 1500, 2000, 3000, 4000}, extra = true},
    {n = 2,  ru = 'Инженеры',            d = 'Усиление инженеров',                c = {1200, 1500, 2000, 3000, 4000}},
    -- line 3 removed: commander upgrades are separate enhancement researches.
    {n = 4,  ru = 'Наземные — скорость', d = 'Мобильность наземных юнитов',       c = {1200, 2000, 3000, 5000, 10000}},
    {n = 5,  ru = 'Наземные — живучесть', d = 'Прочность и реген наземных юнитов', c = {1500, 2500, 4000, 6000, 15000}},
    {n = 6,  ru = 'Наземные — оружие',   d = 'Оружие наземных юнитов',            c = {1500, 2500, 4000, 6000, 15000}},
    {n = 7,  ru = 'Воздух — скорость',   d = 'Мобильность воздушных юнитов',      c = {1200, 2000, 3000, 5000, 10000}},
    {n = 8,  ru = 'Воздух — живучесть',  d = 'Прочность и реген воздушных юнитов', c = {1500, 2500, 4000, 6000, 15000}},
    {n = 9,  ru = 'Воздух — оружие',     d = 'Оружие воздушных юнитов',           c = {1500, 2500, 4000, 6000, 15000}},
    {n = 10, ru = 'Флот — скорость',     d = 'Мобильность водных юнитов',         c = {1200, 2000, 3000, 5000, 10000}},
    {n = 11, ru = 'Флот — живучесть',    d = 'Прочность и реген водных юнитов',   c = {1500, 2500, 4000, 6000, 15000}},
    {n = 12, ru = 'Флот — оружие',       d = 'Оружие водных юнитов',              c = {1500, 2500, 4000, 6000, 15000}},
    {n = 13, ru = 'Турели — оружие',     d = 'Усиление турелей (оружейное)',      c = {1800, 3000, 4000, 6000, 15000}},
    {n = 14, ru = 'Турели — живучесть',  d = 'Прочность турелей',                 c = {1500, 2500, 3000, 5000, 10000}},
}
-- tooltips: full effect text per line per level (buffs are REPLACE: the value
-- at a level is the TOTAL, not a bonus on top of the previous level)
local Tips = {}
Tips[1] = function(i)
    if i == 5 then return 'Прочность строений +60%, БП заводов +50%, купол завода 8000 HP' end
    local t = 'Прочность строений +' .. (i * 10) .. '%, БП заводов +' .. (i * 10) .. '%'
    if i == 4 then t = t .. ', купол завода 5000 HP' end
    return t
end
Tips[2] = function(i)
    local hp, bp = i * 20, i * 10
    local sh = {0, 200, 400, 600, 1000}
    if i == 5 then hp, bp = 100, 60 end
    local t = 'Прочность инженеров +' .. hp .. '%, БП +' .. bp .. '%'
    if sh[i] > 0 then t = t .. ', личный щит ' .. sh[i] .. ' HP' end
    return t
end
Tips[3] = function(i) return '' end
Tips[4] = function(i)
    return 'Скорость +' .. (i * 6) .. '%, разгон +' .. (i * 5) .. '%, поворот +' .. (i * 2) .. '%, перезарядка −' .. (5 + i * 10) .. '%'
end
Tips[5] = function(i)
    if i == 5 then return 'Прочность +150%, реген +15/сек' end
    return 'Прочность +' .. (i * 25) .. '%, реген +' .. (i * 2) .. '/сек'
end
Tips[6] = function(i)
    local dm, ra, rng = i * 10, i * 5, i * 4
    if i == 5 then dm, ra, rng = 60, 30, 20 end
    return 'Урон +' .. dm .. '%, радиус урона +' .. ra .. '%, дальность +' .. rng .. '%'
end
Tips[7] = function(i)
    local t
    if i == 4 then t = {8, 20, 20, 20}
    elseif i == 5 then t = {10, 25, 28, 25}
    else t = {i * 2, i * 5, i * 4, i * 5} end
    return 'Скорость +' .. t[1] .. '%, разгон +' .. t[2] .. '%, поворот +' .. t[3] .. '%, перезарядка −' .. t[4] .. '%'
end
Tips[8] = function(i)
    if i == 5 then return 'Прочность +50%, реген +8/сек' end
    return 'Прочность +' .. (i * 10) .. '%, реген +' .. i .. '/сек'
end
Tips[9] = function(i)
    local dm, ra, rng = i * 6, i * 2, i * 3
    if i == 5 then dm, ra, rng = 35, 10, 15 end
    return 'Урон +' .. dm .. '%, радиус урона +' .. ra .. '%, дальность +' .. rng .. '%'
end
Tips[10] = function(i)
    local t
    if i == 5 then t = {8, 25, 8, 20}
    else t = {1 + i, i * 5, 1 + i, 3 + i * 3} end
    return 'Скорость +' .. t[1] .. '%, разгон +' .. t[2] .. '%, поворот +' .. t[3] .. '%, перезарядка −' .. t[4] .. '%'
end
Tips[11] = function(i)
    if i == 4 then return 'Прочность +120%, реген +20/сек' end
    if i == 5 then return 'Прочность +180%, реген +25/сек' end
    return 'Прочность +' .. (i * 25) .. '%, реген +' .. (2 + i * 4) .. '/сек'
end
Tips[12] = function(i)
    local rng = {6, 9, 12, 15, 20}
    local ra = {4, 8, 16, 24, 50}
    local dm = {6, 12, 18, 24, 35}
    return 'Дальность +' .. rng[i] .. '%, радиус урона +' .. ra[i] .. '%, урон +' .. dm[i] .. '%'
end
Tips[13] = function(i)
    local dm, ra, rng, rof = i * 5, 5 + i * 5, i * 4, 5 + i * 10
    if i == 5 then dm, ra, rng, rof = 30, 40, 24, 60 end
    return 'Урон +' .. dm .. '%, радиус урона +' .. ra .. '%, дальность +' .. rng .. '%, перезарядка −' .. rof .. '%'
end
Tips[14] = function(i)
    local hp = i * 20
    if i == 5 then hp = 140 end
    return 'Прочность турелей +' .. hp .. '%'
end
local TierTips = {
    [1] = 'Открывает тех T1: стартовые юниты, заводы и все 14 бустов 1-го уровня. Дальше открывает исследование T2.',
    [2] = 'Переход на T2: юниты и заводы второго уровня, бусты 2-го уровня своих линий.',
    [3] = 'Переход на T3: юниты и заводы третьего уровня, бусты 3-го уровня своих линий.',
    [4] = 'Переход на T4: экспериментальные юниты, T4-мэк, бусты 4-го и 5-го уровней своих линий.',
    [5] = 'Дополнительное исследование T4: открывает доступ к завершающим бустам и экспортным проектам.',
}
local PrefixMap = {aeon = 'sar', uef = 'ser', cybran = 'srr', seraphim = 'ssr'}

-- ===== helpers =====
function TSKTrunc(s, n)
    if string.len(s) <= n then return s end
    return string.sub(s, 1, n) .. '...'
end
-- Unit names coming from blueprints often start with <LOC ...> tags. Passing
-- them straight into UIUtil.CreateText produces "malformed loc tag" warnings
-- on every rebuild; strip the tag prefix and keep the readable tail.
local function CleanText(s)
    local out = string.gsub(tostring(s or ''), '<LOC[^>]*>', '')
    return out
end
local function WrapText(s, limit)
    local lines = {}
    local cur = ''
    local word = ''
    local i = 1
    local nLen = string.len(s)
    local function FlushWord()
        if string.len(cur) == 0 then
            cur = word
        elseif string.len(cur) + 1 + string.len(word) <= limit then
            cur = cur .. ' ' .. word
        else
            table.insert(lines, cur)
            cur = word
        end
        word = ''
    end
    while i <= nLen do
        local ch = string.sub(s, i, i)
        if ch == ' ' then
            FlushWord()
        else
            word = word .. ch
        end
        i = i + 1
    end
    FlushWord()
    if string.len(cur) > 0 then table.insert(lines, cur) end
    return lines
end
function TSKPad2(n)
    if n < 10 then return '0' .. n end
    return tostring(n)
end

local Catalog = {list = {}, upgrades = {}, t = 0}

-- Русское имя юнита из локализации мода (hook/loc/RU/strings_db.lua):
-- ключи <unitid>_name. LOC понимает теги <LOC key>fallback — если ключа нет,
-- вернётся fallback. (15.12: названия исследований больше не на английском.)
function TSKRuName(refId, fallback)
    local key = string.lower(tostring(refId or ''))
    if key == '' then return fallback end
    local ok, res = pcall(LOC, '<LOC ' .. key .. '_name>x')
    if ok and res and res ~= '' and res ~= 'x' then return res end
    return fallback
end

-- id юнита-носителя из id исследования: у юнитов это <unitid>rnd.
function TSKUnitIdOfResearchId(id)
    local x = string.lower(tostring(id or ''))
    if string.sub(x, -3) == 'rnd' then return string.sub(x, 1, -4) end
    return false
end

local function ResearchFactionOfId(id)
    local x = string.lower(id or '')
    if string.sub(x, 1, 3) == 'tsk' and string.sub(x, 7, 7) == '9' then
        return string.sub(x, 4, 6)
    end
    local cat = Catalog or {list = {}}
    for _, item in (cat.list or {}) do
        if string.lower(item.id) == x then return item.faction end
    end
    return 'x'
end

-- ===== module state =====
local Win = false
local Content = false           -- group rebuilt on every resize
local Tip = false
local Plates = {}               -- suffix -> plate table {overlay, fill, trackW, data}
local TW = 300
local baseW, baseH = 1600, 828  -- design size in game UI-scale units
local sFactionKeyword = nil
local bLoggedBeatErr = false
local bLoggedNoSync = false
--shadow copy of the last delivered sim snapshot (see the sync section below);
--declared here because plate click handlers read it
local Shadow = {t = -1, done = {}, live = {}, queue = {}, progress = {}, active = false,
    faction = false, drain = {m = 0, e = 0}, recvAt = 0, pending = {},
    disp = {}, dispAt = {}}

-- Ratchet for the visible progress (20.12 user: the bar jumped back and
-- forth). The sim value is monotonic within one research, but every fresh
-- sync resets recvAt, so the old 'elapsed * rate' extrapolation collapsed
-- back to the sim value and climbed again -- a sawtooth. We keep the shown
-- fraction monotonic instead: it never drops below the last shown value,
-- drifts only slightly ahead of the sim value (+8% cap), and resets when the
-- research restarts from zero or completes.
local function TSKRatchetFrac(sid, base, isActive, isDone)
    if isDone then
        Shadow.disp[sid] = nil
        return 1
    end
    base = math.max(0, math.min(1, tonumber(base) or 0))
    local now = CurrentTime()
    local prev = tonumber(Shadow.disp[sid]) or 0
    if base <= 0 and prev > 0 then prev = 0 end
    local lastT = tonumber(Shadow.dispAt[sid]) or now
    local dt = math.max(0, math.min(1, now - lastT))
    local cap = math.min(0.98, base + 0.08)
    local shown = math.min(cap, math.max(base, prev) + dt * 0.05)
    Shadow.disp[sid] = shown
    Shadow.dispAt[sid] = now
    return shown
end
local bLoggedClick = false
local bLoggedDlvErr = false
-- Shared with the construction UI hook: upgrade buttons stay hidden until the
-- matching <unit id>rnd research is finished.
local iLastDoneCount = -1
local iLastCW, iLastCH = -1, -1   -- client size at last BuildContent (resize watch)
-- seven main tabs; each has five tier sub-tabs (T1/T2/T3/experimental/T4)
local sMode = 'buildings'
local sTier = 1
local iPage = 1
local CostById = {}                     -- full research id -> {m, e}
local FactionColors = {ser = 'FF3D7EC4', sar = 'FF72A83D', srr = 'FFC0392B', ssr = 'FF9A5CB6'}
-- One table instead of four separate upvalues. BuildContent was hitting the
-- engine's 32-upvalue limit after the sliders moved into the window. Labels is
-- a list because the same rate now appears in BOTH the compact left panel and
-- the full technology window.
local Rate = {m = 15, e = 15, sent = false,
    labels = {m = {}, e = {}}, views = {m = {}, e = {}}}
local function AddRateLabel(label, key)
    local list = Rate.labels[key]
    -- The full window rebuilds its sliders; keep only the last few label
    -- objects so destroyed ones do not pile up (SetText on them is pcall'd).
    if table.getn(list) >= 8 then table.remove(list, 1) end
    table.insert(list, label)
end

local function AddRateView(view, key)
    local list = Rate.views[key]
    if table.getn(list) >= 8 then table.remove(list, 1) end
    table.insert(list, view)
end

local function UpgradeCost(id, fallbackM)
    local u = Catalog.upgrades and Catalog.upgrades[id]
    if u then return (tonumber(u.m) or fallbackM), (tonumber(u.e) or 0) end
    return fallbackM, 0
end

-- progress shown on the badge is the worse of the two resource ratios,
-- exactly like the progress bars inside the full window
local function HBarFraction(id)
    if not id then return 0 end
    local sid = string.lower(tostring(id))
    local pr = Shadow.progress and Shadow.progress[sid]
    local f = 0
    local c = CostById[sid]
    if pr and c and ((c.m or 0) > 0 or (c.e or 0) > 0) then
        local fm = (c.m or 0) > 0 and ((tonumber(pr.m) or 0) / c.m) or 1
        local fe = (c.e or 0) > 0 and ((tonumber(pr.e) or 0) / c.e) or 1
        f = math.min(fm, fe)
    end
    local activeId = string.lower(tostring(Shadow.active or ''))
    local isDone = Shadow.done and Shadow.done[sid]
    return TSKRatchetFrac(sid, f, sid == activeId, isDone)
end

local function SendResearchRates()
    local fa = GetFocusArmy()
    if not fa or fa <= 0 or not SimCallback then return end
    pcall(function()
        SimCallback({Func = 'TSKResearchSetRates',
            Args = {army = fa, mass = Rate.m, energy = Rate.e}}, false)
    end)
end

local function UpdateHBarLabels()
    local mText = 'Масса: ' .. tostring(Rate.m) .. '%'
    local eText = 'Энергия: ' .. tostring(Rate.e) .. '%'
    for _, label in ipairs(Rate.labels.m) do
        pcall(function() label:SetText(mText) end)
    end
    for _, label in ipairs(Rate.labels.e) do
        pcall(function() label:SetText(eText) end)
    end
    for _, view in ipairs(Rate.views.m) do pcall(view, Rate.m) end
    for _, view in ipairs(Rate.views.e) do pcall(view, Rate.e) end
end

-- 1..100% spending control. The engine IntegerSlider needs real thumb/background
-- textures; with nil ones its value-to-pixel mapping drifted (80% on screen,
-- 100% in the label). This hand-rolled track maps mouse X to the exact value,
-- so the fill/thumb and the printed percent always agree.
local function MakeRateControl(parent, x, y, w, path, key, labelSize, compact)
    local label = UIUtil.CreateText(parent, '', labelSize, UIUtil.bodyFont or 'Arial')
    label:SetColor('FF9FD0A0')
    AddRateLabel(label, key)

    local icon = Bitmap(parent)
    pcall(function()
        if DiskGetFileInfo(path) then icon:SetTexture(path) end
    end)

    local px, py, psz
    local editW = 0
    if EditCtrl then editW = compact and 28 or 36 end
    local tw = w
    if compact then
        psz = 18
        icon.Width:Set(psz)
        icon.Height:Set(psz)
        LayoutHelpers.AtLeftTopIn(icon, parent, x, y)
        LayoutHelpers.AtLeftTopIn(label, parent, x + 22, y + 1)
        -- Compact: label+edit on top row, track below to avoid overlap with right-side button.
        px = x + 22
        py = y + 18
        tw = w
        if editW > 0 then tw = math.max(50, w - editW - 4) end
    else
        local labelH = math.max(8, math.floor(labelSize) + 2)
        local sy = y + labelH + 2
        psz = 22
        icon.Width:Set(psz)
        icon.Height:Set(psz)
        LayoutHelpers.AtLeftTopIn(icon, parent, x, sy)
        LayoutHelpers.AtLeftTopIn(label, parent, x, y)
        px = x + psz + 6
        py = sy + 5
        if editW > 0 then tw = math.max(50, w - editW - 4) end
    end

    local track = Bitmap(parent)
    track:SetSolidColor('FF1B242E')
    track.Width:Set(tw)
    track.Height:Set(12)
    LayoutHelpers.AtLeftTopIn(track, parent, px, py)
    pcall(function()
        track.Depth:Set(function() return parent.Depth() + 1 end)
    end)

    local fill = Bitmap(track)
    fill:SetSolidColor(key == 'm' and 'FF5FA85B' or 'FFC89A2B')
    fill.Height:Set(10)
    LayoutHelpers.AtLeftTopIn(fill, track, 1, 1)

    local thumb = Bitmap(track)
    thumb:SetSolidColor('FFD8E8F5')
    thumb.Width:Set(6)
    thumb.Height:Set(12)
    LayoutHelpers.AtLeftTopIn(thumb, track, 0, 0)

    local numEdit = false
    if EditCtrl then
        pcall(function()
            local e = EditCtrl(parent)
            e:SetForegroundColor('FFE8EEF4')
            e:SetBackgroundColor('FF101820')
            e:SetHighlightForegroundColor('FF101820')
            e:SetHighlightBackgroundColor('FFBFD7EA')
            e:ShowBackground(true)
            e.Width:Set(editW)
            e.Height:Set(compact and 16 or 18)
            e:SetFont(UIUtil.bodyFont or 'Arial', compact and 10 or 11)
            e:SetMaxChars(3)
            e:SetText(tostring(Rate[key] or 0))
            local ex, ey
            if compact then
                ex = px + tw + 4
                ey = y + 16
            else
                ex = px + tw + 4
                ey = y + math.max(8, math.floor(labelSize) + 2) + 2
            end
            LayoutHelpers.AtLeftTopIn(e, parent, ex, ey)
            pcall(function() e.Depth:Set(function() return parent.Depth() + 5 end) end)
            numEdit = e
        end)
    end

    local suppressEdit = false
    local function Refresh(v)
        local n = math.floor(tonumber(v) or 0)
        if n < 1 then n = 1 elseif n > 100 then n = 100 end
        local f = n / 100
        local tw = track.Width()
        local fw = math.floor((tw - 2) * f)
        if fw < 0 then fw = 0 end
        fill.Width:Set(fw)
        local tx = math.floor((tw - 6) * f)
        if tx < 0 then tx = 0 end
        LayoutHelpers.AtLeftTopIn(thumb, track, tx, 0)
        if numEdit then
            suppressEdit = true
            pcall(function() numEdit:SetText(tostring(n)) end)
            suppressEdit = false
        end
    end

    local function Apply(v)
        local n = math.floor(tonumber(v) or 0)
        if n < 1 then n = 1 elseif n > 100 then n = 100 end
        Rate[key] = n
        UpdateHBarLabels()
        SendResearchRates()
        Refresh(n)
    end

    AddRateView(function(v) Refresh(v) end, key)
    UpdateHBarLabels()
    Refresh(Rate[key])

    if numEdit then
        local function ApplyEditText(txt)
            local n = tonumber(string.match(tostring(txt or ''), '%d+'))
            if n then Apply(n) else Refresh(Rate[key]) end
        end
        numEdit.OnEnterPressed = function(self, text)
            ApplyEditText(text)
            return true
        end
        numEdit.OnNonTextKeyPressed = function(self, keycode)
            if keycode == 1 or keycode == 95 then -- Esc on some layouts / numpad Enter is EnterPressed
                ApplyEditText(self:GetText())
            end
            return false
        end
        numEdit.OnCharPressed = function(self, charcode)
            local ch = string.char(charcode)
            if not string.match(ch, '%d') then return true end
            return false
        end
        numEdit.OnLoseKeyboardFocus = function(self)
            ApplyEditText(self:GetText())
            return EditCtrl.OnLoseKeyboardFocus(self)
        end
    end

    local function FromMouse(mx)
        local tw = track.Width()
        if not tw or tw <= 0 then return Rate[key] end
        local f = (mx - track.Left()) / tw
        if f < 0 then f = 0 elseif f > 1 then f = 1 end
        local n = math.floor(f * 100 + 0.5)
        if n < 1 then n = 1 elseif n > 100 then n = 100 end
        return n
    end

    track.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' then
            Apply(FromMouse(event.MouseX))
            if Dragger then
                local okd, d = pcall(function() return Dragger() end)
                if okd and d then
                    d.OnMove = function(ctrl, mx, my) Apply(FromMouse(mx)) end
                    d.OnRelease = function(ctrl, mx, my)
                        Apply(FromMouse(mx))
                        pcall(function() d:Destroy() end)
                    end
                    pcall(function() PostDragger(self:GetRootFrame(), event.KeyCode, d) end)
                end
            end
            return true
        elseif event.Type == 'MouseEnter' or event.Type == 'MouseExit' then
            return true
        end
        return Bitmap.HandleEvent(self, event)
    end

    return {SetValue = function(self, v) Apply(v) end}
end

function TSKLogOnce(msg)
    -- 2026-11-21: routine beacons silenced (window confirmed working by playtests);
    -- error paths elsewhere still log with their own once-flags
    -- LOG('TSK research window: ' .. msg)
end

local function GetFactionKeyword()
    --authoritative source first: the sim snapshot carries the focus army's
    --faction (sim-side GetFactionIndex). The armies-table lookup below fails
    --in the GAF UI env, which silently fell every player back to the Aeon
    --tab (playtest 08.11: a Cybran player's window opened on Aeon).
    -- 2026-12-01: never let a keyword cached in a previous match override the
    -- current snapshot -- that hid UEF FA units (including Percival) in UEF games.
    if Shadow.faction then
        sFactionKeyword = Shadow.faction
        return sFactionKeyword
    end
    if sFactionKeyword then return sFactionKeyword end
    local ok, kw = pcall(function()
        local armies = GetArmiesTable().armies
        local fa = GetFocusArmy()
        if fa <= 0 or not armies[fa] then return nil end
        local info = armies[fa]
        local f = info.faction or info.Faction
        if type(f) == 'string' then return string.lower(f) end
        if type(f) == 'number' then
            local okF, FT = pcall(function() return Factions end)
            if okF and FT and FT[f] and FT[f].Keyword then return string.lower(FT[f].Keyword) end
        end
        return nil
    end)
    if ok and kw then sFactionKeyword = kw end
    if ok then return kw end
    return nil
end

local function FactionColor()
    local pfx = PrefixMap[GetFactionKeyword() or ''] or 'sar'
    return FactionColors[pfx] or FactionColors.ser
end

function TSKNewText(parent, str, size, color)
    local ok, t = pcall(function()
        local s = CleanText(str)
        if string.find(s, '<LOC', 1, true) then s = string.gsub(s, '<LOC[^>]*>', '') end
        local tx = UIUtil.CreateText(parent, s, size, UIUtil.bodyFont or 'Arial')
        tx:SetColor(color)
        return tx
    end)
    if ok then return t end
    return nil
end
function TSKNewBox(parent, color, w, h, lx, ly)
    local b = Bitmap(parent)
    b:SetSolidColor(color)
    b.Width:Set(w)
    b.Height:Set(h)
    LayoutHelpers.AtLeftTopIn(b, parent, lx, ly)
    return b
end

-- ===== active faction =====
-- Only the player's own faction is available. Foreign factions cannot be
-- selected, and the sim rejects any cross-faction research order.
local bTabsDirty = false
-- RU faction names (user 08.11): UEF = ОФЗ («Объединённая фракция Земли»),
-- Aeon = Эоны, Cybran = Кибраны, Seraphim = Серафимы (the old 'ОНЗ' label
-- was unreadable)
local ModeOrder = {'buildings', 'fleet', 'land', 'air', 'special', 'upgrades'}
local ModeNames = {
    buildings = 'Постройки', fleet = 'Флот', land = 'Земля',
    air = 'Воздух', special = 'Специальное', upgrades = 'Апгрейды',
}
-- Пять подвкладок: T1/T2/T3/T4/Эксп. (порядок 12.12: T4 перед экспериментальными).
-- Внутренние tier-значения остались прежними: 4 = экспериментальные, 5 = T4,
-- поэтому отображаемая позиция маппится через TierAt.
local TierNames = {'T1', 'T2', 'T3', 'T4', 'Эксп.'}
local TierAt = {1, 2, 3, 5, 4}
local TierLabel = {}
for pos, val in TierAt do TierLabel[val] = TierNames[pos] end
-- The existing 14 boost lines are kept, but shown four-to-a-tier in the
-- four boost sub-tabs.
local UpgradeLineTier = {
    [1] = 1, [2] = 1,
    [4] = 2, [7] = 2, [10] = 2, [13] = 2,
    [5] = 3, [8] = 3, [11] = 3, [14] = 3,
    [6] = 4, [9] = 4, [12] = 4,
}

local function ActivePrefix()
    -- Hard-wired to the player's faction: no foreign tab can become active.
    return PrefixMap[GetFactionKeyword() or ''] or 'sar'
end

local function UnitMatches(item, prefix)
    if not item or item.faction ~= prefix then return false end
    -- Мины, стены, сапёры и морские инженеры — только во вкладке «Специальное»,
    -- и разбитые по своим техам (T1/T2/T3/...), а не все сразу в каждом тире.
    if item.special then
        local tier = tonumber(item.tier) or 1
        return sMode == 'special' and tier == sTier
    end
    local tier = tonumber(item.tier) or 1
    local cat = item.cat or 'land'
    return cat == sMode and tier == sTier
end

-- ===== vanilla economy panel: fold the research drain into the RED expense =====
-- The sim publishes the ACTUAL mass/energy taken on the last research tick in
-- Shadow.drain. The vanilla economy panel already draws a red expense number
-- (e.g. "-123"); we add the research drain INTO that number instead of
-- touching the storage value.
local EconDrain = {wrapped = false, logged = false}

local function AttachEconomyDrain()
    if EconDrain.wrapped then return end
    local ok, err = pcall(function()
        local econ = import('/lua/ui/game/economy.lua')
        local GUI = econ.GUI
        if not GUI or not GUI.mass or not GUI.energy then return false end
        local function wrap(ctrl, key)
            if not ctrl or ctrl.TSKDrainWrapped then return end
            local orig = ctrl.SetText
            if not orig then return end
            ctrl.TSKDrainWrapped = true
            ctrl.SetText = function(self, txt)
                local d = 0
                if Shadow.active then
                    d = math.floor(tonumber(Shadow.drain and Shadow.drain[key] or 0) or 0)
                end
                if d <= 0 then
                    orig(self, txt)
                    return
                end
                -- vanilla red expense is a negative number like "-123"
                local s = tostring(txt)
                local v = tonumber(string.match(s, '%-?%d+')) or 0
                local total = math.ceil(math.abs(v) + d)
                orig(self, string.format('-%d', total))
            end
        end
        wrap(GUI.mass.expense, 'm')
        wrap(GUI.energy.expense, 'e')
        EconDrain.wrapped = true
    end)
    if not ok and not EconDrain.logged then
        EconDrain.logged = true
        LOG('TSK research drain: economy attach failed: ' .. tostring(err))
    end
end

-- ===== compact left-side research panel =====
-- The user wants THREE panels on the left: mass/energy, ally orders, then this
-- one. It sits directly under the orders panel and carries the two spending
-- sliders, the active project, its progress and a full-tree button. A vanilla
-- tab-l arrow collapses just the panel and moves orders back down.
local BAR_H = 150
local BAR_GAP = 8
local Bar = {panel = false, arrow = false, orders = false, ordersBg = false,
    parent = false, visible = true, title = false, tech = false, queue = false,
    queueBox = false, queueTitle = false, queueLines = {},
    track = false, fill = false, pct = false, btn = false, btnFrame = false,
    logged = false}
local LayoutBar

local function MakeBarSlider(parent, x, y, w, path, key)
    return MakeRateControl(parent, x, y, w, path, key, 10, true)
end

local function BuildBar()
    if Bar.panel or not Bar.parent then return end
    local parent = Bar.parent

    -- Same skin as the ally-orders panel above it. SkinnableFile returns a
    -- LAZY FUNCTION, not a path -- never feed it to DiskGetFileInfo (that
    -- caused the circular LazyVar crash on 27.11).
    local panel = Bitmap(parent)
    panel:SetSolidColor('FF101820')
    pcall(function()
        panel:SetTexture(UIUtil.SkinnableFile('/game/orders-panel/order-panel_bmp.dds'))
    end)
    panel.Width:Set(296)
    panel.Height:Set(BAR_H)
    pcall(function()
        panel.Depth:Set(function() return Bar.ordersBg.Depth() + 2 end)
    end)
    panel.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' or event.Type == 'ButtonUp' then return true end
        return Bitmap.HandleEvent(self, event)
    end
    Bar.panel = panel

    -- Vanilla left-edge collapse arrow (checked = hidden, exactly like economy).
    local arrow = Checkbox(parent)
    local closeUp = UIUtil.UIFile('/game/tab-l-btn/tab-close_btn_up.dds')
    local openUp = UIUtil.UIFile('/game/tab-l-btn/tab-open_btn_up.dds')
    local closeOver = UIUtil.UIFile('/game/tab-l-btn/tab-close_btn_over.dds')
    local openOver = UIUtil.UIFile('/game/tab-l-btn/tab-open_btn_over.dds')
    local closeDis = UIUtil.UIFile('/game/tab-l-btn/tab-close_btn_dis.dds')
    local openDis = UIUtil.UIFile('/game/tab-l-btn/tab-open_btn_dis.dds')
    pcall(function()
        arrow:SetNewTextures(closeUp, openUp, closeOver, openOver, closeDis, openDis)
    end)
    arrow.Width:Set(18)
    arrow.Height:Set(38)
    pcall(function() arrow.Depth:Set(function() return panel.Depth() + 10 end) end)
    arrow.OnCheck = function(self, checked)
        Bar.visible = not checked
        if Bar.visible then panel:Show() else panel:Hide() end
        LayoutBar()
    end
    pcall(function()
        import('/lua/ui/game/tooltip.lua').SetTooltipText(arrow, 'Скрыть / показать исследования')
    end)
    Bar.arrow = arrow

    Bar.title = TSKNewText(panel, 'Исследования', 11, 'FF7FD0FF')
    -- Lowered ~3px (user 27.11).
    if Bar.title then LayoutHelpers.AtLeftTopIn(Bar.title, panel, 10, 7) end

    -- Big icon button on the RIGHT. The 68x68 helper is invisible (no texture,
    -- no solid colour -- the user wants NO background behind the icon); it only
    -- centres the 60x60 icon and carries the click/tooltip area. Moved another
    -- flush right inside the panel (user 27.11) so the slider tracks can be
    -- longer without making the whole panel wider.
    Bar.btnFrame = Bitmap(panel)
    Bar.btnFrame.Width:Set(84)
    Bar.btnFrame.Height:Set(84)
    LayoutHelpers.AtRightTopIn(Bar.btnFrame, panel, 12, 22)
    pcall(function()
        Bar.btnFrame.Depth:Set(function() return panel.Depth() + 3 end)
    end)

    local function TechButtonEvent(self, event)
        if event.Type == 'ButtonPress' then
            OpenFullWindow()
            return true
        elseif event.Type == 'MouseEnter' or event.Type == 'MouseExit' then
            return true
        end
        return Bitmap.HandleEvent(self, event)
    end
    Bar.btnFrame.HandleEvent = TechButtonEvent
    pcall(function()
        import('/lua/ui/game/tooltip.lua').SetTooltipText(Bar.btnFrame, 'Все технологии')
    end)

    Bar.btn = Bitmap(panel)
    pcall(function()
        local p = '/mods/TSK/textures/tskhbar/research_btn_up.dds'
        if DiskGetFileInfo(p) then Bar.btn:SetTexture(p)
        else Bar.btn:SetSolidColor('FF2C4A66') end
    end)
    Bar.btn.Width:Set(80)
    Bar.btn.Height:Set(80)
    LayoutHelpers.AtCenterIn(Bar.btn, Bar.btnFrame, 0, 0)
    pcall(function()
        Bar.btn.Depth:Set(function() return Bar.btnFrame.Depth() + 1 end)
    end)
    Bar.btn.HandleEvent = TechButtonEvent

    -- Compact layout: sliders below title, with numeric input at right of track.
    MakeBarSlider(panel, 4, 24, 160, '/mods/TSK/textures/tskhbar/mass_btn_up.dds', 'm')
    MakeBarSlider(panel, 4, 56, 160, '/mods/TSK/textures/tskhbar/energy_btn_up.dds', 'e')

    Bar.tech = TSKNewText(panel, 'Активного исследования нет', 10, 'FFE8EEF4')
    if Bar.tech then LayoutHelpers.AtLeftTopIn(Bar.tech, panel, 10, 88) end
    Bar.queue = TSKNewText(panel, 'В очереди: 0', 9, 'FF8A97A6')
    if Bar.queue then LayoutHelpers.AtLeftTopIn(Bar.queue, panel, 10, 103) end


    Bar.track = TSKNewBox(panel, 'FF12161C', 250, 10, 20, 124)
    Bar.fill = Bitmap(Bar.track)
    Bar.fill:SetSolidColor('FF5FBF6F')
    Bar.fill.Width:Set(0)
    Bar.fill.Height:Set(8)
    LayoutHelpers.AtLeftTopIn(Bar.fill, Bar.track, 1, 1)
    Bar.pct = TSKNewText(panel, '0%', 9, 'FFE8F4FF')
    if Bar.pct then LayoutHelpers.AtLeftTopIn(Bar.pct, panel, 252, 124) end
end

LayoutBar = function()
    if not Bar.panel or not Bar.ordersBg or not Bar.parent then return end
    local ordersBg = Bar.ordersBg
    local root = GetFrame(0)
    Bar.panel.Width:Set(ordersBg.Width)
    Bar.panel.Height:Set(BAR_H)
    -- Place compact research panel in right-bottom corner, slightly lower (~1.5cm).
    LayoutHelpers.AtRightIn(Bar.panel, root, 12)
    Bar.panel.Bottom:Set(function() return root.Bottom() - 113 end)
    if Bar.arrow then
        -- Arrow flush to right screen edge.
        LayoutHelpers.AtRightIn(Bar.arrow, root, 0)
        Bar.arrow.Top:Set(function() return Bar.panel.Top() + 12 end)
        pcall(function() Bar.arrow:SetCheck(not Bar.visible, true) end)
    end
end

local function UpdateBarState()
    if not Bar.panel or not Bar.ordersBg then return end
    local col = FactionColor()
    pcall(function() if Bar.title then Bar.title:SetColor(col) end end)

    local id = Shadow.active
    local name = false
    if id then
        local u = Catalog.upgrades and Catalog.upgrades[id]
        if u and u.name then name = u.name end
        if not name then
            for _, item in Catalog.list do
                if string.lower(item.id) == string.lower(id) then
                    name = item.name
                    break
                end
            end
        end
    end
    local q = 0
    local qNames = {}
    if Shadow.queue then
        for qid, ord in pairs(Shadow.queue) do
            local ordN = tonumber(ord) or 999
            q = math.max(q, ordN)
            local qn = qid
            local u = Catalog.upgrades and Catalog.upgrades[qid]
            if u and u.name then qn = u.name
            else
                for _, item in Catalog.list do
                    if string.lower(item.id) == string.lower(qid) then qn = item.name; break end
                end
            end
            qNames[ordN] = TSKTrunc(CleanText(qn), 14)
        end
    end

    local techText, queueText
    if name then
        techText = 'Исследуется: ' .. TSKTrunc(CleanText(name), 18)
    elseif q > 0 then
        techText = 'Ожидает запуска: ' .. tostring(q)
    else
        techText = 'Активного исследования нет'
    end
    queueText = 'В очереди: ' .. tostring(q)

    local frac = HBarFraction(id)
    local pct = math.floor(frac * 100 + 0.5)
    if pct < 0 then pct = 0 elseif pct > 100 then pct = 100 end

    pcall(function()
        if Bar.tech then Bar.tech:SetText(techText) end
        if Bar.queue then Bar.queue:SetText(queueText) end

        if Bar.pct then Bar.pct:SetText(tostring(pct) .. '%') end

        local pw = Bar.panel.Width()
        -- Progress bar is inset ~10px more on BOTH sides (user 27.11).
        local w = math.max(80, pw - 40)
        Bar.track.Width:Set(w)
        if Bar.pct then
            LayoutHelpers.AtLeftTopIn(Bar.pct, Bar.panel, math.max(80, pw - 44), 124)
        end
        local fw = math.floor((Bar.track.Width() - 2) * frac)
        if fw < 0 then fw = 0 end
        Bar.fill.Width:Set(fw)
    end)
end

local function AttachPanel()
    if Bar.panel and Bar.ordersBg then
        LayoutBar()
        return true
    end
    -- A previous attempt may have created controls but failed before the
    -- orders binding; clear them so the next beat rebuilds cleanly.
    if Bar.panel then
        pcall(function() Bar.panel:Destroy() end)
        Bar.panel = false
        Bar.arrow = false
        Bar.title = false
        Bar.tech = false
        Bar.queue = false
        Bar.track = false
        Bar.fill = false
        Bar.pct = false
        Bar.btn = false
        Bar.btnFrame = false
    end
    local attached = false
    local ok, err = pcall(function()
        local orders = import('/lua/ui/game/orders.lua')
        local c = orders.controls
        if not c or not c.bg or not c.controlClusterGroup then return false end
        Bar.orders = orders
        Bar.ordersBg = c.bg
        Bar.parent = c.controlClusterGroup
        BuildBar()
        LayoutBar()
        attached = Bar.panel and true or false
        return attached
    end)
    if not ok or not attached then
        if not Bar.logged then
            Bar.logged = true
            LOG('TSK research panel: attach failed: ' .. tostring(err or 'orders controls not ready'))
        end
        return false
    end
    LOG('TSK research panel: attached under ally orders')
    return true
end

-- vanilla build-button frame (user 08.11: "greenish, rounded corners, the
-- pretty vanilla one"): the very textures the lab build panel wraps its icons
-- in. 64x64 SQUARE textures -- they may ONLY cover the square icon slot,
-- never the whole wide plate (that smears them, playtest 08.11)
local FrameUp = false
local FrameOver = false
pcall(function()
    local up = UIUtil.UIFile('/icons/units/land_up.dds')
    local over = UIUtil.UIFile('/icons/units/land_over.dds')
    if DiskGetFileInfo(up) and DiskGetFileInfo(over) then
        FrameUp = up
        FrameOver = over
    end
end)

-- ===== tooltip =====
local function HideTip()
    --engine mouseover display is module-singleton: destroy it on exit
    local ok = pcall(function()
        import('/lua/ui/game/tooltip.lua').DestroyMouseoverDisplay()
    end)
    if not ok then TSKLogOnce('tooltip hide failed') end
end
local function ShowTip(data, px, py)
    if not Tip or not data or not Content then return end
    local ok = pcall(function()
        Tip.title:SetText(TSKTrunc(CleanText(data.tipTitle), 44))
        local bodyLines = WrapText(CleanText(data.tipBody), 38)
        local bodyText = ''
        for i, l in bodyLines do
            if i > 1 then bodyText = bodyText .. '\n' end
            bodyText = bodyText .. l
        end
        Tip.body:SetText(bodyText)
        local h = 30 + table.getn(bodyLines) * 12
        Tip.Height:Set(h)
        -- clamp inside the client area (not the whole window)
        local cw = Content.Width()
        local ch = Content.Height()
        local x = px - 80
        if x < 6 then x = 6 end
        if x > cw - TW - 6 then x = cw - TW - 6 end
        local y = py - h - 8
        if y < 4 then y = py + 40 end
        if y + h > ch - 4 then y = ch - h - 4 end
        LayoutHelpers.AtLeftTopIn(Tip, Content, x, y)
        Tip:Show()
    end)
    if not ok then TSKLogOnce('tooltip show failed') end
end

-- ===== plate =====
-- Layout (user 08.11): a cross divides the plate into 4 zones --
--   top part:    icon on the left (in its own SQUARE vanilla button frame),
--                name (+desc) on the right
--   bottom part: a THIN strip -- small price zone left, long progress right
-- The plate itself stays a flat solid panel: the 64x64 button frame texture
-- must NEVER be stretched over the whole wide plate -- it smears (playtest
-- 08.11: "why is it smeared?"). It only fits the square icon slot, exactly
-- like a lab build button.
local function CreatePlate(parent, x, y, w, h, data, fs)
    -- data: {kind, name, desc, cost, suffix, iconId, gold, tipTitle, tipBody, px, py}
    local plate = Bitmap(parent)
    plate.Width:Set(w)
    plate.Height:Set(h)
    LayoutHelpers.AtLeftTopIn(plate, parent, x, y)
    local baseCol = 'FF1D232B'
    if data.kind == 'tier' then baseCol = 'FF1A2733' end
    if data.gold then baseCol = 'FF26211A' end
    plate:SetSolidColor(baseCol)

    local pad = math.max(2, math.floor(w * 0.015))
    -- bottom thin strip
    local stripH = math.max(10, math.floor(h * 0.28))
    local topH = h - stripH

    -- icon slot: SQUARE, wrapped in the vanilla build-button frame (the lab
    -- panel look); the REAL research icon sits inside with a small inset
    -- (construction.lua resolves /icons/units/<ID>_icon.dds; all 4 factions
    -- x 74 ids are shipped)
    local slot = math.max(8, topH - 2 * pad)
    local sx = pad
    local sy = pad + math.max(0, math.floor((topH - 2 * pad - slot) / 2))
    local box = Bitmap(plate)
    box.Width:Set(slot)
    box.Height:Set(slot)
    LayoutHelpers.AtLeftTopIn(box, plate, sx, sy)
    if FrameUp then
        box:SetTexture(FrameUp)
    else
        box:SetSolidColor('FF26303B')
    end
    -- frame border is ~12.5% of the 64px tile; 15% keeps the icon clear of it
    -- (12.12 playtest: icons were drawing over the frame)
    local inset = math.max(2, math.floor(slot * 0.15))
    local iside = slot - 2 * inset
    if data.iconId and iside > 4 then
        pcall(function()
            -- Research icons live in the TSK mod, not in the faction texture
            -- tree: /icons/units/ used to resolve to
            -- /textures/ui/cybran/icons/units/SRR9100_icon.dds (missing).
            local iconid = string.lower(data.iconId)
            if string.sub(iconid, 1, 3) == 'tsk' then
                local ipath = '/mods/TSK/icons/units/' .. iconid .. '_icon.dds'
                local drawn = false
                if DiskGetFileInfo(ipath) then
                    local ic = Bitmap(box)
                    ic:SetTexture(ipath)
                    ic.Width:Set(iside)
                    ic.Height:Set(iside)
                    LayoutHelpers.AtLeftTopIn(ic, box, inset, inset)
                    drawn = true
                end
                -- 15.12 (user): у части исследований нет своей иконки <id>rnd —
                -- падали в общую карту-фолбэк и получали «чужие» одинаковые
                -- иконки. Сначала пробуем иконку юнита-носителя (id без 'rnd'),
                -- затем фракционную папку текстур мода.
                local refid = string.sub(iconid, -3) == 'rnd' and string.sub(iconid, 1, -4) or false
                if not drawn and refid then
                    local rp = '/mods/TSK/icons/units/' .. refid .. '_icon.dds'
                    if DiskGetFileInfo(rp) then
                        local ic = Bitmap(box)
                        ic:SetTexture(rp)
                        ic.Width:Set(iside)
                        ic.Height:Set(iside)
                        LayoutHelpers.AtLeftTopIn(ic, box, inset, inset)
                        drawn = true
                    end
                end
                if not drawn then
                    local facDir = ({ser = 'uef', sar = 'aeon', srr = 'cybran', ssr = 'seraphim'})[data.fac]
                    local cand = refid or iconid
                    if facDir then
                        local fp = '/mods/TSK/textures/ui/' .. facDir .. '/icons/units/' .. cand .. '_icon.dds'
                        if DiskGetFileInfo(fp) then
                            local ic = Bitmap(box)
                            ic:SetTexture(fp)
                            ic.Width:Set(iside)
                            ic.Height:Set(iside)
                            LayoutHelpers.AtLeftTopIn(ic, box, inset, inset)
                            drawn = true
                        end
                    end
                end
                if not drawn then
                    local fb = data.iconPath
                    local drawnFb = false
                    if fb then
                        local okp, p2 = pcall(UIUtil.UIFile, fb, true)
                        if okp and p2 and DiskGetFileInfo(p2) then
                            local ic = Bitmap(box)
                            ic:SetTexture(p2)
                            ic.Width:Set(iside)
                            ic.Height:Set(iside)
                            LayoutHelpers.AtLeftTopIn(ic, box, inset, inset)
                            drawnFb = true
                        end
                    end
                    local suf = string.sub(iconid, 8)
                    if not drawnFb and not fb then
                        if suf == '100' then fb = '/icons/units/ueb0101_icon.dds'
                        elseif suf == '200' then fb = '/icons/units/ueb0201_icon.dds'
                        elseif suf == '300' then fb = '/icons/units/ueb0301_icon.dds'
                        elseif suf == '400' or suf == '500' then fb = '/icons/units/uel0401_icon.dds'
                        else
                            local line = tonumber(string.sub(suf, 2, 3))
                            local level = tonumber(string.sub(suf, 1, 1))
                            local map = {
                                [1]='/icons/units/ueb0101_icon.dds', [2]='/icons/units/uel0105_icon.dds',
                                [3]='/icons/units/uel0301_icon.dds', [4]='/icons/units/uel0201_icon.dds',
                                [5]='/icons/units/uel0202_icon.dds', [6]='/icons/units/uel0303_icon.dds',
                                [7]='/icons/units/uea0102_icon.dds', [8]='/icons/units/uea0203_icon.dds',
                                [9]='/icons/units/uea0305_icon.dds', [10]='/icons/units/ues0201_icon.dds',
                                [11]='/icons/units/ues0202_icon.dds', [12]='/icons/units/ues0302_icon.dds',
                                [13]='/icons/units/ueb2301_icon.dds', [14]='/icons/units/ueb2101_icon.dds',
                            }
                            if line == 3 then
                                local cicons = {'/icons/units/uel0105_icon.dds','/icons/units/uel0303_icon.dds','/icons/units/ueb4202_icon.dds','/icons/units/uel0301_icon.dds','/icons/units/uel0401_icon.dds'}
                                fb = cicons[level or 1] or map[3]
                            else
                                fb = map[line]
                            end
                        end
                    end
                    if fb and not drawnFb then
                        local okp, p2 = pcall(UIUtil.UIFile, fb)
                        if okp and p2 and DiskGetFileInfo(p2) then
                            local ic = Bitmap(box)
                            ic:SetTexture(p2)
                            ic.Width:Set(iside)
                            ic.Height:Set(iside)
                            LayoutHelpers.AtLeftTopIn(ic, box, inset, inset)
                        end
                    end
                end
            else
                -- Vanilla units became researchable too (27.11): their icons
                -- are in the game archives, not in /mods/TSK. Strip the
                -- generated 'rnd' suffix to get the original unit ID.
                local base = iconid
                if string.sub(base, -3) == 'rnd' then base = string.sub(base, 1, -4) end
                local ipath = UIUtil.UIFile('/icons/units/' .. base .. '_icon.dds')
                if ipath and DiskGetFileInfo(ipath) then
                    local ic = Bitmap(box)
                    ic:SetTexture(ipath)
                    ic.Width:Set(iside)
                    ic.Height:Set(iside)
                    LayoutHelpers.AtLeftTopIn(ic, box, inset, inset)
                end
            end
        end)
    end

    -- name + description: top-right zone
    local nx = sx + slot + math.max(3, math.floor(w * 0.02))
    local avail = w - nx - pad
    local nameMax = math.floor(avail / math.max(3, fs.name * 0.62))
    local nt = TSKNewText(plate, TSKTrunc(data.name, math.max(8, nameMax)), fs.name, 'FFE8EEF4')
    if nt then LayoutHelpers.AtLeftTopIn(nt, plate, nx, math.max(1, math.floor(topH * 0.10))) end
    local dt = TSKNewText(plate, TSKTrunc(data.desc, math.max(10, nameMax + 4)), fs.desc, 'FF8A93A0')
    if dt then LayoutHelpers.AtLeftTopIn(dt, plate, nx, math.max(1, math.floor(topH * 0.55))) end

    -- price: bottom-left zone (small), centered under the icon column.
    -- NOTE AtCenterIn(control, parent, TOPoffset, LEFToffset) -- the vertical
    -- offset comes FIRST (layouthelpers.lua); swapped args once and the price
    -- flew to the top edge (playtest 08.11)
    local ct = TSKNewText(plate, tostring(data.cost), fs.cost, 'FF9FD0A0')
    if ct then
        LayoutHelpers.AtCenterIn(ct, plate,
            math.floor((h - stripH) / 2),
            math.floor(sx + slot / 2 - w / 2))
    end

    -- progress bar: bottom-right zone (long)
    local tw = w - nx - pad
    local trh = math.max(4, math.floor(stripH * 0.45))
    local ty = h - math.floor((stripH + trh) / 2)
    local track = TSKNewBox(plate, 'FF12161C', tw, trh, nx, ty)
    local fill = Bitmap(track)
    fill:SetSolidColor('FF5FBF6F')
    fill.Width:Set(0)
    fill.Height:Set(trh - 2)
    LayoutHelpers.AtLeftTopIn(fill, track, 1, 1)

    -- queue ordinal square (MNB style): visible badge in top-right corner
    local qsz = math.max(12, math.floor(w * 0.11))
    local qs = TSKNewBox(plate, 'FF2C4A66', qsz, qsz, w - qsz - pad, pad)
    local qt = TSKNewText(qs, '', math.max(8, fs.cost - 1), 'FFE8F4FF')
    if qt then LayoutHelpers.AtCenterIn(qt, qs, 0, 0) end

    -- golden outline for the special MK501 plates
    if data.gold then
        local g = math.max(1, math.floor(w * 0.008))
        TSKNewBox(plate, 'FFC9A86A', w, g, 0, 0)
        TSKNewBox(plate, 'FFC9A86A', w, g, 0, h - g)
        TSKNewBox(plate, 'FFC9A86A', g, h, 0, 0)
        TSKNewBox(plate, 'FFC9A86A', g, h, w - g, 0)
    end

    -- No extra faction edge here: user requested removing the blue line.

    -- researched overlay
    local ov = Bitmap(plate)
    ov:SetSolidColor('6648B068')
    ov.Width:Set(w)
    ov.Height:Set(h)
    LayoutHelpers.AtLeftTopIn(ov, plate, 0, 0)
    ov:Hide()

    plate.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            pcall(function()
                self:SetSolidColor('FF2A3644')
                if FrameOver and box then box:SetTexture(FrameOver) end
            end)
            --engine mouseover tooltip: vanilla background/border, auto text
            --wrap at the given width, positioned above the plate with screen
            --clamping. bodyFont inside, so Cyrillic is safe. forced=true so
            --the game's "hide tooltips" option cannot silence our window.
            pcall(function()
                import('/lua/ui/game/tooltip.lua').CreateMouseoverDisplay(
                    self,
                    {text = CleanText(data.tipTitle or ''), body = CleanText(data.tipBody or '')},
                    nil, true, 340, true)
            end)
            -- Big right-edge info panel: research plates have their own hover
            -- handler, so feed them to TSKUnitInfoPanel directly as well.
            pcall(function()
                local bp = data.iconId and __blueprints[data.iconId]
                if bp then
                    local real = (bp.ResearchId and __blueprints[bp.ResearchId]) or bp
                    local showId = data.iconId
                    if bp.ResearchId and __blueprints[bp.ResearchId] then
                        showId = bp.ResearchId
                    end
                    -- 15.12 (user): в правой панели наверху — название, внизу — id.
                    import('/mods/TSK/lua/TSKUnitInfoPanel.lua').ShowBP(real, showId, data.iconPath, data.tipTitle)
                end
            end)
            return true
        elseif event.Type == 'MouseExit' then
            pcall(function()
                self:SetSolidColor(baseCol)
                if FrameUp and box then box:SetTexture(FrameUp) end
            end)
            HideTip()
            pcall(function()
                import('/mods/TSK/lua/TSKUnitInfoPanel.lua').HideBP()
            end)
            return true
        elseif event.Type == 'ButtonPress' then
            -- stage 2: LMB enqueues (the sim appends the whole dependency
            -- chain first), RMB cancels (queued removal + live kill, cascades
            -- to dependents). Researched plates are dead -- swallow only.
            pcall(function()
                local fullid = string.lower(tostring(data.iconId or ''))
                if fullid == '' then return end
                if Shadow.done and Shadow.done[fullid] then return end
                local fa = GetFocusArmy()
                if not fa or fa <= 0 then return end
                if not bLoggedClick then
                    bLoggedClick = true
                    TSKLogOnce('plate click key=' .. tostring(event.KeyCode) .. ' id=' .. fullid)
                end
                if not SimCallback then
                    TSKLogOnce('SimCallback global missing in UI env -- order NOT sent')
                    return
                end
                --engine mouse codes (see engine UI sources: the pair used
                --everywhere is 1 = left, 3 = right; 2 is the MIDDLE button)
                if event.KeyCode == 3 then
                    Shadow.queue = Shadow.queue or {}
                    Shadow.pending = Shadow.pending or {}
                    Shadow.queue[fullid] = nil
                    Shadow.pending[fullid] = nil
                    SimCallback({Func = 'TSKResearchCancel', Args = {army = fa, id = fullid}}, false)
                    TSKLogOnce('cancel order sent to sim: ' .. fullid)
                    pcall(UpdateState)
                elseif event.KeyCode == 1 then
                    -- Optimistic UI: show queue number immediately, keep until sim snapshot confirms.
                    Shadow.queue = Shadow.queue or {}
                    Shadow.pending = Shadow.pending or {}
                    if not Shadow.queue[fullid] and not Shadow.done[fullid] then
                        local mx = 0
                        for _, o in pairs(Shadow.queue) do local n = tonumber(o) or 0; if n > mx then mx = n end end
                        Shadow.queue[fullid] = mx + 1
                        Shadow.pending[fullid] = CurrentTime()
                    end
                    SimCallback({Func = 'TSKResearchEnqueue', Args = {army = fa, id = fullid}}, false)
                    TSKLogOnce('enqueue order sent to sim: ' .. fullid)
                    pcall(UpdateState)
                end
            end)
            return true
        end
        return Bitmap.HandleEvent(self, event)
    end

    local entry = {overlay = ov, fill = fill, trackW = tw, data = data, qs = qs, qt = qt,
        fullid = data.iconId or data.suffix}
    Plates[data.suffix] = entry
    return plate
end

-- ===== content (plates + dependency lines + tooltip) =====
-- Rebuilt from scratch on every resize: plate internals are laid out with
-- plain numbers, so a rescale means recreation. Bitmap:Destroy() cascades.
local function BuildContent()
    if not Win then return end
    Plates = {}
    Tip = false
    --kill any engine mouseover still anchored to plates we are about to
    --destroy -- its lazy position bindings would collapse to the origin
    HideTip()
    if Content then
        local old = Content
        pcall(function() old:Destroy() end)
    end
    local CG = Win:GetClientGroup()
    Content = Bitmap(CG)
    Content:SetSolidColor('00000000')          -- fully transparent: the frame
    -- texture (window_m of the mini-map border set) shows through
    LayoutHelpers.FillParent(Content, CG)
    -- the container is HIT-TESTABLE and swallows clicks on empty areas: a
    -- leaked click becomes a move order in the world under the window. The
    -- plates sit on top (created later) and get their events first; the
    -- window's own title/resize controls are OUTSIDE the client group, so
    -- they are never covered.
    Content.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' or event.Type == 'ButtonUp' then
            return true
        end
        return Bitmap.HandleEvent(self, event)
    end

    -- content metrics from the CURRENT client area
    local cw = CG.Right() - CG.Left()
    local chh = CG.Bottom() - CG.Top()
    local kf = cw / baseW
    TW = math.max(220, math.floor(300 * kf))
    -- 12.12: рамка окна рисует белую линию ~12px от края клиента — контент
    -- больше не должен её перекрывать. 15.12 (user): инсеты пропорциональны
    -- размеру окна и добавлен верхний отступ TOP — бейдж/фракция/кнопка
    -- отмены и обе строки табов больше не наезжают на белую линию ни сверху,
    -- ни слева, ни справа.
    -- 15.12: минимумы подняты — белая линия рамки идёт ~12px от края клиента,
    -- при мелком окне старые минимумы (10–16px) её задевали.
    local CX = math.max(18, math.floor(24 * kf))
    local TOP = math.max(16, math.floor(20 * kf))
    local BOT = math.max(18, math.floor(24 * kf))
    -- 27.11: tabs 1.6x bigger for readability.
    local TABH = math.max(32, math.floor(42 * kf))
    local TABGAP = math.max(6, math.floor(10 * kf))
    -- rows: faction/cancel, seven main tabs, five tier tabs
    local CY = TOP + 3 * TABH + 3 * TABGAP + math.max(4, math.floor(8 * kf))
    local availW = cw - 2 * CX
    local availH = chh - CY - BOT
    -- straight rows, wide plates (user 08.11: drop the honeycomb -- plain
    -- lines, there is room; stretch plates horizontally so the text fits)
    -- Bigger plates/icons/letters after the 27.11 playtest.
    local PW, PH = 300, 72
    local GAPX = 190
    local P, ROW0, TY = 84, 90, 30
    local CW = 10 + 4 * (PW + GAPX) + PW + 30   -- full tree width in design units
    local CH = CY + ROW0 + 13 * P + PH + 20     -- full tree height in design units
    local s = availW / CW
    -- 21.12 (user): иконки не должны упираться в правый край окна —
    -- держим справа воздух ~2 см, крайняя колонка уходит влево.
    local GRIDPAD = math.max(40, math.floor(76 * kf))
    s = (availW - GRIDPAD) / CW
    local sH = availH / CH
    if sH < s then s = sH end
    local w = PW * s
    local h = PH * s
    local fs = {
        name = math.max(8, math.floor(12 * kf)),
        desc = math.max(7, math.floor(10 * kf)),
        cost = math.max(8, math.floor(10 * kf)),
        icon = math.max(7, math.floor(9 * kf)),
    }
    local function MX(m) return CX + m * (PW + GAPX) * s end
    local function MY(L) return CY + (ROW0 + (L - 1) * P) * s end

    -- faction prefix for the real icon ids (ser/sar/srr/ssr)
    local prefix = ActivePrefix()
    --click hint appended to every tooltip (stage 2 controls)
    local sHint = ' ЛКМ — в очередь, ПКМ — отмена.'

    -- ONLY the player's own faction is available: no captured/gifted tabs,
    -- no foreign research projects. The CSK faction button frame is used as
    -- a small badge next to the label.
    local ownP = ActivePrefix()
    local badge = Bitmap(Content)
    local FrameNames = {sar = 'aeon', ser = 'uef', srr = 'cybran', ssr = 'seraphim'}
    local frameName = FrameNames[ownP] or 'uef'
    local badgePath = '/mods/TSK/textures/tskhbar/frame_' .. frameName .. '_up.dds'
    pcall(function()
        if DiskGetFileInfo(badgePath) then badge:SetTexture(badgePath) end
    end)
    local bsz = TABH
    local bw = math.floor(bsz * 2.8)
    badge.Width:Set(bw)
    badge.Height:Set(bsz)
    LayoutHelpers.AtLeftTopIn(badge, Content, CX, TOP)
    local names = { sar = 'Эоны', ser = 'ОФЗ', srr = 'Кибраны', ssr = 'Серафимы' }
    local ft = TSKNewText(Content, 'Фракция: ' .. names[ownP],
        math.max(11, math.floor(18 * kf)), 'FFE8F4FF')
    if ft then LayoutHelpers.AtLeftTopIn(ft, Content, CX + bw + 8, TOP + math.floor(TABH * 0.12)) end

    -- cancel-all button (15.11, user order): top-right corner of the client
    -- area, on the tab row level. One order wipes the whole WAITING queue;
    -- the paid active project keeps going (see TSKCancelAll in the
    -- defaultunits.lua hook). Rebuilt with the content on every resize.
    local cbw = math.max(90, math.floor(175 * kf))
    local cbBase = 'FF3A2626'
    -- 21.12 (user): кнопку сдвинули влево от правого края (~5 см на экране).
    local cbx = cw - CX - cbw - math.max(60, math.floor(190 * kf))
    local cbtn = TSKNewBox(Content, cbBase, cbw, TABH, cbx, TOP)
    if cbtn then
        local ctt = TSKNewText(cbtn, 'Отменить очередь', math.max(6, math.floor(9 * kf)), 'FFF0C0C0')
        if ctt then LayoutHelpers.AtCenterIn(ctt, cbtn, 0, 0) end
        cbtn.HandleEvent = function(self, event)
            if event.Type == 'MouseEnter' then
                pcall(function()
                    self:SetSolidColor('FF5A3434')
                    import('/lua/ui/game/tooltip.lua').CreateMouseoverDisplay(
                        self,
                        {text = 'Отменить очередь',
                         body = 'Убирает все ожидающие технологии из очереди. Текущий оплачиваемый проект продолжается.'},
                        nil, true, 340, true)
                end)
                return true
            elseif event.Type == 'MouseExit' then
                pcall(function() self:SetSolidColor(cbBase) end)
                HideTip()
                return true
            elseif event.Type == 'ButtonPress' then
                pcall(function()
                    local fa = GetFocusArmy()
                    if not fa or fa <= 0 then return end
                    if SimCallback then
                        --per-tab wipe (15.11): only the queue of the ACTIVE
                        --faction tab goes; other tabs keep waiting
                        local pfx = ActivePrefix()
                        SimCallback({Func = 'TSKResearchCancelAll', Args = {army = fa, prefix = pfx}}, false)
                        TSKLogOnce('cancel-all order sent to sim (tab ' .. tostring(pfx) .. ')')
                    end
                end)
                return true
            end
            return Bitmap.HandleEvent(self, event)
        end
    end

    -- Spending sliders now live ONLY in the compact left research panel.
    -- The full window used to duplicate them (user 27.11), so no controls are
    -- created here; Rate.m/Rate.e stay shared through the compact panel.

    -- Six main tabs, then a
    -- second row with five tier sub-tabs. The defer keeps rebuilds out of the
    -- clicked control's own event handler.
    local mainTabY = TOP + TABH + TABGAP
    local tierTabY = TOP + 2 * TABH + 2 * TABGAP
    local mx = CX
    -- keep the whole tab row inside the client area on narrow windows
    local maxMainW = math.max(120, math.floor((availW - (table.getn(ModeOrder) - 1) * TABGAP) / table.getn(ModeOrder)))
    for mi = 1, table.getn(ModeOrder) do
        local md = ModeOrder[mi]
        local active = (sMode == md)
        local mbw = math.min(math.max(120, math.floor(200 * kf)), maxMainW)
        local mb = TSKNewBox(Content, active and 'FF2C4A66' or 'FF1A222C', mbw, TABH, mx, mainTabY)
        if mb then
            local mt = TSKNewText(mb, ModeNames[md], math.max(10, math.floor(19 * kf)),
                active and 'FFE8F4FF' or 'FF8A97A6')
            if mt then LayoutHelpers.AtCenterIn(mt, mb, 0, 0) end
            local picked = md
            mb.HandleEvent = function(self, event)
                if event.Type == 'ButtonPress' then
                    sMode = picked
                    sTier = 1
                    iPage = 1
                    bTabsDirty = true
                    return true
                end
                return Bitmap.HandleEvent(self, event)
            end
        end
        mx = mx + mbw + TABGAP
    end

    local tx = CX
    local maxTierW = math.max(96, math.floor((availW - (table.getn(TierNames) - 1) * TABGAP) / table.getn(TierNames)))
    for ti = 1, table.getn(TierNames) do
        local active = (sTier == TierAt[ti])
        local tbw = math.min(math.max(96, math.floor(160 * kf)), maxTierW)
        local tb = TSKNewBox(Content, active and 'FF2C4A66' or 'FF1A222C', tbw, TABH, tx, tierTabY)
        if tb then
            local tt = TSKNewText(tb, TierNames[ti], math.max(10, math.floor(19 * kf)),
                active and 'FFE8F4FF' or 'FF8A97A6')
            if tt then LayoutHelpers.AtCenterIn(tt, tb, 0, 0) end
            local picked = TierAt[ti]
            tb.HandleEvent = function(self, event)
                if event.Type == 'ButtonPress' then
                    sTier = picked
                    iPage = 1
                    bTabsDirty = true
                    return true
                end
                return Bitmap.HandleEvent(self, event)
            end
        end
        tx = tx + tbw + TABGAP
    end

    if sMode == 'upgrades' then
    -- 14 boost lines are preserved but grouped into the four boost sub-tabs.
    -- 12.12: plates scale with the window like the unit grid — the fixed
    -- 5-column sheet used tree-scale sizes and spilled past the frame.
    local genNames = {'поколение 0 — старт', 'поколение 1', 'поколение 2', 'поколение 3', 'поколение 4'}
    local gcols = 5
    local ugap = math.max(6, math.floor(12 * kf))
    local labelH = math.max(12, math.floor(16 * kf))
    local rowsNeeded = 0
    for _, ln in Lines do
        if UpgradeLineTier[ln.n] == sTier then rowsNeeded = rowsNeeded + 1 end
    end
    rowsNeeded = math.max(1, rowsNeeded)
    local w2 = math.floor((availW - GRIDPAD - (gcols - 1) * ugap) / gcols)
    local h2 = math.floor((availH - labelH - (rowsNeeded - 1) * ugap) / rowsNeeded)
    w2 = math.max(140, math.min(w2, math.floor(300 * kf)))
    if gcols * w2 + (gcols - 1) * ugap > availW - GRIDPAD then
        w2 = math.max(90, math.floor((availW - GRIDPAD - (gcols - 1) * ugap) / gcols))
    end
    h2 = math.max(40, math.min(h2, math.floor(86 * kf)))
    if rowsNeeded * h2 + (rowsNeeded - 1) * ugap + labelH > availH then
        h2 = math.max(28, math.floor((availH - labelH - (rowsNeeded - 1) * ugap) / rowsNeeded))
    end
    for m = 0, 4 do
        local gt = TSKNewText(Content, genNames[m + 1], math.max(7, math.floor(10 * kf)), 'FF5B6572')
        if gt then
            LayoutHelpers.AtLeftTopIn(gt, Content,
                CX + m * (w2 + ugap), CY)
        end
    end

    -- Tier-unlock plates disabled by request: research buildings/units directly.

    local row = 1
    for L, ln in Lines do
        if UpgradeLineTier[ln.n] == sTier then
            for m = 0, 4 do
                local x = CX + m * (w2 + ugap)
                local y = CY + labelH + (row - 1) * (h2 + ugap)
                local suffix = tostring(m + 1) .. TSKPad2(ln.n) .. '00'
                local uid = 'tsk' .. prefix .. '9' .. suffix
                local cm, ce = UpgradeCost(uid, ln.c[m + 1])
                        local lname = ln.ru
                local ldesc = ln.d
                local ltip = Tips[ln.n](m + 1)
                if ln.names and ln.names[m + 1] then lname = ln.names[m + 1] end
                if ln.descs and ln.descs[m + 1] then ldesc = ln.descs[m + 1]; ltip = ln.descs[m + 1] end
                CreatePlate(Content, x, y, w2, h2, {
                    kind = 'mk',
                    gold = (m == 4 and ln.extra),
                    name = lname,
                    desc = ldesc,
                    cost = tostring(cm) .. 'м ' .. tostring(ce) .. 'э',
                    suffix = suffix,
                    iconId = uid,
                    iconPath = (ln.icons and ln.icons[m + 1]) or nil,
                    tipTitle = lname,
                    tipBody = ltip .. '. Цена ' .. tostring(cm) .. ' массы · '
                        .. tostring(ce) .. ' энергии.' .. sHint,
                    px = x, py = y,
                }, fs)
            end
            row = row + 1
        end
    end

    else -- unit tabs: filtered by main class AND tier sub-tab
        local prefix = ActivePrefix()
        local list = {}
        for _, item in Catalog.list do
            if UnitMatches(item, prefix) then table.insert(list, item) end
        end
        -- No pagination: show every unit in this class/tier at once. The user
        -- asked to remove page switching and list all T1/T2/T3/EXP units on a
        -- single scroll-free sheet (27.11).
        local n = table.getn(list)
        local cols = 5
        if availW < 900 then cols = 4 end
        local rows = math.max(1, math.ceil(n / cols))
        local uw0 = math.max(230, math.floor(320 * kf))
        local uh0 = math.max(64, math.floor(86 * kf))
        local gapx0 = math.max(8, math.floor(16 * kf))
        local gapy0 = math.max(8, math.floor(14 * kf))
        local fitW = (availW - (cols - 1) * gapx0) / cols
        local fitH = (availH - (rows - 1) * gapy0) / rows
        -- many units on one sheet: add columns instead of letting the grid
        -- run past the window bottom (playtest 01.12: plates overlapped the
        -- frame and spilled outside it)
        local minUH = 34
        while fitH < minUH and cols < 10 do
            cols = cols + 1
            rows = math.max(1, math.ceil(n / cols))
            fitW = (availW - (cols - 1) * gapx0) / cols
            fitH = (availH - (rows - 1) * gapy0) / rows
        end
        local uw = math.min(uw0, math.max(120, math.floor(fitW)))
        local uh = math.min(uh0, math.max(minUH, math.floor(fitH)))
        -- hard guarantee: the whole grid stays inside the client area
        if cols * uw + (cols - 1) * gapx0 > availW then
            uw = math.max(48, math.floor((availW - (cols - 1) * gapx0) / cols))
        end
        if rows * uh + (rows - 1) * gapy0 > availH then
            uh = math.max(20, math.floor((availH - (rows - 1) * gapy0) / rows))
        end
        local ux0, uy0 = CX, CY
        local function UX(c) return ux0 + (c - 1) * (uw + gapx0) end
        local function UY(r) return uy0 + (r - 1) * (uh + gapy0) end

        local ct = TSKNewText(Content, ModeNames[sMode] .. ' · ' .. (TierLabel[sTier] or TierNames[sTier]) ..
            ' · ' .. tostring(n) .. ' ед.',
            math.max(8, math.floor(12 * kf)), 'FF8A97A6')
        if ct then LayoutHelpers.AtRightTopIn(ct, Content, CX + 4, tierTabY + 6) end

        if n == 0 then
            local et = TSKNewText(Content, 'Нет исследований для этой вкладки',
                math.max(8, math.floor(12 * kf)), 'FF8A97A6')
            if et then LayoutHelpers.AtLeftTopIn(et, Content, CX, CY + 30) end
        end

        local slot = 1
        for k = 1, n do
            local item = list[k]
            -- 15.12 (user): русское имя из локализации мода вместо английского
            -- UnitName из блюпринта.
            local rname = TSKRuName(TSKUnitIdOfResearchId(item.id), item.name or item.id)
            local col = math.mod(slot - 1, cols) + 1
            local row = math.floor((slot - 1) / cols) + 1
            local x, y = UX(col), UY(row)
            local abilities = ''
            if item.abilities then
                for _, a in item.abilities do
                    if abilities ~= '' then abilities = abilities .. ', ' end
                    abilities = abilities .. tostring(a)
                end
            end
            local body = ''
            if item.desc and item.desc ~= '' then
                body = tostring(item.desc)
            else
                body = 'Исследование. Масса: ' .. tostring(item.costM or 0) ..
                    ', энергия: ' .. tostring(item.costE or 0) ..
                    ', время: ' .. tostring(item.time or 0) ..
                    '. HP: ' .. tostring(item.hp or 0) ..
                    ', урон: ' .. tostring(item.dmg or 0) ..
                    ', скорость: ' .. tostring(item.speed or 0)
                if abilities ~= '' then body = body .. '. Способности: ' .. abilities end
            end
            CreatePlate(Content, x, y, uw, uh, {
                kind = 'unit',
                name = TSKTrunc(rname, 32),
                desc = (TierLabel[sTier] or TierNames[sTier]) .. ' · ' .. string.lower(item.id),
                cost = tostring(item.costM or 0) .. 'м ' .. tostring(item.costE or 0) .. 'э',
                suffix = item.id,
                iconId = item.id,
                iconPath = item.iconPath,
                fac = item.faction,
                tipTitle = rname,
                tipBody = body .. sHint,
                px = x, py = y,
            }, fs)
            slot = slot + 1
        end
    end

    -- the old hand-rolled tooltip popup lived here; the engine
    -- CreateMouseoverDisplay replaced it (v7d). Nothing to build anymore --
    -- a dormant Bitmap at Content(0,0) kept showing up as a gray square.
end

-- ===== window shell (created once) =====
-- Engine Window class -- the same shell the minimap uses. It brings its own
-- frame textures, title-bar drag, 8-point resize (4 borders + 4 corners),
-- pin/close buttons and automatic position/size persistence. We only supply
-- textures, a default position and the content.
local function BuildWindow()
    baseW, baseH = 1600, 828
    pcall(function()
        baseW = LayoutHelpers.ScaleNumber(1600)
        baseH = LayoutHelpers.ScaleNumber(828)
    end)

    -- the minimap's frame skin (lua/ui/game/minimap.lua)
    local windowTextures = {
        tl = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_ul.dds'),
        tr = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_ur.dds'),
        tm = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_horz_um.dds'),
        ml = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_vert_l.dds'),
        m = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_m.dds'),
        mr = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_vert_r.dds'),
        bl = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_ll.dds'),
        bm = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_lm.dds'),
        br = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_lr.dds'),
        borderColor = 'ff415055',
    }
    -- default position/size in design units; the engine applies ScaleNumber.
    -- New pref id: the Window class saves its own format {top,left,width,height}
    -- under this key; the old hand-rolled 'TSKResearchWinPos' is abandoned.
    local defPosition = {Left = 140, Top = 40, Right = 1740, Bottom = 860}

    -- (parent, title, icon, pin, config, lockSize, lockPosition, prefID,
    --  defaultPosition, textureTable) -- exactly the minimap call
    Win = Window(GetFrame(0), nil, nil, true, false, false, false, 'TSKResearchWin',
        defPosition, windowTextures)

    -- CRITICAL (playtest 08.11): mouse events go to the topmost control under
    -- the cursor, then UP the parent chain -- never to siblings below. The
    -- game UI has invisible groups covering the screen. Lift the window above
    -- the game UI with a big CONSTANT depth. NEVER bind Depth to
    -- GetTopmostDepth() from our own control -- circular lazyvar kills the
    -- whole subtree (grey dead window, GAF log game_499292).
    pcall(function()
        Win.Depth:Set(2000)
    end)

    -- окантовка как у интерфейса фракции: тот же скин, что у уже работающих
    -- окошек мода (панель юнита, компактная панель исследований) --
    -- UIUtil.SkinnableFile('/game/orders-panel/order-panel_bmp.dds'), который
    -- сам подхватывает скин текущей фракции. Движковую рамку миникарты
    -- прячет полностью, наша текстура лежит под контентом (ClientGroup
    -- рисуется поверх), ресайз/перетаскивание/кнопки движка не тронуты.
    pcall(function()
        for _, k in {'window_tl', 'window_tr', 'window_tm', 'window_ml',
                     'window_m', 'window_mr', 'window_bl', 'window_bm', 'window_br'} do
            local b = Win[k]
            if b then b:SetAlpha(0, true) end
        end
        local frame = Bitmap(Win)
        frame:SetTexture(UIUtil.SkinnableFile('/game/orders-panel/order-panel_bmp.dds'))
        LayoutHelpers.FillParent(frame, Win)
        frame:DisableHitTest()
        local wg = rawget(Win, '_windowGroup')
        if wg then
            frame.Depth:Set(function() return wg.Depth() - 1 end)
        else
            frame.Depth:Set(1)
        end
    end)

    -- title text: the engine _title exists even with a nil title param; style
    -- it ourselves because the default titleFont is not guaranteed to render
    -- Cyrillic (bodyFont is, proven by TSKLabLabels)
    pcall(function()
        Win._title:SetFont(UIUtil.bodyFont or 'Arial', 14)
        Win._title:SetColor('FF7FD0FF')
        Win._title:SetText('Исследования')
    end)


    -- never let the user shrink it below the readable floor
    pcall(function()
        Win:SetMinimumResize(math.floor(baseW * 0.45), math.floor(baseH * 0.5))
    end)

    -- X button only hides the full window; the compact left panel stays put.
    Win.OnClose = function(self)
        pcall(function() self:Hide() end)
        HideTip()
    end
    -- content is rebuilt at the new scale when a resize drag is released
    -- (live stretch shows the frame only -- 74 plates are too heavy to
    -- rebuild on every mouse move)
    Win.OnResizeSet = function(self)
        pcall(BuildContent)
    end

    BuildContent()
    Win:Hide()
    TSKLogOnce('shell built (engine Window class): design ' .. math.floor(baseW) .. 'x' .. math.floor(baseH))
end

-- ===== live state (sim -> UI) =====
-- shadow copy of the last delivered snapshot: Sync delivery is one-shot per
-- sim write (the engine hands the table to the UI for about a frame, then
-- clears it), so without a shadow the progress bar flickered -- visible one
-- frame per second when the lab tick rewrote it. (Shadow itself is declared
-- in the module-state block above -- plate handlers read it too.)

-- FA Lua 5.0 allows only 32 upvalues per function. UpdateState grew past that
-- after the 15.12 additions and the whole module failed to compile (log
-- game_508087: "too many upvalues (limit=32)" -> compact panel + window gone).
-- Split into three helpers, each with its own small upvalue budget.

local function UpdateCatalog()
    local okC, errC = pcall(function()
        local cat = Sync.TSKResearchCatalog
        if cat and cat.list and (cat.t or 0) > (Catalog.t or 0) then
            Catalog = cat
            -- 15.12 (user): окно собралось раньше каталога и показывало пустую
            -- сетку, пока не ткнёшь ещё раз — помечаем контент грязным, бид
            -- пересоберёт его (и при открытом окне, и при следующем открытии).
            bTabsDirty = true
            CostById = {}
            for _, item in cat.list do
                CostById[string.lower(item.id)] = {m = tonumber(item.costM) or 0,
                    e = tonumber(item.costE) or 0}
            end
            if cat.upgrades then
                for id, u in pairs(cat.upgrades) do
                    CostById[string.lower(id)] = {m = tonumber(u.m) or 0,
                        e = tonumber(u.e) or 0}
                end
            end
        end
    end)
    if not okC and not bLoggedDlvErr then
        bLoggedDlvErr = true
        LOG('TSK research window: catalogue read error: ' .. tostring(errC))
    end
end

local function UpdateDelivery()
    local delivered = nil
    local stamp = nil
    local okD, errD = pcall(function()
        local data = Sync.TSKResearch
        local fa = GetFocusArmy()
        if data and fa and fa > 0 then
            delivered = data[fa]
            --serializer paranoia: if numeric army keys arrived stringified
            if not delivered then delivered = data[tostring(fa)] end
            --the freshness stamp rides at the TOP level of the snapshot,
            --next to the army entries -- NOT inside the army's own table
            stamp = data.t
        end
    end)
    if not okD and not bLoggedDlvErr then
        bLoggedDlvErr = true
        LOG('TSK research window: delivery read error: ' .. tostring(errD))
    end
    if delivered and stamp and stamp > Shadow.t then
        Shadow.t = stamp
        Shadow.recvAt = CurrentTime()
        local function NormMap(src2)
            local t = {}
            if src2 then for k, v in pairs(src2) do t[string.lower(tostring(k))] = v end end
            return t
        end
        Shadow.done = NormMap(delivered.done)
        -- Publish the finished-research map for hook/lua/ui/game/construction.lua.
        _G.TSKResearchDoneForUI = Shadow.done
        Shadow.live = NormMap(delivered.live)
        -- Rebuild the build panel once when a research finishes so newly
        -- researched T2/T3 structure upgrades appear without reselecting.
        local doneCount = 0
        for _ in pairs(Shadow.done) do doneCount = doneCount + 1 end
        if iLastDoneCount >= 0 and doneCount ~= iLastDoneCount then
            -- 15.12 (user): после завершения исследования меню строительства
            -- обновляется само: TSKRefreshConstruction (хук construction.lua)
            -- перезапускает OnSelection с текущим выделением. Строгий Lua кидает
            -- ошибку при чтении несуществующего глобала (game_508100), поэтому
            -- вызов под pcall; запасной путь — ванильный RefreshUI.
            local okR = pcall(function() TSKRefreshConstruction() end)
            if not okR then pcall(function() RefreshUI() end) end
        end
        iLastDoneCount = doneCount
        if delivered.faction then Shadow.faction = delivered.faction end
        --no foreign faction tabs any more; the only faction is the player's
        if delivered.faction then
            sFactionKeyword = string.lower(delivered.faction)
        end
        local prog = {}
        if delivered.progress then
            for k, v in pairs(delivered.progress) do prog[string.lower(tostring(k))] = v end
        end
        Shadow.progress = prog
        Shadow.active = delivered.active and string.lower(tostring(delivered.active)) or false
        if delivered.drain then
            Shadow.drain = delivered.drain
        else
            Shadow.drain = {m = 0, e = 0}
        end
        if not Rate.sent then
            Rate.sent = true
            SendResearchRates()
        end
        --waiting queue -> id -> 1-based ordinal for the corner squares.
        --Ordinals follow queue order, 1..n.
        local simQueue = {}
        local dq = delivered.queue
        if dq then
            local tCnt = {}
            local i = 1
            local m = table.getn(dq)
            while i <= m do
                local sId = string.lower(tostring(dq[i] or ''))
                local pp = ResearchFactionOfId(sId)
                tCnt[pp] = (tCnt[pp] or 0) + 1
                simQueue[sId] = tCnt[pp]
                i = i + 1
            end
        end
        local aid = string.lower(tostring(Shadow.active or ''))
        if aid ~= '' and not simQueue[aid] and not Shadow.done[aid] then
            local hasOne = false
            for _, ord in pairs(simQueue) do if tonumber(ord) == 1 then hasOne = true break end end
            if not hasOne then simQueue[aid] = 1 end
        end

        -- Merge optimistic pending clicks: keep them visible until sim confirms/removes.
        Shadow.pending = Shadow.pending or {}
        local merged = {}
        for k, v in pairs(simQueue) do merged[k] = v end
        local nowT = CurrentTime()
        for id, t0 in pairs(Shadow.pending) do
            local sid = string.lower(tostring(id))
            if Shadow.done[sid] then
                Shadow.pending[id] = nil
            elseif merged[sid] then
                Shadow.pending[id] = nil
            elseif (nowT - (tonumber(t0) or nowT)) > 8 then
                Shadow.pending[id] = nil
            else
                local mx = 0
                for _, o in pairs(merged) do local n = tonumber(o) or 0; if n > mx then mx = n end end
                merged[sid] = mx + 1
            end
        end
        Shadow.queue = merged

        if not bLoggedNoSync then
            bLoggedNoSync = true
            TSKLogOnce('first sim sync delivered at stamp ' .. tostring(stamp))
        end
    end
end

local function UpdatePlates()
    local prefix = ActivePrefix()
    -- No pagination for unit tabs; iPage is kept for compat but unused.
    for suffix, entry in Plates do
        local id = string.lower(entry.fullid or (prefix .. '9' .. suffix))
        local isDone = false
        local frac = 0
        if Shadow.done[id] then isDone = true end
        if Shadow.live[id] then
            frac = Shadow.live[id]
        elseif Shadow.progress and Shadow.progress[id] then
            local pr = Shadow.progress[id]
            local c = CostById[id] or {m = 0, e = 0}
            local fm = (c.m or 0) > 0 and ((tonumber(pr.m) or 0) / c.m) or 1
            local fe = (c.e or 0) > 0 and ((tonumber(pr.e) or 0) / c.e) or 1
            frac = math.min(fm, fe)
            if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
        end
        local activeId = string.lower(tostring(Shadow.active or ''))
        frac = TSKRatchetFrac(id, frac, id == activeId, isDone)
        if entry.ownerBar and activeId ~= '' and id == activeId then
            pcall(function() entry.ownerBar:SetSolidColor('FFC9A86A') end)
        end
        if isDone then
            entry.overlay:Show()
            entry.fill.Width:Set(entry.trackW)
        else
            entry.overlay:Hide()
            entry.fill.Width:Set(math.floor(entry.trackW * frac))
        end
        --queue ordinal square (stage 2): ALWAYS visible -- empty box = not
        --in queue, number = position. Hiding it when idle made the whole
        --queue feature invisible whenever an order failed to land.
        -- 15.12 (user): пустой квадрат очереди читался как «что-то исследуется» —
        -- показываем его только у реально стоящих в очереди проектов.
        local ord = Shadow.queue[id]
        pcall(function()
            if entry.qs then
                if ord and not isDone then
                    entry.qs:Show()
                    if entry.qt then entry.qt:SetText(tostring(ord)) end
                else
                    entry.qs:Hide()
                end
            end
        end)
    end
end

local bLoggedBeatErr = false
local function UpdateState()
    -- 15.12: каждый хелпер под своим pcall — сбой одного (например, чтение
    -- чужого глобала в строгом Lua) больше не убивает остаток бита: ресайз,
    -- пересборку контента и полоски прогресса.
    local ok1, err1 = pcall(UpdateCatalog)
    local ok2, err2 = pcall(UpdateDelivery)
    if not (ok1 and ok2) and not bLoggedBeatErr then
        bLoggedBeatErr = true
        LOG('TSK research window: beat error: ' .. tostring(err1 or err2))
    end
    -- The compact panel is attached after vanilla orders are created; retry on
    -- every beat until that control cluster exists (replays may never have it).
    if not Bar.panel or not Bar.ordersBg then AttachPanel() end
    UpdateBarState()
    if not Win or Win:IsHidden() then
        -- 15.12: окно могли ресайзнуть/передвинуть в скрытом состоянии —
        -- форсируем пересборку при следующем открытии.
        iLastCW, iLastCH = -1, -1
        return
    end
    if not Plates or not Content then return end
    -- 15.12 (user): ресайз окна не масштабировал контент — двиг engine Window
    -- не всегда вызывает наш OnResizeSet, поэтому следим за размером клиента
    -- здесь: изменился больше чем на 2px — пересобираем контент.
    local okSz, cwNow, chhNow = pcall(function()
        local cg = Win:GetClientGroup()
        return cg.Right() - cg.Left(), cg.Bottom() - cg.Top()
    end)
    if okSz then
        if iLastCW >= 0 and (math.abs(cwNow - iLastCW) > 2 or math.abs(chhNow - iLastCH) > 2) then
            bTabsDirty = true
        end
        iLastCW, iLastCH = cwNow, chhNow
    end
    --deferred content rebuild: mode/page switch -- never inside a control's
    --own event handler
    if bTabsDirty then
        bTabsDirty = false
        -- v22.1: ошибка рендера не должна замораживать бит окна
        local okC, errC = pcall(BuildContent)
        if not okC and not bLoggedBeatErr then
            bLoggedBeatErr = true
            LOG('TSK research window: BuildContent error: ' .. tostring(errC))
        end
    end
    local okP, errP = pcall(UpdatePlates)
    if not okP and not bLoggedBeatErr then
        bLoggedBeatErr = true
        LOG('TSK research window: plates error: ' .. tostring(errP))
    end
end

-- The compact left panel's "Все технологии" button opens this full tree.
-- OpenFromTab/CloseFromTab are kept as aliases for older external callers.
function OpenFullWindow()
    if not Win then BuildWindow() end
    if Win then
        Win:Show()
        UpdateState()
    end
end

function OpenFromTab()
    OpenFullWindow()
end

function CloseFromTab()
    if Win then
        Win:Hide()
    end
    HideTip()
end

function RefreshPanel()
    AttachPanel()
    AttachEconomyDrain()
end

function Install()
    local ok, err = pcall(function()
        if not Win then BuildWindow() end
        SendResearchRates()
        AttachPanel()
        AttachEconomyDrain()
        import('/lua/ui/game/gamemain.lua').AddBeatFunction(OnBeat, true)
    end)
    if ok then
        TSKLogOnce('installed v12 (compact left research panel under orders, own faction only)')
    else
        LOG('TSK research window Install failed: ' .. tostring(err))
    end
end

function OnBeat()
    if not EconDrain.wrapped then AttachEconomyDrain() end
    local ok, err = pcall(UpdateState)
    if not ok and not bLoggedBeatErr then
        bLoggedBeatErr = true
        LOG('TSK research window beat error (logged once): ' .. tostring(err))
    end
end

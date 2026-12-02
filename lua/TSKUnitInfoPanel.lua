---------------------------------------------------------------------------
-- TSK hover info panel (27.11): when the vanilla build menu shows a unit's
-- details, a separate large panel appears at the far right of the screen with
-- a 150x150 icon, the main stats and the description. It has the same
-- tab-l collapse arrow as the research panel.
---------------------------------------------------------------------------
local UIUtil = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Bitmap = import('/lua/maui/bitmap.lua').Bitmap
local Checkbox = import('/lua/maui/checkbox.lua').Checkbox

local PANEL_W = 190
local PANEL_H = 330
local ICON_S = 150
local FRAME_W = PANEL_W + 8
local FRAME_H = PANEL_H + 8
local FactionColors = {
    uef = 'FF3D7EC4', aeon = 'FF72A83D',
    cybran = 'FFC0392B', seraphim = 'FF9A5CB6',
}

local P = {panel = false, outer = false, arrow = false, icon = false, name = false,
    lines = {}, desc = {}, current = false, hidden = false,
    wrapped = false, logged = false, errLogged = false}

local function NewText(parent, str, size, color)
    local ok, t = pcall(function()
        local tx = UIUtil.CreateText(parent, '', size, UIUtil.bodyFont or 'Arial')
        tx:SetColor(color)
        tx:SetText(str)
        return tx
    end)
    if ok then return t end
    return nil
end

local function Trunc(s, n)
    s = tostring(s or '')
    if string.len(s) <= n then return s end
    return string.sub(s, 1, n - 2) .. '...'
end

local function FormatTime(seconds)
    local v = math.floor(tonumber(seconds) or 0)
    local m = math.floor(v / 60)
    local s = v - m * 60
    if s < 0 then s = 0 end
    return tostring(m) .. ':' .. (s < 10 and ('0' .. tostring(s)) or tostring(s))
end

local function SplitText(str, width, maxLines)
    local out = {}
    local s = tostring(str or '')
    s = string.gsub(s, '<LOC [^>]+>', '')
    while string.len(s) > 0 and table.getn(out) < maxLines do
        if string.len(s) <= width then
            table.insert(out, s)
            break
        end
        local part = string.sub(s, 1, width)
        local cut = string.len(part)
        local i = width
        while i > 1 do
           local c = string.sub(s, i, i)
            if c == ' ' or c == '/' or c == ',' then
                part = string.sub(s, 1, i)
                cut = i
                break
            end
            i = i - 1
        end
        table.insert(out, part)
        s = string.sub(s, cut + 1)
    end
    return out
end

local function GetFactionKey()
    local ok, kw = pcall(function()
        local armies = GetArmiesTable().armies
        local fa = GetFocusArmy()
        if not fa or fa <= 0 or not armies[fa] then return nil end
        local info = armies[fa]
        local f = info.faction or info.Faction
        if type(f) == 'string' then return string.lower(f) end
        if type(f) == 'number' then
            local okF, FT = pcall(function() return Factions end)
            if okF and FT and FT[f] and FT[f].Keyword then
                return string.lower(FT[f].Keyword)
            end
        end
        return nil
    end)
    if ok and kw then return kw end
    return 'uef'
end

local function Build()
    if P.panel then return end
    local root = GetFrame(0)

    -- Arrow is now flush with the RIGHT screen edge and the framed panel sits
    -- to its LEFT. Depth beats the full research window (2000).
    local arrow = Checkbox(root)
    local up = UIUtil.UIFile('/game/tab-l-btn/tab-close_btn_up.dds')
    local openUp = UIUtil.UIFile('/game/tab-l-btn/tab-open_btn_up.dds')
    local over = UIUtil.UIFile('/game/tab-l-btn/tab-close_btn_over.dds')
    local openOver = UIUtil.UIFile('/game/tab-l-btn/tab-open_btn_over.dds')
    local dis = UIUtil.UIFile('/game/tab-l-btn/tab-close_btn_dis.dds')
    local openDis = UIUtil.UIFile('/game/tab-l-btn/tab-open_btn_dis.dds')
    pcall(function() arrow:SetNewTextures(up, openUp, over, openOver, dis, openDis) end)
    arrow.Width:Set(18)
    arrow.Height:Set(38)
    LayoutHelpers.AtRightIn(arrow, root, 0)
    pcall(function() arrow.Depth:Set(3001) end)
    P.arrow = arrow

    -- Same skin as compact research/orders panel (user 27.11).
    local fkey = GetFactionKey()
    local outer = Bitmap(root)
    outer:SetSolidColor('FF101820')
    pcall(function()
        outer:SetTexture(UIUtil.SkinnableFile('/game/orders-panel/order-panel_bmp.dds'))
    end)
    outer.Width:Set(FRAME_W)
    outer.Height:Set(FRAME_H)
    outer.Right:Set(function() return arrow.Left() - 2 end)
    -- Keep bottom edge close to compact research panel, raised by ~4cm.
    outer.Bottom:Set(function() return root.Bottom() - 276 end)
    pcall(function() outer.Depth:Set(3000) end)
    outer:Hide()
    P.outer = outer

    arrow.Top:Set(function() return outer.Top() + 18 end)
    local function SetHidden(checked)
        P.hidden = checked
        if checked then
            outer:Hide()
        elseif P.current then
            outer:Show()
        end
    end
    arrow.OnCheck = function(self, checked)
        SetHidden(checked)
    end
    pcall(function()
        import('/lua/ui/game/tooltip.lua').SetTooltipText(arrow, 'Скрыть / показать информацию о юните')
    end)

    local panel = Bitmap(outer)
    panel:SetSolidColor('00000000')
    panel.Width:Set(PANEL_W)
    panel.Height:Set(PANEL_H)
    LayoutHelpers.AtCenterIn(panel, outer, 0, 0)
    pcall(function() panel.Depth:Set(function() return outer.Depth() + 1 end) end)
    P.panel = panel

    P.icon = Bitmap(panel)
    P.icon.Width:Set(ICON_S)
    P.icon.Height:Set(ICON_S)
    LayoutHelpers.AtLeftTopIn(P.icon, panel, math.floor((PANEL_W - ICON_S) / 2), 6)

    P.name = NewText(panel, '', 11, 'FF7FD0FF')
    if P.name then LayoutHelpers.AtLeftTopIn(P.name, panel, 6, 160) end
    -- 15.12 (user): наверху — название, в самом низу — id (поменяны местами).
    P.idtext = NewText(panel, '', 8, 'FF8A93A0')
    if P.idtext then LayoutHelpers.AtLeftTopIn(P.idtext, panel, 8, 322) end

    local ys = {176, 190, 204, 218, 232, 246}
    for i = 1, 6 do
        P.lines[i] = NewText(panel, '', 9, 'FFE8EEF4')
        if P.lines[i] then LayoutHelpers.AtLeftTopIn(P.lines[i], panel, 8, ys[i]) end
    end
    P.desc = {}
    local dy = {268, 281, 294, 307}
    for i = 1, 4 do
        P.desc[i] = NewText(panel, '', 8, 'FFA9B7C6')
        if P.desc[i] then LayoutHelpers.AtLeftTopIn(P.desc[i], panel, 8, dy[i]) end
    end
end

local function SetLine(i, text)
    if P.lines[i] then pcall(function() P.lines[i]:SetText(text) end) end
end

local function ShowUnit(bp, id, iconPath, displayName)
    if not bp or P.hidden then return end
    Build()
    P.current = bp

    local candidates = {}
    local uid = tostring(id or bp.BlueprintId or '')
    local iconid = string.lower(uid)
    if iconPath and iconPath ~= '' then table.insert(candidates, iconPath) end
    if uid ~= '' then
        table.insert(candidates, '/icons/units/' .. uid .. '_icon.dds')
        table.insert(candidates, '/mods/TSK/icons/units/' .. iconid .. '_icon.dds')
    end
    local iconName = bp.General and bp.General.Icon
    if iconName and iconName ~= '' then
        iconName = tostring(iconName)
        table.insert(candidates, '/icons/units/' .. iconName .. '_icon.dds')
        table.insert(candidates, '/icons/units/' .. iconName .. '_btn_up.dds')
    end
    if string.sub(iconid, 1, 3) == 'tsk' and string.sub(iconid, 7, 7) == '9' then
        local suf = string.sub(iconid, 8)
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
        if suf == '100' then table.insert(candidates, '/icons/units/ueb0101_icon.dds')
        elseif suf == '200' then table.insert(candidates, '/icons/units/ueb0201_icon.dds')
        elseif suf == '300' then table.insert(candidates, '/icons/units/ueb0301_icon.dds')
        elseif suf == '400' or suf == '500' then table.insert(candidates, '/icons/units/uel0401_icon.dds')
        elseif line == 3 then
            local cicons = {'/icons/units/uel0105_icon.dds','/icons/units/uel0303_icon.dds','/icons/units/ueb4202_icon.dds','/icons/units/uel0301_icon.dds','/icons/units/uel0401_icon.dds'}
            table.insert(candidates, cicons[level or 1] or map[3])
        elseif map[line] then table.insert(candidates, map[line]) end
    end
    table.insert(candidates, '/icons/units/default_icon.dds')
    local iconFound = false
    for _, rel in candidates do
        local path = rel
        if string.sub(rel, 1, 5) ~= '/mods' then path = UIUtil.UIFile(rel) end
        local okCall, found = pcall(function()
            if path and DiskGetFileInfo(path) then
                P.icon:SetTexture(path)
                return true
            end
            return false
        end)
        if okCall and found then
            iconFound = true
            break
        end
    end
    if not iconFound then
        pcall(function() P.icon:SetSolidColor('FF1B242E') end)
    end

    -- 15.12 (user): здесь показывался id (bp.Name у юнитов нет) — теперь
    -- сначала имя из подсказки платки, затем локализация <unitid>_name,
    -- затем UnitName; id переехал в нижнюю строку панели.
    local bid = string.lower(tostring(bp.BlueprintId or id or ''))
    local name = ''
    if displayName and displayName ~= '' then
        name = displayName
    else
        local okTag, tagRes = pcall(function() return LOC('<LOC ' .. bid .. '_name>x') end)
        if okTag and tagRes and tagRes ~= '' and tagRes ~= 'x' then
            name = tagRes
        else
            local okLoc, locName = pcall(function() return LOC(bp.Name or '') end)
            if okLoc and locName and locName ~= '' then
                name = locName
            elseif bp.General and bp.General.UnitName then
                local okU, u = pcall(function() return LOC(bp.General.UnitName) end)
                name = (okU and u) or bp.General.UnitName
            end
        end
    end
    if name == '' then name = id or '' end
    if P.name then pcall(function() P.name:SetText(Trunc(name, 28)) end) end
    if P.idtext then pcall(function() P.idtext:SetText(Trunc(string.upper(tostring(id or bid)), 30)) end) end

    local eco = bp.Economy or {}
    local def = bp.Defense or {}
    local mass = math.floor(tonumber(eco.BuildCostMass) or 0)
    local energy = math.floor(tonumber(eco.BuildCostEnergy) or 0)
    local time = FormatTime(eco.BuildTime)
    local health = math.floor(tonumber(def.MaxHealth) or 0)

    local damage = 0
    if bp.Weapon then
        for _, w in bp.Weapon do
            local d = math.floor(tonumber(w.Damage) or 0)
            if d > damage then damage = d end
        end
    end

    local unitType = (bp.General and bp.General.UnitType) or ''
    if unitType == '' and bp.Categories then
        for _, c in bp.Categories do
            local s = tostring(c)
            if string.sub(s, 1, 7) ~= 'OVERKILL' and string.sub(s, 1, 8) ~= 'ALLUNITS' then
                unitType = s
                break
            end
        end
    end

    local abilities = {}
    if bp.Abilities then
        for k, v in pairs(bp.Abilities) do
            if v then table.insert(abilities, tostring(k)) end
        end
    end
    if bp.Weapon then
        for _, w in bp.Weapon do
            local c = w.WeaponCategory
            if c and c ~= '' then table.insert(abilities, tostring(c)) end
        end
    end
    local abText = 'нет'
    if table.getn(abilities) > 0 then abText = Trunc(table.concat(abilities, ', '), 20) end

    SetLine(1, 'Масса: ' .. tostring(mass) .. '  Энергия: ' .. tostring(energy))
    SetLine(2, 'Время: ' .. time)
    SetLine(3, 'Здоровье: ' .. tostring(health))
    SetLine(4, 'Урон: ' .. tostring(damage))
    SetLine(5, 'Тип: ' .. Trunc(unitType, 28))
    SetLine(6, 'Способности: ' .. Trunc(abText, 28))

    local desc = ''
    local okD, d = pcall(function() return LOC(bp.Description) end)
    if okD and d then desc = d end
    local parts = SplitText(desc, 30, 4)
    for i = 1, 4 do
        if P.desc[i] then
            pcall(function() P.desc[i]:SetText(parts[i] or '') end)
        end
    end

    -- The arrow state is owned by the user; do not force it on every hover.
    if P.outer then P.outer:Show() end
    if P.panel then P.panel:Show() end
end

local function HideUnit()
    if P.outer then pcall(function() P.outer:Hide() end) end
    if P.panel then pcall(function() P.panel:Hide() end) end
    P.current = false
end

-- Public hooks: the build menu goes through UnitViewDetail, while the TSK
-- research plates have their own hover handler and call these directly.
function ShowBP(bp, id, iconPath, displayName)
    local ok, err = pcall(ShowUnit, bp, id, iconPath, displayName)
    if not ok and not P.errLogged then
        P.errLogged = true
        LOG('TSK unit info panel: show error: ' .. tostring(err))
    end
end

function HideBP()
    pcall(HideUnit)
end

function Install()
    Build()
    if P.wrapped then return end
    local ok, err = pcall(function()
        local uvd = import('/lua/ui/game/unitviewDetail.lua')
        if not uvd then return false end
        local oldShow = uvd.Show
        local oldHide = uvd.Hide
        uvd.Show = function(bp, unit, id)
            if oldShow then pcall(oldShow, bp, unit, id) end
            ShowBP(bp, id)
        end
        -- Old Lua here has no varargs inside nested functions; Hide takes no
        -- arguments anyway, so call it plainly.
        uvd.Hide = function()
            if oldHide then pcall(oldHide) end
            HideBP()
        end
        P.wrapped = true
        LOG('TSK unit info panel: installed')
    end)
    if not ok and not P.logged then
        P.logged = true
        LOG('TSK unit info panel: install failed: ' .. tostring(err))
    end
end

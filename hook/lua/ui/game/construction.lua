--------------------------------------------------------------------------------
-- Hook File: /lua/ui/game/construction.lua
-- TSK: hide structure upgrade buttons (T2/T3 mex, radar, etc.) until EVERY
-- research in the upgrade chain is completed. Also adds separate construction
-- tabs for BrewLAN T4 buildings and mines (sappers / naval engineers only).
--------------------------------------------------------------------------------
do
    local OldFormatData = FormatData
    local OldCreateTabs = rawget(_G, 'CreateTabs')
    local OldOnSelection = rawget(_G, 'OnSelection')
    local OldOnNestedTabCheck = rawget(_G, 'OnNestedTabCheck')
    local bLoggedHide = false
    local bTabsInited = false
    local bTabsFailed = false

    local function GetUpvalue(fn, name)
        local debuglib = rawget(_G, 'debug')
        local getter = debuglib and rawget(debuglib, 'getupvalue')
        if not getter or not fn then return nil end
        local i = 1
        while true do
            local ok, n, v = pcall(getter, fn, i)
            if not ok or not n then return nil end
            if n == name then return v end
            i = i + 1
        end
    end

    local function TSKResearchFinished(id)
        local done = rawget(_G, 'TSKResearchDoneForUI')
        if not done then return false end
        return done[string.lower(tostring(id))] == true
    end

    local function TSKBlueprints()
        return rawget(_G, '__blueprints')
    end

    -- ueb1203 -> ueb1202 -> ueb1102; radar/factory chains work the same way.
    -- UpgradesFromBase covers the chains FAF uses for factory upgrades.
    local function TSKUpgradeChain(id)
        local bps = TSKBlueprints()
        if not bps then return {} end
        local chain, seen = {}, {}
        local cur = string.lower(tostring(id or ''))
        while cur ~= '' and cur ~= 'none' and not seen[cur] do
            table.insert(chain, cur)
            seen[cur] = true
            local bp = bps[cur]
            local from = bp and bp.General and (bp.General.UpgradesFrom or bp.General.UpgradesFromBase)
            if not from or from == '' or from == 'none' then break end
            cur = string.lower(tostring(from))
        end
        return chain
    end

    local function TSKIsUpgrade(id)
        return table.getn(TSKUpgradeChain(id)) >= 2
    end

    -- Returns blocked, missingResearchId.
    local function TSKUpgradeLocked(id)
        local bps = TSKBlueprints()
        local chain = TSKUpgradeChain(id)
        if table.getn(chain) < 2 then return false end
        for _, uid in chain do
            local rid = uid .. 'rnd'
            if bps and bps[rid] and not TSKResearchFinished(rid) then
                return true, rid
            end
        end
        return false
    end

    local function TSKEnhancementLocked(item)
        local enh = string.lower(tostring(item and item.id or ''))
        if enh == '' or string.find(enh, 'remove', 1, true) then return false end
        local rid = nil
        local unitId = string.lower(tostring(item and item.unitID or ''))
        local umap = rawget(_G, 'TSKUnitEnhancementResearchMap')
        if umap and umap[unitId] then rid = umap[unitId][enh] end
        if not rid then
            local fac = ''
            local sel = GetUpvalue(OldOnSelection, 'sortedOptions')
            sel = sel and sel.selection and sel.selection[1]
            local bp = sel and sel.GetBlueprint and sel:GetBlueprint()
            local name = bp and bp.General and bp.General.FactionName or ''
            fac = ({UEF = 'ser', AEON = 'sar', CYBRAN = 'srr', SERAPHIM = 'ssr'})[string.upper(name)] or ''
            local cmap = rawget(_G, 'TSKEnhancementResearchMap')
            if cmap and fac ~= '' and cmap[fac] then
                for key, mapId in pairs(cmap[fac]) do
                    if string.lower(key) == enh then rid = mapId break end
                end
            end
        end
        if rid and not TSKResearchFinished(rid) then return true, rid end
        return false
    end

    function FormatData(unitData, type)
        local data = OldFormatData(unitData, type)
        if not data then return data end

        local out, hidden = {}, {}
        if type == 'construction' then
            for _, item in data do
                local blocked, missing = false, nil
                if item.type == 'item' then blocked, missing = TSKUpgradeLocked(item.id) end
                if blocked then
                    -- FAF inserts a standalone 'arrow' right before each upgrade.
                    if table.getn(out) > 0 and out[table.getn(out)].type == 'arrow' then
                        table.remove(out)
                    end
                    table.insert(hidden, string.lower(tostring(item.id)) .. '(' .. tostring(missing) .. ')')
                else
                    table.insert(out, item)
                end
            end

            -- Remove any arrow left without a visible upgrade item after filtering.
            local clean = {}
            for i, item in out do
                if item.type == 'arrow' then
                    local nextItem = out[i + 1]
                    if not (nextItem and nextItem.type == 'item' and TSKIsUpgrade(nextItem.id)) then
                        -- skip orphan arrow
                    else
                        table.insert(clean, item)
                    end
                else
                    table.insert(clean, item)
                end
            end
            out = clean
        elseif type ~= 'selection' and type ~= 'templates' then
            -- Enhancement tab: commander/SACU upgrades and SEB3404 dishes.
            for _, item in data do
                local blocked, missing = false, nil
                if item.type == 'enhancement' then blocked, missing = TSKEnhancementLocked(item) end
                if blocked then
                    table.insert(hidden, 'enh:' .. tostring(item.id) .. '(' .. tostring(missing) .. ')')
                else
                    table.insert(out, item)
                end
            end
        else
            return data
        end

        if table.getn(hidden) > 0 and not bLoggedHide then
            bLoggedHide = true
            LOG('TSK construction: hidden research-locked upgrades: ' .. table.concat(hidden, ','))
        end
        return out
    end

    -- ===== separate construction tabs: T4 and mines =====
    local function RemoveFromTabs(so, tabs, uid)
        for _, tab in tabs do
            local list = so[tab]
            if type(list) == 'table' then
                local i = 1
                while i <= table.getn(list) do
                    if tostring(list[i]) == tostring(uid) then
                        table.remove(list, i)
                    else
                        i = i + 1
                    end
                end
            end
        end
    end

    local function TSKPopulateCustomTabs()
        if bTabsFailed then return end
        local so = GetUpvalue(OldFormatData, 'sortedOptions')
            or GetUpvalue(OldOnSelection, 'sortedOptions')
        local built = GetUpvalue(OldOnSelection, 'prevBuildables')
        local bps = TSKBlueprints()
        if not so or not built or not bps then return end
        local t4, mines, special = {}, {}, {}
        for _, uid in built do
            local bp = bps[uid]
            local cats = bp and bp.Categories or {}
            if table.find(cats, 'MINE') then table.insert(mines, uid) end
            if table.find(cats, 'TECH4') then table.insert(t4, uid) end
            if table.find(cats, 'SORTSPECIAL') then table.insert(special, uid) end
        end
        for _, uid in t4 do RemoveFromTabs(so, {'t1', 't2', 't3', 't4'}, uid) end
        for _, uid in mines do RemoveFromTabs(so, {'t1', 't2', 't3', 't4', 't5'}, uid) end
        for _, uid in special do RemoveFromTabs(so, {'t1', 't2', 't3', 't4', 't5', 'mines'}, uid) end
        so.t5 = t4
        so.mines = mines
        so.special = special
        local active = GetUpvalue(OldOnNestedTabCheck, 'activeTab')
        local controls = rawget(_G, 'controls')
        if active and controls and controls.choices
           and (active.ID == 't5' or active.ID == 'mines' or active.ID == 'special') then
            controls.choices:Refresh(FormatData(so[active.ID], 'construction'))
        end
    end

    -- Масштабируем ширину вкладок под панель, чтобы не накладывались
    local function TSKScaleTabBar()
        local controls = rawget(_G, 'controls')
        if not controls then return end
        local tabBar = controls.tabGroup or controls.tabBar or rawget(_G, 'constructionTabsBar')
        if not tabBar then return end
        local tabs = GetUpvalue(OldCreateTabs, 'constructionTabs')
        if not tabs then return end
        local tabCount = table.getn(tabs)
        if tabCount <= 0 then return end
        local panelWidth = 0
        if controls.bg and controls.bg.Width then
            panelWidth = controls.bg.Width()
        end
        if panelWidth <= 0 then panelWidth = 640 end
        -- Каждая вкладка получает равную долю ширины, минимум 70px
        local tabWidth = math.max(70, math.floor(panelWidth / tabCount))
        -- Применяем к каждой кнопке вкладки
        local tabButtons = rawget(_G, 'constructionTabButtons') or {}
        if table.getn(tabButtons) > 0 then
            for _, btn in ipairs(tabButtons) do
                if btn and btn.Width then
                    btn.Width:Set(tabWidth)
                end
            end
        end
    end

    local function TSKInstallTabs()
        if bTabsInited or bTabsFailed then return end
        bTabsInited = true
        local tabs = GetUpvalue(OldCreateTabs, 'constructionTabs')
        local nested = GetUpvalue(OldOnNestedTabCheck, 'nestedTabKey')
        if not tabs or not nested then
            bTabsFailed = true
            LOG('TSK construction: could not install T4/mine tabs (upvalues unavailable)')
            return
        end
        for _, id in {'t5', 'mines', 'special'} do
            if not table.find(tabs, id) then
                -- insert before the trailing templates tab
                table.insert(tabs, math.max(1, table.getn(tabs)), id)
            end
        end
        nested.t5 = 'construction'
        nested.mines = 'construction'
        nested.special = 'construction'

        if OldOnSelection then
            function OnSelection(a, b, c)
                OldOnSelection(a, b, c)
                TSKPopulateCustomTabs()
                TSKScaleTabBar()
            end
        end

        -- Пересчитываем ширину вкладок при изменении размера панели
        local oldOnSelection = OnSelection
        if rawget(_G, 'controls') and rawget(_G, 'controls').bg then
            local bg = rawget(_G, 'controls').bg
            local oldWidth = bg.Width
            if oldWidth then
                bg.Width = function(self, ...)
                    local result = oldWidth(self, ...)
                    TSKScaleTabBar()
                    return result
                end
            end
        end

        LOG('TSK construction: installed T4 + mines + special construction tabs')
    end

    if OldCreateTabs then
        function CreateTabs(kind)
            TSKInstallTabs()
            return OldCreateTabs(kind)
        end
    end
end

--------------------------------------------------------------------------------
-- Hook File: /lua/ui/game/construction.lua
-- TSK: hide structure upgrade buttons (T2/T3 mex, radar, etc.) until EVERY
-- research in the upgrade chain is completed. Also splits the build menu into
-- tabs: T1 / T2 / T3 / T4 (TECH4 buildings) / Experimental / Special
-- (SORTSPECIAL units + BrewLAN mines), in addition to the vanilla templates tab.
--------------------------------------------------------------------------------
do
    -- Base globals are captured through pcall: in the FA strict UI sandbox a
    -- plain read of a missing global THROWS and silently kills the whole hook
    -- chunk (game_508123: the hook died before wrapping FormatData and
    -- OnSelection, so selection ran the raw base file whose patched
    -- FormatData crashed the build menu). Direct references, NOT
    -- rawget(_G, ...): _G is not the real globals table in this sandbox and
    -- rawget sees nothing (proved by the gamemain hook logs).
    local function TSKCapture(fn)
        local ok, v = pcall(fn)
        if ok then return v end
        return nil
    end

    local OldFormatData = TSKCapture(function() return FormatData end)
    local OldCreateTabs = TSKCapture(function() return CreateTabs end)
    local OldOnSelection = TSKCapture(function() return OnSelection end)
    local OldOnNestedTabCheck = TSKCapture(function() return OnNestedTabCheck end)
    local bLoggedHide = false
    local bTabsInited = false
    local bTabsFailed = false

    LOG('TSK construction: hook loaded (FormatData=' .. tostring(OldFormatData ~= nil)
        .. ', CreateTabs=' .. tostring(OldCreateTabs ~= nil)
        .. ', OnSelection=' .. tostring(OldOnSelection ~= nil)
        .. ', OnNestedTabCheck=' .. tostring(OldOnNestedTabCheck ~= nil) .. ')')

    -- Tooltip entries for the TSK tabs. Vanilla's t4 tab holds EXPERIMENTAL
    -- units, so its tooltip is overridden to say Tech 4.
    local TSKTabTooltips = {
        construction_tab_t4 = {
            title = '<LOC construction_tab_t4>Tech 4',
            description = '<LOC construction_tab_t4_help>Displays the available Tech 4 structures and units.',
        },
        construction_tab_t4_dis = {
            title = '<LOC construction_tab_t4_dis>Tech 4',
            description = '<LOC construction_tab_t4_dis_help>No Tech 4 units available for the selected builder.',
        },
        construction_tab_exp = {
            title = '<LOC construction_tab_exp>Experimental',
            description = '<LOC construction_tab_exp_help>Displays the available experimental units.',
        },
        construction_tab_exp_dis = {
            title = '<LOC construction_tab_exp_dis>Experimental',
            description = '<LOC construction_tab_exp_dis_help>No experimental units available for the selected builder.',
        },
        construction_tab_special = {
            title = '<LOC construction_tab_special>Special',
            description = '<LOC construction_tab_special_help>Displays mines, walls, sappers and naval engineers.',
        },
        construction_tab_special_dis = {
            title = '<LOC construction_tab_special_dis>Special',
            description = '<LOC construction_tab_special_dis_help>No special units available for the selected builder.',
        },
    }

    local function TSKInstallTabTooltips()
        local ok, TooltipInfo = pcall(import, '/lua/ui/help/tooltips.lua')
        if not ok or not TooltipInfo or not TooltipInfo.Tooltips then return end
        for key, tip in TSKTabTooltips do
            TooltipInfo.Tooltips[key] = tip
        end
    end

    local function GetUpvalue(fn, name)
        local getter = debug and debug.getupvalue or nil
        if not getter or not fn then return nil end
        local i = 1
        while true do
            local ok, n, v = pcall(getter, fn, i)
            if not ok or not n then return nil end
            if n == name then return v end
            i = i + 1
        end
    end

    local function SetUpvalue(fn, name, value)
        local getter = debug and debug.getupvalue or nil
        local setter = debug and debug.setupvalue or nil
        if not getter or not setter or not fn then return false end
        local i = 1
        while true do
            local ok, n, v = pcall(getter, fn, i)
            if not ok or not n then return false end
            if n == name then
                pcall(setter, fn, i, value)
                return true
            end
            i = i + 1
        end
    end

    local function TSKResearchFinished(id)
        local done = TSKResearchDoneForUI
        if not done then return false end
        return done[string.lower(tostring(id))] == true
    end

    local function TSKBlueprints()
        return __blueprints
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
        -- Улучшения командира/САКУ теперь как в ваниле — всегда доступны.
        -- Гейтинг остался только для «тарелок» экспериментального радара TSKULT405.
        local rid = nil
        local unitId = string.lower(tostring(item and item.unitID or ''))
        local umap = TSKUnitEnhancementResearchMap
        if umap and umap[unitId] then rid = umap[unitId][enh] end
        if rid and not TSKResearchFinished(rid) then return true, rid end
        return false
    end

    -- True when the selection stored by the base file can still be queried.
    -- game_508205: the base FormatData crashed in EntityCategoryContains with
    -- a stale/invalid selection object, and every later build-panel refresh
    -- then ran on the emergency formatter, which had no upgrade arrows -- so
    -- T2/T3 extractor upgrades disappeared from the build menu.
    local function TSKSelectionValid()
        local so = GetUpvalue(OldFormatData, 'sortedOptions')
            or GetUpvalue(OldOnSelection, 'sortedOptions')
        local sel = so and so.selection
        if not sel or table.getn(sel) < 1 or not sel[1] then return false end
        local okB, bp = pcall(sel[1].GetBlueprint, sel[1])
        return okB and bp ~= nil
    end

    -- Emergency formatter for the construction tab, used only when the
    -- game's own FormatData is broken (game_508123: the construction.lua
    -- shipped in the game's lua.nx2 calls a nil OldFormatData upvalue, so
    -- the vanilla build menu never fills in). Groups the buildables the
    -- same way vanilla does: SORT* categories separated by spacers.
    local bLoggedFormatFail = false
    local function TSKFallbackFormatConstruction(unitData)
        local retData = {}
        local function SortFunc(u1, u2)
            local b1 = __blueprints[u1]
            local b2 = __blueprints[u2]
            local v1 = b1.BuildIconSortPriority or b1.StrategicIconSortPriority or 0
            local v2 = b2.BuildIconSortPriority or b2.StrategicIconSortPriority or 0
            if v1 >= v2 then
                return false
            end
            return true
        end

        local sortCategories = {
            categories.SORTCONSTRUCTION,
            categories.SORTECONOMY,
            categories.SORTDEFENSE,
            categories.SORTSTRATEGIC,
            categories.SORTINTEL,
            categories.SORTOTHER,
        }
        local miscCats = categories.ALLUNITS
        local sortedUnits = {}
        for i, v in sortCategories do
            local category = v
            local index = i - 1
            while index > 0 do
                category = category - sortCategories[index]
                index = index - 1
            end
            table.insert(sortedUnits, EntityCategoryFilterDown(category, unitData))
            miscCats = miscCats - v
        end
        table.insert(sortedUnits, EntityCategoryFilterDown(miscCats, unitData))

        pcall(function()
            if CreateExtraControls then CreateExtraControls('construction') end
            if SetSecondaryDisplay then SetSecondaryDisplay('buildQueue') end
        end)

        local IsRestricted = false
        pcall(function() IsRestricted = import('/lua/game.lua').IsRestricted end)

        -- Upgrade arrows: the base formatter inserts an arrow before every
        -- unit that is an upgrade of the selected structure (mex T1 -> T2 ->
        -- T3, hydro, generators). Without them the emergency formatter hid
        -- all structure upgrades (game_508205).
        local isStructure = false
        pcall(function()
            local so = GetUpvalue(OldOnSelection, 'sortedOptions')
            local sel = so and so.selection and so.selection[1]
            if sel then
                local bp = sel.GetBlueprint and sel:GetBlueprint() or false
                isStructure = bp and bp.Categories
                    and (table.find(bp.Categories, 'STRUCTURE') ~= nil)
                    and not (table.find(bp.Categories, 'FACTORY')
                             or table.find(bp.Categories, 'EXTERNALFACTORY')) or false
            end
        end)

        for _, units in sortedUnits do
            table.sort(units, SortFunc)
            if not table.empty(units) then
                if not table.empty(retData) then
                    table.insert(retData, {type = 'spacer'})
                end
                for _, unit in units do
                    local restrict = false
                    if IsRestricted then
                        local okR, resR = pcall(IsRestricted, unit, GetFocusArmy())
                        restrict = okR and resR or false
                    end
                    if not restrict then
                        local bp = __blueprints[unit]
                        if isStructure and bp and bp.General
                           and bp.General.UpgradesFrom and bp.General.UpgradesFrom ~= 'none' then
                            table.insert(retData, {type = 'arrow'})
                        end
                        table.insert(retData, {type = 'item', id = unit})
                    end
                end
            end
        end
        return retData
    end

    function FormatData(unitData, type)
        local okF, data
        if type == 'construction' and not TSKSelectionValid() then
            okF, data = false, 'TSK: selection invalid, using emergency formatter'
        else
            okF, data = pcall(OldFormatData, unitData, type)
        end
        if not okF then
            if not bLoggedFormatFail then
                bLoggedFormatFail = true
                LOG('TSK construction: base FormatData failed, switching to the TSK emergency formatter (' .. tostring(data) .. ')')
            end
            if type == 'construction' then
                data = TSKFallbackFormatConstruction(unitData)
            else
                error(data)
            end
        end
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
            -- Enhancement tab: commander/SACU upgrades and TSKULT405 dishes.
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

    -- ===== separate construction tabs: T4 / experimental / special =====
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
        -- Vanilla fills t4 with EXPERIMENTAL; TSK splits it:
        -- t4 = TECH4 units (BrewLAN-style tech 4), exp = EXPERIMENTAL,
        -- special = SORTSPECIAL units + mines. Units matching several
        -- groups land in the first matching tab.
        local t4, exp, special = {}, {}, {}
        for _, uid in built do
            local bp = bps[uid]
            local cats = bp and bp.Categories or {}
            -- 20.12 (user): T4/experimental/special tabs must not show units
            -- that are still research-locked: the unit is only listed once
            -- its <uid>rnd research is finished.
            -- Исключение как в симе (Unit.lua OnStartBuild): Т2/Т3 сапёры
            -- бесплатны, показываем их в «Специальном» сразу.
            local isT23Engineer = table.find(cats, 'ENGINEER')
                and (table.find(cats, 'TECH2') or table.find(cats, 'TECH3'))
                and not table.find(cats, 'EXPERIMENTAL')
                and not table.find(cats, 'COMMAND') and not table.find(cats, 'SUBCOMMANDER')
            local rid = string.lower(tostring(uid)) .. 'rnd'
            if isT23Engineer or not (bps[rid] and not TSKResearchFinished(rid)) then
            if table.find(cats, 'TECH4') then
                table.insert(t4, uid)
            elseif table.find(cats, 'EXPERIMENTAL') then
                table.insert(exp, uid)
            end
            -- 12.12 (user): the special tab holds mines AND walls for all
            -- races, plus the sapper/field engineers (so mine layers are
            -- actually findable).
            if table.find(cats, 'MINE') or table.find(cats, 'SORTSPECIAL')
               or table.find(cats, 'WALL') or table.find(cats, 'FIELDENGINEER') then
                table.insert(special, uid)
            end
            end
        end
        for _, uid in t4 do RemoveFromTabs(so, {'t1', 't2', 't3', 't4'}, uid) end
        for _, uid in exp do RemoveFromTabs(so, {'t1', 't2', 't3', 't4'}, uid) end
        for _, uid in special do RemoveFromTabs(so, {'t1', 't2', 't3', 't4', 'exp'}, uid) end
        so.t4 = t4
        so.exp = exp
        so.special = special
        local active = GetUpvalue(OldOnNestedTabCheck, 'activeTab')
        local controls = controls
        -- 12.12 (user): specials (mines/walls) are removed from t1/t2/t3/t4/exp,
        -- so those tabs must be re-rendered too when one of them is open,
        -- otherwise removed units keep showing until the tab is reselected.
        -- game_508295/508306: обновляем grid ТОЛЬКО если открыта именно
        -- construction-вкладка (главная вкладка «Строительство» отмечена) и
        -- activeTab — живая, видимая, отмеченная construction-вкладка. Иначе
        -- (улучшения САКУ, панель очереди) рисовать construction-контент нельзя.
        local bConstructionView = false
        pcall(function()
            bConstructionView = controls and controls.constructionTab
                and controls.constructionTab:IsChecked() or false
        end)
        if bConstructionView and active and controls and controls.choices and active.ID
           and (active.ID == 't4' or active.ID == 'exp' or active.ID == 'special'
                or active.ID == 't1' or active.ID == 't2' or active.ID == 't3') then
            local bAlive = false
            if controls.tabs then
                for _, tab in controls.tabs do
                    if tab.ID == active.ID then
                        local bHidden, bChecked = false, true
                        pcall(function() bHidden = tab:IsHidden() end)
                        pcall(function() bChecked = tab:IsChecked() end)
                        bAlive = not bHidden and bChecked
                        break
                    end
                end
            end
            if bAlive then
                controls.choices:Refresh(FormatData(so[active.ID], 'construction'))
            end
        end
    end

    -- Масштабируем ширину вкладок под панель, чтобы не накладывались
    local function TSKScaleTabBar()
        local controls = controls
        if not controls then return end
        local tabBar = controls.tabGroup or controls.tabBar or constructionTabsBar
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
        local tabButtons = constructionTabButtons or {}
        if table.getn(tabButtons) > 0 then
            for _, btn in ipairs(tabButtons) do
                if btn and btn.Width then
                    btn.Width:Set(tabWidth)
                end
            end
        end
    end

    -- Пустые вкладки прячутся целиком (ванила оставляет их серыми).
    -- После скрытия вкладки перестраиваются, чтобы не оставалось дыр.
    -- 20.12 (user): когда вкладка строительства закрыта (не нажата ни одна
    -- из трёх верхних вкладок), иконки построек и юнитов оставались висеть на
    -- экране. Прячем всю панель, если не активна ни одна вкладка.
    -- v22 (user): при снятии выделения (клик по пустому месту) панель строительства
    -- иногда оставалась висеть с иконками юнитов и вкладками: ванильный
    -- OnSelection(empty) лишь зовёт layout.OnSelection(true), а отмеченные
    -- вкладки остаются unchecked-состояния не получают. Гасим всё принудительно:
    -- снимаем отметки со ВСЕХ вкладок, чистим сетку и прячем группу.
    local function TSKClearAndHidePanel()
        local controls = controls
        if not controls then return end
        pcall(function()
            if controls.constructionTab and controls.constructionTab:IsChecked() then
                controls.constructionTab:SetCheck(false, true)
            end
            if controls.selectionTab and controls.selectionTab:IsChecked() then
                controls.selectionTab:SetCheck(false, true)
            end
            if controls.enhancementTab and controls.enhancementTab:IsChecked() then
                controls.enhancementTab:SetCheck(false, true)
            end
        end)
        if controls.tabs then
            for _, tab in controls.tabs do
                pcall(function()
                    if tab:IsChecked() then tab:SetCheck(false, true) end
                end)
            end
        end
        pcall(function()
            if controls.choices then
                controls.choices:Refresh(FormatData({}, 'construction'))
            end
        end)
        pcall(function()
            if controls.secondaryChoices then
                controls.secondaryChoices:Refresh(FormatData({}, 'construction'))
            end
        end)
        SetUpvalue(OldOnNestedTabCheck, 'activeTab', nil)
        if controls.constructionGroup and not controls.constructionGroup:IsHidden() then
            controls.constructionGroup:Hide()
        end
    end

    local function TSKSyncPanelVisibility()
        local controls = controls
        if not controls or not controls.constructionGroup then return end
        local anyChecked = false
        pcall(function()
            anyChecked = (controls.constructionTab and controls.constructionTab:IsChecked())
                or (controls.selectionTab and controls.selectionTab:IsChecked())
                or (controls.enhancementTab and controls.enhancementTab:IsChecked())
                or false
        end)
        if not anyChecked then
            -- 21.12: при закрытии панели очищаем сетку, иначе «зависшие»
            -- иконки юнитов остаются от прошлой вкладки строительства.
            -- v20.3: усиленная очистка — Destroy всех детей grid + Refresh
            pcall(function()
                if controls.choices then
                    -- Сначала очищаем данные
                    controls.choices:Refresh(FormatData({}, 'construction'))
                    -- Затем уничтожаем все дочерние элементы (иконки)
                    if controls.choices.DestroyChildren then
                        controls.choices:DestroyChildren()
                    elseif controls.choices.items then
                        for _, item in controls.choices.items do
                            if item and item.Destroy then item:Destroy() end
                        end
                        controls.choices.items = {}
                    end
                    -- Принудительно скрываем все видимые иконки
                    if controls.choices.Depth then
                        local i = 0
                        while true do
                            local child = controls.choices:GetChild(i)
                            if not child then break end
                            if child.Hide then child:Hide() end
                            if child.Destroy then child:Destroy() end
                            i = i + 1
                        end
                    end
                end
            end)
            if not controls.constructionGroup:IsHidden() then
                controls.constructionGroup:Hide()
            end
        end
    end

    -- game_508306: «зависающие» иконки юнитов при выделении САКУ. Причина —
    -- устаревший upvalue activeTab: при переключении на вкладку улучшений
    -- ванильный CreateTabs уничтожает лишние вкладки строительства (t4/exp/
    -- special/templates), но activeTab продолжает указывать на уничтоженную
    -- или переименованную вкладку, и любой поздний SetCheck/Refresh рисует
    -- СТАРЫЙ construction-контент поверх панели улучшений. Чиним: если
    -- активна НЕ вкладка «Строительство», а activeTab — construction-вкладка,
    -- сбрасываем его на реально отмеченную текущую вкладку (или nil).
    local TSKConstructionTabIDs = {t1 = true, t2 = true, t3 = true, t4 = true,
        exp = true, special = true, templates = true}
    local function TSKCheckedMainTab()
        local controls = controls
        if not controls then return nil end
        local ok, r = pcall(function() return controls.constructionTab:IsChecked() end)
        if ok and r then return 'construction' end
        ok, r = pcall(function() return controls.selectionTab:IsChecked() end)
        if ok and r then return 'selection' end
        ok, r = pcall(function() return controls.enhancementTab:IsChecked() end)
        if ok and r then return 'enhancement' end
        return nil
    end

    local function TSKRepairActiveTab()
        local controls = controls
        local view = TSKCheckedMainTab()
        if not view or not controls or not controls.choices then return end
        local active = GetUpvalue(OldOnNestedTabCheck, 'activeTab')
        local replacement = nil
        if controls.tabs then
            for _, tab in controls.tabs do
                local bChecked = false
                pcall(function() bChecked = tab:IsChecked() end)
                if bChecked then replacement = tab break end
            end
        end
        -- Инвариант ванили: activeTab == единственная отмеченная вложенная
        -- вкладка (для selection -- nil). Нарушение = устаревший указатель.
        local bStale = false
        if view == 'construction' then
            bStale = not (replacement and active == replacement
                and replacement.ID and TSKConstructionTabIDs[replacement.ID])
        elseif view == 'enhancement' then
            bStale = not (replacement and active == replacement and replacement.ID)
        else
            bStale = active ~= nil or replacement ~= nil
        end
        if not bStale then return end
        SetUpvalue(OldOnNestedTabCheck, 'activeTab', replacement)
        LOG('TSK construction: repaired stale activeTab (was ' .. tostring(active and active.ID)
            .. ', now ' .. tostring(replacement and replacement.ID or 'nil') .. ')')
        -- Починка указателя не убирает УЖЕ нарисованное: перерисовываем сетку
        -- правильным содержимым (или очищаем, если рисовать нечего).
        pcall(function()
            local so = GetUpvalue(OldFormatData, 'sortedOptions')
                or GetUpvalue(OldOnSelection, 'sortedOptions')
            local data = replacement and so and so[replacement.ID] or nil
            if data and not table.empty(data) then
                controls.choices:Refresh(FormatData(data, replacement.ID))
                return
            end
            local bRedrawn = false
            if controls.tabs and so then
                for _, tab in controls.tabs do
                    local d = so[tab.ID]
                    local bHidden = false
                    pcall(function() bHidden = tab:IsHidden() end)
                    if d and not table.empty(d) and not bHidden then
                        tab:SetCheck(true)
                        bRedrawn = true
                        break
                    end
                end
            end
            if not bRedrawn then
                controls.choices:Refresh(FormatData({}, 'construction'))
            end
        end)
    end

    local function TSKHideEmptyTabs()
        local so = GetUpvalue(OldFormatData, 'sortedOptions')
            or GetUpvalue(OldOnSelection, 'sortedOptions')
        if not so or not controls or not controls.tabs then return end
        local bChanged = false
        local checkedHidden = false
        for _, tab in controls.tabs do
            local id = tab.ID
            local empty = not (so[id] and not table.empty(so[id]))
            if empty then
                if not tab:IsHidden() then
                    local wasChecked = false
                    pcall(function() wasChecked = tab:IsChecked() end)
                    tab:Hide()
                    if tab.disabledGroup then tab.disabledGroup:Hide() end
                    if wasChecked then checkedHidden = true end
                    bChanged = true
                end
            elseif tab:IsHidden() then
                tab:Show()
                if tab.disabledGroup then tab.disabledGroup:Show() end
                bChanged = true
            end
        end
        if bChanged then
            pcall(function()
                import(UIUtil.GetLayoutFilename('construction')).LayoutTabs(controls)
            end)
            if checkedHidden then
                for _, tab in controls.tabs do
                    local so2 = so[tab.ID]
                    if not tab:IsHidden() and so2 and not table.empty(so2) then
                        pcall(function() tab:SetCheck(true) end)
                        break
                    end
                end
            end
        end
    end

    local function TSKInstallTabs()
        if bTabsInited or bTabsFailed then return end
        bTabsInited = true
        TSKInstallTabTooltips()
        local tabs = GetUpvalue(OldCreateTabs, 'constructionTabs')
        local nested = GetUpvalue(OldOnNestedTabCheck, 'nestedTabKey')
        if not tabs or not nested then
            bTabsFailed = true
            LOG('TSK construction: could not install T4/experimental/special tabs (upvalues unavailable)')
            return
        end
        for _, id in {'exp', 'special'} do
            if not table.find(tabs, id) then
                -- insert before the trailing templates tab
                table.insert(tabs, math.max(1, table.getn(tabs)), id)
            end
        end
        nested.exp = 'construction'
        nested.special = 'construction'

        -- Пересчитываем ширину вкладок при изменении размера панели
        if controls and controls.bg then
            local bg = controls.bg
            local oldWidth = bg.Width
            if oldWidth then
                bg.Width = function(self)
                    local result = oldWidth(self)
                    TSKScaleTabBar()
                    return result
                end
            end
        end

        LOG('TSK construction: installed T4 + experimental + special construction tabs')
    end

    if OldCreateTabs then
        function CreateTabs(kind)
            TSKInstallTabs()
            local res = OldCreateTabs(kind)
            pcall(TSKRepairActiveTab)
            pcall(TSKHideEmptyTabs)
            pcall(TSKSyncPanelVisibility)
            return res
        end
    else
        LOG('TSK construction: CreateTabs not found, TSK build tabs disabled')
    end

    local OldOnTabCheck = TSKCapture(function() return OnTabCheck end)
    if OldOnTabCheck then
        function OnTabCheck(self, checked)
            local res = OldOnTabCheck(self, checked)
            pcall(TSKRepairActiveTab)
            pcall(TSKSyncPanelVisibility)
            return res
        end
    end

    -- The install must not depend on CreateTabs being called through the
    -- wrapper: OnSelection fires on EVERY selection change and triggers
    -- the vanilla tab creation via constructionTab:SetCheck(true).
    if OldOnSelection then
        function OnSelection(a, b, c)
            TSKInstallTabs()
            local res = OldOnSelection(a, b, c)
            -- v22 (user): пустое выделение = панель обязана исчезнуть целиком.
            local selEmpty = (type(b) ~= 'table') or (table.getn(b) == 0)
            if selEmpty then
                pcall(TSKClearAndHidePanel)
                return res
            end
            pcall(TSKRepairActiveTab)
            pcall(TSKPopulateCustomTabs)
            pcall(TSKHideEmptyTabs)
            pcall(TSKSyncPanelVisibility)
            pcall(TSKScaleTabBar)
            return res
        end
    end

    -- 15.12 (user): меню строительства не обновлялось после завершения
    -- исследования — приходилось заново выделять командира/завод. Окно
    -- исследований зовёт эту функцию: полный прогон OnSelection на текущем
    -- выделении пересобирает sortedOptions (включая T2/T3 заводы и вкладку T4)
    -- и заново прогоняет наши кастомные вкладки. rawget(_G,...) в UI-песочнице
    -- не видит базовые глобалы, поэтому окно зовёт её прямым именем.
    function TSKRefreshConstruction()
        local done = pcall(function()
            local sel = GetSelectedUnits and GetSelectedUnits() or false
            if not sel or table.empty(sel) then return end
            local cats = {}
            for _, u in sel do
                local bp = u.GetBlueprint and u:GetBlueprint() or false
                local bc = bp and bp.Economy and bp.Economy.BuildableCategory or false
                if bc then
                    for _, catEntry in bc do table.insert(cats, catEntry) end
                end
            end
            if table.empty(cats) then return end
            if OldOnSelection then
                OnSelection(cats, sel, false)
            end
        end)
        pcall(TSKPopulateCustomTabs)
        pcall(TSKHideEmptyTabs)
        pcall(TSKSyncPanelVisibility)
        pcall(TSKScaleTabBar)
        if not done and not bLoggedHide then
            bLoggedHide = true
            LOG('TSK construction: refresh after research failed (no selection?)')
        end
    end
    -- This file is imported as a module: a plain `function TSKRefreshConstruction`
    -- lands in the module env and is INVISIBLE to the research window chunk
    -- (game_508100: "access to nonexistent global variable"). Publish to the
    -- real globals table so other UI chunks can call it.
    _G.TSKRefreshConstruction = TSKRefreshConstruction
end

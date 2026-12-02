-- TSK: gate ACU/SACU enhancements behind research.
do
    local OldUnit = Unit

    -- TSK 2026-12-01: a T3 upgrade button must not work when only the T3
    -- research is finished. FAF queues the whole T2 -> T3 chain on one click,
    -- so every research in UpgradesFrom/UpgradesFromBase must be done.
    local function TSKUpgradeResearchBlocked(army, id)
        local bps = rawget(_G, '__blueprints')
        if not bps then return false end
        local done = rawget(_G, 'TSKResearchDone')
        local doneArmy = done and done[army] or nil
        local cur = string.lower(tostring(id or ''))
        local seen = {}
        while cur ~= '' and cur ~= 'none' and not seen[cur] do
            seen[cur] = true
            local rid = cur .. 'rnd'
            if bps[rid] and (not doneArmy or not doneArmy[rid]) then
                return true, rid
            end
            local bp = bps[cur]
            local from = bp and bp.General and (bp.General.UpgradesFrom or bp.General.UpgradesFromBase)
            if not from or from == '' or from == 'none' then break end
            cur = string.lower(tostring(from))
        end
        return false
    end

    Unit = Class(OldUnit) {
        TSKEnhancementResearchId = function(self, enh)
            local bp = self:GetBlueprint()
            if not bp then return nil end
            -- Улучшения EXPERIMENTAL-радара TSKULT405 исследуются отдельно.
            local uid = string.lower(bp.BlueprintId or '')
            local unitMap = rawget(_G, 'TSKUnitEnhancementResearchMap')
            if unitMap and unitMap[uid] then
                local urid = unitMap[uid][string.lower(tostring(enh or ''))]
                if urid then return urid end
            end
            local cats = bp.Categories or {}
            local isCmd = table.find(cats, 'COMMAND') or table.find(cats, 'SUBCOMMANDER')
            if not isCmd then return nil end
            local fac = (bp.General and bp.General.FactionName) or nil
            local prefix = ({UEF='ser',AEON='sar',CYBRAN='srr',SERAPHIM='ssr'})[string.upper(fac or '')]
            if not prefix then return nil end
            local map = rawget(_G,'TSKEnhancementResearchMap')
            if not map or not map[prefix] then return nil end
            return map[prefix][enh]
        end,

        TSKCanApplyEnhancement = function(self, enh)
            local rid = self:TSKEnhancementResearchId(enh)
            if not rid then return true end
            local done = rawget(_G,'TSKResearchDone')
            local army = self:GetArmy()
            if done and done[army] and done[army][rid] then return true end
            return false
        end,

        CreateEnhancement = function(self, enh)
            if not self:TSKCanApplyEnhancement(enh) then
                WARN('TSK enhancement blocked: ' .. tostring(enh) .. ' army=' .. tostring(self:GetArmy()))
                return
            end
            return OldUnit.CreateEnhancement(self, enh)
        end,

        OnStartBuild = function(self, unitBeingBuilt, order)
            -- Gate every research-locked build, not just 'Upgrade': FAF can
            -- queue a whole upgrade chain from one button click.
            if unitBeingBuilt and not unitBeingBuilt.Dead and not self.Dead then
                local ok, blocked, uid = pcall(function()
                    local ubp = unitBeingBuilt.GetBlueprint and unitBeingBuilt:GetBlueprint() or nil
                    if not ubp then return false, '' end
                    local id = string.lower(ubp.BlueprintId or unitBeingBuilt.UnitId or '')
                    if id == '' then return false, '' end
                    local cats = ubp.Categories or {}
                    if not table.find(cats, 'RESEARCHLOCKED') then return false, id end
                    local army = self:GetArmy()
                    -- T2/T3 engineers are explicitly free when factory exists.
                    local isT23Engineer = table.find(cats, 'ENGINEER')
                        and (table.find(cats, 'TECH2') or table.find(cats, 'TECH3'))
                        and not table.find(cats, 'EXPERIMENTAL')
                        and not table.find(cats, 'COMMAND') and not table.find(cats, 'SUBCOMMANDER')
                    if isT23Engineer then return false, id end
                    local blocked, missing = TSKUpgradeResearchBlocked(army, id)
                    if blocked then return true, id .. ' needs=' .. tostring(missing) end
                    return false, id
                end)
                if ok and blocked then
                    WARN('TSK upgrade blocked by research: ' .. tostring(uid) .. ' army=' .. tostring(self:GetArmy()))
                    pcall(function() IssueStop({self}) end)
                    return
                end
            end
            return OldUnit.OnStartBuild(self, unitBeingBuilt, order)
        end,

        -- Сапёры (FIELDENGINEER) — разминирователи: лёгкий поток раз в 2.5 сек
        -- ищет ближайшую вражескую мину в зоне. Мины важнее любых приказов:
        -- бросает всё и идёт разминировать. Недостижимые мины временно
        -- исключаются, чтобы сапёр не залипал. Нагрузка минимальна.
        TSKMinesweeperThread = function(self)
            local target, stuck, reissues, lastPos = nil, 0, 0, nil
            local black = {}
            while not self.Dead do
                WaitSeconds(2.5)
                if self.Dead then return end
                local pos = self:GetPosition()
                if target and target.Dead then
                    target, stuck, reissues, lastPos = nil, 0, 0, nil
                end
                local best, bestD = nil, 1e9
                local mines = self:GetAIBrain():GetUnitsAroundPoint(
                    categories.MINE, pos, 15, 'Enemy')
                for _, m in pairs(mines) do
                    if not m.Dead and not black[m] then
                        local mp = m:GetPosition()
                        local d = VDist2(pos[1], pos[3], mp[1], mp[3])
                        if d < bestD then
                            best = m
                            bestD = d
                        end
                    end
                end
                if best then
                    if best ~= target then
                        target, stuck, reissues, lastPos = best, 0, 0, pos
                        IssueClearCommands({self})
                        IssueReclaim({self}, best)
                    elseif bestD < 5 or (lastPos and VDist2(pos[1], pos[3], lastPos[1], lastPos[3]) > 0.5) then
                        -- Копаем или идём к мине — всё нормально.
                        stuck, reissues, lastPos = 0, 0, pos
                    else
                        -- Стоим далеко от мины ~20 сек: пробуем ещё раз,
                        -- после 3 неудач считаем мину недостижимой и пропускаем.
                        stuck = stuck + 1
                        if stuck > 7 then
                            reissues = reissues + 1
                            if reissues > 2 then
                                black[target] = true
                                target, stuck, reissues, lastPos = nil, 0, 0, nil
                            else
                                IssueClearCommands({self})
                                IssueReclaim({self}, target)
                                stuck, lastPos = 0, pos
                            end
                        end
                    end
                end
            end
        end,

        OnStopBeingBuilt = function(self, builder, layer)
            OldUnit.OnStopBeingBuilt(self, builder, layer)
            local bp = self:GetBlueprint()
            local cats = (bp and bp.Categories) or {}
            if table.find(cats, 'FIELDENGINEER') and not self.TSKMinesweeperForked then
                self.TSKMinesweeperForked = true
                self:ForkThread(self.TSKMinesweeperThread)
            end
        end,

        OnCreate = function(self)
            OldUnit.OnCreate(self)
            local bp = self:GetBlueprint()
            if not bp then return end
            local cats = bp.Categories or {}
            local isCmd = table.find(cats, 'COMMAND') or table.find(cats, 'SUBCOMMANDER')
            if not isCmd then return end
            local fac = (bp.General and bp.General.FactionName) or nil
            local prefix = ({UEF='ser',AEON='sar',CYBRAN='srr',SERAPHIM='ssr'})[string.upper(fac or '')]
            if not prefix then return end
            local map = rawget(_G,'TSKEnhancementResearchMap')
            if not map or not map[prefix] then return end
            local done = (rawget(_G,'TSKResearchDone') or {})[self:GetArmy()] or {}
            local restr = {}
            for key, rid in pairs(map[prefix]) do
                if not done[string.lower(rid)] then table.insert(restr, key) end
            end
            if table.getn(restr) > 0 then
                self:ForkThread(function(unit, r)
                    WaitTicks(10)
                    if unit.Dead then return end
                    if ScenarioFramework and ScenarioFramework.RestrictEnhancements then
                        pcall(ScenarioFramework.RestrictEnhancements, r)
                    elseif import('/lua/enhancementcommon.lua').RestrictEnhancements then
                        pcall(import('/lua/enhancementcommon.lua').RestrictEnhancements, r)
                    end
                end, self, restr)
            end
        end,
    }
end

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
-- Research Mode - хук юнитов. Готовые юниты наследуют баффы армии.
-- Всё через _G.RSR_Control в pcall, чтобы ошибка мода не ломала
-- постройку юнитов. Только явные параметры (без ...).

local RSR_OnStopBeingBuilt = Unit.OnStopBeingBuilt
function Unit:OnStopBeingBuilt(builder, layer)
    local r = RSR_OnStopBeingBuilt(self, builder, layer)
    pcall(function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnUnitBuilt then M.OnUnitBuilt(self) end
    end)
    return r
end

-- Убитая масса в счёт исследования тира. Жертва засчитывается тому,
-- кто её убил (instigator); своих не считаем - это решает control.lua.
local RSR_OnKilled = Unit.OnKilled
function Unit:OnKilled(instigator, type, overkillRatio)
    local r = RSR_OnKilled(self, instigator, type, overkillRatio)
    pcall(function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnUnitKilled then M.OnUnitKilled(self, instigator) end
    end)
    return r
end

-- v74: перехват входящего урона для боевых пассивов (криты, транс,
-- последний рубеж, перерождение, дым, стойкость). Множитель считает
-- движок способностей; 1 = без изменений. Только явные параметры.
local RSR_OnDamage = Unit.OnDamage
function Unit:OnDamage(instigator, amount, vector, damageType)
    local m = 1
    pcall(function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnUnitDamage then
            m = M.OnUnitDamage(self, instigator, amount) or 1
        end
    end)
    if m < 0 then m = 0 end
    return RSR_OnDamage(self, instigator, amount * m, vector, damageType)
end

-- Hard ACU enhancement gate by tech tiers (sim side, ENGINEERING
-- entries only - owner decision 2026-09-25). The blueprint entry of
-- the clicked enhancement is passed along: control.lua reads the tier
-- from its display name ('Tech N ... Engineering', e.g. BlackOps ACU
-- ladders); unmarked vanilla ids fall back to the static gate list.
-- Only explicit parameters.
local RSR_OnWorkBegin = Unit.OnWorkBegin
function Unit:OnWorkBegin(work)
    local blocked = false
    pcall(function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.IsEnhanceBlocked then
            local ebp = nil
            if self.Blueprint ~= nil and self.Blueprint.Enhancements ~= nil then
                ebp = self.Blueprint.Enhancements[work]
            end
            blocked = (M.IsEnhanceBlocked(self.Army, work, ebp) == true)
        end
    end)
    if blocked then
        LOG('Research Mode: enh ' .. tostring(work)
            .. ' BLOCKED (tier gate) army '
            .. tostring(self.Army))
        pcall(function() self:OnWorkFail(work) end)
        return false
    end
    return RSR_OnWorkBegin(self, work)
end

-- Композиция множителя скорости.
--
-- У юнита ровно ОДИН слот множителя скорости, и в базовой игре его
-- пишут около дюжины мест: замедление десанта/амфибий в воде, загруженный
-- транспорт, падающий подбитый самолёт и восемь юнит-скриптов напрямую
-- (Салем ставит 0.5 на суше и 1 в воде). Прямая запись нашего баффа в
-- этот слот означает "кто последний, тот и прав". Перекрытие метода
-- заставляет значения перемножаться: чужое значение запоминается как
-- база, наш множитель ложится сверху.
local RSR_EngineSetSpeedMult = moho.unit_methods.SetSpeedMult

function Unit:SetSpeedMult(mult)
    self.RSR_BaseSpeedMult = mult
    local ours = self.RSR_SpeedBuff or 1
    return RSR_EngineSetSpeedMult(self, mult * ours)
end

-- v67 (bug report #20): production recalc must not wipe enhancement
-- bonuses.
--
-- The stock UpdateProductionValues writes ABSOLUTE values from the
-- blueprint: bp.ProductionPerSecond* x AdjMod. Any script that put a
-- flat bonus on top (BlackOps ACU production enhancements write
-- bpBase + bonus) loses it the moment ANY EnergyProduction or
-- MassProduction buff fires a recalc - adjacency links, and our own
-- RSR_ECON research did exactly that to an upgraded ACU (production
-- dropped back to the blueprint value).
--
-- Fix: record every value anyone writes through the two production
-- setters, and let the recalc first compute what the formula alone
-- gives, then re-add whatever scripts had added on top of the PREVIOUS
-- formula value. The setters below only RECORD - they never change
-- behavior, so paragon-style loops that rewrite their totals every
-- second keep working untouched.
local RSR_EngineSetProdE = moho.unit_methods.SetProductionPerSecondEnergy
local RSR_EngineSetProdM = moho.unit_methods.SetProductionPerSecondMass

-- engine methods missing (a future engine change): install nothing and
-- leave production handling stock, rather than crash every call
if RSR_EngineSetProdE ~= nil and RSR_EngineSetProdM ~= nil then

function Unit:SetProductionPerSecondEnergy(v)
    self.RSR_WrittenProdE = v
    return RSR_EngineSetProdE(self, v)
end

function Unit:SetProductionPerSecondMass(v)
    self.RSR_WrittenProdM = v
    return RSR_EngineSetProdM(self, v)
end

local RSR_UPVBase = Unit.UpdateProductionValues

function Unit:UpdateProductionValues()
    if RSR_UPVBase == nil then return end
    local beforeE = self.RSR_WrittenProdE
    local beforeM = self.RSR_WrittenProdM
    local prevFE = self.RSR_UPVFormulaE
    local prevFM = self.RSR_UPVFormulaM

    local r = RSR_UPVBase(self)
    -- the base call wrote its formula values through the recording
    -- setters above; the post-processing must never break a buff
    pcall(function()
        local bp = self.Blueprint
        local bpEcon = bp ~= nil and bp.Economy or nil
        if bpEcon == nil then return end
        local fE = (bpEcon.ProductionPerSecondEnergy or 0)
                   * (self.EnergyProdAdjMod or 1)
        local fM = (bpEcon.ProductionPerSecondMass or 0)
                   * (self.MassProdAdjMod or 1)
        self.RSR_UPVFormulaE = fE
        self.RSR_UPVFormulaM = fM
        -- what scripts changed on top of the previous recalc result
        -- v105 fix (owner 06.11 "энхант БМК на ресурсы перестает работать
        -- при прокачке нескольких энчантов"): a unit whose FIRST-EVER
        -- recalc happens after a script bonus was written (modded ACUs:
        -- no adjacency events, no prior production buff) has
        -- prevFE/prevFM == nil; the old guard dropped the whole delta and
        -- the recalc wiped the enhancement bonus back to the formula. On
        -- a first recalc the current formula IS the previous one (no
        -- AdjMod movement happened before), so fall back to it.
        local addE = 0
        local addM = 0
        if beforeE ~= nil then addE = beforeE - (prevFE or fE) end
        if beforeM ~= nil then addM = beforeM - (prevFM or fM) end
        if addE ~= 0 then
            RSR_EngineSetProdE(self, fE + addE)
            self.RSR_WrittenProdE = fE + addE
        end
        if addM ~= 0 then
            RSR_EngineSetProdM(self, fM + addM)
            self.RSR_WrittenProdM = fM + addM
        end
    end)
    return r
end

end -- engine production setters present

-- Build discounts (SPEC research).
--
-- UpdateConsumptionValues is where a builder decides what it pays: the
-- stock body multiplies the summed costs by MassBuildAdjMod /
-- EnergyBuildAdjMod and hands the per-second rates to the engine. Build
-- speed is untouched, only the price moves. The multiplier is resolved
-- on the TARGET of the build, so "unit discount" and "building
-- discount" are separate researches.
--
-- The multiplier is applied ONLY around the base call and then
-- restored: the two fields belong to adjacency, a persistent write
-- would break the neighbouring-building bonus.
--
-- The target is saved in OnStartBuild BEFORE the base call: external
-- factories assign UnitBeingBuilt only AFTER it, and without the saved
-- target the whole build would pay the full price.
local RSR_OnStartBuildCost = Unit.OnStartBuild
function Unit:OnStartBuild(built, order)
    self.RSR_CostTarget = built
    return RSR_OnStartBuildCost(self, built, order)
end

local RSR_OnStopBuildCost = Unit.OnStopBuild
function Unit:OnStopBuild(built, order)
    self.RSR_CostTarget = nil
    return RSR_OnStopBuildCost(self, built, order)
end

local function RSR_CostMultOf(builder, target)
    if builder == nil or target == nil then return nil end
    local m = nil
    pcall(function()
        local mods = rawget(_G, 'RSR_CostMods')
        if mods == nil then return end
        local mine = mods[builder.Army]
        if mine == nil then return end
        local fn = rawget(_G, 'RSR_CostMultFor')
        if fn == nil then return end
        m = fn(mine, target)
    end)
    return m
end

-- HOOK ORDER GUARD (owner bug report 2026-10-01: "discounts never
-- work"). Another mod of the pack (Experimental Enhancements) ships a
-- FULL COPY of the stock UpdateConsumptionValues, and its hook file is
-- applied AFTER this one - the copy REPLACES the table entry and
-- silently kills the wrapper installed below. Therefore the wrapper is
-- installed twice: right here at hook load, and AGAIN from control.lua
-- after every mod has loaded, re-capturing whatever version survived
-- and layering ours on top. The function reference doubles as the
-- marker: a repeated install is a no-op.
local RSR_CostBase = nil

local function RSR_CostWrapper(self)
    -- GetFocusUnit is engine state and is not filled at every price
    -- evaluation point, so fall back to the target saved in
    -- OnStartBuild.
    local target = nil
    pcall(function()
        target = self:GetFocusUnit()
        if target == nil then target = self.UnitBeingBuilt end
        if target == nil then target = self.RSR_CostTarget end
    end)

    if RSR_CostBase == nil then return end
    local m = RSR_CostMultOf(self, target)
    if m == nil or m == 1 then
        return RSR_CostBase(self)
    end

    -- Multiply only around the base call, then restore the fields.
    local savedM = self.MassBuildAdjMod
    local savedE = self.EnergyBuildAdjMod
    self.MassBuildAdjMod   = (savedM or 1) * m
    self.EnergyBuildAdjMod = (savedE or 1) * m

    local r = RSR_CostBase(self)

    self.MassBuildAdjMod   = savedM
    self.EnergyBuildAdjMod = savedE
    return r
end

-- Returns true when the wrapper was (re)installed over a foreign
-- function; control.lua logs that - it means a late mod hook had
-- shadowed us between the installs.
local function InstallCostHook()
    local current = Unit.UpdateConsumptionValues
    if current == nil then return false end
    if current == RSR_CostWrapper then return false end
    RSR_CostBase = current
    Unit.UpdateConsumptionValues = RSR_CostWrapper
    return true
end

InstallCostHook()
rawset(_G, 'RSR_ReassertCostHook', InstallCostHook)

-- v29: sim-side AI build-order filter.
--
-- A stock FAF AI (M28 and friends) issues every build order through
-- the SIM engine globals IssueBuildMobile (engineers/ACU build),
-- IssueBuildFactory (factory production) and IssueUpgrade (mex and
-- factory upgrades). It cannot read the research panel, so while a
-- tier lock is up it re-orders the same vanilla T2 buildings every AI
-- cycle: the engine accepts the order, creates the target, rejects it
-- in OnStartBuild and destroys it again (~2800 rejected attempts in 8
-- minutes in game_27879378; the build-effect spam of that loop
-- crashed the game with "Game object has been destroyed").
--
-- The wrappers below drop such orders BEFORE they reach the engine.
-- control.lua lifts the lock the moment the AI finishes the research
-- (its tier priority makes that the first thing it does), and the
-- orders start passing again. HUMAN orders are untouched: the UI
-- issues them in the USER Lua state, which has its own set of globals.
local RSR_DroppedOrders = {}

local function RSR_OrderBlocked(units, bp)
    if type(bp) ~= 'string' then return false end
    local u = nil
    if type(units) == 'table' then u = units[1] end
    if u == nil then return false end
    local army = u.Army
    if army == nil then return false end

    local blocked = false
    pcall(function()
        local M = rawget(_G, 'RSR_Control')
        if M ~= nil and M.BuildLocked ~= nil then
            blocked = (M.BuildLocked(army, bp) == true)
        end
    end)
    if not blocked then return false end

    -- One line per army+blueprint: the AI retries the same order every
    -- cycle until the research completes, and a log line per drop
    -- would recreate the spam this filter exists to kill.
    local key = tostring(army) .. ':' .. bp
    if RSR_DroppedOrders[key] == nil then
        RSR_DroppedOrders[key] = true
        LOG('Research Mode: dropping AI build orders for locked "'
            .. tostring(bp) .. '" (army ' .. tostring(army)
            .. ') until the research completes')
    end
    return true
end

local RSR_OrigBuildMobile = rawget(_G, 'IssueBuildMobile')
if RSR_OrigBuildMobile ~= nil then
    rawset(_G, 'IssueBuildMobile', function(units, loc, bp, face)
        if RSR_OrderBlocked(units, bp) then return end
        return RSR_OrigBuildMobile(units, loc, bp, face)
    end)
end

local RSR_OrigBuildFactory = rawget(_G, 'IssueBuildFactory')
if RSR_OrigBuildFactory ~= nil then
    rawset(_G, 'IssueBuildFactory', function(units, bp, count)
        if RSR_OrderBlocked(units, bp) then return end
        return RSR_OrigBuildFactory(units, bp, count)
    end)
end

local RSR_OrigUpgrade = rawget(_G, 'IssueUpgrade')
if RSR_OrigUpgrade ~= nil then
    rawset(_G, 'IssueUpgrade', function(units, bp)
        if RSR_OrderBlocked(units, bp) then return end
        return RSR_OrigUpgrade(units, bp)
    end)
end

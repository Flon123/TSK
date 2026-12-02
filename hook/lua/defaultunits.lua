--------------------------------------------------------------------------------
-- Research item stuff
--------------------------------------------------------------------------------
local Game = import('/lua/game.lua')
local VersionIsFAF = function() return string.sub(GetVersion(),1,3) == '1.5' and tonumber(string.sub(GetVersion(),5)) > 3603 end
-- DummyUnit is exported by /lua/sim/unit.lua in modern FA (FAF); define it for the research classes.
local DummyUnit = import('/lua/sim/unit.lua').DummyUnit
local Buff = {}
-- Wizardry to make FA buff scripts not break the game on original SupCom.
if not string.sub(GetVersion(),1,3) == '1.1' or string.sub(GetVersion(),1,3) == '1.0' then Buff = import('/lua/sim/Buff.lua') else Buff.ApplyBuff = function() end end

--------------------------------------------------------------------------------
-- TSK research panel mechanics (namespaced, no mnb dependency).
-- Upgrade ids: tsk<prefix>9<techid>00  (prefix ser/sar/srr/ssr).
-- Unit unlock ids: <unitid>rnd.
--------------------------------------------------------------------------------
local TSKFacPrefix = { UEF = 'ser', AEON = 'sar', CYBRAN = 'srr', SERAPHIM = 'ssr' }
local TSKIdPrefix = { e = 'ser', a = 'sar', r = 'srr', s = 'ssr' }

-- TSK 2026-12-01: GAF's strict Lua env throws on bare references to globals
-- that do not exist (e.g. AddRestriction), so every optional API is probed with
-- rawget(). We mirror the legacy build restriction into the game.lua
-- restrictions table when that table is exposed; this is what the build UI reads.
local function TSKGameRestrictionTable()
    local get = rawget(_G, 'GetRestrictions')
    if not get then return nil end
    local ok, r = pcall(get)
    if ok and type(r) == 'table' then return r end
    return nil
end

local function TSKSetRestrictionById(army, id, blocked)
    id = string.lower(tostring(id or ''))
    if id == '' then return end
    local cat = categories[id]
    if cat then
        if blocked then
            local addB = rawget(_G, 'AddBuildRestriction')
            if addB then pcall(addB, army, cat) end
            local add = rawget(_G, 'AddRestriction')
            if add then pcall(add, cat, army) end
        else
            local remB = rawget(_G, 'RemoveBuildRestriction')
            if remB then pcall(remB, army, cat) end
            local rem = rawget(_G, 'RemoveRestriction')
            if rem then pcall(rem, cat, army) end
        end
    end
    local r = TSKGameRestrictionTable()
    if r then
        r.PerArmy = r.PerArmy or {}
        r.PerArmy[army] = r.PerArmy[army] or {}
        r.PerArmy[army][id] = blocked or nil
        local set = rawget(_G, 'SetRestrictions')
        if set then pcall(set, r) end
    end
end
local TSKPrefixFac = { ser = 'UEF', sar = 'Aeon', srr = 'Cybran', ssr = 'Seraphim' }
local TSKTechLevel = { RESEARCHLOCKEDTECH1 = 2, TECH2 = 3, TECH3 = 4, EXPERIMENTAL = 5, TECH4 = 5 }

local function TSKResearchId(prefix, techid)
    return 'tsk' .. prefix .. '9' .. tostring(techid) .. '00'
end

TSK_MK = {}
do
    local function NewMKArmy()
        local row = {}
        for i = 1, 14 do row[i] = {Aeon = 0, UEF = 0, Cybran = 0, Seraphim = 0} end
        row[15] = {Aeon = 1, UEF = 1, Cybran = 1, Seraphim = 1}
        return row
    end
    setmetatable(TSK_MK, { __index = function(t, army)
        local row = NewMKArmy()
        rawset(t, army, row)
        return row
    end })
end

local TSK_EngineerShieldHP = {0, 200, 400, 600, 1000}
local TSK_FactoryShieldHP = {[4] = 5000, [5] = 8000}
local TSK_ShieldMesh = {
    UEF = '/effects/Entities/Shield01/Shield01_mesh',
    Aeon = '/effects/Entities/AeonShield01/AeonShield01_mesh',
    Cybran = '/effects/Entities/CybranShield01/CybranShield01_mesh',
    Seraphim = '/effects/Entities/SeraphimShield01/SeraphimShield01_mesh',
}
local TSK_ShieldHitFx = {
    UEF = 'UEFShieldHit01', Aeon = 'AeonShieldHit01',
    Cybran = 'CybranShieldHit01', Seraphim = 'SeraphimShieldHit01',
}

TSKSetMarkLevel = function(self, buffName, tech, techLevel)
    local army = self:GetArmy()
    if not TSK_MK[army] or not TSK_MK[army][tech] then return end
    if not self.MarkLevel then self.MarkLevel = {} end
    local faction = self:GetBlueprint().General.FactionName
    if TSK_MK[army][tech][faction] ~= self.MarkLevel[tech] then
        if not self:IsBeingBuilt() then
            local ok, err = pcall(function() Buff.ApplyBuff(self, buffName) end)
            if ok then self.MarkLevel[tech] = techLevel end
        end
    end
end

TSKApplyEngineerShield = function(unit, army)
    local ok, err = pcall(function()
        if not unit or unit.Dead or unit:IsBeingBuilt() then return end
        army = army or unit:GetArmy()
        if unit:GetArmy() ~= army then return end
        local bp = unit:GetBlueprint()
        local cats = bp.Categories or {}
        if not table.find(cats, 'ENGINEER') or not table.find(cats, 'MOBILE') then return end
        if table.find(cats, 'COMMAND') or table.find(cats, 'SUBCOMMANDER') then return end
        local faction = bp.General.FactionName
        local level = (TSK_MK[army][2] and TSK_MK[army][2][faction]) or 0
        local hp = TSK_EngineerShieldHP[level] or 0
        if hp <= 0 then return end
        if unit.MyShield and not unit.MyShield.Dead and unit.MyShield:GetMaxHealth() == hp then return end
        local size = 3.6
        if table.find(cats, 'TECH1') then size = 2.0
        elseif table.find(cats, 'TECH2') then size = 2.8 end
        local focus = unit:GetFocusUnit()
        local prevShield = unit.MyShield
        unit:CreateShield({
            Mesh = TSK_ShieldMesh[faction] or TSK_ShieldMesh.UEF,
            ImpactMesh = '/effects/Entities/ShieldSection01/ShieldSection01_mesh',
            ImpactEffects = TSK_ShieldHitFx[faction] or 'UEFShieldHit01',
            ShieldSize = size,
            ShieldMaxHealth = hp,
            ShieldRechargeTime = 10,
            ShieldEnergyDrainRechargeTime = 10,
            ShieldVerticalOffset = 0,
            ShieldRegenRate = 2,
            ShieldRegenStartTime = 5,
        })
        if focus and focus ~= prevShield then pcall(function() unit:SetFocusEntity(focus) end) end
        pcall(function() unit:UpdateStat('MnbShieldMax', hp) end)
    end)
    if not ok then LOG('TSK research engineer shield error: ' .. tostring(err)) end
end

TSKApplyFactoryBoost = function(unit, army)
    local ok, err = pcall(function()
        if not unit or unit.Dead or unit:IsBeingBuilt() then return end
        army = army or unit:GetArmy()
        local bp = unit:GetBlueprint()
        local cats = bp.Categories or {}
        if not table.find(cats, 'FACTORY') then return end
        if table.find(cats, 'RESEARCHCENTRE') or table.find(cats, 'EXPERIMENTAL') then return end
        local faction = bp.General.FactionName
        local level = (TSK_MK[army][1] and TSK_MK[army][1][faction]) or 0
        if level > 0 and unit.BaseBuildRate then
            if not unit.TSKFactoryBPOrig then unit.TSKFactoryBPOrig = unit.BaseBuildRate end
            local bpRate = (bp.Economy and bp.Economy.BuildRate) or 0
            if bpRate > unit.TSKFactoryBPOrig then unit.TSKFactoryBPOrig = bpRate end
            unit.BaseBuildRate = unit.TSKFactoryBPOrig * (1 + level / 10)
            unit:SetBuildRate(unit.BaseBuildRate)
            unit:UpdateConsumptionValues()
        end
        local hp = TSK_FactoryShieldHP[level] or 0
        if hp <= 0 then return end
        if unit.MyShield and not unit.MyShield.Dead and unit.MyShield:GetMaxHealth() == hp then return end
        local phys = bp.Physics or {}
        local skirt = math.max(phys.SkirtSizeX or 4, phys.SkirtSizeZ or 4)
        local focus = unit:GetFocusUnit()
        local prevShield = unit.MyShield
        unit:CreateShield({
            Mesh = TSK_ShieldMesh[faction] or TSK_ShieldMesh.UEF,
            ImpactMesh = '/effects/Entities/ShieldSection01/ShieldSection01_mesh',
            ImpactEffects = TSK_ShieldHitFx[faction] or 'UEFShieldHit01',
            ShieldSize = skirt + 1,
            ShieldMaxHealth = hp,
            ShieldRechargeTime = 10,
            ShieldEnergyDrainRechargeTime = 10,
            ShieldVerticalOffset = 0,
            ShieldRegenRate = 6,
            ShieldRegenStartTime = 5,
        })
        if focus and focus ~= prevShield then pcall(function() unit:SetFocusEntity(focus) end) end
        pcall(function() unit:UpdateStat('MnbShieldMax', hp) end)
    end)
    if not ok then LOG('TSK research factory boost error: ' .. tostring(err)) end
end

TSKApplyBoostsToUnit = function(unit, army)
    local ok, err = pcall(function()
        if not unit or unit.Dead or unit:IsBeingBuilt() then return end
        army = army or unit:GetArmy()
        local bp = unit:GetBlueprint()
        local cats = bp.Categories or {}
        local faction = bp.General.FactionName
        if not TSK_MK[army] then return end
        if table.find(cats, 'STRUCTURE') then
            local l = TSK_MK[army][1][faction] or 0
            if l > 0 and not table.find(cats, 'DEFENSE') and not table.find(cats, 'ARTILLERY')
               and not table.find(cats, 'ENGINEERSTATION') then
                TSKSetMarkLevel(unit, 'StructureHealthMod' .. l, 1, l)
            end
            l = TSK_MK[army][3][faction] or 0
            if l > 0 and (table.find(cats, 'STATIONASSISTPOD') or table.find(cats, 'ENGINEERSTATION')) then
                TSKSetMarkLevel(unit, 'EngineerStationMod' .. l, 3, l)
            end
            l = TSK_MK[army][13][faction] or 0
            if l > 0 and (table.find(cats, 'DEFENSE') or table.find(cats, 'ARTILLERY')) then
                TSKSetMarkLevel(unit, 'WeaponBuffTurret' .. l, 13, l)
            end
            l = TSK_MK[army][14][faction] or 0
            if l > 0 and (table.find(cats, 'DEFENSE') or table.find(cats, 'ARTILLERY')) then
                TSKSetMarkLevel(unit, 'HealthBuffTurret' .. l, 14, l)
            end
            TSKApplyFactoryBoost(unit, army)
        elseif table.find(cats, 'MOBILE') and table.find(cats, 'ENGINEER')
               and not table.find(cats, 'SUBCOMMANDER') and not table.find(cats, 'COMMAND') then
            local l = TSK_MK[army][2][faction] or 0
            if l > 0 then
                TSKSetMarkLevel(unit, 'ConstrctionBotMod' .. l, 2, l)
                TSKApplyEngineerShield(unit, army)
            end
        elseif table.find(cats, 'LAND') and table.find(cats, 'MOBILE') then
            local l = TSK_MK[army][4][faction] or 0
            if l > 0 then TSKSetMarkLevel(unit, 'MobileBuffLand' .. l, 4, l) end
            l = TSK_MK[army][5][faction] or 0
            if l > 0 then TSKSetMarkLevel(unit, 'HealthBuffLand' .. l, 5, l) end
            l = TSK_MK[army][6][faction] or 0
            if l > 0 then TSKSetMarkLevel(unit, 'WeaponBuffLand' .. l, 6, l) end
        elseif table.find(cats, 'AIR') and table.find(cats, 'MOBILE') then
            local l = TSK_MK[army][7][faction] or 0
            if l > 0 then TSKSetMarkLevel(unit, 'MobileBuffAir' .. l, 7, l) end
            l = TSK_MK[army][8][faction] or 0
            if l > 0 then TSKSetMarkLevel(unit, 'HealthBuffAir' .. l, 8, l) end
            l = TSK_MK[army][9][faction] or 0
            if l > 0 then TSKSetMarkLevel(unit, 'WeaponBuffAir' .. l, 9, l) end
        elseif table.find(cats, 'SEA') and table.find(cats, 'MOBILE') then
            local l = TSK_MK[army][10][faction] or 0
            if l > 0 then TSKSetMarkLevel(unit, 'MobileBuffNaval' .. l, 10, l) end
            l = TSK_MK[army][11][faction] or 0
            if l > 0 then TSKSetMarkLevel(unit, 'HealthBuffNaval' .. l, 11, l) end
            l = TSK_MK[army][12][faction] or 0
            if l > 0 then TSKSetMarkLevel(unit, 'WeaponBuffNaval' .. l, 12, l) end
        end
    end)
    if not ok then LOG('TSK research buff apply error: ' .. tostring(err)) end
end

TSKResearchBuffSweep = function()
    local ok, err = pcall(function()
        for iArmy in ListArmies() do
            local okB, brain = pcall(GetArmyBrain, iArmy)
            if okB and brain and not brain:IsDefeated() then
                local okU, units = pcall(brain.GetListOfUnits, brain, categories.ALLUNITS, false)
                if okU and units then
                    for _, u in units do
                        if u and not u.Dead then TSKApplyBoostsToUnit(u, iArmy) end
                    end
                end
            end
        end
    end)
    if not ok then LOG('TSK research buff sweep error: ' .. tostring(err)) end
end

TSKCountingResearchsToUnlockTECH = function(unitOrFaction, army, tech)
    -- Called both by the (now unused) research item and by the panel when a
    -- MK project is paid for, so it accepts a faction name as well as a unit.
    local faction
    if type(unitOrFaction) == 'string' then
        faction = unitOrFaction
    elseif unitOrFaction and unitOrFaction.GetBlueprint then
        local okBP, bp = pcall(unitOrFaction.GetBlueprint, unitOrFaction)
        if okBP and bp and bp.General then faction = bp.General.FactionName end
    end
    if not faction then return end
    local level = tonumber(string.sub(tech, 3, 3)) or 1
    local line = tonumber(string.sub(tech, 4, 5)) or 1
    TSK_MK[army][line][faction] = (TSK_MK[army][line][faction] or 0) + 1
    local prefix = TSKFacPrefix[string.upper(faction)]
    local currTech = TSK_MK[army][15][faction] or 1
    if prefix and level < 5 and currTech > level then
        local id = TSKResearchId(prefix, (level + 1) * 100 + line)
        if __blueprints[id] then TSKSetRestrictionById(army, id, false) end
    end
    TSKResearchBuffSweep()
end

TSKUnlockMKResearchForTech = function(army, techLevel, factionName)
    local prefix = TSKFacPrefix[string.upper(factionName)]
    if not prefix then return end
    -- tier 2..5 opens boost level 1..4 for every line
    local level = techLevel - 1
    if level < 1 then level = 1 end
    if level > 4 then level = 4 end
    for line = 1, 14 do
        local doneLevel = TSK_MK[army][line][factionName] or 0
        if level <= 1 or doneLevel >= level - 1 then
            local id = TSKResearchId(prefix, level * 100 + line)
            if __blueprints[id] then TSKSetRestrictionById(army, id, false) end
        end
    end
    TSK_MK[army][15][factionName] = techLevel
end

--------------------------------------------------------------------------------
-- registries / snapshot / queue / dispatcher
--------------------------------------------------------------------------------
TSKResearchArmyIndex = function(self)
    local iArmy = self.TSKArmyIndex
    if not iArmy then
        local okB, brain = pcall(self.GetAIBrain, self)
        if okB and brain then iArmy = brain:GetArmyIndex() end
    end
    return iArmy or self:GetArmy()
end

local function TSKPushSnapshot()
    local fn = rawget(_G, 'TSKResearchSyncSnapshot')
    if fn then
        local ok, err = pcall(fn)
        if not ok then LOG('TSK research snapshot error: ' .. tostring(err)) end
    end
end

--------------------------------------------------------------------------------
-- Resource-driven research (no laboratory building any more).
-- The hbar sliders send 0..100 percent of the CURRENT stock of mass/energy.
-- Once a second the sim takes that share and adds it to the active project's
-- progress; paying the blueprint's full price completes the research.
--------------------------------------------------------------------------------
local TSKFactionIndexPrefix = {[1] = 'ser', [2] = 'sar', [3] = 'srr', [4] = 'ssr'}
local TSKDefaultRates = {m = 15, e = 15}

local function TSKArmyPrefix(army)
    local okB, brain = pcall(GetArmyBrain, army)
    if okB and brain then
        local okF, idx = pcall(brain.GetFactionIndex, brain)
        if okF and idx and TSKFactionIndexPrefix[idx] then return TSKFactionIndexPrefix[idx] end
    end
    return nil
end

local function TSKGetRates(army)
    local t = rawget(_G, 'TSKResearchRates') or {}
    _G.TSKResearchRates = t
    if not t[army] then
        t[army] = {m = TSKDefaultRates.m, e = TSKDefaultRates.e}
    end
    return t[army]
end

-- Actual amount taken from the player's storage on the last research tick.
-- The UI shows it as a minus next to the vanilla economy numbers.
local function TSKSetDrain(army, m, e)
    local t = rawget(_G, 'TSKResearchDrain') or {}
    _G.TSKResearchDrain = t
    t[army] = {m = tonumber(m) or 0, e = tonumber(e) or 0}
end

TSKResearchSetRates = function(army, massPct, energyPct)
    if not army then return end
    local m = tonumber(massPct) or 0
    local e = tonumber(energyPct) or 0
    if m < 0 then m = 0 elseif m > 100 then m = 100 end
    if e < 0 then e = 0 elseif e > 100 then e = 100 end
    local r = TSKGetRates(army)
    r.m, r.e = m, e
    TSKPushSnapshot()
end

local function TSKGetProgress(army, id)
    local t = rawget(_G, 'TSKResearchProgress') or {}
    _G.TSKResearchProgress = t
    t[army] = t[army] or {}
    if not t[army][id] then t[army][id] = {m = 0, e = 0} end
    return t[army][id]
end

local function TSKCostOf(id)
    local bp = __blueprints[id]
    local e = (bp and bp.Economy) or {}
    return math.max(0, tonumber(e.BuildCostMass) or 0),
           math.max(0, tonumber(e.BuildCostEnergy) or 0)
end

local function TSKRestrictedCategories()
    local Restrictions = ScenarioInfo.Options.RestrictedCategories
    if not Restrictions or table.getn(Restrictions) == 0 then
        return categories.NOTHINGIMPORTANT
    elseif VersionIsFAF then
        local c = categories.NOTHINGIMPORTANT
        for id, bool in Game.GetRestrictions().Global do
            c = c + categories[id]
            if __blueprints[id .. 'rnd'] then c = c + categories[id .. 'rnd'] end
        end
        return c
    else
        local data = import('/lua/ui/lobby/restrictedunitsdata.lua').restrictedUnits
        local c = categories.NOTHINGIMPORTANT
        for i, group in Restrictions do
            for j, cat in data[group].categories do c = c + categories[cat] end
        end
        return c
    end
end

local function TSKRestrictionsAllow(id)
    local Restrictions = ScenarioInfo.Options.RestrictedCategories
    if not Restrictions or table.getn(Restrictions) == 0 then return true end
    if VersionIsFAF then return not Game.IsRestricted(id) end
    local data = import('/lua/ui/lobby/restrictedunitsdata.lua').restrictedUnits
    for i, group in Restrictions do
        for j, cat in data[group].categories do
            if id == cat or (__blueprints[id] and table.find(__blueprints[id].Categories, cat)) then
                return false
            end
        end
    end
    return true
end

--------------------------------------------------------------------------------
-- Shared completion routine: used by the old ResearchItem (other mods may
-- still spawn one) and by the panel's resource payment.
--------------------------------------------------------------------------------
TSKResearchComplete = function(army, id)
    local bp = __blueprints[id]
    if not bp then return end
    local rid = bp.ResearchId or ''
    local faction = (bp.General and bp.General.FactionName) or 'UEF'
    local factionCat = categories[string.upper(faction)]
    if rid == string.lower(rid) then
        if TSKRestrictionsAllow(rid) then
            -- Per-ID unlock: ScenarioUtilities blocks every RESEARCHLOCKED
            -- blueprint by its own ID category at game start.
            if categories[rid] then TSKSetRestrictionById(army, rid, false) end
        else
            LOG('WARNING: research item for ' .. tostring(categories[rid]) .. ' completed, but lobby restrictions forbid it.')
        end
    else
        -- Legacy research ids: keep the old broad unlock, but route it through
        -- the same per-ID restriction helper so the UI sees it too.
        TSKSetRestrictionById(army, rid, false)
        local prefix = TSKFacPrefix[string.upper(faction)]
        local tier = TSKTechLevel[rid]
        if prefix and tier then
            TSKUnlockMKResearchForTech(army, tier, faction)
        elseif string.find(rid, 'MK') then
            TSKCountingResearchsToUnlockTECH(faction, army, rid)
        end
        -- Tier-unlock researches disabled: no global T1/T2/T3/EXP gate.
    end
    local done = rawget(_G, 'TSKResearchDone') or {}
    _G.TSKResearchDone = done
    done[army] = done[army] or {}
    done[army][id] = true
    TSKSetRestrictionById(army, id, true)
    if rawget(_G, 'TSKQueuePurge') then pcall(_G.TSKQueuePurge, army, id) end
    local prog = rawget(_G, 'TSKResearchProgress')
    if prog and prog[army] then prog[army][id] = nil end
    -- If this was a commander enhancement unlock, unrestrict it for existing cmd units.
    local map = rawget(_G,'TSKEnhancementResearchMap')
    if map then
        local sid = string.lower(id)
        local prefix = nil
        for p,_ in pairs(map) do if string.sub(sid,4,6)==p then prefix=p break end end
        if prefix then
            local tech = tonumber(string.sub(sid,8,10)) or 0
            if tech >= 800 and tech < 900 then
                local defs = (rawget(_G,'TSKEnhancementDefs') or {})[prefix] or {}
                local n = tech - 800
                local key = nil
                for _,d in defs do if d.n == n then key=d.key break end end
                if key then
                    local units = GetArmyBrain(army):GetListOfUnits(categories.COMMAND + categories.SUBCOMMANDER, false)
                    for _,u in units or {} do
                        if not u.Dead and ScenarioFramework and ScenarioFramework.RestrictEnhancements then
                            -- no direct unrestrict API common; rely on sim gate + recreate? keep minimal
                        end
                    end
                end
            end
        end
    end
    TSKResearchBuffSweep()
    TSKPushSnapshot()
    LOG('TSK research panel: completed ' .. id .. ' for army ' .. tostring(army))
end

TSKResearchLiveAdd = function(iArmy, sId, unit)
    local t = rawget(_G, 'TSKResearchLive') or {}
    _G.TSKResearchLive = t
    t[iArmy] = t[iArmy] or {}
    t[iArmy][sId] = t[iArmy][sId] or {}
    t[iArmy][sId][unit] = true
    if rawget(_G, 'TSKQueuePurge') then pcall(_G.TSKQueuePurge, iArmy, sId) end
    local tStuck = rawget(_G, 'TSKResearchStuck')
    if tStuck and tStuck[iArmy] then tStuck[iArmy][sId] = nil end
    TSKPushSnapshot()
end

TSKResearchLiveRemove = function(iArmy, sId, unit)
    local t = rawget(_G, 'TSKResearchLive')
    if t and t[iArmy] and t[iArmy][sId] then
        local sub = t[iArmy][sId]
        sub[unit] = nil
        local any = false
        for _ in sub do any = true end
        if not any then t[iArmy][sId] = nil end
    end
    TSKPushSnapshot()
end

TSKResearchLockHeld = function(iArmy, sId, unit)
    local done = rawget(_G, 'TSKResearchDone')
    if done and done[iArmy] and done[iArmy][sId] then return true end
    local live = rawget(_G, 'TSKResearchLive')
    if live and live[iArmy] and live[iArmy][sId] then
        for other in live[iArmy][sId] do
            if other ~= unit then return true end
        end
    end
    return false
end

TSKResearchFactionOf = function(sId)
    local s = string.lower(sId or '')
    local p = string.sub(s, 4, 6)
    if string.sub(s, 1, 3) == 'tsk' and string.sub(s, 7, 7) == '9' and TSKPrefixFac[p] then
        return p
    end
    local bp = __blueprints[s]
    if bp then
        -- Prefer the real unit's faction when this is a research wrapper.
        local ref = bp.ResearchId and __blueprints[string.lower(bp.ResearchId)] or bp
        local fac = (ref.General and ref.General.FactionName)
            or (bp.General and bp.General.FactionName)
        if fac then
            return TSKFacPrefix[string.upper(fac)] or nil
        end
    end
    -- Fallback for FA/DLC ids: u/x/d + faction letter (e=UEF, a=Aeon,
    -- r=Cybran, s=Seraphim). This keeps xel0305/Percival visible even when a
    -- stripped blueprint loses General.FactionName.
    local p1 = string.sub(s, 1, 1)
    local p2 = string.sub(s, 2, 2)
    if (p1 == 'u' or p1 == 'x' or p1 == 'd') and TSKIdPrefix[p2] then
        return TSKIdPrefix[p2]
    end
    return nil
end

TSKResearchIsUpgrade = function(sId)
    local s = string.lower(sId or '')
    local isTskUpgrade = string.sub(s, 1, 3) == 'tsk' and string.sub(s, 7, 7) == '9'
        and TSKPrefixFac[string.sub(s, 4, 6)] ~= nil
    if not isTskUpgrade then return false end
    local tech = tonumber(string.sub(s, 8, 10)) or 0
    if tech >= 800 then return false end -- commander enhancement unlocks
    return true
end

TSKResearchLabPrefix = function(lab)
    local ok, bp = pcall(lab.GetBlueprint, lab)
    if not (ok and bp and bp.Categories) then return nil end
    for _, c in bp.Categories do
        local p = TSKFacPrefix[c]
        if p then return p end
    end
    return nil
end

local bSnapLogged = false
TSKResearchSyncSnapshot = function()
    local out = {}
    local done = rawget(_G, 'TSKResearchDone')
    if done then
        for army, items in pairs(done) do
            local e = out[army] or {done = {}, live = {}}
            out[army] = e
            for id in pairs(items) do e.done[id] = true end
        end
    end
    local live = rawget(_G, 'TSKResearchLive')
    if live then
        for army, items in pairs(live) do
            local e = out[army] or {done = {}, live = {}}
            out[army] = e
            for id, units in pairs(items) do
                for u in pairs(units) do
                    if not u.Dead then
                        local maxH = 1
                        local okB, bp = pcall(u.GetBlueprint, u)
                        if okB and bp and bp.Defense and bp.Defense.MaxHealth then maxH = bp.Defense.MaxHealth end
                        local frac = u:GetHealth() / maxH
                        if frac < 0 then frac = 0 elseif frac > 1 then frac = 1 end
                        e.live[id] = frac
                    end
                end
            end
        end
    end
    local Q = rawget(_G, 'TSKResearchQueue')
    if Q then
        for army, list in pairs(Q) do
            local e = out[army] or {done = {}, live = {}}
            out[army] = e
            local qc = {}
            for i = 1, table.getn(list) do table.insert(qc, list[i]) end
            e.queue = qc
        end
    end
    -- No laboratory building: progress is paid from the hbar resource budget.
    local prog = rawget(_G, 'TSKResearchProgress')
    if prog then
        for army, items in pairs(prog) do
            local e = out[army] or {done = {}, live = {}}
            out[army] = e
            local pp = {}
            for id, v in pairs(items) do pp[id] = {m = v.m or 0, e = v.e or 0} end
            e.progress = pp
        end
    end
    local rates = rawget(_G, 'TSKResearchRates')
    if rates then
        for army, r in pairs(rates) do
            local e = out[army] or {done = {}, live = {}}
            out[army] = e
            e.rates = {m = r.m, e = r.e}
        end
    end
    local active = rawget(_G, 'TSKResearchActive')
    if active then
        for army, id in pairs(active) do
            local e = out[army] or {done = {}, live = {}}
            out[army] = e
            e.active = id
        end
    end
    local drain = rawget(_G, 'TSKResearchDrain')
    if drain then
        for army, d in pairs(drain) do
            local e = out[army] or {done = {}, live = {}}
            out[army] = e
            e.drain = {m = d.m or 0, e = d.e or 0}
        end
    end
    local okF = pcall(function()
        for army in ListArmies() do
            local okB, brain = pcall(GetArmyBrain, army)
            if okB and brain and not brain:IsDefeated() then
                local e = out[army] or {done = {}, live = {}}
                out[army] = e
                local okI, fi = pcall(brain.GetFactionIndex, brain)
                if okI and fi then e.faction = ({'uef', 'aeon', 'cybran', 'seraphim'})[fi] end
            end
        end
    end)
    if not okF then LOG('TSK research snapshot: faction scan error') end
    local seq = (rawget(_G, 'TSKResearchSyncSeq') or 0) + 1
    _G.TSKResearchSyncSeq = seq
    out.t = seq
    Sync.TSKResearch = out
    if not bSnapLogged then
        bSnapLogged = true
        LOG('TSK research panel: first snapshot seq=' .. tostring(seq))
    end
end

local function TSKCatHas(cats, name)
    if not cats then return false end
    return table.find(cats, name) ~= nil
end

local function TSKCatalogClass(bp, id)
    local cats = bp and bp.Categories or {}
    local sid = string.lower(id or bp and bp.BlueprintId or '')
    if sid == 'uel0401' or (TSKCatHas(cats, 'MOBILE') and TSKCatHas(cats, 'FACTORY') and TSKCatHas(cats, 'LAND')) then
        return 'land'
    end
    -- Мобильные (MOBILE) не бывают постройками: спутник-разведчик Vaxis
    -- (TSKUAT305: MOBILE AIR SORTINTEL) должен попадать во вкладку «Воздух»,
    -- а не в «Постройки» из-за SORTINTEL.
    if TSKCatHas(cats, 'MOBILE') then
        if TSKCatHas(cats, 'NAVAL') then return 'fleet' end
        if TSKCatHas(cats, 'AIR') then return 'air' end
        return 'land'
    end
    -- STRUCTURE first (12.12): ENGINEERSTATION buildings (Mass Pump 3E,
    -- Bessemer Reactor, ...) carry ENGINEER but are buildings, not command
    -- units -- the extractor/generator/fabricator improvements must not
    -- land in the command tab.
    if TSKCatHas(cats, 'STRUCTURE') or TSKCatHas(cats, 'SORTSTRUCTURE')
       or TSKCatHas(cats, 'SORTECONOMY') or TSKCatHas(cats, 'SORTDEFENSE')
       or TSKCatHas(cats, 'SORTCONSTRUCTION') or TSKCatHas(cats, 'SORTINTEL') then
        return 'buildings'
    end
    -- 15.12 (user): морские инженеры — во вкладку «Морские», а не в
    -- «Командные»: проверка NAVAL идёт ДО проверки ENGINEER/COMMAND.
    if TSKCatHas(cats, 'NAVAL') then return 'fleet' end
    if TSKCatHas(cats, 'AIR') then return 'air' end
    -- Командные = только ACU/SACU и инженеры. Транспорты и амфибии — обычные
    -- наземные/воздушные юниты, а неCommand tab (Percival xel0305 — T3 land).
    -- 20.12 (user): сапёры/полевые инженеры (FIELDENGINEER) — наземные юниты,
    -- вкладка «Специальное» удалена, они теперь в «Земле», а не в «Командных».
    if TSKCatHas(cats, 'FIELDENGINEER') then return 'land' end
    if TSKCatHas(cats, 'COMMAND') or TSKCatHas(cats, 'COMMANDER')
       or TSKCatHas(cats, 'ENGINEER') then
        return 'command'
    end
    -- FA/DLC fallback by id letter 3: b=buildings, l=land, a=air, s=sea.
    local kind = string.sub(sid, 3, 3)
    if kind == 'b' then return 'buildings' end
    if kind == 'a' then return 'air' end
    if kind == 's' then return 'fleet' end
    return 'land'
end

-- Юниты, которые идут только в отдельный раздел «Специальное»:
-- сапёры/полевые инженеры и морские инженерные корабли.
local TSKSpecialUnits = {
    tskast107 = true, tskast211 = true, tskast324 = true,
    tskult102 = true, tskult303 = true,
    tskkst106 = true, tskkst208 = true, tskkst327 = true,
    tskslt103 = true, tskslt204 = true, tskslt310 = true,
    tskunt102 = true, tskunt203 = true, tskunt304 = true,
    tskknt111 = true, tskknt208 = true, tskknt307 = true,
    tsksst204 = true, -- WSB0104 — морской инженер Seraphim
    ual0112 = true, uab1108 = true, uab1208 = true,
    ueb1108 = true, ueb1208 = true, urb1108 = true, urb1208 = true,
    xsb1108 = true, usbx202 = true,
}

local function TSKCatalogSpecial(bp, id)
    local sid = string.lower(id or bp and bp.BlueprintId or '')
    if TSKSpecialUnits[sid] then return true end
    local cats = bp and bp.Categories or {}
    if TSKCatHas(cats, 'FIELDENGINEER') then return true end
    if TSKCatHas(cats, 'ENGINEER') and TSKCatHas(cats, 'NAVAL') then return true end
    -- 12.12 (user): mines and walls of every race live in the special tab.
    if TSKCatHas(cats, 'MINE') then return true end
    if TSKCatHas(cats, 'WALL') then return true end
    return false
end

local function TSKCatalogTier(bp, idFallback)
    local cats = bp and bp.Categories or {}
    local id = string.lower(bp and bp.BlueprintId or idFallback or '')
    if id == 'uel0401' then return 4 end -- Fatboy: show in land experimentals
    -- TECH4 и experimental-апгрейды BrewLAN (FAB/FEB/FRB/TSKSST306, TSKULT405)
    -- попадают в пятую подвкладку T4.
    -- 12.12 (user): T3 extractor/generator/fabricator improvements
    -- (ENGINEERSTATION structures) are tier-4 (T4) researches.
    if TSKCatHas(cats, 'TECH3') and TSKCatHas(cats, 'ENGINEERSTATION')
       and (TSKCatHas(cats, 'MASSEXTRACTION') or TSKCatHas(cats, 'ENERGYPRODUCTION')
            or TSKCatHas(cats, 'MASSFABRICATION') or TSKCatHas(cats, 'MASSRECLAIMER')) then
        return 5
    end
    if TSKCatHas(cats, 'TECH4') then return 5 end
    if TSKCatHas(cats, 'EXPERIMENTAL') then return 4 end
    if TSKCatHas(cats, 'TECH3') then return 3 end
    if TSKCatHas(cats, 'TECH2') then return 2 end
    if TSKCatHas(cats, 'TECH1') then return 1 end
    -- FA/DLC fallback: vanilla ids carry the tier in position 5 (xel0305 -> 3).
    local tier = tonumber(string.sub(id, 5, 5))
    if tier and tier >= 1 and tier <= 3 then return tier end
    return 1
end

local function TSKCatalogStats(bp)
    local out = {hp = 0, dmg = 0, speed = 0, buildTime = 0, abilities = {}}
    if not bp then return out end
    local def = bp.Defense or {}
    out.hp = math.floor(tonumber(def.MaxHealth or def.Health) or 0)
    local phys = bp.Physics or {}
    out.speed = math.floor(tonumber(phys.MaxSpeed) or 0)
    local eco = bp.Economy or {}
    out.buildTime = math.floor(tonumber(eco.BuildTime) or 0)
    if bp.Weapon then
        for _, w in bp.Weapon do
            local d = math.floor(tonumber(w.Damage) or 0)
            if d > out.dmg then out.dmg = d end
        end
    end
    if bp.Display and bp.Display.Abilities then
        for i, a in bp.Display.Abilities do out.abilities[i] = tostring(a) end
    end
    return out
end

TSKResearchPublishCatalog = function()
    local list = {}
    for id, bp in pairs(__blueprints) do
        if bp.ResearchId and string.sub(string.lower(id), -3) == 'rnd' then
            local sid = string.lower(id)
            local rid = string.lower(bp.ResearchId or '')
            local ref = __blueprints[rid] or false
            local cats = (ref and ref.Categories) or bp.Categories or {}
            local quarantined = table.find(cats, 'TSKBROKENQUARANTINE') ~= nil
            local isUpgrade = TSKResearchIsUpgrade(sid)
            local prefix = TSKResearchFactionOf(id)
            local facName = (ref and ref.General and ref.General.FactionName)
                or (bp.General and bp.General.FactionName)
            if not prefix and facName then
                prefix = TSKFacPrefix[string.upper(facName)] or prefix
            end
            if not quarantined and not isUpgrade and prefix and prefix ~= '' then
                local econ = bp.Economy or {}
                local st = TSKCatalogStats(ref)
                table.insert(list, {
                    id = sid,
                    faction = prefix,
                    name = (ref and ref.General and ref.General.UnitName) or (bp.General and bp.General.UnitName) or id,
                    icon = sid,
                    costM = econ.BuildCostMass or 0,
                    costE = econ.BuildCostEnergy or 0,
                    time = econ.BuildTime or 0,
                    tier = TSKCatalogTier(ref, rid),
                    cat = TSKCatalogClass(ref, rid),
                    special = TSKCatalogSpecial(ref, rid),
                    hp = st.hp,
                    dmg = st.dmg,
                    speed = st.speed,
                    buildTime = st.buildTime,
                    abilities = st.abilities,
                })
            elseif not quarantined and not isUpgrade and not (prefix and prefix ~= '') then
                LOG('TSK research catalog: skipped no-faction research ' .. tostring(sid) .. ' ref=' .. tostring(rid))
            end
        end
    end
    table.sort(list, function(a, b)
        if a.faction ~= b.faction then return a.faction < b.faction end
        if a.tier ~= b.tier then return a.tier < b.tier end
        return a.name < b.name
    end)
    local seq = (rawget(_G, 'TSKResearchCatalogSeq') or 0) + 1
    _G.TSKResearchCatalogSeq = seq
    -- Debug: confirm FA/DLC presence in published catalog.
    local nFA, hasPercival, serLand3, percivalInfo = 0, false, 0, 'none'
    for _, item in list do
        local rid = string.lower(string.sub(item.id or '', 1, -4))
        local p1 = string.sub(rid,1,1)
        if p1 == 'x' or p1 == 'd' then nFA = nFA + 1 end
        if item.faction == 'ser' and item.cat == 'land' and tonumber(item.tier) == 3 then
            serLand3 = serLand3 + 1
        end
        if rid == 'xel0305' then
            hasPercival = true
            percivalInfo = tostring(item.faction) .. '/' .. tostring(item.cat) .. '/T' .. tostring(item.tier)
            local catList = ''
            local pbp = __blueprints[rid]
            for _, c in ((pbp and pbp.Categories) or {}) do
                if catList ~= '' then catList = catList .. ',' end
                catList = catList .. tostring(c)
            end
            LOG('TSK research catalog: percival categories=' .. catList)
        end
    end
    LOG('TSK research catalog: FA/DLC=' .. tostring(nFA) .. ' UEF-land-T3=' .. tostring(serLand3)
        .. ' percival=' .. tostring(hasPercival) .. ' [' .. percivalInfo .. ']')
    local upgrades = {}
    for id, bp in pairs(__blueprints) do
        if TSKResearchIsUpgrade(id) then
            local e = bp.Economy or {}
            upgrades[id] = {
                m = tonumber(e.BuildCostMass) or 0,
                e = tonumber(e.BuildCostEnergy) or 0,
                name = (bp.General and bp.General.UnitName) or id,
            }
        end
    end
    -- Commander enhancement unlock researches (tsk<prefix>9 8xx 00)
    for id, bp in pairs(__blueprints) do
        local sid = string.lower(id)
        if string.sub(sid, 1, 3) == 'tsk' and string.sub(sid, 7, 7) == '9' and string.sub(sid, -2) == '00' then
            local tech = tonumber(string.sub(sid, 8, 10)) or 0
            if tech >= 800 and tech < 900 then
                local prefix = TSKResearchFactionOf(id)
                local econ = bp.Economy or {}
                local n = tech - 800
                local tier = 1
                if n >= 21 then tier = 2 end
                if n >= 31 then tier = 3 end
                local icon = sid
                -- 12.12 (user): commander/SACU enhancement researches use the
                -- vanilla in-game enhancement icons
                -- (/game/<fac>-enhancements/<Icon>_btn_up.dds) instead of
                -- building icons. The icon name comes from the vanilla ACU
                -- Enhancements[key].Icon of the same faction.
                local iconPath = '/icons/units/uel0301_icon.dds'
                do
                    local defs = rawget(_G, 'TSKEnhancementDefs') or {}
                    local defKey = nil
                    for _, e in (defs[prefix] or {}) do
                        if e.n == n then defKey = e.key break end
                    end
                    local acuId = ({ser = 'uel0301', sar = 'uab0301', srr = 'url0301', ssr = 'xsl0301'})[prefix]
                    local facDir = ({ser = 'uef', sar = 'aeon', srr = 'cybran', ssr = 'seraphim'})[prefix]
                    local acuBp = acuId and __blueprints[acuId] or nil
                    if defKey and facDir and acuBp and acuBp.Enhancements
                       and acuBp.Enhancements[defKey] and acuBp.Enhancements[defKey].Icon then
                        iconPath = '/game/' .. facDir .. '-enhancements/'
                            .. tostring(acuBp.Enhancements[defKey].Icon) .. '_btn_up.dds'
                    end
                end
                table.insert(list, {
                    id = sid,
                    faction = prefix or '',
                    name = (bp.General and bp.General.UnitName) or id,
                    icon = icon,
                    iconPath = iconPath,
                    costM = econ.BuildCostMass or 0,
                    costE = econ.BuildCostEnergy or 0,
                    time = econ.BuildTime or 0,
                    tier = tier,
                    cat = 'command',
                    hp = 0, dmg = 0, speed = 0, buildTime = 0,
                    abilities = {'Апгрейд командира'},
                    desc = (bp.Interface and bp.Interface.HelpText) or (bp.Description) or '',
                })
            end
        end
    end
    table.sort(list, function(a, b)
        if a.faction ~= b.faction then return a.faction < b.faction end
        if a.cat ~= b.cat then return tostring(a.cat) < tostring(b.cat) end
        if a.tier ~= b.tier then return a.tier < b.tier end
        return tostring(a.name) < tostring(b.name)
    end)

    Sync.TSKResearchCatalog = {list = list, upgrades = upgrades, t = seq}
    LOG('TSK research panel: catalog published (' .. table.getn(list) .. ' unit researches)')
end

local function TSKResearchDeps(sId)
    local t = {}
    if not TSKResearchIsUpgrade(sId) then return t end
    local prefix = string.sub(sId, 1, 7)  -- 'tskser9'
    local suffix = string.sub(sId, 8)
    if string.len(suffix) == 3 and string.sub(suffix, 2, 3) == '00' then
        local n = tonumber(string.sub(suffix, 1, 1))
        if n and n > 1 then table.insert(t, prefix .. tostring(n - 1) .. '00') end
    else
        local L = tonumber(string.sub(suffix, 1, 1))
        local line = tonumber(string.sub(suffix, 2, 3))
        if not L or not line then return t end
        local tier = L
        if tier > 4 then tier = 4 end
        if L > 1 then
            if line < 10 then
                table.insert(t, prefix .. tostring(L - 1) .. '0' .. tostring(line) .. '00')
            else
                table.insert(t, prefix .. tostring(L - 1) .. tostring(line) .. '00')
            end
        end
        table.insert(t, prefix .. tostring(tier) .. '00')
    end
    return t
end

local function TSKNormId(sId)
    local s = string.lower(tostring(sId or ''))
    if __blueprints[s] then return s end
    if __blueprints[sId] then return string.lower(tostring(sId)) end
    return s
end

local function TSKResearchDepsDone(army, sId)
    local done = rawget(_G, 'TSKResearchDone')
    for _, d in pairs(TSKResearchDeps(sId)) do
        d = TSKNormId(d)
        if not (done and done[army] and done[army][d]) then return false end
    end
    return true
end

local function TSKQueueIsDoneOrLive(army, sId)
    sId = TSKNormId(sId)
    local done = rawget(_G, 'TSKResearchDone')
    if done and done[army] and done[army][sId] then return true end
    local live = rawget(_G, 'TSKResearchLive')
    if live and live[army] and live[army][sId] then
        for u in pairs(live[army][sId]) do
            if not u.Dead then return true end
        end
    end
    return false
end

TSKQueuePurge = function(army, sId)
    sId = TSKNormId(sId)
    local Q = rawget(_G, 'TSKResearchQueue')
    if not (Q and Q[army]) then return end
    local keep = {}
    for _, id in Q[army] do
        if TSKNormId(id) ~= sId then table.insert(keep, id) end
    end
    Q[army] = keep
end

local function TSKEnqueue(army, sId)
    sId = TSKNormId(sId)
    if sId == '' or not __blueprints[sId] then return end
    -- ONLY the player's own faction may be researched: no captured/gifted
    -- faction tabs and no cross-faction projects.
    local own = TSKArmyPrefix(army)
    local want = TSKResearchFactionOf(sId)
    if own and want and want ~= own then return end
    for _, d in pairs(TSKResearchDeps(sId)) do TSKEnqueue(army, d) end
    if TSKQueueIsDoneOrLive(army, sId) then return end
    local Q = rawget(_G, 'TSKResearchQueue') or {}
    _G.TSKResearchQueue = Q
    Q[army] = Q[army] or {}
    for _, id in Q[army] do if id == sId then return end end
    table.insert(Q[army], sId)
    local marks = rawget(_G, 'TSKResearchUserCancelled')
    if marks and marks[army] then marks[army][sId] = nil end
    LOG('TSK research panel: queued ' .. tostring(sId) .. ' army ' .. tostring(army) .. ' qlen=' .. tostring(table.getn(Q[army])))
    TSKPushSnapshot()
end
_G.TSKResearchEnqueue = TSKEnqueue
TSKResearchEnqueue = TSKEnqueue

local function TSKResearchDependsOn(candidate, base, seen)
    if candidate == base then return true end
    seen = seen or {}
    if seen[candidate] then return false end
    seen[candidate] = true
    for _, d in pairs(TSKResearchDeps(candidate)) do
        if TSKResearchDependsOn(d, base, seen) then return true end
    end
    return false
end

local function TSKCancel(army, sId)
    sId = TSKNormId(sId)
    local kill, gone = {}, {}
    local live = rawget(_G, 'TSKResearchLive')
    if live and live[army] then
        for id, units in pairs(live[army]) do
            if TSKResearchDependsOn(id, sId) then
                table.insert(gone, id)
                for u in pairs(units) do
                    if not u.Dead then table.insert(kill, u) end
                end
            end
        end
    end
    local Q = rawget(_G, 'TSKResearchQueue')
    if Q and Q[army] then
        local keep = {}
        for _, id in Q[army] do
            if TSKResearchDependsOn(id, sId) then table.insert(gone, id)
            else table.insert(keep, id) end
        end
        Q[army] = keep
    end
    local marks = rawget(_G, 'TSKResearchUserCancelled') or {}
    _G.TSKResearchUserCancelled = marks
    marks[army] = marks[army] or {}
    for _, id in gone do marks[army][id] = true end
    for _, u in kill do pcall(function() u:Kill() end) end
    TSKPushSnapshot()
end
_G.TSKResearchCancel = TSKCancel
TSKResearchCancel = TSKCancel

local function TSKCancelAll(army, prefix)
    local Q = rawget(_G, 'TSKResearchQueue')
    if not (Q and Q[army]) then return end
    local copy = {}
    for _, id in Q[army] do
        if not prefix or prefix == '' or TSKResearchFactionOf(id) == prefix then
            table.insert(copy, id)
        end
    end
    for _, id in copy do TSKCancel(army, id) end
end
_G.TSKResearchCancelAll = TSKCancelAll
TSKResearchCancelAll = TSKCancelAll

local bTickLogged = false
TSKResearchTick = function()
    if not bTickLogged then
        bTickLogged = true
        LOG('TSK research panel: resource tick alive')
    end
    local Q = rawget(_G, 'TSKResearchQueue')
    if not Q then return end
    local changed = false
    for army, list in pairs(Q) do
        local okB, brain = pcall(GetArmyBrain, army)
        if okB and brain and not brain:IsDefeated() then
            local rates = TSKGetRates(army)
            TSKSetDrain(army, 0, 0)
            local picked = nil
            for i, id in list do
                list[i] = TSKNormId(id)
                id = list[i]
                if not TSKQueueIsDoneOrLive(army, id) and TSKResearchDepsDone(army, id) then
                    picked = id
                    break
                end
            end
            local act = rawget(_G, 'TSKResearchActive') or {}
            _G.TSKResearchActive = act
            if picked then
                if act[army] ~= picked then changed = true end
                act[army] = picked
                local costM, costE = TSKCostOf(picked)
                if costM <= 0 and costE <= 0 then costM = 1 end
                local prog = TSKGetProgress(army, picked)
                local needM, needE = costM - prog.m, costE - prog.e
                if needM < 0 then needM = 0 end
                if needE < 0 then needE = 0 end
                local gotM, gotE = 0, 0
                if rates.m > 0 and needM > 0 then
                    local okS, stored = pcall(brain.GetEconomyStored, brain, 'MASS')
                    if not okS or not stored then okS, stored = pcall(brain.GetEconomyStored, brain, 'Mass') end
                    stored = tonumber(stored) or 0
                    if stored > 0 then
                        local take = math.floor(stored * rates.m / 100)
                        if take < 1 then take = 1 end
                        if take > needM then take = needM end
                        if take > stored then take = math.floor(stored) end
                        local okT = take > 0 and pcall(brain.TakeResource, brain, 'MASS', take)
                        if not okT then okT = take > 0 and pcall(brain.TakeResource, brain, 'Mass', take) end
                        if okT then gotM = take end
                    end
                end
                if rates.e > 0 and needE > 0 then
                    local okS, stored = pcall(brain.GetEconomyStored, brain, 'ENERGY')
                    if not okS or not stored then okS, stored = pcall(brain.GetEconomyStored, brain, 'Energy') end
                    stored = tonumber(stored) or 0
                    if stored > 0 then
                        local take = math.floor(stored * rates.e / 100)
                        if take < 1 then take = 1 end
                        if take > needE then take = needE end
                        if take > stored then take = math.floor(stored) end
                        local okT = take > 0 and pcall(brain.TakeResource, brain, 'ENERGY', take)
                        if not okT then okT = take > 0 and pcall(brain.TakeResource, brain, 'Energy', take) end
                        if okT then gotE = take end
                    end
                end
                if gotM > 0 or gotE > 0 then
                    prog.m, prog.e = prog.m + gotM, prog.e + gotE
                    TSKSetDrain(army, gotM, gotE)
                    changed = true
                end
                if prog.m >= costM and prog.e >= costE then
                    -- Clear BEFORE completion: TSKResearchComplete pushes the
                    -- snapshot immediately, so the panel must not see a stale
                    -- active project after the last payment.
                    act[army] = nil
                    TSKResearchComplete(army, picked)
                    changed = false
                end
            else
                if act[army] then changed = true end
                act[army] = nil
            end
        end
    end
    if changed then TSKPushSnapshot() end
end
_G.TSKResearchTick = TSKResearchTick
TSKResearchDispatchTick = TSKResearchTick
_G.TSKResearchDispatchTick = TSKResearchTick

-- Published both ways: this port keeps per-file module tables, so the
-- SimCallbacks bridge and simInit thread try _G first, then this module.
_G.TSKResearchSyncSnapshot = TSKResearchSyncSnapshot
_G.TSKResearchPublishCatalog = TSKResearchPublishCatalog
_G.TSKResearchBuffSweep = TSKResearchBuffSweep
_G.TSKQueuePurge = TSKQueuePurge
_G.TSKResearchLiveAdd = TSKResearchLiveAdd
_G.TSKResearchLiveRemove = TSKResearchLiveRemove
_G.TSKResearchLockHeld = TSKResearchLockHeld
_G.TSKResearchFactionOf = TSKResearchFactionOf
_G.TSKResearchSetRates = TSKResearchSetRates
_G.TSKResearchComplete = TSKResearchComplete
_G.TSKUnlockMKResearchForTech = TSKUnlockMKResearchForTech


--------------------------------------------------------------------------------
ResearchItem = Class(DummyUnit) {
    OnCreate = function(self)
        local bp = self:GetBlueprint()
        DummyUnit.OnCreate(self)
        -- FAF's assist flow indexes Repairers on the assisted target; DummyUnit
        -- does not inherit that field.
        self.Repairers = {}
        local army = TSKResearchArmyIndex(self)
        if not army then return end
        self.TSKArmyIndex = army
        TSKResearchLiveAdd(army, bp.BlueprintId, self)
        -- Deferred lock: an immediate write makes the engine deny the very
        -- item this lab just started (same fix as mnb, game 472854).
        ForkThread(function()
            WaitSeconds(1)
            if not self.Dead then TSKSetRestrictionById(army, bp.BlueprintId, true) end
        end)
    end,

    OnStopBeingBuilt = function(self, builder, layer)
        local bp = self:GetBlueprint()
        local army = TSKResearchArmyIndex(self) or self:GetArmy()
        if bp and bp.BlueprintId and army then
            TSKResearchComplete(army, bp.BlueprintId)
        end
        DummyUnit.OnStopBeingBuilt(self, builder, layer)
    end,

    UnlockMKResearchForTech = function(self, army, techLevel, factionName)
        TSKUnlockMKResearchForTech(army, techLevel, factionName)
    end,

    CheckBuildRestrictionsAllow = function(self, WorkID)
        local Restrictions = ScenarioInfo.Options.RestrictedCategories
        if not Restrictions or table.getn(Restrictions) == 0 then
            return true
        elseif VersionIsFAF then
            return not Game.IsRestricted(WorkID)
        else
            local restrictedData = import('/lua/ui/lobby/restrictedunitsdata.lua').restrictedUnits
            for i, group in Restrictions do
                local tablefind = table.find
                for j, cat in restrictedData[group].categories do
                    if WorkID == cat or tablefind(__blueprints[WorkID].Categories, cat) then
                        return false
                    end
                end
            end
        end
        return true
    end,

    BuildRestrictionCategories = function(self)
        local Restrictions = ScenarioInfo.Options.RestrictedCategories
        if not Restrictions or table.getn(Restrictions) == 0 then
            return categories.NOTHINGIMPORTANT
        elseif VersionIsFAF then
            local restrictedCategories = categories.NOTHINGIMPORTANT
            for id, bool in Game.GetRestrictions().Global do
                restrictedCategories = restrictedCategories + categories[id]
                if __blueprints[id .. 'rnd'] then
                    restrictedCategories = restrictedCategories + categories[id .. 'rnd']
                end
            end
            return restrictedCategories
        else
            local restrictedData = import('/lua/ui/lobby/restrictedunitsdata.lua').restrictedUnits
            local restrictedCategories = categories.NOTHINGIMPORTANT
            for i, group in Restrictions do
                for j, cat in restrictedData[group].categories do
                    restrictedCategories = restrictedCategories + categories[cat]
                end
            end
            return restrictedCategories
        end
    end,

    OnKilled = function(self, instigator, type, overKillRatio)
        local bp = self:GetBlueprint()
        local army = TSKResearchArmyIndex(self)
        if army then
            TSKResearchLiveRemove(army, bp.BlueprintId, self)
            -- Allow restarting if I was never finished and nobody else holds the lock.
            if self:GetFractionComplete() < 1 and not TSKResearchLockHeld(army, bp.BlueprintId, self) then
                TSKSetRestrictionById(army, bp.BlueprintId, false)
            end
        end
        DummyUnit.OnKilled(self, instigator, type, overKillRatio)
    end,

    OnDestroy = function(self)
        local bp = self:GetBlueprint()
        local army = TSKResearchArmyIndex(self)
        if army then
            TSKResearchLiveRemove(army, bp.BlueprintId, self)
            if self:GetFractionComplete() < 1 and not TSKResearchLockHeld(army, bp.BlueprintId, self) then
                TSKSetRestrictionById(army, bp.BlueprintId, false)
            end
        end
        DummyUnit.OnDestroy(self)
    end,
}


--------------------------------------------------------------------------------
-- Research Center AI
--------------------------------------------------------------------------------
ResearchFactoryUnit = Class(FactoryUnit) {

    BuildLevel = 0,

    -- A faction lab may only run projects of its OWN faction. The build menu
    -- already filters by BUILTBYRESEARCH <FACTION>, but orders can arrive from
    -- the research panel queue or from a gifted/captured lab, so deny here too.
    OnStartBuild = function(self, unitBeingBuilt, order)
        local ok, denied = pcall(function()
            if order == 'Repair' or not unitBeingBuilt or unitBeingBuilt.Dead then return false end
            local bp = unitBeingBuilt:GetBlueprint()
            local id = bp and bp.BlueprintId or unitBeingBuilt.UnitId
            local wanted = TSKResearchFactionOf(id)
            local lab = TSKResearchLabPrefix(self)
            if wanted and lab and wanted ~= lab then
                WARN('TSK research lab ' .. tostring(lab) .. ' denied foreign project ' .. tostring(id))
                self:OnFailedToBuild()
                IssueClearFactoryCommands({self})
                IssueToUnitClearCommands(self)
                return true
            end
            return false
        end)
        if not ok then
            LOG('TSK research faction guard error: ' .. tostring(denied))
            return false
        end
        if denied then return false end
        return FactoryUnit.OnStartBuild(self, unitBeingBuilt, order)
    end,

    OnStopBeingBuilt = function(self, builder, layer)
        local aiBrain = self:GetAIBrain()
        if aiBrain.BrainType ~= 'Human' then
            if builder.ResearchList then
                self.ResearchList = table.copy(builder.ResearchList)
            end
            self:ForkThread(self.ResearchThread)
            self:AICheatsBuffs()
        end
        FactoryUnit.OnStopBeingBuilt(self, builder, layer)
    end,

    StartBuildFx = function(self, unitBeingBuilt)
        local bp = self:GetBlueprint()
        local faction = string.lower(bp.General.FactionName or 'nothing')
        local EffectUtil = import('/lua/effectutilities.lua')
        if faction == 'aeon' then
            local thread = self:ForkThread( EffectUtil.CreateAeonFactoryBuildingEffects, unitBeingBuilt, bp.General.BuildBones.BuildEffectBones, 'Attachpoint', self.BuildEffectsBag )
            unitBeingBuilt.Trash:Add(thread)
        elseif faction == 'uef' then
            WaitTicks(1)
            --unitBeingBuilt:SetMesh(unitBeingBuilt:GetBlueprint().Display.BuildMeshBlueprint, true)
            for k, v in bp.General.BuildBones.BuildEffectBones do
                self.BuildEffectsBag:Add( CreateAttachedEmitter( self, v, self:GetArmy(), '/effects/emitters/flashing_blue_glow_01_emit.bp' ) )
                self.BuildEffectsBag:Add( self:ForkThread( EffectUtil.CreateDefaultBuildBeams, unitBeingBuilt, {v}, self.BuildEffectsBag ) )
            end
        elseif faction == 'cybran' then
            local buildbots = EffectUtil.SpawnBuildBots( self, unitBeingBuilt, table.getn(bp.General.BuildBones.BuildEffectBones), self.BuildEffectsBag )
            EffectUtil.CreateCybranEngineerBuildEffects( self, bp.General.BuildBones.BuildEffectBones, buildbots, self.BuildEffectsBag )
        elseif faction == 'seraphim' then
    		local BuildBones = bp.General.BuildBones.BuildEffectBones
            local thread = self:ForkThread( EffectUtil.CreateSeraphimFactoryBuildingEffects, unitBeingBuilt, BuildBones, 'Attachpoint', self.BuildEffectsBag )
            unitBeingBuilt.Trash:Add(thread)
        end
        if FactoryUnit.StartBuildFx then
            FactoryUnit.StartBuildFx(self, unitBeingBuilt)
        end
    end,

    OnStopBuild = function(self, unitbuilding, order)
        if not Buffs['ResearchItemBuff5'] then
            for i = 1, 5 do
                if i ~= 4 then
                    BuffBlueprint {
                        Name = 'ResearchItemBuff' .. i, DisplayName = 'ResearchItemBuff' .. i,
                        BuffType = 'RESEARCH', Stacks = 'ALWAYS', Duration = -1,
                        Affects = {
                            BuildRate    = {Add = (i/100), Mult = 1},
                            EnergyActive = {Add = 0, Mult = 1-(i/100)},
                            MassActive   = {Add = 0, Mult = 1-(i/100)},
                        },
                    }
                end
            end
        end
        if unitbuilding.GetFractionComplete and unitbuilding:GetFractionComplete() == 1 then
            if EntityCategoryContains(categories.EXPERIMENTAL, unitbuilding) then
                Buff.ApplyBuff(self, 'ResearchItemBuff5')
            elseif EntityCategoryContains(categories.TECH3, unitbuilding) then
                Buff.ApplyBuff(self, 'ResearchItemBuff3')
            elseif EntityCategoryContains(categories.TECH2, unitbuilding) then
                Buff.ApplyBuff(self, 'ResearchItemBuff2')
            elseif EntityCategoryContains(categories.TECH1, unitbuilding) then
                Buff.ApplyBuff(self, 'ResearchItemBuff1')
            end
        end
        FactoryUnit.OnStopBuild(self, unitbuilding, order)
    end,

    UpgradingState = State(FactoryUnit.UpgradingState) {
        OnStopBuild = function(self, unitbuilding, order)
            if unitbuilding.GetFractionComplete and unitbuilding:GetFractionComplete() == 1 and order == 'Upgrade' then
                if self.Buffs.BuffTable.RESEARCH then
                    for buff, data in self.Buffs.BuffTable.RESEARCH do
                        if Buffs[buff] then --Ensure that the data structure is the same as we are expecting.
                            for i = 1, (data.Count or 1) do
                                LOG('Passing on buff: ' .. buff)
                                Buff.ApplyBuff(unitbuilding, buff)
                            end
                        end
                    end
                end
            end
            FactoryUnit.UpgradingState.OnStopBuild(self, unitbuilding, order)
        end,
    },

    ----------------------------------------------------------------------------
    -- AI research control
    ----------------------------------------------------------------------------

    -- Persistent research thread
    -- "Decides" when to do research
        -- Checks every 10 seconds if we are idle
        -- If we ar wait a random number of ticks
        -- that increases later into the game
        -- then research
    ResearchThread = function(self)
        while not self.Dead do
            if self:IsIdleState() then
                WaitTicks(math.random(1, GetGameTimeSeconds()))
                self:Research()
            else
                WaitTicks(100)
            end
        end
    end,

    -- Ran every time "ResearchThread" decides we need to research
        -- Prioritises upgrading if it's available
        -- else calls GetResearchItem to decide what to research
    Research = function(self)
        local aiBrain = self:GetAIBrain()
        local bp = self:GetBlueprint()
        --Upgrade if we can first
        if bp.General.UpgradesTo and __blueprints[bp.General.UpgradesTo] and self:CanBuild(bp.General.UpgradesTo) then
            IssueUpgrade({self}, bp.General.UpgradesTo)
        else
            aiBrain:BuildUnit(self, self:GetResearchItem(), 1)
        end
    end,

    -- Ran via Research to "decide" what we should research
        -- The first time it's ran per research center it generates a comprehensive list of all things this can research
        -- It loops through that list to see what it can currently research
        -- Then it picks one of those at random to build.
        -- Research items self restrict, so there is no damger of repeat items unless nessessary.
        -- Currently doesn't handle running out of things to research very well.
        -- Should probably inform the AI brain that we are done and we no longer need a research center.
    GetResearchItem = function(self)
        local selfbp = self:GetBlueprint()
        if not self.ResearchList then
            self.ResearchList = {}
            for id, bp in __blueprints do
                if bp.Categories then
                    if selfbp.General.FactionName == bp.General.FactionName and table.find(bp.Categories, 'BUILTBYRESEARCH') then
                        table.insert(self.ResearchList, bp.BlueprintId)
                    end
                end
            end
        end
        --WARN(repr(self.ResearchList))
        local currentResearch = {}
        for i, id in self.ResearchList do
            if __blueprints[id] and self:CanBuild(id) then
                table.insert(currentResearch, id)
            end
        end
        --WARN(repr(currentResearch))
        local choicei = math.random(1, table.getn(currentResearch))
        LOG("AI starting research for " .. (__blueprints[currentResearch[choicei]].Description or "unknown research item") .. ".")
        return currentResearch[choicei]
    end,

    --Applied OnStopBeingBuilt.
    --Passed on with the other buffs on upgrade.
    AICheatsBuffs = function(self)
        local aiBrain = self:GetAIBrain()
        if aiBrain.CheatEnabled then
            if not Buffs['ResearchAIxBuff'] then
                BuffBlueprint {
                    Name = 'ResearchAIxBuff',
                    DisplayName = 'ResearchAIxBuff',
                    BuffType = 'RESEARCH',
                    Stacks = 'ALWAYS',
                    Duration = -1,
                    Affects = {
                        --Research buffs are passed on as upgrades, so the final upgrade gets 3 instances of these.
                        BuildRate = {Add = 0, Mult = 1 + (0.25 / 3)},
                        EnergyActive = {Add = -0.2, Mult = 1},
                        MassActive = {Add = -0.2, Mult = 1},
                    },
                }
            end
            Buff.ApplyBuff(self, 'ResearchAIxBuff')
        else
            if not Buffs['ResearchAIBuff'] then
                BuffBlueprint {
                    Name = 'ResearchAIBuff',
                    DisplayName = 'ResearchAIBuff',
                    BuffType = 'RESEARCH',
                    Stacks = 'ALWAYS',
                    Duration = -1,
                    Affects = {
                        --Research buffs are passed on as upgrades, so the final upgrade gets 3 instances of these.
                        EnergyActive = {Add = -0.1, Mult = 1},
                        MassActive = {Add = -0.1, Mult = 1},
                    },
                }
            end
            Buff.ApplyBuff(self, 'ResearchAIBuff')
        end
    end
}

--------------------------------------------------------------------------------
-- Variable producer stuff
--------------------------------------------------------------------------------
local SyncroniseThread = function(self, interval, event, data)
    local time = GetGameTick()
    local wait = interval - math.mod(time,interval) + 1
    WaitTicks(wait)
    while true do
        event(data)
        WaitTicks(interval + 1)
    end
end

--------------------------------------------------------------------------------
local WindEnergyMin = false
local WindEnergyRange = false
--These are defined here so they are global for the turbines, and only 1 has to define it.
WindEnergyCreationUnit = Class(EnergyCreationUnit) {

    OnStopBeingBuilt = function(self,builder,layer)
        EnergyCreationUnit.OnStopBeingBuilt(self,builder,layer)
        ------------------------------------------------------------------------
        -- Pre-setup
        ------------------------------------------------------------------------
        self:SetProductionPerSecondEnergy(0)
        self.Spinners = {
            --CreateRotator(unit, bone, axis, [goal], [speed], [accel], [goalspeed])
            CreateRotator(self, 'Tower', 'z', 0, 5, 1),
            CreateRotator(self, 'Rotors', 'z', nil, 0, 100, 0),
        }
        ------------------------------------------------------------------------
        -- Calculate energy values
        ------------------------------------------------------------------------
        if not WindEnergyMin and not WindEnergyRange then
            LOG("Defining wind turbine energy output value range.")
            local bp = self:GetBlueprint().Economy
            local mean = bp.ProductionPerSecondEnergy or 17.5
            local min = bp.ProductionPerSecondEnergyMin or 5
            local max = bp.ProductionPerSecondEnergyMax or 30
            if (min + max) / 2 == mean then
                --Then nothing has messed with the numbers, or something messed with all of them.
                WindEnergyMin = min
                WindEnergyRange = max - min
            else
                --Something has messed with the numbers, and we should move to match.
                local mult = mean / 17.5
                WindEnergyMin = min * mult
                WindEnergyRange = (max - min) * mult
            end
        end
        ------------------------------------------------------------------------
        -- Run the thread
        ------------------------------------------------------------------------
        self:ForkThread(SyncroniseThread,30,self.OnWeatherInterval,self)
    end,

    OnWeatherInterval = function(self)
        self.Spinners[1]:SetGoal(ScenarioInfo.WindStats.Direction)
        self.Spinners[2]:SetTargetSpeed(-65 - (335 * ScenarioInfo.WindStats.Power))
        self:SetProductionPerSecondEnergy(
            (WindEnergyMin + WindEnergyRange * ScenarioInfo.WindStats.Power)
            *
            (self.EnergyProdAdjMod or 1)
        )
    end,

    OnKilled = function(self, instigator, type, overKillRatio)
        if self.Spinners then
            self.Spinners[2]:Destroy()
        end
        EnergyCreationUnit.OnKilled(self, instigator, type, overKillRatio)
    end,
}

--------------------------------------------------------------------------------
-- Tidal generator stuff
--------------------------------------------------------------------------------
local GetEstimateMapWaterRatioFromGrid = function(grid)
    --aibrain:GetMapWaterRatio()
    if not grid then grid = 4 end
    local totalgrids = grid * grid
    local watergrids = 0
    local size = {
        ScenarioInfo.size[1] / (grid + 1),
        ScenarioInfo.size[2] / (grid + 1)
    }
    for x = 1, grid do
        for y = 1, grid do
            local coord = {x * size[1], y * size[2]}
            if GetSurfaceHeight(unpack(coord)) > GetTerrainHeight(unpack(coord)) then
                watergrids = watergrids + 1
            end
        end
    end
    return watergrids / totalgrids
end
--------------------------------------------------------------------------------
local TidalEnergyMin = false
local TidalEnergyRange = false
--These are defined here so they are global for the turbines, and only 1 has to define it.
TidalEnergyCreationUnit = Class(EnergyCreationUnit) {

    OnStopBeingBuilt = function(self,builder,layer)
        EnergyCreationUnit.OnStopBeingBuilt(self,builder,layer)
        ------------------------------------------------------------------------
        -- Pre-setup
        ------------------------------------------------------------------------
        self:SetProductionPerSecondEnergy(0)
        self.Spinners = {
            --CreateRotator(unit, bone, axis, [goal], [speed], [accel], [goalspeed])
            CreateRotator(self, 'Rotors', 'z', nil, 0, 100, 0),
        }
        ------------------------------------------------------------------------
        -- Calculate energy values
        ------------------------------------------------------------------------
        if not TidalEnergyMin and not TidalEnergyRange then
            LOG("Defining tidal generator energy output value range.")
            --------------------------------------------------------------------
            -- Check check values to make sure another mod didn't change them
            --------------------------------------------------------------------
            local bp = self:GetBlueprint().Economy
            local mean = bp.ProductionPerSecondEnergy or 25
            local min = bp.ProductionPerSecondEnergyMin or 10
            local max = bp.ProductionPerSecondEnergyMax or 40
            local range = max - min
            if (min + max) / 2 ~= mean then
                local mult = mean / 25
                min = min * mult
                max = max * mult
                range = range * mult
            end
            --------------------------------------------------------------------
            -- Get two indpendant variables of map wetness
            --------------------------------------------------------------------
            local wR1 = GetEstimateMapWaterRatioFromGrid(4)
            local wR2 = self:GetAIBrain():GetMapWaterRatio()
            --------------------------------------------------------------------
            -- Calculate the actual range base on them
            --------------------------------------------------------------------
            TidalEnergyMin = min + (range * math.min(wR1,wR2))
            TidalEnergyRange = min + (range * math.max(wR1,wR2)) - TidalEnergyMin
            LOG("Map tidal strength defined as: " .. TidalEnergyMin .. "–" .. TidalEnergyMin + TidalEnergyRange)
        end
        ------------------------------------------------------------------------
        -- Run the thread
        ------------------------------------------------------------------------
        self:SetProductionPerSecondEnergy(TidalEnergyMin)
        self.Spinners[1]:SetTargetSpeed( - TidalEnergyMin * 10 )
        if TidalEnergyRange >= 0.1 then
            self:ForkThread(SyncroniseThread,60,self.OnWeatherInterval,self)
        end
    end,

    OnWeatherInterval = function(self)
        local power = TidalEnergyMin + ((math.sin(GetGameTimeSeconds()) + 1) * TidalEnergyRange * 0.5)
        self.Spinners[1]:SetTargetSpeed( - power * 10 )
        self:SetProductionPerSecondEnergy( power * (self.EnergyProdAdjMod or 1) )
    end,

    OnKilled = function(self, instigator, type, overKillRatio)
        if self.Spinners then
            self.Spinners[1]:Destroy()
        end
        EnergyCreationUnit.OnKilled(self, instigator, type, overKillRatio)
    end,
}

--------------------------------------------------------------------------------
-- Hook File: /lua/system/blueprints.lua
--------------------------------------------------------------------------------
-- Modded By: Balthazar
--------------------------------------------------------------------------------
do

local OldModBlueprints = ModBlueprints

function ModBlueprints(all_blueprints)
    OldModBlueprints(all_blueprints)
    -- 27.11: only the four factions' T1 power generator + T1 mass extractor
    -- are available at game start. EVERYTHING else is research-locked.
    TSKBalanceCustomUnits(all_blueprints.Unit)
    -- Debug quarantine disabled: allow all TSK/custom units back into research.
    -- TSKQuarantineNonVanillaUnits(all_blueprints.Unit)
    TSKLockAllButBasicEconomy(all_blueprints.Unit)
    TSKLockCustomUnitBPs(all_blueprints.Unit)
    TSKInstallBrewLANUpgradeLinks(all_blueprints.Unit)
    TSKPrepareBrewLANMines(all_blueprints.Unit)
    TSKInstallBrewLANBuildings(all_blueprints.Unit)
    TSKInstallBrewLANSpecialUnits(all_blueprints.Unit)
    TSKGateFactoriesByEngineer(all_blueprints.Unit)
    TSKGiveEngineersFactoryTags(all_blueprints.Unit)
    TSKFixFieldEngineerCats(all_blueprints.Unit)
    GenerateResearchItemBPs(all_blueprints.Unit)
    GenerateTSKUpgradeResearchBPs(all_blueprints.Unit)
end

-- Start: commander has nothing available; everything must be researched.
-- Exception: T1 engineers can be built from factories without research.
local TSKAllowedAtStart = {
    ['uel0105'] = true, -- UEF T1 Engineer
    ['ual0105'] = true, -- Aeon T1 Engineer
    ['url0105'] = true, -- Cybran T1 Engineer
    ['xsl0105'] = true, -- Seraphim T1 Engineer
}

local function TSKIsBuildableBP(bp)
    if not bp or not bp.Categories then return false end
    for _, c in bp.Categories do
        local s = tostring(c)
        if string.sub(s, 1, 7) == 'BUILTBY' or string.find(s, 'BUILTBY', 1, true) then return true end
    end
    if bp.General and bp.General.UpgradesFrom then return true end
    if bp.Economy and bp.Economy.BuildableCategory
       and table.getn(bp.Economy.BuildableCategory) > 0 then return true end
    return false
end

-- 27.11: temporary quarantine for broken/placeholder units that leak into the
-- research UI with HP<=1 / mass<=1 / missing build data. User asked to
-- disable suspicious ones for now; we only hide them from build/research.
local function TSKIsBrokenBP(id, bp)
    if not bp then return true end
    local sid = string.lower(id or bp.BlueprintId or '')
    if sid == '' then return true end
    local eco = bp.Economy or {}
    local def = bp.Defense or {}
    local hp = tonumber(def.MaxHealth or def.Health or 0) or 0
    local mass = tonumber(eco.BuildCostMass or 0) or 0
    local bt = tonumber(eco.BuildTime or 0) or 0
    local cats = bp.Categories
    if not cats then return true end
    if hp <= 1 then return true end
    if mass <= 1 then return true end
    if bt <= 0 and TSKIsBuildableBP(bp) then return true end
    -- obvious duplicate/junk ids seen in audit
    if sid == 'tskulex18' then return true end
    return false
end

local function TSKQuarantineBrokenBP(bp)
    if not bp then return end
    bp.Categories = bp.Categories or {}
    -- remove buildability; keep blueprint load-safe
    local keep = {}
    for _, c in bp.Categories do
        local s = tostring(c)
        if not string.find(s, 'BUILTBY', 1, true) and s ~= 'RESEARCHLOCKED' then
            table.insert(keep, s)
        end
    end
    table.insert(keep, 'TSKBROKENQUARANTINE')
    bp.Categories = keep
    bp.Economy = bp.Economy or {}
    bp.Economy.BuildableCategory = {}
    if bp.General then bp.General.UpgradesTo = nil end
end

function TSKQuarantineBrokenUnits(all_bps)
    local n = 0
    for id, bp in pairs(all_bps) do
        local sid = string.lower(id or '')
        local isResearch = (string.sub(sid, -3) == 'rnd')
            or (string.sub(sid, 1, 3) == 'tsk' and string.sub(sid, 7, 7) == '9'
                and string.sub(sid, -2) == '00')
        if not isResearch and TSKIsBuildableBP(bp) and TSKIsBrokenBP(id, bp) then
            TSKQuarantineBrokenBP(bp)
            n = n + 1
        end
    end
    LOG('TSK research: quarantined ' .. tostring(n) .. ' broken/placeholder units')
end

local function TSKIsVanillaId(id)
    local sid = string.lower(id or '')
    local ob = rawget(_G, 'original_blueprints')
    local vanilla = (ob and ob.Unit) or {}
    if vanilla[id] or vanilla[sid] or vanilla[string.upper(sid)] then return true end
    -- Fallback: vanilla FA/SC/DLC ids start with u/x/d + faction letter.
    local p1 = string.sub(sid, 1, 1)
    local p2 = string.sub(sid, 2, 2)
    if (p1 == 'u' or p1 == 'x' or p1 == 'd') and (p2 == 'a' or p2 == 'e' or p2 == 'r' or p2 == 's') and string.len(sid) >= 6 then
        return true
    end
    return false
end

function TSKQuarantineNonVanillaUnits(all_bps)
    local n = 0
    for id, bp in pairs(all_bps) do
        local sid = string.lower(id or '')
        local isResearch = (string.sub(sid, -3) == 'rnd')
            or (string.sub(sid, 1, 3) == 'tsk' and string.sub(sid, 7, 7) == '9'
                and string.sub(sid, -2) == '00')
        if not isResearch and not TSKIsVanillaId(id) and TSKIsBuildableBP(bp) then
            TSKQuarantineBrokenBP(bp)
            n = n + 1
        end
    end
    LOG('TSK research: DEBUG quarantined ' .. tostring(n) .. ' non-vanilla custom units')
end

local function TSKHas(cats, name)
    if not cats then return false end
    return table.find(cats, name) ~= nil
end

local function TSKClassOf(bp)
    local cats = bp and bp.Categories or {}
    if TSKHas(cats, 'COMMAND') or TSKHas(cats, 'COMMANDER')
       or TSKHas(cats, 'ENGINEER') or TSKHas(cats, 'TRANSPORTATION')
       or TSKHas(cats, 'AMPHIBIOUS') then
        return 'command'
    end
    local id = string.lower(bp and bp.BlueprintId or '')
    if id == 'uel0401' or (TSKHas(cats, 'MOBILE') and TSKHas(cats, 'FACTORY') and TSKHas(cats, 'LAND')) then
        return 'land'
    end
    if TSKHas(cats, 'STRUCTURE') or TSKHas(cats, 'SORTSTRUCTURE')
       or TSKHas(cats, 'SORTECONOMY') or TSKHas(cats, 'SORTDEFENSE')
       or TSKHas(cats, 'SORTCONSTRUCTION') or TSKHas(cats, 'SORTINTEL') then
        return 'buildings'
    end
    if TSKHas(cats, 'NAVAL') then return 'fleet' end
    if TSKHas(cats, 'AIR') then return 'air' end
    return 'land'
end

local function TSKTierOf(bp)
    local cats = bp and bp.Categories or {}
    local id = string.lower(bp and bp.BlueprintId or '')
    if id == 'uel0401' then return 4 end
    if TSKHas(cats, 'EXPERIMENTAL') then return 4 end
    if TSKHas(cats, 'TECH3') then return 3 end
    if TSKHas(cats, 'TECH2') then return 2 end
    return 1
end

local function TSKCopyNumbers(dst, src, keys)
    if not dst or not src then return end
    for _, k in keys do
        if type(src[k]) == 'number' then dst[k] = src[k] end
    end
end

local function TSKCopyVanillaStats(dst, src)
    if not dst or not src then return end
    dst.Economy = dst.Economy or {}
    TSKCopyNumbers(dst.Economy, src.Economy,
        {'BuildCostMass', 'BuildCostEnergy', 'BuildTime'})
    dst.Defense = dst.Defense or {}
    TSKCopyNumbers(dst.Defense, src.Defense, {'MaxHealth', 'Health'})
    dst.Physics = dst.Physics or {}
    TSKCopyNumbers(dst.Physics, src.Physics,
        {'MaxSpeed', 'Acceleration', 'TurnRate', 'Fuel', 'FuelRechargeRate'})
    if dst.Weapon and src.Weapon then
        for i, w in dst.Weapon do
            local sw = src.Weapon[i]
            if type(w) == 'table' and type(sw) == 'table' then
                for k, v in sw do
                    if type(v) == 'number' and type(w[k]) == 'number' then w[k] = v end
                end
            end
        end
    end
    if src.Display and src.Display.Abilities and dst.Display then
        local ab = {}
        for i, v in src.Display.Abilities do ab[i] = v end
        dst.Display.Abilities = ab
    end
end

function TSKBalanceCustomUnits(all_bps)
    local ob = rawget(_G, 'original_blueprints')
    local vanilla = (ob and ob.Unit) or {}
    local refs = {}
    for id, bp in pairs(vanilla) do
        if TSKIsBuildableBP(bp) and not TSKAllowedAtStart[string.lower(id)] then
            table.insert(refs, {
                id = string.lower(id), bp = bp,
                fac = string.upper((bp.General and bp.General.FactionName) or ''),
                class = TSKClassOf(bp), tier = TSKTierOf(bp),
            })
        end
    end
    table.sort(refs, function(a, b) return a.id < b.id end)

    local done = 0
    for id, bp in pairs(all_bps) do
        if not vanilla[id] and TSKIsBuildableBP(bp) then
            local sid = string.lower(id)
            local isResearch = (string.sub(sid, -3) == 'rnd')
                or (string.sub(sid, 1, 3) == 'tsk' and string.sub(sid, 7, 7) == '9'
                    and string.sub(sid, -2) == '00')
            if not isResearch then
                local fac = string.upper((bp.General and bp.General.FactionName) or '')
                local cls = TSKClassOf(bp)
                local tier = TSKTierOf(bp)
                local ref = false
                for _, r in refs do
                    if r.fac == fac and r.class == cls and r.tier == tier then
                        ref = r.bp
                        break
                    end
                end
                if not ref then
                    for _, r in refs do
                        if r.fac == fac and r.class == cls then
                            ref = r.bp
                            break
                        end
                    end
                end
                if not ref then
                    for _, r in refs do
                        if r.class == cls then
                            ref = r.bp
                            break
                        end
                    end
                end
                if ref then
                    TSKCopyVanillaStats(bp, ref)
                    done = done + 1
                end
            end
        end
    end
    LOG('TSK research: balanced ' .. tostring(done) .. ' custom units against vanilla stats')
end

function TSKLockAllButBasicEconomy(all_bps)
    local n = 0
    for id, bp in pairs(all_bps) do
        local sid = string.lower(id)
        if not TSKAllowedAtStart[sid] and string.sub(sid, -3) ~= 'rnd'
           and TSKIsBuildableBP(bp) and not TSKHas(bp.Categories, 'TSKBROKENQUARANTINE') then
            local isT23Engineer = TSKHas(bp.Categories, 'ENGINEER')
                and (TSKHas(bp.Categories, 'TECH2') or TSKHas(bp.Categories, 'TECH3'))
                and not TSKHas(bp.Categories, 'EXPERIMENTAL')
                and not TSKHas(bp.Categories, 'COMMAND') and not TSKHas(bp.Categories, 'SUBCOMMANDER')
            if not isT23Engineer and not TSKHas(bp.Categories, 'RESEARCHLOCKED') then
                table.insert(bp.Categories, 'RESEARCHLOCKED')
                n = n + 1
            end
        end
    end
    LOG('TSK research: locked all but free T1 engineers (' .. tostring(n) .. ' new locks)')
end

-- Any non-vanilla buildable blueprint gets RESEARCHLOCKED. The research item
-- generated below unlocks it when paid for in the panel; until then the ACU
-- cannot build it, even when the unit is an upgrade of the commander.
function TSKLockCustomUnitBPs(all_bps)
    local ob = rawget(_G, 'original_blueprints')
    local vanilla = (ob and ob.Unit) or {}
    for id, bp in pairs(all_bps) do
        local sid0 = string.lower(id or '')
        local isVanilla = TSKIsVanillaId(id)
        if not isVanilla and bp and bp.Categories and not table.find(bp.Categories, 'RESEARCHLOCKED') then
            local sid = string.lower(id)
            -- research items themselves and the generated upgrade tree
            if string.sub(sid, -3) ~= 'rnd' and not (string.sub(sid, 1, 3) == 'tsk'
               and string.sub(sid, 7, 7) == '9' and string.sub(sid, -2) == '00') then
                local buildable = false
                for _, c in bp.Categories do
                    local s = tostring(c)
                    if string.sub(s, 1, 7) == 'BUILTBY' or string.find(s, 'BUILTBY', 1, true) then buildable = true end
                end
                if not buildable and bp.General and bp.General.UpgradesFrom then buildable = true end
                if not buildable and bp.Economy and bp.Economy.BuildableCategory
                   and table.getn(bp.Economy.BuildableCategory) > 0 then buildable = true end
                if buildable and not TSKHas(bp.Categories, 'TSKBROKENQUARANTINE') then
                    table.insert(bp.Categories, 'RESEARCHLOCKED')
                end
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Things in preparation of RND
--------------------------------------------------------------------------------
function RNDPrepareScript(all_bps)
    for id, bp in all_bps do
        --Hard link upgrades, instead of soft-category linking, to prevent splurged links
        --If they don't have a buildable category, we probably don't want to mess with it, and the upgrade tag is probably a mistake. Also make sure the thing exists.
        if bp.General.UpgradesTo and bp.Economy.BuildableCategory and not table.find(bp.Economy.BuildableCategory, bp.General.UpgradesTo) and all_bps[bp.General.UpgradesTo] then
            table.insert(bp.Economy.BuildableCategory, bp.General.UpgradesTo)
            table.remove(all_bps[bp.General.UpgradesTo].Categories, TableFindSubstrings(all_bps[bp.General.UpgradesTo].Categories, 'BUILTBY', 'FACTORY'))
        end
        if bp.Categories and id ~= 'zzz6969' then -- zzz6969 is a cat dump unit for compatibility
            --Create extended tech 1 restriction and allow the ACU to build them after the research
            if table.find(bp.Categories, 'BUILTBYTIER1ENGINEER') and not table.find(bp.Categories, 'BUILTBYCOMMANDER') then
                table.insert(bp.Categories, 'RESEARCHLOCKEDTECH1')
                table.insert(bp.Categories, 'BUILTBYCOMMANDER')
            end
            --Kill off TEIR N requirements from all build categories
            --Levels the playing field for tech, so it's handled entirely by the research
            CategoryArrayRemoveTierN(all_bps, bp.Economy.BuildableCategory)
            CategoryArrayRemoveTierN(all_bps, bp.Categories)
            --Construction sort down on existing units will now cause upgrades to be appearing on a tech level bellow where players will expect.
            --so it gets removed here. The tech level researches still use them.
            if table.find(bp.Categories, 'CONSTRUCTIONSORTDOWN') then
                table.removeByValue(bp.Categories, 'CONSTRUCTIONSORTDOWN')
            end
            --Harmonise built by commander and built by engineer
            if table.find(bp.Categories, 'BUILTBYCOMMANDER') and not table.find(bp.Categories, 'BUILTBYENGINEER') then
                table.insert(bp.Categories, 'BUILTBYENGINEER')
            elseif not table.find(bp.Categories, 'BUILTBYCOMMANDER') and table.find(bp.Categories, 'BUILTBYENGINEER') then
                table.insert(bp.Categories, 'BUILTBYCOMMANDER')
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Restrict a few vanilla units
--------------------------------------------------------------------------------
function RestrictExistingBlueprints(all_bps)
    local restrict = {
        --Tech 1 power generators, force use of wind turbines early game.
        'ueb1101',
        'uab1101',
        'urb1101',
        'xsb1101',
        --Tech 2 power generators, slow down tech 2 with the half reactors.
        'ueb1201',
        'uab1201',
        'urb1201',
        'xsb1201',
    }
    for i, id in restrict do
        if all_bps[id] then
            table.insert(all_bps[id].Categories, 'RESEARCHLOCKED')
        end
    end
end

--------------------------------------------------------------------------------
-- Rebalance a few vanilla units
--------------------------------------------------------------------------------
function RebalanceExistingBlueprints(all_bps)
    local t3radars = {
        uab3104 = 'tskast313',
        ueb3104 = 'tskust311',
        urb3104 = 'tskkst311',
        xsb3104 = 'tsksst315',--Forgot the optics tracking facility was already TSKSST314
    }
    for id, omniID in t3radars do
        local bp = all_bps[id]
        local omnibp = all_bps[omniID]
        if bp and omnibp then
            if bp.Intel.OmniRadius and bp.Intel.OmniRadius ~= 0 and bp.Economy.MaintenanceConsumptionPerSecondEnergy and bp.Economy.BuildCostEnergy and bp.Economy.BuildCostMass and bp.Economy.BuildTime then
                --Scale omni radii
                omnibp.Intel.OmniRadius = bp.Intel.OmniRadius * 1.5
                bp.Intel.OmniRadius = nil

                --Remove omni categories
                if bp.Categories and type(bp.Categories) == 'table' then
                    table.removeByValue(bp.Categories, 'OMNI')
                    table.removeByValue(bp.Categories, 'OVERLAYOMNI')
                    if not table.find(bp.Categories, 'RADAR') then
                        table.insert(bp.Categories, 'RADAR')
                    end
                end

                --Remove omni visiual elements
                if bp.Display.Abilities and type(bp.Display.Abilities) == 'table' then
                    table.removeByValue(bp.Display.Abilities, 'Omni')
                    table.removeByValue(bp.Display.Abilities, 'Omni Sensor')
                    table.removeByValue(bp.Display.Abilities, '<LOC ability_omni>Omni Sensor')
                end
                if bp.General.OrderOverrides.RULEUTC_IntelToggle then
                    bp.General.OrderOverrides.RULEUTC_IntelToggle.bitmapId = 'radar'
                    bp.General.OrderOverrides.RULEUTC_IntelToggle.helpText = 'toggle_radar'
                end
                bp.Description = '<LOC ueb3201_desc>Radar System'

                --Scale health
                omnibp.Defense.Health = bp.Defense.Health * 5
                omnibp.Defense.MaxHealth = bp.Defense.MaxHealth * 5

                --Scale costs
                omnibp.Economy.MaintenanceConsumptionPerSecondEnergy = bp.Economy.MaintenanceConsumptionPerSecondEnergy * 1.5
                omnibp.Economy.BuildCostEnergy = bp.Economy.BuildCostEnergy * 1.2
                omnibp.Economy.BuildCostEnergy = bp.Economy.BuildCostEnergy * 1.2
                omnibp.Economy.BuildTime = bp.Economy.BuildTime * 1.2

                --Adjust costs
                bp.Economy.MaintenanceConsumptionPerSecondEnergy = bp.Economy.MaintenanceConsumptionPerSecondEnergy * 0.5
                bp.Economy.BuildCostEnergy = bp.Economy.BuildCostEnergy / 3 * 2
                bp.Economy.BuildCostMass = bp.Economy.BuildCostMass / 3 * 2
                bp.Economy.BuildTime = bp.Economy.BuildTime / 3 * 2
            end
        end
    end
end

--------------------------------------------------------------------------------
-- Create build categories for the amphib/sub/seaplane factories
--------------------------------------------------------------------------------
function RNDDefineNewFactoryBuildCategories(all_bps)
    for id, bp in all_bps do
        if TableFindSubstrings(bp.Categories, 'BUILTBY', 'FACTORY') and (string.upper(bp.Physics.MotionType or 'nope') == 'RULEUMT_HOVER' or string.lower(bp.Physics.MotionType or 'nope') == 'ruleumt_amphibiousfloating') then
            table.insert(bp.Categories, 'BUILTBYAMPHFACTORY')
        end
    end
end

--------------------------------------------------------------------------------
-- Make some research items
--------------------------------------------------------------------------------

--------------------------------------------------------------------------------
-- TSK research panel: per-faction upgrade research blueprints.
-- All ids are namespaced  tsk<prefix>9<techid>00  (prefix = ser/sar/srr/ssr)
-- so they can never collide with another mod or with unit unlocks.
--------------------------------------------------------------------------------
function TSKUpgradeId(prefix, techid)
    return 'tsk' .. prefix .. '9' .. tostring(techid) .. '00'
end

-- faction -> existing fallback icon (used when research item has no custom icon)
local TSKFactionFallbackIcons = {
    UEF    = 'ueb0101',
    AEON   = 'uab0101',
    CYBRAN = 'urb0101',
    SERAPHIM = 'xsl0105',
}

function TSKMakeUpgradeBP(all_bps, prefix, faction, techid, researchId, techCat, cost, time, name, desc, meshTier, sortCat, priority, iconOverride)
    local newid = TSKUpgradeId(prefix, techid)
    if all_bps[newid] then return end
    local locid = string.lower(newid)
    local fac = string.upper(faction)
    local iconName = iconOverride or TSKFactionFallbackIcons[fac] or 'land'
    all_bps[newid] = {
        BlueprintId = newid,
        ResearchId = researchId,
        BuildIconSortPriority = priority,
        Categories = {
            'PRODUCTBREWLANRND',
            'BUILTBYRESEARCH',
            'BUILTBYRESEARCH ' .. fac,
            'VISIBLETORECON', 'BENIGN', 'SELECTABLE',
            fac, techCat, 'MOD', sortCat,
        },
        Defense = { ArmorType = 'Normal', Health = 5000, MaxHealth = 5000 },
        Description = '<LOC ' .. locid .. '_desc>' .. desc,
        Display = {
            Abilities = { '<LOC ability_rnd_unlock>Research Unlock' },
            IconName = iconName,
            BuildMeshBlueprint = '/mods/TSK/meshes/tech' .. meshTier .. '_mesh',
            MeshBlueprint = '/mods/TSK/meshes/tech' .. meshTier .. '_mesh',
            UniformScale = 0.2,
        },
        -- Both resources feed the hbar research budget, so every upgrade has
        -- a real energy price too (the old 0 made the energy slider useless).
        Economy = { BuildCostEnergy = math.floor(cost * 2), BuildCostMass = cost, BuildTime = time },
        Footprint = { SizeX = 2, SizeZ = 2 },
        General = {
            CapCost = 0, FactionName = faction, Icon = 'land',
            TechLevel = 'RULEUTL_Advanced', UnitName = name, UnitWeight = 1,
        },
        Interface = { HelpText = '<LOC ' .. locid .. '_help>' .. desc },
        LifeBarHeight = 0.075, LifeBarOffset = 1.25, LifeBarSize = 2.5,
        Physics = {
            MeshExtentsX = 2, MeshExtentsY = 1, MeshExtentsZ = 2,
            MaxSpeed = 1, MotionType = 'RULEUMT_Amphibious',
        },
        ScriptClass = 'ResearchItem', ScriptModule = '/lua/defaultunits.lua',
        SizeX = 2, SizeY = 1, SizeZ = 2,
        Source = '/mods/TSK/units/TSKUNT301/TSKUNT301_lod0.scm',
    }
end

local TSKEnhancementDefs = {
    ser = { -- UEF
        {n=1, key='AdvancedEngineering', name='Продвинутая инженерия', desc='Разблокирует T2 инженерные апгрейды ACU.'},
        {n=2, key='T3Engineering', name='Инженерия T3', desc='Разблокирует T3 инженерные апгрейды ACU.'},
        {n=3, key='ResourceAllocation', name='Распределение ресурсов', desc='Разблокирует Resource Allocation для ACU.'},
        {n=4, key='DamageStablization', name='Стабилизация урона', desc='Разблокирует стабилизацию урона ACU.'},
        {n=5, key='HeavyAntiMatterCannon', name='Тяжёлая антиматериальная пушка', desc='Разблокирует тяжёлую пушку ACU.'},
        -- LeftPod/RightPod: no separate research, unlocked by commander pod module.
        {n=8, key='Shield', name='Щит', desc='Разблокирует щит ACU.'},
        {n=9, key='ShieldGeneratorField', name='Генератор щита', desc='Разблокирует полевой щит ACU.'},
        {n=10, key='TacticalMissile', name='Тактическая ракета', desc='Разблокирует тактические ракеты ACU.'},
        {n=11, key='TacticalNukeMissile', name='Тактическая ракета с БЧ', desc='Разблокирует тактическую ядерную ракету ACU.'},
        {n=12, key='Teleporter', name='Телепорт', desc='Разблокирует телепорт ACU.'},
        {n=21, key='AdvancedCoolingUpgrade', name='SACU: улучшенное охлаждение', desc='Разблокирует охлаждение для SACU.'},
        {n=22, key='HighExplosiveOrdnance', name='SACU: фугасные боеприпасы', desc='Разблокирует усиленные боеприпасы SACU.'},
        -- SACU Pod: no separate research, unlocked by pod module.
        {n=24, key='RadarJammer', name='SACU: постановщик помех', desc='Разблокирует постановщик помех SACU.'},
        {n=25, key='ResourceAllocation', name='SACU: распределение ресурсов', desc='Разблокирует Resource Allocation для SACU.'},
        {n=26, key='SensorRangeEnhancer', name='SACU: дальность сенсоров', desc='Разблокирует усиление сенсоров SACU.'},
        {n=27, key='Shield', name='SACU: щит', desc='Разблокирует щит SACU.'},
        {n=28, key='ShieldGeneratorField', name='SACU: поле щита', desc='Разблокирует полевой щит SACU.'},
    },
    sar = { -- Aeon
        {n=1, key='AdvancedEngineering', name='Продвинутая инженерия', desc='Разблокирует T2 инженерные апгрейды ACU.'},
        {n=2, key='T3Engineering', name='Инженерия T3', desc='Разблокирует T3 инженерные апгрейды ACU.'},
        {n=3, key='ResourceAllocation', name='Распределение ресурсов', desc='Разблокирует Resource Allocation для ACU.'},
        {n=4, key='ResourceAllocationAdvanced', name='Продвинутое распределение ресурсов', desc='Разблокирует улучшенный Resource Allocation ACU.'},
        {n=5, key='ChronoDampener', name='Хроно-гаситель', desc='Разблокирует Chrono Dampener ACU.'},
        {n=6, key='CrysalisBeam', name='Луч хризалиды', desc='Разблокирует Crysalis Beam ACU.'},
        {n=7, key='EnhancedSensors', name='Улучшенные сенсоры', desc='Разблокирует улучшенные сенсоры ACU.'},
        {n=8, key='HeatSink', name='Теплоотвод', desc='Разблокирует Heat Sink ACU.'},
        {n=9, key='Shield', name='Щит', desc='Разблокирует щит ACU.'},
        {n=10, key='ShieldHeavy', name='Тяжёлый щит', desc='Разблокирует тяжёлый щит ACU.'},
        {n=11, key='Teleporter', name='Телепорт', desc='Разблокирует телепорт ACU.'},
        {n=21, key='EngineeringFocusingModule', name='SACU: фокусировка инженерии', desc='Разблокирует инженерный модуль SACU.'},
        {n=22, key='ResourceAllocation', name='SACU: распределение ресурсов', desc='Разблокирует Resource Allocation для SACU.'},
        {n=23, key='Sacrifice', name='SACU: жертвование', desc='Разблокирует Sacrifice для SACU.'},
        {n=24, key='Shield', name='SACU: щит', desc='Разблокирует щит SACU.'},
        {n=25, key='ShieldHeavy', name='SACU: тяжёлый щит', desc='Разблокирует тяжёлый щит SACU.'},
        {n=26, key='StabilitySuppressant', name='SACU: стабилизатор конструкции', desc='Разблокирует Stability Suppressant SACU.'},
        {n=27, key='SystemIntegrityCompensator', name='SACU: целостность системы', desc='Разблокирует System Integrity Compensator SACU.'},
        {n=28, key='Teleporter', name='SACU: телепорт', desc='Разблокирует телепорт SACU.'},
    },
    srr = { -- Cybran
        {n=1, key='AdvancedEngineering', name='Продвинутая инженерия', desc='Разблокирует T2 инженерные апгрейды ACU.'},
        {n=2, key='T3Engineering', name='Инженерия T3', desc='Разблокирует T3 инженерные апгрейды ACU.'},
        {n=3, key='ResourceAllocation', name='Распределение ресурсов', desc='Разблокирует Resource Allocation для ACU.'},
        {n=4, key='MicrowaveLaserGenerator', name='СВЧ-лазер', desc='Разблокирует Microwave Laser ACU.'},
        {n=5, key='CoolingUpgrade', name='Улучшенное охлаждение', desc='Разблокирует Cooling Upgrade ACU.'},
        {n=6, key='StealthGenerator', name='Генератор стелса', desc='Разблокирует Stealth Generator ACU.'},
        {n=7, key='CloakingGenerator', name='Генератор невидимости', desc='Разблокирует Cloaking Generator ACU.'},
        {n=8, key='NaniteTorpedoTube', name='Нанитовая торпедная установка', desc='Разблокирует торпедную установку ACU.'},
        {n=9, key='Teleporter', name='Телепорт', desc='Разблокирует телепорт ACU.'},
        {n=21, key='CloakingGenerator', name='SACU: невидимость', desc='Разблокирует маскировку SACU.'},
        {n=22, key='EMPCharge', name='SACU: ЭМИ-заряд', desc='Разблокирует EMP Charge SACU.'},
        {n=23, key='FocusConvertor', name='SACU: преобразователь фокуса', desc='Разблокирует Focus Convertor SACU.'},
        {n=24, key='NaniteMissileSystem', name='SACU: нанитовые ракеты', desc='Разблокирует Nanite Missile System SACU.'},
        {n=25, key='ResourceAllocation', name='SACU: распределение ресурсов', desc='Разблокирует Resource Allocation для SACU.'},
        {n=26, key='SelfRepairSystem', name='SACU: саморемонт', desc='Разблокирует Self Repair System SACU.'},
        {n=27, key='StealthGenerator', name='SACU: стелс', desc='Разблокирует Stealth Generator SACU.'},
        {n=28, key='Switchback', name='SACU: рывок', desc='Разблокирует Switchback SACU.'},
    },
    ssr = { -- Seraphim
        {n=1, key='AdvancedEngineering', name='Продвинутая инженерия', desc='Разблокирует T2 инженерные апгрейды ACU.'},
        {n=2, key='T3Engineering', name='Инженерия T3', desc='Разблокирует T3 инженерные апгрейды ACU.'},
        {n=3, key='ResourceAllocation', name='Распределение ресурсов', desc='Разблокирует Resource Allocation для ACU.'},
        {n=4, key='ResourceAllocationAdvanced', name='Продвинутое распределение ресурсов', desc='Разблокирует улучшенный Resource Allocation ACU.'},
        {n=5, key='DamageStabilization', name='Стабилизация урона', desc='Разблокирует стабилизацию урона ACU.'},
        {n=6, key='DamageStabilizationAdvanced', name='Продвинутая стабилизация урона', desc='Разблокирует продвинутую стабилизацию урона ACU.'},
        {n=7, key='BlastAttack', name='Взрывная атака', desc='Разблокирует Blast Attack ACU.'},
        {n=8, key='RateOfFire', name='Скорострельность', desc='Разблокирует Rate of Fire ACU.'},
        {n=9, key='Missile', name='Ракеты', desc='Разблокирует ракетный апгрейд ACU.'},
        {n=10, key='Overcharge', name='Сверхзаряд', desc='Разблокирует улучшенный Overcharge ACU.'},
        {n=11, key='RegenAura', name='Аура регенерации', desc='Разблокирует Regen Aura ACU.'},
        {n=12, key='AdvancedRegenAura', name='Продвинутая аура регенерации', desc='Разблокирует Advanced Regen Aura ACU.'},
        {n=13, key='Teleporter', name='Телепорт', desc='Разблокирует телепорт ACU.'},
        {n=21, key='DamageStabilization', name='SACU: стабилизация урона', desc='Разблокирует стабилизацию урона SACU.'},
        {n=22, key='EngineeringThroughput', name='SACU: пропускная способность', desc='Разблокирует Engineering Throughput SACU.'},
        {n=23, key='EnhancedSensors', name='SACU: улучшенные сенсоры', desc='Разблокирует Enhanced Sensors SACU.'},
        {n=24, key='Missile', name='SACU: ракеты', desc='Разблокирует ракетный апгрейд SACU.'},
        {n=25, key='Overcharge', name='SACU: сверхзаряд', desc='Разблокирует Overcharge SACU.'},
        {n=26, key='Shield', name='SACU: щит', desc='Разблокирует щит SACU.'},
        {n=27, key='Teleporter', name='SACU: телепорт', desc='Разблокирует телепорт SACU.'},
    },
}

function GenerateTSKUpgradeResearchBPs(all_bps)
    local map = {}
    local tiers = {
        {1, 'RESEARCHLOCKEDTECH1', 'TECH1',        2500,  900, 'Исследование T1',             1, 'SORTCONSTRUCTION', 0},
        {2, 'TECH2',               'TECH2',        4000, 1800, 'Исследование T2',             2, 'SORTCONSTRUCTION', 0},
        {3, 'TECH3',               'TECH3',        8000, 3000, 'Исследование T3',             3, 'SORTCONSTRUCTION', 0},
        {4, 'EXPERIMENTAL',        'EXPERIMENTAL', 22000, 4500, 'Исследование эксперименталов',4, 'SORTCONSTRUCTION', 0},
        {5, 'TECH4',               'TECH4',        40000, 1200, 'Исследование T4',             5, 'SORTCONSTRUCTION', 0},
    }
    local lines = {
        {1, 'Заводы', 'SORTECONOMY'},
        {2, 'Инженеры', 'SORTECONOMY'},
        {4, 'Наземные — скорость', 'SORTSTRATEGIC'},
        {5, 'Наземные — живучесть', 'SORTSTRATEGIC'},
        {6, 'Наземные — оружие', 'SORTSTRATEGIC'},
        {7, 'Воздух — скорость', 'SORTSTRATEGIC'},
        {8, 'Воздух — живучесть', 'SORTSTRATEGIC'},
        {9, 'Воздух — оружие', 'SORTSTRATEGIC'},
        {10, 'Флот — скорость', 'SORTSTRATEGIC'},
        {11, 'Флот — живучесть', 'SORTSTRATEGIC'},
        {12, 'Флот — оружие', 'SORTSTRATEGIC'},
        {13, 'Турели — оружие', 'SORTDEFENSE'},
        {14, 'Турели — живучесть', 'SORTDEFENSE'},
    }
    for faction, prefix in pairs({UEF = 'ser', Aeon = 'sar', Cybran = 'srr', Seraphim = 'ssr'}) do
        map[prefix] = map[prefix] or {}
        -- Tier unlock plates disabled: units/buildings are researched directly.
        for _, ln in ipairs(lines) do
            for L = 1, 5 do
                local line = ln[1]
                local techid = L * 100 + line
                local c = tskMkCosts[L][line]
                local lineStr = tostring(line)
                if line < 10 then lineStr = '0' .. lineStr end
                local label = ln[2] .. ' · ур. ' .. L
                local desc = ln[2] .. ' — уровень ' .. L .. '. Цена ' .. c[1] .. ' массы.'
                -- L=5 — отдельный T4-уровень (не experimental); L=4 — experimental.
                -- Линии 15 (мины) и 16 (специальное) — не тех-уровни, их собственные вкладки.
                local techCat = 'TECH1'
                if L == 4 and line == 1 then techCat = 'EXPERIMENTAL' end
                if L == 5 and line ~= 15 and line ~= 16 then techCat = 'TECH4' end
                TSKMakeUpgradeBP(all_bps, prefix, faction, techid, 'MK' .. L .. lineStr,
                    techCat, c[1], c[2], label, desc,
                    L, ln[3], c[3])
            end
        end
        local defs = TSKEnhancementDefs[prefix] or {}
        for _, e in ipairs(defs) do
            local techid = 800 + e.n
            local uid = TSKMakeUpgradeBP(all_bps, prefix, faction, techid, 'ENH' .. tostring(e.n),
                'TECH1', 1800, 900, e.name, e.desc .. ' После исследования апгрейд можно купить в командире.', 1, 'SORTCONSTRUCTION', 50 + e.n)
            map[prefix][e.key] = string.lower('tsk' .. prefix .. '9' .. tostring(techid) .. '00')
        end
    end
    -- EXPERIMENTAL-радар ОФЗ TSKULT405: каждая его активная «тарелка»
    -- исследуется отдельно. Remove-кнопки исследования не требуют.
    local unitMap = {}
    local panopticon = all_bps.tskult405
    if panopticon and panopticon.Enhancements then
        local n = 0
        for key, def in pairs(panopticon.Enhancements) do
            if type(def) == 'table' and not string.find(key, 'Remove', 1, true) then
                n = n + 1
                local techid = 900 + n
                local rid = TSKMakeUpgradeBP(all_bps, 'ser', 'UEF', techid, key,
                    'EXPERIMENTAL', 1200, 600,
                    'TSKULT405 · ' .. key,
                    'Разблокирует улучшение ' .. key .. ' радара TSKULT405.',
                    1, 'SORTINTEL', 200 + n)
                unitMap[string.lower(key)] = rid
            end
        end
    end
    _G.TSKUnitEnhancementResearchMap = {tskult405 = unitMap}
    _G.TSKEnhancementResearchMap = map
    _G.TSKEnhancementDefs = TSKEnhancementDefs
end

-- cost/table [level][line] = {mass, time, sort priority} — mirrors the mnb tree
tskMkCosts = {
    [1] = {{1200,600,1},{1200,600,2},{1200,600,3},{1200,600,4},{1500,600,5},{1500,600,6},{1200,600,7},{1500,600,8},{1500,600,9},{1200,600,10},{1500,600,11},{1500,600,12},{1800,600,13},{1500,600,14},{1000,600,15},{1200,600,16}},
    [2] = {{1500,600,1},{1500,600,2},{1500,600,3},{2000,600,4},{2500,600,5},{2500,600,6},{2000,600,7},{2500,600,8},{2500,600,9},{2000,600,10},{2500,600,11},{2500,600,12},{3000,600,13},{2500,600,14},{1500,600,15},{1800,600,16}},
    [3] = {{2000,600,1},{2000,600,2},{2000,600,3},{3000,600,4},{4000,600,5},{4000,600,6},{3000,600,7},{4000,600,8},{4000,600,9},{3000,600,10},{4000,600,11},{4000,600,12},{4000,600,13},{3000,600,14},{2500,600,15},{3000,600,16}},
    [4] = {{3000,600,1},{3000,600,2},{3000,600,3},{5000,600,4},{6000,600,5},{6000,600,6},{5000,600,7},{6000,600,8},{6000,600,9},{5000,600,10},{6000,600,11},{6000,600,12},{6000,600,13},{5000,600,14},{4000,600,15},{5000,600,16}},
    [5] = {{3920,600,1},{4000,600,2},{4000,600,3},{10000,600,4},{15000,600,5},{15000,600,6},{10000,600,7},{15000,600,8},{15000,600,9},{10000,600,10},{15000,600,11},{15000,600,12},{15000,600,13},{10000,600,14},{12000,600,15},{15000,600,16}},
}


-- BrewLAN добавляет T4-апгрейды ванильных зданий через UpgradesTo
-- (например, T3-щит → FAB/FEB/FRB/TSKSST306). Помечаем их категорией TECH4,
-- чтобы research-обёртка и меню строительства попадали в отдельный T4.
-- TSKULT405 — experimental omni-радар ОФЗ, остаётся в «Эксп.».
local TSKExtraT4Upgrades = {
    tskast304 = true, tskust303 = true, tskkst303 = true, tsksst306 = true,
    tskult405 = true, -- BrewLAN experimental omni радар
}

local function TSKIsExtraT4Upgrade(id)
    return TSKExtraT4Upgrades[string.lower(id or '')] == true
end

-- Связи T3 → T4, которые BrewLAN задавал своим hook'ом. Теперь они живут
-- внутри TSK, чтобы мод работал без отдельного включённого BrewLAN.
local TSKExtraT4Links = {
    -- T3 → T4 shields (already existed)
    uab4301 = 'tskast304', ueb4301 = 'tskust303',
    urb4207 = 'tskkst303', xsb4301 = 'tsksst306',
    -- T3 → T4 economy: extractors, mass fabricators, generators
    ueb1301 = 'tskust305', ueb1302 = 'tskust306', ueb1303 = 'tskust307',
    uab1301 = 'tskast306', uab1302 = 'tskast307', uab1303 = 'tskast308',
    urb1301 = 'tskkst305', urb1302 = 'tskkst306', urb1303 = 'tskkst307',
    xsb1301 = 'tsksst308', xsb1302 = 'tsksst309', xsb1303 = 'tsksst310',
}

function TSKInstallBrewLANUpgradeLinks(all_bps)
    for from, to in pairs(TSKExtraT4Links) do
        local src, dst = all_bps[from], all_bps[to]
        if src and dst then
            src.General = src.General or {}
            src.General.UpgradesTo = to
            dst.General = dst.General or {}
            dst.General.UpgradesFrom = from
        end
    end
end

-------------------------------------------------------------------------------
-- Интеграция зданий BrewLAN в TSK исследования
-- Копирует категории и ставит RESEARCHLOCKED для всех зданий BrewLAN,
-- которые уже скопированы в TSK\units\ .
-------------------------------------------------------------------------------
local TSKBrewLANBuildings = {
    -- UEF T4 shields & economy
    TSKUST303 = true,
    tskust305 = true, tskust306 = true, tskust307 = true,
    -- Aeon T4 shields & economy
    TSKAST304 = true,
    tskast306 = true, tskast307 = true, tskast308 = true,
    -- Cybran T4 shields & economy
    TSKKST303 = true,
    tskkst305 = true, tskkst306 = true, tskkst307 = true,
    -- Seraphim T4 shields & economy
    TSKSST306 = true,
    TSKKST402 = true,
    XRB4401 = true,
    tsksst308 = true, tsksst309 = true, tsksst310 = true,
    -- Experimental omni radar (Seraphim) — stays in Experimental tab
    TSKULT405 = true,
}

function TSKInstallBrewLANBuildings(all_bps)
    local n = 0
    for id, bp in pairs(all_bps) do
        local sid = string.lower(id or '')
        -- Only handle units that came from BrewLAN (they live under /units/...)
        -- We detect them by missing vanilla ID pattern and by being in TSK units folder.
        local isBrewLAN = (not TSKIsVanillaId(id)) and bp and bp.Categories
        
        -- Known T4 buildings (shields + economy) always get TECH4 category,
        -- even if their ID accidentally matches the vanilla pattern (e.g. XRB4401, TSKKST402).
        if TSKBrewLANBuildings[sid] then
            if not TSKHas(bp.Categories, 'TECH4') then
                table.insert(bp.Categories, 'TECH4')
            end
        end
        
        if isBrewLAN and TSKIsBuildableBP(bp) and not TSKHas(bp.Categories, 'RESEARCHLOCKED') then
            table.insert(bp.Categories, 'RESEARCHLOCKED')
            n = n + 1
        end
    end
    LOG('TSK research: BrewLAN buildings locked (' .. tostring(n) .. ' units)')
end

-- Мины BrewLAN строят только сапёры (FIELD) и морские инженерные корабли
-- (NAVALENGINEER). Убираем у мин чужие права и выдаём нужные категории.
-- Мины получают категорию для отдельной вкладки "Мины" в研究.
function TSKPrepareBrewLANMines(all_bps)
    for id, bp in pairs(all_bps) do
        local sid = string.lower(id)
        local cats = bp.Categories or {}
        if TSKHas(cats, 'MINE') and TSKIsBuildableBP(bp) then
            local fac = 'UEF'
            if TSKHas(cats, 'AEON') then fac = 'AEON' end
            if TSKHas(cats, 'CYBRAN') then fac = 'CYBRAN' end
            if TSKHas(cats, 'SERAPHIM') then fac = 'SERAPHIM' end
            local added = {fac}
            for tier = 1, 3 do
                table.insert(added, 'BUILTBYTIER' .. tier .. 'FIELD')
                table.insert(added, 'BUILTBYTIER' .. tier .. 'NAVALENGINEER')
            end
            -- Добавляем метку для сортировки в вкладку "Мины"
            if not TSKHas(cats, 'SORTMINES') then table.insert(cats, 'SORTMINES') end
            for _, c in added do
                if not TSKHas(cats, c) then table.insert(cats, c) end
            end
            bp.Categories = cats
        end
        -- Сапёры и морские инженеры получают право строить MINE, обычные
        -- инженеры/командиры — нет.
        local bc = bp.Economy and bp.Economy.BuildableCategory
        if type(bc) == 'table' then
            local extra = {}
            for _, expr in bc do
                if type(expr) == 'string'
                   and (string.find(expr, 'BUILTBYTIER%dFIELD', 1)
                        or string.find(expr, 'BUILTBYTIER%dNAVALENGINEER', 1))
                   and not string.find(expr, 'MINE', 1, true) then
                    table.insert(extra, expr .. ' MINE')
                end
            end
            for _, expr in extra do table.insert(bc, expr) end
        end
    end
end

-------------------------------------------------------------------------------
-- Сапёры и морские инженеры BrewLAN — во вкладку "Специальное" в исследованиях.
-- Блокируем их за исследованиями линией 16.
-------------------------------------------------------------------------------
local TSKBrewLANSpecialUnits = {
    -- UEF field engineers
    TSKULT102 = true, SEL0209 = true, TSKULT303 = true,
    -- Aeon field engineers
    TSKAST107 = true, TSKAST211 = true, TSKAST324 = true,
    -- Cybran field engineers
    TSKKST106 = true, TSKKST208 = true, TSKKST327 = true,
    -- Seraphim field engineers
    TSKSLT103 = true, TSKSLT204 = true, TSKSLT310 = true,
    -- Naval engineers (engineer ships)
    XSL0105 = true, XSL0208 = true, XSL0309 = true,
}

function TSKInstallBrewLANSpecialUnits(all_bps)
    local n = 0
    for id, bp in pairs(all_bps) do
        local sid = string.upper(id or '')
        if TSKBrewLANSpecialUnits[sid] and TSKIsBuildableBP(bp) then
            if not TSKHas(bp.Categories, 'RESEARCHLOCKED') then
                table.insert(bp.Categories, 'RESEARCHLOCKED')
                n = n + 1
            end
            if not TSKHas(bp.Categories, 'SORTSPECIAL') then
                table.insert(bp.Categories, 'SORTSPECIAL')
            end
        end
    end
    LOG('TSK research: BrewLAN special units locked (' .. tostring(n) .. ' units)')
end

--------------------------------------------------------------------------------
-- 12.12 (user): T2/T3 factories are upgrade-only in vanilla, so no engineer
-- can ever build them directly. The plain 'BUILTBYTIER2ENGINEER <FAC>' tokens
-- never matched, because land engineers only carry domain-tagged entries
-- ('BUILTBYTIER2ENGINEER DEFENSE AEON' / '... INDIRECTFIRE AEON') and naval
-- engineers carry 'BUILTBYTIER2NAVALENGINEER <FAC>'. Instead both sides get a
-- dedicated tag token: every T2/T3 factory receives 'TSKENGFAC' (its LAND/AIR/
-- NAVAL + TECH2/TECH3 + faction tokens are already in Categories) and every
-- MOBILE+ENGINEER unit receives 'TSKENGFAC <DOMAIN> TECH<t> <FAC>' build
-- entries for t = 2..its own tier. A T1 engineer gets nothing, a T2 engineer
-- can build T2 factories, a T3 engineer T2+T3, and a land engineer can never
-- match an air factory because the DOMAIN token differs. The TSK research lock
-- still blocks the factory until its research is completed.
--------------------------------------------------------------------------------
function TSKGateFactoriesByEngineer(all_bps)
    local n = 0
    for id, bp in pairs(all_bps) do
        local sid = string.lower(id or '')
        if string.sub(sid, -3) ~= 'rnd'
           and not (string.sub(sid, 1, 3) == 'tsk' and string.sub(sid, 7, 7) == '9'
                    and string.sub(sid, -2) == '00')
           and bp.Categories and bp.Economy then
            local cats = bp.Categories
            if table.find(cats, 'FACTORY') and table.find(cats, 'STRUCTURE')
               and (table.find(cats, 'TECH2') or table.find(cats, 'TECH3'))
               and not table.find(cats, 'TSKENGFAC') then
                table.insert(cats, 'TSKENGFAC')
                n = n + 1
            end
        end
    end
    LOG('TSK research: TSKENGFAC tag added to ' .. tostring(n) .. ' T2/T3 factories')
end

function TSKGiveEngineersFactoryTags(all_bps)
    local n = 0
    for id, bp in pairs(all_bps) do
        local sid = string.lower(id or '')
        if string.sub(sid, -3) ~= 'rnd'
           and not (string.sub(sid, 1, 3) == 'tsk' and string.sub(sid, 7, 7) == '9'
                    and string.sub(sid, -2) == '00')
           and bp.Categories and bp.Economy then
            local cats = bp.Categories
            if table.find(cats, 'MOBILE') and table.find(cats, 'ENGINEER') then
                local engTier = 0
                if table.find(cats, 'TECH3') then engTier = 3
                elseif table.find(cats, 'TECH2') then engTier = 2
                elseif table.find(cats, 'TECH1') then engTier = 1 end
                if engTier >= 2 then
                    local domain = 'LAND'
                    if table.find(cats, 'AIR') then domain = 'AIR'
                    elseif table.find(cats, 'NAVAL') or table.find(cats, 'SEA') then domain = 'NAVAL' end
                    local fac = string.upper((bp.General and bp.General.FactionName) or '')
                    if fac == '' then
                        if table.find(cats, 'UEF') then fac = 'UEF'
                        elseif table.find(cats, 'AEON') then fac = 'AEON'
                        elseif table.find(cats, 'CYBRAN') then fac = 'CYBRAN'
                        elseif table.find(cats, 'SERAPHIM') then fac = 'SERAPHIM' end
                    end
                    if fac ~= '' then
                        local bc = bp.Economy.BuildableCategory or {}
                        for t = 2, engTier do
                            local entry = 'TSKENGFAC ' .. domain .. ' TECH' .. tostring(t) .. ' ' .. fac
                            if not table.find(bc, entry) then
                                table.insert(bc, entry)
                                n = n + 1
                            end
                        end
                        bp.Economy.BuildableCategory = bc
                    end
                end
            end
        end
    end
    LOG('TSK research: TSKENGFAC build entries added to ' .. tostring(n) .. ' engineer blueprints')
end

-- 12.12: field engineers (sappers) carry BrewLAN-only BUILTBYLANDTIER*FACTORY
-- categories, so no vanilla land factory could ever build them. Give land
-- factories an explicit FIELDENGINEER entry per tier instead of adding
-- BUILTBYTIER*FACTORY to the sapper: the latter would also match the air
-- factory's generic 'BUILTBYTIER*FACTORY <fac> MOBILE CONSTRUCTION' entry.
function TSKFixFieldEngineerCats(all_bps)
    local n = 0
    for id, bp in pairs(all_bps) do
        local sid = string.lower(id or '')
        if string.sub(sid, -3) ~= 'rnd'
           and not (string.sub(sid, 1, 3) == 'tsk' and string.sub(sid, 7, 7) == '9'
                    and string.sub(sid, -2) == '00')
           and bp.Categories and bp.Economy then
            local cats = bp.Categories
            if table.find(cats, 'FACTORY') and table.find(cats, 'STRUCTURE')
               and table.find(cats, 'LAND') then
                local fac = string.upper((bp.General and bp.General.FactionName) or '')
                if fac == '' then
                    if table.find(cats, 'UEF') then fac = 'UEF'
                    elseif table.find(cats, 'AEON') then fac = 'AEON'
                    elseif table.find(cats, 'CYBRAN') then fac = 'CYBRAN'
                    elseif table.find(cats, 'SERAPHIM') then fac = 'SERAPHIM' end
                end
                if fac ~= '' then
                    local maxTier = 1
                    if table.find(cats, 'TECH3') then maxTier = 3
                    elseif table.find(cats, 'TECH2') then maxTier = 2 end
                    for t = 1, maxTier do
                        local entry = 'FIELDENGINEER ' .. fac .. ' MOBILE LAND CONSTRUCTION TECH'
                            .. tostring(t)
                        if not table.find(bp.Economy.BuildableCategory or {}, entry) then
                            bp.Economy.BuildableCategory = bp.Economy.BuildableCategory or {}
                            table.insert(bp.Economy.BuildableCategory, entry)
                            n = n + 1
                        end
                    end
                end
            end
        end
    end
    LOG('TSK research: field-engineer build entries added to ' .. tostring(n) .. ' land factory tiers')
end

function GenerateResearchItemBPs(all_bps)
    -- Collect first: assigning new '<id>rnd' keys while walking all_bps with
    -- pairs() makes next() skip some original units (only ~470/1120 research
    -- items were generated in game 506238). Two passes keep every unit.
    local ids = {}
    for id, bp in all_bps do
        local sid = string.lower(id)
        local isResearch = (string.sub(sid, -3) == 'rnd')
            or (string.sub(sid, 1, 3) == 'tsk' and string.sub(sid, 7, 7) == '9'
                and string.sub(sid, -2) == '00')
        local shouldHave = bp.Categories and table.find(bp.Categories, 'RESEARCHLOCKED')
        if TSKIsExtraT4Upgrade(sid) and sid ~= 'tskult405'
           and not TSKHas(bp.Categories, 'TECH4') then
            table.insert(bp.Categories, 'TECH4')
        end
        if not shouldHave and not isResearch and not TSKAllowedAtStart[sid]
           and not TSKHas(bp.Categories, 'TSKBROKENQUARANTINE')
           and TSKIsBuildableBP(bp) then
            -- Defensive: ensure vanilla/buildable units get research-locked.
            local isT23Engineer = TSKHas(bp.Categories, 'ENGINEER')
                and (TSKHas(bp.Categories, 'TECH2') or TSKHas(bp.Categories, 'TECH3'))
                and not TSKHas(bp.Categories, 'EXPERIMENTAL')
                and not TSKHas(bp.Categories, 'COMMAND') and not TSKHas(bp.Categories, 'SUBCOMMANDER')
            if not isT23Engineer then
                table.insert(bp.Categories, 'RESEARCHLOCKED')
                shouldHave = true
            end
        end
        if shouldHave then
            table.insert(ids, id)
        end
    end
    local gen, faGen, faSeen = 0, 0, 0
    for _, id in ids do
        local bp = all_bps[id]
        local sid = string.lower(id)
        local p1 = string.sub(sid,1,1)
        local isFA = (p1 == 'x' or p1 == 'd')
        if isFA then faSeen = faSeen + 1 end
        if TSKAllowedAtStart[sid] then
            -- Available from start: no research item needed.
        else
            local newid = id .. 'rnd'
            if not all_bps[newid] then
                RNDGenerateBaseResearchItemBlueprint(all_bps, newid, id, bp)
                RNDGiveCategoriesAndDefineCosts(all_bps, newid, bp)
                RNDGiveIndicativeAbilities(all_bps, newid, bp)
                RNDGiveUniqueMeshBlueprints(all_bps, newid, bp)
                gen = gen + 1
                if isFA then faGen = faGen + 1 end
            end
        end
    end
    LOG('TSK research: generated rnd=' .. tostring(gen) .. ' (FA/DLC=' .. tostring(faGen) .. '), FA/DLC RESEARCHLOCKED candidates=' .. tostring(faSeen))
end

function RNDGenerateBaseResearchItemBlueprint(all_bps, newid, id, bp)
    local phys = bp.Physics or {}
    local disp = bp.Display or {}
    local econ = bp.Economy or {}
    local sizescale = math.max( ((phys.SkirtSizeX or bp.SizeX or 4) / 2), ((phys.SkirtSizeZ or bp.SizeZ or 4) / 2) )
    local locid = string.lower(newid)
    local unitname = (bp.General and bp.General.UnitName) or id
    all_bps[newid] = {
        BlueprintId = newid,
        ResearchId = id,
        BuildIconSortPriority = bp.BuildIconSortPriority or 5,
        Categories = {
            'PRODUCTBREWLANRND',
            'BUILTBYRESEARCH',
            -- Engine stuff?
            'VISIBLETORECON',
            'BENIGN',
            -- And now some lies.
            'SELECTABLE',
            --'MOBILE',
        },
        Defense = {
            ArmorType = 'Normal',
            Health = 5000,
            MaxHealth = 5000,
        },
        Description = '<LOC ' .. locid .. '_desc>Исследование: ' .. unitname,
        Display = {
            Abilities = {
                '<LOC ability_rnd_unlock>Research Unlock',
            },
            UniformScale = (disp.UniformScale or 1) / sizescale,
        },
        Footprint = {
            SizeX = 2,
            SizeZ = 2,
        },
        Economy = {
            -- 27.11 (user): research costs exactly 1/3 of the unit's own
            -- price. Round up so cheap units still cost at least 1.
            BuildCostEnergy = math.max(1, math.ceil((econ.BuildCostEnergy or 100) / 3))
                * (econ.ResearchMultEnergy or econ.ResearchMult or 1),
            BuildCostMass = math.max(1, math.ceil((econ.BuildCostMass or 10) / 3))
                * (econ.ResearchMultMass or econ.ResearchMult or 1),
            BuildTime = math.max(1, (econ.BuildTime or 10)) * 10
                * (econ.ResearchMultTime or econ.ResearchMult or 1),
        },
        Interface = {
            HelpText = '<LOC ' .. locid .. '_help>Исследование открывает постройку юнита ' .. unitname,
        },
        LifeBarHeight = 0.075,
        LifeBarOffset = 1.25,
        LifeBarSize = 2.5,
        General = {
            CapCost = 0,
            FactionName = (bp.General and bp.General.FactionName) or 'UEF',
            Icon = (bp.General and bp.General.Icon) or 'land',
            TechLevel = 'RULEUTL_Advanced',
            UnitName = unitname,
            UnitWeight = 1,
        },
        Physics = {
            MeshExtentsX = (phys.MeshExtentsX or bp.SizeX or sizescale * 2) / sizescale,
            MeshExtentsY = (phys.MeshExtentsY or bp.SizeY or sizescale) / sizescale,
            MeshExtentsZ = (phys.MeshExtentsZ or bp.SizeZ or sizescale * 2) / sizescale,
            --And now some more lies.
            MaxSpeed = 1,
            MotionType = 'RULEUMT_Amphibious',
        },
        ScriptClass = 'ResearchItem',
        ScriptModule = '/lua/defaultunits.lua',
        SizeX = 2,
        SizeY = (bp.SizeY or sizescale) / sizescale,
        SizeZ = 2,
        Source = bp.Source or '/mods/TSK/units/TSKUNT301/TSKUNT301_lod0.scm',
        StrategicIconName = bp.StrategicIconName,
    }
end

function RNDGiveCategoriesAndDefineCosts(all_bps, newid, ref)
    local bp = all_bps[newid]
    local refcats = ref.Categories or {}
    local refecon = ref.Economy or {}
    -- faction-specific lab category: a UEF lab only accepts UEF research.
    local refFac = (ref.General and ref.General.FactionName) or ''
    if refFac ~= '' and not table.find(bp.Categories, 'BUILTBYRESEARCH ' .. string.upper(refFac)) then
        table.insert(bp.Categories, 'BUILTBYRESEARCH ' .. string.upper(refFac))
    end
    for i, v in {'TECH1','TECH2','TECH3','TECH4','EXPERIMENTAL', 'UEF', 'CYBRAN', 'SERAPHIM', 'AEON', 'SORTSTRATEGIC', 'SORTCONSTRUCTION', 'SORTDEFENSE', 'SORTECONOMY', 'SORTINTEL', 'CONSTRUCTIONSORTDOWN', 'RESEARCHLOCKEDTECH1'} do
        if table.find(refcats, v) then
            --If the source has the cat, the research item also needs it.
            table.insert(bp.Categories, v)
            if i < 5 then -- if I is less than 5 we are dealing with T1, T2, T3, or Experimental
                local CostMults = {1, 1.25, 1.5, 1} --Resource cost multiplier per tech level.
                local maxOutput = { --Maximum research output of a tech 1
                    {5, 50},
                    {10, 100},
                    {15, 150},
                    {20, 200},
                }
                --If we haven't got a pre-defined cost multiplier, then we use the defaults defined in CostMults.
                --Units should only exist in one of the first four cats, so this shouldn't stack, except for mods that dont count Experimental as == Tech 4
                if not (refecon.ResearchMultEnergy or refecon.ResearchMult) then
                    bp.Economy.BuildCostEnergy = bp.Economy.BuildCostEnergy * CostMults[1]
                end
                if not (refecon.ResearchMultMass or refecon.ResearchMult) then
                    bp.Economy.BuildCostMass = bp.Economy.BuildCostMass * CostMults[1]
                end
                --Research times based on max cost per second instead.
                bp.Economy.BuildTime = math.floor(math.max(bp.Economy.BuildCostMass / maxOutput[i][1] * 50, bp.Economy.BuildCostEnergy / maxOutput[i][2] * 50 ))
            end
        end
    end
end

function RNDGiveIndicativeAbilities(all_bps, newid, ref)
    local bp = all_bps[newid]
    local TFS = TableFindSubstrings
    local TF = table.find
    local CATs = ref.Categories
    if ref.General.UpgradesFrom then
        table.insert(bp.Display.Abilities,'<LOC ability_rnd_updade>Built as upgrade')
    end
    if TFS(CATs,'BUILTBY','ENGINEER') then
        table.insert(bp.Display.Abilities,'<LOC ability_rnd_engineer>Built by engineer')
    end
    if TFS(CATs,'BUILTBY','FIELD')
    or TFS(CATs,'BUILTBY','ENGINEER') and (TF(CATs, 'DEFENSE') or TF(CATs, 'INDIRECTFIRE'))
    then
        table.insert(bp.Display.Abilities,'<LOC ability_rnd_field>Built by field engineer')
    end
    if TFS(CATs,'BUILTBY','COMMANDER') then
        table.insert(bp.Display.Abilities,'<LOC ability_rnd_command>Built by command unit')
    end
    if TFS(CATs,'BUILTBY','FACTORY') then
        table.insert(bp.Display.Abilities,'<LOC ability_rnd_factory>Built by factory')
    end
    if TF(CATs, 'BUILTBYGANTRY') or TF(CATs, 'BUILTBYIENGINE') or TF(CATs, 'BUILTBYARTHROLAB') or TF(CATs, 'BUILTBYSOUIYA') then
        table.insert(bp.Display.Abilities,'<LOC ability_rnd_gantry>Built by experimental factory')
    end
    if TFS(CATs,'BUILTBY','WALL') then
        table.insert(bp.Display.Abilities,'<LOC ability_rnd_wall>Built on wall')
    end
end

function TableFindSubstrings(table, string1, string2)
    for i, cat in table do
        if string.find(cat,string1) and string.find(cat,string2 or string1) then
            return i
        end
    end
end

--Making unique mesh blueprints was unessessary, but I haven't bothered uncoupling the essential part of this.
function RNDGiveUniqueMeshBlueprints(all_bps, newid, ref)
    local bp = all_bps[newid]
    local refdisp = ref.Display or {}
    for i, mesh in {'BuildMeshBlueprint', 'MeshBlueprint'} do
        local refid = refdisp[mesh]
        local ob = rawget(_G, 'original_blueprints')
        local meshbp = ob and ob.Mesh and ob.Mesh[refid]
        if meshbp then
            local dupebp = table.deepcopy(meshbp)
            dupebp.BlueprintId = refid .. 'rnd'
            bp.Display[mesh] = dupebp.BlueprintId
            MeshBlueprint(dupebp)
        end
    end
    bp.Display.Mesh = {
        BlueprintId = bp.Display.MeshBlueprint,
        IconFadeInZoom = 130,
        Source = (refdisp.Mesh and refdisp.Mesh.Source) or bp.Source,
    }
end

--This isn't nessessary for its original purpose, but it doesn't hurt to keep it around
--It's also a mess for cleanup, since it leaves table floating nowhere. Possible memory leak?
function CleanupDuplicateArrayKeys(array)
    local original = array
    local new = {}
    for i, v in array do
        if v and not table.find(new, v) then
            table.insert(new, v)
        end
    end
    return new
end

function CategoryArrayRemoveTierN(all_bps, table)
    if type(table) == "table" and table[1] and TableFindSubstrings(table, 'BUILTBY', 'TIER') then
        for i, cat in table do
            if string.find(cat, 'BUILTBY') and string.find(cat, 'TIER') then
                -- Keep factory/engineer tier build categories intact for TSK research flow.
                -- Only neutralize legacy COMMAND-tier categories.
                if not string.find(cat, 'FACTORY') and not string.find(cat, 'ENGINEER') then
                    DumpOldBuiltByCategories(all_bps, cat)
                    table[i] = string.gsub(cat, "TIER%d", "")
                end
            end
        end
    end
end

function DumpOldBuiltByCategories(all_bps, cat)
    --This dumping of old categories is so that they remain valid categories, but categories that do nothing when other mods affect and reference them.
    if not all_bps.zzz6969 then all_bps.zzz6969 = {BlueprintId = 'zzz6969',Categories = {'NOTHINGIMPORTANT'}} end
    if all_bps.zzz6969 and not table.find(all_bps.zzz6969.Categories, cat) then
        table.insert(all_bps.zzz6969.Categories, cat)
    end
end


end

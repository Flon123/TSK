-- =====================================================================
-- Research Mode v74: ABILITIES engine (sim side).
--  * SUPPORT actives: strikes/summons/area effects with SIM-SIDE
--    cooldowns (cd state syncs to the UI; the AI fires them by rules).
--  * ABILITY passives: veteran auras + event hooks (vampirism, crits,
--    last stand...) driven from Unit.lua OnDamage/OnKilled wrappers.
-- Owner rule 24.10: every TARGETED ability fires only where the
-- player has vision (own unit/structure intel around the point).
-- Patterns lifted from Research FAF / CSK (caster unit + Issue*).
-- FA Lua 5.0: no %, no #; loop vars are copied before closures.
-- =====================================================================

local Buff    = import('/lua/sim/Buff.lua')
local AIUtils = import('/lua/ai/aiutilities.lua')

AB = {}   -- module-global surface (FAF import sandbox convention)

local DATA = import('/mods/tsk/data/researches.lua')
local RST  = nil   -- AB.Bind: shared state bag from control.lua

local SEEN = {}
local function Warn(key, msg)
    if SEEN[key] then return end
    SEEN[key] = true
    LOG('Research Mode AB: ' .. msg)
end

local function Ctx()
    return rawget(_G, 'RSR_Control')
end

-- ---------------------------------------------------------------------
-- temporary BuffBlueprints (Buff.lua Mult is the ADDED fraction:
-- 0.30 = +30%; negative values slow). Duration per registration.
-- ---------------------------------------------------------------------
local function RegBuff(name, stat, add, mult, dur)
    if Buff.Buffs[name] then return end
    local affects = {}
    affects[stat] = { Add = add or 0, Mult = mult or 0 }
    -- v87.9 (owner report: "Регенерация перестаёт работать после
    -- нескольких аур", "Строительство перебивает баф БП"): один общий
    -- BuffType 'RMSupport' + Stacks=REPLACE заставляли движок СНИМАТЬ
    -- все баффы того же типа при каждом новом аурном баффе. Теперь
    -- тип уникален на имя и стакается всегда
    BuffBlueprint {
        Name = name, DisplayName = name,
        BuffType = 'RM_' .. tostring(name),
        Stacks = 'ALWAYS', Duration = dur or 3, Affects = affects,
    }
end

local function NamedMult(base, stat, mult, dur)
    -- mult here is the FINAL fraction applied (0.3 = +30%, -0.2 = -20%)
    local name = base .. '_' .. tostring(math.floor((mult or 0) * 100
        + (mult >= 0 and 0.5 or -0.5)))
    RegBuff(name, stat, nil, mult, dur)
    return name
end

-- ---------------------------------------------------------------------
-- small helpers
-- ---------------------------------------------------------------------
local function Now() return GetGameTimeSeconds() end

local function Level(army, id)
    local M = Ctx()
    if M and M.GetLevel then return M.GetLevel(army, id) or 0 end
    return 0
end

local function TierOpen(army, tier)
    local M = Ctx()
    if M and M.TierOpen then return M.TierOpen(army, tier) end
    return true
end

local function Brain(army)
    return ArmyBrains[army]
end

local function AtLevel(v, lvl)
    if v == nil then return nil end
    if type(v) == 'table' then
        local i = lvl
        if i > table.getn(v) then i = table.getn(v) end
        return v[i]
    end
    return v
end

local function FoesAround(army, pos, radius, cat)
    -- enemy units near pos as this army sees them on intel
    local brain = Brain(army)
    if brain == nil then return {} end
    local out = {}
    pcall(function()
        out = brain:GetUnitsAroundPoint(cat or categories.ALLUNITS,
            pos, radius, 'Enemy') or {}
    end)
    return out
end

local function OwnAround(army, pos, radius, cat)
    local brain = Brain(army)
    if brain == nil then return {} end
    local out = {}
    pcall(function()
        out = AIUtils.GetOwnUnitsAroundPoint(brain, cat
            or categories.ALLUNITS, pos, radius) or {}
    end)
    return out
end

-- owner rule 24.10: the army must SEE the point (own intel radius)
local function CanSee(army, pos)
    local units = OwnAround(army, pos, 60, categories.ALLUNITS)
    for k, u in units do
        if u ~= nil and not u:IsDead() then
            local up = u:GetPosition()
            if up ~= nil then
                local dx = up[1] - pos[1]
                local dz = up[3] - pos[3]
                local d2 = dx * dx + dz * dz
                local r = 0
                pcall(function()
                    local bp = u:GetBlueprint()
                    if bp ~= nil and bp.Intel ~= nil then
                        if bp.Intel.VisionRadius ~= nil then
                            r = bp.Intel.VisionRadius end
                        if bp.Intel.OmniRadius ~= nil
                           and bp.Intel.OmniRadius > r then
                            r = bp.Intel.OmniRadius end
                        if bp.Intel.RadarRadius ~= nil
                           and bp.Intel.RadarRadius > r then
                            r = bp.Intel.RadarRadius end
                        if bp.Intel.SonarRadius ~= nil
                           and bp.Intel.SonarRadius > r then
                            r = bp.Intel.SonarRadius end
                    end
                end)
                if r > 1 and d2 <= r * r then return true end
            end
        end
    end
    return false
end

-- dynamic unit-id pick from blueprints (NO hardcoded ids): faction +
-- category filter, cheapest-first, a few ids for variety.
-- v87.5 (owner order 28.10): the pool = random VANILLA units of the
-- tier + RESEARCHED mod units of the same tier; the tier follows the
-- ABILITY LEVEL (L1->T1, L2->T2, L3->T3), not the army tech tier.
local VANILLA_IDS = nil
local function IsVanilla(id)
    if VANILLA_IDS == nil then
        local ok, v = pcall(function()
            return import('/mods/tsk/data/vanillaids.lua').VANILLA_IDS
        end)
        VANILLA_IDS = (ok and v) or {}
    end
    return VANILLA_IDS[id] == true
        or VANILLA_IDS[string.lower(id)] == true
end

local function TierCatForLvl(lvl)
    if lvl == nil then return nil end
    if lvl >= 3 then return 'TECH3' end
    if lvl == 2 then return 'TECH2' end
    return 'TECH1'
end

local function PickBps(army, want, maxN, lvl)
    local brain = Brain(army)
    if brain == nil then return {} end
    -- v87.4 (owner live test 28.10): engine GetFactionIndex() is
    -- 1-BASED with order UEF, Aeon, Cybran, Seraphim (vanilla
    -- aibuildstructures.lua FactionIndexToName). The old "+1" lookup
    -- with a wrong order handed a UEF player Cybran units.
    local FAC = { 'UEF', 'Aeon', 'Cybran', 'Seraphim' }
    local fac = nil
    pcall(function()
        fac = FAC[brain:GetFactionIndex()] or FAC[1]
    end)
    if fac == nil then return {} end
    -- v87.5: tier by ability level (falls back to no tier filter)
    local lvlCat = TierCatForLvl(lvl)
    local want2 = want
    if lvlCat ~= nil then
        want2 = {}
        for i = 1, table.getn(want) do
            table.insert(want2, want[i])
        end
        table.insert(want2, lvlCat)
    end
    local out = {}
    for id, bp in __blueprints do
        if type(id) == 'string' and bp ~= nil and bp.General ~= nil
           and bp.Categories ~= nil and bp.Economy ~= nil
           and bp.General.FactionName == fac
           and bp.Economy.BuildCostMass ~= nil
           and bp.Economy.BuildCostMass > 20 then
            -- v87.5: mod units join the pool only when researched
            if IsVanilla(id) or Level(army, 'U_' .. id) >= 1 then
            local cats = bp.Categories
            local ok = true
            for i = 1, table.getn(want2) do
                if table.find(cats, want2[i]) == nil then
                    ok = false
                    break
                end
            end
            if ok and table.find(cats, 'UNSELECTABLE') == nil
               and table.find(cats, 'BUILTBYQUANTUMGATE') == nil then
                table.insert(out, { id = id, m = bp.Economy.BuildCostMass })
            end
            end
            if table.getn(out) > 220 then break end
        end
    end
    table.sort(out, function(a, b) return a.m < b.m end)
    -- v87.4 (owner live test 28.10): random pick from the cheapest
    -- 2x N so casts don't always summon the same three cheapest units
    local want = maxN or 3
    local band = {}
    local i = 1
    while table.getn(band) < want * 2 and i <= table.getn(out) do
        table.insert(band, out[i].id)
        i = i + 1
    end
    local res = {}
    while table.getn(res) < want and table.getn(band) > 0 do
        local k = Random(1, table.getn(band))
        table.insert(res, band[k])
        table.remove(band, k)
    end
    return res
end

local function ArmyTier(army)
    if Level(army, 'tier3') >= 1 then return 3 end
    if Level(army, 'tier2') >= 1 then return 2 end
    return 1
end

local function SpawnUnit(id, army, pos, layer)
    SetIgnoreArmyUnitCap(army, true)
    local u = nil
    pcall(function()
        u = CreateUnit(id, army, pos[1], pos[2], pos[3], 0, 0, 0, 1,
            layer or 'Land')
    end)
    SetIgnoreArmyUnitCap(army, false)
    if u ~= nil then pcall(function() u:PlayTeleportInEffects() end) end
    return u
end

local function TimedDestroy(u, sec)
    ForkThread(function()
        WaitSeconds(sec)
        if u ~= nil and not u:IsDead() then u:Destroy() end
    end)
end

local function AcuOf(army)
    local brain = Brain(army)
    if brain == nil then return nil end
    local acu = nil
    pcall(function()
        local list = brain:GetListOfUnits(categories.COMMAND, true)
        if table.getn(list) > 0 then acu = list[1] end
    end)
    return acu
end

-- ---------------------------------------------------------------------
-- cooldowns (SIM side - the UI and the AI both read them)
-- ---------------------------------------------------------------------
local CDS = {}
local LAST_ERR = {}

local function CdReady(army, id)
    if CDS[army] == nil then return true end
    local r = CDS[army][id]
    if r == nil then return true end
    return Now() >= r
end

local function SetCd(army, id, cd)
    if CDS[army] == nil then CDS[army] = {} end
    CDS[army][id] = Now() + (cd or 60)
end

function AB.Cds(army)
    local out = {}
    if CDS[army] ~= nil then
        for id, r in CDS[army] do
            local left = r - Now()
            if left > 0 then out[id] = math.floor(left + 0.5) end
        end
    end
    return out
end

function AB.Err(army)
    local e = LAST_ERR[army]
    if e == nil then return nil end
    if Now() - e.at > 4 then return nil end
    return e.msg
end

-- v85 (owner edit 27.10): Жатва душ - boosts the standing RP-from-mass
-- income by 10/25/50% (read by control.lua OnUnitKilled)
function AB.RpMassMult(army)
    local def = DATA.INDEX['ab_soulharvest']
    if def == nil or def.pass == nil then return 1 end
    local lvl = Level(army, 'ab_soulharvest')
    if lvl < 1 then return 1 end
    return 1 + AtLevel(def.pass.rpMult or { 0.10, 0.25, 0.50 }, lvl)
end

local function Fail(army, msg)
    LAST_ERR[army] = { msg = msg, at = Now() }
end

-- ---------------------------------------------------------------------
-- casters (Research FAF pattern: hidden air carrier + Issue*)
-- ---------------------------------------------------------------------
-- v90.2 (owner live test 29.10: IssueTactical NEVER fires, even for
-- vanilla TML - engine limitation confirmed headless AND live).
-- Replacement: direct projectile rain (blackhole pattern). Spawn
-- TIFTacticalShell projectiles at altitude above each scatter point;
-- they arc down and detonate on impact. Same visual as a real
-- tactical volley, actually works.
local function FireTacVolley(army, pos, n, scatter, step)
    -- v90.2 (owner live test: IssueTactical and CreateProjectile
    -- both dead; the PROVEN pattern is field_assault's spawn +
    -- IssueAttack + TimedDestroy). Spawn mobile artillery in
    -- a ring, have them all fire at the target, clean up.
    local gunIds = { 'uel0304', 'url0304', 'ual0304', 'xsl0304' }
    local brain = Brain(army)
    local fac = 1
    if brain then
        pcall(function()
            local FAC_NAMES = { 'UEF', 'Aeon', 'Cybran', 'Seraphim' }
            fac = FAC_NAMES[brain:GetFactionIndex()] or 'UEF'
        end)
    end
    local gunId = gunIds[1]
    pcall(function()
        local idx = ({ UEF = 1, Aeon = 2, Cybran = 3,
                       Seraphim = 4 })[fac] or 1
        gunId = gunIds[idx]
    end)
    local guns = {}
    local ringR = 25
    local gunN = math.min(n, 6)
    SetIgnoreArmyUnitCap(army, true)
    for i = 1, gunN do
        local _i = i
        local ang = (_i - 1) * (2 * math.pi / gunN)
        local u = nil
        pcall(function()
            u = CreateUnitHPR(gunId, army,
                pos[1] + math.sin(ang) * ringR,
                GetSurfaceHeight(pos[1], pos[3]),
                pos[3] + math.cos(ang) * ringR,
                ang + math.pi, 0, 0)
        end)
        if u then
            pcall(function()
                u:SetUnSelectable(true)
            end)
            table.insert(guns, u)
        end
    end
    SetIgnoreArmyUnitCap(army, false)
    if table.getn(guns) == 0 then return end
    -- each gun fires at the scatter point (this is the field_assault
    -- IssueAttack pattern which the owner confirmed working)
    ForkThread(function()
        WaitSeconds(1)
        pcall(function()
            IssueAttack(guns, {
                pos[1] + Random(-scatter, scatter), 0,
                pos[3] + Random(-scatter, scatter) })
            IssueAggressiveMove(guns, pos[1], 0, pos[3])
        end)
        -- let them fire for the volley duration, then clean up
        WaitSeconds(math.max(15, n * (step or 0.5)))
        for _i, u in guns do
            pcall(function() u:Destroy() end)
        end
    end)
end

local function FireNuke(army, pos, casterId)
    -- v87.6 (ResearchFAF CreateNukeStrike): launch altitude 160+ so a
    -- single SMD salvo CAN intercept - the strike stays fair.
    -- v90: the launch follows the WORKING donor pattern (vanilla
    -- platoon.lua NukeAttack): the silo ammo needs a tick to commit,
    -- so wait for GetNukeSiloAmmoCount() >= 1 BEFORE IssueNuke - an
    -- instant IssueNuke silently drops the order
    local ele = 160 + Random(-20, -10)
    SetIgnoreArmyUnitCap(army, true)
    local nuke = nil
    pcall(function()
        nuke = CreateUnit(casterId, army,
            pos[1] + Random(-5, 5), ele, pos[3] + Random(-5, 5),
            0, 0, 0, 1, 'Air')
    end)
    SetIgnoreArmyUnitCap(army, false)
    if nuke == nil then return end
    pcall(function()
        nuke:SetElevation(ele)
        nuke:HideBone(0, true)
        nuke:SetUnSelectable(true)
        nuke:AddCommandCap('RULEUCC_Nuke')
        nuke:GiveNukeSiloAmmo(1)
    end)
    ForkThread(function()
        local waits = 0
        local ammo = 0
        while waits < 20 do
            pcall(function()
                ammo = nuke:GetNukeSiloAmmoCount() or 0
            end)
            if ammo >= 1 then break end
            WaitSeconds(0.5)
            waits = waits + 1
        end
        pcall(function()
            IssueNuke({ nuke }, { pos[1], 0, pos[3] })
            local voice = Sound { Bank = 'XGG',
                Cue = 'Computer_Computer_MissileLaunch_01351' }
            ArmyBrains[army]:NuclearLaunchDetected(voice)
        end)
    end)
    TimedDestroy(nuke, 30)
end

-- ---------------------------------------------------------------------
-- ACTIVES: executors
-- ---------------------------------------------------------------------
local function ExStrike(army, spec, pos, lvl)
    FireTacVolley(army, pos, AtLevel(spec.n, lvl), spec.scatter or 6, 0.15)
end

local function ExNuke(army, spec, pos, lvl)
    local ids = spec.casters or { 'rmnuke01' }
    local id = ids[1]
    if lvl > 1 and ids[2] ~= nil then id = ids[2] end
    local n = AtLevel(spec.n or 1, lvl) or 1
    -- v85 (owner edit 27.10): a "nuke" whose caster is the tactical
    -- carrier is a PRECISE volley, not a nuke (sup_tac L1)
    if id == 'rmstrike01' then
        FireTacVolley(army, pos, n, AtLevel(spec.scatter or 3, lvl) or 3,
            0.2)
        return
    end
    for i = 1, n do
        local _i = i
        local p = pos
        local sc = AtLevel(spec.scatter or 0, lvl) or 0
        if sc > 0 and n > 1 then
            p = { pos[1] + Random(-sc, sc), 0, pos[3] + Random(-sc, sc) }
        end
        ForkThread(function()
            if _i > 1 then WaitSeconds(0.4 * (_i - 1)) end
            FireNuke(army, p, id)
        end)
    end
end

local function ExLaser(army, spec, pos, lvl)
    local acu = AcuOf(army)
    local dx, dz = 0, 1
    if acu ~= nil then
        local ap = acu:GetPosition()
        local len = math.sqrt((pos[1] - ap[1]) ^ 2 + (pos[3] - ap[3]) ^ 2)
        if len > 1 then
            dx = (pos[1] - ap[1]) / len
            dz = (pos[3] - ap[3]) / len
        end
    end
    local n = AtLevel(spec.points, lvl) or 6
    local step = (spec.len or 30) / n
    ForkThread(function()
        for i = 1, n do
            local _i = i
            local p = { pos[1] + dx * (_i - 1) * step, 0,
                        pos[3] + dz * (_i - 1) * step }
            FireTacVolley(army, p, 2, 2, 0)
            WaitSeconds(0.3)
        end
    end)
end

local function ExAirraid(army, spec, pos, lvl)
    local n = AtLevel(spec.n, lvl) or 3
    -- v87.5: tier + researched-mod gate live inside PickBps
    local ids = PickBps(army, { 'AIR', 'BOMBER', 'MOBILE' }, 2, lvl)
    if table.getn(ids) == 0 then
        ids = PickBps(army, { 'AIR', 'MOBILE' }, 2, 2)
    end
    if table.getn(ids) == 0 then
        ids = PickBps(army, { 'AIR', 'MOBILE' }, 2, 1)
    end
    if table.getn(ids) == 0 then Fail(army, 'summon_no_units') return end
    for i = 1, n do
        local idx = 1 + (i - 1) - math.floor((i - 1)
            / table.getn(ids)) * table.getn(ids)
        local p = { pos[1] + Random(-20, 20), 0, pos[3] + Random(-20, 20) }
        local u = SpawnUnit(ids[idx], army, p, 'Air')
        if u ~= nil then
            -- v90.1 (owner test: bombers spawn but do not bomb):
            -- attack-GROUND the picked point so the carpet actually
            -- drops; aggressive move only made them fly over
            local okA = pcall(function()
                IssueAttack({ u }, p)
            end)
            if not okA then
                pcall(function()
                    IssueAggressiveMove({ u }, pos)
                end)
            end
            TimedDestroy(u, spec.life or 90)
        end
    end
end

local function ExEmp(army, spec, pos, lvl)
    local radius = AtLevel(spec.radius, lvl) or 20
    local dur = AtLevel(spec.dur, lvl) or 8
    local hit = 0
    local foes = FoesAround(army, pos, radius, categories.ALLUNITS)
    for k, u in foes do
        if u ~= nil and not u:IsDead() and u.MyShield ~= nil then
            local bp = nil
            pcall(function()
                bp = u.Blueprint.Defense.Shield
                u:DestroyShield()
            end)
            ForkThread(function()
                WaitSeconds(dur)
                pcall(function() u:CreateShield(bp) end)
            end)
            hit = hit + 1
        end
    end
    if hit == 0 then Fail(army, 'emp_no_shields') end
end

-- v90.1 (owner test 29.10: бронеколонна must summon МИНИЭКСЫ, not
-- vanilla tanks): the pool = the army's RESEARCHED mod units that
-- are land mobile. No vanilla fallback - no mini-exps researched
-- means the ability refuses (Fail), exactly what the owner wants.
local function PickModUnits(army, maxN, lvl)
    local out = {}
    local M = Ctx()
    local modIds = nil
    if M and M.ModIds then modIds = M.ModIds() end
    if modIds == nil then return out end
    local lvlCat = TierCatForLvl(lvl)
    for i = 1, table.getn(modIds) do
        local id = modIds[i]
        local bp = __blueprints[id]
        if bp ~= nil and bp.Categories ~= nil
           and table.find(bp.Categories, 'LAND') ~= nil
           and table.find(bp.Categories, 'MOBILE') ~= nil
           and (lvlCat == nil
                or table.find(bp.Categories, lvlCat) ~= nil)
           -- v90.2: unresearched mod units are restricted and the
           -- engine destroys them at spawn (live catch 29.10)
           and (Level(army, 'U_' .. id) >= 1
                or IsVanilla(id)) then
            table.insert(out, id)
            if maxN > 0 and table.getn(out) >= maxN then break end
        end
    end
    return out
end

local function BuildPicks(army, lvl)
    -- v87.5 (owner order 28.10): the tier follows the ABILITY level,
    -- the pool = random vanilla + researched mod units of that tier
    return {
        army   = PickBps(army, { 'LAND', 'MOBILE' }, 3, lvl),
        eng    = PickBps(army, { 'ENGINEER', 'MOBILE' }, 2, lvl),
        turret = PickBps(army, { 'STRUCTURE', 'DIRECTFIRE' }, 2, lvl),
        tank   = PickBps(army, { 'LAND', 'MOBILE' }, 2, 3),
        int    = PickBps(army, { 'AIR', 'MOBILE', 'ANTIAIR' }, 2, lvl),
        ship   = PickBps(army, { 'NAVY', 'MOBILE' }, 2, lvl),
        tmd    = PickBps(army, { 'STRUCTURE', 'ANTIMISSILE' }, 2, 2),
        miniexp = PickModUnits(army, 3, lvl),
    }
end

local function ExSummon(army, spec, pos, lvl)
    local pool = BuildPicks(army, lvl)[spec.pick] or {}
    if table.getn(pool) == 0 then
        Fail(army, 'summon_no_units')
        return
    end
    local n = AtLevel(spec.n, lvl) or 4
    for i = 1, n do
        local idx = 1 + (i - 1) - math.floor((i - 1)
            / table.getn(pool)) * table.getn(pool)
        local p = { pos[1] + Random(-6, 6), 0, pos[3] + Random(-6, 6) }
        local u = SpawnUnit(pool[idx], army, p, 'Land')
        if u ~= nil and spec.life ~= nil then TimedDestroy(u, spec.life) end
    end
    -- v85 (owner edit 27.10): Отряд подмоги L2/L3 also drops mini-exps
    -- (mod units) next to the summoned corps
    if spec.merc ~= nil then
        local mn = AtLevel(spec.merc, lvl) or 0
        if mn > 0 then
            local M = Ctx()
            local modIds = nil
            if M and M.ModIds then modIds = M.ModIds() end
            if modIds ~= nil and table.getn(modIds) > 0 then
                for i = 1, mn do
                    local p = { pos[1] + Random(-8, 8), 0,
                                pos[3] + Random(-8, 8) }
                    SpawnUnit(modIds[Random(1, table.getn(modIds))],
                        army, p, 'Land')
                end
            end
        end
    end
end

local function ExMerc(army, spec, pos, lvl)
    local M = Ctx()
    local modIds = nil
    if M and M.ModIds then modIds = M.ModIds() end
    if modIds == nil or table.getn(modIds) == 0 then
        Fail(army, 'merc_none')
        return
    end
    local n = AtLevel(spec.n, lvl) or 1
    for i = 1, n do
        local p = { pos[1] + Random(-5, 5), 0, pos[3] + Random(-5, 5) }
        SpawnUnit(modIds[Random(1, table.getn(modIds))], army, p, 'Land')
    end
end

local function SpawnEye(army, pos, life, elevation)
    SetIgnoreArmyUnitCap(army, true)
    local u = nil
    pcall(function()
        u = CreateUnit('rmeye01', army, pos[1], elevation or 40, pos[3],
            0, 0, 0, 1, 'Air')
    end)
    SetIgnoreArmyUnitCap(army, false)
    if u ~= nil then
        pcall(function()
            u:HideBone(0, true)
            u:SetUnSelectable(true)
        end)
        TimedDestroy(u, life)
    end
    return u
end

local function ExEye(army, spec, pos, lvl)
    SpawnEye(army, pos, AtLevel(spec.dur, lvl) or 15, 40)
end

local function ExReveal(army, spec, pos, lvl)
    local dur = AtLevel(spec.dur, lvl) or 15
    SpawnEye(army, { pos[1] - 20, 0, pos[3] - 15 }, dur, 45)
    SpawnEye(army, { pos[1] + 20, 0, pos[3] - 15 }, dur, 45)
    SpawnEye(army, { pos[1], 0, pos[3] + 22 }, dur, 45)
end

local function ExSpy(army, spec, pos, lvl)
    -- eyes over enemy units this army can already see: live intel
    local acu = AcuOf(army)
    if acu == nil then return end
    local ap = acu:GetPosition()
    local n = 0
    for _, armyB in ArmyBrains do
        local idx = armyB:GetArmyIndex()
        if idx ~= army and IsEnemy(army, idx) then
            pcall(function()
                local list = armyB:GetListOfUnits(categories.MOBILE, true)
                for i = 9, table.getn(list), 9 do
                    if n >= 8 then break end
                    local u = list[i]
                    if u ~= nil and not u:IsDead() then
                        local up = u:GetPosition()
                        -- only over already-seen areas (fair play)
                        local seen = OwnAround(army, up, 40,
                            categories.ALLUNITS)
                        if table.getn(seen) > 0 then
                            SpawnEye(army, up, spec.dur or 60, 35)
                            n = n + 1
                        end
                    end
                end
            end)
        end
    end
end

local function ExBlips(army, spec, pos, lvl)
    local n = AtLevel(spec.n, lvl) or 3
    for i = 1, n do
        SpawnEye(army, { pos[1] + Random(-10, 10), 0,
                         pos[3] + Random(-10, 10) }, spec.life or 30, 30)
    end
end

local function ExStealthField(army, spec, pos, lvl)
    local radius = AtLevel(spec.radius, lvl) or 25
    local dur = AtLevel(spec.dur, lvl) or 20
    local units = OwnAround(army, pos, radius, categories.MOBILE)
    for k, u in units do
        if u ~= nil and not u:IsDead() then
            pcall(function() u:SetStealthOn() end)
            ForkThread(function()
                WaitSeconds(dur)
                pcall(function() u:SetStealthOff() end)
            end)
        end
    end
end

-- forward declaration: ExHealPct (next) attaches the ping while the helper
-- itself is defined further down - as a bare global that call was a
-- nil-global error eaten by its pcall (the heal worked, the ping never came)
local AttachRepairPing

-- v85 (owner edit 27.10): Ремонт-импульс - +5% max HP/s to own units
-- in radius for `dur` seconds (percent heal, not the flat RMHeal)
local function ExHealPct(army, spec, pos, lvl)
    local radius = AtLevel(spec.radius, lvl) or 25
    local dur = AtLevel(spec.dur, lvl) or 5
    local pct = spec.pct or 0.05
    local units = OwnAround(army, pos, radius,
        categories.MOBILE + categories.STRUCTURE)
    local marked = {}
    for k, u in units do
        if u ~= nil and not u:IsDead() then
            table.insert(marked, u)
        end
    end
    if table.getn(marked) == 0 then
        Fail(army, 'no_units')
        return
    end
    ForkThread(function()
        local ticks = math.floor(dur / 2 + 0.5)
        for i = 1, ticks do
            WaitSeconds(2)
            for k, u in marked do
                if u ~= nil and not u:IsDead() then
                    pcall(function()
                        local heal = math.floor(u:GetMaxHealth() * pct * 2)
                        if heal > 0 then
                            u:AdjustHealth(u, heal)
                            AttachRepairPing(u)
                        end
                    end)
                end
            end
        end
    end)
end

-- v85 (owner edit 27.10): Форсаж-приказ / Боевой стимулятор - a stat
-- multiplier in the area for `dur` seconds (dynamic buff name carries
-- the duration, so per-level durs coexist)
local function ExAreaStat(army, spec, pos, lvl)
    local radius = AtLevel(spec.radius, lvl) or 25
    local dur = AtLevel(spec.dur, lvl) or 15
    local name = 'RMArea_' .. tostring(spec.stat) .. '_'
        .. tostring(math.floor((spec.mult or 0.3) * 100 + 0.5)) .. '_'
        .. tostring(dur)
    RegBuff(name, spec.stat or 'MoveMult', nil, spec.mult or 0.30, dur)
    local units = OwnAround(army, pos, radius, categories.MOBILE)
    for k, u in units do
        if u ~= nil and not u:IsDead() then
            pcall(function() Buff.ApplyBuff(u, name) end)
        end
    end
end

local function ExAreaBuff(army, spec, pos, lvl)
    local radius = AtLevel(spec.radius, lvl) or 20
    local units = OwnAround(army, pos, radius,
        categories.MOBILE + categories.STRUCTURE)
    for k, u in units do
        if u ~= nil and not u:IsDead() then
            pcall(function() Buff.ApplyBuff(u, spec.buff) end)
        end
    end
end

local function ExSmoke(army, spec, pos, lvl)
    if RST == nil then return end
    table.insert(RST.smoke, {
        army = army, x = pos[1], z = pos[3],
        r = AtLevel(spec.radius, lvl) or 12,
        mult = AtLevel(spec.mult, lvl) or 0.75,
        untilT = Now() + (spec.dur or 15),
    })
end

local function ExShields(army, spec, pos, lvl)
    local radius = AtLevel(spec.radius, lvl) or 25
    local units = OwnAround(army, pos, radius, categories.ALLUNITS)
    for k, u in units do
        if u ~= nil and not u:IsDead() then
            pcall(function()
                if u.MyShield ~= nil then
                    local bp = u.Blueprint.Defense.Shield
                    u:DestroyShield()
                    u:CreateShield(bp)
                end
            end)
        end
    end
end

local function ExEvac(army, spec, pos, lvl)
    local acu = AcuOf(army)
    if acu == nil then return end
    pcall(function()
        local sp = Brain(army):GetArmyStartPos()
        Warp(acu, sp)
        acu:PlayTeleportInEffects()
    end)
end

local function ExAcuBuff(army, spec, pos, lvl)
    local acu = AcuOf(army)
    if acu == nil then return end
    pcall(function()
        -- v85 (owner edit 27.10): duration per level, no HP cost at L1
        local dur = AtLevel(spec.dur, lvl) or 30
        local spd = 'RMOD_Spd_' .. tostring(dur)
        local rof = 'RMOD_Rof_' .. tostring(dur)
        RegBuff(spd, 'MoveMult', nil, 0.40, dur)
        RegBuff(rof, 'RateOfFire', nil, 0.40, dur)
        Buff.ApplyBuff(acu, spd)
        Buff.ApplyBuff(acu, rof)
        local hpCost = spec.hpCost
        if type(hpCost) == 'table' then hpCost = AtLevel(hpCost, lvl) end
        if hpCost ~= nil and hpCost > 0 then
            ForkThread(function()
                WaitSeconds(dur)
                if acu ~= nil and not acu:IsDead() then
                    pcall(function()
                        acu:AdjustHealth(acu, -math.floor(acu:GetMaxHealth()
                            * hpCost))
                    end)
                end
            end)
        end
    end)
end

local function ExTmd(army, spec, pos, lvl)
    local pool = BuildPicks(army).tmd
    if table.getn(pool) == 0 then
        Fail(army, 'tmd_none')
        return
    end
    local n = AtLevel(spec.n, lvl) or 2
    for i = 1, n do
        local a = (i - 1) * 2.4
        local p = { pos[1] + math.sin(a) * 6, 0, pos[3] + math.cos(a) * 6 }
        local u = SpawnUnit(pool[1], army, p, 'Land')
        if u ~= nil then TimedDestroy(u, spec.dur or 30) end
    end
end

-- v87.6 (ResearchFAF TeleportUnitsInRange): warp every own mobile
-- unit around the cast point to the point with teleport effects
local function ExTeleport(army, spec, pos, lvl)
    local radius = AtLevel(spec.radius, lvl) or 20
    local own = OwnAround(army, pos, radius, categories.MOBILE)
    local n = 0
    for _, u in own do
        if u ~= nil and not u:IsDead() then
            pcall(function()
                Warp(u, pos)
                u:PlayTeleportInEffects()
            end)
            n = n + 1
        end
    end
    if n == 0 then Fail(army, 'teleport_no_units') end
end

-- v87.6 (ResearchFAF FieldAbilityControl): a visible repair ping over
-- each damaged unit while the heal support ticks (forward-declared above)
AttachRepairPing = function(u)
    pcall(function()
        local Entity = import('/lua/sim/Entity.lua').Entity
        local pingSpec = { Owner = u, Location = u:GetPosition(0) }
        local ping = Entity(pingSpec)
        Warp(ping, u:GetPosition(0))
        ping:AttachBoneTo(-1, u, 0)
        ping:SetMesh('/mods/tsk/units/repair/Regen_Repair_mesh')
        ping:SetVizToFocusPlayer('Always')
        ping:SetVizToEnemies('Always')
        ping:SetVizToAllies('Always')
        ping:SetVizToNeutrals('Always')
        ForkThread(function()
            WaitSeconds(2)
            ping:Destroy()
        end)
    end)
end

-- v87.7 (RF CreateUEFBlackHoleStrike): поле микро-чёрных-дыр -
-- 8x8 решётка логотипом УЕФ, каждая дыра живёт 30 с и пожирает
-- наземных врагов; армия - параметром (у RF GetFocusArmy = десинк)
local function ExBlackhole(army, spec, pos, lvl)
    -- v90.3 (owner: "didn't see it" - the XEA0004 was hidden and
    -- DamageArea has no visual). Visible approach: keep the XEA0004
    -- VISIBLE as the sphere, apply expanding damage rings, spawn
    -- dying cheap units at the ring edge for visible explosions.
    local life = AtLevel(spec.life, lvl) or 20
    local r = AtLevel(spec.radius or { 20, 25, 30 }, lvl) or 20
    local brain = Brain(army)
    if brain == nil then return end
    local instigator = nil
    pcall(function()
        instigator = brain:GetCommander()
    end)
    ForkThread(function()
        -- VISIBLE sphere at the center
        local vis = nil
        SetIgnoreArmyUnitCap(army, true)
        pcall(function()
            vis = CreateUnitHPR('xea0004', army, pos[1],
                GetSurfaceHeight(pos[1], pos[3]), pos[3], 0, 0, 0)
        end)
        SetIgnoreArmyUnitCap(army, false)
        if vis then
            pcall(function()
                vis:SetUnSelectable(true)
                vis:SetCanTakeDamage(false)
            end)
        end
        -- expanding damage + visible explosion ring
        for tick = 1, life do
            WaitSeconds(1)
            local curR = r * (tick / life)
            -- damage ring
            pcall(function()
                DamageArea(instigator, pos, curR,
                    200 + 400 * (tick / life), 'Normal', true, false)
            end)
            -- visible boom: spawn a cheap unit at ring edge and kill
            -- it (unit death = explosion visual)
            pcall(function()
                local ang = Random(0, 628) / 100
                local boom = CreateUnitHPR('uel0101', army,
                    pos[1] + math.sin(ang) * curR, 0,
                    pos[3] + math.cos(ang) * curR, 0, 0, 0)
                if boom then
                    boom:SetHealth(boom, 1)
                    boom:Kill()
                end
            end)
        end
        -- final pulse: massive damage in full radius
        pcall(function()
            DamageArea(instigator, pos, r, 5000, 'Normal',
                true, false)
        end)
        if vis then
            pcall(function() vis:Destroy() end)
        end
    end)
end

-- v87.7 (RF AnalyzeEnemyNukes + AnalyzeEnemyGameEnders): разведка -
-- пинги на все ВИДИМЫЕ пусковые шахты и гейм-эндеры врагов на 10 с;
-- армия - параметром
local function ExScan(army, spec, pos, lvl)
    local brain = Brain(army)
    if brain == nil then return end
    local dur = AtLevel(spec.dur, lvl) or 10
    local startX, startZ = brain:GetArmyStartPos()
    local range = 1024
    pcall(function()
        range = math.floor(math.max(GetMapSize()) * math.sqrt(2))
    end)
    local function pingAt(u)
        pcall(function()
            local Entity = import('/lua/sim/Entity.lua').Entity
            local cp = u:GetPosition()
            local ping = Entity({ Owner = army, Location = cp })
            Warp(ping, Vector(cp[1], cp[2], cp[3]))
            ping:SetVizToFocusPlayer('Always')
            ping:SetVizToEnemies('Always')
            ping:SetVizToAllies('Always')
            ping:SetVizToNeutrals('Always')
            ping:SetMesh('/meshes/game/ping_attack_marker')
            ForkThread(function()
                WaitSeconds(dur)
                ping:Destroy()
            end)
        end)
    end
    local found = 0
    local cats = {
        categories.NUKE * categories.STRUCTURE,
        categories.ueb2401,
        categories.xab1401,
    }
    for ci = 1, table.getn(cats) do
        local foes = nil
        pcall(function()
            foes = brain:GetUnitsAroundPoint(cats[ci],
                { startX, 0, startZ }, range, 'Enemy')
        end)
        if foes ~= nil then
            for _, f in foes do
                if f ~= nil and not f:IsDead() then
                    local seen = false
                    pcall(function()
                        seen = f:GetBlip(brain:GetArmyIndex()) ~= nil
                    end)
                    if seen then
                        found = found + 1
                        pingAt(f)
                    end
                end
            end
        end
    end
    LOG('AB scan: army ' .. tostring(army) .. ' detected ' .. found
        .. ' enemy nuke/game-ender installations')
end

-- v90 PHASE B (owner order 29.10): RF FieldPanel EngUnits/T-field
-- drops - a per-faction vanilla unit at the picked point. units =
-- { UEF, Aeon, Cybran, Seraphim } (engine GetFactionIndex order),
-- n = copies per level. Verbatim RF CreateFieldSupports spawn shape
-- (cap bypass + teleport-in fx via SpawnUnit).
local function ExFieldSpawn(army, spec, pos, lvl)
    local brain = Brain(army)
    if brain == nil then return end
    local idx = 1
    pcall(function() idx = brain:GetFactionIndex() or 1 end)
    local id = spec.units[idx] or spec.units[1]
    local n = AtLevel(spec.n, lvl) or 1
    local made = 0
    for i = 1, n do
        local p = pos
        if n > 1 then
            p = { pos[1] + (i - 1) * 2 - (n - 1), pos[2],
                  pos[3] + Random(-2, 2) }
        end
        local u = SpawnUnit(id, army, p, 'Land')
        if u ~= nil then made = made + 1 end
    end
    if made == 0 then Fail(army, 'spawn') end
end

-- v90 PHASE B: RF SWAbilityControl CreateGateIn/OutUnit - the
-- portal pair. The TX script itself warps guarded LAND MOBILE units
-- (12 r) to the guarded RX; both abilities are plain unit drops
local function ExPortal(army, spec, pos, lvl)
    local u = SpawnUnit(spec.unit, army, pos, 'Land')
    if u == nil then Fail(army, 'spawn') end
end

-- v90 PHASE B: RF FieldAbilityControl CreateFieldRegen - one-time
-- RegenField buff (Regen Mult 3%, cap 200/s) to every own unit in
-- radius + the repair ping visual over damaged ones
local function ExFieldRegen(army, spec, pos, lvl)
    local radius = AtLevel(spec.radius, lvl) or 25
    local Buff = import('/lua/sim/Buff.lua')
    pcall(function()
        if Buffs['RegenField'] == nil then
            BuffBlueprint {
                Name = 'RegenField',
                DisplayName = 'RegenField',
                BuffType = 'Aura',
                Stacks = 'REPLACE',
                Duration = -1,
                Affects = {
                    Regen = { Add = 0, Mult = 0.03, Ceil = 200 },
                },
            }
        end
    end)
    local own = OwnAround(army, pos, radius, categories.ALLUNITS)
    local n = 0
    for _, u in own do
        if u ~= nil and not u:IsDead() then
            pcall(function()
                if u:GetFractionComplete() == 1
                   and not Buff.HasBuff(u, 'RegenField') then
                    Buff.ApplyBuff(u, 'RegenField')
                end
            end)
            local hurt = false
            pcall(function()
                hurt = u:GetHealthPercent() < 1
            end)
            if hurt then AttachRepairPing(u) end
            n = n + 1
        end
    end
    if n == 0 then Fail(army, 'no_units') end
end

-- v90 PHASE B: RF TeleportUnitsInRange, two-stage. The first fire
-- drops the TX gate; the second warps every own MOBILE in range of it
-- to the picked point (RF cost 12 AB, radius 20, units get the
-- teleport-in effects). The TX stays as a gate afterwards - exactly
-- the donor's flow (CreateTeleportStartThread/EndThread)
-- v90.2 (owner test: two-stage never worked, second click
-- impossible). One click: warp own mobile units around the ACU
-- to the target point, preserving formation.
local function ExMassTele(army, spec, pos, lvl)
    local radius = AtLevel(spec.radius or { 12, 16, 20 }, lvl) or 12
    local brain = Brain(army)
    if brain == nil then return end
    -- collect own land/air mobile units near the ACU
    local acu = nil
    for _, u in brain:GetListOfUnits(categories.COMMAND, true) do
        if not u.Dead then acu = u break end
    end
    if acu == nil then return end
    local ap = acu:GetPosition()
    local teleported = 0
    for _, u in brain:GetListOfUnits(
        categories.MOBILE * (categories.LAND + categories.AIR), true) do
        if not u.Dead then
            local up = u:GetPosition()
            if VDist2(ap[1], ap[3], up[1], up[3]) <= radius then
                local off = { up[1] - ap[1], up[3] - ap[3] }
                pcall(function()
                    u:SetPosition({
                        pos[1] + off[1], 0, pos[3] + off[3] }, true)
                    -- teleport effect
                    CreateAttachedEmitter(u, -1, army,
                        '/effects/emitters/destruction_explosion_fire_plume_01_emit.bp')
                end)
                teleported = teleported + 1
            end
        end
    end
    LOG('Research Mode: masstele army ' .. tostring(army)
        .. ' moved ' .. tostring(teleported) .. ' units')
end

local EXECS = {
    strike = ExStrike, nuke = ExNuke, laser = ExLaser,
    airraid = ExAirraid, emp = ExEmp, summon = ExSummon,
    merc = ExMerc, eye = ExEye, reveal = ExReveal, spy = ExSpy,
    blips = ExBlips, stealthField = ExStealthField,
    areabuff = ExAreaBuff, smoke = ExSmoke, shields = ExShields,
    evac = ExEvac, acuBuff = ExAcuBuff, tmd = ExTmd,
    healPct = ExHealPct, areaStat = ExAreaStat,
    teleport = ExTeleport, blackhole = ExBlackhole, scan = ExScan,
    fieldspawn = ExFieldSpawn,
    portal = ExPortal, fieldregen = ExFieldRegen,
    masstele = ExMassTele,
}

local NOTARGET = { evac = true, acuBuff = true, scan = true }

function AB.Fire(army, id, pos)
    local def = DATA.INDEX[id]
    if def == nil or def.ab == nil then return false end
    local spec = def.ab
    local lvl = Level(army, id)
    if lvl < 1 then Fail(army, 'not_researched') return false end
    if not CdReady(army, id) then Fail(army, 'cooldown') return false end
    -- v85: tier and cd may be PER LEVEL (owner edit 27.10)
    local tier = spec.tier
    if type(tier) == 'table' then tier = AtLevel(tier, lvl) end
    if tier ~= nil and not TierOpen(army, tier) then
        Fail(army, 'tier')
        return false
    end
    if not NOTARGET[spec.k] then
        if pos == nil then Fail(army, 'no_target') return false end
        if not CanSee(army, pos) then
            Fail(army, 'no_vision')
            return false
        end
    end
    local fn = EXECS[spec.k]
    if fn == nil then Fail(army, 'unknown') return false end
    local ok, err = pcall(fn, army, spec, pos, lvl)
    if not ok then
        Fail(army, 'error')
        Warn('fire_' .. tostring(id), 'Fire failed: ' .. tostring(id)
            .. ': ' .. tostring(err))
        return false
    end
    local cd = spec.cd or 60
    if type(cd) == 'table' then cd = AtLevel(cd, lvl) or 60 end
    -- v90: a two-stage ability (masstele) arms its cooldown only on
    -- the COMPLETING stage - stage 1 just drops the TX gate and the
    -- player must be able to pick the destination right away
    if spec.k == 'masstele' and MASTELE_STAGE1 then
        MASTELE_STAGE1 = nil
    else
        SetCd(army, id, cd)
    end
    -- v85.2 (owner order 27.10: "протестируй ИИ самостоятельно"): one
    -- line per successful fire - the AI usage becomes visible in the
    -- game log for the owner's live verification too
    LOG('AB fire: army ' .. tostring(army) .. ' -> ' .. tostring(id)
        .. ' lvl' .. tostring(lvl))
    return true
end

-- ---------------------------------------------------------------------
-- AI usage (from the control AIThread): fair targeting - strikes go
-- where a LIVE battle is (enemy units near the AI's own), summons
-- land at the ACU
-- ---------------------------------------------------------------------
function AB.AiThink(army)
    local brain = Brain(army)
    if brain == nil or brain:IsDefeated() then return end
    local battlePos = nil
    pcall(function()
        local own = brain:GetListOfUnits(categories.MOBILE, true)
        for i = 13, table.getn(own), 13 do
            local u = own[i]
            if u ~= nil and not u:IsDead() then
                local p = u:GetPosition()
                local foes = FoesAround(army, p, 25, categories.MOBILE)
                if table.getn(foes) > 3 then
                    battlePos = p
                    break
                end
            end
        end
    end)
    local acu = AcuOf(army)
    local acuPos = nil
    if acu ~= nil then acuPos = acu:GetPosition() end
    local firedStrike, firedSummon = false, false
    for id, def in DATA.INDEX do
        if def.ab ~= nil then
            local lvl = Level(army, id)
            if lvl >= 1 and CdReady(army, id) then
                local spec = def.ab
                -- v85.2: tier may be a PER-LEVEL array (the raw table
                -- used to reach TierOpen and threw, silently killing
                -- the whole AiThink pass)
                local tier = spec.tier
                if type(tier) == 'table' then tier = AtLevel(tier, lvl) end
                local tierOk = (tier == nil) or TierOpen(army, tier)
                if tierOk then
                    local isStrike = (spec.k == 'strike')
                        or (spec.k == 'nuke')
                        or (spec.k == 'laser') or (spec.k == 'airraid')
                    local isSummon = (spec.k == 'summon')
                        or (spec.k == 'tmd')
                    if isStrike and battlePos ~= nil and not firedStrike
                       and Random(1, 3) == 1 then
                        firedStrike = true
                        AB.Fire(army, id, battlePos)
                    elseif isSummon and acuPos ~= nil and not firedSummon
                       and Random(1, 3) == 1 then
                        firedSummon = true
                        AB.Fire(army, id, acuPos)
                    end
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------
-- PASSIVES: maintenance tick (every 2 s from the control loop)
-- ---------------------------------------------------------------------
local FLAGS = {}   -- [entityId] = { dmg = 1.15, stead = 0.8, t = ... }

local function VetLevel(u)
    -- v85 (owner bug 27.10 "включая ауры ветеранам"): FAF units have NO
    -- GetVeterancyLevel() method - the pcall swallowed the error and
    -- returned 0 forever, CollectVets was always empty and EVERY
    -- veteran aura/passive was dead. The level is the VetLevel FIELD
    -- (VeterancyComponent.OnCreate / AddVeterancyLevel).
    local v = u.VetLevel
    if v == nil then
        pcall(function() v = u:GetVeterancyLevel() or 0 end)
    end
    return v or 0
end

local function Near(u, x, z, r)
    local p = u:GetPosition()
    if p == nil then return false end
    local dx = p[1] - x
    local dz = p[3] - z
    return (dx * dx + dz * dz) <= r * r
end

local function OwnMobiles(army)
    local brain = Brain(army)
    if brain == nil then return {} end
    local out = {}
    pcall(function()
        out = brain:GetListOfUnits(categories.MOBILE, true) or {}
    end)
    return out
end

local function CollectVets(army, minStars)
    local out = {}
    local units = OwnMobiles(army)
    local mn = minStars or 1
    for k, u in units do
        if u ~= nil and not u:IsDead() and VetLevel(u) >= mn then
            table.insert(out, u)
        end
    end
    return out
end

local function CollectVetsCached(army, cache, minStars)
    local key = 'v' .. tostring(minStars or 1)
    if cache[key] ~= nil then return cache[key] end
    cache[key] = CollectVets(army, minStars)
    return cache[key]
end

-- aura via Buff.lua (Regen/Speed/ROF/Vision/MaxHealth/BuildRate)
-- v87.9 (owner report: «Стойкость не действует на здания»): ауры
-- накрывают и строения - юнит-сет = мобильные + STRUCTURE
local function AuraTargets(army)
    local out = {}
    for k, u in OwnMobiles(army) do
        table.insert(out, u)
    end
    pcall(function()
        local st = {}
        for k, u in ArmyBrains[army]:GetListOfUnits(
                categories.STRUCTURE, true) do
            if u ~= nil and not u.Dead then table.insert(out, u) end
        end
    end)
    return out
end

local function ApplyAuraBuff(army, base, stat, lvl, values, sources,
                              radius, engOnly)
    if table.getn(sources) == 0 then return end
    local units = AuraTargets(army)
    for k, u in units do
        if u ~= nil and not u:IsDead() then
            local skip = false
            if engOnly then
                skip = true
                pcall(function()
                    if table.find(u:GetBlueprint().Categories,
                        'ENGINEER') ~= nil then
                        skip = false
                    end
                end)
            end
            if not skip then
                for i = 1, table.getn(sources) do
                    local s = sources[i]
                    if s ~= nil and not s:IsDead() then
                        local sp = s:GetPosition()
                        if sp ~= nil and Near(u, sp[1], sp[3], radius) then
                            pcall(function()
                                local v = AtLevel(values, lvl)
                                -- v87.9: маппинг на РЕАЛЬНЫЕ аффекты
                                -- баф-движка (Vision/Speed аффектов не
                                -- существует - «Обзор» молча не работал)
                                local real = stat
                                if stat == 'Vision' then
                                    real = 'VisionRadius'
                                elseif stat == 'Speed' then
                                    real = 'MoveMult'
                                end
                                local name = base .. '_' .. tostring(v)
                                if stat == 'Regen' or stat == 'Vision' then
                                    RegBuff(name, real, v, nil, 3)
                                else
                                    RegBuff(name, real, nil, v, 3)
                                end
                                Buff.ApplyBuff(u, name)
                            end)
                            break
                        end
                    end
                end
            end
        end
    end
end

-- aura via damage-hook flags (dmg dealt / damage taken)
local function ApplyAuraFlag(army, flag, mult, sources, radius)
    if table.getn(sources) == 0 then return end
    local units = AuraTargets(army)
    for k, u in units do
        if u ~= nil and not u:IsDead() then
            for i = 1, table.getn(sources) do
                local s = sources[i]
                if s ~= nil and not s:IsDead() then
                    local sp = s:GetPosition()
                    if sp ~= nil and Near(u, sp[1], sp[3], radius) then
                        local eid = u:GetEntityId()
                        if FLAGS[eid] == nil then FLAGS[eid] = {} end
                        FLAGS[eid][flag] = mult
                        FLAGS[eid].t = Now()
                        break
                    end
                end
            end
        end
    end
end

local function GcFlags()
    local now = Now()
    for id, f in FLAGS do
        if f.t == nil or now - f.t > 6 then FLAGS[id] = nil end
    end
end

function AB.Tick()
    GcFlags()
    if RST ~= nil and RST.smoke ~= nil then
        local now = Now()
        for i = table.getn(RST.smoke), 1, -1 do
            if RST.smoke[i].untilT < now then
                table.remove(RST.smoke, i)
            end
        end
    end
    local M = Ctx()
    if M == nil or M.Armies == nil then return end
    local armies = M.Armies()
    for k, army in armies do
        local a = army
        pcall(function() AB.TickArmy(a) end)
    end
end

function AB.TickArmy(army)
    local brain = Brain(army)
    if brain == nil or brain:IsDefeated() then return end
    local cache = {}

    for id, def in DATA.INDEX do
        local lvl = Level(army, id)
        if lvl >= 1 and def.pass ~= nil then
            local p = def.pass
            if p.k == 'auraBuff' then
                -- v85: vetMin gate from the data (owner edit 27.10:
                -- veteran auras emit from 5+ STAR veterans)
                local vets = CollectVetsCached(army, cache, p.vetMin or 1)
                local engOnly = (p.cats == 'ENGINEER')
                ApplyAuraBuff(army, id, p.stat or 'Regen', lvl,
                    p.add or p.mult, vets, p.radius or 12, engOnly)
            elseif p.k == 'auraFlag' then
                local vets = CollectVetsCached(army, cache, p.vetMin or 1)
                ApplyAuraFlag(army, p.flag, AtLevel(p.mult, lvl), vets,
                    p.radius or 12)
            elseif p.k == 'acuFlag' then
                local acu = AcuOf(army)
                if acu ~= nil then
                    ApplyAuraFlag(army, p.flag, AtLevel(p.mult, lvl),
                        { acu }, p.radius or 15)
                end
            end
        end
    end

    -- per-unit maintenance
    local units = OwnMobiles(army)
    for k, u in units do
        if u ~= nil and not u:IsDead() then
            local bp = u:GetBlueprint()

            -- v85 (owner edit 27.10): Маскировка ladder - L1 stealth on
            -- LAND, L2 LAND+NAVAL, L3 LAND+NAVAL+AIR (+ Cloak layer toggle
            -- where the unit blueprint carries one). The "ложные цели"
            -- idea of L1 has no engine API for arbitrary units - stealth
            -- is the honest stand-in this night (reported to the owner).
            local camo = Level(army, 'ab_camouflage')
            if camo >= 1 then
                pcall(function()
                    if bp ~= nil then
                        local cats = bp.Categories
                        local isLand = table.find(cats, 'LAND') ~= nil
                        local isNaval = table.find(cats, 'NAVY') ~= nil
                        local isAir = table.find(cats, 'AIR') ~= nil
                        local on = isLand
                            or (camo >= 2 and isNaval)
                            or (camo >= 3 and isAir)
                        if on then
                            u:SetStealthOn()
                            if camo >= 3 then
                                pcall(function()
                                    u:EnableUnitIntel('Toggle', 'Cloak')
                                end)
                            end
                        end
                    end
                end)
            end

            -- v85 (owner edit 27.10): Полевой госпиталь - out of combat
            -- for `after` seconds heals pct of max HP per second (was a
            -- hardcoded 5 s / {1,2}% table nobody could read from the UI)
            local hosp = Level(army, 'ab_hospital')
            if hosp >= 1 then
                local hdef = DATA.INDEX['ab_hospital']
                pcall(function()
                    local hpDef = (hdef ~= nil and hdef.pass) or {}
                    local pct = AtLevel(hpDef.pct or { 0.01, 0.02, 0.03 },
                        hosp)
                    local after = hpDef.after or 10
                    local lastHit = u.RM_LastHit or 0
                    if Now() - lastHit > after
                       and u:GetHealth() < u:GetMaxHealth() then
                        -- the tick runs every 2 s: double the per-second
                        local heal = math.floor(u:GetMaxHealth() * pct * 2)
                        if heal > 0 then
                            u:AdjustHealth(u, heal)
                            AttachRepairPing(u)
                        end
                    end
                end)
            end

            -- [RMv89] ab_shieldall (owner order 13.11, donor ResearchFAF
            -- "Персональные щиты": щит = ХП юнита x множитель всем
            -- мобильным, rf_abilities_checklist.xlsx row 41): personal
            -- shield on every own mobile unit, shield HP = unit max HP
            -- x mult(level) = x2/x5/x10. Native bp-shields are not
            -- touched; a shield made by THIS passive is rebuilt when the
            -- level changes. The 2 s tick also covers newly built units.
            local sha = Level(army, 'ab_shieldall')
            if sha >= 1 then
                pcall(function()
                    local sdef = DATA.INDEX['ab_shieldall']
                    local mult = AtLevel((sdef ~= nil and sdef.pass
                        and sdef.pass.mult) or { 2, 5, 10 }, sha)
                    if u.MyShield ~= nil then
                        -- родной (bp-шный) щит не трогаем вообще; свой
                        -- прошлогрейдовый щит пересоздаём на новом уровне
                        if u.RM_ShieldAllLvl == nil then
                            return
                        end
                        -- v102 (owner 25.11: "the shield buff gives shields,
                        -- but the shield HP is not shown on them"): the
                        -- shield now follows the CURRENT max HP. Health
                        -- buffs arriving after creation used to leave a
                        -- shield sized to the old hull, and the unit view
                        -- (hook/lua/ui/game/unitview.lua) derives the bar
                        -- from max HP x level multiplier - the two must
                        -- agree or the line shows a number the shield
                        -- does not have.
                        if u.RM_ShieldAllLvl == sha
                           and u.RM_ShieldAllBase == u:GetMaxHealth() then
                            return
                        end
                        u:DestroyShield()
                    end
                    if u.MyShield == nil then
                        local want = math.floor(u:GetMaxHealth() * mult)
                        if want > 0 then
                            -- купол и вспышка попадания - по фракции юнита
                            local dome = '/effects/entities/Shield01/Shield01_mesh'
                            local hitfx = 'UEFShieldHit01'
                            local cats = bp.Categories
                            if table.find(cats, 'AEON') ~= nil then
                                dome = '/effects/entities/AeonShield01/AeonShield01_mesh'
                                hitfx = 'AeonShieldHit01'
                            elseif table.find(cats, 'CYBRAN') ~= nil then
                                dome = '/effects/entities/CybranShield01/CybranShield01_mesh'
                                hitfx = 'CybranShieldHit01'
                            elseif table.find(cats, 'SERAPHIM') ~= nil then
                                dome = '/effects/entities/SeraphimShield01/SeraphimShield01_mesh'
                                hitfx = 'SeraphimShieldHit01'
                            end
                            u:CreateShield({
                                Mesh = dome,
                                MeshZ =
                                    '/effects/entities/Shield01/Shield01z_mesh',
                                ImpactMesh =
                                    '/effects/entities/ShieldSection01/ShieldSection01_mesh',
                                ImpactEffects = hitfx,
                                RegenAssistMult = 0,
                                ShieldEnergyDrainRechargeTime = 5,
                                ShieldMaxHealth = want,
                                ShieldRechargeTime = 16,
                                ShieldRegenRate =
                                    math.max(5, math.floor(want * 0.01)),
                                ShieldRegenStartTime = 5,
                                -- v96 (owner order 18.11, #12 "щит слишком
                                -- маленький, почти не видно за моделью"):
                                -- the dome is twice the hull footprint plus
                                -- margin, capped so a colossal hull does not
                                -- wrap the whole screen.
                                ShieldSize =
                                    math.min(math.max(bp.SizeX or 2,
                                        bp.SizeZ or 2) * 2 + 3, 30),
                                ShieldVerticalOffset = -2,
                            })
                            u.RM_ShieldAllLvl = sha
                            u.RM_ShieldAllBase = u:GetMaxHealth()
                        end
                    end
                end)
            end

            local opt = 0 --[[ab_optics removed 26.10]]
            if opt >= 1 then
                pcall(function()
                    if bp ~= nil
                       and (table.find(bp.Categories, 'COMMAND') ~= nil
                            or table.find(bp.Categories, 'SUBCOMMANDER')
                               ~= nil)
                       and not Buff.HasBuff(u, 'RMOptics') then
                        RegBuff('RMOptics', 'Vision',
                            math.floor((bp.Intel.VisionRadius or 20)
                                * AtLevel({ 0.25, 0.50 }, opt)), nil, -1)
                        Buff.ApplyBuff(u, 'RMOptics')
                    end
                end)
            end

            local shr = 0 --[[ab_shieldrecycle removed 26.10]]
            if shr >= 1 then
                pcall(function()
                    if u.MyShield ~= nil and not Buff.HasBuff(u, 'RMShRec') then
                        RegBuff('RMShRec', 'MaxHealth', nil,
                            AtLevel({ 0.10, 0.20 }, shr), -1)
                        Buff.ApplyBuff(u, 'RMShRec')
                    end
                end)
            end

            local br = 0 --[[ab_repairdebt removed 26.10]]
            if br >= 1 then
                pcall(function()
                    if bp ~= nil
                       and table.find(bp.Categories, 'ENGINEER') ~= nil
                       and not Buff.HasBuff(u, 'RMBuild') then
                        RegBuff('RMBuild', 'BuildRate', nil,
                            AtLevel({ 0.25 }, br), -1)
                        Buff.ApplyBuff(u, 'RMBuild')
                    end
                end)
            end

            -- v81: flak (staticAA) - permanent AA rate-of-fire bonus on
            -- every unit with an ANTIAIR weapon slot. Was declared in the
            -- data since v74 but had no handler at all.
            local flak = 0 --[[ab_flak removed 26.10]]
            if flak >= 1 then
                pcall(function()
                    if bp ~= nil
                       and table.find(bp.Categories, 'ANTIAIR') ~= nil then
                        local bonus = AtLevel({ 0.50, 1.00 }, flak)
                        local name = 'RMFlak'
                            .. tostring(math.floor(bonus * 100 + 0.5))
                        if not Buff.HasBuff(u, name) then
                            RegBuff(name, 'RateOfFire', nil, bonus, -1)
                            Buff.ApplyBuff(u, name)
                        end
                    end
                end)
            end

            -- v81: autofix - a unit dropped below 20% HP self-repairs to
            -- 40% ONCE per unit (no re-arm loop). Also declared since v74
            -- without a handler.
            local autofix = 0 --[[ab_autofix removed 26.10]]
            if autofix >= 1 and not u.RM_AutoFixed then
                pcall(function()
                    local hp = u:GetHealth()
                    local mx = u:GetMaxHealth()
                    if hp > 0 and mx > 0 and hp / mx < 0.20 then
                        u:SetHealth(u, math.floor(mx * 0.40))
                        u.RM_AutoFixed = true
                    end
                end)
            end
        end
    end

    -- radar boost (57)
    local radar = 0 --[[ab_sensornet removed 26.10]]
    if radar >= 1 then
        pcall(function()
            local radars = brain:GetListOfUnits(categories.RADAR, true)
            for k, u in radars do
                if u ~= nil and not u:IsDead() then
                    RegBuff('RMRadar', 'Vision',
                        math.floor(8 * AtLevel({ 0.15, 0.30 }, radar)),
                        nil, 3)
                    pcall(function() Buff.ApplyBuff(u, 'RMRadar') end)
                end
            end
        end)
    end

    -- plague (51): foes near vets burn
    local plague = 0 --[[ab_plague removed 26.10]]
    if plague >= 1 then
        local vets = CollectVetsCached(army, cache)
        for i = 1, table.getn(vets), 5 do
            local s = vets[i]
            if s ~= nil and not s:IsDead() then
                local sp = s:GetPosition()
                local foes = FoesAround(army, sp, 12, categories.MOBILE)
                for k2, f in foes do
                    if f ~= nil and not f:IsDead() then
                        local dmg = math.floor((f:GetMaxHealth() or 100)
                            * AtLevel({ 0.005, 0.010 }, plague) * 2)
                        if dmg > 0 then
                            pcall(function()
                                f:DoTakeDamage(dmg, s)
                            end)
                        end
                    end
                end
            end
        end
    end

    -- enemy slow (Гнет ветеранов): foes near vets are slowed.
    -- v85: values read from the def (owner edit 27.10: 90/75/50%)
    local slow = Level(army, 'ab_sheath')
    if slow >= 1 then
        local sdef = DATA.INDEX['ab_sheath']
        local spass = (sdef ~= nil and sdef.pass) or {}
        local sMult = spass.mult or { 0.90, 0.75, 0.50 }
        local sRad = spass.radius or 12
        local vets = CollectVetsCached(army, cache, spass.vetMin or 1)
        for i = 1, table.getn(vets), 7 do
            local s = vets[i]
            if s ~= nil and not s:IsDead() then
                local sp = s:GetPosition()
                local foes = FoesAround(army, sp, sRad, categories.MOBILE)
                for k2, f in foes do
                    if f ~= nil and not f:IsDead() then
                        pcall(function()
                            local m = AtLevel(sMult, slow) - 1
                            local name = 'RMSlow_' .. tostring(math.floor(
                                m * 100 - 0.5))
                            RegBuff(name, 'MoveMult', nil, m, 3)
                            Buff.ApplyBuff(f, name)
                        end)
                    end
                end
            end
        end
    end

    -- economy passives (v85 owner edit 27.10: both return a % of the
    -- STORED resource per second: Инвестиция 1/2/4% mass, Военная
    -- экономия 1/2/4% energy; the tick is 2 s -> * 2)
    local idef = DATA.INDEX['ab_invest']
    local invest = Level(army, 'ab_invest')
    if invest >= 1 then
        pcall(function()
            local pct = AtLevel((idef ~= nil and idef.pass
                and idef.pass.pct) or { 0.01, 0.02, 0.04 }, invest)
            local stored = brain:GetEconomyStored('MASS') or 0
            if stored > 0 then
                brain:GiveResource('MASS', stored * pct * 2)
            end
        end)
    end
    local wdef = DATA.INDEX['ab_wareco']
    local eco = Level(army, 'ab_wareco')
    if eco >= 1 then
        pcall(function()
            local pct = AtLevel((wdef ~= nil and wdef.pass
                and wdef.pass.pct) or { 0.01, 0.02, 0.04 }, eco)
            local stored = brain:GetEconomyStored('ENERGY') or 0
            if stored > 0 then
                brain:GiveResource('ENERGY', stored * pct * 2)
            end
        end)
    end
end

-- ---------------------------------------------------------------------
-- EVENT hooks (Unit.lua wrappers call these through control.lua)
-- ---------------------------------------------------------------------
function AB.OnKill(victim, instigator)
    if victim == nil then return end
    local vArmy = victim:GetArmy()

    -- own-unit death effects
    -- v85 (owner edit 27.10): Разведка боем - 10 s / 60 s / permanent
    -- (life -1 = never expires this match)
    local brDef = DATA.INDEX['ab_battlerecon']
    local brLvl = Level(vArmy, 'ab_battlerecon')
    if brLvl >= 1 then
        pcall(function()
            local life = 10
            if brDef ~= nil and brDef.pass ~= nil
               and brDef.pass.life ~= nil then
                life = AtLevel(brDef.pass.life, brLvl)
            end
            if life < 0 then life = 3600 end
            SpawnEye(vArmy, victim:GetPosition(), life, 30)
        end)
    end
    local shr = 0 --[[ab_shrapnel removed 26.10]]
    if shr >= 1 then
        local pos = victim:GetPosition()
        local foes = FoesAround(vArmy, pos, 8, categories.AIR)
        for k, f in foes do
            if f ~= nil and not f:IsDead() then
                pcall(function()
                    f:DoTakeDamage(AtLevel({ 50, 100 }, shr), victim)
                end)
            end
        end
    end

    if instigator == nil then return end
    local army = instigator:GetArmy()
    if army == vArmy then return end
    if not IsEnemy(army, vArmy) then return end

    -- vampirism (v85: heal % from the def, owner values 5/10/15%)
    local vamp = Level(army, 'ab_vamp')
    if vamp >= 1 then
        local vdef = DATA.INDEX['ab_vamp']
        pcall(function()
            local healPct = { 0.05, 0.10, 0.15 }
            if vdef ~= nil and vdef.pass ~= nil and vdef.pass.heal ~= nil then
                healPct = vdef.pass.heal
            end
            local heal = math.floor((victim:GetMaxHealth() or 100)
                * AtLevel(healPct, vamp))
            if heal > 0 then instigator:AdjustHealth(instigator, heal) end
        end)
    end

    -- vet fury (v85 owner edit 27.10: 1/2/3% chance PER KILL, not
    -- every-second-kill): instant veteran star for the killer
    local vfDef = DATA.INDEX['ab_vetfury']
    local vfLvl = Level(army, 'ab_vetfury')
    if vfLvl >= 1 then
        pcall(function()
            local chance = { 0.01, 0.02, 0.03 }
            if vfDef ~= nil and vfDef.pass ~= nil
               and vfDef.pass.vetChance ~= nil then
                chance = vfDef.pass.vetChance
            end
            local c = math.floor(AtLevel(chance, vfLvl) * 100 + 0.5)
            if c >= 1 and Random(1, 100) <= c then
                instigator:AddVetLevel(1)
            end
        end)
    end

    local M = Ctx()
    if M ~= nil then
        -- v85: Жатва душ moved to the standing mass->RP income
        -- (AB.RpMassMult in control.lua OnUnitKilled); no per-kill path
        local dd = Level(army, 'ab_deathdealer')
        if dd >= 1 then
            local ddef = DATA.INDEX['ab_deathdealer']
            pcall(function()
                local mts = { 10, 25, 100 }
                if ddef ~= nil and ddef.pass ~= nil
                   and ddef.pass.mass ~= nil then
                    mts = ddef.pass.mass
                end
                Brain(army):GiveResource('MASS', AtLevel(mts, dd))
            end)
        end
    end
end

-- Unit.lua OnDamage wrapper: returns the multiplier for the INCOMING
-- damage. crits / trances / last stand / rebirth / smoke / auras.
function AB.OnDamage(unit, instigator, amount)
    if unit == nil or amount == nil then return 1 end
    local mult = 1
    local army = unit:GetArmy()

    if RST ~= nil and RST.smoke ~= nil then
        for i = 1, table.getn(RST.smoke) do
            local z = RST.smoke[i]
            if z.army == army and Near(unit, z.x, z.z, z.r) then
                mult = mult * z.mult
            end
        end
    end

    local flags = FLAGS[unit:GetEntityId()]
    if flags ~= nil and flags.stead ~= nil then
        mult = mult * flags.stead
    end

    local vs = 0 --[[ab_vetsteel removed 26.10]]
    if vs >= 1 and VetLevel(unit) >= 1 then
        mult = mult * AtLevel({ 0.90, 0.80 }, vs)
    end

    -- Боевой транс (v85 owner edit: -25/50/75% below 25% HP, from def)
    local trDef = DATA.INDEX['ab_trance']
    local trLvl = Level(army, 'ab_trance')
    if trLvl >= 1 then
        pcall(function()
            local taken = { 0.75, 0.50, 0.25 }
            if trDef ~= nil and trDef.pass ~= nil
               and trDef.pass.mult ~= nil then
                taken = trDef.pass.mult
            end
            local hp = unit:GetHealth()
            if hp > 0 and hp / unit:GetMaxHealth() < 0.25 then
                mult = mult * AtLevel(taken, trLvl)
            end
        end)
    end

    if 0 --[[ab_backtoback removed 26.10]] >= 1 and amount > 50 then
        pcall(function()
            local p = unit:GetPosition()
            local mates = OwnAround(army, p, 4, categories.MOBILE)
            for k, m in mates do
                if m ~= nil and m ~= unit and not m:IsDead() then
                    pcall(function()
                        m:DoTakeDamage(math.floor(amount * 0.25), unit)
                    end)
                    mult = mult * 0.75
                    break
                end
            end
        end)
    end

    if instigator ~= nil then
        local iArmy = instigator:GetArmy()
        local dealt = 1
        local iflags = FLAGS[instigator:GetEntityId()]
        if iflags ~= nil and iflags.dmg ~= nil then
            dealt = dealt * iflags.dmg
        end
        local crit = Level(iArmy, 'ab_crit')
        if crit >= 1 then
            local cdef = DATA.INDEX['ab_crit']
            pcall(function()
                local chance = { 0.05, 0.10, 0.25 }
                if cdef ~= nil and cdef.pass ~= nil
                   and cdef.pass.chance ~= nil then
                    chance = cdef.pass.chance
                end
                local c = math.floor(AtLevel(chance, crit) * 100 + 0.5)
                if c >= 1 and Random(1, 100) <= c then
                    dealt = dealt * 2
                end
            end)
        end
        mult = mult * dealt
    end

    unit.RM_LastHit = Now()

    -- cheat death once. v85 (owner edit 27.10):
    --  * Перерождение: return with 25/50/100% HP; NOT on experimentals
    --    (owner note: «не работает на экспы и миниэкспы»)
    --  * Последний рубеж: the killing blow SURVIVES at 1 HP and the
    --    attacker takes the blow back x3/x10/x25 (once per unit)
    local lsDef = DATA.INDEX['ab_laststand']
    local rbDef = DATA.INDEX['ab_rebirth']
    local lsLvl = Level(army, 'ab_laststand')
    local rbLvl = Level(army, 'ab_rebirth')
    if lsLvl >= 1 or rbLvl >= 1 then
        pcall(function()
            if amount * mult >= unit:GetHealth()
               and not unit.RM_Cheated then
                -- Перерождение first (the stronger save)
                if rbLvl >= 1 then
                    local noExp = false
                    if rbDef ~= nil and rbDef.pass ~= nil
                       and rbDef.pass.noExp then
                        pcall(function()
                            noExp = table.find(
                                unit:GetBlueprint().Categories,
                                'EXPERIMENTAL') ~= nil
                        end)
                    end
                    if not noExp then
                        unit.RM_Cheated = true
                        local hpPct = { 0.25, 0.50, 1.00 }
                        if rbDef ~= nil and rbDef.pass ~= nil
                           and rbDef.pass.hp ~= nil then
                            hpPct = rbDef.pass.hp
                        end
                        unit:SetHealth(unit, math.floor(unit:GetMaxHealth()
                            * AtLevel(hpPct, rbLvl)))
                        mult = 0
                        return
                    end
                end
                if lsLvl >= 1 then
                    unit.RM_Cheated = true
                    unit:SetHealth(unit, 1)
                    mult = 0
                    -- the killing blow reflects onto the attacker
                    local refl = { 3, 10, 25 }
                    if lsDef ~= nil and lsDef.pass ~= nil
                       and lsDef.pass.reflect ~= nil then
                        refl = lsDef.pass.reflect
                    end
                    if instigator ~= nil and not instigator:IsDead() then
                        pcall(function()
                            -- vanilla signature is (instigator,
                            -- amount, vector, damageType); the old
                            -- (amount, unit) order silently dealt 0
                            instigator:DoTakeDamage(unit,
                                math.floor(
                                    amount * AtLevel(refl, lsLvl)),
                                nil, 'Normal')
                        end)
                    end
                end
            end
        end)
    end

    return mult
end

-- ---------------------------------------------------------------------
-- lifecycle
-- ---------------------------------------------------------------------
function AB.Bind(rst)
    RST = rst
    if RST.smoke == nil then RST.smoke = {} end
    -- the areabuff actives (named by the defs' ab.buff)
    RegBuff('RMHeal',       'Regen',     500,  nil, 2)
    RegBuff('RMForsage',    'MoveMult',     nil,  0.30, 20)
    RegBuff('RMStim',       'RateOfFire', nil, 0.25, 20)
    RegBuff('RMAAUmbrella', 'RateOfFire', nil, 1.00, 30)
    RegBuff('RMOverdrive',  'MoveMult',     nil,  0.40, 30)
    RegBuff('RMOverdriveRof', 'RateOfFire', nil, 0.40, 30)
    LOG('Research Mode: abilities engine online (v74: 30 actives + '
        .. '40 passives)')
end

-- =====================================================================
-- Research Mode - research control (sim), v7.
--
-- Dual economy (lobby option RSR_Economy):
--   'rp'        research points: income = share of mass income, plus a
--               share of the mass destroyed by your own army
--   'resources' mass + energy drained gradually from storage while the
--               research runs; the kill bank (share of destroyed mass)
--               is spent FIRST and also covers energy at
--               CONFIG.Res.EnergyRatio mass units per 1 energy
--
-- Three PARALLEL queues with equal rights to the currency:
--   queue  - upgrades (every DISTINCT kind drains in parallel; the cap
--            equals the number of research kinds, units excluded -
--            owner order 22.10 evening, replaces the old "ten"),
--            accelerated by build power)
--   tqueue - tiers (strict own time, never accelerated)
--   uqueue - units (every entry runs in parallel, accelerated by BP)
-- Any queue can be paused (no drain, no progress), and every single
-- entry has its own pause (v17: the universal footer rows address
-- entries of all three queues the same way). Buff/unit entries can
-- be finished instantly for the remainder * Rp.InstantMult.
--
-- FA Lua restrictions: no % operator, no #, no goto, sim-side RNG only.
-- =====================================================================

local DATA = nil   -- data/researches.lua (CONFIG, RESEARCH, prices)
local C    = nil   -- DATA.CONFIG
local A    = nil   -- modules/sim/apply.lua via _G.RSR_Apply
local AB   = nil   -- modules/sim/abilities.lua (v74 SUPPORT/ABILITY)

-- v69 (owner order 22.10 evening): how many DISTINCT buff ids may drain
-- at once. Used to be a hardcoded ten; now it is the number of research
-- KINDS in the tree (table.getn(DATA.RESEARCH) - unit researches live in
-- uqueue and are not kinds of this queue, tiers sit in tqueue but still
-- count as kinds here, which is harmless: the buff queue can never hold
-- a tier id). With every kind drainable the cap is effectively "no cap".
local ParallelCap = 10

-- Forward declarations: OnInstant (above) calls UnlockUnit, which is
-- defined with the restrictions section further down. Without these a
-- call would resolve to a nil GLOBAL instead of the local.
local UnlockTier
local UnlockUnit
local TSKBridgeUnlockTier

local S = {
    started = false,
    army    = {},   -- army -> state
    players = {},   -- list of army indexes
    isHuman = {},   -- army -> true for humans
    dirty   = false,
}

-- ---------------------------------------------------------------------
-- Small helpers
-- ---------------------------------------------------------------------

local function Now() return GetGameTimeSeconds() end

local function Alive(u) return u ~= nil and not u.Dead and not IsDestroyed(u) end

local function NewStatBlock()
    return {
        DAMAGE = 0, ROF = 0, RANGE = 0, HEALTH = 0,
        SPEED = 0, BUILDPOWER = 0, VETERAN = 0, REGEN = 0,
    }
end

-- FA faction index -> blueprint name (General.FactionName).
local FACTION_BY_IDX = {}
FACTION_BY_IDX[1] = 'UEF'
FACTION_BY_IDX[2] = 'Aeon'
FACTION_BY_IDX[3] = 'Cybran'
FACTION_BY_IDX[4] = 'Seraphim'

local function NewArmyState()
    return {
        levels = {},     -- id -> completed levels
        queue  = {},     -- upgrades
        tqueue = {},     -- tiers
        uqueue = {},     -- units: PARALLEL queue, every entry is active
        total  = 0,      -- sum of all completed levels
        pct    = nil,    -- recomputed from levels
        bpCache  = 0,    -- army build power (refreshed once a second)
        bpAt     = -100,
        speed    = 1,    -- current research speed multiplier (BP)
        nextAi   = 20,
        rp       = 0,    -- research points (RP economy)
        rpRate   = 0,    -- current RP/s income
        rpIncome = 0,    -- total RP ever gained from income
        rpKills  = 0,    -- total RP ever gained from kills
        bank     = 0,    -- kill bank, mass units (resource economy)
        bankGained = 0,  -- total mass ever added to the bank
        killTotal = 0,   -- total mass destroyed by this army
        paused   = { buff = false, tier = false, unit = false },
        faction  = '',
        aiBought = 0,    -- v64: researches bought by the AI buff fill
        aiDiagAt = 0,    -- v64: next AI diagnostic log stamp
    }
end

-- ---------------------------------------------------------------------
-- Recompute accumulated percentages from levels
-- ---------------------------------------------------------------------

local function RecomputeStats(st)
    local pct = {
        LAND = NewStatBlock(), AIR = NewStatBlock(), NAVY = NewStatBlock(),
        BASE = NewStatBlock(), ACU = NewStatBlock(),
        ECON = { MASSPROD = 0, ENERGYPROD = 0, BUILDPOWER = 0,
                 MASSRATE = 0 },
        INTEL = { VISION = 0, RADAR = 0 },
        SPEC = {
            UNITCOST = 0, BUILDCOST = 0,
            SHIELD = 0, SHIELDREGEN = 0, SHIELDSIZE = 0,
        },
    }
    for id, lvl in st.levels do
        local _id, _lvl = id, lvl
        local def = DATA.Find(_id)
        if def ~= nil and _lvl > 0 then
            local ncl = table.getn(def.classes)
            local nst = table.getn(def.stats)
            for ci = 1, ncl do
                local blk = pct[def.classes[ci]]
                if blk ~= nil then
                    for si = 1, nst do
                        local sdef = def.stats[si]
                        -- StepOf applies the v10 BuffPowerMult lobby
                        -- option; veterancy steps stay whole levels.
                        blk[sdef.stat] = (blk[sdef.stat] or 0)
                            + DATA.StepOf(def, sdef) * _lvl
                    end
                end
            end
        end
    end
    st.pct = pct
end

-- Publish build discounts for the Unit.lua hook. Kept on the REAL
-- global table: the hook reads it via rawget(_G, ...) on a hot path.
local function PublishCostMods()
    local out = {}
    for k, army in S.players do
        local _k, _army = k, army
        local st = S.army[_army]
        if st ~= nil and st.pct ~= nil and st.pct.SPEC ~= nil then
            local u = st.pct.SPEC.UNITCOST or 0
            local b = st.pct.SPEC.BUILDCOST or 0
            if u > 0 or b > 0 then
                out[_army] = { UNIT = u, BUILDING = b }
            end
        end
    end
    rawset(_G, 'RSR_CostMods', out)
end

-- How many entries of this research already sit in the queues.
local function QueuedCount(st, id)
    local n = 0
    for i = 1, table.getn(st.queue) do
        if st.queue[i].id == id then n = n + 1 end
    end
    for i = 1, table.getn(st.tqueue) do
        if st.tqueue[i].id == id then n = n + 1 end
    end
    for i = 1, table.getn(st.uqueue) do
        if st.uqueue[i].id == id then n = n + 1 end
    end
    return n
end

-- Next level number that a purchase would buy (queue included).
local function NextLevel(st, id)
    return (st.levels[id] or 0) + QueuedCount(st, id) + 1
end

-- ---------------------------------------------------------------------
-- Lobby options (ScenarioInfo.Options, "AI Options" section)
-- ---------------------------------------------------------------------

local OPT = nil

local function NormChoice(raw, values, default)
    if raw == nil then return default end
    local s = tostring(raw)
    for i = 1, table.getn(values) do
        if values[i] == s then return s end
    end
    local n = tonumber(raw)
    if n ~= nil then
        n = math.floor(n + 0.5)
        if n >= 1 and n <= table.getn(values) then return values[n] end
    end
    return default
end

local function IsRes()
    return OPT ~= nil and OPT.economy == 'resources'
end

local function LoadOptions()
    OPT = {
        tiers     = C.Tiers.Enabled ~= false,
        units     = C.Units.Enabled ~= false,
        economy   = C.Economy or 'resources',
        costMult  = C.CostMult or 1,
        -- v87.8 (owner order 28.10): RP income from mass DOUBLED
        incomePct = C.Rp.IncomePct or 0.4,
        killPct   = C.Rp.KillPct or 0.25,
    }
    local o = nil
    pcall(function() o = ScenarioInfo.Options end)
    if type(o) ~= 'table' then return end

    -- v16: wider value grids in every numeric option (owner request,
    -- finer research tuning). These lists MUST stay in lockstep with
    -- lua/AI/LobbyOptions/lobbyoptions.lua - NormChoice rejects anything
    -- not listed here. v30: ALL six multipliers share ONE wide 0.1..10
    -- grid (owner order 2026-10-01).
    local cm = tonumber(NormChoice(o.RSR_CostMult,
        {'0.1', '0.25', '0.5', '0.75', '1', '1.5', '2', '3', '4', '6', '8', '10'}, '1')) or 1
    if cm > 0 then
        OPT.costMult = cm
        C.CostMult = cm
    end

    OPT.tiers = (NormChoice(o.RSR_TiersEnabled, {'enabled', 'disabled'},
        (OPT.tiers and 'enabled') or 'disabled') == 'enabled')
    OPT.units = (NormChoice(o.RSR_UnitsEnabled, {'enabled', 'disabled'},
        (OPT.units and 'enabled') or 'disabled') == 'enabled')

    OPT.economy = NormChoice(o.RSR_Economy, {'rp', 'resources'},
        OPT.economy)
    C.Economy = OPT.economy

    -- v87.8 (owner order 28.10): the grid now reaches 500%
    local ip = tonumber(NormChoice(o.RSR_RpIncomePct,
        {'5', '10', '15', '20', '30', '40', '60', '80', '100', '150',
         '200', '250', '300', '400', '500'}, nil))
    if ip ~= nil then
        OPT.incomePct = ip / 100
        C.Rp.IncomePct = ip / 100
    end
    local kp = tonumber(NormChoice(o.RSR_RpKillPct,
        {'5', '10', '15', '25', '40', '50', '75', '100', '150'}, nil))
    if kp ~= nil then
        OPT.killPct = kp / 100
        C.Rp.KillPct = kp / 100
    end
    local um = tonumber(NormChoice(o.RSR_RpUnitMult,
        {'0.1', '0.25', '0.5', '0.75', '1', '1.5', '2', '3', '4', '6', '8', '10'}, nil))
    if um ~= nil and um > 0 then
        C.Units.RpMult = um
    end
    local bc = tonumber(NormChoice(o.RSR_BpCap,
        {'1', '2', '3', '4', '5', '7', '10', '15', '20'}, nil))
    if bc ~= nil and bc >= 1 then
        C.BpSpeedMax = bc
    end

    -- v10 category multipliers (owner order 2026-09-26). They compose
    -- with costMult by multiplication; see data/researches.lua CONFIG.
    local tcm = tonumber(NormChoice(o.RSR_TierCost,
        {'0.1', '0.25', '0.5', '0.75', '1', '1.5', '2', '3', '4', '6', '8', '10'}, nil))
    if tcm ~= nil and tcm > 0 then
        C.TierCostMult = tcm
    end
    local ttm = tonumber(NormChoice(o.RSR_TierTime,
        {'0.1', '0.25', '0.5', '0.75', '1', '1.5', '2', '3', '4', '6', '8', '10'}, nil))
    if ttm ~= nil and ttm > 0 then
        C.TierTimeMult = ttm
    end
    local bfc = tonumber(NormChoice(o.RSR_BuffCost,
        {'0.1', '0.25', '0.5', '0.75', '1', '1.5', '2', '3', '4', '6', '8', '10'}, nil))
    if bfc ~= nil and bfc > 0 then
        C.BuffCostMult = bfc
    end
    local bfp = tonumber(NormChoice(o.RSR_BuffPower,
        {'0.1', '0.25', '0.5', '0.75', '1', '1.5', '2', '3', '4', '6', '8', '10'}, nil))
    if bfp ~= nil and bfp > 0 then
        C.BuffPowerMult = bfp
    end

    -- v58 (owner order 2026-10-08): individual buff kinds switched off in
    -- the lobby. OPT.off maps research id -> true (pruned from Enqueue and
    -- the AI); OPT.offList is the plain id list for the panel (Sync).
    OPT.off = {}
    OPT.offList = {}
    for i = 1, table.getn(DATA.RESEARCH) do
        local id = DATA.RESEARCH[i].id
        local gk = DATA.LOBBY_GROUPS[id]
        if gk ~= nil then
            if NormChoice(o[gk], {'enabled', 'disabled'}, 'enabled') == 'disabled' then
                OPT.off[id] = true
                table.insert(OPT.offList, id)
            end
        end
    end

    -- v69 (owner order 22.10 evening, queue task 22): PER-BUFF power and
    -- price multipliers - one pair of lobby graphs per research kind
    -- (units excluded: they are not kinds of the buff tree). Only non-1
    -- entries are stored; researches.lua multiplies them in on top of
    -- the global BuffPowerMult / BuffCostMult. Veterancy steps ignore
    -- the power knob by the global rule, so the vet researches only
    -- carry the price option in the lobby file.
    local pwGrid = {'0.1', '0.25', '0.5', '0.75', '1', '1.5', '2', '3', '4', '6', '8', '10'}
    C.BuffPower = {}
    C.BuffPrice = {}
    local pwN, pcN = 0, 0
    for i = 1, table.getn(DATA.RESEARCH) do
        local id = DATA.RESEARCH[i].id
        local def = DATA.RESEARCH[i]
        local isVet = false
        if def.stats ~= nil and def.stats[1] ~= nil
           and def.stats[1].stat == 'VETERAN' then
            isVet = true
        end
        if not isVet then
            local pw = tonumber(NormChoice(o['RSR_PW_' .. id], pwGrid, '1'))
            if pw ~= nil and pw > 0 and pw ~= 1 then
                C.BuffPower[id] = pw
                pwN = pwN + 1
            end
        end
        local pc = tonumber(NormChoice(o['RSR_PC_' .. id], pwGrid, '1'))
        if pc ~= nil and pc > 0 and pc ~= 1 then
            C.BuffPrice[id] = pc
            pcN = pcN + 1
        end
    end
    OPT.pwN, OPT.pcN = pwN, pcN

    LOG('Research Mode: lobby options - economy ' .. tostring(OPT.economy)
        .. ', tiers ' .. tostring(OPT.tiers)
        .. ', units ' .. tostring(OPT.units)
        .. ', price x' .. tostring(OPT.costMult)
        .. ', income ' .. tostring(OPT.incomePct)
        .. ', kills ' .. tostring(OPT.killPct)
        .. ', unit price x' .. tostring(C.Units.RpMult or 1)
        .. ', BP cap x' .. tostring(C.BpSpeedMax or 5)
        .. ', tier price x' .. tostring(C.TierCostMult or 1)
        .. ', tier time x' .. tostring(C.TierTimeMult or 1)
        .. ', buff price x' .. tostring(C.BuffCostMult or 1)
        .. ', buff power x' .. tostring(C.BuffPowerMult or 1)
        .. ', per-buff power ' .. tostring(pwN) .. '/per-buff price ' .. tostring(pcN)
        .. ', kinds off: ' .. tostring(table.getn(OPT.offList)))
end

-- ---------------------------------------------------------------------
-- Payment
-- ---------------------------------------------------------------------

-- v100 (25.11, owner bug report "the AI does not research T3 after
-- the T2 stage"): the RP the AI's active tier research needs for the
-- next second stays in the bank. Buffs and units drained from the same
-- balance tick by tick and simply outran the tier: in the morning match
-- (tier time x0.5) all seven AIs sat on the T3 step in mode=fill-tier
-- for the whole game, one of them with 23705 RP banked; in the evening
-- match T2 took 28-33 minutes against the strict 20. AI armies only
-- (st.plan is set for them alone) - the human's queue is untouched.
local function TierRpReserve(st)
    local q = nil
    if st.tqueue ~= nil then q = st.tqueue[1] end
    if q == nil or q.paused == true then return 0 end
    if q.duration == nil or q.duration <= 0 then return 0 end
    if q.rp == nil or q.rp <= 0 then return 0 end
    return q.rp / q.duration
end

-- One gradual RP drain step: a share of the price proportional to the
-- progress made. Out of RP -> the queue fully stalls ("NO RP").
-- Returns the actually paid share of the step (0..1).
local function DrainRp(st, q, step)
    if q.duration == nil or q.duration <= 0 then return 1 end
    if q.rp == nil or q.rp <= 0 then return 1 end
    local need = q.rp / q.duration * step
    if need <= 0 then return 1 end
    local take = st.rp
    -- v100: AI buffs / units leave the tier its next-second need
    if q.kind ~= 'tier' and st.plan ~= nil then
        take = take - TierRpReserve(st)
    end
    if take > need then take = need end
    if take < 0 then take = 0 end
    st.rp = st.rp - take
    q.paidRp = (q.paidRp or 0) + take
    q.stalled = (take < need * 0.99)
    return take / need
end

local function StoredOf(brain, kind)
    local v = 0
    pcall(function() v = brain:GetEconomyStored(kind) or 0 end)
    if v < 0 then v = 0 end
    return v
end

-- Take mass + energy from the army storage, return what was actually
-- taken (mass, energy). The REAL engine pair is TakeResource /
-- GiveResource (singular) - SimUtils.GiveResourcesToPlayer is the only
-- canonical user in FAF. API history, all verified the hard way:
--   GiveResources(type, -n)  silent no-op (v9 and earlier: res-mode
--                            research never drained storage)
--   SetArmyEconomy(a, m, e)  sets the army bonus INCOME, NOT storage
--                            (v11: research rained thousands of
--                            resources per second)
-- TakeResource(type, n) takes at most what is stored and RETURNS the
-- amount actually taken - that returned value is the only truth.
local function TakeFromStorage(brain, takeM, takeE)
    local dm, de = 0, 0
    if takeM > 0 then
        pcall(function() dm = brain:TakeResource('MASS', takeM) or 0 end)
    end
    if takeE > 0 then
        pcall(function() de = brain:TakeResource('ENERGY', takeE) or 0 end)
    end
    if dm < 0 then dm = 0 end
    if de < 0 then de = 0 end
    return dm, de
end

-- One gradual mass+energy drain step (resource economy). The kill bank
-- is spent first: it covers the mass part directly and the energy part
-- through conversion at EnergyRatio:1; only the remainder is taken from
-- storage. Returns the paid share of the step (0..1) - the smaller of
-- the mass and energy shares.
local function DrainRes(army, st, q, step)
    if q.duration == nil or q.duration <= 0 then return 1 end
    local ratio = C.Res.EnergyRatio or 40

    local needM = (q.mass or 0) / q.duration * step
    local needE = (q.energy or 0) / q.duration * step
    if needM <= 0 and needE <= 0 then return 1 end

    -- bank share of the mass part
    local bankM = 0
    if needM > 0 then
        bankM = st.bank
        if bankM > needM then bankM = needM end
        if bankM < 0 then bankM = 0 end
    end
    -- bank share of the energy part (converted from remaining bank)
    local bankEmass = 0
    if needE > 0 then
        local bankLeft = st.bank - bankM
        if bankLeft < 0 then bankLeft = 0 end
        local maxE = bankLeft * ratio
        local coverE = maxE
        if coverE > needE then coverE = needE end
        bankEmass = coverE / ratio
    end

    local brain = ArmyBrains[army]
    local gotM = bankM
    local gotE = bankEmass * ratio
    if brain ~= nil and not brain:IsDefeated() then
        local sM, sE = TakeFromStorage(brain,
            needM - bankM, needE - bankEmass * ratio)
        gotM = gotM + sM
        gotE = gotE + sE
    end

    st.bank = st.bank - bankM - bankEmass
    if st.bank < 0 then st.bank = 0 end
    q.paidBankM  = (q.paidBankM or 0) + bankM
    q.paidBankE  = (q.paidBankE or 0) + bankEmass
    q.paidMass   = (q.paidMass or 0) + (gotM - bankM)
    q.paidEnergy = (q.paidEnergy or 0) + (gotE - bankEmass * ratio)

    local fracM = 1
    if needM > 0 then fracM = gotM / needM end
    local fracE = 1
    if needE > 0 then fracE = gotE / needE end
    local frac = fracM
    if fracE < frac then frac = fracE end
    q.stalled = (frac < 0.99)
    return frac
end

-- Currency-agnostic drain step.
local function DrainStep(army, st, q, step)
    if IsRes() then
        return DrainRes(army, st, q, step)
    end
    return DrainRp(st, q, step)
end

-- Full refund of an entry (cancel / reset of the queue).
local function RefundEntry(army, st, q)
    if IsRes() then
        st.bank = st.bank + (q.paidBankM or 0) + (q.paidBankE or 0)
        local brain = ArmyBrains[army]
        if brain ~= nil and not brain:IsDefeated() then
            pcall(function()
                if (q.paidMass or 0) > 0 then
                    brain:GiveResource('MASS', q.paidMass)
                end
                if (q.paidEnergy or 0) > 0 then
                    brain:GiveResource('ENERGY', q.paidEnergy)
                end
            end)
        end
    else
        st.rp = st.rp + (q.paidRp or 0)
    end
end

-- ---------------------------------------------------------------------
-- Buy / cancel / instant finish / pause
-- ---------------------------------------------------------------------

-- Queue a research (shared path for players and AI). Nothing is charged
-- up front: the currency drains while the research runs.
local function Enqueue(army, id)
    local st = S.army[army]
    if st == nil then return false end

    local brain = ArmyBrains[army]
    if brain == nil or brain:IsDefeated() then return false end

    local qmax = C.QueueMax or 0
    if qmax > 0 and table.getn(st.queue) >= qmax then return false end

    -- Unit research: id of the form 'U_<blueprintId>'. Units live in
    -- their own PARALLEL queue and all run at once.
    if string.sub(id, 1, 2) == 'U_' then
        if not OPT.units then return false end
        if QueuedCount(st, id) > 0 then return false end
        if (st.levels[id] or 0) >= 1 then return false end
        local uid = string.sub(id, 3)
        local bp = __blueprints[uid]
        if bp == nil or bp.Economy == nil then return false end
        -- Foreign-faction units are never buildable by this army (its
        -- factories do not offer them), so researching one would pay
        -- for nothing (owner bug report 2026-09-26). Guards both the
        -- player clicks and the AI random pick.
        if st.faction ~= nil and st.faction ~= ''
           and bp.General ~= nil and bp.General.FactionName ~= nil
           and bp.General.FactionName ~= ''
           and bp.General.FactionName ~= st.faction then
            return false
        end
        -- a unit of tier N needs tier N unlocked (no gate when the
        -- lobby disabled tiers)
        local tech = DATA.ModUnitTech(bp)
        if OPT.tiers then
            local need = DATA.UnitTierNeeded(tech)
            if need > 1 and (st.levels['tier' .. tostring(need)] or 0) < 1 then
                return false
            end
        end
        local urp, ut = DATA.UnitRpOf(bp)
        local um, ue = DATA.UnitResOf(bp)
        table.insert(st.uqueue, {
            id       = id,
            level    = 1,
            kind     = 'unit',
            uid      = uid,
            rp       = urp,
            mass     = um,
            energy   = ue,
            paidRp   = 0,
            paidMass = 0,
            paidEnergy = 0,
            paidBankM  = 0,
            paidBankE  = 0,
            duration = ut,
            left     = nil,
            total    = nil,
        })
        S.dirty = true
        return true
    end

    local def = DATA.Find(id)
    if def == nil then return false end

    -- v58: a lobby-disabled research kind is never buyable
    if OPT.off ~= nil and OPT.off[id] == true then return false end

    -- Tech tier: strict order, one-shot, own queue and own time.
    local isTier = false
    if def.classes ~= nil and def.classes[1] == 'TIER' then isTier = true end

    if isTier then
        if not OPT.tiers then return false end
        if id == 'tier3' and (st.levels['tier2'] or 0) < 1 then return false end
        if QueuedCount(st, id) > 0 then return false end
        local level = NextLevel(st, id)
        if level > DATA.MaxOf(def) then return false end
        local m, e = DATA.CostOf(def, level)
        table.insert(st.tqueue, {
            id       = id,
            level    = level,
            kind     = 'tier',
            tier     = tonumber(string.sub(id, 5)) or 2,
            rp       = DATA.RpCostOf(def, level),
            mass     = m,
            energy   = e,
            paidRp   = 0,
            paidMass = 0,
            paidEnergy = 0,
            paidBankM  = 0,
            paidBankE  = 0,
            duration = DATA.TimeOf(def, level),
            left     = nil,
            total    = nil,
        })
        S.dirty = true
        return true
    end

    local level = NextLevel(st, id)
    if level > DATA.MaxOf(def) then return false end

    local m2, e2 = DATA.CostOf(def, level)
    table.insert(st.queue, {
        id       = id,
        level    = level,
        rp       = DATA.RpCostOf(def, level),
        mass     = m2,
        energy   = e2,
        paidRp   = 0,
        paidMass = 0,
        paidEnergy = 0,
        paidBankM  = 0,
        paidBankE  = 0,
        duration = DATA.TimeOf(def, level),
        left     = nil,   -- set on activation
        total    = nil,
    })
    S.dirty = true
    return true
end

local function QueueByName(st, qname)
    if qname == 'tier' then return st.tqueue end
    if qname == 'unit' then return st.uqueue end
    return st.queue
end

-- Cancel the first entry of this research found in any queue and
-- refund what was actually paid. Returns true when something was
-- removed.
local function Cancel(army, id)
    local st = S.army[army]
    if st == nil then return false end

    for qi = 1, 3 do
        local list = nil
        if qi == 1 then list = st.tqueue end
        if qi == 2 then list = st.uqueue end
        if qi == 3 then list = st.queue end
        for i = 1, table.getn(list) do
            local q = list[i]
            if q.id == id then
                RefundEntry(army, st, q)
                table.remove(list, i)
                S.dirty = true
                return true
            end
        end
    end
    return false
end

-- Instant finish: pay the remainder * Rp.InstantMult in the active
-- currency and complete the entry at once. Buff/unit queues only -
-- tiers can never be rushed (owner decision 2026-09-24).
function OnInstant(data)
    if type(data) ~= 'table' then return end
    local army = data.army
    local st = S.army[army]
    if st == nil then return end

    local id = data.id
    if id == nil then return end

    local def = DATA.Find(id)
    if def ~= nil and def.classes ~= nil and def.classes[1] == 'TIER' then return end

    local list, isUnit = nil, false
    if string.sub(id, 1, 2) == 'U_' then
        list = st.uqueue
        isUnit = true
    else
        list = st.queue
    end

    local idx = 0
    for i = 1, table.getn(list) do
        if list[i].id == id then
            idx = i
        end
    end
    if idx <= 0 then return end

    local q = list[idx]
    local mult = C.Rp.InstantMult or 1.25

    if not IsRes() then
        local left = (q.rp or 0) - (q.paidRp or 0)
        if left < 0 then left = 0 end
        local cost = math.floor(left * mult + 0.5)
        if st.rp < cost then return end
        st.rp = st.rp - cost
    else
        -- remainder in BOTH resources, kill bank first
        local leftM = (q.mass or 0) - (q.paidMass or 0) - (q.paidBankM or 0)
        local leftE = (q.energy or 0) - (q.paidEnergy or 0)
            - (q.paidBankE or 0) * (C.Res.EnergyRatio or 40)
        if leftM < 0 then leftM = 0 end
        if leftE < 0 then leftE = 0 end
        local costM = leftM * mult
        local costE = leftE * mult

        local brain = ArmyBrains[army]
        local bankM = st.bank
        if bankM > costM then bankM = costM end
        if bankM < 0 then bankM = 0 end
        local bankLeft = st.bank - bankM
        local maxE = bankLeft * (C.Res.EnergyRatio or 40)
        local bankEmass = 0
        if maxE > costE then bankEmass = costE / (C.Res.EnergyRatio or 40)
        else bankEmass = bankLeft end

        local needStoreM = costM - bankM
        local needStoreE = costE - bankEmass * (C.Res.EnergyRatio or 40)
        if brain ~= nil and not brain:IsDefeated()
           and StoredOf(brain, 'MASS') >= needStoreM
           and StoredOf(brain, 'ENERGY') >= needStoreE then
            st.bank = st.bank - bankM - bankEmass
            if st.bank < 0 then st.bank = 0 end
            q.paidBankM  = (q.paidBankM or 0) + bankM
            q.paidBankE  = (q.paidBankE or 0) + bankEmass
            -- the coverage check above guarantees the full amount, so
            -- the taken sums equal the needed ones
            local sM, sE = TakeFromStorage(brain,
                needStoreM, needStoreE)
            q.paidMass   = (q.paidMass or 0) + sM
            q.paidEnergy = (q.paidEnergy or 0) + sE
        else
            return
        end
    end

    table.remove(list, idx)

    -- Completion: level, recompute, apply.
    st.levels[q.id] = (st.levels[q.id] or 0) + 1
    if isUnit then
        UnlockUnit(army, q.uid)
    else
        st.total = st.total + 1
        RecomputeStats(st)
        PublishCostMods()
        if A ~= nil and st.total > 0 then
            A.ApplyArmy(army, st)
        end
    end
    S.dirty = true
    LOG('Research Mode: army ' .. tostring(army)
        .. ' instantly finished ' .. tostring(id))
end

-- Pause a queue: 'buff' / 'tier' / 'unit'. No drain and no progress
-- while paused. data.set (true/false) sets an absolute state - the
-- global "pause all" button needs it, a plain toggle would un-pause
-- the queues that are already standing.
-- v17: '<queue><N>' ('buff1'..'buff10', 'tier1', 'unit1'...) pauses
-- ONE entry of that queue (q.paused) - the pause button of the
-- universal footer row showing the entry. All three queues support
-- it now (v13 had buff slots only); the tier and unit threads respect
-- the per-entry flag too. Resuming a whole queue with set=false also
-- clears its per-entry flags, so "resume all" really resumes
-- everything.
function OnPause(data)
    if type(data) ~= 'table' then return end
    local army = data.army
    local st = S.army[army]
    if st == nil then return end
    local q = data.q

    -- per-entry (slot) pause: '<queue><N>' of buff / tier / unit
    if type(q) == 'string' then
        local slotList, slotIdx = nil, nil
        local prefixes = { 'buff', 'tier', 'unit' }
        for pi = 1, table.getn(prefixes) do
            local p = prefixes[pi]
            if string.sub(q, 1, string.len(p)) == p then
                local n = tonumber(string.sub(q, string.len(p) + 1))
                if n ~= nil then
                    slotList = QueueByName(st, p)
                    slotIdx = math.floor(n + 0.5)
                end
            end
        end
        if slotList ~= nil then
            -- a slot with no entry in it is ignored - the click is
            -- always safe
            local entry = slotList[slotIdx]
            if entry ~= nil then
                entry.paused = not (entry.paused == true)
                S.dirty = true
                LOG('Research Mode: army ' .. tostring(army)
                    .. ' pause slot ' .. tostring(q)
                    .. ' (' .. tostring(entry.id) .. ') = '
                    .. tostring(entry.paused == true))
            end
            return
        end
    end

    if q ~= 'buff' and q ~= 'tier' and q ~= 'unit' then return end
    if data.set == true or data.set == false then
        st.paused[q] = data.set
        -- resume-all also un-pauses every entry of that queue
        if data.set == false then
            local list = QueueByName(st, q)
            for i = 1, table.getn(list) do
                list[i].paused = false
            end
        end
    else
        st.paused[q] = not st.paused[q]
    end
    S.dirty = true
    LOG('Research Mode: army ' .. tostring(army) .. ' pause queue '
        .. tostring(q) .. ' = ' .. tostring(st.paused[q])
        .. ' (' .. tostring(table.getn(QueueByName(st, q))) .. ' entries)')
end

-- ---------------------------------------------------------------------
-- Tier and unit locks
-- ---------------------------------------------------------------------
-- Per-army restrictions, ScenarioFramework style: the engine call
-- (Add/RemoveBuildRestriction forbids the actual build) plus the
-- bookkeeping table of /lua/game.lua (the UI hides buttons by it),
-- then Sync.Restrictions pushes the state to the UI.
local GAME     = nil   -- /lua/game.lua
local CATUTILS = nil   -- /lua/sim/categoryutils.lua
local RST = {
    vanillaExpr = nil, -- "all vanilla ids" expression
    modIds      = nil, -- list of mod unit ids
    modSet      = nil, -- the same ids as a hash set (fast lock lookup)
    ready       = false,
}

local function SyncRestrictions()
    if GAME ~= nil then
        Sync.Restrictions = GAME.GetRestrictions()
    end
end

local function ApplyCatsAdd(army, cats)
    if cats == nil then return end
    pcall(function() AddBuildRestriction(army, cats) end)
    GAME.AddRestriction(cats, army)
end

local function ApplyCatsRemove(army, cats)
    if cats == nil then return end
    pcall(function() RemoveBuildRestriction(army, cats) end)
    GAME.RemoveRestriction(cats, army)
end

-- Parse a list of unit ids into EntityCategory set. One combined parse
-- first ('id1 + id2 + ...'); if that fails, parse one by one. concat
-- MUST sit inside a pcall: a non-string element throws right when the
-- argument is evaluated.
local function ParseIdsToCats(ids)
    local out = {}
    if ids == nil then return out end
    local n = table.getn(ids)
    if n <= 0 then return out end

    local ok, cats = pcall(function()
        return CATUTILS.ParseEntityCategoryProperly(table.concat(ids, ' + '))
    end)
    if ok and cats ~= nil then
        table.insert(out, cats)
        return out
    end

    LOG('Research Mode: combined category parse failed ('
        .. tostring(n) .. ' ids), adding one by one')
    for i = 1, n do
        local uid = ids[i]
        if type(uid) == 'string' then
            local ok2, c2 = pcall(CATUTILS.ParseEntityCategoryProperly, uid)
            if ok2 and c2 ~= nil then
                table.insert(out, c2)
            end
        end
    end
    return out
end

-- Restore the engine HQ/support-factory gate after our restriction
-- removes. The tier unlock lifts the whole TECH2/TECH3 army restriction
-- and the vanilla cleanup below lifts restrictions from vanilla ids
-- (support factories included) - either way the army restriction
-- (TECH2 + TECH3) * SUPPORTFACTORY goes with it. That restriction is
-- how FAF hides the support-factory upgrade until a HQ of that tier is
-- alive (FactoryManagerBrainComponent re-applies and lifts it on HQ
-- create and destroy). Without the re-assert the upgrade button shows
-- the moment the tier is researched, the factory converts into a
-- support factory and then cannot build anything of that tier (owner
-- bug report 2026-09-27). ReEvaluateHQSupportFactoryRestrictions is
-- the canonical engine path: it re-adds every support restriction and
-- lifts exactly those with a living HQ.
local SUPPORT_GATE_WARNED = false
local SUPPORT_GATE_ARMED = false
local function ReassertSupportGate(army)
    local brain = ArmyBrains[army]
    if brain == nil then return end
    local ok = pcall(function()
        brain:ReEvaluateHQSupportFactoryRestrictions()
    end)
    if not ok and not SUPPORT_GATE_WARNED then
        SUPPORT_GATE_WARNED = true
        LOG('Research Mode: WARN: support factory gate re-evaluate failed'
            .. ' (FAF brain component missing), support factory upgrades'
            .. ' may ignore HQ presence')
    end
    if ok and not SUPPORT_GATE_ARMED then
        SUPPORT_GATE_ARMED = true
        LOG('Research Mode: support factory gate armed (a support factory'
            .. ' upgrade now needs a living HQ of that tier)')
    end
end

-- Remove side locks from vanilla units: mod unit locks can spread to
-- vanilla blueprints through upgrade chains. Everything excessive is
-- removed from vanilla EXCEPT units still locked by tiers.
local function CleanupVanilla(army)
    if RST.vanillaExpr == nil then return end
    local st = S.army[army]
    if st == nil then return end
    local expr = '(' .. RST.vanillaExpr .. ')'
    -- With tier research disabled every tier counts as unlocked from
    -- the start: nothing may stay locked on vanilla units (owner bug
    -- report 2026-09-25 - with tiers off the levels are forever 0, so
    -- the exclusions below kept vanilla T2/T3/T4 side locks on for
    -- the whole game).
    if OPT == nil or OPT.tiers then
        if (st.levels['tier2'] or 0) < 1 then
            expr = expr .. ' - TECH2'
        end
        if (st.levels['tier3'] or 0) < 1 then
            expr = expr .. ' - TECH3 - EXPERIMENTAL'
        end
    end
    -- called from threads: a parse error must not kill the thread
    local ok, cats = pcall(CATUTILS.ParseEntityCategoryProperly, expr)
    if ok and cats ~= nil then
        ApplyCatsRemove(army, cats)
    end

    -- our removes above also strip the engine support-factory gate
    ReassertSupportGate(army)
end

-- Re-apply locks to not-yet-researched mod units. Needed after a tier
-- unlock: it frees the units of that tier too, including unresearched
-- mod units. The unit re-lock itself only runs with unit research on,
-- but the trailing CleanupVanilla (which re-asserts the engine HQ/
-- support-factory gate) must run in EVERY mode: with unit research off
-- the early return used to skip it, so the tier-2 unlock left the
-- support gate stripped and T1 factories showed the T2 support upgrade
-- with no living HQ (owner bug report 2026-10-16).
local function ReassertUnitLocks(army)
    if not RST.ready or OPT == nil then return end
    local st = S.army[army]
    if st == nil then return end

    if OPT.units and RST.modIds ~= nil then
        local locked = {}
        for i = 1, table.getn(RST.modIds) do
            local uid = RST.modIds[i]
            if (st.levels['U_' .. uid] or 0) < 1 then
                table.insert(locked, uid)
            end
        end
        if table.getn(locked) > 0 then
            local catsList = ParseIdsToCats(locked)
            for i = 1, table.getn(catsList) do
                ApplyCatsAdd(army, catsList[i])
            end
        end
    end
    CleanupVanilla(army)
end

-- v67 (owner order 17.10, bug reports #16/#17): AI armies receive every
-- mod unit of their OWN faction automatically together with the tier
-- research. M28's own unit research is far too slow (41 purchases in a
-- full owner's game), so the pack's mini-exps and strategic weapons
-- stayed id-locked for whole games while the tier itself was open.
-- Humans keep researching units one by one as before. Implemented as
-- completed levels: the plan walker and ReassertUnitLocks then agree
-- the unit is researched, and the AI plan stops buying it.
local function AIAutoUnlockUnits(army, st, tier)
    if OPT == nil or not OPT.units then return 0 end
    if RST.modIds == nil or DATA == nil then return 0 end
    local faction = st.faction or ''
    local freed = 0
    for i = 1, table.getn(RST.modIds) do
        local uid = RST.modIds[i]
        local rid = 'U_' .. uid
        if (st.levels[rid] or 0) < 1 then
            local bp = __blueprints[uid]
            if bp ~= nil and bp.General ~= nil then
                -- Same faction rule as the plan walker (UnitFactionOk):
                -- unknown faction data lets the unit pass, a known
                -- foreign faction does not.
                local fn = tostring(bp.General.FactionName or '')
                local factionOk = (faction == '' or fn == '' or fn == faction)
                if factionOk
                   and DATA.UnitTierNeeded(DATA.ModUnitTech(bp)) <= tier then
                    st.levels[rid] = 1
                    freed = freed + 1
                    -- 20.11 (owner report "ИИ пытаются исследовать уже
                    -- доступные войска"): freeing the unit for building
                    -- must also drop its pending unit research, or the AI
                    -- burns RP grinding what it already has.
                    for qi = table.getn(st.uqueue), 1, -1 do
                        if st.uqueue[qi] ~= nil and st.uqueue[qi].id == rid then
                            table.remove(st.uqueue, qi)
                        end
                    end
                    -- the per-id restriction survives the tier remove
                    -- (that is what ReassertUnitLocks re-locks), so it
                    -- must be lifted explicitly for each freed unit
                    local ok, cats = pcall(
                        CATUTILS.ParseEntityCategoryProperly, uid)
                    if ok and cats ~= nil then
                        ApplyCatsRemove(army, cats)
                    end
                end
            end
        end
    end
    return freed
end

UnlockTier = function(army, tier)
    if not RST.ready then return end
    if tier == 2 then
        ApplyCatsRemove(army, categories.TECH2)
    elseif tier == 3 then
        -- experimentals unlock together with T3
        ApplyCatsRemove(army, categories.TECH3)
        ApplyCatsRemove(army, categories.EXPERIMENTAL)
    end
    -- v67: the AI tier unlock also frees the faction's mod units up to
    -- this tier (owner order 17.10)
    if S.isHuman[army] ~= true and S.army[army] ~= nil then
        local freed = AIAutoUnlockUnits(army, S.army[army], tier)
        if freed > 0 then
            LOG('Research Mode: army ' .. tostring(army)
                .. ' (AI) auto-unlocked ' .. tostring(freed)
                .. ' mod units with tier ' .. tostring(tier))
        end
    end
    -- TSK gate bridge: the tier purchase completes the matching TSK
    -- researches (units and ACU enhancement unlocks) for this army.
    TSKBridgeUnlockTier(army, tier, true)
    ReassertUnitLocks(army)
    SyncRestrictions()
    LOG('Research Mode: army ' .. tostring(army)
        .. ' unlocked tech tier ' .. tostring(tier))
end

UnlockUnit = function(army, uid)
    if not RST.ready then return end
    -- called from threads: keep it pcall-wrapped
    local ok, cats = pcall(CATUTILS.ParseEntityCategoryProperly, uid)
    if ok and cats ~= nil then
        ApplyCatsRemove(army, cats)
    end
    SyncRestrictions()
end

-- ---------------------------------------------------------------------
-- TSK gate bridge: Research Mode tiers drive the TSK research gates.
-- Every RESEARCHLOCKED unit carries a generated '<id>rnd' research
-- (hook/lua/system/Blueprints.lua) and is build-blocked by its own ID
-- until that research completes (TSKResearchDone + the per-army
-- restriction table). The bridge completes those researches IN BATCH
-- when the matching RM tier opens: tier 1 at game start (RM has no
-- tier-1 purchase step), tiers 2/3 from the panel purchase - tier 3
-- opens TECH3 + experimentals + TECH4 together, like RM's own unlock.
-- Commander enhancement unlock researches (tsk<prefix>9<tech>00) ride
-- the same lists by their plate number; completing one also drops the
-- per-army enhancement restriction so the button reappears on already
-- built ACUs. On a tier purchase the army's RM unit locks (U_<id>)
-- follow for the freed units, so ONE purchase opens the tier in BOTH
-- systems. Faction rule is the same as everywhere else in the mod: a
-- known foreign-faction research never completes for this army.
-- ---------------------------------------------------------------------
local TSKBridge = { ready = false, t1 = {}, t2 = {}, t3 = {}, enh2 = {}, enh3 = {} }

local function TSKBridgeBuild()
    if TSKBridge.ready then return end
    TSKBridge.ready = true
    for id, bp in pairs(__blueprints) do
        local sid = string.lower(tostring(id))
        local isUnitResearch = string.sub(sid, -3) == 'rnd'
        local isEnhResearch = string.sub(sid, 1, 3) == 'tsk'
            and string.sub(sid, 7, 7) == '9' and string.sub(sid, -2) == '00'
        if (isUnitResearch or isEnhResearch) and type(bp) == 'table'
           and not (bp.Categories and table.find(bp.Categories, 'TSKBROKENQUARANTINE')) then
            local fac = string.upper(tostring(
                (bp.General and bp.General.FactionName) or ''))
            if isEnhResearch then
                local tech = tonumber(string.sub(sid, 8, 10)) or 0
                if tech >= 800 and tech < 900 then
                    local n = tech - 800
                    if n >= 31 then
                        table.insert(TSKBridge.enh3, { rid = sid, fac = fac })
                    elseif n >= 21 then
                        table.insert(TSKBridge.enh2, { rid = sid, fac = fac })
                    end
                end
            elseif isUnitResearch and bp.ResearchId ~= nil then
                local ref = __blueprints[string.lower(tostring(bp.ResearchId))]
                local cats = (ref and ref.Categories) or bp.Categories or {}
                if ref ~= nil and ref.General ~= nil and fac == '' then
                    fac = string.upper(tostring(ref.General.FactionName or ''))
                end
                local tier = 1
                if table.find(cats, 'TECH3') or table.find(cats, 'EXPERIMENTAL')
                   or table.find(cats, 'TECH4') then
                    tier = 3
                elseif table.find(cats, 'TECH2') then
                    tier = 2
                end
                local entry = { rid = sid, uid = string.lower(tostring(bp.ResearchId)), fac = fac }
                if tier == 2 then
                    table.insert(TSKBridge.t2, entry)
                elseif tier == 3 then
                    table.insert(TSKBridge.t3, entry)
                else
                    table.insert(TSKBridge.t1, entry)
                end
            end
        end
    end
    LOG('Research Mode: TSK gate bridge ready (T1=' .. table.getn(TSKBridge.t1)
        .. ' T2=' .. table.getn(TSKBridge.t2) .. ' T3=' .. table.getn(TSKBridge.t3)
        .. ' enh T2=' .. table.getn(TSKBridge.enh2)
        .. ' enh T3=' .. table.getn(TSKBridge.enh3) .. ')')
end

-- The ACU enhancement KEY (the button name) of an enhancement unlock
-- research id, from the blueprint-built map (inverted lookup).
local function TSKBridgeEnhKey(rid)
    local map = rawget(_G, 'TSKEnhancementResearchMap')
    if map == nil then return nil end
    for _p, m in pairs(map) do
        for key, r2 in pairs(m) do
            if string.lower(tostring(r2)) == rid then return key end
        end
    end
    return nil
end

-- Complete every TSK research of the tiers the army has reached.
-- setLevels: also mark the RM unit locks (U_<id>) of the freed units as
-- done (tier purchases); the start call passes false so the tech-1 mod
-- units keep their RM per-unit research for humans.
TSKBridgeUnlockTier = function(army, tier, setLevels)
    if not RST.ready or CATUTILS == nil then return end
    local tierN = tonumber(tier) or 0
    if tierN < 1 then return end
    TSKBridgeBuild()

    local st = S.army[army]
    local faction = (st and st.faction) or ''
    local done = rawget(_G, 'TSKResearchDone') or {}
    _G.TSKResearchDone = done
    done[army] = done[army] or {}

    local seen = {}
    local uids = {}
    local rids = {}
    local enhKeys = {}
    local nNew = 0

    local function FactionOk(fac)
        return faction == '' or fac == '' or fac == faction
    end

    local function TakeUnit(list)
        for i = 1, table.getn(list) do
            local e = list[i]
            if not seen[e.rid] then
                seen[e.rid] = true
                table.insert(rids, e.rid)
                if FactionOk(e.fac) then
                    if done[army][e.rid] ~= true then
                        done[army][e.rid] = true
                        nNew = nNew + 1
                    end
                    if e.uid ~= nil then
                        table.insert(uids, e.uid)
                        if setLevels and st ~= nil and RST.modSet ~= nil
                           and RST.modSet[e.uid] then
                            st.levels['U_' .. e.uid] = 1
                        end
                    end
                end
            end
        end
    end

    local function TakeEnh(list)
        for i = 1, table.getn(list) do
            local e = list[i]
            if not seen[e.rid] then
                seen[e.rid] = true
                table.insert(rids, e.rid)
                if FactionOk(e.fac) then
                    if done[army][e.rid] ~= true then
                        done[army][e.rid] = true
                        nNew = nNew + 1
                    end
                    local key = TSKBridgeEnhKey(e.rid)
                    if key ~= nil then table.insert(enhKeys, key) end
                end
            end
        end
    end

    TakeUnit(TSKBridge.t1)
    if tierN >= 2 then
        TakeUnit(TSKBridge.t2)
        TakeEnh(TSKBridge.enh2)
    end
    if tierN >= 3 then
        TakeUnit(TSKBridge.t3)
        TakeEnh(TSKBridge.enh3)
    end

    -- Build restrictions: the per-ID blocks of the completed researches
    -- go away in combined calls (the same pair the per-item path uses).
    if table.getn(uids) > 0 then
        local catsList = ParseIdsToCats(uids)
        for i = 1, table.getn(catsList) do
            ApplyCatsRemove(army, catsList[i])
        end
    end

    -- Enhancement buttons on ALREADY BUILT commanders: drop the per-army
    -- restriction of every enhancement whose research just completed.
    if table.getn(enhKeys) > 0 then
        pcall(function()
            local ecom = import('/lua/enhancementcommon.lua')
            for i = 1, table.getn(enhKeys) do
                pcall(ecom.RemoveRestriction, enhKeys[i], army)
            end
        end)
    end

    -- The restriction bookkeeping of the TSK panel: unlocked unit ids
    -- leave the per-army table, the completed research ids enter it
    -- (done researches cannot be queued again).
    pcall(function()
        local get = rawget(_G, 'GetRestrictions')
        local set = rawget(_G, 'SetRestrictions')
        if get == nil or set == nil then return end
        local ok, r = pcall(get)
        if ok and type(r) == 'table' then
            r.PerArmy = r.PerArmy or {}
            r.PerArmy[army] = r.PerArmy[army] or {}
            for i = 1, table.getn(uids) do
                r.PerArmy[army][uids[i]] = nil
            end
            for i = 1, table.getn(rids) do
                r.PerArmy[army][rids[i]] = true
            end
            pcall(set, r)
        end
    end)

    -- Drop pending TSK queue entries of the completed researches.
    local purge = rawget(_G, 'TSKQueuePurge')
    if purge ~= nil then
        for i = 1, table.getn(rids) do
            pcall(purge, army, rids[i])
        end
    end
    local sweep = rawget(_G, 'TSKResearchBuffSweep')
    if sweep ~= nil then pcall(sweep) end

    if nNew > 0 then
        LOG('Research Mode: TSK gate bridge: army ' .. tostring(army)
            .. ' tier ' .. tostring(tierN) .. ' completed ' .. tostring(nNew)
            .. ' TSK researches (' .. tostring(table.getn(uids))
            .. ' units unlocked)')
    end
end

local function InitRestrictions()
    GAME = import('/lua/game.lua')
    CATUTILS = import('/lua/sim/categoryutils.lua')

    local list = DATA.CollectModUnits()
    RST.modIds = {}
    for i = 1, table.getn(list) do
        -- safety: non-string ids are dropped at every level
        if type(list[i].id) == 'string' then
            table.insert(RST.modIds, list[i].id)
        end
    end
    RST.modSet = {}
    for i = 1, table.getn(RST.modIds) do
        RST.modSet[RST.modIds[i]] = true
    end

    local vanillaIds = {}
    for id, _v in import('/mods/tsk/data/vanillaids.lua').VANILLA_IDS do
        table.insert(vanillaIds, id)
    end
    table.sort(vanillaIds)
    RST.vanillaExpr = table.concat(vanillaIds, ' + ')

    -- check that the category assembles at all (once, at start)
    local probe = CATUTILS.ParseEntityCategoryProperly(RST.vanillaExpr)
    RST.ready = (probe ~= nil)
    LOG('Research Mode: locked mod units: '
        .. tostring(table.getn(RST.modIds))
        .. ', vanilla ids: ' .. tostring(table.getn(vanillaIds)))
    -- build marker: support-factory gate hotfix (v66)
    LOG('Research Mode: build v66 (2026-10-16): support factory gate '
        .. 're-assert now also runs with unit research off')
    -- build marker v67 (2026-10-17, bug reports #16/#17/#20/#26 + #balance 17.10)
    LOG('Research Mode: build v67 (2026-10-17): AI auto-unlocks its '
        .. 'faction mod units with the tier; upgrade-chain storages are '
        .. 'researchable again; production recalc keeps enhancement '
        .. 'bonuses; research regen is fixed per tech tier (2/5/12/30, '
        .. 'sACU/ACU 8 HP/s per level) instead of percent of max health')
    -- build marker v69 (22.10, queue tasks 13-16/20/22): parallel slots
    -- = research kinds; per-buff lobby power/price graphs; templates
    -- window (presets + local queue editor); sappers out of the table
    LOG('Research Mode: build v69 (2026-10-22): parallel cap = research '
        .. 'kinds; per-buff x0.1-x10 power/price lobby knobs; templates '
        .. 'window with presets and the local queue editor (RSR_Template); '
        .. 'field engineers (sappers) left the research table')
    -- build marker v72 (23.10, owner order): sACUs left the research
    -- table - a vanilla FAF class: FAF ships sACU PRESETS
    -- (EnhancementPresets/USEBUILDPRESETS in the sACU blueprint) and
    -- the engine exposes each preset as its own unit; those ids are
    -- not in VANILLA_IDS and leaked into the research table
    LOG('Research Mode: build v72 (2026-10-23): sACUs (SUBCOMMANDER / '
        .. 'USEBUILDPRESETS presets) left the research table - vanilla '
        .. 'quantum gate units')
    -- build marker v73 (24.10, owner report): lobby buff toggles - the
    -- synced off-table was an id ARRAY no key lookup could match (the
    -- panel never hid lobby-disabled buffs); five missing section
    -- toggles added (BASE/ACU/ECON/INTEL/SPEC)
    LOG('Research Mode: build v73 (2026-10-24): Sync off table is a MAP '
        .. 'now; toggles for BASE/ACU/ECON/INTEL/SPEC added')
    -- build marker v74 (24.10, owner order "keep everything"): two new
    -- sections - SUPPORT (30 actives: strikes/summons/intel, sim-side
    -- cooldowns, ping targeting, vision rule) and ABILITY (40
    -- passives: veteran auras + event hooks). 5 tabs, own caster units.
    LOG('Research Mode: build v74 (2026-10-24): SUPPORT + ABILITY '
        .. 'sections online (70 researches, 5 tabs)')
    -- build marker v75 (24.10 hotfix, game-28003357): the v74
    -- abilityui module surface was invisible to the import sandbox
    -- (inner ABUI table) - panel.lua died at EnsurePageWins and took
    -- the flask/RP readout with it; module-global surface + pcalled
    -- panel calls now
    LOG('Research Mode: build v75 (2026-10-24): abilityui surface '
        .. 'fixed - panel build survives submodule errors')
    -- build marker v77 (24.10, owner draft "DarkLegacyAI-research
    -- presets"): CONFIG.AI.Profiles fully reworked - three phases
    -- with >= 25 research steps per tier for every AI personality
    LOG('Research Mode: build v77 (2026-10-24): AI research presets '
        .. 'reworked (3 phases, 25+ steps per tier, 8 personalities)')
end

-- Starting locks of every army: tiers + all mod units.
--
-- v29: AI armies are locked EXACTLY like human ones (owner order
-- 2026-10-01: the AI must play the research panel on equal footing).
-- What changed vs the broken v19-era behavior is the protection: the
-- sim-side order filter in hook/lua/sim/Unit.lua drops AI build orders
-- for locked blueprints BEFORE they reach the engine, so a stock AI
-- (M28) no longer slams into the tier lock with a retry loop (~2800
-- rejected T2 factory/mex attempts in 8 minutes crashed
-- game_27879378). See BuildLocked below and the AIThread tier
-- priority.
local function ApplyStartRestrictions()
    if not RST.ready then return end
    local catsList = ParseIdsToCats(RST.modIds)
    for k, army in S.players do
        local _army = army
        if OPT.tiers then
            ApplyCatsAdd(_army, categories.TECH2)
            ApplyCatsAdd(_army, categories.TECH3)
            ApplyCatsAdd(_army, categories.EXPERIMENTAL)
        end
        -- Mod units stay free when unit research is disabled in the
        -- lobby (owner bug report 2026-09-25: the locks were applied
        -- unconditionally, so mod units stayed unbuildable with the
        -- mode off - a cheat-panel T4 spawn was blocked by them).
        if OPT.units and table.getn(catsList) > 0 then
            for i = 1, table.getn(catsList) do
                ApplyCatsAdd(_army, catsList[i])
            end
        end
        CleanupVanilla(_army)
    end
    SyncRestrictions()
end

-- ---------------------------------------------------------------------
-- Full upgrade reset of an army
-- ---------------------------------------------------------------------
-- The buff queue is cancelled with a full refund of what was paid
-- (like RMB); completed levels return CONFIG.ResetRefund (80%) of the
-- paid price. Tiers, units and VETERANCY are NOT reset - those are
-- unlocks, not upgrades, and engine veteran levels cannot be taken
-- back anyway (v13: real AddVetLevel levels are irreversible).
-- Buffs are removed by re-applying multiplier 1.0: the buff
-- engine is idempotent and absolute.
local function ResetArmy(army)
    local st = S.army[army]
    if st == nil then return end

    local brain = ArmyBrains[army]
    if brain == nil or brain:IsDefeated() then return end

    local had = (st.total > 0) or (table.getn(st.queue) > 0)
    if not had then return end

    local frac = C.ResetRefund or 0.8
    if frac < 0 then frac = 0 end
    if frac > 1 then frac = 1 end

    -- buff queue: refund everything actually paid
    for i = table.getn(st.queue), 1, -1 do
        RefundEntry(army, st, st.queue[i])
        table.remove(st.queue, i)
    end

    -- completed levels: share of the paid price (prices are
    -- deterministic). Keep unlocked tiers and researched units.
    local refundRp = 0
    local refundMass = 0
    local refundEnergy = 0
    local keepLevels = {}
    for id, lvl in st.levels do
        local _id, _lvl = id, lvl
        local def = DATA.Find(_id)
        local keep = false
        if string.sub(_id, 1, 2) == 'U_' then
            keep = true
        elseif def ~= nil and def.classes ~= nil
               and def.classes[1] == 'TIER' then
            keep = true
        elseif def ~= nil and def.stats ~= nil and def.stats[1] ~= nil
               and def.stats[1].stat == 'VETERAN' then
            -- engine veteran levels are irreversible: keep them (and
            -- no refund for them, the stars stay on the units)
            keep = true
        end
        if keep then
            keepLevels[_id] = _lvl
        elseif def ~= nil and _lvl > 0 then
            for i = 1, _lvl do
                refundRp = refundRp + DATA.RpCostOf(def, i) * frac
                local m, e = DATA.CostOf(def, i)
                refundMass = refundMass + m * frac
                refundEnergy = refundEnergy + e * frac
            end
        end
    end

    st.levels = keepLevels
    st.total = 0
    RecomputeStats(st)
    PublishCostMods()

    if IsRes() then
        -- mass refunds go to the kill bank, energy to storage
        st.bank = st.bank + math.floor(refundMass + 0.5)
        pcall(function()
            brain:GiveResource('ENERGY', math.floor(refundEnergy + 0.5))
        end)
    else
        st.rp = st.rp + math.floor(refundRp + 0.5)
    end

    if A ~= nil then
        A.ApplyArmy(army, st)
    end
    S.dirty = true

    LOG('Research Mode: army ' .. tostring(army)
        .. ' reset upgrades, refund '
        .. (IsRes() and (tostring(math.floor(refundMass + 0.5)) .. ' mass to bank')
                     or (tostring(math.floor(refundRp + 0.5)) .. ' RP')))
end

-- ---------------------------------------------------------------------
-- Single-upgrade reset (v68, owner order 2026-10-18: a RESET button
-- under every buff card)
-- ---------------------------------------------------------------------
-- Same rules as ResetArmy but for ONE buff: its queue entries refund
-- fully, its finished levels refund CONFIG.ResetRefund (80%). Tiers,
-- units and VETERANCY are not resettable this way (irreversible
-- unlocks) - the UI only offers the button on buff cards, and the sim
-- re-checks the kind anyway.
local function ResetBuff(army, id)
    local st = S.army[army]
    if st == nil then return end
    if id == nil then return end

    local brain = ArmyBrains[army]
    if brain == nil or brain:IsDefeated() then return end

    local def = DATA.Find(id)
    if def == nil then return end
    if string.sub(id, 1, 2) == 'U_' then return end
    if def.classes ~= nil and def.classes[1] == 'TIER' then return end
    if def.stats ~= nil and def.stats[1] ~= nil
       and def.stats[1].stat == 'VETERAN' then return end

    local lvl = st.levels[id] or 0
    local removed = 0
    for i = table.getn(st.queue), 1, -1 do
        if st.queue[i].id == id then removed = removed + 1 end
    end
    if lvl <= 0 and removed <= 0 then return end

    local frac = C.ResetRefund or 0.8
    if frac < 0 then frac = 0 end
    if frac > 1 then frac = 1 end

    -- this buff's queue entries: full refund of what was paid
    for i = table.getn(st.queue), 1, -1 do
        if st.queue[i].id == id then
            RefundEntry(army, st, st.queue[i])
            table.remove(st.queue, i)
        end
    end

    -- finished levels: share of the paid price (deterministic prices)
    local refundRp = 0
    local refundMass = 0
    local refundEnergy = 0
    if lvl > 0 then
        for i = 1, lvl do
            refundRp = refundRp + DATA.RpCostOf(def, i) * frac
            local m, e = DATA.CostOf(def, i)
            refundMass = refundMass + m * frac
            refundEnergy = refundEnergy + e * frac
        end
        st.levels[id] = nil
        st.total = (st.total or 0) - lvl
        if st.total < 0 then st.total = 0 end
    end

    RecomputeStats(st)
    PublishCostMods()

    if IsRes() then
        st.bank = st.bank + math.floor(refundMass + 0.5)
        pcall(function()
            brain:GiveResource('ENERGY', math.floor(refundEnergy + 0.5))
        end)
    else
        st.rp = st.rp + math.floor(refundRp + 0.5)
    end

    if A ~= nil then
        A.ApplyArmy(army, st)
    end
    S.dirty = true

    LOG('Research Mode: army ' .. tostring(army) .. ' reset upgrade '
        .. tostring(id) .. ' (levels ' .. tostring(lvl) .. ', queue '
        .. tostring(removed) .. '), refund '
        .. (IsRes() and (tostring(math.floor(refundMass + 0.5)) .. ' mass to bank')
                     or (tostring(math.floor(refundRp + 0.5)) .. ' RP')))
end

-- ---------------------------------------------------------------------
-- Army build power and research speed
-- ---------------------------------------------------------------------

local function ArmyBpSpeed(army, st)
    -- Recompute at most once a second and only with something running.
    if Now() - st.bpAt < 1 then return st.speed end
    st.bpAt = Now()

    local bp = 0
    local brain = ArmyBrains[army]
    if brain ~= nil and not brain:IsDefeated() then
        pcall(function()
            -- engineers (incl. ACU/SACU) and factories. requireBuilt.
            local units = brain:GetListOfUnits(
                categories.ENGINEER + categories.FACTORY, false, true)
            if units ~= nil then
                for i = 1, table.getn(units) do
                    local u = units[i]
                    if Alive(u) then
                        local r = 0
                        pcall(function() r = u:GetBuildRate() or 0 end)
                        bp = bp + r
                    end
                end
            end
        end)
    end
    st.bpCache = bp

    local speed = 1 + bp / (C.BpSpeedPer or 800)
    local cap = C.BpSpeedMax or 5
    if speed > cap then speed = cap end
    if speed < 1 then speed = 1 end
    st.speed = speed
    return speed
end

-- ---------------------------------------------------------------------
-- Sync publishing
-- ---------------------------------------------------------------------

local function CopyQueue(list)
    local out = {}
    for i = 1, table.getn(list) do
        local q = list[i]
        table.insert(out, {
            id      = q.id,
            level   = q.level,
            rp      = q.rp,
            paidRp  = (q.paidRp or 0),
            mass    = q.mass,
            energy  = q.energy,
            paidMass   = (q.paidMass or 0),
            paidEnergy = (q.paidEnergy or 0),
            paidBankM  = (q.paidBankM or 0),
            paidBankE  = (q.paidBankE or 0),
            stalled = (q.stalled == true),
            paused  = (q.paused == true),
            left    = q.left,
            total   = (q.total or q.duration),
        })
    end
    return out
end

-- v56 (owner order 2026-10-07, queue task 3): the alliance map for
-- the transfer window. The SIM is the single source of truth - the UI
-- may only offer armies this function marked as allies.
local function AlliesOf(army)
    local res = {}
    local brain = ArmyBrains[army]
    if brain == nil then return res end
    for k, other in S.players do
        local _k, _other = k, other
        if _other ~= army and S.army[_other] ~= nil then
            local ok = false
            pcall(function()
                -- v59: FAF has NO brain:IsAlly() method - only the
                -- GLOBAL IsAlly(army, other). The old call silently
                -- failed inside this pcall, so the ally map was always
                -- empty and the transfer window showed nobody.
                ok = (IsAlly(army, _other) == true)
            end)
            if ok then res[_other] = true end
        end
    end
    return res
end

local function PublishTick()
    Sync.RSR = Sync.RSR or {}

    local out = {}
    for k, army in S.players do
        local _k, _army = k, army
        local st = S.army[_army]
        if st ~= nil then
            -- Copies, not references: Sync leaves for the UI and must
            -- not look at mutating sim tables.
            local levels = {}
            for id, lvl in st.levels do
                local _id, _lvl = id, lvl
                levels[_id] = _lvl
            end
            local activeTotal, activeLeft = nil, nil
            local q = st.queue[1]
            if q ~= nil and q.left ~= nil then
                activeTotal = q.total or q.duration
                activeLeft  = q.left
            end
            local activeTTotal, activeTLeft = nil, nil
            local tq = st.tqueue[1]
            if tq ~= nil and tq.left ~= nil then
                activeTTotal = tq.total or tq.duration
                activeTLeft  = tq.left
            end
            out[_army] = {
                levels       = levels,
                queue        = CopyQueue(st.queue),
                tqueue       = CopyQueue(st.tqueue),
                uqueue       = CopyQueue(st.uqueue),
                abCd         = (AB ~= nil and AB.Cds(_army)) or {},
                abErr        = (AB ~= nil and AB.Err(_army)) or nil,
                activeTotal  = activeTotal,
                activeLeft   = activeLeft,
                activeTTotal = activeTTotal,
                activeTLeft  = activeTLeft,
                speed       = st.speed,
                bp          = st.bpCache,
                rp          = math.floor(st.rp + 0.5),
                rpRate      = st.rpRate,
                -- v85: net (real balance growth) and drain (what the active
                -- queues eat) next to the gross rate - see IncomeThread
                netRate     = st.netRate,
                drainRate   = st.drainRate,
                rpIncome    = st.rpIncome,
                rpKills     = st.rpKills,
                bank        = math.floor(st.bank + 0.5),
                bankGained  = st.bankGained,
                killTotal   = st.killTotal,
                allies     = AlliesOf(_army),
                faction     = st.faction,
                enhBlock    = EnhBlockListOf(st),
                paused      = {
                    buff = (st.paused.buff == true),
                    tier = (st.paused.tier == true),
                    unit = (st.paused.unit == true),
                },
            }
        end
    end
    Sync.RSR.Tick = out
    -- Effective settings (the lobby can change them): the panel shows
    -- prices and statuses exactly as the sim computes them.
    Sync.RSR.Cfg = {
        economy     = (OPT ~= nil and OPT.economy) or 'rp',
        tiers       = (OPT ~= nil and OPT.tiers) or false,
        units       = (OPT ~= nil and OPT.units) or false,
        costMult    = C.CostMult or 1,
        incomePct   = OPT.incomePct or 0.2,
        killPct     = OPT.killPct or 0.25,
        unitMult    = C.Units.RpMult or 1,
        instantMult = C.Rp.InstantMult or 1.25,
        energyRatio = C.Res.EnergyRatio or 40,
        tierCost    = C.TierCostMult or 1,
        tierTime    = C.TierTimeMult or 1,
        buffCost    = C.BuffCostMult or 1,
        buffPower   = C.BuffPowerMult or 1,
        -- v69 (task 22): per-buff fine multipliers for the panel's own
        -- price/effect math (researches.lua CONFIG mirrors them).
        buffPow     = C.BuffPower or {},
        buffPrc     = C.BuffPrice or {},
        -- v73 fix (owner report 24.10): publish the MAP (id -> true),
        -- not the id ARRAY - the panel and the templates picker look
        -- entries up BY KEY (cfg.off[id] == true) and never matched a
        -- plain list, so lobby-disabled buffs stayed visible/buyable.
        off         = (OPT ~= nil and OPT.off) or {},
    }
end

-- ---------------------------------------------------------------------
-- Threads
-- ---------------------------------------------------------------------

-- One pass of a repeating thread that must never die: a ForkThread
-- that throws dies silently and forever, and later it looks like "the
-- mod stopped working". Errors are reported once.
local GUARD_SEEN = {}
local function Guard(name, fn)
    local ok, err = pcall(fn)
    if not ok and not GUARD_SEEN[name] then
        GUARD_SEEN[name] = true
        LOG('Research Mode: ERROR in ' .. name .. ': ' .. tostring(err)
            .. ' (reported once)')
    end
    return ok
end

-- Upgrade research progress. v21: DIFFERENT buffs still run in parallel
-- (every distinct id up to ParallelCap at once - v69: the cap equals the
-- number of research kinds, units excluded - each at the FULL army
-- speed), but
-- copies of the SAME buff id are now STRICTLY SEQUENTIAL - only the
-- first non-paused copy of an id drains, the duplicates wait with
-- q.left == nil (the owner order 2026-09-30: "several buffs of one type
-- must queue up instead of leveling simultaneously"). Pausing the active
-- copy promotes the next copy of that id automatically. Sim tick = 0.1
-- s. Build power accelerates every draining entry. The queue-level PAUSE
-- stops everything; an entry-level pause stops just that entry.
local function ResearchThread()
    while true do
        WaitTicks(1)
        Guard('ResearchThread', function()
            for k, army in S.players do
                local _k, _army = k, army
                local st = S.army[_army]
                if st ~= nil and not st.paused.buff then
                    local n = table.getn(st.queue)
                    if n > 0 then
                        local speed = ArmyBpSpeed(_army, st)
                        local step = 0.1 * speed
                        -- PASS 1 (forward): pick ONE draining entry per
                        -- unique id - the first non-paused copy of it -
                        -- up to ParallelCap distinct ids (v69: the cap
                        -- equals the number of research kinds, units
                        -- excluded, so effectively every queued kind
                        -- drains). Duplicates stay untouched and keep
                        -- q.left == nil ("waiting").
                        local drainIdx = {}
                        local seen = {}
                        for i = 1, n do
                            local q = st.queue[i]
                            if q.paused ~= true and not seen[q.id] then
                                seen[q.id] = true
                                table.insert(drainIdx, i)
                                if table.getn(drainIdx) >= ParallelCap then break end
                            end
                        end
                        -- PASS 2 (backwards): removals shift the tail.
                        for d = table.getn(drainIdx), 1, -1 do
                            local i = drainIdx[d]
                            local q = st.queue[i]
                            if q ~= nil and q.paused ~= true then
                                if q.left == nil then
                                    q.left  = q.duration
                                    q.total = q.duration
                                    S.dirty = true
                                end
                                -- Progress goes exactly as far as the
                                -- currency allowed: out of currency -
                                -- standing still.
                                local frac = DrainStep(_army, st, q, step)
                                q.left = q.left - step * frac
                                if q.left <= 0 then
                                    st.levels[q.id] = (st.levels[q.id] or 0) + 1
                                    st.total = st.total + 1
                                    LOG('Research Mode: army ' .. tostring(_army)
                                        .. ' finished ' .. tostring(q.id)
                                        .. ' level ' .. tostring(q.level))
                                    table.remove(st.queue, i)
                                    RecomputeStats(st)
                                    PublishCostMods()
                                    if A ~= nil and st.total > 0 then
                                        A.ApplyArmy(_army, st)
                                    end
                                    S.dirty = true
                                end
                            end
                        end
                    else
                        -- nothing running - keep the BP cache fresh for
                        -- the panel (every couple of seconds is enough)
                        if Now() - st.bpAt > 2 then
                            ArmyBpSpeed(_army, st)
                        end
                    end
                end
            end
        end)
    end
end

-- TIER research: own queue, parallel to buffs and units. A tier is
-- NEVER accelerated - strictly its own time. Pause stops both the
-- drain and the progress - the whole queue or the single entry (v17:
-- the tier row of the universal footer).
local function TierThread()
    while true do
        WaitTicks(1)
        Guard('TierThread', function()
            for k, army in S.players do
                local _k, _army = k, army
                local st = S.army[_army]
                if st ~= nil and not st.paused.tier then
                    local q = st.tqueue[1]
                    if q ~= nil and q.paused ~= true then
                        if q.left == nil then
                            q.left  = q.duration
                            q.total = q.duration
                            S.dirty = true
                        end
                        local step = 0.1
                        local frac = DrainStep(_army, st, q, step)
                        q.left = q.left - step * frac
                        if q.left <= 0 then
                            st.levels[q.id] = (st.levels[q.id] or 0) + 1
                            st.total = st.total + 1
                            local wasTier = q.tier
                            LOG('Research Mode: army ' .. tostring(_army)
                                .. ' finished ' .. tostring(q.id))
                            table.remove(st.tqueue, 1)
                            UnlockTier(_army, wasTier or 2)
                            RecomputeStats(st)
                            PublishCostMods()
                            if A ~= nil and st.total > 0 then
                                A.ApplyArmy(_army, st)
                            end
                            S.dirty = true
                        end
                    end
                end
            end
        end)
    end
end

-- UNITS: every queue entry runs IN PARALLEL, each paying its own
-- tariff and accelerated by build power. Pause stops them all - the
-- whole queue or one entry (v17: the universal footer row button).
local function UnitThread()
    while true do
        WaitTicks(1)
        Guard('UnitThread', function()
            for k, army in S.players do
                local _k, _army = k, army
                local st = S.army[_army]
                if st ~= nil and not st.paused.unit then
                    if table.getn(st.uqueue) > 0 then
                        local speed = ArmyBpSpeed(_army, st)
                        local step = 0.1 * speed
                        for i = table.getn(st.uqueue), 1, -1 do
                            local q = st.uqueue[i]
                            if q.paused ~= true then
                                if q.left == nil then
                                    q.left  = q.duration
                                    q.total = q.duration
                                    S.dirty = true
                                end
                                local frac = DrainStep(_army, st, q, step)
                                q.left = q.left - step * frac
                                if q.left <= 0 then
                                    st.levels[q.id] = (st.levels[q.id] or 0) + 1
                                    st.total = st.total + 1
                                    local wasUid = q.uid
                                    LOG('Research Mode: army ' .. tostring(_army)
                                        .. ' finished unit ' .. tostring(q.id))
                                    table.remove(st.uqueue, i)
                                    UnlockUnit(_army, wasUid)
                                    S.dirty = true
                                end
                            end
                        end
                    end
                end
            end
        end)
    end
end

-- RP income (RP economy only): once a second the army gains a share
-- of its mass income (reclaim included). No cap.
-- v55: the FLAT mass income of 'econ_massrate' no longer runs through
-- here. The v53 drip (brain:GiveResource once a second) was invisible
-- in the income readout and silently capped at full storage - with a
-- full bank the payment simply evaporated (that is why the research
-- "did not work"). The flat rate now lives on the extractors
-- themselves as blueprint production (apply.lua ApplyMassFlat):
-- visible in the resource bar, and lost with the mexes, exactly as
-- the owner wants it.
local function IncomeThread()
    while true do
        WaitSeconds(1)
        Guard('IncomeThread', function()
            if OPT == nil then return end
            for k, army in S.players do
                local _k, _army = k, army
                local st = S.army[_army]
                if st ~= nil and not IsRes() then
                    local inc = 0
                    local brain = ArmyBrains[_army]
                    if brain ~= nil and not brain:IsDefeated() then
                        pcall(function()
                            inc = brain:GetEconomyIncome('MASS') or 0
                        end)
                    end
                    local gain = inc * OPT.incomePct
                    -- [RMv90] spec_rpinc (owner order 14.11): the SPEC-
                    -- section passive RP income buff - +20% per level on
                    -- the GROSS gain, so the lobby income coefficient
                    -- keeps its meaning (x2 at L5, x3 at L10)
                    local rpLvl = st.levels['spec_rpinc'] or 0
                    if rpLvl > 0 then
                        gain = gain * (1 + 0.2 * rpLvl)
                    end
                    -- v85 (owner report 11.11): net/drain bookkeeping. The
                    -- panel showed only the gross rate; with a full research
                    -- queue draining in parallel the visible balance growth
                    -- looked like the income option was not applied ("500%
                    -- gives half the mass income"). netRate = real balance
                    -- delta per tick, drainRate = gross - net. Plus a once
                    -- a minute diagnostic line per army so a live log shows
                    -- inc/coef/gain directly.
                    local rpPrev = st.rp or 0
                    if gain > 0 then
                        st.rp = st.rp + gain
                        st.rpIncome = st.rpIncome + gain
                    end
                    st.rpRate = gain
                    local net = (st.rp or 0) - (st.rpPrevTick or rpPrev)
                    st.rpPrevTick = st.rp or 0
                    if net > gain then net = gain end
                    st.netRate = net
                    st.drainRate = gain - net
                    st.diagAt = st.diagAt or 0
                    if GetGameTimeSeconds() - st.diagAt >= 60 then
                        st.diagAt = GetGameTimeSeconds()
                        LOG('RM rp diag: army ' .. tostring(_army)
                            .. ' inc=' .. string.format('%.1f', inc)
                            .. ' coef=' .. string.format('%.2f', OPT.incomePct or 0)
                            .. ' gain=' .. string.format('%.1f', gain)
                            .. ' net=' .. string.format('%.1f', net)
                            .. ' drain=' .. string.format('%.1f', gain - net))
                    end
                end
            end
        end)
    end
end

-- Publish once a second. Sync is wiped after every UI frame, so it is
-- republished regularly, not once.
local function SyncThread()
    while true do
        WaitSeconds(1)
        Guard('SyncThread', function()
            PublishTick()
        end)
    end
end

-- Commanders lose weapon mods from enhancements, defense buildings
-- from adjacency: both get their buffs slowly reasserted.
local function ReassertThread()
    while true do
        WaitSeconds(10)
        Guard('ReassertThread', function()
            for k, army in S.players do
                local _k, _army = k, army
                local st = S.army[_army]
                if st ~= nil and st.total > 0 and A ~= nil then
                    A.ReassertArmy(_army, st)
                end
            end
        end)
    end
end

-- ---------------------------------------------------------------------
-- AI
-- ---------------------------------------------------------------------

-- Weighted pick among candidates. Synchronous Random() only.
local function PickWeighted(candidates)
    local total = 0
    for i = 1, table.getn(candidates) do
        total = total + candidates[i].w
    end
    if total <= 0 then return nil end
    local roll = Random(1, math.floor(total + 0.5))
    local acc = 0
    for i = 1, table.getn(candidates) do
        acc = acc + candidates[i].w
        if roll <= acc then return candidates[i].id end
    end
    return candidates[table.getn(candidates)].id
end

-- v64: weighted pick that ALSO removes the winner from the candidate
-- list, so one fill pass can enqueue several DIFFERENT researches.
local function PickRemove(candidates)
    local total = 0
    for i = 1, table.getn(candidates) do
        total = total + candidates[i].w
    end
    if total <= 0 then return nil end
    local roll = Random(1, math.floor(total + 0.5))
    local acc = 0
    for i = 1, table.getn(candidates) do
        acc = acc + candidates[i].w
        if roll <= acc then return table.remove(candidates, i) end
    end
    return table.remove(candidates, 1)
end

-- v64: the effective buff-queue cap for the AI. CONFIG.QueueMax = 0
-- means "no limit", but the old "(C.QueueMax or 2)" read 0 as a FULL
-- queue (0 >= 0), so BuffFill and DoClassBuffStep returned without ever
-- enqueueing anything - the AI finished its plan and never researched
-- again while banking RP (owner bug report 10.10: the Seraphim AI in
-- game-27932463 stopped at 25:58 with 2M RP and zero buys after that).
local function QueueCap()
    local q = C.QueueMax
    if q == nil or q <= 0 then return 9999 end
    return q
end

-- AI budget gate. RP economy: enough RP. Resource economy: some of
-- EVERY currency the entry actually costs in storage (a third of the
-- price is plenty - the drain is gradual). Since the v27 split entries
-- can be mass-only (buffs), energy-only (units) or dual (tiers), a
-- zero price must not be checked and a nonzero one must not be skipped
-- (the old mass-only check let the AI queue units with zero energy).
local function AIHasBudget(army, st, rpPrice, massPrice, energyPrice)
    if IsRes() then
        local brain = ArmyBrains[army]
        if brain == nil or brain:IsDefeated() then return false end
        if (massPrice or 0) > 0 then
            if StoredOf(brain, 'MASS') <= massPrice * 0.3 then return false end
        end
        if (energyPrice or 0) > 0 then
            if StoredOf(brain, 'ENERGY') <= energyPrice * 0.3 then return false end
        end
        return true
    end
    return st.rp > rpPrice
end

-- v31: AI research plans by M28 personality --------------------------------
--
-- The plan templates live in data/researches.lua (CONFIG.AI.Profiles),
-- keyed by the M28 personality (ScenarioInfo.ArmySetup[].AIPersonality:
-- m28ai/m28aie/m28aiair/m28ailand/m28airush/m28aitech/m28aiturtle/
-- m28ainavy/m28airandom, plus 'cheat' twins). One enqueue per pass; the
-- thread repeats every C.AI.Interval seconds.

-- Roulette order mirrors M28Chat.AssignAIPersonalityAndRating: 1 is the
-- adaptive default, 2..7 the character presets.
local RANDOM_PROFILES = {
    'adaptive', 'air', 'land', 'rush', 'tech', 'turtle', 'navy',
}

-- Class filter of a unit step. LAND/AIR/NAVY are MOBILE units only: a
-- factory carries LAND + STRUCTURE and belongs to the BUILDING step.
-- EXP matches any experimental, ANY matches everything.
-- v34 MINI: the owner's low-tier experimental signature - MOBILE + LAND
-- + DRAGBUILD + NEEDMOBILEBUILD + BUILTBYTIER{1,2,3}ENGINEER, without
-- the EXPERIMENTAL tag. No regular unit of the pack carries this
-- combination; only the pack's mini-experimentals do (land ones here).
-- v35 MGEN: the pack's mass generators - economy structures producing
-- mass, built anywhere on land (NOT on mass spots).
-- v38: MGEN is an EXPLICIT blueprint list - the same set the DarkLegacy
-- DLMassGens driver builds. The old category signature
-- STRUCTURE+ECONOMIC+MASSPRODUCTION-EXPERIMENTAL also matched vanilla
-- mexes (FAF tags them MASSPRODUCTION next to MASSEXTRACTION - the same
-- overlap broke DarkLegacy v31's mex purge) and foreign mods'
-- fabricators, so the AI could have studied a unit nobody builds.
-- v52: the list shrank 6 -> 4 - DarkLegacy v50 moved every generator
-- to T3-mex grade and hid the UEF T1/T2 pair (ueb1103b, ueb1202b)
-- completely (all BUILTBY* stripped), so those two are no longer
-- researchable or buildable at all. The four survivors are TECH3 now:
-- the tier gate below holds them behind the tier3 research.
local MASSGEN_IDS = {
    ueb1302b = true,                                     -- UEF (T3-mex grade)
    uab1103b = true,                                     -- Aeon
    urb1103b = true,                                     -- Cybran
    xsc1501a = true,                                     -- Seraphim
}
local function UnitMatchesClass(bp, class)
    local ch = bp.CategoriesHash
    if ch == nil then return false end
    if class == 'ANY' then return true end
    local structure = (ch.STRUCTURE == true)
    if class == 'BUILDING' then return structure end
    if class == 'MGEN' then
        return MASSGEN_IDS[bp.BlueprintId or ''] == true
    end
    if structure then return false end
    if class == 'EXP' then return ch.EXPERIMENTAL == true end
    if class == 'MINI' then
        if ch.EXPERIMENTAL == true then return false end
        if not (ch.LAND == true and ch.MOBILE == true) then return false end
        if not (ch.DRAGBUILD == true and ch.NEEDMOBILEBUILD == true) then return false end
        if not (ch.BUILTBYTIER1ENGINEER == true
            or ch.BUILTBYTIER2ENGINEER == true
            or ch.BUILTBYTIER3ENGINEER == true) then return false end
        return true
    end
    if class == 'LAND' then return ch.LAND == true end
    if class == 'AIR' then return ch.AIR == true end
    if class == 'NAVY' then return ch.NAVAL == true end
    return false
end

-- Same faction rule as Enqueue: foreign-faction units "do not exist"
-- for this army (researching one would pay for nothing).
local function UnitFactionOk(st, bp)
    if st.faction == nil or st.faction == '' then return true end
    if bp.General == nil or bp.General.FactionName == nil then return true end
    local fn = bp.General.FactionName
    if fn == '' or fn == st.faction then return true end
    return false
end

-- Unresearched, unqueued mod units of the step class for this army.
-- tierNow = false keeps units that sit above the unlocked tier: their
-- presence means "wait for the tier", not "skip the step".
local function UnitStepCandidates(st, class, tierNow)
    local out = {}
    if RST.modIds == nil then return out end
    if OPT ~= nil and not OPT.units then return out end
    for i = 1, table.getn(RST.modIds) do
        local uid = RST.modIds[i]
        local rid = 'U_' .. uid
        if (st.levels[rid] or 0) < 1 and QueuedCount(st, rid) == 0 then
            local bp = __blueprints[uid]
            if bp ~= nil and bp.Economy ~= nil
               and UnitMatchesClass(bp, class)
               and UnitFactionOk(st, bp) then
                local ok = true
                if tierNow and OPT ~= nil and OPT.tiers then
                    local need = DATA.UnitTierNeeded(DATA.ModUnitTech(bp))
                    if need > 1 and (st.levels['tier' .. tostring(need)] or 0) < 1 then
                        ok = false
                    end
                end
                if ok then table.insert(out, uid) end
            end
        end
    end
    return out
end

-- v85 (owner order 11.11): mini-experimentals jump the queue - the
-- cheapest-first sort pushed the pack's signature units to the very end
-- of the plan ("minis researched too late"). Their sort price is halved,
-- so a mini wins against anything up to twice its cost.
local function bIsMiniBp(bp)
    local ch = bp.CategoriesHash
    if ch == nil then return false end
    if ch.EXPERIMENTAL == true then return false end
    if not (ch.LAND == true and ch.MOBILE == true) then return false end
    if not (ch.DRAGBUILD == true and ch.NEEDMOBILEBUILD == true) then return false end
    return true
end

local function fSortPriceOf(bp, urp, um, ue)
    local price = um + ue / (C.Res.EnergyRatio or 40)
    if IsRes() ~= true then price = urp end
    if bIsMiniBp(bp) then price = price * 0.5 end
    return price
end

-- Cheapest affordable candidate of the class. Character first, budget
-- second: the class filter is already applied, the price only ORDERS the
-- candidates (owner order 2026-10-01).
local function EnqueueCheapestUnit(army, st, cands)
    local best, bestPrice = nil, nil
    for i = 1, table.getn(cands) do
        local bp = __blueprints[cands[i]]
        if bp ~= nil then
            local urp = DATA.UnitRpOf(bp)
            local um, ue = DATA.UnitResOf(bp)
            if AIHasBudget(army, st, urp, um, ue) then
                local price = fSortPriceOf(bp, urp, um, ue)
                if bestPrice == nil or price < bestPrice then
                    best = cands[i]
                    bestPrice = price
                end
            end
        end
    end
    if best ~= nil then return Enqueue(army, 'U_' .. best) end
    return false
end

-- v90.4: same as above but WITHOUT the budget gate - used while the
-- AI is parked on a tier research (the tier + buff fill drain mass/
-- energy/RP continuously, so the gated check never passed and the AI
-- researched no units at all for the whole tier duration - owner
-- report 02.11, game-28062571). The research queue drains gradually,
-- so an unaffordable entry simply progresses as resources arrive.
local function EnqueueCheapestUnitAny(army, st, cands)
    local best, bestPrice = nil, nil
    for i = 1, table.getn(cands) do
        local bp = __blueprints[cands[i]]
        if bp ~= nil then
            local urp = DATA.UnitRpOf(bp)
            local um, ue = DATA.UnitResOf(bp)
            local price = fSortPriceOf(bp, urp, um, ue)
            if bestPrice == nil or price < bestPrice then
                best = cands[i]
                bestPrice = price
            end
        end
    end
    if best ~= nil then return Enqueue(army, 'U_' .. best) end
    return false
end

-- One exact research id step: 'done' | 'wait' | 'skip'.
local function DoResearchStep(army, st, id)
    local def = DATA.Find(id)
    if def == nil then return 'skip' end
    -- v58: a lobby-disabled kind is dead for the AI too
    if OPT.off ~= nil and OPT.off[id] == true then return 'skip' end
    if NextLevel(st, id) > DATA.MaxOf(def) then return 'skip' end
    if QueuedCount(st, id) > 0 then return 'wait' end
    local lvl = NextLevel(st, id)
    local rp = DATA.RpCostOf(def, lvl)
    local m, e = DATA.CostOf(def, lvl)
    if not AIHasBudget(army, st, rp, m, e) then return 'wait' end
    if Enqueue(army, id) then return 'done' end
    return 'wait'
end

-- One "any research of the class" step: 'done' | 'wait' | 'skip'.
local function DoClassBuffStep(army, st, class)
    if table.getn(st.queue) >= QueueCap() then return 'wait' end
    local candidates = {}
    local anyLeft = false
    for i = 1, table.getn(DATA.RESEARCH) do
        local def = DATA.RESEARCH[i]
        local isTier = (def.classes ~= nil and def.classes[1] == 'TIER')
        if not isTier and def.classes ~= nil and def.classes[1] == class
           and not (OPT.off ~= nil and OPT.off[def.id] == true) then
            if NextLevel(st, def.id) <= DATA.MaxOf(def) then
                anyLeft = true
                local lvl = NextLevel(st, def.id)
                local rp = DATA.RpCostOf(def, lvl)
                local m, e = DATA.CostOf(def, lvl)
                if AIHasBudget(army, st, rp, m, e) then
                    local w = def.aiWeight or 5
                    if class == 'ECON'
                       and Now() < (C.AI.EarlyEcoMinutes or 4) * 60 then
                        w = w * 3
                    end
                    table.insert(candidates, { id = def.id, w = w })
                end
            end
        end
    end
    if not anyLeft then return 'skip' end
    if table.getn(candidates) <= 0 then return 'wait' end
    local pick = PickWeighted(candidates)
    if pick ~= nil and Enqueue(army, pick) then return 'done' end
    return 'wait'
end

-- Weighted buff fill: after the plan is finished, or while the plan
-- waits on a long tier research (the v29 PRIORITY 3 logic unchanged).
-- v64: the fill now fills the queue UP TO the cap with DIFFERENT ids
-- (the ResearchThread drains at most ParallelCap distinct ids in
-- parallel - v69: the number of research kinds, units excluded - so
-- more than that would only idle) and never bails on the bogus
-- "0 >= 0" queue check - the AI keeps buying buffs without an end,
-- exactly the owner order of 10.10 ("make the AI research forever").
-- v102: the pick is weighted by the army's profile (ProfileWeightOf,
-- defined below - forward declared here).
local ProfileWeightOf
local function BuffFill(army, st)
    local cap = QueueCap()
    if cap > 10 then cap = 10 end
    local candidates = {}
    for i = 1, table.getn(DATA.RESEARCH) do
        local _def = DATA.RESEARCH[i]
        local isTier = (_def.classes ~= nil and _def.classes[1] == 'TIER')
        if not isTier and NextLevel(st, _def.id) <= DATA.MaxOf(_def)
           and not (OPT.off ~= nil and OPT.off[_def.id] == true) then
            local lvl = NextLevel(st, _def.id)
            local rp = DATA.RpCostOf(_def, lvl)
            local m, e = DATA.CostOf(_def, lvl)
            if AIHasBudget(army, st, rp, m, e) then
                local w = _def.aiWeight or 5
                -- early game the AI builds economy
                if _def.classes ~= nil and _def.classes[1] == 'ECON'
                   and Now() < (C.AI.EarlyEcoMinutes or 4) * 60 then
                    w = w * 3
                end
                w = w * ProfileWeightOf(st, _def)
                table.insert(candidates, { id = _def.id, w = w })
            end
        end
    end
    while table.getn(st.queue) < cap and table.getn(candidates) > 0 do
        local pick = PickRemove(candidates)
        if pick == nil or not Enqueue(army, pick.id) then break end
        st.aiBought = st.aiBought + 1
    end
end

-- v102 (26.11, owner: "all AIs research buffs totally randomly, not by
-- their characters and my decisions in the document"): the research
-- plans in CONFIG.AI.Profiles ARE the owner's decisions, but a plan that
-- parks on a tier step (or waits for RP on a unit step) never reaches its
-- doctrine - the generic weighted fill bought the same mix for every
-- character (24-minute match on Desert City: eco, tech, land and adaptive
-- AIs all sat on econ_massrate / base_rof / acu_spd / base_rng / base_dmg).
-- The fill is now led by the doctrine steps of the army's own plan.

-- Buff weight of a research under the army's profile: doctrine ids first
-- (x3 for one mention, x5 for two ...), then the classes the doctrine
-- touches, and the combat domains it does not touch at all are rare
-- (navy buffs for a land army).
ProfileWeightOf = function(st, def)
    if st == nil or st.profW == nil or def == nil or def.classes == nil then
        return 1
    end
    local n = st.profW[def.id] or 0
    if n > 0 then return 1 + 2 * n end
    local cls = def.classes[1]
    if cls ~= nil then
        if st.profRc ~= nil and st.profRc[cls] == true then return 3 end
        if st.profClass ~= nil and st.profClass[cls] == true then return 2 end
        if cls == 'LAND' or cls == 'AIR' or cls == 'NAVY' then return 0.25 end
    end
    return 1
end

-- Doctrine tables of an army from its plan: id -> mentions, class touched.
local function BuildProfileWeights(st)
    st.profW = {}
    st.profClass = {}
    st.profRc = {}
    local plan = st.plan
    if plan == nil then return end
    for i = 1, table.getn(plan) do
        local step = plan[i]
        if step ~= nil then
            if step.r ~= nil then
                st.profW[step.r] = (st.profW[step.r] or 0) + 1
                local def = DATA.Find(step.r)
                if def ~= nil and def.classes ~= nil
                    and def.classes[1] ~= nil then
                    st.profClass[def.classes[1]] = true
                end
            elseif step.rc ~= nil then
                st.profClass[step.rc] = true
                st.profRc[step.rc] = true
            end
        end
    end
end

-- One pass of the doctrine walk: the buff steps of the plan from its
-- current position, in plan order, wrapping back to that position (the
-- parking step itself and everything before it is done; a finished plan
-- cycles from the start). At most 'room' enqueues. Returns how many were
-- bought, whether every doctrine step is maxed out or switched off, and
-- whether a doctrine step is merely waiting for RP.
local function DoctrineFill(army, st, room)
    local plan = st.plan
    if plan == nil then return 0, true, false end
    local n = table.getn(plan)
    local first = st.planIdx or 1
    if first < 1 then first = 1 end
    if first > n then first = 1 end
    if st.doctIdx == nil or st.doctIdx < first or st.doctIdx > n then
        st.doctIdx = first
    end
    local done, left, tried, waiting = 0, false, 0, false
    while done < room and tried < n do
        tried = tried + 1
        local step = plan[st.doctIdx]
        if step ~= nil and not st.planSkip[st.doctIdx] then
            if step.r ~= nil then
                local def = DATA.Find(step.r)
                if def ~= nil
                   and not (OPT.off ~= nil and OPT.off[step.r] == true)
                   and NextLevel(st, step.r) <= DATA.MaxOf(def) then
                    left = true
                    if QueuedCount(st, step.r) == 0 then
                        local lvl = NextLevel(st, step.r)
                        local rp = DATA.RpCostOf(def, lvl)
                        local m, e = DATA.CostOf(def, lvl)
                        if AIHasBudget(army, st, rp, m, e)
                            and Enqueue(army, step.r) then
                            done = done + 1
                            st.aiBought = st.aiBought + 1
                        else
                            waiting = true
                        end
                    end
                end
            elseif step.rc ~= nil then
                -- one level of any research of the class, by aiWeight
                local candidates = {}
                local seen = 0
                for k = 1, table.getn(DATA.RESEARCH) do
                    local def = DATA.RESEARCH[k]
                    if def.classes ~= nil and def.classes[1] == step.rc
                        and not (OPT.off ~= nil and OPT.off[def.id] == true)
                        and NextLevel(st, def.id) <= DATA.MaxOf(def)
                        and QueuedCount(st, def.id) == 0 then
                        left = true
                        seen = seen + 1
                        local lvl = NextLevel(st, def.id)
                        local rp = DATA.RpCostOf(def, lvl)
                        local m, e = DATA.CostOf(def, lvl)
                        if AIHasBudget(army, st, rp, m, e) then
                            table.insert(candidates,
                                { id = def.id, w = def.aiWeight or 5 })
                        end
                    end
                end
                local pick = PickWeighted(candidates)
                if pick ~= nil and Enqueue(army, pick) then
                    done = done + 1
                    st.aiBought = st.aiBought + 1
                elseif seen > 0 then
                    waiting = true
                end
            end
        end
        st.doctIdx = st.doctIdx + 1
        if st.doctIdx > n then st.doctIdx = first end
    end
    return done, (not left), waiting
end

-- The AI fill: doctrine first (it keeps its share of the queue), the
-- weighted fill takes the rest. A doctrine step that only waits for RP
-- keeps the whole queue to the doctrine - a cheaper random buff would
-- bring the old random research back through the side door.
local function ProfileFill(army, st)
    local cap = QueueCap()
    if cap > 10 then cap = 10 end
    local room = cap - table.getn(st.queue)
    if room <= 0 then return end
    local doctRoom = math.ceil(cap * (C.AI.DoctrineShare or 0.7))
    if doctRoom < 1 then doctRoom = 1 end
    if doctRoom > room then doctRoom = room end
    local done, exhausted, waiting = DoctrineFill(army, st, doctRoom)
    if waiting then return end
    BuffFill(army, st)
end

-- One pass over the army research plan: at most ONE new enqueue per
-- pass. Skipped steps (no candidates for the faction) are remembered
-- per army. Returns 'hold' (plan is mid-step), 'fill-tier' (plan waits
-- on a tier research - run the buff fill meanwhile) or 'fill' (the
-- plan is finished, the fill takes over).
local function ProcessPlan(army, st)
    local plan = st.plan
    if plan == nil then return 'fill' end
    local n = table.getn(plan)
    local i = st.planIdx
    while i <= n do
        local step = plan[i]
        if st.planSkip[i] then
            i = i + 1
        elseif step.t ~= nil then
            local id = 'tier' .. tostring(step.t)
            if (st.levels[id] or 0) >= 1 then
                i = i + 1
            elseif not OPT.tiers then
                -- v102 (26.11, owner: "all AIs research buffs totally
                -- randomly, not by their characters"): tiers switched off
                -- in the lobby can never be researched (Enqueue refuses
                -- them), but the plan still parked on this step forever
                -- (evening match 28174649: all seven AIs in mode=fill-tier
                -- step=2 to the end) and the generic random fill was the
                -- only buyer. Walk on - the doctrine steps follow.
                i = i + 1
            else
                -- NO storage gate on tiers: the v29 starvation fix
                -- (game_27879378 - not one tier finished in 11 minutes
                -- under the old 30%-of-price-in-storage check).
                if QueuedCount(st, id) == 0 then
                    Enqueue(army, id)
                end
                -- v90.4 (owner test 31.10, EASY: tiers first but the
                -- AI researched NO units for the whole tier drain) -
                -- while parked on the tier, keep UNIT research flowing
                -- from the upcoming plan steps (current tiers only,
                -- one per pass, same queue cap as the walker).
                local j = i + 1
                while j <= n do
                    local ustep = plan[j]
                    if ustep ~= nil and ustep.u ~= nil
                        and not st.planSkip[j] then
                        local cands = UnitStepCandidates(st,
                            ustep.u, true)
                        if table.getn(cands) > 0 then
                            if table.getn(st.uqueue)
                                < (C.AI.QueueMax or 3) then
                                -- v90.4b: no budget gate here - the
                                -- tier park would otherwise never
                                -- afford units (mass/RP both drained)
                                EnqueueCheapestUnitAny(army, st, cands)
                            end
                            break
                        end
                    end
                    j = j + 1
                end
                st.planIdx = i
                return 'fill-tier'
            end
        elseif step.u ~= nil then
            local nowCands = UnitStepCandidates(st, step.u, true)
            if table.getn(nowCands) > 0 then
                if table.getn(st.uqueue) < (C.AI.QueueMax or 3)
                   and EnqueueCheapestUnit(army, st, nowCands) then
                    i = i + 1
                    st.planIdx = i
                    st.unitFail = {}
                else
                    -- v85.1 (owner FFA-16 report 27.10: 30 minutes of
                    -- mode=hold, bought=0, rp=685): unit researches cost
                    -- hundreds of RP; a thin FFA economy NEVER affords
                    -- the step's cheapest unit and the plan froze on it
                    -- forever. Three misses (~36 s) skip the step, and
                    -- meanwhile 'fill' lets the buff fill spend the RP.
                    if st.unitFail == nil then st.unitFail = {} end
                    st.unitFail[i] = (st.unitFail[i] or 0) + 1
                    if st.unitFail[i] >= 3 then
                        st.planSkip[i] = true
                        st.unitFail[i] = nil
                    else
                        st.planIdx = i
                        return 'fill'
                    end
                end
                st.planIdx = i
                return 'hold'
            end
            -- No candidates inside the unlocked tiers: either they all
            -- sit behind a tier lock (wait) or the faction has none of
            -- the class at all (skip the step forever).
            local everCands = UnitStepCandidates(st, step.u, false)
            if table.getn(everCands) <= 0 then
                st.planSkip[i] = true
            else
                -- v51 deadlock fix (owner bug report 2026-10-04: the M28
                -- Navy AI on DualGap finished ZERO researches the whole
                -- game and hoarded 32k RP). Every candidate of the step
                -- sits behind a tier the army has not unlocked, and the
                -- tier step of the plan lives LATER - waiting here meant
                -- the tier was never reached, and 'hold' kept the buff
                -- fill switched off: a closed loop with no way forward.
                -- Jump the next tier step of the plan ahead NOW (exactly
                -- what the plan does on reaching it) and let the buff
                -- fill run while it researches; once the tier unlocks,
                -- this step finds its candidates and the plan walks on.
                local needTier = nil
                -- v101 (25.11, owner: "in that match one AI had 180k RP,
                -- nobody even TRIED to research T3"): the search used to
                -- stop at the FIRST tier step after this one. Once that
                -- tier was done the step still had no candidates (the
                -- tier unlock auto-frees every mod unit up to that tier,
                -- so the MINI step can never be satisfied this way) -
                -- the branch re-selected the FINISHED tier every pass,
                -- ordered nothing and returned 'fill-tier' forever: the
                -- plan never walked on to the tier 3 step (morning match
                -- 28172833, units on: all eight AIs parked here from
                -- minute 11 to the end, 180k RP banked). Only a tier
                -- that is still unresearched can unlock this step.
                for j = i + 1, table.getn(plan) do
                    if plan[j] ~= nil and plan[j].t ~= nil
                       and (st.levels['tier' .. tostring(plan[j].t)] or 0) < 1 then
                        needTier = plan[j].t
                        break
                    end
                end
                if needTier ~= nil then
                    local tid = 'tier' .. tostring(needTier)
                    if (st.levels[tid] or 0) < 1
                       and QueuedCount(st, tid) == 0 then
                        Enqueue(army, tid)
                    end
                    st.planIdx = i
                    return 'fill-tier'
                end
                -- v101: no unresearched tier ahead - nothing in the plan
                -- can unlock this step any more. Leave it (the old
                -- 'hold' froze the whole plan AND switched the buff fill
                -- off, which is how an AI banks 180k RP); say so once.
                st.planSkip[i] = true
                st.planStuckLog = st.planStuckLog or {}
                if not st.planStuckLog[i] then
                    st.planStuckLog[i] = true
                    LOG('Research Mode: army ' .. tostring(army)
                        .. ' AI plan step ' .. tostring(i)
                        .. ' has no unlockable candidates left - skipped')
                end
            end
        elseif step.r ~= nil then
            local res = DoResearchStep(army, st, step.r)
            if res == 'done' then
                i = i + 1
                st.planIdx = i
                return 'hold'
            elseif res == 'skip' then
                st.planSkip[i] = true
            else
                st.planIdx = i
                return 'hold'
            end
        elseif step.rc ~= nil then
            local res = DoClassBuffStep(army, st, step.rc)
            if res == 'done' then
                i = i + 1
                st.planIdx = i
                return 'hold'
            elseif res == 'skip' then
                st.planSkip[i] = true
            else
                st.planIdx = i
                return 'hold'
            end
        else
            st.planSkip[i] = true   -- malformed step: drop it
        end
    end
    st.planIdx = i
    return 'fill'
end

local function AIThread()
    while true do
        WaitSeconds(1)
        Guard('AIThread', function()
            if not (C.AI and C.AI.Enabled) then return end
            for k, army in S.players do
                local _k, _army = k, army
                local st = S.army[_army]
                if st ~= nil and not S.isHuman[_army] and Now() >= st.nextAi then
                    -- v85 (owner order 11.11): the AI research pass runs every 6s (was
    -- 12) - "mod units take too long to research"
    st.nextAi = Now() + (C.AI.Interval or 6)

                    local brain = ArmyBrains[_army]
                    if brain ~= nil and not brain:IsDefeated() then
                        local mode = ProcessPlan(_army, st)
                        if mode ~= 'hold' then
                            -- v102: led by the doctrine of the plan
                            ProfileFill(_army, st)
                        end
                        -- v74: the AI fires its researched SUPPORT
                        -- actives by the fair rules of the engine
                        if AB ~= nil then
                            pcall(function() AB.AiThink(_army) end)
                        end
                        -- v64: a five-minute heartbeat proving the AI
                        -- brain is alive and spending (game-27932463
                        -- post-mortem: the fill silently never ran).
                        if Now() >= st.aiDiagAt then
                            st.aiDiagAt = Now() + 300
                            -- v90.4 (owner 31.10: too many idle
                            -- engineers) - census per army: total
                            -- engineers, idle ones, drones among them
                            local engTotal, engIdle, engDrone = 0, 0, 0
                            pcall(function()
                                local brain = ArmyBrains[_army]
                                if brain == nil then return end
                                for _, u in brain:GetListOfUnits(
                                    categories.ENGINEER, false) do
                                    if not u.Dead then
                                        engTotal = engTotal + 1
                                        if u:IsIdleState() then
                                            engIdle = engIdle + 1
                                        end
                                        if u:GetBlueprint().BlueprintId
                                            ~= nil
                                            and string.find(
                                            string.lower(
                                            u:GetBlueprint().BlueprintId),
                                            '0105') then
                                            engDrone = engDrone + 1
                                        end
                                    end
                                end
                            end)
                            -- v100: the tier queue and its remaining
                            -- seconds go into the heartbeat - the line
                            -- could not tell "tier draining" from
                            -- "tier never bought" in any live log
                            local sTier = ''
                            local qT = st.tqueue ~= nil and st.tqueue[1] or nil
                            if qT ~= nil then
                                sTier = ' tier=' .. tostring(qT.id)
                                if qT.left ~= nil then
                                    sTier = sTier .. ' left=' .. math.floor(qT.left) .. 's'
                                end
                            end
                            LOG('Research Mode: v64 AI army ' .. tostring(_army)
                                .. ' mode=' .. tostring(mode)
                                .. ' step=' .. tostring(st.planIdx)
                                .. ' queue=' .. tostring(table.getn(st.queue))
                                .. '+' .. tostring(table.getn(st.uqueue))
                                .. 'u+' .. tostring(table.getn(st.tqueue)) .. 't'
                                .. ' rp=' .. tostring(math.floor(st.rp))
                                .. ' bought=' .. tostring(st.aiBought)
                                .. ' eng=' .. tostring(engTotal)
                                .. '/' .. tostring(engIdle) .. ' idle'
                                .. '+' .. tostring(engDrone) .. ' drones'
                                .. sTier)
                        end
                    end
                end
            end
        end)
    end
end

-- ---------------------------------------------------------------------
-- Public entry points (SimCallbacks and hooks)
-- ---------------------------------------------------------------------

-- Buy researches. data.count (v13, shift+LMB on a buff card) queues
-- the same research several times at once - each call re-checks the
-- level cap and the queue limits on its own, so the loop simply stops
-- adding when the research is maxed out.
function OnBuy(data)
    if type(data) ~= 'table' then return end
    local army = data.army
    if army == nil or S.army[army] == nil then return end
    local count = tonumber(data.count) or 1
    if count < 1 then count = 1 end
    -- v68 (owner order 2026-10-18): ctrl+shift+LMB queues fifty at
    -- once; the old v13 cap was 10
    if count > 100 then count = 100 end
    local done = 0
    for i = 1, count do
        if Enqueue(army, data.id) then done = done + 1 end
    end
    LOG('Research Mode: army ' .. tostring(army) .. ' buy '
        .. tostring(data.id) .. ' x' .. tostring(done)
        .. ' -> ' .. tostring(done > 0))
end

-- v69 (queue task 16): enqueue a research TEMPLATE - an ordered list of
-- steps { id, lvl }. The panel builds the list (a preset archetype or
-- one of the player's saved own templates) and fires ONE callback;
-- every step enqueues lvl levels through the regular Enqueue, which
-- keeps every gate intact (lobby-off kinds, tier order and caps,
-- queue caps, faction rules for units). Levels of one id land in the
-- queue in order, and the ResearchThread drains them sequentially.
function OnTemplate(data)
    if type(data) ~= 'table' then return end
    local army = data.army
    if army == nil or S.army[army] == nil then return end
    local steps = data.steps
    if type(steps) ~= 'table' then return end
    local n = table.getn(steps)
    if n < 1 then return end
    if n > 60 then n = 60 end
    local done, skipped = 0, 0
    for i = 1, n do
        local stp = steps[i]
        if type(stp) == 'table' and stp.id ~= nil then
            if DATA.Find(stp.id) ~= nil then
                local lvl = tonumber(stp.lvl) or 1
                if lvl < 1 then lvl = 1 end
                if lvl > 50 then lvl = 50 end
                for j = 1, lvl do
                    if Enqueue(army, stp.id) then
                        done = done + 1
                    else
                        skipped = skipped + 1
                    end
                end
            else
                skipped = skipped + 1
            end
        end
    end
    LOG('Research Mode: army ' .. tostring(army) .. ' template "'
        .. tostring(data.name) .. '": queued ' .. tostring(done)
        .. ' entries, skipped ' .. tostring(skipped))
end

-- v68 (owner order 2026-10-18): data.count cancels several copies of
-- the SAME research at once (shift+RMB x5, ctrl+shift+RMB x50). Each
-- copy refunds fully like a single RMB; the loop stops at the first
-- copy that is not found.
function OnCancel(data)
    if type(data) ~= 'table' then return end
    local army = data.army
    if army == nil or S.army[army] == nil then return end
    local count = tonumber(data.count) or 1
    if count < 1 then count = 1 end
    if count > 100 then count = 100 end
    local done = 0
    for i = 1, count do
        if not Cancel(army, data.id) then break end
        done = done + 1
    end
    LOG('Research Mode: army ' .. tostring(army) .. ' cancel '
        .. tostring(data.id) .. ' x' .. tostring(done)
        .. ' -> ' .. tostring(done > 0))
end

-- Cancel an EXACT queue entry by index (the per-entry X button of the
-- queue list): q is 'buff' / 'tier' / 'unit'.
function OnCancelIdx(data)
    if type(data) ~= 'table' then return end
    local army = data.army
    local st = S.army[army]
    if st == nil then return end
    local list = QueueByName(st, data.q)
    local idx = tonumber(data.idx)
    if idx == nil then return end
    idx = math.floor(idx + 0.5)
    if idx < 1 or idx > table.getn(list) then return end
    local q = list[idx]
    RefundEntry(army, st, q)
    table.remove(list, idx)
    S.dirty = true
    LOG('Research Mode: army ' .. tostring(army) .. ' cancel entry #'
        .. tostring(idx) .. ' of ' .. tostring(data.q) .. ' ('
        .. tostring(q.id) .. ')')
end

function OnReset(data)
    if type(data) ~= 'table' then return end
    local army = data.army
    if army == nil or S.army[army] == nil then return end
    ResetArmy(army)
end

-- v68 (owner order 2026-10-18): reset ONE upgrade (the RESET button
-- under a buff card) - 80% refund, same as the full reset.
function OnResetOne(data)
    if type(data) ~= 'table' then return end
    local army = data.army
    if army == nil or S.army[army] == nil then return end
    ResetBuff(army, data.id)
end

-- v56 (owner order 2026-10-07, queue task 3): one-shot transfer of a
-- PERCENTAGE of the sender's current research currency to an ALLY.
-- data.to = target army index, data.pct = 0.01..1. The currency is
-- whatever the researches cost in the active economy: RP, or the
-- mass bank in the resource mode. The alliance is re-checked on the
-- SIM side - a hostile or neutral army can never receive a gift.
function OnTransfer(data)
    if type(data) ~= 'table' then return end
    local army = data.army
    local st = S.army[army]
    if st == nil then return end
    local to = tonumber(data.to)
    if to == nil then return end
    to = math.floor(to + 0.5)
    if to == army then return end
    local ost = S.army[to]
    if ost == nil then return end
    local allied = false
    pcall(function()
        -- v59: global IsAlly - brain:IsAlly does not exist (see
        -- AlliesOf), so every transfer silently no-opped before.
        allied = (IsAlly(army, to) == true)
    end)
    if not allied then return end
    local pct = tonumber(data.pct) or 0
    if pct < 0.01 then pct = 0.01 end
    if pct > 1 then pct = 1 end
    local amount = 0
    if IsRes() then
        amount = math.floor(st.bank * pct + 0.5)
    else
        amount = math.floor(st.rp * pct + 0.5)
    end
    if amount < 1 then
        LOG('Research Mode: army ' .. tostring(army) .. ' transfer to army '
            .. tostring(to) .. ' -> nothing to send')
        return
    end
    if IsRes() then
        st.bank = st.bank - amount
        ost.bank = ost.bank + amount
    else
        st.rp = st.rp - amount
        ost.rp = ost.rp + amount
    end
    S.dirty = true
    LOG('Research Mode: army ' .. tostring(army) .. ' transfer '
        .. tostring(amount) .. ' to army ' .. tostring(to) .. ' -> true')
end

-- v57 (owner order 2026-10-08): cross-mod grant entry point. RandomQuests
-- pays quest rewards in research currency through this call (RP economy,
-- or the mass bank in the resource mode). Returns the amount actually
-- granted (0 = mod asleep / unknown army / bad amount).
function GrantCurrency(army, amount, reason)
    if S.started ~= true then return 0 end
    local st = S.army[army]
    if st == nil then return 0 end
    amount = tonumber(amount) or 0
    if amount <= 0 then return 0 end
    if IsRes() then
        st.bank = st.bank + amount
    else
        st.rp = st.rp + amount
    end
    S.dirty = true
    LOG('Research Mode: grant ' .. tostring(amount) .. ' to army '
        .. tostring(army) .. ' (' .. tostring(reason or 'external') .. ')')
    return amount
end

-- New units inherit the army buffs.
function OnUnitBuilt(unit)
    if unit == nil then return end
    local st = S.army[unit.Army]
    if st == nil or st.total == 0 then return end
    if A ~= nil then A.ApplyUnit(unit, st) end
end

-- Destroyed mass -> currency. Called from the Unit.lua OnKilled hook
-- (victim with instigator). Own and ALLIED armies do not count (the
-- M&B pattern): the reward goes to whoever landed the last hit.
function OnUnitKilled(victim, instigator)
    -- v74: ability kill-effects (vampirism, soul harvest, death bursts)
    -- run regardless of the kill economy below
    if AB ~= nil then
        pcall(function() AB.OnKill(victim, instigator) end)
    end
    if OPT == nil then return end
    if victim == nil or instigator == nil then return end
    if victim.Army == instigator.Army then return end   -- no friendly fire
    local allied = false
    pcall(function()
        -- v59: global IsAlly (brain:IsAlly does not exist - see
        -- AlliesOf). Before this fix the check always failed, so
        -- ALLIED kills were paid out as enemy kills.
        allied = (IsAlly(instigator.Army, victim.Army) == true)
    end)
    if allied then return end
    local st = S.army[instigator.Army]
    if st == nil then return end
    local bp = victim.Blueprint
    if bp == nil or bp.Economy == nil then return end
    local m = bp.Economy.BuildCostMass or 0
    if m <= 0 then return end
    local pct = OPT.killPct
    if pct <= 0 then return end
    local gain = m * pct
    -- v85 (owner edit 27.10): Жатва душ multiplies the RP-from-mass
    -- income (10/25/50% by level)
    if AB ~= nil then
        pcall(function()
            gain = gain * (AB.RpMassMult(instigator.Army) or 1)
        end)
    end
    st.killTotal = st.killTotal + m
    if IsRes() then
        -- v40 (plan item: killed mass replenishes storage): the reward
        -- goes straight into the mass storage where the player can see
        -- and spend it on anything. bankGained stays as a lifetime
        -- statistic; the internal kill bank is no longer filled here.
        st.bankGained = st.bankGained + gain
        pcall(function()
            local brain = ArmyBrains[instigator.Army]
            if brain ~= nil and not brain:IsDefeated() then
                brain:GiveResource('MASS', gain)
            end
        end)
    else
        st.rp = st.rp + gain
        st.rpKills = st.rpKills + gain
    end
end

-- ---------------------------------------------------------------------
-- ACU enhancement tier gate (v7.1, levels v39)
--
-- Enhancement trees added by other mods are unknown to the static gate
-- list, so the tier is read from the enhancement itself whenever it is
-- marked. BlackOps ACU trees label every entry, e.g.
--   'Tech 2 Improved Engineering (T1)'  - engineering ladder steps
--   'Torpedo Launcher (T2)'              - weapons, shields, utility
--   'Remove Engineering Suites'          - removals, never blocked
-- Engineering (owner decision 2026-09-25) keeps the prefix rule: the
-- 'Tech N' prefix is the tier the step GRANTS, N >= 3 counts as tier 3
-- (a separate tier 4 research may come later).
--
-- Owner order 2026-10-02: NON-engineering trees are gated by LEVEL
-- now - before v39 a tier-1 player could stack all three shield and
-- laser levels on an Aeon ACU and a T1 army could not stop it.
-- Level = the step's position in its Prerequisite chain (1 = root),
-- the BlackOps '(TN)' mark is the ceiling:
--   required tier = min(mark, chain step)
-- so step 1 of every tree (first shield / laser / torpedoes /
-- electronics) is available from the start, step 2 needs the tier2
-- research, step 3+ the tier3 one - marks (T4) and an unmarked 4th
-- step (UEF Expanded Shield Bubble) count as tier 3 (owner choice
-- 2026-10-02). The Aeon basic-gun pair (Jury Rigged Disruptor +
-- Disruptor Amplifier - rate of fire / range) and the UEF pods are
-- marked (T1), so all of them stay free at tier 1 WITHOUT special
-- cases. The static CONFIG gate remains as the vanilla fallback
-- (AdvancedEngineering -> T2, T3Engineering -> T3).
-- ---------------------------------------------------------------------

local VANILLA_ACU_IDS = { 'GEL0001', 'GRL0001', 'GAL0001', 'GSL0001',
    'GEL0399', 'GRL0399', 'GAL0399', 'GSL0399' }

-- v65 (owner order 11.10): the GlobalWar port left the pack on 11.10, so
-- the v63 per-faction GW trees are gone and the BlackOps union rules the
-- tier gate AGAIN - the exact v39..v62 form. The '<LOC key>' name strip
-- added in v63 stays: harmless for the BlackOps names, useful for any
-- future tree that carries localization prefixes.

-- LOCAL on purpose: a module-scope "X = nil" creates NO field in the
-- sandbox, so every later read of X falls through __index = _G and the
-- strict-globals guard THROWS ("access to nonexistent global"). That
-- killed ClassifyACUTrees (swallowed by a pcall) and then EnhBlockListOf
-- EVERY tick -> PublishTick died -> Sync.RSR.Tick was never published
-- -> the panel never built (game_27848695.log, control.lua:1598).
-- Locals never touch the environment - only a local is safe here.
local ENH_CLASS = nil   -- enh id -> required tier (union of the ACU trees)


-- 'Tech N ...' prefix of an ENGINEERING display name, or nil. The
-- prefix is the tech tier the step grants, so it doubles as the
-- required research tier (owner decision 2026-09-25, kept in v39).
-- v70: LegacyACU engineering entries are named in Russian - the
-- engineering marker also accepts 'Инженер' (owner-approved tree,
-- task 8 of the ideas file, 2026-10-23).
local function EnhPrefixTier(name)
    if type(name) ~= 'string' then return nil end
    -- v63: GW commander names carry a '<LOC key>' localization prefix;
    -- strip it so the 'Tech N' prefix rule can see the display text.
    name = string.gsub(name, '^<LOC%s+[^>]*>', '')
    if string.find(name, 'Engineering') == nil
       and string.find(name, 'Инженер') == nil then return nil end
    local v, cnt = string.gsub(name, '^Tech%s+(%d+).*$', '%1')
    if cnt == 0 then return nil end
    local n = tonumber(v)
    if n == nil or n < 1 or n > 9 then return nil end
    return n
end

-- '(TN)' suffix level of any display name, or nil. BlackOps labels
-- every non-removal entry this way; removals never carry it. NOTE the
-- letter T inside the marker: the v7.1 pattern %((%d+)%) expected a
-- bare digit, matched nothing and went unnoticed because engineering
-- always used the 'Tech N' prefix (fixed v39).
local function EnhMarkTier(name)
    if type(name) ~= 'string' then return nil end
    -- v63: same '<LOC key>' prefix strip as EnhPrefixTier.
    name = string.gsub(name, '^<LOC%s+[^>]*>', '')
    local v, cnt = string.gsub(name, '^.*%(T(%d+)%)%s*$', '%1')
    if cnt == 0 then return nil end
    local n = tonumber(v)
    if n == nil or n < 1 or n > 9 then return nil end
    return n
end

-- Static tier of a display name alone (no chain data available):
-- engineering prefix first, then the '(TN)' mark.
local function EnhanceReqTier(name)
    local n = EnhPrefixTier(name)
    if n ~= nil then return n end
    return EnhMarkTier(name)
end

-- Union of the tier-classified enhancements of the four ACU
-- blueprints (modded ACU packs overwrite these ids, so the same scan
-- covers both vanilla and BlackOps trees). Runs once, errors are
-- contained.
-- __blueprints is keyed by LOWERCASE ids (FAF core lowercases the key
-- too - aibuildstructures.lua does string.lower before lookup). An
-- uppercase lookup silently returned nil for every ACU and the scan
-- reported "covers 0" since v7.1, leaving the UI mirror of the
-- enhancement gate empty (game_27862311.log, owner-approved fix v15).
--
-- v39: non-engineering entries are gated by LEVEL - the step's
-- position in its Prerequisite chain, capped by the '(TN)' mark:
-- tier = min(mark, step). Engineering keeps the prefix rule.
-- v63: one blueprint tree -> ({ enh id -> tier }, tiered, free) counts.
-- Extracted verbatim from the old ClassifyACUTrees body so the GW
-- commander trees reuse the EXACT same rules (engineering prefix first,
-- else the chain step capped by the '(TN)' mark). Errors stay contained
-- by the callers' pcall.
local function ClassifyTree(bp)
    local out = {}
    local total = 0
    local free = 0
    if bp == nil or bp.Enhancements == nil then
        return out, total, free
    end
    -- real (non-removal, named) upgrade ids first, then id ->
    -- prerequisite links INSIDE that set. A root has no link entry
    -- because it has no prerequisite - that must not stop the walk of
    -- its parent (RightPod -> LeftPod), hence the separate set.
    local real = {}
    for id, e in bp.Enhancements do
        if type(e) == 'table' and type(e.Name) == 'string'
           and string.find(e.Name, '^Remove') == nil
           and string.find(e.Name, '^Снять') == nil then
            real[id] = true
        end
    end
    local link = {}
    for id, e in bp.Enhancements do
        if real[id] then
            local pq = e.Prerequisite
            if type(pq) == 'string' and real[pq] then
                link[id] = pq
            end
        end
    end
    -- 1 = chain root, 2 = second step, ...
    local function DepthOf(id)
        local d = 1
        local cur = id
        for guard = 1, 9 do
            local pq = link[cur]
            if pq == nil then break end
            d = d + 1
            cur = pq
        end
        return d
    end
    for id, e in bp.Enhancements do
        if type(e) == 'table' and type(e.Name) == 'string'
           and string.find(e.Name, '^Remove') == nil
           and string.find(e.Name, '^Снять') == nil then
            -- v87 (owner order 27.10 evening): the LegacyACU tree is
            -- BACK IN the tier gate - level 1 free, level 2 needs the
            -- tier2 research, level 3+ tier3 (engineering by its
            -- 'Tech N' prefix, everything else by the chain step
            -- capped by the '(TN)' mark). The v81 lacu_-exception
            -- (whole tree free) is REPEALED by the owner's order.
            local n = EnhPrefixTier(e.Name)
            if n == nil then
                local mark = EnhMarkTier(e.Name)
                if mark == nil then mark = 9 end
                local step = DepthOf(id)
                if step < mark then n = step else n = mark end
            end
            -- v50: store FREE (first-step) verdicts too. A classified-free
            -- id must NOT fall through to the display NAME fallback: the
            -- name's own (T2) mark would re-block the very entry the step
            -- rule had freed (owner test 03.10).
            if n ~= nil and n >= 1 then
                out[id] = n
                if n >= 2 then
                    total = total + 1
                else
                    free = free + 1
                end
            end
        end
    end
    return out, total, free
end

local function ClassifyACUTrees()
    if ENH_CLASS ~= nil then return ENH_CLASS end
    local out = {}
    local total = 0
    local free = 0
    pcall(function()
        for i = 1, table.getn(VANILLA_ACU_IDS) do
            local tree, tt, tf = ClassifyTree(
                __blueprints[string.lower(VANILLA_ACU_IDS[i])])
            for id, n in tree do
                out[id] = n
            end
            total = total + tt
            free = free + tf
        end
    end)
    ENH_CLASS = out
    -- v65: the union is BACK IN THE GATE - the GW retirement of 11.10
    -- left no other tree source, and the shared-id collisions that
    -- justified the v63 retirement died together with the GW mod.
    LOG('Research Mode: enhancement tier gate covers '
        .. tostring(total) .. ' tiered + ' .. tostring(free)
        .. ' free (first step) ACU enhancements (v50 levels; v65: '
        .. 'BlackOps union restored)')
    return out
end

-- Required tier of an enhancement id for this game, or nil.
-- ENH_CLASS comes first: it knows the CHAIN STEP of every tree entry,
-- which a lone display name cannot tell (v39 level gate). The name
-- fallback only serves foreign trees the scan never saw.
local function EnhTierOf(enh, ebp)
    if ENH_CLASS ~= nil then
        local n = ENH_CLASS[enh]
        if n ~= nil then return n end
    end
    if type(ebp) == 'table' then
        return EnhanceReqTier(ebp.Name)
    end
    return nil
end

-- Hard ACU enhancement gate by tiers (sim side). Called from the
-- Unit.lua OnWorkBegin hook with the blueprint entry of the clicked
-- enhancement - nothing gets past it.
function IsEnhanceBlocked(army, enh, ebp)
    if OPT == nil or not OPT.tiers then return false end
    local st = S.army[army]
    if st == nil then return false end

    local n = EnhTierOf(enh, ebp)

    -- static vanilla fallback (unmarked trees)
    if n == nil then
        local gates = C.Tiers.EnhanceGate
        if gates == nil then return false end
        if gates.tier2 ~= nil and gates.tier2[enh] then
            n = 2
        elseif gates.tier3 ~= nil and gates.tier3[enh] then
            n = 3
        end
    end

    if n == nil or n <= 1 then return false end
    if n == 2 then
        return (st.levels['tier2'] or 0) < 1
    end
    return (st.levels['tier3'] or 0) < 1
end

-- v29: fast "is this blueprint still locked for this army" predicate
-- for the sim-side AI order filter (hook/lua/sim/Unit.lua wraps the
-- engine globals IssueBuildMobile / IssueBuildFactory / IssueUpgrade).
-- Mirrors exactly what ApplyStartRestrictions locked and
-- UnlockTier/UnlockUnit lifted, so a dropped order starts passing
-- again the moment the AI finishes the research. Self-contained on
-- purpose: it reads our own state, not the game.lua bookkeeping.
function BuildLocked(army, bpId)
    if OPT == nil or RST.ready ~= true then return false end
    if type(bpId) ~= 'string' then return false end
    local st = S.army[army]
    if st == nil then return false end
    local bp = __blueprints[bpId]
    if bp == nil then return false end

    if OPT.tiers then
        local ch = bp.CategoriesHash
        if ch ~= nil then
            if ch.TECH2 and (st.levels['tier2'] or 0) < 1 then
                return true
            end
            if (ch.TECH3 or ch.EXPERIMENTAL)
               and (st.levels['tier3'] or 0) < 1 then
                return true
            end
        end
    end

    if OPT.units and RST.modSet ~= nil and RST.modSet[bpId] then
        return (st.levels['U_' .. bpId] or 0) < 1
    end
    return false
end

-- Exact mirror of IsEnhanceBlocked for the UI: the ids this army
-- cannot take yet (nil when everything is available). Published in the
-- sync tick; the panel feeds it to enhancementcommon GetRestricted.
function EnhBlockListOf(st)
    if OPT == nil or not OPT.tiers then return nil end
    local t2 = (st.levels['tier2'] or 0) >= 1
    local t3 = (st.levels['tier3'] or 0) >= 1
    if t2 and t3 then return nil end

    local out = nil
    local function block(id)
        if out == nil then out = {} end
        out[id] = true
    end

    -- v65: the BlackOps union gates every army again (v62 form). v50:
    -- free first steps (n == 1) are in the table; they stay open.
    if ENH_CLASS ~= nil then
        for id, n in ENH_CLASS do
            if n == 2 then
                if not t2 then block(id) end
            elseif n >= 3 then
                if not t3 then block(id) end
            end
        end
    end

    local gates = C.Tiers.EnhanceGate
    if gates ~= nil then
        -- v81: a static-gate id the tree scan ALREADY classified free
        -- (n == 1, e.g. the LegacyACU 'Tech 1 ...' engineering reuse of a
        -- vanilla id) must NOT be re-blocked here - the UI mirror would
        -- hide an entry the sim happily sells (owner report 25.10).
        local function gateBlock(id)
            if ENH_CLASS ~= nil and ENH_CLASS[id] == 1 then return end
            block(id)
        end
        if not t2 and gates.tier2 ~= nil then
            for id in gates.tier2 do gateBlock(id) end
        end
        if not t3 and gates.tier3 ~= nil then
            for id in gates.tier3 do gateBlock(id) end
        end
    end
    return out
end

-- ---------------------------------------------------------------------
-- Start
-- ---------------------------------------------------------------------

-- Army faction: index from the brain, ACU blueprint as a fallback.
local function DetectFaction(brain)
    local idx = 0
    pcall(function() idx = brain:GetFactionIndex() or 0 end)
    local name = FACTION_BY_IDX[idx] or ''
    if name ~= '' then return name end
    pcall(function()
        local acu = brain:GetListOfUnits(categories.COMMAND, false, true)
        if acu ~= nil then
            for i = 1, table.getn(acu) do
                local u = acu[i]
                if Alive(u) and u.Blueprint ~= nil
                   and u.Blueprint.General ~= nil then
                    local fn = tostring(u.Blueprint.General.FactionName or '')
                    if fn ~= '' then
                        name = fn
                        break
                    end
                end
            end
        end
    end)
    return name
end

-- v31: profile of an AI army from its M28 personality key. The key is
-- ScenarioInfo.ArmySetup[brain.Name].AIPersonality (lowercase, with a
-- trailing 'cheat' for the AIx twins - M28 registers m28ai/m28aie/
-- m28aiair/m28ailand/m28airush/m28aitech/m28aiturtle/m28ainavy/
-- m28airandom). 'random' rolls 1-7 exactly like M28 itself does in
-- M28Chat.AssignAIPersonalityAndRating; unknown keys (other AI mods)
-- fall back to 'adaptive'.
local function ResolveProfile(brain)
    local key = ''
    pcall(function()
        local setup = ScenarioInfo.ArmySetup[brain.Name]
        if setup ~= nil and setup.AIPersonality ~= nil then
            key = tostring(setup.AIPersonality)
        end
    end)
    key = string.lower(key)
    local stripped = string.gsub(key, 'cheat$', '')
    local prof = nil
    if C.AI.PersonalityProfile ~= nil then
        prof = C.AI.PersonalityProfile[stripped]
    end
    if prof == 'random' then
        prof = RANDOM_PROFILES[Random(1, 7)]
    end
    if prof == nil or C.AI.Profiles == nil
       or C.AI.Profiles[prof] == nil then
        prof = 'adaptive'
    end
    return prof, stripped
end

-- v74: passive maintenance + cooldown bookkeeping of the abilities
-- engine (auras, per-unit passives, smoke zones): a slow 2 s pass.
local function AbTickThread()
    while true do
        WaitSeconds(2)
        if AB ~= nil then
            Guard('AbTick', function() AB.Tick() end)
        end
    end
end

function Start()
    if S.started then return end
    S.started = true

    DATA = import('/mods/tsk/data/researches.lua')
    C = DATA.CONFIG
    -- every research KIND (units excluded) may drain in parallel
    ParallelCap = table.getn(DATA.RESEARCH)
    A = rawget(_G, 'RSR_Apply')
    if A == nil then
        pcall(import, '/mods/tsk/modules/sim/apply.lua')
        A = rawget(_G, 'RSR_Apply')
    end
    if C == nil or A == nil then
        LOG('Research Mode: data or buff engine failed to load, mod inactive')
        return
    end

    A.Init(C)
    LoadOptions()

    -- v74: the abilities engine (SUPPORT actives + ABILITY passives)
    local okAB, ABM = pcall(import,
        '/mods/tsk/modules/sim/abilities.lua')
    if okAB and ABM ~= nil and ABM.AB ~= nil then
        AB = ABM.AB
        AB.Bind({ smoke = {} })
    else
        LOG('Research Mode: WARN abilities engine failed to load')
    end

    -- Classify the ACU enhancement trees once: entries whose display
    -- name carries a tier marker ('Tech N ...' / '... (TN)') join the
    -- tier gate (BlackOps-style trees overwrite the vanilla ACUs).
    pcall(function() ClassifyACUTrees() end)

    -- Everybody except civilians. AI joins when enabled in the config.
    -- v57: engine armies are 0-based (OnCreateArmyBrain stores army index
    -- 0..n-1) and table.getn of such a table returns n-1, so a loop from 1
    -- silently DROPPED ARMY 0 - the first slot. That is why the v56 ally
    -- transfer reported "no ally": the slot-1 player had no army state and
    -- never entered the alliance map.
    for i = 0, table.getn(ArmyBrains) do
        local brain = ArmyBrains[i]
        local civ = false
        pcall(function() civ = ArmyIsCivilian(i) end)
        local human = true
        pcall(function()
            local setup = ScenarioInfo.ArmySetup[brain.Name]
            if setup ~= nil and not setup.Human then human = false end
        end)
        if brain ~= nil and not civ and (human or (C.AI and C.AI.Enabled)) then
            table.insert(S.players, i)
            S.army[i] = NewArmyState()
            S.army[i].faction = DetectFaction(brain)
            RecomputeStats(S.army[i])
            S.isHuman[i] = human
            -- v31: AI armies walk their personality research plan
            if not human then
                local prof, pers = ResolveProfile(brain)
                S.army[i].plan = C.AI.Profiles[prof]
                S.army[i].planIdx = 1
                S.army[i].planSkip = {}
                S.army[i].profile = prof
                -- v102: doctrine weights of the fill
                BuildProfileWeights(S.army[i])
                LOG('Research Mode: army ' .. tostring(i)
                    .. ' AI research profile "' .. prof
                    .. '" (personality ' .. pers .. ')')
            end
        end
    end

    LOG('Research Mode: active for ' .. tostring(table.getn(S.players))
        .. ' armies, researches in the tree: '
        .. tostring(table.getn(DATA.RESEARCH)))
    -- v85 (owner order 27.10 night, queue item d): AI armies buy LACU
    -- ACU enhancements by personality (modules/sim/acuai.lua)
    local okAI, errAI = pcall(function()
        local mod = import('/mods/tsk/modules/sim/acuai.lua')
        ForkThread(mod.ACUAI.Thread)
        LOG('Research Mode: LACU enhancement AI buyer online')
    end)
    if not okAI then
        LOG('Research Mode: LACU enhancement AI buyer FAILED: '
            .. tostring(errAI))
    end
    LOG('Research Mode: v55 - flat mass rate moved onto own extractors')
    LOG('Research Mode: v56 - ally RP transfer, speed x0.5, discounts x1.5 lvl 20, rng +25% / rof -25%')
    LOG('Research Mode: v57 - army-0 registration fix (ally transfer), massrate x0.25, grant API for quests')
    LOG('Research Mode: v59 - abilities removed (owner order: granted shield broke the ACU model), transfer ally fix, massrate growth 1.2')
    LOG('Research Mode: v60 - transfer button relabeled GIVE RP, transfer info in the launcher tooltip')
    LOG('Research Mode: v62 - GetStats API for quests (research counters: units/buffs/tiers/RP)')
    LOG('Research Mode: v63 - GW commander trees tier-gated per faction; BlackOps enhancement gate retired (T4 sACUs)')
    LOG('Research Mode: v64 - AI buff fill fixed (QueueMax=0 was read as a full queue) and made endless; 5-min AI heartbeat in the log')

    PublishCostMods()

    -- v28: re-assert the build-discount wrapper AFTER every mod hook has
    -- been applied. A late hook that ships a full copy of the stock
    -- UpdateConsumptionValues (Experimental Enhancements in this mod
    -- pack) shadows our load-time install in /lua/sim/Unit.lua; the
    -- re-capture layers our wrapper back on top of whatever survived.
    -- The delayed second pass catches lazy hook applications; both calls
    -- are no-ops when our wrapper already sits at the top of the chain.
    local function ReassertCostHook()
        pcall(function()
            import('/lua/sim/Unit.lua')
            local f = rawget(_G, 'RSR_ReassertCostHook')
            if f == nil then return end
            if f() then
                LOG('Research Mode: cost hook re-asserted over a foreign'
                    .. ' UpdateConsumptionValues copy (discounts active again)')
            end
        end)
    end
    ReassertCostHook()
    ForkThread(function()
        WaitTicks(100)
        ReassertCostHook()
    end)

    -- Tier and mod unit locks (per lobby settings). An error here must
    -- NOT kill the panel and the research: one throw in Start used to
    -- take down the threads and Sync.RSR.Tick with it. Report once and
    -- carry on.
    local okR, errR = pcall(function()
        InitRestrictions()
        ApplyStartRestrictions()
    end)
    if not okR then
        LOG('Research Mode: ERROR initializing restrictions: '
            .. tostring(errR) .. ' (panel and research still run)')
    end

    -- v67: with tier research OFF every tier is open from the start, so
    -- AI armies receive their faction's mod units right away (humans
    -- still research them one by one in this mode).
    if OPT ~= nil and not OPT.tiers and OPT.units then
        for k = 1, table.getn(S.players) do
            local i = S.players[k]
            if S.isHuman[i] ~= true and S.army[i] ~= nil then
                local okA, freed = pcall(AIAutoUnlockUnits, i, S.army[i], 3)
                if okA and (freed or 0) > 0 then
                    LOG('Research Mode: army ' .. tostring(i)
                        .. ' (AI) auto-unlocked ' .. tostring(freed)
                        .. ' mod units (tier research off)')
                end
            end
        end
    end

    -- 20.11 (owner report "ИИ изучает юнитов, ему доступных"): with tier
    -- research ON there is no unlock step for tech 1 (UnlockTier fires
    -- only for 2 and 3), so AI armies ground through T1 mod-unit
    -- researches and burn RP for nothing. Tech 1 is open from the start -
    -- the same auto-unlock the tier unlock uses (it also drops the
    -- pending U_ entries from the AI's research queue).
    if OPT ~= nil and OPT.tiers and OPT.units then
        local t1Freed = 0
        for k = 1, table.getn(S.players) do
            local i = S.players[k]
            if S.isHuman[i] ~= true and S.army[i] ~= nil then
                local okA, freed = pcall(AIAutoUnlockUnits, i, S.army[i], 1)
                if okA and (freed or 0) > 0 then
                    t1Freed = t1Freed + freed
                end
            end
        end
        if t1Freed > 0 then
            SyncRestrictions()
            LOG('Research Mode: AI armies auto-unlocked '
                .. tostring(t1Freed)
                .. ' tech-1 mod units at start (they are tier-1 open)')
        end
    end

    -- TSK gate bridge, tier 1: TSK blocks every RESEARCHLOCKED blueprint
    -- by its own ID inside CreateInitialArmyGroup, which runs AFTER this
    -- BeginSession thread - wait out the setup, then open tech 1 for
    -- every player. U_ levels are NOT set here (setLevels=false): the
    -- tech-1 mod units keep their RM per-unit research, only the TSK
    -- gate lifts, so nothing is gated twice.
    if OPT ~= nil and OPT.tiers then
        ForkThread(function()
            WaitSeconds(10)
            for k = 1, table.getn(S.players) do
                pcall(TSKBridgeUnlockTier, S.players[k], 1, false)
            end
            SyncRestrictions()
            LOG('Research Mode: TSK gate bridge: tech 1 opened for all players')
        end)
    end

    ForkThread(ResearchThread)
    ForkThread(TierThread)
    ForkThread(UnitThread)
    ForkThread(IncomeThread)
    ForkThread(SyncThread)
    ForkThread(ReassertThread)
    ForkThread(AIThread)
    ForkThread(AbTickThread)

    PublishTick()
end

-- ---------------------------------------------------------------------
-- v62: GetStats - read-only research statistics for OTHER mods (Random
-- Quests v14 research-quest counters). Mirrors the GrantCurrency API
-- shape of v57: RQ polls this once per second and diffs the counters
-- against the quest start baseline. Everything is computed from st.levels
-- on demand - no extra bookkeeping in the buy path.
--   units      - distinct researched unit unlocks (U_<id> levels >= 1)
--   buffs      - total completed buff LEVELS (tiers and units excluded)
--   total      - all completed levels (buffs + tiers + units)
--   tier2/tier3- tier research levels (0 or 1)
--   land/air/navy/base/acu - buff levels split by research class
--   rp/rpIncome/rpKills - live RP economy figures
-- Returns nil when the engine is not running or the army is unknown.
-- ---------------------------------------------------------------------
local function GetStats(army)
    if not S.started or DATA == nil then return nil end
    local st = S.army[army]
    if st == nil then return nil end

    local units = 0
    local buffs = 0
    local classBuffs = {
        LAND = 0, AIR = 0, NAVY = 0, BASE = 0, ACU = 0,
    }
    for id, lvl in st.levels do
        local _id, _lvl = id, lvl
        if _lvl > 0 then
            if string.sub(_id, 1, 2) == 'U_' then
                units = units + 1
            elseif _id == 'tier2' or _id == 'tier3' then
                -- tiers carry no buff levels
            else
                buffs = buffs + _lvl
                local def = DATA.Find(_id)
                if def ~= nil and def.classes ~= nil then
                    for ci = 1, table.getn(def.classes) do
                        local ck = def.classes[ci]
                        if classBuffs[ck] ~= nil then
                            classBuffs[ck] = classBuffs[ck] + _lvl
                        end
                    end
                end
            end
        end
    end

    return {
        units     = units,
        buffs     = buffs,
        total     = st.total,
        tier2     = st.levels['tier2'] or 0,
        tier3     = st.levels['tier3'] or 0,
        land      = classBuffs.LAND,
        air       = classBuffs.AIR,
        navy      = classBuffs.NAVY,
        base      = classBuffs.BASE,
        acu       = classBuffs.ACU,
        rp        = st.rp,
        rpIncome  = st.rpIncome,
        rpKills   = st.rpKills,
    }
end

-- ---------------------------------------------------------------------
-- v69: GrantBuffLevel - quest-reward API for Random Quests v18 (owner
-- order 2026-10-22, task 23: a quest reward can be "+N levels of a
-- buff" instead of RP). Raises the level of a RANDOM research of the
-- requested kind WITHOUT any payment or queue time, through the same
-- completion path as ResearchThread: level up, recount percentages,
-- republish cost mods, reapply to live units.
--   kind   - 'hp' | 'spd' | 'dmg' | 'econ' | 'intel' | 'spec' | 'vet'
--   levels - levels to grant (race rewards pass 3)
-- Owner table (2026-10-22): an untouched research starts at level 1
-- for free; a started one just gains the levels on top.
-- SPEED note: the *_rof buffs have carried a +5% speed step since
-- v42/v56 and acu_spd is the pure speed buff, so no new speed
-- researches are needed for the 'spd' kind.
-- Returns the picked research id and its new level for the RQ log,
-- or nil when the engine is not running / kind is unknown.
-- ---------------------------------------------------------------------
local BUFF_KINDS = {
    hp    = { 'land_hp', 'air_hp', 'navy_hp', 'base_hp' },
    spd   = { 'acu_spd', 'land_rof', 'air_rof', 'navy_rof' },
    dmg   = { 'land_dmg', 'air_dmg', 'navy_dmg', 'base_dmg', 'acu_dmg' },
    econ  = { 'econ_mass', 'econ_energy', 'econ_massrate', 'econ_bp' },
    intel = { 'intel_optics', 'intel_radar' },
    spec  = { 'spec_shield', 'spec_shield_regen', 'spec_shield_size',
              'spec_unit_cost', 'spec_base_cost', 'spec_rpinc' },
    vet   = { 'land_vet', 'air_vet', 'navy_vet', 'base_vet', 'acu_vet' },
}

-- v69 [RQBuffShow]: PeekBuff rolls an id from the kind pool WITHOUT
-- granting anything. Random Quests calls it when it GENERATES a quest
-- variant, shows "+1 level of <this buff>" on the choice card, and at
-- completion passes the rolled id back as forcedId - so what the player
-- picked is exactly what gets granted (owner order 2026-10-22 evening:
-- every one of the 5 variants must advertise its own random buff).
local function PeekBuff(kind)
    if DATA == nil then return nil end
    local pool = BUFF_KINDS[kind]
    if pool == nil then return nil end
    return pool[Random(1, table.getn(pool))]
end

local function GrantBuffLevel(army, kind, levels, forcedId)
    if not S.started or DATA == nil then return nil end
    local pool = BUFF_KINDS[kind]
    if pool == nil then return nil end
    local st = S.army[army]
    if st == nil then return nil end
    if levels == nil or levels < 1 then levels = 1 end

    local id = pool[Random(1, table.getn(pool))]
    -- v69 [RQBuffShow]: honor the advertised id (must be in the pool)
    if forcedId ~= nil then
        for i = 1, table.getn(pool) do
            if pool[i] == forcedId then id = forcedId end
        end
    end
    st.levels[id] = (st.levels[id] or 0) + levels
    st.total = st.total + levels
    RecomputeStats(st)
    PublishCostMods()
    if A ~= nil and st.total > 0 then
        A.ApplyArmy(army, st)
    end
    S.dirty = true
    LOG('Research Mode: army ' .. tostring(army) .. ' quest-granted '
        .. tostring(levels) .. ' level(s) of ' .. tostring(id)
        .. ' (now ' .. tostring(st.levels[id]) .. ')')
    return id, st.levels[id]
end

-- v74: the abilities engine surface (modules/sim/abilities.lua reads
-- these through _G.RSR_Control)
local function AbGetLevel(army, id)
    local st = S.army[army]
    if st == nil then return 0 end
    return st.levels[id] or 0
end

local function AbTierOpen(army, tier)
    if OPT == nil or not OPT.tiers then return true end
    local st = S.army[army]
    if st == nil then return false end
    return (st.levels['tier' .. tostring(tier)] or 0) >= 1
end

local function AbArmies()
    return S.players
end

local function AbModIds()
    return RST.modIds or {}
end

local function AbIsEnemy(a, b)
    local res = false
    pcall(function() res = (IsEnemy(a, b) == true) end)
    return res
end

-- quest-style bonus RP for soul harvest (frac of the killed mass)
local function AbBonusRp(army, frac, baseMass)
    local st = S.army[army]
    if st == nil then return end
    local gain = (tonumber(frac) or 0) * (tonumber(baseMass) or 0)
    if gain <= 0 then return end
    if IsRes() then
        pcall(function()
            ArmyBrains[army]:GiveResource('MASS', gain)
        end)
    else
        st.rp = st.rp + gain
        st.rpKills = st.rpKills + gain
    end
end

-- ab_doublevolley / ab_flak removed by owner order 26.10; the hook
-- keeps calling this, so it stays as a plain pass-through
local function AbRoFMult(army, wbp)
    return 1
end

-- UI fire entry (hook/lua/SimCallbacks.lua RSR_AbilityFire)
function OnAbilityFire(data)
    if type(data) ~= 'table' or AB == nil then return end
    local army = data.army
    if army == nil or S.army[army] == nil then return end
    AB.Fire(army, data.id, data.pos)
end

-- Unit.lua OnDamage wrapper: the multiplier for the incoming damage
function OnUnitDamage(unit, instigator, amount)
    if AB == nil then return 1 end
    local m = 1
    pcall(function() m = AB.OnDamage(unit, instigator, amount) or 1 end)
    return m
end

rawset(_G, 'RSR_Control', {
    Start          = Start,
    OnBuy          = OnBuy,
    OnCancel       = OnCancel,
    OnCancelIdx    = OnCancelIdx,
    OnReset        = OnReset,
    OnResetOne     = OnResetOne,
    OnTransfer     = OnTransfer,
    OnTemplate     = OnTemplate,
    GrantCurrency  = GrantCurrency,
    GrantBuffLevel = GrantBuffLevel,
    PeekBuff       = PeekBuff,
    GetStats       = GetStats,
    OnUnitBuilt    = OnUnitBuilt,
    OnUnitKilled   = OnUnitKilled,
    OnInstant      = OnInstant,
    OnPause        = OnPause,
    IsEnhanceBlocked = IsEnhanceBlocked,
    BuildLocked    = BuildLocked,
    -- v74 abilities surface
    GetLevel       = AbGetLevel,
    TierOpen       = AbTierOpen,
    Armies         = AbArmies,
    ModIds         = AbModIds,
    IsEnemyArmy    = AbIsEnemy,
    BonusRp        = AbBonusRp,
    AbRoFMult      = AbRoFMult,
    OnAbilityFire  = OnAbilityFire,
    OnUnitDamage   = OnUnitDamage,
    -- v90: test-surface passthrough (the selftest probe unlocks tiers
    -- the same way the finished tier research does)
    UnlockTier     = function(a, t)
        local ok, err = pcall(function() UnlockTier(a, t) end)
        return ok
    end,
    -- v85 (owner order 27.10 night): the LACU enhancement buyer
    IsHumanArmy    = function(i) return S.isHuman[i] == true end,
    ProfileOf      = function(i)
        if S.army[i] ~= nil then return S.army[i].profile end
        return 'adaptive'
    end,
    -- v85.4 (autonomous AI test): direct level set - quests/selftests
    SetLevel       = function(i, id, lvl)
        local st = S.army[i]
        if st ~= nil and id ~= nil then
            st.levels[id] = tonumber(lvl) or 1
            S.dirty = true
        end
    end,
})

-- =====================================================================
-- Research Mode - research definitions and tuning (v7).
--
-- This file is read by BOTH sides (sim and UI), so every piece of price
-- math lives here: the panel and the sim can never disagree on numbers.
--
-- Dual economy (v7): the lobby option RSR_Economy selects the currency -
--   'rp'       research points (default)
--   'resources' mass + energy drained from storage, kill bank first
-- v27 currency split (owner order 2026-10-01), resource mode only:
--   buff researches   cost MASS ONLY
--   unit researches   cost ENERGY ONLY (UnitResOf)
--   tech tiers        cost BOTH (unchanged)
-- RP-mode prices are untouched by the split.
-- Every definition carries both prices:
--   mass/energy  resource-mode price of level 1 (energy zeroed for buffs
--                by CostOf; the raw field still feeds the RP price)
--   rp           RP-mode price (derived via CONFIG.Rp factors when nil;
--                tiers define it explicitly)
--
-- Domain buffs (owner decision 2026-09-25, revised same day): land, air
-- and naval forces each research their OWN lines - Attack (damage+range),
-- Defense (health+regen, the old army-wide regen is folded in here),
-- Mobility (rate of fire + speed). Veterancy is a separate per-domain
-- research. Buildings, ACU, economy and special lines are unchanged.
--
-- Definition format:
--   classes = { 'LAND', ... }   stat blocks the research feeds
--   stats   = { {stat='DAMAGE', step=10}, ... }
--   mass / energy / time        level-1 price and base time
--   rp                          explicit RP price (tiers)
--   growth / max / aiWeight     optional overrides
--
-- FA Lua: no % operator, no #, no goto.
-- =====================================================================

CONFIG = {

    -- ---------------------------------------------------------------
    -- General rules
    -- ---------------------------------------------------------------
    -- Price of level N:  base * growth^(N-1)
    Growth    = 1.1,

    -- Level cap of a single research. 0 = unlimited.
    MaxLevel  = 0,

    -- Global multipliers over the whole tree (quick difficulty knobs).
    CostMult  = 1.0,
    TimeMult  = 10.0,

    -- Category multipliers (v10 lobby options, owner order 2026-09-26).
    -- Each COMPOSES with CostMult by multiplication:
    --   tier price = base * CostMult * TierCostMult (both economies)
    --   buff price = base * CostMult * BuffCostMult (tiers/units untouched)
    --   tier time  = base * TimeMult * TierTimeMult
    -- BuffPowerMult scales the STAT STEPS of buff researches in the sim
    -- (RecomputeStats) and in the panel (FmtEffect) via StepOf(). It does
    -- NOT scale veterancy - a veteran step is one whole level, not a
    -- percentage (owner decision 2026-09-26).
    TierCostMult  = 1.0,
    TierTimeMult  = 1.0,
    BuffCostMult  = 1.0,
    BuffPowerMult = 1.0,

    -- v69 (owner order 22.10 evening, queue task 22): PER-BUFF fine
    -- multipliers from the lobby. Maps research id -> number, filled by
    -- control.lua LoadOptions (sim) and by the panel from Sync.RSR.Cfg
    -- (UI). Only non-1 entries are stored; a missing id means x1.
    --   BuffPower[id] multiplies the STAT STEPS of that one research
    --   (composes with the global BuffPowerMult by multiplication),
    --   BuffPrice[id] multiplies its level prices in BOTH economies
    --   (composes with CostMult and BuffCostMult).
    -- Veterancy is never power-scaled (same rule as the global knob).
    BuffPower = nil,
    BuffPrice = nil,

    -- How many researches may sit in the buff queue at once. 0 = no limit.
    QueueMax  = 0,

    -- ---------------------------------------------------------------
    -- Research economy selection (v7)
    -- ---------------------------------------------------------------
    -- 'rp'        research points only
    -- 'resources' mass + energy drained from storage while researching;
    --             the kill bank (share of destroyed mass) is spent first
    --             and also covers energy at Resource.EnergyRatio:1.
    Economy = 'resources',

    -- ---------------------------------------------------------------
    -- Research speed-up from army build power
    -- ---------------------------------------------------------------
    -- Speed = 1 + buildpower / BpSpeedPer, capped at BpSpeedMax (lobby).
    -- Build power accelerates ONLY buffs and unit research: a tier always
    -- takes its strict time.
    BpSpeedPer = 800,
    BpSpeedMax = 5.0,

    -- ---------------------------------------------------------------
    -- Research points (RP economy)
    -- ---------------------------------------------------------------
    Rp = {
        IncomePct   = 0.40,   -- share of mass income (reclaim included); v87.8 owner order 28.10: x2
        KillPct     = 0.25,   -- share of destroyed mass (own kills only)
        InstantMult = 1.25,   -- "INSTANT" = remainder * multiplier
        MassFactor  = 0.35,   -- RP per unit of legacy mass price
        EnergyFactor = 0.0005,-- RP per unit of legacy energy price
    },

    -- ---------------------------------------------------------------
    -- Resource economy (mass + energy mode)
    -- ---------------------------------------------------------------
    Res = {
        -- Energy price of everything without an explicit one = mass * ratio
        EnergyRatio  = 40,
        -- Tier prices in this mode (owner decision 2026-09-25):
        -- T2 10k mass, T3 30k mass, energy x40.
        Tier2Mass = 10000,
        Tier3Mass = 30000,
        -- Unit research price (v27 currency split): ENERGY ONLY -
        -- energy = unit mass * Units.RpMult * EnergyRatio, mass = 0
        -- (UnitResOf). Buff researches are mass-only (CostOf), tiers
        -- pay in both resources.
        -- Instant finish costs the remainder * Rp.InstantMult in the
        -- currencies the entry actually carries; the kill bank is spent
        -- first (it covers mass directly and energy at EnergyRatio:1).
    },

    -- ---------------------------------------------------------------
    -- AI
    -- ---------------------------------------------------------------
    AI = {
        Enabled = true,
        Interval = 12,
        Reserve  = 1,
        QueueMax = 2,
        EarlyEcoMinutes = 4,
        -- v102 (26.11): share of the AI buff queue the doctrine steps of
        -- the profile keep for themselves while the fill runs (the rest
        -- goes to the weighted fill, itself weighted by the profile).
        DoctrineShare = 0.7,

        -- -----------------------------------------------------------
        -- v31: ordered AI research plans, one per M28 personality
        -- (owner orders 2026-10-01). Step grammar:
        --   { t = 2 }            research tech tier 2/3 (queued with NO
        --                       storage gate - v29 starvation fix; the
        --                       plan waits for it to finish, and the
        --                       weighted buff fill keeps the AI busy
        --                       during the long tier research)
        --   { u = 'LAND' }       research one mod unit of a class:
        --                       LAND (mobile ground), AIR, NAVY,
        --                       BUILDING (structure), EXP (experimental),
        --                       MINI (low-tier experimental, v34: the
        --                       owner's signature - DRAGBUILD +
        --                       NEEDMOBILEBUILD + BUILTBYTIER*ENGINEER,
        --                       cheapest mini first, so T1 minis unlock
        --                       before T2/T3),
        --                       MGEN (mass generator, v35: economy
        --                       structure with mass production - the
        --                       risky anywhere-on-land investment,
        --                       cheapest generator first),
        --                       ANY (cheapest of anything). Class beats
        --                       price: the step WAITS for budget instead
        --                       of swapping to a cheaper other class.
        --   { r = 'econ_mass' }  one level of this exact research id
        --   { rc = 'ECON' }      one level of any research of that
        --                       class, picked by aiWeight
        -- A step whose class has no candidates for the faction at all
        -- (e.g. NAVY units missing) is skipped forever; candidates that
        -- only sit behind an unresearched tier make the step wait.
        -- After the last step the AI keeps buying buffs with the
        -- weighted fill. Edit freely - unknown ids/steps are skipped.
        -- -----------------------------------------------------------
        Profiles = {
            -- v82 (owner order 05.11): doctrine research
            -- cycles per personality - the exact recipes from
            -- the owner, one cycle per tier; the parking steps
            -- ({u=MINI},{t=2},{t=3}) are kept - the v90 unit
            -- parking depends on them. After the last step the
            -- stock weighted fill keeps buying buffs forever.

            adaptive = {
                -- T1: parking + doctrine cycle
                { u = 'MINI' },
                { t = 2 },
                { t = 3 },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'MINI' },
                { r = 'land_dmg' },
                { r = 'land_dmg' },
                { r = 'land_hp' },
                { r = 'land_hp' },
                { r = 'land_rof' },
                { r = 'land_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                -- T2: the cycle repeats
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'MINI' },
                { r = 'land_dmg' },
                { r = 'land_dmg' },
                { r = 'land_hp' },
                { r = 'land_hp' },
                { r = 'land_rof' },
                { r = 'land_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                -- T3: the cycle repeats
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'MINI' },
                { r = 'land_dmg' },
                { r = 'land_dmg' },
                { r = 'land_hp' },
                { r = 'land_hp' },
                { r = 'land_rof' },
                { r = 'land_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
            },

            eco = {
                -- v88 (owner order 12.11, the Economic character): economy
                -- FIRST - "полностью зациклен на усилении экономики". The
                -- parking steps ({u=MINI},{t=2},{t=3}) are kept (the v90
                -- unit parking depends on them); every doctrine slot goes
                -- to income/build-rate/discounts, with a token base shell
                -- and a trickle of unit unlocks so the army exists at all.
                { u = 'MINI' },
                { t = 2 },
                { t = 3 },
                -- T1: income first
                { r = 'econ_massrate' },
                { r = 'econ_bp' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { u = 'LAND' },
                { r = 'econ_massrate' },
                { r = 'econ_bp' },
                { r = 'spec_unit_cost' },
                { r = 'base_hp' },
                { u = 'LAND' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_energy' },
                -- T2: the discounts open, income keeps compounding
                { u = 'MINI' },
                { r = 'econ_massrate' },
                { r = 'econ_bp' },
                { r = 'econ_mass' },
                { u = 'LAND' },
                { r = 'spec_base_cost' },
                { r = 'spec_unit_cost' },
                { r = 'econ_bp' },
                { r = 'base_hp' },
                { u = 'LAND' },
                { r = 'econ_massrate' },
                { r = 'econ_energy' },
                -- T3: deep eco + the defensive shell
                { u = 'MINI' },
                { r = 'econ_massrate' },
                { r = 'econ_bp' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { u = 'LAND' },
                { r = 'spec_base_cost' },
                { r = 'spec_unit_cost' },
                { r = 'base_hp' },
                { r = 'intel_radar' },
                { u = 'LAND' },
                { r = 'econ_bp' },
                { r = 'econ_mass' },
            },

            land = {
                -- T1: parking + doctrine cycle
                { u = 'MINI' },
                { t = 2 },
                { t = 3 },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'MINI' },
                { r = 'land_dmg' },
                { r = 'land_dmg' },
                { r = 'land_hp' },
                { r = 'land_hp' },
                { r = 'land_rof' },
                { r = 'land_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                -- T2: the cycle repeats
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'MINI' },
                { r = 'land_dmg' },
                { r = 'land_dmg' },
                { r = 'land_hp' },
                { r = 'land_hp' },
                { r = 'land_rof' },
                { r = 'land_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                -- T3: the cycle repeats
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'MINI' },
                { r = 'land_dmg' },
                { r = 'land_dmg' },
                { r = 'land_hp' },
                { r = 'land_hp' },
                { r = 'land_rof' },
                { r = 'land_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
            },

            air = {
                -- T1: parking + doctrine cycle
                { u = 'MINI' },
                { t = 2 },
                { t = 3 },
                { u = 'AIR' },
                { u = 'AIR' },
                { u = 'AIR' },
                { u = 'MINI' },
                { r = 'air_dmg' },
                { r = 'air_dmg' },
                { r = 'air_hp' },
                { r = 'air_hp' },
                { r = 'air_rof' },
                { r = 'air_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                -- T2: the cycle repeats
                { u = 'AIR' },
                { u = 'AIR' },
                { u = 'AIR' },
                { u = 'MINI' },
                { r = 'air_dmg' },
                { r = 'air_dmg' },
                { r = 'air_hp' },
                { r = 'air_hp' },
                { r = 'air_rof' },
                { r = 'air_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                -- T3: the cycle repeats
                { u = 'AIR' },
                { u = 'AIR' },
                { u = 'AIR' },
                { u = 'MINI' },
                { r = 'air_dmg' },
                { r = 'air_dmg' },
                { r = 'air_hp' },
                { r = 'air_hp' },
                { r = 'air_rof' },
                { r = 'air_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
            },

            rush = {
                -- T1: parking + doctrine cycle
                { u = 'MINI' },
                { t = 2 },
                { t = 3 },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'MINI' },
                { r = 'land_dmg' },
                { r = 'land_dmg' },
                { r = 'econ_massrate' },
                { r = 'econ_massrate' },
                { r = 'spec_unit_cost' },
                { r = 'spec_unit_cost' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                { r = 'intel_optics' },
                { r = 'intel_radar' },
                -- T2: the cycle repeats
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'MINI' },
                { r = 'land_dmg' },
                { r = 'land_dmg' },
                { r = 'econ_massrate' },
                { r = 'econ_massrate' },
                { r = 'spec_unit_cost' },
                { r = 'spec_unit_cost' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                { r = 'intel_optics' },
                { r = 'intel_radar' },
                -- T3: the cycle repeats
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'LAND' },
                { u = 'MINI' },
                { r = 'land_dmg' },
                { r = 'land_dmg' },
                { r = 'econ_massrate' },
                { r = 'econ_massrate' },
                { r = 'spec_unit_cost' },
                { r = 'spec_unit_cost' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                { r = 'intel_optics' },
                { r = 'intel_radar' },
            },

            tech = {
                -- T1: parking + doctrine cycle
                { u = 'MINI' },
                { t = 2 },
                { t = 3 },
                { u = 'MINI' },
                { u = 'MINI' },
                { u = 'MINI' },
                { u = 'MINI' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { r = 'econ_mass' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'spec_unit_cost' },
                { r = 'spec_unit_cost' },
                { r = 'spec_base_cost' },
                { r = 'spec_base_cost' },
                { r = 'base_hp' },
                { r = 'base_hp' },
                { r = 'land_hp' },
                { r = 'air_hp' },
                -- T2: the cycle repeats
                { u = 'MINI' },
                { u = 'MINI' },
                { u = 'MINI' },
                { u = 'MINI' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { r = 'econ_mass' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'spec_unit_cost' },
                { r = 'spec_unit_cost' },
                { r = 'spec_base_cost' },
                { r = 'spec_base_cost' },
                { r = 'base_hp' },
                { r = 'base_hp' },
                { r = 'land_hp' },
                { r = 'air_hp' },
                -- T3: the cycle repeats
                { u = 'MINI' },
                { u = 'MINI' },
                { u = 'MINI' },
                { u = 'MINI' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { r = 'econ_mass' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'econ_energy' },
                { r = 'spec_unit_cost' },
                { r = 'spec_unit_cost' },
                { r = 'spec_base_cost' },
                { r = 'spec_base_cost' },
                { r = 'base_hp' },
                { r = 'base_hp' },
                { r = 'land_hp' },
                { r = 'air_hp' },
            },

            turtle = {
                -- T1: parking + doctrine cycle
                { u = 'MINI' },
                { t = 2 },
                { t = 3 },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'MINI' },
                { r = 'spec_base_cost' },
                { r = 'spec_base_cost' },
                { r = 'base_dmg' },
                { r = 'base_hp' },
                { r = 'base_rng' },
                { r = 'base_rof' },
                { r = 'base_vet' },
                { r = 'spec_shield' },
                { r = 'spec_shield_regen' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                -- T2: the cycle repeats
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'MINI' },
                { r = 'spec_base_cost' },
                { r = 'spec_base_cost' },
                { r = 'base_dmg' },
                { r = 'base_hp' },
                { r = 'base_rng' },
                { r = 'base_rof' },
                { r = 'base_vet' },
                { r = 'spec_shield' },
                { r = 'spec_shield_regen' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                -- T3: the cycle repeats
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'BUILDING' },
                { u = 'MINI' },
                { r = 'spec_base_cost' },
                { r = 'spec_base_cost' },
                { r = 'base_dmg' },
                { r = 'base_hp' },
                { r = 'base_rng' },
                { r = 'base_rof' },
                { r = 'base_vet' },
                { r = 'spec_shield' },
                { r = 'spec_shield_regen' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
            },

            navy = {
                -- T1: parking + doctrine cycle
                { u = 'MINI' },
                { t = 2 },
                { t = 3 },
                { u = 'NAVY' },
                { u = 'NAVY' },
                { u = 'NAVY' },
                { u = 'MINI' },
                { r = 'navy_dmg' },
                { r = 'navy_dmg' },
                { r = 'navy_hp' },
                { r = 'navy_hp' },
                { r = 'navy_rof' },
                { r = 'navy_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                -- T2: the cycle repeats
                { u = 'NAVY' },
                { u = 'NAVY' },
                { u = 'NAVY' },
                { u = 'MINI' },
                { r = 'navy_dmg' },
                { r = 'navy_dmg' },
                { r = 'navy_hp' },
                { r = 'navy_hp' },
                { r = 'navy_rof' },
                { r = 'navy_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
                -- T3: the cycle repeats
                { u = 'NAVY' },
                { u = 'NAVY' },
                { u = 'NAVY' },
                { u = 'MINI' },
                { r = 'navy_dmg' },
                { r = 'navy_dmg' },
                { r = 'navy_hp' },
                { r = 'navy_hp' },
                { r = 'navy_rof' },
                { r = 'navy_rof' },
                { r = 'econ_mass' },
                { r = 'econ_energy' },
                { r = 'econ_massrate' },
                { r = 'econ_mass' },
                { r = 'econ_bp' },
                { r = 'econ_bp' },
            },

            easy = {
                -- T1: 25 steps
                { u = 'MINI' },
                { t = 2 },
                { t = 3 },
                { r = 'econ_mass' },
                { u = 'LAND' },   { u = 'LAND' },
                { r = 'econ_energy' },
                { u = 'BUILDING' }, { u = 'BUILDING' },
                { r = 'econ_massrate' },
                { u = 'ANY' },
                { r = 'econ_massrate' }, { r = 'econ_massrate' },
                { u = 'MINI' },
                { u = 'LAND' },
                { r = 'base_hp' }, { r = 'econ_mass' },
                { u = 'AIR' },    { r = 'econ_bp' },
                { u = 'BUILDING' },
                { r = 'econ_massrate' }, { r = 'econ_massrate' },
                { r = 'intel_optics' },
                { u = 'LAND' },   { r = 'econ_energy' },
                { u = 'ANY' },    { r = 'econ_mass' },
                -- T2: 25 steps
                                { r = 'ab_vamp' },
{ t = 2 },
                { r = 'ab_vamp' },

                { u = 'LAND' },   { r = 'econ_mass' },
                { u = 'BUILDING' }, { r = 'econ_energy' },
                { u = 'MINI' },   { r = 'econ_massrate' },
                { u = 'LAND' },   { r = 'base_hp' },
                { u = 'BUILDING' }, { r = 'econ_mass' },
                { u = 'AIR' },    { r = 'econ_massrate' },
                { u = 'MINI' },   { r = 'base_dmg' },
                { u = 'LAND' },   { r = 'land_dmg' },
                { u = 'BUILDING' }, { r = 'air_dmg' },
                { u = 'AIR' },    { r = 'econ_bp' },
                { r = 'acu_bp' }, { r = 'econ_mass' },
                { rc = 'ECON' },
                { u = 'ANY' },    { r = 'econ_massrate' },
                -- T3: 26 steps
                { t = 3 },
                { r = 'ab_crit' },
                { r = 'sup_help' },

                { u = 'MINI' },   { r = 'econ_mass' },
                { u = 'LAND' },   { r = 'econ_bp' },
                { u = 'BUILDING' }, { r = 'econ_mass' },
                { u = 'MGEN' },   { r = 'land_dmg' },
                { u = 'MINI' },   { r = 'base_hp' },
                { u = 'AIR' },    { r = 'econ_massrate' },
                { u = 'LAND' },   { r = 'land_hp' },
                { u = 'BUILDING' }, { r = 'base_dmg' },
                { u = 'MGEN' },   { r = 'econ_bp' },
                { u = 'EXP' },    { r = 'econ_mass' },
                { u = 'AIR' },    { rc = 'ECON' },
                { u = 'MINI' },   { r = 'econ_massrate' },
                { u = 'ANY' },    { r = 'acu_bp' },
            },
        },

        -- M28 personality key (ScenarioInfo.ArmySetup[].AIPersonality,
        -- lowercased, trailing 'cheat' stripped) -> profile name.
        -- 'random' rolls 1-7 among adaptive/air/land/rush/tech/turtle/navy
        -- (mirrors the roulette of M28Chat.AssignAIPersonalityAndRating).
        -- Unknown personalities fall back to 'adaptive'.
        PersonalityProfile = {
            m28ai      = 'adaptive',
            m28aie     = 'easy',
            m28aiair   = 'air',
            m28ailand  = 'land',
            m28airush  = 'rush',
            m28aitech  = 'tech',
            m28aiturtle = 'turtle',
            m28ainavy  = 'navy',
            m28aieco    = 'eco',
            m28airandom = 'random',
        },
    },

    -- ---------------------------------------------------------------
    -- Purchased veterancy
    -- ---------------------------------------------------------------
    -- Since v13 a purchased level is a REAL engine veteran level
    -- (unit:AddVetLevel, owner decision 2026-09-26): stars, +health and
    -- per-tech regen all come from the engine / the Veterancy Unlimited
    -- mod, uncapped. No config knobs of our own remain here.

    -- ---------------------------------------------------------------
    -- Upgrade reset
    -- ---------------------------------------------------------------
    -- Share of spent resources returned by the reset button (queued
    -- entries are cancelled with a full refund, like RMB).
    ResetRefund = 0.8,

    -- Hard floor for any multiplier.
    MinMult = 0.25,

    -- ---------------------------------------------------------------
    -- Unit categories (FA expressions, parsed with
    -- ParseEntityCategoryProperly at match start, sim side).
    -- ---------------------------------------------------------------
    Categories = {
        ACU          = 'COMMAND',
        BaseAll      = 'STRUCTURE',
        BaseWeapons  = 'STRUCTURE * (TECH1 + TECH2 + TECH3) - NUKE - (TECH3 * ARTILLERY)',
        Exclude      = 'SATELLITE + url0401',
        NoRateOfFire = 'ANTIMISSILE + NUKE',
    },

    SkipWeapons = {
        DeathWeapon    = true,
        DeathImpact    = true,
        TeleportWeapon = true,
    },

    SkipDamage = {
        OverCharge     = true,
        AutoOverCharge = true,
    },

    SkipRateOfFire = {
        OverCharge     = true,
        AutoOverCharge = true,
    },

    -- ---------------------------------------------------------------
    -- Tech tiers
    -- ---------------------------------------------------------------
    Tiers = {
        Enabled   = true,
        EnhanceGate = {
            tier2 = { AdvancedEngineering = true },
            tier3 = { T3Engineering       = true },
        },
    },

    -- ---------------------------------------------------------------
    -- Unit research
    -- ---------------------------------------------------------------
    Units = {
        Enabled   = true,
        RpMult    = 1.0,   -- price = unit mass * multiplier
        RpMin     = 100,   -- minimum price of any unit research
        TimeFixed = 60,    -- base research time (accelerated by BP), s
    },
}

-- ---------------------------------------------------------------------
-- v58 (owner order 2026-10-08): lobby toggles - individual buff KINDS the
-- host can switch off. Maps a research id to its option key in
-- lua/AI/LobbyOptions/lobbyoptions.lua; ids without an entry are always
-- available. Read by control.lua (LoadOptions / Enqueue) and mirrored to
-- the panel via Sync.RSR.Cfg.off.
-- ---------------------------------------------------------------------

LOBBY_GROUPS = {
    land_dmg = 'RSR_LandAttack',   land_hp = 'RSR_LandDefense',
    land_rof = 'RSR_LandMobility',
    air_dmg  = 'RSR_AirAttack',    air_hp  = 'RSR_AirDefense',
    air_rof  = 'RSR_AirMobility',
    navy_dmg = 'RSR_NavyAttack',   navy_hp = 'RSR_NavyDefense',
    navy_rof = 'RSR_NavyMobility',
    land_vet = 'RSR_Veterancy',    air_vet = 'RSR_Veterancy',
    navy_vet = 'RSR_Veterancy',
    -- v73 (owner report 24.10): the sections that had no off switch at
    -- all - one toggle per panel section
    base_dmg = 'RSR_Base',     base_rof = 'RSR_Base',     base_rng = 'RSR_Base',
    base_hp  = 'RSR_Base',     base_vet = 'RSR_Base',
    acu_dmg  = 'RSR_ACU',      acu_rof  = 'RSR_ACU',      acu_rng  = 'RSR_ACU',
    acu_hp   = 'RSR_ACU',      acu_spd  = 'RSR_ACU',      acu_bp   = 'RSR_ACU',
    acu_vet  = 'RSR_ACU',
    econ_mass = 'RSR_ECON',    econ_energy = 'RSR_ECON',
    econ_massrate = 'RSR_ECON', econ_bp = 'RSR_ECON',
    intel_optics = 'RSR_INTEL', intel_radar = 'RSR_INTEL',
    spec_shield = 'RSR_SPEC',  spec_shield_regen = 'RSR_SPEC',
    spec_shield_size = 'RSR_SPEC', spec_unit_cost = 'RSR_SPEC',
    spec_base_cost = 'RSR_SPEC', spec_rpinc = 'RSR_SPEC',
    -- v74: the two new sections - one toggle per section (the whole
    -- СПОСОБНОСТИ / ПОДДЕРЖКА КОМАНДОВАНИЯ trees; ids below)
    ab_aur_regen = 'RSR_Ability', ab_aur_rage = 'RSR_Ability',
    ab_aur_speed = 'RSR_Ability', ab_aur_rof = 'RSR_Ability',
    ab_aur_vision = 'RSR_Ability', ab_aur_shield = 'RSR_Ability',
    ab_aur_build = 'RSR_Ability', ab_aur_stead = 'RSR_Ability',
    ab_aur_banner = 'RSR_Ability', ab_aur_legend = 'RSR_Ability',
    ab_vamp = 'RSR_Ability', ab_rebirth = 'RSR_Ability',
    ab_vetfury = 'RSR_Ability', ab_trance = 'RSR_Ability',
    ab_doublevolley = 'RSR_Ability', ab_crit = 'RSR_Ability',
    ab_laststand = 'RSR_Ability', ab_ram = 'RSR_Ability',
    ab_discipline = 'RSR_Ability', ab_hospital = 'RSR_Ability',
    ab_plague = 'RSR_Ability', ab_soulharvest = 'RSR_Ability',
    ab_deathdealer = 'RSR_Ability', ab_salvage = 'RSR_Ability',
    ab_camouflage = 'RSR_Ability', ab_optics = 'RSR_Ability',
    ab_sensornet = 'RSR_Ability', ab_battlerecon = 'RSR_Ability',
    ab_repairdebt = 'RSR_Ability', ab_shieldrecycle = 'RSR_Ability',
    ab_invest = 'RSR_Ability', ab_flak = 'RSR_Ability',
    ab_shrapnel = 'RSR_Ability', ab_sheath = 'RSR_Ability',
    ab_vetsteel = 'RSR_Ability', ab_thunder = 'RSR_Ability',
    ab_bloodpact = 'RSR_Ability', ab_backtoback = 'RSR_Ability',
    ab_wareco = 'RSR_Ability', ab_autofix = 'RSR_Ability',
    ab_shieldall = 'RSR_Ability',
    sup_arty = 'RSR_Support', sup_mlr = 'RSR_Support',
    sup_tac = 'RSR_Support', sup_nuke = 'RSR_Support',
    sup_laser = 'RSR_Support', sup_airraid = 'RSR_Support',
    sup_cluster = 'RSR_Support', sup_emp = 'RSR_Support',
    sup_help = 'RSR_Support', sup_engs = 'RSR_Support',
    sup_turrets = 'RSR_Support', sup_armor = 'RSR_Support',
    sup_airwing = 'RSR_Support', sup_convoy = 'RSR_Support',
    sup_mercs = 'RSR_Support', sup_reserve = 'RSR_Support',
    sup_eye = 'RSR_Support', sup_omni = 'RSR_Support',
    sup_intercept = 'RSR_Support', sup_blips = 'RSR_Support',
    sup_jam = 'RSR_Support', sup_repair = 'RSR_Support',
    sup_forsage = 'RSR_Support', sup_stim = 'RSR_Support',
    sup_aaumbrella = 'RSR_Support', sup_smoke = 'RSR_Support',
    sup_shieldwave = 'RSR_Support', sup_evac = 'RSR_Support',
    sup_overdrive = 'RSR_Support', sup_nshield = 'RSR_Support',
}

-- ---------------------------------------------------------------------
-- Research classes (panel sections)
-- ---------------------------------------------------------------------

CLASSES = {
    { key = 'LAND' },
    { key = 'AIR' },
    { key = 'NAVY' },
    { key = 'BASE' },
    { key = 'ACU' },
    { key = 'ECON' },
    { key = 'INTEL' },
    { key = 'SPEC' },
    { key = 'ABILITY' },
    { key = 'SUPPORT' },
    { key = 'TIER' },
    { key = 'UNIT' },
}

-- ---------------------------------------------------------------------
-- Research definitions.
--
-- Display names and descriptions live in modules/loc.lua under
-- res_<id>_name / res_<id>_desc (owner rule: English code, localized
-- player-facing text).
--
-- Domain buffs are SPLIT back per domain (owner order 2026-09-25:
-- "why did you merge land / air / navy into one category? I did not
-- ask for that - split them back"). Prices are the ORIGINAL legacy
-- per-domain lines, so the totals match the former merged researches
-- (owner choice: a third of the merged price, i.e. the same total):
--   Attack    land 1800 + air 2000 + navy 2000 = 5800 (dmg + rng)
--   Defense   land 1700 + air 1800 + navy 1800 = 5300 (hp + regen)
--   Mobility  land 1600 + air 1800 + navy 1700 = 5100 (rof + spd)
-- ---------------------------------------------------------------------

RESEARCH = {

    -- ---------------- LAND: land forces ----------------
    -- v42 (owner order 2026-10-02 evening): the Attack buff also raises
    -- the PROJECTILE SPEED (high-arc guns only - the weapon hook filters)
    -- and the PROJECTILE LIFETIME of the buffed weapons. Additive steps,
    -- same 10% per level, straight summation with the other stats.
    { id = 'land_dmg',
      classes = { 'LAND' },
      stats   = { { stat = 'DAMAGE', step = 10 }, { stat = 'RANGE', step = 10 },
                  { stat = 'PSPEED', step = 10 }, { stat = 'PLIFE',  step = 10 } },
      mass = 1800, energy = 1800, time = 5, aiWeight = 7 },

    { id = 'land_hp',
      classes = { 'LAND' },
      stats   = { { stat = 'HEALTH', step = 10 }, { stat = 'REGEN', step = 0.5 } },
      mass = 1700, energy = 1700, time = 6, aiWeight = 6 },

    { id = 'land_rof',
      classes = { 'LAND' },
      stats   = { { stat = 'ROF', step = 10 }, { stat = 'SPEED', step = 5 } },
      mass = 1600, energy = 1600, time = 5, aiWeight = 5 },

    -- veterancy: kept per-domain, separate research (owner 2026-09-25)
    -- no max: real veteran levels are uncapped (the owner runs the
    -- Veterancy Unlimited mod, owner decision 2026-09-26)
    { id = 'land_vet',
      classes = { 'LAND' },
      stats   = { { stat = 'VETERAN', step = 1 } },
      mass = 10000, energy = 250000, time = 6, growth = 1.25, aiWeight = 2 },

    -- ---------------- AIR: air forces ----------------
    { id = 'air_dmg',
      classes = { 'AIR' },
      stats   = { { stat = 'DAMAGE', step = 10 }, { stat = 'RANGE', step = 10 } },
      mass = 2000, energy = 2000, time = 6, aiWeight = 7 },

    { id = 'air_hp',
      classes = { 'AIR' },
      stats   = { { stat = 'HEALTH', step = 10 }, { stat = 'REGEN', step = 0.5 } },
      mass = 1800, energy = 1800, time = 6, aiWeight = 6 },

    { id = 'air_rof',
      classes = { 'AIR' },
      stats   = { { stat = 'ROF', step = 10 }, { stat = 'SPEED', step = 5 } },
      mass = 1800, energy = 1800, time = 6, aiWeight = 5 },

    { id = 'air_vet',
      classes = { 'AIR' },
      stats   = { { stat = 'VETERAN', step = 1 } },
      mass = 10000, energy = 250000, time = 6, growth = 1.25, aiWeight = 2 },

    -- ---------------- NAVY: naval forces ----------------
    { id = 'navy_dmg',
      classes = { 'NAVY' },
      stats   = { { stat = 'DAMAGE', step = 10 }, { stat = 'RANGE', step = 10 } },
      mass = 2000, energy = 2000, time = 6, aiWeight = 7 },

    { id = 'navy_hp',
      classes = { 'NAVY' },
      stats   = { { stat = 'HEALTH', step = 10 }, { stat = 'REGEN', step = 0.5 } },
      mass = 1800, energy = 1800, time = 6, aiWeight = 6 },

    { id = 'navy_rof',
      classes = { 'NAVY' },
      stats   = { { stat = 'ROF', step = 10 }, { stat = 'SPEED', step = 5 } },
      mass = 1700, energy = 1700, time = 5, aiWeight = 5 },

    { id = 'navy_vet',
      classes = { 'NAVY' },
      stats   = { { stat = 'VETERAN', step = 1 } },
      mass = 10000, energy = 250000, time = 6, growth = 1.25, aiWeight = 2 },

    -- ---------------- BASE: buildings ----------------
    -- v42: buildings Attack carries PSPEED/PLIFE too (land + base only,
    -- owner decision; air and navy are NOT touched by these stats).
    { id = 'base_dmg',
      classes = { 'BASE' }, stats = { { stat = 'DAMAGE', step = 10 },
                  { stat = 'PSPEED', step = 10 }, { stat = 'PLIFE',  step = 10 } },
      mass = 1000, energy = 1000, time = 5, aiWeight = 8 },

    -- v56 (owner order 2026-10-07, queue task 7): defence rof -25%,
    -- defence range +25% (see base_rng below)
    { id = 'base_rof',
      classes = { 'BASE' }, stats = { { stat = 'ROF', step = 10 } },
      mass = 675,  energy = 675,  time = 5, aiWeight = 6 },

    { id = 'base_rng',
      classes = { 'BASE' }, stats = { { stat = 'RANGE', step = 10 } },
      mass = 1000, energy = 1000, time = 5, aiWeight = 4 },

    { id = 'base_hp',
      classes = { 'BASE' },
      stats   = { { stat = 'HEALTH', step = 10 }, { stat = 'REGEN', step = 0.5 } },
      mass = 1200, energy = 1200, time = 6, aiWeight = 7 },

    { id = 'base_vet',
      classes = { 'BASE' }, stats = { { stat = 'VETERAN', step = 1 } },
      mass = 10000, energy = 250000, time = 6, growth = 1.25, aiWeight = 2 },

    -- ---------------- ACU: commander ----------------
    { id = 'acu_dmg',
      classes = { 'ACU' }, stats = { { stat = 'DAMAGE', step = 10 } },
      mass = 1500, energy = 1500, time = 6, aiWeight = 5 },

    { id = 'acu_rof',
      classes = { 'ACU' }, stats = { { stat = 'ROF', step = 10 } },
      mass = 1400, energy = 1400, time = 6, aiWeight = 4 },

    { id = 'acu_rng',
      classes = { 'ACU' }, stats = { { stat = 'RANGE', step = 10 } },
      mass = 1200, energy = 1200, time = 6, aiWeight = 4 },

    { id = 'acu_hp',
      classes = { 'ACU' },
      stats   = { { stat = 'HEALTH', step = 10 }, { stat = 'REGEN', step = 0.5 } },
      mass = 1600, energy = 1600, time = 7, aiWeight = 6 },

    -- v56 (owner order 2026-10-07, queue task 4): speed buffs halved
    { id = 'acu_spd',
      classes = { 'ACU' }, stats = { { stat = 'SPEED', step = 5 } },
      mass = 900,  energy = 900,  time = 4, aiWeight = 3 },

    { id = 'acu_bp',
      classes = { 'ACU' }, stats = { { stat = 'BUILDPOWER', step = 10 } },
      mass = 1300, energy = 1300, time = 6, aiWeight = 5 },

    { id = 'acu_vet',
      classes = { 'ACU' }, stats = { { stat = 'VETERAN', step = 1 } },
      mass = 10000, energy = 250000, time = 6, growth = 1.25, aiWeight = 3 },

    -- ---------------- ECON: economy ----------------
    -- [RMPctX2] (owner order 2026-10-21): the percentage extraction
    -- base effect is DOUBLED (+10% -> +20% mass income per level) with
    -- the node price matched x2 so the RP-per-percent rate stays put.
    { id = 'econ_mass',
      classes = { 'ECON' }, stats = { { stat = 'MASSPROD', step = 20 } },
      mass = 4000, energy = 4000, time = 8, aiWeight = 7 },

    { id = 'econ_energy',
      classes = { 'ECON' }, stats = { { stat = 'ENERGYPROD', step = 10 } },
      mass = 1500, energy = 1500, time = 8, aiWeight = 7 },

    -- v55 (owner order 2026-10-07): FLAT mass income ON THE PLAYER'S
    -- MASS EXTRACTORS ONLY - +1 mass/s per level to every extractor
    -- the army owns (unlike the percentage econ_mass above, which
    -- covers every producer: mexes, fabricators, RAS commanders, the
    -- pack's mass generators). Implemented as a patched blueprint
    -- value on the extractor (apply.lua ApplyMassFlat): visible in the
    -- resource bar income, survives every production recalculation,
    -- and composes cleanly with the percentage buff -
    --     final = (base + flat) * (1 + pct)
    -- The v53-v54 army-wide storage drip is GONE: GiveResource never
    -- shows as income and is silently capped at full storage, which is
    -- why the research "did not work". Price ladder (v59: growth
    -- lowered 1.5 -> 1.2 by the owner order - the x1.5 ladder exploded
    -- past 400k RP on the default x100 lobby multipliers):
    -- RP 150/180/216/259/311/..., resource mode 300/360/432/518/622/...
    -- mass only. Unlimited levels (kept from v54).
    { id = 'econ_massrate',
      classes = { 'ECON' }, stats = { { stat = 'MASSRATE', step = 0.25 } },  -- v57: owner order - quarter the flat extractor yield
      rp = 150, mass = 300, energy = 300, time = 6, growth = 1.2,
      aiWeight = 6 },

    { id = 'econ_bp',
      classes = { 'ECON' }, stats = { { stat = 'BUILDPOWER', step = 10 } },
      mass = 1800, energy = 1800, time = 8, aiWeight = 6 },

    -- ---------------- INTEL: sensors (v27, owner order 2026-10-01) ----
    -- Army-wide sensor buffs. Optics raises the VISION radius of every
    -- own unit; the radar network raises the RADAR radius of the units
    -- that already carry one in the blueprint (the engine cannot grant a
    -- sensor a unit never had - SetIntelRadius/InitIntel('Radar') only
    -- resize/enable what exists). Sonar and omni are NOT covered here.
    { id = 'intel_optics',
      classes = { 'INTEL' }, stats = { { stat = 'VISION', step = 8 } },
      mass = 1600, energy = 1600, time = 8, aiWeight = 5 },

    { id = 'intel_radar',
      classes = { 'INTEL' }, stats = { { stat = 'RADAR', step = 10 } },
      mass = 1800, energy = 1800, time = 8, aiWeight = 4 },

    -- ---------------- SPEC: special ----------------
    -- Army-wide bonuses. Build discounts are applied at construction
    -- time via a temporary MassBuildAdjMod/EnergyBuildAdjMod wrapper
    -- (Roguelike Mode pattern). Army-wide regen moved into troops
    -- Defense in v7.
    { id = 'spec_shield',
      classes = { 'SPEC' }, stats = { { stat = 'SHIELD', step = 10 } },
      mass = 1800, energy = 1800, time = 7, aiWeight = 3 },

    { id = 'spec_shield_regen',
      classes = { 'SPEC' }, stats = { { stat = 'SHIELDREGEN', step = 10 } },
      mass = 1500, energy = 1500, time = 6, aiWeight = 3 },

    { id = 'spec_shield_size',
      classes = { 'SPEC' }, stats = { { stat = 'SHIELDSIZE', step = 5 } },
      mass = 2200, energy = 2200, time = 8, aiWeight = 2, max = 20 },

    -- v56 (owner order 2026-10-07, queue task 6): the two discount
    -- researches are the strongest lines in the tree, so their cap
    -- doubles (10 -> 20 levels) and the price ladder steepens from
    -- x1.25 to x1.5 per level - level 20 costs about 2200x level 1.
    { id = 'spec_unit_cost',
      classes = { 'SPEC' }, stats = { { stat = 'UNITCOST', step = 5 } },
      mass = 10000, energy = 250000, time = 6, growth = 1.5, max = 20, aiWeight = 2 },

    { id = 'spec_base_cost',
      classes = { 'SPEC' }, stats = { { stat = 'BUILDCOST', step = 5 } },
      mass = 10000, energy = 250000, time = 6, growth = 1.5, max = 20, aiWeight = 2 },
    -- [RMv90] (owner order 14.11: "в раздел Спец бафы добавь новый баф -
    -- пассивный прирост РП, размер и цену придумай сам"): +20% RP income
    -- per level (x2 at L5, x3 at L10). The multiplier rides the gross
    -- gain in IncomeThread (control.lua), so the lobby income
    -- coefficient keeps its meaning. Priced like the discount lines -
    -- a global-economy effect is a long-term investment ladder.
    { id = 'spec_rpinc',
      classes = { 'SPEC' }, stats = {},
      mass = 5000, energy = 100000, time = 25, growth = 1.45, max = 10,
      aiWeight = 2 },

    -- ---------------- TIER: tech tiers ----------------
    -- One-shot (max = 1). RP price is set explicitly; the resource-mode
    -- price comes from CONFIG.Res (T2 10k / T3 30k mass, energy x40).
    -- time is the BASE, the real research time = time * CONFIG.TimeMult
    -- (10x): tier2 120 -> 1200 s (owner order 2026-09-25 night: "1800 s
    -- is half an hour, too long"), tier3 180 -> 1800 s.
    { id = 'tier2',
      classes = { 'TIER' }, stats = {},
      rp = 10000, time = 120, growth = 1.0, max = 1, aiWeight = 10 },

    { id = 'tier3',
      classes = { 'TIER' }, stats = {},
      rp = 30000, time = 180, growth = 1.0, max = 1, aiWeight = 10 },

    -- ================================================================
    -- ================================================================
    { id = 'sup_field_aa', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'fieldspawn', units = { 'uel0205', 'ual0205', 'url0205', 'xsl0205' }, n = { 1, 2, 3 }, cd = 180, tier = 2 },
      mass = 8000, energy = 160000, time = 30, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'sup_jam', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'fieldspawn', units = { 'xsc9002', 'xsc9002', 'xsc9002', 'xsc9002' }, n = 1, cd = 240, tier = 2 },
      mass = 4000, energy = 80000, time = 20, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'sup_field_shield', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'fieldspawn', units = { 'uel0307', 'ual0307', 'url0306', 'xsl0307' }, n = { 1, 1, 2 }, cd = 240, tier = 3 },
      mass = 10000, energy = 200000, time = 35, growth = 1.5, max = 3,
      aiWeight = 1 },
    { id = 'sup_field_assault', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'fieldspawn', units = { 'uel0303', 'ual0303', 'url0303', 'xsl0303' }, n = { 1, 1, 2 }, cd = 240, tier = 3 },
      mass = 12000, energy = 240000, time = 40, growth = 1.5, max = 3,
      aiWeight = 1 },
    { id = 'sup_sacu', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'fieldspawn', units = { 'uel0301', 'ual0301', 'url0301', 'xsl0301' }, n = 1, cd = 420, tier = 3 },
      mass = 30000, energy = 600000, time = 80, growth = 1.0, max = 3,
      aiWeight = 1 },
    { id = 'sup_field_intel', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'fieldspawn', units = { 'ura0009', 'ura0009', 'ura0009', 'ura0009' }, n = 1, cd = 300, tier = 2 },
      mass = 6000, energy = 120000, time = 25, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'sup_field_repair', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'fieldregen', radius = { 20, 25, 30 }, cd = 180 },
      mass = 6000, energy = 120000, time = 25, growth = 1.5, max = 3,
      aiWeight = 2 },
    -- v90 PHASE C (owner decisions, enh_table_2810): passives
    -- Реализовать + supports Изменить, values = his Правка columns
    { id = 'ab_vamp', classes = { 'ABILITY' }, stats = {},
      pass = { k = 'onkill', heal = { 5, 10, 15 } },
      mass = 6000, energy = 120000, time = 25, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'ab_vetfury', classes = { 'ABILITY' }, stats = {},
      pass = { k = 'onkill', chance = { 1, 2, 3 } },
      mass = 7000, energy = 140000, time = 30, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'ab_crit', classes = { 'ABILITY' }, stats = {},
      pass = { k = 'ondamage', chance = { 5, 10, 25 } },
      mass = 8000, energy = 160000, time = 30, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'ab_hospital', classes = { 'ABILITY' }, stats = {},
      pass = { k = 'oocRegen', pct = { 0.01, 0.02, 0.03 }, after = 10 },
      mass = 7000, energy = 140000, time = 28, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'ab_soulharvest', classes = { 'ABILITY' }, stats = {},
      pass = { k = 'rp', rpMult = { 0.10, 0.25, 0.50 } },
      mass = 9000, energy = 180000, time = 32, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'ab_invest', classes = { 'ABILITY' }, stats = {},
      pass = { k = 'ecoSave', pct = { 0.01, 0.02, 0.04 } },
      mass = 5000, energy = 100000, time = 22, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'ab_wareco', classes = { 'ABILITY' }, stats = {},
      pass = { k = 'ecoSave', pct = { 0.01, 0.02, 0.04 } },
      mass = 5000, energy = 100000, time = 22, growth = 1.5, max = 3,
      aiWeight = 2 },
    -- [RMv89] (owner order 13.11: «новая пассивка, дающая всем юнитам
    -- щиты (из мода ResearchFAF)»; донор - rf_abilities_checklist.xlsx
    -- строка 41 «Персональные щиты: щит = ХП юнита x2..x10 всем
    -- мобильным»): personal shield on EVERY own mobile unit, shield HP
    -- = unit max HP x mult. 3 levels: x2 / x5 / x10 (донорские 5
    -- ступеней ужаты до стандартных трёх RM v90). Native bp-shields
    -- are not touched; own shields are rebuilt on level-up.
    { id = 'ab_shieldall', classes = { 'ABILITY' }, stats = {},
      pass = { k = 'shieldAll', mult = { 2, 5, 10 } },
      mass = 8000, energy = 160000, time = 30, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'sup_arty', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'strike', caster = 'rmstrike01', cd = 90, n = 10, scatter = 6, tier = { 1, 2, 3 } },
      mass = 12000, energy = 240000, time = 40, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'sup_mlr', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'strike', caster = 'rmstrike01', cd = 60, n = { 18, 36, 72 }, scatter = 12 },
      mass = 10000, energy = 200000, time = 35, growth = 1.5, max = 3,
      aiWeight = 2 },
    { id = 'sup_armor', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'summon', pick = 'miniexp', n = { 1, 2, 3 }, cd = 300, tier = { 1, 2, 3 } },
      mass = 20000, energy = 400000, time = 60, growth = 1.0, max = 3,
      aiWeight = 1 },
    { id = 'sup_airwing', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'summon', pick = 'int', n = { 15, 37, 87 }, cd = 120 },
      mass = 12000, energy = 240000, time = 40, growth = 1.0, max = 3,
      aiWeight = 2 },
    { id = 'sup_convoy', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'summon', pick = 'ship', n = { 2, 4, 8 }, cd = 300, tier = { 1, 2, 3 } },
      mass = 15000, energy = 300000, time = 50, growth = 1.0, max = 3,
      aiWeight = 1 },
    { id = 'sup_reserve', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'summon', pick = 'army', n = { 150, 250, 400 }, cd = 360, tier = { 1, 2, 3 } },
      mass = 40000, energy = 800000, time = 90, growth = 1.0, max = 3,
      aiWeight = 1 },
    -- v90 PHASE B (owner order 29.10): the RF actives return ONE
    -- PER ABILITY, each verified by the selftest probe before the
    -- next one is added.
    { id = 'sup_eng_t1', classes = { 'SUPPORT' }, stats = {},
      ab = { k = 'fieldspawn', units = { 'uel0105', 'ual0105', 'url0105', 'xsl0105' }, n = { 1, 2, 3 }, cd = 120 },
      mass = 3000, energy = 60000, time = 20, growth = 1.5, max = 3,
      aiWeight = 3 },
    -- v88.3 (owner order 28.10 late night): the ResearchFAF active
    -- abilities are REMOVED again by the owner's order - the
    -- SUPPORT section stays an empty clean sheet.
    -- ================================================================
}

-- ---------------------------------------------------------------------
-- Index by id
-- ---------------------------------------------------------------------

INDEX = {}
for i = 1, table.getn(RESEARCH) do
    INDEX[RESEARCH[i].id] = RESEARCH[i]
end

-- ---------------------------------------------------------------------
-- Price math. level = number of the level being bought, from 1.
-- ---------------------------------------------------------------------

-- Category price multiplier of a def (v10): tiers get TierCostMult,
-- everything else (buffs) gets BuffCostMult. Unit research has its own
-- path (UnitRpOf/UnitResOf, lobby RSR_RpUnitMult) and never lands here.
local function CatCostMult(def)
    if def.classes ~= nil and def.classes[1] == 'TIER' then
        return CONFIG.TierCostMult or 1
    end
    return CONFIG.BuffCostMult or 1
end

-- v69 per-buff lobby multipliers (task 22). Lookups by research id;
-- a missing entry (or a whole missing map - a launch with no lobby
-- options) means x1. Tiers have no per-buff keys, so they are
-- untouched by construction.
local function PerBuffPower(def)
    local t = CONFIG.BuffPower
    if t ~= nil then
        local m = t[def.id]
        if m ~= nil and m > 0 then return m end
    end
    return 1
end

local function PerBuffPrice(def)
    local t = CONFIG.BuffPrice
    if t ~= nil then
        local m = t[def.id]
        if m ~= nil and m > 0 then return m end
    end
    return 1
end

-- Resource-mode price (mass, energy) of a level.
function CostOf(def, level)
    local g = def.growth or CONFIG.Growth
    local cat = CatCostMult(def)
    local m, e
    if def.mass ~= nil and def.energy ~= nil then
        -- v27 currency split: buff researches cost MASS ONLY in the
        -- resource mode (tiers keep both currencies via the TIER branch
        -- below). def.energy still feeds the RP-mode price (RpCostOf).
        m = def.mass * (CONFIG.CostMult or 1)
        e = 0
    elseif def.classes ~= nil and def.classes[1] == 'TIER' then
        -- tiers carry their resource price in CONFIG.Res
        if def.id == 'tier2' then
            m = CONFIG.Res.Tier2Mass
        else
            m = CONFIG.Res.Tier3Mass
        end
        e = m * (CONFIG.Res.EnergyRatio or 40)
        m = m * (CONFIG.CostMult or 1)
        e = e * (CONFIG.CostMult or 1)
    else
        return 0, 0
    end
    m = m * cat
    e = e * cat
    -- v69: the per-buff lobby price multiplier (task 22) - buffs only,
    -- tiers have no per-buff keys. Composes with everything above.
    if def.classes ~= nil and def.classes[1] ~= 'TIER' then
        local pb = PerBuffPrice(def)
        m = m * pb
        e = e * pb
    end
    for i = 1, level - 1 do
        m = m * g
        e = e * g
    end
    return math.floor(m + 0.5), math.floor(e + 0.5)
end

-- Research time of a level in seconds (with CONFIG.TimeMult). Tiers can
-- also be stretched by TierTimeMult (v10 lobby option).
function TimeOf(def, level)
    local g = def.growth or CONFIG.Growth
    local t = def.time * (CONFIG.TimeMult or 1)
    if def.classes ~= nil and def.classes[1] == 'TIER' then
        t = t * (CONFIG.TierTimeMult or 1)
    end
    for i = 1, level - 1 do
        t = t * g
    end
    return t
end

-- Level cap of a specific research.
function MaxOf(def)
    local m = def.max or CONFIG.MaxLevel
    if m == nil or m <= 0 then return 999 end
    return m
end

-- RP price of a level: explicit def.rp (tiers) or derived from the
-- legacy mass/energy price via CONFIG.Rp factors.
function RpCostOf(def, level)
    local base = def.rp
    if base == nil then
        base = def.mass * (CONFIG.Rp.MassFactor or 0.35)
            + def.energy * (CONFIG.Rp.EnergyFactor or 0.0005)
    end
    local g = def.growth or CONFIG.Growth
    local v = base * (CONFIG.CostMult or 1) * CatCostMult(def)
    -- v69: the per-buff lobby price multiplier (task 22), RP economy
    -- too - tiers carry no per-buff keys.
    if def.classes ~= nil and def.classes[1] ~= 'TIER' then
        v = v * PerBuffPrice(def)
    end
    for i = 1, level - 1 do
        v = v * g
    end
    return math.floor(v + 0.5)
end

-- Effective step of one stat line of a level, with the lobby strength
-- multiplier (v10). Sim: RecomputeStats; UI: FmtEffect. Veterancy is
-- never scaled (a step is a whole veteran level, owner decision
-- 2026-09-26); tiers carry no stats, their step guard is insurance.
function StepOf(def, sd)
    if sd == nil then return 0 end
    if sd.stat == 'VETERAN' then return sd.step end
    -- [RMFlatScale] (owner order 2026-10-21, confirmed by the owner the
    -- next morning): the flat extractor yield scales with the lobby buff
    -- multiplier like every other econ effect - the v53 immunity is
    -- REPEALED. Base stays +0.25 mass/s per level at x1.
    if def.classes ~= nil and def.classes[1] == 'TIER' then return sd.step end
    -- v69 (task 22): global buff power x the PER-BUFF lobby multiplier
    -- of this one research.
    return sd.step * (CONFIG.BuffPowerMult or 1) * PerBuffPower(def)
end

-- Find a definition by id.
function Find(id)
    return INDEX[id]
end

-- ---------------------------------------------------------------------
-- Units (shared by sim and UI: same selection, prices and tiers)
-- ---------------------------------------------------------------------

-- Unit tech level from the blueprint: 1/2/3/4 (4 = experimental).
function ModUnitTech(bp)
    local cats = bp.Categories
    if cats ~= nil then
        if table.find(cats, 'EXPERIMENTAL') then return 4 end
        if table.find(cats, 'TECH3')        then return 3 end
        if table.find(cats, 'TECH2')        then return 2 end
    end
    return 1
end

-- Which tier must be unlocked to research a unit of this tech level.
function UnitTierNeeded(tech)
    if tech >= 3 then return 3 end
    if tech >= 2 then return 2 end
    return 1
end

-- Unit domain for the UNITS page filter.
function ModUnitDomain(bp)
    local cats = bp.Categories
    if cats == nil then return 'LAND' end
    if table.find(cats, 'STRUCTURE') then return 'BASE' end
    if table.find(cats, 'AIR') then return 'AIR' end
    if table.find(cats, 'NAVAL') then return 'NAVY' end
    if table.find(cats, 'NAV') then return 'NAVY' end
    return 'LAND'
end

-- v99 (owner order 21.11): category chip of a unit for the UNITS page.
-- Four experimental groups by the owner's list - EXP_LAND (наземные
-- эксперименталы), EXP_AIR (воздушные), EXP_NAVY (морские), EXP_STRUCT
-- (стационарные) - plus the classic ECON / DEF / SUP / LAND / AIR /
-- NAVY; a unit lands in the FIRST matching group by the owner's
-- priority: EXP > ECON > DEF > SUP > LAND > AIR > NAVY. Everything that
-- matches none (rare: script-spawned leftovers) shows under LAND only
-- through the "ALL" chip being always available.
-- The experimental domain check includes the classic v34 mini-exp
-- signature (drag-build engineers' minis) so the old MINI population
-- spreads over the four new groups.
-- v99 (owner order 21.11: the MINI subgroup is retired; four
-- experimental subgroups instead - ground / air / naval / stationary
-- experimental). An experimental unit (EXPERIMENTAL, MINIEXP or the
-- classic mini-exp signature) lands in its domain group FIRST; the
-- priority is now EXP > ECON > DEF > SUP > LAND > AIR > NAVY.
function ModUnitCat(bp)
    local ch = bp.CategoriesHash
    if ch == nil then return 'LAND' end
    if ch.EXPERIMENTAL == true or ch.MINIEXP == true
       or (ch.LAND == true and ch.MOBILE == true
           and ch.DRAGBUILD == true and ch.NEEDMOBILEBUILD == true
           and (ch.BUILTBYTIER1ENGINEER == true
                or ch.BUILTBYTIER2ENGINEER == true
                or ch.BUILTBYTIER3ENGINEER == true)) then
        if ch.STRUCTURE == true then return 'EXP_STRUCT' end
        if ch.AIR == true then return 'EXP_AIR' end
        if ch.NAVAL == true or ch.NAV == true then return 'EXP_NAVY' end
        return 'EXP_LAND'
    end
    if ch.STRUCTURE == true then
        if ch.ECONOMIC == true or ch.FACTORY == true
           or ch.MASSEXTRACTION == true or ch.ENERGYPRODUCTION == true
           or ch.MASSPRODUCTION == true
           or ch.MASSSTORAGE == true or ch.ENERGYSTORAGE == true then
            return 'ECON'
        end
        if ch.DEFENSE == true or ch.ARTILLERY == true or ch.SHIELD == true
           or ch.ANTIMISSILE == true or ch.NUKE == true then
            return 'DEF'
        end
        -- v90 (owner order 04.11 "почистить лабу"): support structures -
        -- engineering stations ("хайвы"), reclaim turrets, radar/sonar/
        -- omni, stealth fields, optics, walls - are neither ECON nor
        -- DEF and used to fall through to the LAND chip of the UNITS
        -- page ("здания сидят в разделе юнитов"). Own group now.
        return 'SUP'
    end
    if ch.LAND == true then return 'LAND' end
    if ch.AIR == true then return 'AIR' end
    if ch.NAVAL == true or ch.NAV == true then return 'NAVY' end
    return 'LAND'
end

-- RP price and time of a unit research.
function UnitRpOf(bp)
    local uc = CONFIG.Units
    local m = (bp.Economy.BuildCostMass or 100) * (uc.RpMult or 1)
              * (CONFIG.CostMult or 1)
    local rp = math.floor(m + 0.5)
    local vmin = uc.RpMin or 100
    if rp < vmin then rp = vmin end
    return rp, (uc.TimeFixed or 60)
end

-- Resource-mode price (mass, energy) and time of a unit research.
-- v27 currency split (owner order 2026-10-01): units cost ENERGY ONLY -
-- mass is 0, energy still derives from the unit mass (x Units.RpMult
-- x CostMult, floored at Units.RpMin, x Res.EnergyRatio).
function UnitResOf(bp)
    local uc = CONFIG.Units
    local m = (bp.Economy.BuildCostMass or 100) * (uc.RpMult or 1)
              * (CONFIG.CostMult or 1)
    m = math.floor(m + 0.5)
    local vmin = uc.RpMin or 100
    if m < vmin then m = vmin end
    return 0, m * (CONFIG.Res.EnergyRatio or 40), (uc.TimeFixed or 60)
end

-- Full list of mod units: every blueprint not present in vanillaids.lua
-- (i.e. everything mods brought in). Selection and sorting are identical
-- in sim and UI, so the lists never diverge.
-- Returns { id, tech, faction, domain }.
function CollectModUnits()
    local vanilla = import('/mods/tsk/data/vanillaids.lua').VANILLA_IDS
    local excluded = import('/mods/tsk/data/unitnames.lua').UNIT_EXCLUDE
    local list = {}
    local junkSeen = false
    for id, bp in __blueprints do
        local _id, _bp = id, bp
        -- __blueprints really contains junk with non-string keys (seen
        -- in the wild: table.concat over id lists crashed and killed the
        -- whole mod init). Report the type once and skip.
        if type(_id) ~= 'string' and not junkSeen then
            junkSeen = true
            pcall(function()
                LOG('Research Mode: non-string keys in __blueprints ('
                    .. tostring(type(_id)) .. '), skipping them')
            end)
        end
        -- UNIT_EXCLUDE keys are the runtime ids (lowercase, no "_unit"
        -- suffix); the lowercased retry below is insurance in case a
        -- blueprint ever registers with uppercase letters in its id.
        -- UNIT-ONLY filter: non-unit blueprints register in
        -- __blueprints too (projectiles under their full path) and
        -- some of them carry mass, which leaked missiles into the
        -- research table (owner report + game log 2026-09-25: 823
        -- entries with a clustermissile path among them). Real units
        -- always carry a tech/command category and never PROJECTILE.
        local isUnit = false
        local cats = _bp.Categories
        if type(_id) == 'string' and cats ~= nil
           and table.find(cats, 'PROJECTILE') == nil
           and (table.find(cats, 'TECH1') ~= nil
                or table.find(cats, 'TECH2') ~= nil
                or table.find(cats, 'TECH3') ~= nil
                or table.find(cats, 'EXPERIMENTAL') ~= nil
                or table.find(cats, 'COMMAND') ~= nil) then
            isUnit = true
        end
        -- v72 (owner order 23.10): sACUs are a VANILLA FAF class and
        -- never research material. FAF ships sACU PRESETS (the
        -- EnhancementPresets block + USEBUILDPRESETS in the sACU
        -- blueprint); the engine exposes every preset as its own unit,
        -- those ids postdate VANILLA_IDS and leaked into the research
        -- table. The whole class leaves it: gate products, buildable
        -- right away (the tier gate still holds them like every
        -- vanilla unit). SUBCOMMANDER catches every sACU form, mods
        -- included; USEBUILDPRESETS is insurance for preset
        -- pseudo-blueprints with a trimmed category list.
        if isUnit and cats ~= nil
           and (table.find(cats, 'SUBCOMMANDER') ~= nil
                or table.find(cats, 'USEBUILDPRESETS') ~= nil) then
            isUnit = false
        end
        -- 20.11 REVERT of v95 (owner order: mod units must not be buildable
        -- without research). The original 18.11 "миниэкспы невозможно
        -- построить" was NOT about the gate: 47 GW blueprints had no mesh
        -- at all (fixed in the GW mod itself). MINIEXP is back in the
        -- research table and locked like every other mod unit.
        -- v91 (owner order 14.11: "убери из исследований юниты, которые
        -- не производятся на заводах или инженерами (дроны, БМК,
        -- спутники)"): quantum-gate-built units are NOT factory/engineer
        -- production. The GW БМК (GAL0399 family), the EliteForces mkII
        -- and the satellites all spawn through a gate; their hooks add
        -- factory/engineer tags in-game (the raw blueprint carries only
        -- BUILTBYQUANTUMGATE - the boot log v91 DEBUG proved it), so a
        -- plain BUILTBY check cannot see them. The gate tag itself is
        -- the marker: gate-tagged units leave the research tree and stay
        -- unlocked.
        if isUnit and cats ~= nil
           and table.find(cats, 'BUILTBYQUANTUMGATE') ~= nil then
            isUnit = false
        end
        -- v42 (owner order 2026-10-02 evening): a researchable unit must
        -- be PRODUCIBLE - at least one BUILTBY* category (a factory,
        -- an engineer, the ACU, a quantum gate...). Units spawned by
        -- scripts and abilities (satellites, drones) carry none and are
        -- cut: nobody could ever build the researched blueprint.
        if isUnit and cats ~= nil then
            local hasBuilder = false
            for ci = 1, table.getn(cats) do
                -- v43 fix: 'BUILTBY' is 7 chars. The v42 code compared
                -- sub(cat, 1, 8) == 'BUILTBY' - that yields 'BUILTBYT'
                -- which never matches, the filter killed EVERY unit and
                -- the Units tab showed "0 of 0".
                -- v90 (owner order 04.11 "почистить лабу"): the tag must
                -- name a REAL builder - factory / engineer / ACU / gate /
                -- worker. Exotic tags (BUILTBYTIER3SPACEPORT) mean the
                -- thing is pumped out by a scripted parent (BrewLAN
                -- satellites) and is part of that unit, not research
                -- material - plain 'starts with BUILTBY' let them leak.
                -- v91 (owner order 14.11: "убери из исследований юниты,
                -- которые не производятся на заводах или инженерами
                -- (дроны, БМК, спутники)"): ONLY factory / engineer
                -- builds count now. Gate-built units (GW БМК GAL0399
                -- family, the EliteForces mkII), commander-built and
                -- worker-built units leave the tree and become unlocked.
                -- Upgrade chains (UpgradesFrom - the IME mex ladder,
                -- storages) stay researchable per the v67 decision.
                local cat = tostring(cats[ci])
                if string.sub(cat, 1, 7) == 'BUILTBY' then
                    if string.find(cat, 'FACTORY', 1, true) ~= nil
                       or string.find(cat, 'ENGINEER', 1, true) ~= nil then
                        hasBuilder = true
                        break
                    end
                end
            end
            -- v67 (bug report #26): upgrade-chain units carry no BUILTBY*
            -- category at all - they are produced through the upgrade
            -- button of their base structure (the pack's T2/T3 storages
            -- eu?b?st2/st3). A chain link counts as producible:
            -- General.UpgradesFrom is either a plain id string or a
            -- table of ids. Without this the storages were cut from the
            -- research table and came free with the tier instead of
            -- being researchable in the panel.
            if not hasBuilder and _bp.General ~= nil then
                local upg = _bp.General.UpgradesFrom
                if type(upg) == 'string' or type(upg) == 'table' then
                    hasBuilder = true
                end
            end
            if not hasBuilder then isUnit = false end
        end
        if isUnit and not vanilla[_id]
           and not (excluded[_id] or excluded[string.lower(_id)])
           and _bp ~= nil and type(_bp) == 'table'
           and _bp.Economy ~= nil and _bp.General ~= nil then
            local m = _bp.Economy.BuildCostMass
            if m ~= nil and m > 0 then
                -- v90 (owner order 04.11 "почистить лабу"): cross-faction
                -- units (buildable by several factions - the pack's
                -- reclaim turrets carry UEF+AEON+CYBRAN+SERAPHIM) showed
                -- under the one faction of their copied FactionName and
                -- were foreign/view-only for everyone else. 3+ faction
                -- categories => 'ALL': matches every faction chip and is
                -- never foreign.
                local fac = _bp.General.FactionName or 'Unknown'
                local ch = _bp.CategoriesHash
                if ch ~= nil and ch.UEF == true and ch.AEON == true
                   and ch.CYBRAN == true then
                    fac = 'ALL'
                end
                table.insert(list, {
                    id      = _id,
                    tech    = ModUnitTech(_bp),
                    faction = fac,
                    domain  = ModUnitDomain(_bp),
                    cat     = ModUnitCat(_bp),
                })
            end
        end
    end
    table.sort(list, function(a, b)
        if a.tech ~= b.tech then return a.tech < b.tech end
        return a.id < b.id
    end)
    -- v43: an empty result is always a filter regression, never a valid
    -- state (the build carries hundreds of mod units). Make it visible
    -- in the game log instead of a silent "0 of 0" tab.
    if table.getn(list) == 0 then
        LOG('Research Mode v43: WARNING - CollectModUnits returned 0 '
            .. 'units (filter regression?)')
    end
    return list
end

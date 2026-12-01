-- =====================================================================
-- Research Mode - buff engine, applies upgrades to units (sim), v7.
--
-- Everything that touches units lives here. control.lua keeps the
-- accumulated army percentages and calls into this file.
--
-- Every application is IDEMPOTENT and ABSOLUTE: the wanted value is
-- recomputed from a fixed base each time, so a repeated call does not
-- double the buff, and re-applying after ACU enhancements puts the
-- correct number back in place.
--
-- Patterns and safety rails are carried over from the proven engine of
-- Roguelike Mode (the health-while-building exploit, multiplier
-- composition with other mods, overcharge etc.).
--
-- FA Lua restrictions: no % operator, no #, no goto.
-- =====================================================================

-- Parsed categories. Filled in Init(): ParseEntityCategory needs the
-- blueprints already loaded.
local CAT = {}

-- Settings from data/researches.lua, filled in Init().
local C = nil

-- Cache of health buff names by multiplier permille.
local HP_BUFFS = {}

-- ---------------------------------------------------------------------
-- Init
-- ---------------------------------------------------------------------

function Init(config)
    C = config

    -- Category strings in the config contain subtraction and
    -- parentheses. The stock ParseEntityCategory cannot handle them
    -- (the FA sources say outright that it "does not handle all
    -- operators") and silently returns an EMPTY category. The right
    -- parser is ParseEntityCategoryProperly, sim-only.
    local Proper = nil
    pcall(function()
        Proper = import('/lua/sim/CategoryUtils.lua').ParseEntityCategoryProperly
    end)
    if Proper == nil then Proper = rawget(_G, 'ParseEntityCategoryProperly') end

    local summary = ''

    local function Parse(label, expr, fallback)
        local cat = nil
        if Proper ~= nil then
            pcall(function() cat = Proper(expr) end)
        end
        if cat == nil then
            LOG('Research Mode: failed to parse category "'
                .. tostring(expr) .. '" for ' .. label
                .. ', using the fallback')
            cat = fallback
        end
        if cat == nil then
            summary = summary .. ' ' .. label .. '=none'
            return nil
        end

        local n = 0
        pcall(function() n = table.getn(EntityCategoryGetUnitList(cat)) end)
        summary = summary .. ' ' .. label .. '=' .. tostring(n)
        return cat
    end

    CAT.ACU          = Parse('ACU',          C.Categories.ACU,          categories.COMMAND)
    CAT.BaseAll      = Parse('BaseAll',      C.Categories.BaseAll,      categories.STRUCTURE)
    CAT.BaseWeapons  = Parse('BaseWeapons',  C.Categories.BaseWeapons,
                             categories.STRUCTURE
                             * (categories.TECH1 + categories.TECH2 + categories.TECH3)
                             - categories.NUKE
                             - (categories.TECH3 * categories.ARTILLERY))
    CAT.NoRateOfFire = Parse('NoRateOfFire', C.Categories.NoRateOfFire, nil)
    CAT.Exclude      = Parse('Exclude',      C.Categories.Exclude,      nil)

    CAT.Air  = categories.AIR
    CAT.Navy = categories.NAVAL

    LOG('Research Mode: categories' .. summary)
end

-- ---------------------------------------------------------------------
-- Unit domain
-- ---------------------------------------------------------------------

-- Returns 'ACU', 'BASE', 'AIR', 'NAVY', 'LAND' or nil.
-- SACU deliberately lands in LAND: it is an ordinary build unit.
function DomainOf(unit)
    if unit == nil then return nil end
    if EntityCategoryContains(CAT.ACU, unit)     then return 'ACU'  end
    if EntityCategoryContains(CAT.BaseAll, unit) then return 'BASE' end
    if EntityCategoryContains(CAT.Air, unit)     then return 'AIR'  end
    if EntityCategoryContains(CAT.Navy, unit)    then return 'NAVY' end
    return 'LAND'
end

-- Percentage points -> multiplier.
local function Mult(pct)
    local m = 1 + (pct or 0) * 0.01
    if m < (C.MinMult or 0.25) then m = C.MinMult or 0.25 end
    return m
end

-- ---------------------------------------------------------------------
-- Health
-- ---------------------------------------------------------------------
-- Through the stock buff system with Stacks = 'REPLACE' and a shared
-- BuffType: a new multiplier replaces the previous one, the result is
-- recomputed from the blueprint every time. Veterancy health works the
-- same way, so the buffs compose instead of fighting each other.

local function HealthBuffName(mult)
    local permille = math.floor(mult * 1000 + 0.5)
    local name = HP_BUFFS[permille]
    if name ~= nil then return name end

    name = 'RSR_HP_' .. tostring(permille)
    if not Buffs[name] then
        BuffBlueprint {
            Name        = name,
            DisplayName = name,
            BuffType    = 'RSR_HEALTH',
            Stacks      = 'REPLACE',
            Duration    = -1,
            Affects     = {
                MaxHealth = { Add = 0, Mult = permille / 1000 },
            },
        }
    end
    HP_BUFFS[permille] = name
    return name
end

local function ApplyHealth(unit, mult)
    if mult == unit.RSR_HpApplied then return end
    -- An untouched unit is skipped only at a multiplier of exactly 1.
    if unit.RSR_HpApplied == nil and math.abs(mult - 1) < 0.0001 then return end
    local name = HealthBuffName(mult)
    pcall(function()
        import('/lua/sim/Buff.lua').ApplyBuff(unit, name)
    end)
    unit.RSR_HpApplied = mult
end

-- ---------------------------------------------------------------------
-- Purchased veterancy
-- ---------------------------------------------------------------------
-- REAL engine veteran levels, not a custom health buff (owner report
-- 2026-09-26: the old invisible RSR_VETERAN MaxHealth buff "applied to
-- nothing" - no stars, no engine bonuses, nothing the player could
-- verify). unit:AddVetLevel() is the exact combat-veterancy path: it
-- shows the stars, gives +10% health and the per-tech regen buff, and
-- with the Veterancy Unlimited mod keeps scaling past level 5 - which
-- is why the research defs are uncapped now. Applied as a DELTA:
-- existing units level up the moment the research finishes, newly
-- built units are born with the army's purchased levels.
--
-- Engine veterancy is irreversible: the buff RESET keeps completed
-- veterancy researches (control.lua guards them like tiers) and does
-- not refund them. Units without weapons have VetEnabled = false in
-- the engine and stay plain - same rule as combat veterancy.

local function ApplyPurchasedVet(unit, levels)
    local want = levels or 0
    if want < 0 then want = 0 end
    local have = unit.RSR_VetLv or 0
    if want == have then return end
    if want > have then
        for i = have + 1, want do
            pcall(function() unit:AddVetLevel() end)
        end
    end
    -- a drop can only come from a reset; the engine cannot take levels
    -- back, so just re-sync the marker (the reset keeps vet researches,
    -- this branch is defensive only)
    unit.RSR_VetLv = want
end

-- ---------------------------------------------------------------------
-- Regeneration (per-domain from troops Defense)
-- ---------------------------------------------------------------------
-- Through the buff system, not SetRegenRate: every commander
-- enhancement that grants regen works through buffs
-- (Affects.Regen = {Add = ...}), and the engine sums the blueprint
-- with ALL buffs. A direct write would erase the enhancement regen.
-- Pattern carried over from Roguelike Mode.
--
-- A percentage is expressed through Add: in the buff system Mult for
-- regen is a fraction OF MAXIMUM HEALTH and must be <= 1 - a different
-- quantity. The result is computed from the base (blueprint +
-- enhancements):
--     want = (base + flat) * (1 + pct/100);  Add = want - base
--
-- Since v7 the flat part comes from the DOMAIN block p.REGEN (troops
-- Defense research), so only land/air/naval units get it; buildings
-- and the commander get no flat part from us (purchased veterancy
-- brings its own regen through the engine vet path).

local function UnitBaseRegen(unit)
    local bpRegen = 0
    pcall(function() bpRegen = unit:GetBlueprint().Defense.RegenRate or 0 end)

    -- Regen from enhancements cannot be read live; derive it from the
    -- blueprint the same way commander scripts write it: take the
    -- maximum NewRegenRate among the installed enhancements.
    local enhAdd = 0
    local ubp = nil
    pcall(function() ubp = unit:GetBlueprint() end)
    if ubp ~= nil and ubp.Enhancements ~= nil then
        for name, e in ubp.Enhancements do
            local _name, _e = name, e
            if _e ~= nil and _e.NewRegenRate ~= nil then
                local has = false
                pcall(function() has = unit:HasEnhancement(_name) end)
                if has and _e.NewRegenRate > enhAdd then
                    enhAdd = _e.NewRegenRate
                end
            end
        end
    end
    return bpRegen + enhAdd
end

local function ApplyRegen(unit, flat, pct)
    if flat == nil then flat = 0 end
    if pct == nil then pct = 0 end

    local base = UnitBaseRegen(unit)
    local want = (base + flat) * (1 + pct * 0.01)
    local ourAdd = want - base

    -- A named blueprint per value: the engine reads the blueprint on
    -- every recompute, and a shared blueprint would change Add for
    -- every unit already carrying it. BPCeilings lifts the hard regen
    -- ceiling per tech level - otherwise the engine silently clamps
    -- large values.
    local key = math.floor(ourAdd * 100 + 0.5)
    local name = 'RSR_REGEN_' .. tostring(key)
    if not Buffs[name] then
        BuffBlueprint {
            Name = name, DisplayName = name,
            BuffType = 'RSR_REGEN', Stacks = 'REPLACE', Duration = -1,
            Affects = {
                Regen = {
                    Add  = ourAdd, Mult = 1,
                    BPCeilings = {
                        TECH1 = 99999, TECH2 = 99999, TECH3 = 99999,
                        EXPERIMENTAL = 99999, SUBCOMMANDER = 99999,
                    },
                },
            },
        }
    end

    -- REPLACE by the shared RSR_REGEN type: the new value supersedes
    -- the old one, repeated applications do not stack.
    if unit.RSR_RegenApplied ~= ourAdd then
        pcall(function()
            import('/lua/sim/Buff.lua').ApplyBuff(unit, name)
        end)
        unit.RSR_RegenApplied = ourAdd
    end
end

-- ---------------------------------------------------------------------
-- Speed
-- ---------------------------------------------------------------------
-- Goes through the intercepted setter in hook/lua/sim/Unit.lua, not
-- through a direct engine write: the speed multiplier slot is a single
-- one, and in the base game a dozen places write it (water slowdown, a
-- loaded transport, unit scripts like the Salem). A direct write means
-- "last writer wins". Here we only remember OUR multiplier and
-- re-assert the base; the hook multiplies them.

local function ApplySpeed(unit, mult)
    if mult == unit.RSR_SpdApplied then return end
    pcall(function()
        unit.RSR_SpeedBuff = mult
        unit:SetSpeedMult(unit.RSR_BaseSpeedMult or 1)
        unit:SetAccMult(mult)
        unit:SetTurnMult(mult)
    end)
    unit.RSR_SpdApplied = mult
end

-- ---------------------------------------------------------------------
-- Build power (BP)
-- ---------------------------------------------------------------------
-- Re-basing: when the live BP differs from what we recorded, somebody
-- else changed it (usually an engineering enhancement on the ACU), and
-- the new value becomes our base.

local function ApplyBuildRate(unit, mult)
    -- v87.10 (owner report: «БП 20 -> 50, в описании 60»): the old
    -- direct SetBuildRate fought the vanilla ACU engineering buff
    -- (which applies its own BuildRate Add) and clobbered it. The RM
    -- bonus is now a persistent Mult BUFF - the engine composes all
    -- BuildRate affects through BuffCalculate, enhancement included.
    local name = 'RSR_BPMULT_'
        .. tostring(math.floor((mult or 1) * 1000 + 0.5))
    if not Buffs[name] then
        BuffBlueprint {
            Name = name, DisplayName = name,
            BuffType = 'RSR_BPMULT', Stacks = 'ALWAYS', Duration = -1,
            Affects = { BuildRate = { Add = 0, Mult = mult or 1 } },
        }
    end
    local had = unit.RSR_BpBuffName
    if had ~= nil and had ~= name then
        pcall(function() Buff.RemoveBuff(unit, had, true) end)
    end
    unit.RSR_BpBuffName = name
    pcall(function()
        if not Buff.HasBuff(unit, name) then
            Buff.ApplyBuff(unit, name)
        end
    end)
end

-- ---------------------------------------------------------------------
-- Economy
-- ---------------------------------------------------------------------
-- Through a BuffBlueprint, not SetProductionPerSecondMass: the engine
-- re-applies buffs on every production recompute, so the value survives
-- adjacency events. A direct write is erased the moment a storage or a
-- fabricator is placed next door.

local function EconBuffName(massMult, energyMult)
    local a = math.floor(massMult * 1000 + 0.5)
    local b = math.floor(energyMult * 1000 + 0.5)
    local name = 'RSR_ECON_' .. tostring(a) .. '_' .. tostring(b)
    if not Buffs[name] then
        BuffBlueprint {
            Name = name, DisplayName = name,
            BuffType = 'RSR_ECON', Stacks = 'REPLACE', Duration = -1,
            Affects = {
                MassProduction   = { Add = 0, Mult = massMult },
                EnergyProduction = { Add = 0, Mult = energyMult },
            },
        }
    end
    return name
end

local function ApplyEcon(unit, massMult, energyMult)
    if unit.RSR_EconMass == massMult and unit.RSR_EconEnergy == energyMult then
        return
    end
    pcall(function()
        import('/lua/sim/Buff.lua').ApplyBuff(unit, EconBuffName(massMult, energyMult))
    end)
    unit.RSR_EconMass = massMult
    unit.RSR_EconEnergy = energyMult
end

-- FLAT mass rate (econ_massrate) - the v55 redesign.
--
-- The engine has NO flat production buff: a MassProduction buff value
-- is a multiplier on the blueprint figure (Buff.lua computes
-- (1 + Add) * Mult and stores it in MassProdAdjMod), so a flat +N
-- cannot be expressed through the buff system at all, and a direct
-- SetProductionPerSecondMass is clobbered by the next recalculation
-- (adjacency, the mex upgrade ticker, RAS installs).
--
-- Instead the extractor gets its OWN blueprint proxy - the same idiom
-- the weapons use for RackSalvoReloadTime since v42 (RSR_BpOwn): a
-- table whose __index falls through to the real blueprint, with
-- Economy.ProductionPerSecondMass patched to base + flat. Every
-- production recalc path reads self.Blueprint.Economy (UpdateProduction
-- Values, the mex WatchUpgradeConsumption ticker, OnStopBuild), so the
-- flat survives all of them, and the percentage 'econ_mass' buff keeps
-- multiplying on top through MassProdAdjMod:
--     final = (base + flat) * (1 + massProdPct)
-- The two researches COMPOSE instead of fighting. Owner order
-- 2026-10-07: extractors only - unlike the percentage buffs above,
-- which cover every producer (fabricators, RAS commanders, the pack's
-- mass generators).
local function ApplyMassFlat(unit, flat)
    if (flat or 0) == 0 and unit.RSR_BpMassOwn == nil then return end

    local orig = unit.RSR_BpMassOrig
    if orig == nil then
        orig = unit.Blueprint
        if orig == nil then return end
        unit.RSR_BpMassOrig = orig
    end

    local base = 0
    pcall(function()
        base = (orig.Economy and orig.Economy.ProductionPerSecondMass) or 0
    end)

    local want = base + (flat or 0)
    if want < 0 then want = 0 end
    if unit.RSR_MassFlatApplied == want then return end

    pcall(function()
        if (flat or 0) == 0 then
            -- reset: hand the pristine blueprint back
            unit.Blueprint = orig
            unit.RSR_BpMassOwn = nil
        else
            if unit.RSR_BpMassOwn == nil then
                unit.RSR_BpMassOwn = setmetatable(
                    { Economy = setmetatable({}, { __index = orig.Economy }) },
                    { __index = orig })
                unit.Blueprint = unit.RSR_BpMassOwn
            end
            -- a plain field write: every reader (including the upgrade
            -- ticker, which holds the proxy by reference) sees it on
            -- its very next read
            unit.RSR_BpMassOwn.Economy.ProductionPerSecondMass = want
        end
        -- one recalc so the change shows immediately; later recalcs
        -- multiply AdjMod with the patched value on their own
        unit:UpdateProductionValues()
    end)
    unit.RSR_MassFlatApplied = want
end

-- ---------------------------------------------------------------------
-- Shields (SPEC research)
-- ---------------------------------------------------------------------
-- Shields are the only stat outside the domains: they sit on 15
-- buildings, 7 land units, the Czar, the Continental, the Bulwark and
-- the commander shield, so every shield of the army gets the same
-- multiplier. Pattern carried over from Roguelike Mode.
--
-- Strength is baked at shield-object CREATION (Shield.__init hands the
-- spec to the engine), but SetMaxHealth works on a live object. The
-- object can be replaced under us (the commander puts a Heavy shield
-- over the plain one): then the live maximum stops matching what we
-- recorded - re-base from the actual value, like weapon range and BP.

local function ApplyShield(unit, strMult, regenMult, sizeMult)
    local sh = unit.MyShield
    if sh == nil then return end

    local live = nil
    pcall(function() live = sh:GetMaxHealth() end)
    if live == nil or live <= 0 then return end

    local applied = unit.RSR_ShieldApplied
    if applied == nil or math.abs(live - applied) > 0.5 then
        unit.RSR_ShieldBase = live
        unit.RSR_ShieldApplied = nil
        unit.RSR_ShieldRegenBase = nil
        unit.RSR_ShieldRegenApplied = nil
    end

    local baseMax = unit.RSR_ShieldBase
    if baseMax ~= nil and baseMax > 0 then
        local wantMax = math.floor(baseMax * strMult + 0.5)
        if wantMax ~= unit.RSR_ShieldApplied then
            pcall(function()
                local cur = sh:GetHealth()
                sh:SetMaxHealth(wantMax)
                -- SetMaxHealth only lifts the ceiling; add the
                -- difference, keeping the fill fraction across
                -- re-applications.
                local target = wantMax
                if cur ~= nil and unit.RSR_ShieldApplied ~= nil then
                    target = cur * (wantMax / unit.RSR_ShieldApplied)
                end
                sh:AdjustHealth(sh, target - (cur or 0))
            end)
            unit.RSR_ShieldApplied = wantMax
        end
    end

    -- Regen: the shield has a setter, and its recovery thread reads
    -- RegenRate every tick - a change applies immediately.
    local baseRegen = unit.RSR_ShieldRegenBase
    if baseRegen == nil then
        baseRegen = sh.RegenRate or 0
        unit.RSR_ShieldRegenBase = baseRegen
    end
    if baseRegen > 0 then
        local wantRegen = baseRegen * regenMult
        if wantRegen ~= unit.RSR_ShieldRegenApplied then
            pcall(function() sh:SetShieldRegenRate(wantRegen) end)
            unit.RSR_ShieldRegenApplied = wantRegen
        end
    end

    -- Radius (the Aegis class of Roguelike): SetSize is a real shield
    -- method, the base comes from the blueprint (shields granted by
    -- commander enhancements have no Defense.Shield section - no radius
    -- for them, same as Roguelike).
    local size = sizeMult
    if unit.RSR_ShieldSize ~= size then
        local bpSize = nil
        pcall(function()
            local dbp = unit:GetBlueprint().Defense.Shield
            if dbp ~= nil then bpSize = dbp.ShieldSize end
        end)
        if bpSize ~= nil and bpSize > 0 then
            pcall(function() sh:SetSize(bpSize * size) end)
            unit.RSR_ShieldSize = size
        end
    end
end

-- ---------------------------------------------------------------------
-- Intel (INTEL research, v27)
-- ---------------------------------------------------------------------
-- Army-wide sensor buffs through the direct engine intel API (verified
-- in the engine method dump): SetIntelRadius is an ABSOLUTE write of
-- the radius, InitIntel/EnableIntel bring a radar to life. Guards:
--   * vision only on units that have eyes at all
--     (blueprint Intel.VisionRadius > 0);
--   * radar only where the blueprint HAS a radar - the engine cannot
--     grant a sensor a unit never had;
--   * sonar, omni and water vision are NOT part of these researches.
-- Idempotent by multipliers-in-markers (like every other stat here);
-- after the reset a neutral (1.0) multiplier re-writes the base back.

local function ApplyIntel(unit, visM, radM)
    local ubp = nil
    pcall(function() ubp = unit:GetBlueprint() end)
    if ubp == nil or ubp.Intel == nil then return end

    local iv = ubp.Intel.VisionRadius or 0
    if iv > 0 and unit.RSR_VisionApplied ~= visM then
        pcall(function()
            unit:SetIntelRadius('Vision', math.floor(iv * visM + 0.5))
        end)
        unit.RSR_VisionApplied = visM
    end

    local ir = ubp.Intel.RadarRadius or 0
    if ir > 0 and unit.RSR_RadarApplied ~= radM then
        pcall(function()
            local val = math.floor(ir * radM + 0.5)
            if not unit:IsIntelEnabled('Radar') then
                -- a radar carrier built with the radar off: the sensor
                -- has to be initialized before its radius can be set
                unit:InitIntel(unit.Army, 'Radar', val)
            else
                unit:SetIntelRadius('Radar', val)
            end
            unit:EnableIntel('Radar')
        end)
        unit.RSR_RadarApplied = radM
    end
end

-- ---------------------------------------------------------------------
-- Weapons
-- ---------------------------------------------------------------------

-- The stat base that ACU enhancements overwrite with an absolute value
-- (the live value cannot be read). Taken from the enhancement
-- blueprint.
local function EnhancedBase(unit, field, fallback)
    local val = fallback
    local ubp = nil
    pcall(function() ubp = unit:GetBlueprint() end)
    if ubp == nil or ubp.Enhancements == nil then return val end
    for name, e in ubp.Enhancements do
        local _name, _e = name, e
        if _e ~= nil and _e[field] ~= nil then
            local has = false
            pcall(function() has = unit:HasEnhancement(_name) end)
            if has then val = _e[field] end
        end
    end
    return val
end

-- v42: spdM/lifeM - projectile speed (consumed by the weapon hook, high
-- arc only) and projectile lifetime multipliers of the PSPEED/PLIFE
-- stats (land and base Attack researches).
local function ApplyWeapons(unit, isCommander, dmgM, rngM, rofM, spdM, lifeM)
    local count = 0
    pcall(function() count = unit:GetWeaponCount() end)
    if count == nil or count < 1 then return end

    local skipAll = C.SkipWeapons or {}
    local skipDmg = C.SkipDamage or {}
    local skipRof = C.SkipRateOfFire or {}

    -- Anti-missiles and silos never get rate of fire.
    local noRof = false
    if CAT.NoRateOfFire ~= nil then
        pcall(function() noRof = EntityCategoryContains(CAT.NoRateOfFire, unit) end)
    end

    for i = 1, count do
        local wep = nil
        pcall(function() wep = unit:GetWeapon(i) end)
        if wep ~= nil then
            local wbp = nil
            pcall(function() wbp = wep:GetBlueprint() end)
            local label = wbp and (wbp.Label or '') or ''
            local isDeath = wbp and (wbp.WeaponCategory or '') == 'Death'

            if wbp ~= nil and not skipAll[label] and not isDeath then

                -- Damage. Our contribution is tracked separately so
                -- foreign writes into DamageMod (enhancement buffs) add
                -- up with ours instead of being overwritten.
                local bpDmg = wbp.Damage or 0
                if bpDmg > 0 and not skipDmg[label] then
                    if wbp.BeamCollisionDelay ~= nil then
                        -- Beam weapons multiply through DamageModifiers.
                        if wep.DamageModifiers == nil then wep.DamageModifiers = {} end
                        wep.DamageModifiers.RSR = dmgM
                    else
                        local mine    = wep.RSR_DmgMine or 0
                        local others  = (wep.DamageMod or 0) - mine
                        local newMine = math.floor((bpDmg + others) * (dmgM - 1))
                        if newMine ~= mine then
                            wep.DamageMod = others + newMine
                            wep.RSR_DmgMine = newMine
                            wep.damageTableCacheValid = false
                        end
                    end
                end

                -- Range. No absolute write: our multiplier is picked up
                -- by the hook in hook/lua/sim/weapon.lua and layered on
                -- top of whatever anyone else requested. The buff thus
                -- survives in any ordering with other mods and with ACU
                -- enhancements.
                local bpRad = wbp.MaxRadius or 0

                -- A weapon that exists only with an enhancement is not
                -- stretched before the enhancement is installed:
                -- otherwise a range ring is drawn and the unit chases
                -- targets it cannot shoot at.
                local enh = wbp.EnabledByEnhancement
                if enh ~= nil then
                    local has = false
                    pcall(function()
                        has = unit:HasEnhancement(enh) and true or false
                    end)
                    if not has then bpRad = 0 end
                end
                if bpRad > 0 and rngM ~= wep.RSR_RangeMult then
                    wep.RSR_RangeMult = rngM
                    pcall(function()
                        wep:ChangeMaxRadius(wep.RSR_ExtRadius or bpRad)
                    end)
                end

                -- Rate of fire. Same principle: the multiplier goes
                -- through the hook. AdjRoFMod is set by the hook from
                -- the COMBINED value so the reload bar and the energy
                -- drain match reality.
                local bpRof = wbp.RateOfFire or 0
                if bpRof > 0 and not skipRof[label] and not noRof then
                    -- Re-assert both when our multiplier changed and
                    -- when somebody wrote AdjRoFMod directly, past the
                    -- hook: that field divides the energy drain, and a
                    -- stale value silently distorts the feeding of
                    -- energy weapons.
                    local stale = wep.RSR_AdjSet ~= nil
                                  and wep.AdjRoFMod ~= wep.RSR_AdjSet
                    if rofM ~= wep.RSR_RoFMult or stale then
                        local base = bpRof
                        if isCommander then
                            base = EnhancedBase(unit, 'NewRateOfFire', bpRof)
                        end
                        wep.RSR_RoFMult = rofM
                        pcall(function()
                            wep:ChangeRateOfFire(wep.RSR_ExtRoF or base)
                        end)
                    end
                end

                -- Projectile speed and lifetime (v42). Pure markers: the
                -- weapon hook reads them on every shot. Speed only ever
                -- fires for high-arc ballistic weapons; lifetime applies
                -- to every projectile of the weapon.
                if spdM ~= wep.RSR_SpeedMult then
                    wep.RSR_SpeedMult = spdM
                end
                if lifeM ~= wep.RSR_LifeMult then
                    wep.RSR_LifeMult = lifeM
                end

                -- Fixed rack reload (RackSalvoReloadTime) that
                -- ChangeRateOfFire cannot reach.
                -- DefaultProjectileWeapon waits for it straight from
                -- the blueprint: WaitSeconds(bp.RackSalvoReloadTime).
                -- For tactical missiles that is nearly the whole firing
                -- cycle. There is no engine setter, so the weapon gets
                -- its OWN blueprint: a small table with __index on the
                -- real one, overriding a single field.
                -- Writing into the shared blueprint is forbidden - that
                -- is a global bug.
                local bpRack = wbp.RackSalvoReloadTime or 0
                if bpRack > 0 and not skipRof[label] and not noRof then
                    if rofM ~= wep.RSR_RackMult then
                        wep.RSR_RackMult = rofM
                        pcall(function()
                            if wep.RSR_BpOwn == nil then
                                local base = wep.Blueprint
                                if base ~= nil then
                                    wep.RSR_BpOwn = setmetatable({}, { __index = base })
                                    wep.Blueprint = wep.RSR_BpOwn
                                end
                            end
                            if wep.RSR_BpOwn ~= nil then
                                local m = rofM
                                if m < 0.05 then m = 0.05 end
                                wep.RSR_BpOwn.RackSalvoReloadTime = bpRack / m
                            end
                        end)
                    end
                end

            end
        end
    end
end

-- ---------------------------------------------------------------------
-- Main entry point
-- ---------------------------------------------------------------------

-- st - army state from control.lua:
--   st.pct[DOMAIN][STAT]   accumulated percentage points
--   st.pct.ECON.MASSPROD / ENERGYPROD / BUILDPOWER - economy
function ApplyUnit(unit, st)
    if unit == nil or st == nil then return end
    if unit.Dead then return end

    -- NEVER touch a unit that is being built.
    --
    -- The stock MaxHealth buff lifts the ceiling and pulls the current
    -- health up, preserving absolute damage. While the unit builds,
    -- the engine treats health as construction progress. An armor buff
    -- on a half-built experimental pushed the health up, the engine
    -- read it as progress, and the unit jumped to completion for free.
    -- That is an exploit.
    local building = false
    pcall(function()
        building = unit:IsBeingBuilt() and not unit.isFinishedUnit
    end)
    if building then return end

    -- Units that are never buffed at all (Novax, Scathis).
    if CAT.Exclude ~= nil and EntityCategoryContains(CAT.Exclude, unit) then return end

    -- Economy: only on actual producers.
    -- "Produces" includes production from ENHANCEMENTS (the RAS
    -- commander). The third condition is the reset: units already
    -- carrying the buff need a neutral (Mult = 1) re-application, or
    -- it stays on the unit forever.
    local econ = st.pct.ECON
    if econ ~= nil
       and ((econ.MASSPROD or 0) ~= 0 or (econ.ENERGYPROD or 0) ~= 0
            or unit.RSR_EconMass ~= nil) then
        local produces = false
        pcall(function()
            local ubp = unit:GetBlueprint()
            local ec = ubp and ubp.Economy
            if ec ~= nil and ((ec.ProductionPerSecondMass or 0) > 0
                              or (ec.ProductionPerSecondEnergy or 0) > 0) then
                produces = true
            end
            if not produces and ubp ~= nil and ubp.Enhancements ~= nil then
                for name, e in ubp.Enhancements do
                    local _name, _e = name, e
                    if (_e.ProductionPerSecondMass or 0) > 0
                       or (_e.ProductionPerSecondEnergy or 0) > 0 then
                        local has = false
                        pcall(function() has = unit:HasEnhancement(_name) end)
                        if has then produces = true end
                    end
                end
            end
        end)
        if produces then
            ApplyEcon(unit, Mult(econ.MASSPROD), Mult(econ.ENERGYPROD))
        end
    end

    -- v55: flat mass rate (econ_massrate) - the player's own
    -- extractors ONLY, unlike the percentage block above which covers
    -- every producer. The "or already carries" condition is the reset:
    -- a drained level must put the pristine blueprint back.
    local mflat = econ.MASSRATE or 0
    if (mflat ~= 0 or unit.RSR_BpMassOwn ~= nil)
       and EntityCategoryContains(categories.MASSEXTRACTION, unit) then
        ApplyMassFlat(unit, mflat)
    end

    -- Shields (SPEC): on EVERY shield of the army, regardless of the
    -- unit domain. The "or already carries" condition is the reset:
    -- shields need the neutral one re-applied.
    local ssp = st.pct.SPEC
    if ssp ~= nil then
        local sStr  = ssp.SHIELD or 0
        local sReg  = (ssp.SHIELD or 0) + (ssp.SHIELDREGEN or 0)
        local sSize = ssp.SHIELDSIZE or 0
        if sStr > 0 or sReg > 0 or sSize > 0
           or unit.RSR_ShieldApplied ~= nil or unit.RSR_ShieldSize ~= nil then
            ApplyShield(unit, Mult(sStr), Mult(sReg), Mult(sSize))
        end
    end

    -- Intel (INTEL): army-wide, regardless of the unit domain - vision
    -- on every unit with eyes, radar only where the blueprint has one.
    -- The "or already applied" condition is the reset: a neutral (1.0)
    -- multiplier must re-write the base radii back.
    local itl = st.pct.INTEL
    if itl ~= nil
       and ((itl.VISION or 0) ~= 0 or (itl.RADAR or 0) ~= 0
            or unit.RSR_VisionApplied ~= nil or unit.RSR_RadarApplied ~= nil) then
        ApplyIntel(unit, Mult(itl.VISION), Mult(itl.RADAR))
    end

    local dom = DomainOf(unit)
    if dom == nil then return end

    local p = st.pct[dom]
    if p == nil then return end

    local isCommander = (dom == 'ACU') or EntityCategoryContains(categories.SUBCOMMANDER, unit)

    -- Health - every domain, including all buildings.
    ApplyHealth(unit, Mult(p.HEALTH))

    -- Purchased veterancy: REAL engine levels (stars, +health and
    -- per-tech regen from the engine / Veterancy Unlimited).
    ApplyPurchasedVet(unit, p.VETERAN or 0)

    -- Regeneration: v67 (owner order 17.10, #balance report): the
    -- research regen is FIXED PER TECH TIER, not a percentage of the
    -- maximum health any more. The percentage scaled absurdly for big
    -- units (an experimental recovered 150-300 HP/s per level while a
    -- T1 squad got 1-2). Now every completed level grants a flat
    -- HP/s amount that depends only on the unit's tech tier:
    --     T1 = 2, T2 = 5, T3 = 12, EXPERIMENTAL = 30, sACU/ACU = 8
    -- p.REGEN keeps the v53 storage semantics (0.5 per completed level,
    -- lobby BuffPower included), so levels = p.REGEN * 2 and
    --     flatReg = tierBase * levels
    -- The 10-second ReassertArmy pass heals any drift if a buff falls
    -- off between applications.
    local regPct = (p.REGEN or 0)
    if regPct > 0 or unit.RSR_RegenApplied ~= nil then
        local tierBase = 2
        if dom == 'ACU' then
            tierBase = 8
        elseif EntityCategoryContains(categories.SUBCOMMANDER, unit) then
            tierBase = 8
        elseif EntityCategoryContains(categories.EXPERIMENTAL, unit) then
            tierBase = 30
        elseif EntityCategoryContains(categories.TECH3, unit) then
            tierBase = 12
        elseif EntityCategoryContains(categories.TECH2, unit) then
            tierBase = 5
        end
        local levels = regPct * 2
        ApplyRegen(unit, math.floor(tierBase * levels + 0.5), 0)
    end

    -- Speed - land, navy, air and the commander. Pointless for
    -- buildings. Air gets speed together with acceleration and turn
    -- rate so the planes keep their combat circles.
    if dom == 'LAND' or dom == 'NAVY' or dom == 'ACU' or dom == 'AIR' then
        ApplySpeed(unit, Mult(p.SPEED))
    end

    -- Weapon stats. Buildings pass only through the BaseWeapons
    -- category (everything except T3 artillery and missile silos).
    local weaponsOk = true
    if dom == 'BASE' then
        weaponsOk = EntityCategoryContains(CAT.BaseWeapons, unit)
    end
    if weaponsOk then
        ApplyWeapons(unit, isCommander, Mult(p.DAMAGE), Mult(p.RANGE), Mult(p.ROF),
                     Mult(p.PSPEED or 0), Mult(p.PLIFE or 0))
    end

    -- Build power. The commander has his own research line, everything
    -- else (factories, engineers, extractors, radars) shares the common
    -- ECON.BUILDPOWER pool. ApplyBuildRate exits instantly on units
    -- without BP, so running it over everybody is cheap.
    if dom == 'ACU' then
        ApplyBuildRate(unit, Mult(p.BUILDPOWER))
    else
        ApplyBuildRate(unit, Mult(st.pct.ECON.BUILDPOWER or 0))
    end
end

-- Re-apply to every unit of the army. Called on research completion.
function ApplyArmy(army, st)
    local brain = ArmyBrains[army]
    if brain == nil or st == nil then return end

    local units = nil
    -- The third argument is requireBuilt: unfinished units stay out.
    pcall(function() units = brain:GetListOfUnits(categories.ALLUNITS, false, true) end)
    if units == nil then return end

    for i = 1, table.getn(units) do
        local u = units[i]
        if u ~= nil and not u.Dead then
            ApplyUnit(u, st)
        end
    end
end

-- Cheap re-assert for the units whose stats get overwritten by other
-- systems: commanders (enhancements), defense buildings (adjacency),
-- shields (the shield object can be re-created; the SHIELD category is
-- every carrier) and, since v55, mass extractors (the flat mass-rate
-- blueprint patch - self-sufficient against engine recalcs, the sweep
-- only guards against a foreign mod writing production directly).
function ReassertArmy(army, st)
    local brain = ArmyBrains[army]
    if brain == nil or st == nil then return end

    local cats = categories.COMMAND + categories.SUBCOMMANDER
        + categories.SHIELD + categories.MASSEXTRACTION
    if CAT.BaseWeapons ~= nil then cats = cats + CAT.BaseWeapons end

    local units = nil
    pcall(function() units = brain:GetListOfUnits(cats, false, true) end)
    if units == nil then return end

    for i = 1, table.getn(units) do
        local u = units[i]
        if u ~= nil and not u.Dead then
            ApplyUnit(u, st)
        end
    end
end

-- ---------------------------------------------------------------------
-- Build discounts (SPEC research)
-- ---------------------------------------------------------------------
-- Build price multiplier for one target unit. Published on the REAL
-- global table: import() gives the module its own environment, and the
-- Unit.lua hook reads the function via rawget(_G, ...) - it cannot
-- afford an import on a hot path.
--
-- Discount levels are published by control.lua as _G.RSR_CostMods:
--     RSR_CostMods[army] = { UNIT = pct, BUILDING = pct }
-- The Unit.lua hook mixes the multiplier into
-- MassBuildAdjMod/EnergyBuildAdjMod only for the duration of the base
-- UpdateConsumptionValues, so adjacency keeps working. The Roguelike
-- Mode pattern.
function RSR_CostMultFor(mods, target)
    if mods == nil or target == nil then return nil end
    local isBuilding = false
    pcall(function()
        isBuilding = EntityCategoryContains(categories.STRUCTURE, target)
    end)
    local discount = 0
    if isBuilding then
        discount = mods.BUILDING or 0
    else
        discount = mods.UNIT or 0
    end
    if discount <= 0 then return nil end

    local mult = 1 - discount * 0.01
    local floor = C.MinMult or 0.25
    if mult < floor then mult = floor end
    return mult
end

rawset(_G, 'RSR_CostMultFor', RSR_CostMultFor)

-- import() returns the file environment, not the return value, so an
-- explicit table is published for control.lua.
rawset(_G, 'RSR_Apply', {
    Init         = Init,
    DomainOf     = DomainOf,
    ApplyUnit    = ApplyUnit,
    ApplyArmy    = ApplyArmy,
    ReassertArmy = ReassertArmy,
})

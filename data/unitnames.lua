-- =====================================================================
-- Research Mode: hand-written unit display names and exclusions.
-- Agreed with the mod owner 2026-09-25.
--
-- KEY FORMAT: the runtime blueprint id exactly as it sits in
-- __blueprints - LOWERCASE, no "_unit" suffix (the engine derives unit
-- ids from the file name "xxx_unit.bp" and lowercases them; the same
-- convention as vanillaids.lua and the *_icon.dds files). Writing
-- "EAL0001_unit" here matches nothing - that bug kept the unit counter
-- at 822 in the 2026-09-25 tests.
--
-- UNIT_NAMES: full display name override, used verbatim. The auto
-- template is "Name - T<tech> Class" built from the blueprint
-- (General.UnitName / Description / Interface.HelpText), so overrides
-- are only needed where the blueprint carries nothing usable.
--
-- UNIT_EXCLUDE: companion and filler entities that must NOT appear in
-- the research table at all: walls, experimental eggs, BlackOps
-- mass<10 leftovers, spawned drones and Lambda emitters.
-- =====================================================================

UNIT_NAMES = {
    -- Empty for now: every unit resolves from its blueprint. Add
    -- ['<blueprint_id>'] = 'Name - T<tech> Class' entries here when a
    -- mod ships a unit with unusable name fields.
}

UNIT_EXCLUDE = {
    -- v95 (owner order 18.11, #10 "что делает БМК в исследованиях
    -- юнитов?"): the LA commander families are gate/upgrade products and
    -- never research material - belt and suspenders over the category
    -- exclusions (BQG/SUBCOMMANDER/USEBUILDPRESETS already cut them, the
    -- explicit list guarantees it if a hook ever retags them).
    ['gal0399'] = true, ['gel0399'] = true, ['grl0399'] = true, ['gsl0399'] = true,
    ['gal0399_fullupgrades'] = true, ['gel0399_fullupgrades'] = true,
    ['grl0399_fullupgrades'] = true, ['gsl0399_fullupgrades'] = true,
    ['gaa0001'] = true, ['gel0001'] = true, ['gql0001'] = true,
    ['gaa1000'] = true, ['gea1000'] = true, ['gqa1000'] = true,
    ['gra1000'] = true, ['gsa1000'] = true,
    ['gea0002'] = true, ['gea0003'] = true, ['gea0004'] = true,
    ['gaa0002'] = true, ['gaa0003'] = true, ['gsa0002'] = true,

    -- BlackOps FAF: ACUs Enhanced - nothing from this mod belongs in the
    -- table: the ACUs spawn at match start, Lambda emitters and the
    -- Hawkeye spy satellite are their companions (owner decision
    -- 2026-09-25)
    ['eal0001'] = true,
    ['eel0001'] = true,
    ['erl0001'] = true,
    ['esl0001'] = true,
    ['eea0002'] = true,  -- Hawkeye spy satellite

    -- Walls (built by engineers, not research)
    ['sab5210'] = true,
    ['seb5210'] = true,
    ['srb5210'] = true,
    ['ssb5210'] = true,
    ['uab5101b'] = true,
    ['ueb5101b'] = true,
    ['urb5101b'] = true,

    -- Eggs spawned by experimentals (not separately researched)
    ['brl0006'] = true,
    ['brl0007'] = true,
    ['brl0008'] = true,
    ['brl0009'] = true,
    ['brl0010'] = true,
    ['brl0011'] = true,
    ['srl0000'] = true,
    ['brlk005'] = true,

    -- BlackOps leftovers with mass < 10 (ability entities, not units)
    ['bel9010'] = true,  -- Jammer Crystal
    ['beb0001'] = true,  -- deployable staging platform, 1 mass
    ['bsb0002'] = true,  -- "Factory", 1 mass
    ['bsl0403'] = true,  -- residual energy signature
    ['bsl0404'] = true,  -- residual energy signature

    -- Spawned companion drones (not separately researched)
    ['baa0001'] = true,  -- Defense Drone
    ['bea0006'] = true,  -- Heavy Defense Drone
    ['bsa0001'] = true,  -- Atha Ia Thu, ground attack drone
    ['bsa0002'] = true,  -- Winker, repair drone
    ['bsa0004'] = true,  -- Heavy Defense Drone

    -- Lambda emitters (spawned entities, ACU companions)
    ['esb0001'] = true,
    ['esb0002'] = true,
    ['esb0003'] = true,
    ['esb0004'] = true,
    ['eeb0001'] = true,
    ['bsb0001'] = true,
    ['bsb0005'] = true,

    -- v61 (owner order 2026-10-09, poll vote "exclude"): the Nomads
    -- "Sarge" station of Quantum Resource Generator (inb1404) leaves
    -- the research table - the owner does not want it researchable
    ['inb1404'] = true,

    -- v69 (owner order 22.10, queue task): FIELD ENGINEERS (sappers)
    -- leave the research table - the owner rule: "a sapper is just a
    -- combat version of the engineer, it must not be researched". They
    -- stay buildable by the land factories of their tier right away.
    -- 18 units of FAF_Allstar (the whole *L*R/E*S 119/209/219/319
    -- field engineer lines + the Seraphim T4 ssl0403).
    ['sal0119'] = true,
    ['sal0209'] = true,
    ['sal0319'] = true,
    ['sel0119'] = true,
    ['sel0319'] = true,
    ['ses0119'] = true,
    ['ses0219'] = true,
    ['ses0319'] = true,
    ['srl0119'] = true,
    ['srl0209'] = true,
    ['srl0319'] = true,
    ['srs0119'] = true,
    ['srs0219'] = true,
    ['srs0319'] = true,
    ['ssl0119'] = true,
    ['ssl0219'] = true,
    ['ssl0319'] = true,
    ['ssl0403'] = true,

    -- v90 (owner order 04.11 "почистить лабу"): BrewLAN satellites are
    -- produced by the T3 spaceport (a scripted parent), they are part
    -- of that unit, not separate research material. The v90 builder-tag
    -- whitelist cuts them at the gate; listed here as belt-and-braces.
    ['sea3301'] = true,  -- BrewLAN T3A012 Observation Satellite
    ['sea4301'] = true,  -- BrewLAN Counterintelligence Satellite

    ['baa0401'] = true,  -- Artemis спутник
    ['gea0004'] = true,  -- Артиллерийский спутник ОФЗ
    ['ura0305d'] = true,  -- Дроны Retribution

    -- 20.11 (приказ: спутники/дроны/носители - вне лаборатории, доступ
    -- как в ваниле на своих тирах): RM-кастеры способностей + GW-группа
    ['xea0001'] = true,  -- Defense Satellite (RM caster)
    ['xea0004'] = true,  -- Defense Satellite (RM caster)
    ['ura0009'] = true,  -- Field Radar Drone (RM caster)
    ['geb3301'] = true,  -- Gaze Spy Satellite System (GW)
    ['gab2307'] = true,  -- ASML Antisatellite Launcher (GW)
    ['geb2309'] = true,  -- Destroyer Antisatellite Launcher (GW)
    ['gqb2303'] = true,  -- Inspector Antisatellite Launcher (GW)
    ['grb2301'] = true,  -- Watcher Antisatellite Launcher (GW)
    ['gsb2308'] = true,  -- Iathu-ythis Antisatellite Launcher (GW)
    ['gra0001'] = true,  -- BUG
}

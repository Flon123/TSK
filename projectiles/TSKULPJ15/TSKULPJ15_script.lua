-----------------------------------------------------------------------------------
-- File     :  /data/projectiles/TSKULPJ15/TSKULPJ15_script.lua
-- Author(s):  Matt Vainio
-- Summary  :  Seraphim experimental nuke effect script, non-damaging
-- Copyright © 2007 Gas Powered Games, Inc.  All rights reserved.
-----------------------------------------------------------------------------------

local EffectTemplate = import('/lua/EffectTemplates.lua')
local BlackOpsEffectTemplate = import('/mods/TSK/_assets/BrewLAN/lua/BlackOpsEffectTemplates.lua')

TSKULPJ15 = Class(import('/lua/sim/defaultprojectiles.lua').EmitterProjectile) {
    FxTrails = BlackOpsEffectTemplate.ArtemisBombPlumeFxTrails05,
    FxTrailScale = 0.5,
}

TypeClass = TSKULPJ15

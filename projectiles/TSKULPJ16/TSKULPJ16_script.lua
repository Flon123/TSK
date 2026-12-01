-----------------------------------------------------------------------------------
-- File     :  /data/projectiles/TSKULPJ16/TSKULPJ16_script.lua
-- Author(s):  Matt Vainio
-- Summary  :  Seraphim experimental nuke effect script, non-damaging
-- Copyright © 2007 Gas Powered Games, Inc.  All rights reserved.
-----------------------------------------------------------------------------------

local EffectTemplate = import('/lua/EffectTemplates.lua')
local BlackOpsEffectTemplate = import('/mods/TSK/_assets/BrewLAN/lua/BlackOpsEffectTemplates.lua')

TSKULPJ16 = Class(import('/lua/sim/defaultprojectiles.lua').EmitterProjectile) {
    FxTrails = BlackOpsEffectTemplate.ArtemisBombPlumeFxTrails06,
    FxTrailScale = 0.7,
}

TypeClass = TSKULPJ16

-----------------------------------------------------------------------------------
-- File     :  /data/projectiles/TSKULPJ14/TSKULPJ14_script.lua
-- Author(s):  Greg Kohne, Gordon Duclos
-- Summary  :  Seraphim Experimental Nuke effect script, non-damaging
-- Copyright © 2007 Gas Powered Games, Inc.  All rights reserved.
-----------------------------------------------------------------------------------

local EffectTemplate = import('/lua/EffectTemplates.lua')
local BlackOpsEffectTemplate = import('/mods/TSK/_assets/BrewLAN/lua/BlackOpsEffectTemplates.lua')

TSKULPJ14 = Class(import('/lua/sim/defaultprojectiles.lua').EmitterProjectile) {
    FxTrails = BlackOpsEffectTemplate.ArtemisBombPlumeFxTrails03,
    FxTrailScale = 0.5,
}
TypeClass = TSKULPJ14

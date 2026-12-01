-----------------------------------------------------------------------------------
-- File     :  /data/projectiles/TSKULPJ21/CybranNukeEffect05_script.lua
-- Author(s):  Matt Vainio
-- Summary  :  Seraphim experimental nuke effect script, non-damaging
-- Copyright © 2007 Gas Powered Games, Inc.  All rights reserved.
-----------------------------------------------------------------------------------

local EffectTemplate = import('/lua/EffectTemplates.lua')
local BlackOpsUnleashedEffectTemplate = import('/mods/TSK/_assets/BrewLAN/lua/BlackOpsEffectTemplates.lua')

TSKULPJ23 = Class(import('/lua/sim/defaultprojectiles.lua').EmitterProjectile) {
    FxTrails = BlackOpsUnleashedEffectTemplate.BasiliskNukePlumeFxTrails01,
    FxTrailScale = 0.5,
}

TypeClass = TSKULPJ23

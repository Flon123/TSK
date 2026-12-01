--
-- script for projectile BoneAttached
--
local EmitterProjectile = import('/lua/sim/defaultprojectiles.lua').EmitterProjectile

TSKULPJ32 = Class(EmitterProjectile) {
    FxTrails = {'/mods/TSK/_assets/BrewLAN/effects/emitters/exconcussiontorp_shockwave_03_emit.bp',},
    FxTrailScale = 0.1,-- Exavier Modified Scale
    FxTrailOffset = 0,
}

TypeClass = TSKULPJ32
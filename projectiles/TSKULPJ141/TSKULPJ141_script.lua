#
# script for projectile BoneAttached
#
local EmitterProjectile = import('/lua/sim/defaultprojectiles.lua').EmitterProjectile

TSKULPJ73 = Class(EmitterProjectile) {
    FxTrails = {'/mods/TSK/_assets/CSK/effects/emitters/tenium_blanket_smoke_03_emit.bp',},
    FxTrailScale = 2,
    FxTrailOffset = 0,
}

TypeClass = TSKULPJ73
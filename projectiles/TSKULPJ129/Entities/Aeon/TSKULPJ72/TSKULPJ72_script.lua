#
# script for projectile BoneAttached
#
local EmitterProjectile = import('/lua/sim/defaultprojectiles.lua').EmitterProjectile

TSKULPJ72 = Class(EmitterProjectile) {
    FxTrails = {'/mods/TSK/_assets/CSK/effects/emitters/aeon_blanket_smoke_01_emit.bp',},
    FxTrailScale = 0.25,
    FxTrailOffset = 0,
}

TypeClass = TSKULPJ72
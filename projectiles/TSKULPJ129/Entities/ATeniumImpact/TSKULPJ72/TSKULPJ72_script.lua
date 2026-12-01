#
# script for projectile BoneAttached
#
local EmitterProjectile = import('/lua/sim/defaultprojectiles.lua').EmitterProjectile

TSKULPJ72 = Class(EmitterProjectile) {
    FxTrails = {'/mods/TSK/_assets/CSK/effects/emitters/tenium_blanket_smoke_02_emit.bp',},
    FxTrailScale = 1,
    FxTrailOffset = 0,
}

TypeClass = TSKULPJ72
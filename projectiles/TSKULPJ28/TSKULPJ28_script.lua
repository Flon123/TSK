local EmitterProjectile = import('/lua/sim/defaultprojectiles.lua').EmitterProjectile

TSKULPJ28 = Class(EmitterProjectile) {
    FxTrails = {'/mods/TSK/_assets/BrewLAN/effects/emitters/emp_bomb_hit_03_emit.bp',},
    FxTrailScale = 2,
}

TypeClass = TSKULPJ28

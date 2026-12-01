local TDFGaussCannonProjectile = import('/lua/sim/defaultprojectiles.lua').SinglePolyTrailProjectile
TDFGauss03 = Class(TDFGaussCannonProjectile) {
    FxTrails = {'/effects/emitters/gauss_cannon_munition_trail_03_emit.bp',},
    FxLandHitScale = 7.5,
}
TypeClass = TDFGauss03


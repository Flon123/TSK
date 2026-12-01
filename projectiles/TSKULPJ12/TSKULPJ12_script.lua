local TIFSmallYieldNuclearBombProjectile = import("/lua/terranprojectiles.lua").TIFSmallYieldNuclearBombProjectile

--- UEF Small Yield Nuclear Bomb UEA0304 : uef strategic bomber
---@class tskulpj12 : TIFSmallYieldNuclearBombProjectile
tskulpj12 = ClassProjectile(TIFSmallYieldNuclearBombProjectile) {
	PolyTrail = '/effects/emitters/default_polytrail_04_emit.bp',
	FxLandHitScale = 0.5,
    FxUnitHitScale = 0.5,
}
TypeClass = tskulpj12
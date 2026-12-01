local DefaultProjectileFile = import("/lua/sim/defaultprojectiles.lua")
local SinglePolyTrailProjectile = DefaultProjectileFile.SinglePolyTrailProjectile
local ModEffectTemplate = import('/mods/TSK/_assets/CSK/lua/FireSupportEffects.lua')

TSKKLPJ22 = Class(SinglePolyTrailProjectile) {

    FxTrails = {'/effects/emitters/mortar_munition_03_emit.bp',},

    # Hit Effects
    FxImpactUnit = ModEffectTemplate.CNanites01,
    FxImpactProp = ModEffectTemplate.CNanites01,
    FxImpactLand = ModEffectTemplate.CNanites01,
    FxImpactUnderWater = {},
	FxImpactWater = ModEffectTemplate.CNanites01,
	
	FxLandHitScale = 1.3,
	FxUnitScale = 1.3,
	FxPropHitScale = 1.3,
	FxWaterHitScale = 1.3,


	OnImpact = function(self, TargetType, targetEntity)

		SinglePolyTrailProjectile.OnImpact( self, TargetType, targetEntity )
		local location = self:GetPosition()
		local SurfaceHeight = GetSurfaceHeight(location[1], location[3]) -- Get Water layer
		local TerrainHeight = GetTerrainHeight(location[1], location[3]) -- Get Land Layer
		LOG("Water: ", SurfaceHeight)
		LOG("Land: ", TerrainHeight)
		SetIgnoreArmyUnitCap(self:GetArmy(), true)
		-- Check for preventing Land Reinforcements to be spawned in the Water.
		if SurfaceHeight == TerrainHeight then 
		local ShieldUnit =CreateUnitHPR('TSKKLT364', self:GetArmy(), location[1], location[2], location[3], 0, 0, 0)
		else
		local ShieldUnit =CreateUnitHPR('TSKKLT364', self:GetArmy(), location[1], location[2], location[3], 0, 0, 0)
		end
		SetIgnoreArmyUnitCap(self:GetArmy(), false)
	end,

}

TypeClass = TSKKLPJ22
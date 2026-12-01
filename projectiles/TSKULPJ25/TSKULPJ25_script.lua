-- Flamethrower Projectile

local CNaniteCloud02 = import('/mods/TSK/_assets/BrewLAN/lua/CSKUnitsProjectiles.lua').CNaniteCloud02
local RandomFloat = import('/lua/utilities.lua').GetRandomFloat

TSKULPJ25 = Class(CNaniteCloud02) {
    OnImpact = function(self, TargetType, targetEntity)
		if TargetType ~= 'Water' then 

		local location = self:GetPosition()
		local ShieldUnit =CreateUnitHPR('TSKKLT336', self:GetArmy(), location[1], location[2], location[3], 0, 0, 0)
		end	 
		CNaniteCloud02.OnImpact( self, TargetType, targetEntity )
    end,
}

TypeClass = TSKULPJ25

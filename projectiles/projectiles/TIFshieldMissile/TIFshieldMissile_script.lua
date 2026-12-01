#
# Terran Napalm Carpet Bomb
#
local TShieldProjectile = import('/mods/TSK/lua/cybranmodprojectiles.lua').TShieldProjectile

TIFshieldMissile = Class(TShieldProjectile) {
    OnImpact = function(self, TargetType, targetEntity)
		TShieldProjectile.OnImpact( self, TargetType, targetEntity )
		local location = self:GetPosition()
		local ShieldUnit =CreateUnitHPR('XEL0209', self:GetArmy(), location[1], location[2], location[3], 0, 0, 0)
		local ShieldUnit =CreateUnitHPR('UEL0208', self:GetArmy(), location[1], location[2], location[3], 0, 0, 0)
    end,
}

TypeClass = TIFshieldMissile

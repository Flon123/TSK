-- Aeon Artillery Projectile

local MGHeadshotProjectile = import('/mods/TSK/_assets/BrewLAN/lua/BlackOpsProjectiles.lua').MGHeadshotProjectile

TSKALPJ05 = Class(MGHeadshotProjectile) {
    OnImpact = function(self, targetType, targetEntity)
        MGHeadshotProjectile.OnImpact(self, targetType, targetEntity)
        local myBlueprint = self:GetBlueprint()
        self:PlaySound(myBlueprint.Audio.CommanderArrival)
        self:CreateProjectile('/effects/entities/TSKULPJ13/TSKULPJ13_proj.bp', 0, 1, 0, nil, nil, nil):SetCollision(false)
    end,

}

TypeClass = TSKALPJ05

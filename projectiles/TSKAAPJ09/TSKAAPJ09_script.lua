-- Aeon Artillery Projectile

local GLaserProjectile = import('/mods/TSK/_assets/BrewLAN/lua/BlackOpsProjectiles.lua').GLaserProjectile

GLaser01 = Class(GLaserProjectile) {
    OnImpact = function(self, TargetType, TargetEntity)
        self:CreateProjectile('/mods/TSK/_assets/BrewLAN/effects/entities/TSKSLPJ04/TSKSLPJ04_proj.bp', 0, 0, 0, 0, 0, 0):SetCollision(false)
        GLaserProjectile.OnImpact(self, TargetType, TargetEntity)
    end,
}

TypeClass = GLaser01

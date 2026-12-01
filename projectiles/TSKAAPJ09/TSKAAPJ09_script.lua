-- Aeon Artillery Projectile

local GLaserProjectile = import('/mods/TSK/lua/brewlan/blackopsprojectiles.lua').GLaserProjectile

GLaser01 = Class(GLaserProjectile) {
    OnImpact = function(self, TargetType, TargetEntity)
        self:CreateProjectile('/mods/TSK/effects/entities/tskslpj04/tskslpj04_proj.bp', 0, 0, 0, 0, 0, 0):SetCollision(false)
        GLaserProjectile.OnImpact(self, TargetType, TargetEntity)
    end,
}

TypeClass = GLaser01

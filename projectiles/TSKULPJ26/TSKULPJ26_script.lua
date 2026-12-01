-- Terran Anti Air Missile
local CitadelHVM01Projectile = import('/mods/TSK/_assets/BrewLAN/lua/BlackOpsProjectiles.lua').CitadelHVM01Projectile

TSKULPJ26 = Class(CitadelHVM01Projectile) {
    OnImpact = function(self, TargetType, TargetEntity)
        if EntityCategoryContains(categories.EXPERIMENTAL, TargetEntity) then
            self.DamageData.DamageAmount = self:GetLauncher():GetBlueprint().ExperimentalDamage.DamageAmount
        end
        CitadelHVM01Projectile.OnImpact(self, TargetType, TargetEntity)
    end,
}

TypeClass = TSKULPJ26

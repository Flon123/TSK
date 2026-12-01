local AMissileSerpentineProjectile = import('/lua/aeonprojectiles.lua').AMissileSerpentineProjectile
local FxScale = 3

TSKAAPJ01 = Class(AMissileSerpentineProjectile) {

	FxAirUnitHitScale = FxScale,
    FxLandHitScale = FxScale,
    FxNoneHitScale = FxScale,
    FxPropHitScale = FxScale,
    FxProjectileHitScale = FxScale,
    FxProjectileUnderWaterHitScale = FxScale,
    FxShieldHitScale = FxScale,
    FxUnderWaterHitScale = FxScale,
    FxUnitHitScale = FxScale,
    FxWaterHitScale = FxScale,
    FxOnKilledScale = FxScale,

    OnCreate = function(self)
        AMissileSerpentineProjectile.OnCreate(self)
        self:SetCollisionShape('Sphere', 0, 0, 0, 2.0)
        -- Строка с ForkThread удалена, базовый класс делает это сам
    end,
}
TypeClass = TSKAAPJ01
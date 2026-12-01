local SLaanseTacticalMissile = import('/lua/seraphimprojectiles.lua').SLaanseTacticalMissile
local FxScale = 2.5

TSKSAPJ01 = Class(SLaanseTacticalMissile) {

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
        SLaanseTacticalMissile.OnCreate(self)
        self:SetCollisionShape('Sphere', 0, 0, 0, 2.0)
        -- Строка с ForkThread удалена, базовый класс делает это сам
    end,
}

TypeClass = TSKSAPJ01
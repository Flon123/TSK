--------------------------------------------------------------------------------
-- TSKUNPCM01: кластерная крылатая ракета по образцу Preservation TSKUUPJ13.
-- В отличие от ванильной TIFMissileCruise01, не гибнет в воде: выходит из-под
-- воды и только после этого получает DestroyOnWater.
--------------------------------------------------------------------------------
local SingleBeamProjectile = import('/lua/sim/defaultprojectiles.lua').SingleBeamProjectile
local EffectTemplate = import('/lua/EffectTemplates.lua')

TSKUNPCM01 = Class(SingleBeamProjectile) {

    FxImpactUnit = EffectTemplate.TMissileHit01,
    FxImpactLand = EffectTemplate.TMissileHit01,
    FxImpactProp = EffectTemplate.TMissileHit01,
    FxImpactUnderWater = {},

    OnCreate = function(self)
        SingleBeamProjectile.OnCreate(self)
        self:SetCollisionShape('Sphere', 0, 0, 0, 1.2)
        self:ForkThread(self.CruiseMissileThread)
    end,

    CruiseMissileThread = function(self)
        self:SetTurnRate(180)
        WaitSeconds(2)
        self:SetTurnRate(180)
        WaitSeconds(1)
        self:SetTurnRate(360)
    end,

    OnExitWater = function(self)
        SingleBeamProjectile.OnExitWater(self)
        self:SetDestroyOnWater(true)
    end,
}
TypeClass = TSKUNPCM01

--------------------------------------------------------------------------------
-- TSKUNTAC01: тактическая самонаводящаяся ракета Seawolf.
-- Полёт как у TSKUUPJ14, но без SetDestroyOnWater — можно пускать из-под воды.
-- Экономика снаряда задана в блюпринте, поэтому идёт прогресс постройки.
--------------------------------------------------------------------------------
local TIFMissileNuke = import('/lua/terranprojectiles.lua').TIFMissileNuke

TSKUNTAC01 = Class(TIFMissileNuke) {

    BeamName = '/effects/emitters/missile_exhaust_fire_beam_06_emit.bp',
    InitialEffects = {
        '/effects/emitters/nuke_munition_launch_trail_02_emit.bp',
    },
    LaunchEffects = {
        '/effects/emitters/nuke_munition_launch_trail_03_emit.bp',
        '/effects/emitters/nuke_munition_launch_trail_05_emit.bp',
    },
    ThrustEffects = {
        '/effects/emitters/nuke_munition_launch_trail_04_emit.bp',
    },

    OnCreate = function(self)
        TIFMissileNuke.OnCreate(self)
        self.effectEntityPath = '/mods/TSK/effects/Entities/TSKUNTACFX01/TSKUNTACFX01_proj.bp'
        self:LauncherCallbacks()
    end,

    MovementThread = function(self)
        self.Nuke = true
        self:CreateEffects(self.InitialEffects, self.Army, 1)
        self.WaitTime = 0.1
        self:SetTurnRate(8)
        WaitSeconds(0.3)
        self:CreateEffects(self.LaunchEffects, self.Army, 1)
        self:CreateEffects(self.ThrustEffects, self.Army, 1)
        while not self:BeenDestroyed() and not self.FinalApproach do
            self:SetTurnRateByDist()
            WaitSeconds(self.WaitTime)
        end
    end,

    SetTurnRateByDist = function(self)
        local dist = self:GetDistanceToTarget()
        if dist > 213 then
            WaitSeconds(2)
            self:SetTurnRate(20)
        elseif dist > 128 then
            self:SetTurnRate(30)
            WaitSeconds(1.5)
            self:SetTurnRate(30)
        elseif dist > 43 then
            self:SetTurnRate(75)
            WaitSeconds(0.3)
        else
            self:SetTurnRate(200)
            -- прекращаем доворот, чтобы не перекрутить у самой цели
            self.FinalApproach = true
        end
    end,
}
TypeClass = TSKUNTAC01

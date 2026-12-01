--------------------------------------------------------------------------------
-- TSKUAPJ01: ядерная ракета «Бастарда»
-- Первый участок - по курсу самолета, затем постоянный доворот на цель.
-- Гравитация включена в блюпринте (UseGravity = true).
--------------------------------------------------------------------------------
local TIFMissileNuke = import('/lua/terranprojectiles.lua').TIFMissileNuke

TSKUAPJ01 = Class(TIFMissileNuke) {

    InitialEffects = {
        '/effects/emitters/nuke_munition_launch_trail_02_emit.bp',
    },
    LaunchEffects = {
        '/effects/emitters/nuke_munition_launch_trail_03_emit.bp',
        '/effects/emitters/nuke_munition_launch_trail_05_emit.bp',
        '/effects/emitters/nuke_munition_launch_trail_07_emit.bp',
    },
    ThrustEffects = {
        '/effects/emitters/nuke_munition_launch_trail_04_emit.bp',
        '/effects/emitters/nuke_munition_launch_trail_06_emit.bp',
    },

    StraightFlightTime = 1.6,

    OnCreate = function(self)
        TIFMissileNuke.OnCreate(self)
        self.effectEntityPath = '/effects/Entities/TSKULPJ148/TSKULPJ148_proj.bp'
        -- Запоминаем цель на случай, если движок потеряет целевую позицию
        local tpos = self:GetCurrentTargetPosition()
        if tpos then
            self.NukeTargetPos = { tpos[1], tpos[2], tpos[3] }
        end
        self:LauncherCallbacks()
    end,

    MovementThread = function(self)
        self.Nuke = true
        self:CreateEffects(self.InitialEffects, self.Army, 1)

        -- Начальный участок: летим по курсу самолета, без наведения
        self:TrackTarget(false)
        self:SetCollision(false)
        self:SetAcceleration(8)

        local launcher = self:GetLauncher()
        if launcher then
            local vx, vy, vz = launcher:GetVelocity()
            self:SetVelocity(vx, vy + 14, vz)
        else
            self:SetVelocity(0, 14, 0)
        end

        WaitSeconds(self.StraightFlightTime)
        if self:BeenDestroyed() then
            return
        end

        -- Второй участок: включить наведение и НЕ выключать его до попадания
        self:SetCollision(true)
        self:SetDestroyOnWater(true)
        self:CreateEffects(self.LaunchEffects, self.Army, 1)
        self:TrackTarget(true)
        self:SetTurnRate(55)
        self:SetAcceleration(3)
        self:CreateEffects(self.ThrustEffects, self.Army, 3)

        while not self:BeenDestroyed() do
            -- Постоянный доворот, иначе ракета уходит за карту
            self:SetTurnRate(55)
            if self.NukeTargetPos then
                local tpos = self:GetCurrentTargetPosition()
                if not tpos and self:GetDistanceToTarget() > 1000 then
                    self:SetTurnRate(80)
                end
            end
            WaitTicks(2)
        end
    end,

    GetDistanceToTarget = function(self)
        local tpos = self:GetCurrentTargetPosition() or self.NukeTargetPos
        if not tpos then
            return 0
        end
        local mpos = self:GetPosition()
        return VDist2(mpos[1], mpos[3], tpos[1], tpos[3])
    end,

    CreateEffects = function(self, EffectTable, army, scale)
        if not EffectTable then
            return
        end
        for k, v in EffectTable do
            self.Trash:Add(CreateAttachedEmitter(self, -1, army, v):ScaleEmitter(scale))
        end
    end,
}

TypeClass = TSKUAPJ01

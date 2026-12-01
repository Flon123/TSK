local NullShell = import("/lua/sim/defaultprojectiles.lua").NullShell

TSKUNTACFX02 = Class(NullShell) {
    OnCreate = function(self)
        NullShell.OnCreate(self)
        self:ForkThread(self.EffectThread)
    end,
    EffectThread = function(self)
        local scale = self:GetBlueprint().Display.UniformScale
        local scaleChange = 0.30 * scale
        self:SetScaleVelocity(scaleChange, scaleChange, scaleChange)
        self:SetVelocity(0, 0.25 * scale / 17, 0)
        WaitSeconds(4)
        scaleChange = -0.01 * scale
        self:SetScaleVelocity(scaleChange, 12 * scaleChange, scaleChange)
        self:SetVelocity(0, 2 * scale / 17, 0)
        self:SetBallisticAcceleration(-0.5)
        WaitSeconds(5)
        scaleChange = -0.1 * scale
        self:SetScaleVelocity(scaleChange, scaleChange, scaleChange)
    end,
}
TypeClass = TSKUNTACFX02

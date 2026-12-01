local NullShell = import("/lua/sim/defaultprojectiles.lua").NullShell
local EffectTemplate = import("/lua/effecttemplates.lua")

TSKUNTACFX03 = Class(NullShell) {
    OnCreate = function(self)
        NullShell.OnCreate(self)
        self:ForkThread(self.EffectThread)
    end,
    EffectThread = function(self)
        local army = self.Army
        for k, v in EffectTemplate.TNukeHeadEffects01 do
            CreateEmitterOnEntity(self, army, v):ScaleEmitter(0.25)
        end
        self:SetVelocity(0, 0.25, 0)
    end,
}
TypeClass = TSKUNTACFX03

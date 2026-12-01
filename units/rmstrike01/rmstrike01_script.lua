-- RM support strike caster script: hidden, invulnerable, unselectable.
-- The engine (modules/sim/abilities.lua) spawns it, feeds silo ammo,
-- issues the volley and destroys it.
local CAirUnit = import('/lua/cybranunits.lua').CAirUnit

RMStrike01 = Class(CAirUnit) {
    OnStopBeingBuilt = function(self, builder, layer)
        CAirUnit.OnStopBeingBuilt(self, builder, layer)
        -- v87.4: pcall - a bone-less mesh must not kill
        -- OnStopBeingBuilt (that error aborted the whole
        -- CreateUnit and every strike/eye spawn with it)
        pcall(function() self:HideBone(0, true) end)
        self:SetCanTakeDamage(false)
        self:SetCapturable(false)
        self:SetReclaimable(false)
        self:SetUnSelectable(true)
    end,
}

TypeClass = RMStrike01

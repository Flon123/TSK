-- RM nuke caster script: hidden, invulnerable, unselectable. The
-- engine spawns it above the target, gives nuke ammo and issues the
-- launch (with the NuclearLaunchDetected warning), then destroys it.
local CAirUnit = import('/lua/cybranunits.lua').CAirUnit

RMNuke01 = Class(CAirUnit) {
    OnStopBeingBuilt = function(self, builder, layer)
        CAirUnit.OnStopBeingBuilt(self, builder, layer)
        pcall(function() self:HideBone(0, true) end)
        self:SetCanTakeDamage(false)
        self:SetCapturable(false)
        self:SetReclaimable(false)
        self:SetUnSelectable(true)
    end,
}

TypeClass = RMNuke01

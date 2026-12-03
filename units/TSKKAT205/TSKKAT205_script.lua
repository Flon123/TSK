--------------------------------------------------------------------------------
--  Summary  :  Cybran Spy Plane Script
--------------------------------------------------------------------------------
local CAirUnit = import('/lua/cybranunits.lua').CAirUnit

TSKKNT209 = Class(CAirUnit) {
    OnStopBeingBuilt = function(self,builder,layer)
        CAirUnit.OnStopBeingBuilt(self,builder,layer)
        self:SetScriptBit('RULEUTC_StealthToggle', true)
    end,
}

TypeClass = TSKKAT205

local AConstructionUnit = import('/mods/tsk/mods/TSK/units/TSKALT321/TSKALT321_script.lua').TSKALT321

TSKALT214 = Class(AConstructionUnit) {
    OnCreate = function( self )
        AConstructionUnit.OnCreate(self)
        self:HideBone('Tube003', true)
    end,
}

TypeClass = TSKALT214

local AConstructionUnit = import('/mods/tsk/units/tskast324/tskast324_script.lua').TSKAST324

TSKAST211 = Class(AConstructionUnit) {
    OnCreate = function( self )
        AConstructionUnit.OnCreate(self)
        self:HideBone('Tube003', true)
    end,
}

TypeClass = TSKAST211

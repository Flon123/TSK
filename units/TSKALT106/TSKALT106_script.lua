local AConstructionUnit = import(import( '/lua/game.lua' ).BrewLANPath .. '/units/tskast324/tskast324_script.lua').TSKAST324

TSKAST107 = Class(AConstructionUnit) {
    OnCreate = function( self )
        AConstructionUnit.OnCreate(self)
        self:HideBone('Tube002', true)
        self:HideBone('Tube003', true)
    end,
}

TypeClass = TSKAST107

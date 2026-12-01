local AConstructionUnit = import(import( '/lua/game.lua' ).BrewLANPath .. '/mods/TSK/units/TSKALT321/TSKALT321_script.lua').TSKALT321

TSKALT111 = Class(AConstructionUnit) {
    OnCreate = function( self )
        AConstructionUnit.OnCreate(self)
        self:HideBone('Tube002', true)
        self:HideBone('Tube003', true)
    end,
}

TypeClass = TSKALT111

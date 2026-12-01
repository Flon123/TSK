local TStructureUnit = import('/lua/terranunits.lua').TStructureUnit
local TDFShipGaussCannonWeapon = import('/lua/terranweapons.lua').TDFShipGaussCannonWeapon--import(import( '/lua/game.lua' ).BrewLANPath .. '/lua/weapons.lua').MaelstromDeathLaser

TSKUST402 = Class(TStructureUnit) {
    Weapons = {
        MainGun = Class(TDFShipGaussCannonWeapon){
            FxMuzzleFlash = {},
        },
    },
}
TypeClass = TSKUST402

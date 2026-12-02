local TStructureUnit = import('/lua/terranunits.lua').TStructureUnit
local TDFShipGaussCannonWeapon = import('/lua/terranweapons.lua').TDFShipGaussCannonWeapon--import('/mods/tsk/lua/weapons.lua').MaelstromDeathLaser

TSKUST402 = Class(TStructureUnit) {
    Weapons = {
        MainGun = Class(TDFShipGaussCannonWeapon){
            FxMuzzleFlash = {},
        },
    },
}
TypeClass = TSKUST402

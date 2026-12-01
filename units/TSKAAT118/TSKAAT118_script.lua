--------------------------------------------------------------------------------
--  Summary  :  Aeon Torpedo Bomber Script
--------------------------------------------------------------------------------
local AAirUnit = import('/lua/aeonunits.lua').AAirUnit
local AANDepthChargeBombWeapon = import('/lua/aeonweapons.lua').AANDepthChargeBombWeapon

TSKAAT118 = Class(AAirUnit) {
    Weapons = {
        Bomb = Class(AANDepthChargeBombWeapon) {},
    },
}

TypeClass = TSKAAT118

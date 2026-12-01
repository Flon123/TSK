--------------------------------------------------------------------------------
--	Summary	: Aeon Heavy Assault Tank Script
--------------------------------------------------------------------------------
local ALandUnit = import('/lua/aeonunits.lua').ALandUnit
local ADFCannonOblivionWeapon = import('/lua/aeonweapons.lua').ADFCannonOblivionWeapon
--------------------------------------------------------------------------------
TSKALT319 = Class(ALandUnit) {
    Weapons = {
        MainGun = Class(ADFCannonOblivionWeapon) {FxChargeMuzzleFlashScale = 0.3}
    },
}

TypeClass = TSKALT319

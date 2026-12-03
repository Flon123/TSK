--------------------------------------------------------------------------------
--	Summary	: Aeon Heavy Assault Tank Script
--------------------------------------------------------------------------------
local ALandUnit = import('/lua/aeonunits.lua').ALandUnit
local ADFCannonOblivionWeapon = import('/lua/aeonweapons.lua').ADFCannonOblivionWeapon
--------------------------------------------------------------------------------
TSKAST322 = Class(ALandUnit) {
    Weapons = {
        MainGun = Class(ADFCannonOblivionWeapon) {FxChargeMuzzleFlashScale = 0.3}
    },
}

TypeClass = TSKALT313

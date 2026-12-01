--------------------------------------------------------------------------------
--  Summary  :  Aeon Experimental Siege Tank script
--------------------------------------------------------------------------------
local ALandUnit = import('/lua/aeonunits.lua').ALandUnit
local WeaponsFile = import('/lua/aeonweapons.lua')
local ADFCannonOblivionWeapon = WeaponsFile.ADFCannonOblivionWeapon02
local SAMElectrumMissileDefense = import ('/lua/seraphimweapons.lua').SAMElectrumMissileDefense

TSKALT409 = Class(ALandUnit) {
    Weapons = {
        MainGun = Class(ADFCannonOblivionWeapon) {},
        AntiMissile = Class(SAMElectrumMissileDefense) {},
    },
}
TypeClass = TSKALT409

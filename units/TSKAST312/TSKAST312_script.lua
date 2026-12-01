local AStructureUnit = import('/lua/aeonunits.lua').AStructureUnit

TSKAST312 = Class(AStructureUnit) {
    Weapons = {
        MainGun = Class(import('/lua/aeonweapons.lua').ADFCannonOblivionWeapon02) {},
    },
}

TypeClass = TSKAST312

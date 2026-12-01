local AStructureUnit = import('/lua/aeonunits.lua').AStructureUnit

TSKAST339 = Class(AStructureUnit) {
    Weapons = {
        MainGun = Class(import('/lua/aeonweapons.lua').ADFCannonOblivionWeapon02) {},
    },
}

TypeClass = TSKAST339

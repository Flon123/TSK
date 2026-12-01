local AStructureUnit = import('/lua/aeonunits.lua').AStructureUnit

TSKANEX02 = Class(AStructureUnit) {
    Weapons = {
        MainGun = Class(import('/lua/aeonweapons.lua').ADFCannonOblivionWeapon02) {},
    },
}

TypeClass = TSKANEX02

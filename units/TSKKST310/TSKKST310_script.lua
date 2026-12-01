local CStructureUnit = import('/lua/cybranunits.lua').CStructureUnit
local CDFProtonCannonWeapon = import('/lua/cybranweapons.lua').CDFProtonCannonWeapon

TSKKST310 = Class(CStructureUnit) {
    Weapons = {
        FrontCannon01 = Class(CDFProtonCannonWeapon) {},
    },
}

TypeClass = TSKKST310

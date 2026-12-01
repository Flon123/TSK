local CStructureUnit = import('/lua/cybranunits.lua').CStructureUnit
local CDFHvyProtonCannonWeapon = import('/lua/cybranweapons.lua').CDFHvyProtonCannonWeapon

TSKKLEX17 = Class(CStructureUnit) {
    Weapons = {
        ParticleGunLeft = Class(CDFHvyProtonCannonWeapon) {},
    },
}

TypeClass = TSKKLEX17

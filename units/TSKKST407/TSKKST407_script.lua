local CStructureUnit = import('/lua/cybranunits.lua').CStructureUnit
local CDFHvyProtonCannonWeapon = import('/lua/cybranweapons.lua').CDFHvyProtonCannonWeapon

TSKKST407 = Class(CStructureUnit) {
    Weapons = {
        ParticleGunLeft = Class(CDFHvyProtonCannonWeapon) {},
    },
}

TypeClass = TSKKST407

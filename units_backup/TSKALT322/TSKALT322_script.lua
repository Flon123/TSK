local DirectionalWalkingLandUnit = import('/lua/defaultunits.lua').DirectionalWalkingLandUnit
local CAMEMPMissileWeapon = import('/lua/cybranweapons.lua').CAMEMPMissileWeapon

TSKALT322 = Class(DirectionalWalkingLandUnit) {
    Weapons = {
        MissileRack = Class(CAMEMPMissileWeapon) {},
    },
}

TypeClass = TSKALT322

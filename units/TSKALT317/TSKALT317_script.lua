local DirectionalWalkingLandUnit = import('/lua/defaultunits.lua').DirectionalWalkingLandUnit
local CAMEMPMissileWeapon = import('/lua/cybranweapons.lua').CAMEMPMissileWeapon

TSKAST326 = Class(DirectionalWalkingLandUnit) {
    Weapons = {
        MissileRack = Class(CAMEMPMissileWeapon) {},
    },
}

TypeClass = TSKAST326

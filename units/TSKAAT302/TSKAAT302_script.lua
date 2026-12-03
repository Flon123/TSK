local AAirUnit = import('/lua/aeonunits.lua').AAirUnit
local AANTorpedoCluster = import('/lua/aeonweapons.lua').AANTorpedoCluster
local AIFMissileTacticalSerpentineWeapon = import('/lua/aeonweapons.lua').AIFMissileTacticalSerpentineWeapon

tskaat302 = Class(AAirUnit) {
    Weapons = {
        Torpedo = Class(AANTorpedoCluster) {},
      
    },
}

TypeClass = TSKAAT302
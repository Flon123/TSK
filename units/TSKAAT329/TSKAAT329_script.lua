local AAirUnit = import('/lua/aeonunits.lua').AAirUnit
local AAAAutocannonQuantumWeapon = import('/lua/aeonweapons.lua').AAAAutocannonQuantumWeapon
local AIFMissileTacticalSerpentineWeapon = import('/lua/aeonweapons.lua').AIFMissileTacticalSerpentineWeapon

TSKAAT329 = Class(AAirUnit) {
    Weapons = {
        AutoCannon = Class(AAAAutocannonQuantumWeapon) {},
        Missile = Class(AIFMissileTacticalSerpentineWeapon) {},

    },
}

TypeClass = TSKAAT329
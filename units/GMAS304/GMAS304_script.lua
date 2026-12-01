local AeonWeapons = import('/lua/aeonweapons.lua')
local ASubUnit = import('/lua/aeonunits.lua').ASubUnit
local AANChronoTorpedoWeapon = import('/lua/aeonweapons.lua').AANChronoTorpedoWeapon
local ADFCannonQuantumWeapon = AeonWeapons.ADFCannonQuantumWeapon

GMAS304 = Class(ASubUnit) {
    Weapons = {
        FrontTurret = Class(ADFCannonQuantumWeapon) {},
	Torpedo01 = Class(AANChronoTorpedoWeapon) {},
    },

    --BackWakeEffect = {},
}

TypeClass = GMAS304
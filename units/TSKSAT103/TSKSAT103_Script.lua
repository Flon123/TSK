-- Yenzotha Drone

local AirDroneUnit = import('/mods/TSK/lua/BlackOpsunits.lua').AirDroneUnit
local YenzothaExperimentalLaser02 = import ('/mods/TSK/lua/BlackOpsweapons.lua').YenzothaExperimentalLaser02

TSKSAT103 = Class(AirDroneUnit) {

    Weapons = {
        EyeWeapon01 = Class(YenzothaExperimentalLaser02) {},
    },

    ContrailEffects = {'/effects/emitters/contrail_ser_polytrail_01_emit.bp'}

}

TypeClass = TSKSAT103


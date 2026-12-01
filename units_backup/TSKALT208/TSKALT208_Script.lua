#****************************************************************************
#**
#**  File     :  /cdimage/mods/TSK/units/TSKALT208/TSKALT208_script.lua
#**  Author(s):  John Comes
#**
#**  Summary  :  Aeon PD
#**
#**  Copyright © 2005 Gas Powered Games, Inc.  All rights reserved.
#****************************************************************************

local AStructureUnit = import('/lua/aeonunits.lua').AStructureUnit
local ADFQuantumAutogunWeapon = import('/lua/aeonweapons.lua').ADFQuantumAutogunWeapon

TSKALT208 = Class(AStructureUnit) {
    Weapons = {
        MainGun = Class(ADFQuantumAutogunWeapon) {}
    },
}

TypeClass = TSKALT208
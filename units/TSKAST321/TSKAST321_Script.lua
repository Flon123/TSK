#****************************************************************************
#**
#**  File     :  /cdimage/mods/TSK/units/TSKAST211/TSKAST211_script.lua
#**  Author(s):  John Comes
#**
#**  Summary  :  Aeon PD
#**
#**  Copyright © 2005 Gas Powered Games, Inc.  All rights reserved.
#****************************************************************************

local AStructureUnit = import('/lua/aeonunits.lua').AStructureUnit
local AIFArtillerySonanceShellWeapon = import('/lua/aeonweapons.lua').AIFArtillerySonanceShellWeapon

TSKAST321 = Class(AStructureUnit) {
    Weapons = {
        MainGun = Class(AIFArtillerySonanceShellWeapon) {
            FxMuzzleFlash = {
                '/effects/emitters/aeon_heavy_artillery_flash_01_emit.bp', 
                '/effects/emitters/aeon_heavy_artillery_flash_02_emit.bp', 
            },
        },
    },
}

TypeClass = TSKAST321
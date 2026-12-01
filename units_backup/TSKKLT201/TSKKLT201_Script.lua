#****************************************************************************
#**
#**  File     :  /units/TSKKLT201/tskklt201_script.*
#**  Author(s):  Optimus Prime
#**
#**  Summary  :  Cybran Stealthed Insectoid
#**
#****************************************************************************

local CDFLaserHeavyWeapon = import('/lua/cybranweapons.lua').CDFLaserHeavyWeapon
local CWalkingLandUnit = import('/lua/cybranunits.lua').CWalkingLandUnit

tskklt201 = Class(CWalkingLandUnit) {
    Weapons = {
        MainGun = Class(CDFLaserHeavyWeapon) {},
    },
	
	OnStopBeingBuilt = function(self,builder,layer)
        CWalkingLandUnit.OnStopBeingBuilt(self,builder,layer)
        self:SetScriptBit('RULEUTC_StealthToggle', true)
    end,
}

TypeClass = tskklt201
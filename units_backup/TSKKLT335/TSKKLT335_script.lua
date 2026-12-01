-----------------------------------------------------------------------------
--  File     :  /units/cybran/TSKKLT335/TSKKLT335_script.lua
--  Author(s):
--  Summary  :  SC2 Cybran Combo Defense: TSKKLT335
--  Copyright � 2009 Gas Powered Games, Inc.  All rights reserved.
-----------------------------------------------------------------------------
local CWalkingLandUnit = import('/lua/cybranunits.lua').CWalkingLandUnit
local TAMPhalanxWeapon = import('/lua/terranweapons.lua').TAMPhalanxWeapon

local CybranWeaponsFile = import('/lua/cybranweapons.lua')
local CAMZapperWeapon = CybranWeaponsFile.CAMZapperWeapon
local CDFLaserHeavyWeapon = import('/lua/cybranweapons.lua').CDFLaserHeavyWeapon

TSKKLT335 = Class(CWalkingLandUnit) {
    Weapons = {
        AntiAir01 = Class(CDFLaserHeavyWeapon) {},
        AntiAir02 = Class(CDFLaserHeavyWeapon) {},
	    AntiMissile01 = Class(CAMZapperWeapon) {},
    },
    
}
TypeClass = TSKKLT335
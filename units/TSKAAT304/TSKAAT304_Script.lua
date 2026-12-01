--****************************************************************************
--**
--**  Author(s):  Mikko Tyster
--**
--**  Summary  :  Aeon T3 Anti-Air
--**
--**  Copyright © 2008 Blade Braver!
--****************************************************************************

local AWalkingLandUnit = import("/lua/aeonunits.lua").AWalkingLandUnit
local AAAZealotMissileWeapon = import("/lua/aeonweapons.lua").AAAZealotMissileWeapon
local EffectUtil = import("/lua/effectutilities.lua")

---@class TSKAAT304 : AWalkingLandUnit
TSKAAT304 = Class(AWalkingLandUnit) {
    Weapons = {
        Missile = Class(AAAZealotMissileWeapon) {},
    },
}
TypeClass = TSKAAT304
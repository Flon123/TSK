#****************************************************************************
#**
#**  UEF Medium Artillery Strike
#**  Author(s):  CDRMV
#**
#**  Summary  :  A Dummy Unit which fires Artillery Strikes below it. 
#**				 It is Selectable and Untargetable by enemy Units.				
#**				 It attacks enemy Units automatically in Range and will be destroyed after 10 Seconds.
#**              
#**  Copyright © 2022 Fire Support Manager by CDRMV
#****************************************************************************

local CAirUnit = import('/lua/defaultunits.lua').AirUnit
local AIFMediumArtilleryStrike = import('/mods/TSK/_assets/CSK/lua/FireSupportBarrages.lua').AIFMediumArtilleryStrike
local R, Ceil = Random, math.ceil
local Util = import('/lua/utilities.lua')
local RandomFloat = Util.GetRandomFloat

TSKAAT327 = Class(CAirUnit) {

    Weapons = {
        Turret01 = Class(AIFMediumArtilleryStrike) {},
		Turret02 = Class(AIFMediumArtilleryStrike) {},
    },
    OnCreate = function(self)
        CAirUnit.OnCreate(self)
		
		self:ForkThread(
            function()
					local num = Ceil((R()+R()+R()+R()+R()+R()+R()+R()+R()+R()+R())*R(1,10))
                    coroutine.yield(num)
                    self:GetWeaponByLabel'Turret01':FireWeapon()
					WaitSeconds(5)
					self:GetWeaponByLabel'Turret02':FireWeapon()
					WaitSeconds(5)
					self:Destroy()
            end
        )
    end,
}

TypeClass = TSKAAT327
#****************************************************************************
#**
#**  File     :  /projectiles/CIFNeutronClusterBomb01/CIFNeutronClusterBomb01.lua
#**  Author(s):  Gordon Duclos
#**
#**  Summary  :  Cybran Neutron Cluster bomb
#**
#**  Copyright © 2005 Gas Powered Games, Inc.  All rights reserved.
#****************************************************************************

local TShieldProjectile = import('/mods/TSK/_assets/BrewLAN/lua/cybranmodprojectiles.lua').TShieldProjectile
local RandomFloat = import('/lua/utilities.lua').GetRandomFloat
local VizMarker = import('/lua/sim/VizMarker.lua').VizMarker
local EffectTemplate = import('/lua/EffectTemplates.lua')

TSKUUPJ10 = Class(TShieldProjectile) {

 OnImpact = function(self, TargetType, targetEntity)

		TShieldProjectile.OnImpact( self, TargetType, targetEntity )
		local location = self:GetPosition()
		local ShieldUnit =CreateUnitHPR('TSKKLT306', self:GetArmy(), location[1], location[2], location[3], 0, 0, 0)
   end,
}

TypeClass = TSKUUPJ10


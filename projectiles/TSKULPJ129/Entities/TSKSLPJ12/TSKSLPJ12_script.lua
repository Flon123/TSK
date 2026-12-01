#****************************************************************************
#**
#**  File     :  /data/projectiles/BrackmanQAIHackCircuitryEffect01/BrackmanQAIHackCircuitryEffect01_script.lua
#**
#**  Author(s):  Greg Kohne
#**
#**  Summary  :  BrackmanQAIHackCircuitryEffect01, non-damaging
#**
#**  Copyright © 2007 Gas Powered Games, Inc.  All rights reserved.
#****************************************************************************
local ModsEffectTemplate = import('/mods/TSK/_assets/CSK/lua/FireSupportEffects.lua')
local EmitterProjectile = import('/lua/sim/defaultprojectiles.lua').EmitterProjectile

TSKSLPJ12 = Class(EmitterProjectile) {
	FxImpactTrajectoryAligned = true,
	FxTrajectoryAligned= true,
	FxTrails = ModsEffectTemplate.CMicrowaveEffect02FxtrailsAll[1],
}
TypeClass = TSKSLPJ12

--------------------------------------------------------------------------------
-- Summary  :  Stargate Script
--------------------------------------------------------------------------------    
local SQuantumGateUnit = import('/lua/seraphimunits.lua').SQuantumGateUnit
local StargateDialing = import(import( '/lua/game.lua' ).BrewLANPath .. '/lua/StargateDialing.lua').StargateDialing
SQuantumGateUnit = StargateDialing(SQuantumGateUnit) 

TSKSST403 = Class(SQuantumGateUnit) {

}

TypeClass = TSKSST403

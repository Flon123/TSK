local SStructureUnit = import('/lua/seraphimunits.lua').SStructureUnit
local RemoteViewing = import(import( '/lua/game.lua' ).BrewLANPath .. '/lua/RemoteViewing.lua').RemoteViewing
SStructureUnit = RemoteViewing( SStructureUnit )

TSKSST314 = Class( SStructureUnit ) {
}

TypeClass = TSKSST314

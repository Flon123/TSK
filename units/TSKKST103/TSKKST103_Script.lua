--------------------------------------------------------------------------------
--  Summary  :  Cybran Stationary Explosive Script
--------------------------------------------------------------------------------
local MineStructureUnit = import('/lua/defaultunits.lua').BrewLANMineStructureUnit
local EffectTemplate = import('/lua/EffectTemplates.lua')

TSKKST103 = Class(MineStructureUnit) {
    Weapons = {
        Suicide = Class(MineStructureUnit.Weapons.Suicide) {
            FxDeathLand = EffectTemplate.CHvyProtonCannonHitUnit,
        },
    },
}
TypeClass = TSKKST103

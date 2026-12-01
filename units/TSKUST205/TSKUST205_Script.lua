--------------------------------------------------------------------------------
--  Summary  :  UEF Stationary Explosive Script
--------------------------------------------------------------------------------
local MineStructureUnit = import('/lua/defaultunits.lua').BrewLANMineStructureUnit
local EffectTemplate = import('/lua/EffectTemplates.lua')

TSKUST205 = Class(MineStructureUnit) {
    Weapons = {
        Suicide = Class(MineStructureUnit.Weapons.Suicide) {
   			FxDeathLand = EffectTemplate.TAntiMatterShellHit01,
            SplatTexture = {
                Albedo = 'nuke_scorch_002_albedo',
                AlphaNormals = 'nuke_scorch_001_normals',
            },
        },
    },
}
TypeClass = TSKUST205

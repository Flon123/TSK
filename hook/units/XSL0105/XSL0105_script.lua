local ConstructionUnit = XSL0105
local ok, FieldEngineers = pcall(import, '/mods/tsk/lua/FieldEngineers.lua')
if ok and FieldEngineers and FieldEngineers.RegularAIEngineer then
    ConstructionUnit = FieldEngineers.RegularAIEngineer(ConstructionUnit)
end

XSL0105 = Class(ConstructionUnit) {
}

TypeClass = XSL0105

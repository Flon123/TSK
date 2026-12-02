local ConstructionUnit = XSL0208
local ok, FieldEngineers = pcall(import, '/mods/tsk/lua/FieldEngineers.lua')
if ok and FieldEngineers and FieldEngineers.RegularAIEngineer then
    ConstructionUnit = FieldEngineers.RegularAIEngineer(ConstructionUnit)
end

XSL0208 = Class(ConstructionUnit) {
}

TypeClass = XSL0208

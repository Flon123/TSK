local ConstructionUnit = URL0208
local ok, FieldEngineers = pcall(import, '/mods/tsk/lua/FieldEngineers.lua')
if ok and FieldEngineers and FieldEngineers.RegularAIEngineer then
    ConstructionUnit = FieldEngineers.RegularAIEngineer(ConstructionUnit)
end

URL0208 = Class(ConstructionUnit) {
}

TypeClass = URL0208

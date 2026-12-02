local ConstructionUnit = URL0309
local ok, FieldEngineers = pcall(import, '/mods/tsk/lua/FieldEngineers.lua')
if ok and FieldEngineers and FieldEngineers.RegularAIEngineer then
    ConstructionUnit = FieldEngineers.RegularAIEngineer(ConstructionUnit)
end

URL0309 = Class(ConstructionUnit) {
}

TypeClass = URL0309

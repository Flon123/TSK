local ConstructionUnit = UEL0105
local ok, FieldEngineers = pcall(import, '/mods/tsk/lua/FieldEngineers.lua')
if ok and FieldEngineers and FieldEngineers.RegularAIEngineer then
    ConstructionUnit = FieldEngineers.RegularAIEngineer(ConstructionUnit)
end

UEL0105 = Class(ConstructionUnit) {
}

TypeClass = UEL0105

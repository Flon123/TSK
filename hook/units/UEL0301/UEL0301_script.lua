local TWalkingLandUnit = UEL0301
local ok, FieldEngineers = pcall(import, '/mods/tsk/lua/FieldEngineers.lua')
local SCUFieldUpgrade = ok and FieldEngineers and FieldEngineers.SCUFieldUpgrade or nil
if SCUFieldUpgrade then
    TWalkingLandUnit = SCUFieldUpgrade(UEL0301)
end

UEL0301 = Class(TWalkingLandUnit) {}

TypeClass = UEL0301

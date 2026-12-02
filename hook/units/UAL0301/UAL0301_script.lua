local TWalkingLandUnit = UAL0301
local ok, FieldEngineers = pcall(import, '/mods/tsk/lua/FieldEngineers.lua')
local SCUFieldUpgrade = ok and FieldEngineers and FieldEngineers.SCUFieldUpgrade or nil
if SCUFieldUpgrade then
    TWalkingLandUnit = SCUFieldUpgrade(UAL0301)
end

UAL0301 = Class(TWalkingLandUnit) {
}

TypeClass = UAL0301

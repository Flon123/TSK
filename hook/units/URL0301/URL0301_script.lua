local TWalkingLandUnit = URL0301
local ok, FieldEngineers = pcall(import, '/mods/tsk/lua/FieldEngineers.lua')
local SCUFieldUpgrade = ok and FieldEngineers and FieldEngineers.SCUFieldUpgrade or nil
if SCUFieldUpgrade then
    TWalkingLandUnit = SCUFieldUpgrade(URL0301)
end

URL0301 = Class(TWalkingLandUnit) {}

TypeClass = URL0301

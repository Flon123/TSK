local TWalkingLandUnit = XSL0301
local ok, FieldEngineers = pcall(import, '/mods/tsk/lua/FieldEngineers.lua')
local SCUFieldUpgrade = ok and FieldEngineers and FieldEngineers.SCUFieldUpgrade or nil
if SCUFieldUpgrade then
    TWalkingLandUnit = SCUFieldUpgrade(XSL0301)
end

XSL0301 = Class(TWalkingLandUnit) {}

TypeClass = XSL0301

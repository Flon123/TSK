---@diagnostic disable:local-limit
-- ****************************************************************************
-- **
-- **  File     :  /data/lua/effecttemplates.lua
-- **  Author(s):  Gordon Duclos, Greg Kohne, Matt Vainio, Aaron Lundquist
-- **
-- **  Summary  :  Generic templates for commonly used effects
-- **
-- **  Copyright © 2006 Gas Powered Games, Inc.  All rights reserved.
-- ****************************************************************************
EmtBpPath = '/effects/emitters/'
EmitterTempEmtBpPath = '/effects/emitters/temp/'
EmtBpPathME = '/mods/TSK/effects/'

-- ---------------------------------------------------------------
-- Fire Cloud Effects
-- ---------------------------------------------------------------
MegaBuildBeams01 = {
    EmtBpPath .. 'cybran_laser_beam_01_emit.bp',
    EmtBpPath .. 'aeon_build_beam_02_emit.bp',
    EmtBpPathME .. 'aeon_build_beam_03_emit.bp',
}
MegaBuildBeams02 = {
    EmtBpPath .. 'aeon_build_beam_04_emit.bp',
    EmtBpPath .. 'aeon_build_beam_05_emit.bp',
    EmtBpPath .. 'aeon_build_beam_06_emit.bp',
}
--#endregion
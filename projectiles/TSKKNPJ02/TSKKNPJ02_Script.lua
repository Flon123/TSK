-- TSKKNPJ02: child warhead of the TSK MIRV nuke.
-- Uses the stock Cybran nuke OnImpact: sound, vanilla impact effect entity,
-- force rings and the nuke damage passed from the parent via PassDamageData.
local CEMPFluxWarheadProjectile = import('/lua/cybranprojectiles.lua').CEMPFluxWarheadProjectile

TSKKNPJ02 = Class(CEMPFluxWarheadProjectile) {
    FxSplashScale = 0.5,
    FxTrails = {},

    LaunchSound = 'Nuke_Launch',
    ExplodeSound = 'Nuke_Impact',
    AmbientSound = 'Nuke_Flight',

    InitialEffects = {'/effects/emitters/nuke_munition_launch_trail_02_emit.bp',},
    LaunchEffects = {'/effects/emitters/nuke_munition_launch_trail_03_emit.bp',},
    ThrustEffects = {'/effects/emitters/nuke_munition_launch_trail_04_emit.bp',},

    OnCreate = function(self)
        CEMPFluxWarheadProjectile.OnCreate(self)
        self.Nuke = true
        self.effectEntityPath = '/mods/TSK/effects/Entities/CIFEMPFluxWarhead02/CIFEMPFluxWarhead02_proj.bp'
        -- CreateChildProjectile already sets self.Launcher to the missile launcher.
        self:LauncherCallbacks()
    end,
}

TypeClass = TSKKNPJ02

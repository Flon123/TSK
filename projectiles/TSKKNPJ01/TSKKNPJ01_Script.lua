-- TSKKNPJ01: Cybran Strategic MIRV Nuke
-- Mirrors the working Preservation GMRS401 scheme:
-- the missile dives, detonates 45 units above the ground and splits into
-- 7 child nuclear warheads that fall in a wide pattern around the target.
local CEMPFluxWarheadProjectile = import('/lua/cybranprojectiles.lua').CEMPFluxWarheadProjectile
local EffectTemplate = import('/lua/EffectTemplates.lua')
local RandomFloat = import('/lua/utilities.lua').GetRandomFloat

TSKKNPJ01 = Class(CEMPFluxWarheadProjectile) {
    FxSplashScale = 0.5,
    FxTrails = {},

    LaunchSound = 'Nuke_Launch',
    ExplodeSound = 'Nuke_Impact',
    AmbientSound = 'Nuke_Flight',

    InitialEffects = {'/effects/emitters/nuke_munition_launch_trail_02_emit.bp',},
    LaunchEffects = {'/effects/emitters/nuke_munition_launch_trail_03_emit.bp',},
    ThrustEffects = {'/effects/emitters/nuke_munition_launch_trail_04_emit.bp',},

    ChildProjectileBP = '/mods/TSK/projectiles/TSKKNPJ02/TSKKNPJ02_proj.bp',
    NumChildProjectiles = 7,

    OnCreate = function(self)
        CEMPFluxWarheadProjectile.OnCreate(self)
        self.Nuke = true
        self.SplitDone = false
        self.effectEntityPath = '/mods/TSK/effects/Entities/CIFEMPFluxWarhead02/CIFEMPFluxWarhead02_proj.bp'
        -- Base LauncherCallbacks forks the stock NukeProjectile MovementThread
        -- (WaitTicks based, turns the missile down near the target).
        self:LauncherCallbacks()
    end,

    PassDamageData = function(self, damageData)
        CEMPFluxWarheadProjectile.PassDamageData(self, damageData)
        self.ChildDamageData = table.copy(self.DamageData)
    end,

    CreateEffects = function(self, EffectTable, army, scale)
        if not EffectTable then return end
        for k, v in EffectTable do
            self.Trash:Add(CreateAttachedEmitter(self, -1, army, v):ScaleEmitter(scale))
        end
    end,

    --- Called at 45 units altitude, i.e. after the downward turn.
    OnImpact = function(self, TargetType, TargetEntity)
        if self.SplitDone then return end
        self.SplitDone = true

        -- Split effect, same as the Preservation MIRV
        for k, v in EffectTemplate.TFragmentationSensorShellFrag do
            CreateEmitterAtEntity(self, self:GetArmy(), v)
        end

        local vx, vy, vz = self:GetVelocity()
        local velocity = 6
        local spreadMul = 2.5
        local num = self.NumChildProjectiles

        -- One warhead continues along the original diving path
        local lead = self:CreateChildProjectile(self.ChildProjectileBP)
        lead:SetVelocity(vx, vy, vz)
        lead:SetVelocity(velocity)
        lead:PassDamageData(self.ChildDamageData or self.DamageData)

        -- The other six fan out around it
        local angle = (2 * math.pi) / (num - 1)
        local initial = RandomFloat(0, angle)
        local variation = angle * 0.35
        for i = 0, (num - 2) do
            local a = initial + (i * angle) + RandomFloat(-variation, variation)
            local x = vx + math.sin(a) * spreadMul
            local z = vz + math.cos(a) * spreadMul
            local child = self:CreateChildProjectile(self.ChildProjectileBP)
            child:SetVelocity(x, vy, z)
            child:SetVelocity(velocity)
            child:PassDamageData(self.ChildDamageData or self.DamageData)
        end

        -- No parent airburst: the children carry the nuke damage and effects.
        self:Destroy()
    end,
}

TypeClass = TSKKNPJ01

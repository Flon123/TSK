--------------------------------------------------------------------------------
-- TSKUNTACFX01: эффект взрыва тактической ракеты Seawolf.
-- Копия TSKULPJ148, но все визуальные размеры уменьшены в 4 раза.
--------------------------------------------------------------------------------
local NullShell = import("/lua/sim/defaultprojectiles.lua").NullShell
local EffectTemplate = import("/lua/effecttemplates.lua")
local Util = import("/lua/utilities.lua")
local RandomFloat = Util.GetRandomFloat

local S = 0.25

TSKUNTACFX01 = Class(NullShell) {

    OnCreate = function(self, inWater)
        NullShell.OnCreate(self, inWater)
        self:ForkThread(self.EffectThread, self)
    end,

    EffectThread = function(self)
        local position = self:GetPosition()
        local army = self.Army

        -- вспышки (было 35/4 и 80/20)
        CreateLightParticle(self, -1, army, 35 * S, 4 * S, 'glow_02', 'ramp_red_02')
        WaitTicks(2)
        CreateLightParticle(self, -1, army, 80 * S, 20 * S, 'glow_03', 'ramp_fire_06')

        -- огненный купол и шлейф: собственные уменьшенные копии
        self:CreateProjectile('/mods/TSK/effects/Entities/TSKUNTACFX02/TSKUNTACFX02_proj.bp', 0, -5 * S, 0, 0, 0, 1)
        self:CreateProjectile('/mods/TSK/effects/Entities/TSKUNTACFX03/TSKUNTACFX03_proj.bp', 0, 1 * S, 0, 0, 0, 1)

        for k, v in EffectTemplate.TNukeRings01 do
            CreateEmitterAtEntity(self, army, v):ScaleEmitter(S)
        end

        WaitTicks(5)
        -- главная вспышка (было 300/250)
        CreateLightParticle(self, -1, army, 300 * S, 250 * S, 'glow_03', 'ramp_nuke_04')

        --следы следы на земле
        local orientation = RandomFloat(0, 2 * math.pi)
        CreateDecal(position, orientation, 'Crater01_albedo', '', 'Albedo', 50 * S, 50 * S, 1200 * S, 0, army)
        CreateDecal(position, orientation, 'Crater01_normals', '', 'Normals', 50 * S, 50 * S, 1200 * S, 0, army)
        CreateDecal(position, orientation, 'nuke_scorch_003_albedo', '', 'Albedo', 60 * S, 60 * S, 1200 * S, 0, army)

        -- компактные ударные волны вместо полноразмерных
        for i = 0, 7 do
            local ang = (i / 8) * 2 * math.pi
            local x = math.sin(ang)
            local z = math.cos(ang)
            self:CreateProjectile('/effects/entities/UEFNukeShockwave01/UEFNukeShockwave01_proj.bp',
                x * 8 * S, 1.5 * S, z * 8 * S, x, 0, z):SetVelocity(5 * S):SetAcceleration(-0.5 * S)
        end
    end,
}
TypeClass = TSKUNTACFX01

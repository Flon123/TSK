--------------------------------------------------------------------------------
local CAirUnit = import('/lua/cybranunits.lua').CAirUnit

local CybranWeapons = import('/lua/cybranweapons.lua')
local CIFBombNeutronWeapon = CybranWeapons.CIFBombNeutronWeapon
local CDFRocketIridiumWeapon = CybranWeapons.CDFRocketIridiumWeapon
local CIFNaniteTorpedoWeapon = CybranWeapons.CIFNaniteTorpedoWeapon

--------------------------------------------------------------------------------
-- Встроенные классы ловушек (чтобы не было ошибок импорта)
local Entity = import('/lua/sim/Entity.lua').Entity

local MissileDetector = Class(Entity) {
    OnCreate = function(self, spec)
        self.Owner = spec.Owner
        self:SetCollisionShape('Sphere', 0, 0, 0, spec.Radius)
        self:SetDrawScale(spec.Radius)
        self:AttachTo(spec.Owner, spec.AttachBone)
        self.Army = spec.Owner:GetArmy()
    end,

    OnCollisionCheck = function(self, other)
        if self.Owner:GetCurrentLayer() == 'Air'
        and EntityCategoryContains(categories.MISSILE * categories.ANTIAIR, other)
        and IsEnemy(self.Army, other:GetArmy()) and self.Owner.DeployFlares then
            self.Owner:DeployFlares()
        end
        return false
    end,
}

local AAFlare = Class(Entity) {
    OnCreate = function(self, spec)
        self.Owner = spec.Owner
        self.Radius = spec.Radius or 5
        self.Army = spec.Owner:GetArmy()
        Warp(self, spec.Owner:GetPosition(spec.AttachBone))
        self:SetCollisionShape('Sphere', 0, 0, 0, self.Radius)
        self:SetDrawScale(self.Radius)
        local effect = CreateAttachedEmitter(self, -1, self.Army, '/effects/emitters/aeon_missiled_wisp_04_emit.bp')
        ForkThread(function()
            WaitTicks(3)
            effect:ScaleEmitter(3)
            WaitTicks((spec.LifeTime or 20) - 3)
            self:Destroy()
        end)
    end,

    OnCollisionCheck = function(self,other)
        if EntityCategoryContains(categories.MISSILE * categories.ANTIAIR, other) and self.Army ~= other:GetArmy() then
            other:SetNewTarget(self)
            other:SetTurnRate(540)
        end
        return false
    end,
}
--------------------------------------------------------------------------------

local MissileFlare = Class() {
    CreateMissileDetector = function(self)
        local bp = self:GetBlueprint()
        local MDbp = self:GetBlueprint().Defense.MissileDetector
        local radius = 3

        if MDbp then
            radius = math.sqrt(math.pow(VDist3(self:GetPosition(),self:GetPosition(MDbp.AttachBone)),2) + math.pow(bp.SizeSphere, 2))
        end

        self.Trash:Add(MissileDetector {
            Owner = self,
            Radius = radius,
            AttachBone = MDbp.AttachBone,
        })
    end,

    DeployFlares = function(self)
        AAFlare {
            Owner = self,
            Radius = 3,
            AttachBone = self.FlareBones[math.random(1,table.getn(self.FlareBones))] or 0,
        }
    end,
}

--------------------------------------------------------------------------------
-- Cybran Penetrator Bomber
--------------------------------------------------------------------------------
TSKKAT302 = Class(CAirUnit, MissileFlare) {
    Weapons = {
        Bomb = Class(CIFBombNeutronWeapon) {},
        Missile = Class(CDFRocketIridiumWeapon) {},
        Torpedo = Class(CIFNaniteTorpedoWeapon) {},
    },

    FlareBones = {'Flare_L', 'Flare_R'},

    OnStopBeingBuilt = function(self,builder,layer)
        CAirUnit.OnStopBeingBuilt(self,builder,layer)
        self:SetScriptBit('RULEUTC_StealthToggle', true)

        -- Создаем ловушки
        self:CreateMissileDetector()
    end,
}

--------------------------------------------------------------------------------
TypeClass = TSKKAT302

--------------------------------------------------------------------------------
--  TSKKNEX01: Cybran Experimental Strategic Missile Submarine
--  12 nuke MIRV silos (Hatch_Left01-06, Hatch_Right01-06)
--------------------------------------------------------------------------------
local CSubUnit = import('/lua/cybranunits.lua').CSubUnit
local Weapon = import('/lua/sim/Weapon.lua').Weapon

local CybranWeaponsFile = import('/lua/cybranweapons.lua')
local CIFMissileStrategicWeapon = CybranWeaponsFile.CIFMissileStrategicWeapon
local CANTorpedoLauncherWeapon = CybranWeaponsFile.CANTorpedoLauncherWeapon

--------------------------------------------------------------------------------
-- Класс для шахт с открыванием/закрыванием створки
--------------------------------------------------------------------------------
local HatchWeapon = function(BaseClass, RackCount)
    return Class(BaseClass) {
        CurrentRack = 1,
        RackCount = RackCount,

        PlayFxMuzzleSequence = function(self, muzzle)
            local bp = self:GetBlueprint()
            self.Rotator = CreateRotator(self.unit, bp.RackBones[self.CurrentRack].RackBone, 'y', nil, 90, 90, 90)
            muzzle = bp.RackBones[self.CurrentRack].MuzzleBones[1]
            self.Rotator:SetGoal(90)
            BaseClass.PlayFxMuzzleSequence(self, muzzle)
            WaitFor(self.Rotator)
            WaitSeconds(1)
        end,

        CreateProjectileAtMuzzle = function(self, muzzle)
            muzzle = self:GetBlueprint().RackBones[self.CurrentRack].MuzzleBones[1]
            if self.CurrentRack >= self.RackCount then
                self.CurrentRack = 1
            else
                self.CurrentRack = self.CurrentRack + 1
            end
            return BaseClass.CreateProjectileAtMuzzle(self, muzzle)
        end,

        PlayFxRackReloadSequence = function(self)
            WaitSeconds(1)
            self.Rotator:SetGoal(0)
            WaitFor(self.Rotator)
            self.Rotator:Destroy()
            self.Rotator = nil
        end,
    }
end

--------------------------------------------------------------------------------
TSKKNEX01 = Class(CSubUnit) {
    Weapons = {
        -- DeathWeapon: используем базовый Weapon вместо CIFCommanderDeathWeapon
        -- (CIFCommanderDeathWeapon не существует в FAF cybranweapons.lua)
        DeathWeapon = Class(Weapon) {},

        -- Ядерные MIRV ракеты: 12 шахт
        NukeMissile = HatchWeapon(CIFMissileStrategicWeapon, 12),

        Torpedo01 = Class(CANTorpedoLauncherWeapon) {},
        Torpedo02 = Class(CANTorpedoLauncherWeapon) {},
    },

    OnStopBeingBuilt = function(self,builder,layer)
        CSubUnit.OnStopBeingBuilt(self,builder,layer)
        self:SetMaintenanceConsumptionActive()
        self:RequestRefreshUI()
    end,
}

--------------------------------------------------------------------------------
TypeClass = TSKKNEX01

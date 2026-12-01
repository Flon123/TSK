#****************************************************************************
#**
#**  Summary  :  Aeon T4 Stellar Generator (Paragon mechanics)
#**  Механика Paragon: производит столько массы/энергии, сколько требуется,
#**  вплоть до MaxMass/MaxEnergy из блюпринта. Кольца вращаются, ядро светится.
#**
#****************************************************************************

local TEnergyCreationUnit = import('/lua/terranunits.lua').TEnergyCreationUnit
local TerranWeaponFile = import('/lua/terranweapons.lua')
local TIFCommanderDeathWeapon = TerranWeaponFile.TIFCommanderDeathWeapon
local FxAmbient = import('/lua/effecttemplates.lua').AResourceGenAmbient
local CreateAeonParagonBuildingEffects = import('/lua/effectutilities.lua').CreateAeonParagonBuildingEffects

TSKAST402 = Class(TEnergyCreationUnit) {

    Weapons = {
        DeathWeapon = Class(TIFCommanderDeathWeapon) {},
    },

    StartBeingBuiltEffects = function(self, builder, layer)
        TEnergyCreationUnit.StartBeingBuiltEffects(self, builder, layer)
        CreateAeonParagonBuildingEffects(self)
    end,

    OnStopBeingBuilt = function(self,builder,layer)
        TEnergyCreationUnit.OnStopBeingBuilt(self,builder,layer)

        ### Вращающиеся кольца и руки (как в Preservation TSKAST402)
        self.RotorArms = CreateRotator(self, 'arms', 'y', nil, 0, 16, 45)
        self.RotorRings01 = CreateRotator(self, 'ring01', 'z', nil, 0, 60, 202)
        self.RotorRings02 = CreateRotator(self, 'ring02', 'x', nil, 0, 60, -270)
        self.RotorRings03A = CreateRotator(self, 'ring03', 'y', nil, 0, 120, 405)
        self.RotorRings03B = CreateRotator(self, 'ring03', 'x', nil, 0, 18, 67)
        self.RotorSubRings01 = CreateRotator(self, 'ring01_sub', 'x', nil, 0, 12, 30)
        self.RotorSubRings02 = CreateRotator(self, 'ring02_sub', 'y', nil, 0, 12, 30)
        self.RotorSubRings03 = CreateRotator(self, 'ring03_sub', 'z', nil, 0, 12, 30)
        self.Trash:Add(self.RotorArms)
        self.Trash:Add(self.RotorRings01)
        self.Trash:Add(self.RotorRings02)
        self.Trash:Add(self.RotorRings03A)
        self.Trash:Add(self.RotorRings03B)
        self.Trash:Add(self.RotorSubRings01)
        self.Trash:Add(self.RotorSubRings02)
        self.Trash:Add(self.RotorSubRings03)

        ### Свечение Paragon на кости 'star'
        for k, v in FxAmbient do
            CreateAttachedEmitter(self, 'star', self.Army, v)
        end

        self.StellarCoreTable = {}
        self.UnitComplete = true

        ChangeState(self, self.ResourceOn)
        self:ForkThread(self.InitialSpawnDelay)
    end,

    ### Paragon: генерация ровно по запросу экономики
    ResourceOn = State {
        Main = function(self)
            local aiBrain = self:GetAIBrain()
            local massAdd = 0
            local energyAdd = 0
            local maxMass = self:GetBlueprint().Economy.MaxMass
            local maxEnergy = self:GetBlueprint().Economy.MaxEnergy

            while true do
                local massNeed = aiBrain:GetEconomyRequested('MASS') * 10
                local energyNeed = aiBrain:GetEconomyRequested('ENERGY') * 10

                local massIncome = (aiBrain:GetEconomyIncome('MASS') * 10) - massAdd
                local energyIncome = (aiBrain:GetEconomyIncome('ENERGY') * 10) - energyAdd

                massAdd = 20
                if massNeed - massIncome > 0 then
                    massAdd = massAdd + massNeed - massIncome
                end
                if maxMass and massAdd > maxMass then
                    massAdd = maxMass
                end
                self:SetProductionPerSecondMass(massAdd)

                energyAdd = 1000
                if energyNeed - energyIncome > 0 then
                    energyAdd = energyAdd + energyNeed - energyIncome
                end
                if maxEnergy and energyAdd > maxEnergy then
                    energyAdd = maxEnergy
                end
                self:SetProductionPerSecondEnergy(energyAdd)

                WaitSeconds(0.5)
            end
        end,
    },

    NotifyOfDroneDeath = function(self)
        if not self:IsDead() then
            self:ForkThread(self.CoreMonitor)
        end
    end,

    InitialSpawnDelay = function(self)
        WaitSeconds(2)
        self:ForkThread(self.CoreSpawn)
    end,

    CoreMonitor = function(self)
        self:OnProductionPaused()
        self.RotorRings01:SetTargetSpeed(0)
        self.RotorRings02:SetTargetSpeed(0)
        self.RotorRings03A:SetTargetSpeed(0)
        self.RotorRings03B:SetTargetSpeed(0)
        WaitSeconds(5)
        self.RotorRings01:SetTargetSpeed(202)
        self.RotorRings02:SetTargetSpeed(-270)
        self.RotorRings03A:SetTargetSpeed(405)
        self.RotorRings03B:SetTargetSpeed(67)
        WaitSeconds(1)
        self:ForkThread(self.CoreSpawn)
        WaitSeconds(2)
        self:OnProductionUnpaused()
    end,

    CoreSpawn = function(self)
        local platOrient = self:GetOrientation()
        local location = self:GetPosition('star')
        local StellarCore = CreateUnit('tskast315', self:GetArmy(), location[1], location[2], location[3], platOrient[1], platOrient[2], platOrient[3], platOrient[4], 'Land')
        table.insert(self.StellarCoreTable, StellarCore)
        StellarCore:AttachTo(self, 'star')
        StellarCore:SetParent(self, 'tskast402')
        StellarCore:SetCreator(self)
        self.Trash:Add(StellarCore)
    end,
}

TypeClass = TSKAST402

local CAirUnit = import('/lua/cybranunits.lua').CAirUnit
local CDFParticleCannonWeapon = import('/lua/cybranweapons.lua').CDFParticleCannonWeapon

TSKKAT301 = Class(CAirUnit) {
    ExhaustBones = { 'Exhaust', },
    ContrailBones = { 'Tip_001', 'Tip_009', },
    Weapons = {
        Laser = Class(CDFParticleCannonWeapon) {},
    },
    
    OnStopBeingBuilt = function(self,builder,layer)
        CAirUnit.OnStopBeingBuilt(self,builder,layer)
        self:SetMaintenanceConsumptionInactive()
        self:SetScriptBit('RULEUTC_StealthToggle', true)
        self:DisableUnitIntel('Cloak')
        self:RequestRefreshUI()
    end,

    OnLayerChange = function(self, new, old)
        CAirUnit.OnLayerChange(self, new, old)
        if new == 'Land' then
            self:EnableUnitIntel('Cloak') -- Включает стелс, когда самолет на земле
        else
            self:DisableUnitIntel('Cloak') -- Выключает стелс в воздухе
        end
    end,
}

TypeClass = TSKKAT301
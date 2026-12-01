-----------------------------------------------------------------------------
--	File	 : /mods/TSK/units/TSKKLT111/TSKKLT111_script.lua
--
--	Author(s): Eddy, EbolaSoup, Resin Smoker, Optimus Prime, Vissroid
--
--	Summary  : Cybran T2 Insurgent, Guerrilla Warfare Bot
--
--	Copyright © 2024 4DFAF, All rights reserved.
-----------------------------------------------------------------------------

--local CWalkingLandUnit = import('/lua/cybranunits.lua').CWalkingLandUnit

local CWalkingLandUnit = import('/lua/cybranunits.lua').CWalkingLandUnit
TerrainCamo_CWalkingLandUnit = import('/mods/TSK/_assets/BrewLAN/lua/CustomUnits/4D_TerrainCamo/4D_TerrainCamo.lua').TerrainCamo( CWalkingLandUnit )

local CDFLaserHeavyWeapon = import('/lua/cybranweapons.lua').CDFLaserHeavyWeapon
local EffectUtil = import('/lua/EffectUtilities.lua')

TSKKLT111 = Class(TerrainCamo_CWalkingLandUnit) {
	Weapons = {
		Twin_Lasers = Class(CDFLaserHeavyWeapon) {
		
			PlayFxMuzzleSequence = function(self, muzzle)
				-- Remove the Camo entity and cloaking
				if self.unit.TerrainCamoEntity then
					self.unit.TerrainCamoEntity:Destroy()
					self.unit.TerrainCamoEntity = nil
					if self.TerrainCamo_Unit_BP.Intel.Cloak then self.unit:DisableIntel('Cloak') end
					if self.TerrainCamo_Unit_BP.Intel.RadarStealth then self.unit:DisableIntel('RadarStealth') end
					self.unit:SetVizToFocusPlayer('Always')
					self.unit:SetVizToAllies('Always')
				end
				
				-- Fire the weapon
				CDFLaserHeavyWeapon.PlayFxMuzzleSequence(self)
			end,		
		},
	},
	
	
    IntelEffects = {
		{
			Bones = {
				'Torso',
			},
			Offset = {
				0,
				0,
				0,
			},
			Scale = 0.2,
			Type = 'Jammer01',
		},
    },
    	
	OnStopBeingBuilt = function(self,builder,layer)
		TerrainCamo_CWalkingLandUnit.OnStopBeingBuilt(self,builder,layer)
		self.CounterIntelState = true
		self:SetMaintenanceConsumptionActive()
	end,   
    
    OnIntelEnabled = function(self)
        TerrainCamo_CWalkingLandUnit.OnIntelEnabled(self)
        if self.IntelEffects and not self.CounterIntelState then
        	self.CounterIntelState = true
			self.IntelEffectsBag = {}
			self.CreateTerrainTypeEffects( self, self.IntelEffects, 'FXIdle',  self:GetCurrentLayer(), nil, self.IntelEffectsBag )
			self:SetMaintenanceConsumptionActive()
			self:RequestRefreshUI()
		end
    end,

    OnIntelDisabled = function(self)
        TerrainCamo_CWalkingLandUnit.OnIntelDisabled(self)
        if self.CounterIntelState then
        	self.CounterIntelState = false
        	EffectUtil.CleanupEffectBag(self,'IntelEffectsBag')
        	self:SetMaintenanceConsumptionInactive()
        	self:RequestRefreshUI()
        end
    end,    	
	
}
TypeClass = TSKKLT111
#****************************************************************************
#**
#**  File     :  /mods/SupCom3863/units/TSKAAT116/TSKAAT116_script.lua
#**  Author(s):  Dudekahedron
#**
#**  Summary  :  Aeon Flying EMP Jelly
#**
#**  Copyright © 2016 Dudekahedron
#****************************************************************************

-- local AConstructionUnit = import('/lua/aeonunits.lua').AConstructionUnit
local AAirUnit = import('/lua/aeonunits.lua').AAirUnit
-- local ADFLaserLightWeapon = import('/lua/aeonweapons.lua').ADFLaserLightWeapon
local util = import('/lua/utilities.lua')
local EffectUtil = import("/lua/effectutilities.lua")

TSKAAT116 = Class(AAirUnit) {
	
    StartBeingBuiltEffects = function(self, builder, layer)
        AAirUnit.StartBeingBuiltEffects(self, builder, layer)
    end,
	
    OnStopBeingBuilt = function(self,builder,layer)
       	AAirUnit.OnCreate(self,builder,layer)
    	self.Animation2 = CreateAnimator(self)
    	self.Trash:Add(self.Animation2)
    	self.Animation2:PlayAnim(self:GetBlueprint().Display.AnimationIdle,true):SetRate(0.25)
    end,
	
    OnKilled = function(self, instigator, type, overkillRatio)
        AAirUnit.OnKilled(self, instigator, type, overkillRatio)
    	self.Animation2:PlayAnim(self:GetBlueprint().Display.AnimationIdle,true):SetRate(0)
    end,

    --[[OnMotionVertEventChange = function(self,new,old)
    	AConstructionUnit.OnMotionVertEventChange(self,new,old)
		
		if ((new == 'Top' or new =='Up') and old =='Down') then
			self.Animation2:SetRate(0.25)

		elseif (new == 'Down') then
			self.Animation2:PlayAnim(self:GetBlueprint().Display.AnimationIdle,false):SetRate(0.25)

		elseif (new == 'Up') then
			self.Animation2:PlayAnim(self:GetBlueprint().Display.AnimationIdle,true):SetRate(0.25)

		end
	end,]]
	
    CreateBuildEffects = function(self, unitBeingBuilt, order)
        EffectUtil.CreateAeonConstructionUnitBuildingEffects(self, unitBeingBuilt, self.BuildEffectsBag)
    end,

    SetupBuildBones = function(self)
        AAirUnit.SetupBuildBones(self)
        local bp = self:GetBlueprint()
        self.BuildArmManipulator = CreateBuilderArmController(self, bp.General.BuildBones.YawBone or 0 , bp.General.BuildBones.PitchBone or 0, bp.General.BuildBones.AimBone or 0)
        -- self.BuildArmManipulator2 = CreateBuilderArmController(self, bp.General.BuildBones2.YawBone or 0 , bp.General.BuildBones2.PitchBone or 0, bp.General.BuildBones2.AimBone or 0)
        -- self.BuildArmManipulator:SetAimingArc(-180, 180, 360, -90, 90, 360)
        -- self.BuildArmManipulator2:SetAimingArc(-180, 180, 360, -90, 90, 360)
        self.BuildArmManipulator:SetPrecedence(5)
        -- self.BuildArmManipulator2:SetPrecedence(5)
        self.Trash:Add(self.BuildArmManipulator)
        -- self.Trash:Add(self.BuildArmManipulator2)
    end,
}

TypeClass = TSKAAT116
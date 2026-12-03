#****************************************************************************
#**
#**  File     :  /mods/TSK/units/TSKAST329/TSKAST329_Script.lua
#**  Author(s):  Dudekahedron
#**
#**  Summary  :  Aeon Experimental Hunter
#**
#**  Copyright © 2016 Dudekahedron, or something like that i guess
#****************************************************************************

local AHoverLandUnit = import('/lua/aeonunits.lua').AHoverLandUnit
local WeaponsFile = import ('/lua/aeonweapons.lua')
local ADFPhasonLaserDairy = WeaponsFile.ADFPhasonLaser
local SCUDeathWeapon = import('/lua/sim/defaultweapons.lua').SCUDeathWeapon
local EffectUtil = import('/lua/EffectUtilities.lua')
local AAAAutocannonQuantumWeapon = WeaponsFile.AAALightDisplacementAutocannonMissileWeapon

TSKAST329 = Class(AHoverLandUnit) {
    Weapons = {
        EyeWeapon = Class(ADFPhasonLaserDairy) {},
        TridentWeapon = Class(AAAAutocannonQuantumWeapon) {},
    },

    CreateBuildEffects = function( self, unitBeingBuilt, order )
        EffectUtil.CreateAeonCommanderBuildingEffects( self, unitBeingBuilt, self:GetBlueprint().General.BuildBones.BuildEffectBones, self.BuildEffectsBag )
    end,  

    OnCreate = function(self)
    	AHoverLandUnit.OnCreate(self)
    	self.Flap = CreateAnimator(self)
    	self.Trash:Add(self.Flap)
    	self.Flap:PlayAnim(self:GetBlueprint().Display.AnimationIdle,true):SetRate(0.25)
    	self.Spin1 = CreateRotator(self,'Orb1','x',nil,80,15,80)
    	self.Trash:Add(self.Spin1)
    	self.Spin2 = CreateRotator(self,'Orb2','y',nil,100,15,100)
    	self.Trash:Add(self.Spin2)
    	self.Spin3 = CreateRotator(self,'Orb3','z',nil,120,15,120)
    	self.Trash:Add(self.Spin2)
    	CreateAttachedEmitter(self,'TSKAST329',self:GetArmy(),'/effects/Emitters/seraphim_t3power_ambient_01_emit.bp'):OffsetEmitter(0,-1,0):ScaleEmitter(0.4)
    	
        CreateAttachedEmitter(self,'RightUpWing',self:GetArmy(),'/effects/Emitters/aeon_gate_01_emit.bp'):OffsetEmitter(0,-0.1,0):ScaleEmitter(0.2)
    	CreateAttachedEmitter(self,'RightDownWing',self:GetArmy(),'/effects/Emitters/aeon_gate_01_emit.bp'):OffsetEmitter(0,-0.1,0):ScaleEmitter(0.2)
    	CreateAttachedEmitter(self,'LeftUpWing',self:GetArmy(),'/effects/Emitters/aeon_gate_01_emit.bp'):OffsetEmitter(0,-0.1,0):ScaleEmitter(0.2)
    	CreateAttachedEmitter(self,'LeftDownWing',self:GetArmy(),'/effects/Emitters/aeon_gate_01_emit.bp'):OffsetEmitter(0,-0.1,0):ScaleEmitter(0.2)
    end,

    OnKilled = function(self, instigator, type, overkillRatio)
        AHoverLandUnit.OnKilled(self, instigator, type, overkillRatio)
        local wep = self:GetWeaponByLabel('EyeWeapon')
        local bp = wep:GetBlueprint()
        if bp.Audio.BeamStop then
            wep:PlaySound(bp.Audio.BeamStop)
        end
        if bp.Audio.BeamLoop and wep.Beams[1].Beam then
            wep.Beams[1].Beam:SetAmbientSound(nil, nil)
        end
        for k, v in wep.Beams do
            v.Beam:Disable()
        end     
    end,
}

TypeClass = TSKAAT304



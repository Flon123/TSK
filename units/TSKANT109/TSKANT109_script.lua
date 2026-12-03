#****************************************************************************
#**
#**  File     :  /cdimage/units/UAA0302/UAA0302_script.lua
#**  Author(s):  John Comes, David Tomandl
#**
#**  Summary  :  Aeon Spy Plane Script
#**
#**  Copyright � 2005 Gas Powered Games, Inc.  All rights reserved.
#****************************************************************************

local ASubUnit = import('/lua/aeonunits.lua').ASubUnit
local AANChronoTorpedoWeapon = import('/lua/aeonweapons.lua').AANChronoTorpedoWeapon
local EffectUtil = import('/lua/EffectUtilities.lua')
local util = import('/lua/utilities.lua')

UAA0302 = Class(ASubUnit) {
    Weapons = {
        Turret01 = Class(AANChronoTorpedoWeapon) {},
    },
### File pathing and special paramiters called ###########################

    ### Setsup parent call backs between drone and parent
    Parent = nil,

    SetParent = function(self, parent, droneName)
        self.Parent = parent
        self.Drone = droneName
    end,

    ### Thrust and exhaust effect pathing
    ExhaustLaunch = '/effects/emitters/missile_smoke_exhaust_02_emit.bp',
    BeamLaunch = '/effects/emitters/missile_exhaust_fire_beam_01_emit.bp',
    BeamCruise = '/effects/emitters/aeon_nuke_exhaust_beam_02_emit.bp',
    BeamTopspeed = '/effects/emitters/aeon_nuke_exhaust_beam_01_emit.bp',

##########################################################################

    OnCreate = function(self, builder, layer)
    ASubUnit.OnCreate(self,builder,layer)
        ### Are we dead?
        if not self:IsDead() then
 
            ### Start of launch special effects
            self:ForkThread(self.LaunchEffects)

            ### Global Varibles###
            self.BeamExhaustEffectsBag = {}
            self.LaunchExhaustEffectsBag = {}
            self.DroneMaxSpeed = 25
            self.DistanceToTarget = nil
            self.MyTarget = {}
        end
    end,

    LaunchEffects = function(self)
        ### Are we dead?
        if not self:IsDead() then

            ### Launch Sound effect
            self:PlayUnitSound('Launch')

            ### Makes the drone launch fast and strait
            self:SetSpeedMult(2.0)
   	    self:SetAccMult(1.0)
            self:SetTurnMult(0.0001)
	
            ### Attaches effects to drone during launch
#            table.insert(self.LaunchExhaustEffectsBag, CreateAttachedEmitter(self, 'Exhaust', self:GetArmy(), self.ExhaustLaunch):ScaleEmitter(0.5))
#            table.insert(self.LaunchExhaustEffectsBag, CreateBeamEmitterOnEntity(self, 'Exhaust', self:GetArmy(), self.BeamLaunch))

            ### Duration of launch
            WaitSeconds(1)

            ### Launch effect clean up
            if not self:IsDead() then
                EffectUtil.CleanupEffectBag(self,'LaunchExhaustEffectsBag')

                ### Resets the speed and turn rates after launch
                   self:SetSpeedMult(1.0)
   	           self:SetAccMult(0.8)
                   self:SetTurnMult(0.125)
                
                ### Sets cruise thrust effect after launch
#                table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'L_Pod', self:GetArmy(), self.BeamCruise))
#                table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'R_Pod', self:GetArmy(), self.BeamCruise))
#                table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'engine03', self:GetArmy(), self.BeamCruise))

                ### Heartbeat event to monitor the drones distance from the carrier, if the drone gets too far away it is recalled to the carrier
                self:HeartBeatDistanceCheck()
            end
        end
    end,

    HeartBeatDistanceCheck = function(self)
        ### Global variable setup
        self.AwayFromCarrier = false

        while self and not self:IsDead() and not self.Parent:IsDead() do
            WaitSeconds(2)
            if not self:IsDead() and not self.Parent:IsDead() then 
                local dronePos = self:GetPosition()
                local parentPos = self.Parent:GetPosition()
                local distance = VDist2(dronePos[1], dronePos[3], parentPos[1], parentPos[3])
                if distance > 155 and self.AwayFromCarrier == false then
                    ### Disables weapons and returns drone to carrier if the drone is past a range of **65***
                    for i = 1, self:GetWeaponCount() do 
                        local wep = self:GetWeapon(i)
                        IssueStop({self}) 
                        IssueClearCommands({self}) 
                        wep:SetWeaponEnabled(false) 
                        wep:AimManipulatorSetEnabled(false)
                    end 
                    self.AwayFromCarrier = true
                    self:ForkThread(self.GuardCarrier)

                elseif distance <= 40 and self.AwayFromCarrier == true then
                    ### Enables weapons if the drone is in range of the carrier, allowing drone to engage a targets of opportunity
                    for i = 1, self:GetWeaponCount() do 
                        local wep = self:GetWeapon(i) 
                        wep:SetWeaponEnabled(true) 
                        wep:AimManipulatorSetEnabled(true)
                    end 
                    self.AwayFromCarrier = false

                    ### Resets the speed and turn rates upon returning to the carrier
                    self:SetSpeedMult(1.0)
   	            self:SetAccMult(0.8)
                    self:SetTurnMult(0.125)
                end
            end
        end
    end,

    OnMotionHorzEventChange = function(self, new, old)
        ### Should the drone stop flying it will automaticly be re-assigned to guard the carrier
        if not self:IsDead() and new == 'Stopped' and not self.Parent:IsDead() then
            ### Clears the current drone commands if any and forces the drone to guard the carrier          
            self:ForkThread(self.GuardCarrier)
            if self.BeamExhaustEffectsBag then
                ### Engine effect clean up
                EffectUtil.CleanupEffectBag(self,'BeamExhaustEffectsBag')
            end

        elseif not self:IsDead() and new == 'Stopping' and not self.Parent:IsDead() then
            ### Clears the current drone commands if any and forces the drone to guard the carrier           
            self:ForkThread(self.GuardCarrier)
            if self.BeamExhaustEffectsBag then
                ### Engine effect clean up
                EffectUtil.CleanupEffectBag(self,'BeamExhaustEffectsBag')
            end

        ###Enables cruise mode only if the drone has no target
        elseif new == 'Cruise' and not self:IsDead() and not self:GetTargetEntity() then
            if self.BeamExhaustEffectsBag then
                ### Engine effect clean up
                EffectUtil.CleanupEffectBag(self,'BeamExhaustEffectsBag')
            end
#                table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'L_Pod', self:GetArmy(), self.BeamCruise))
#                table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'R_Pod', self:GetArmy(), self.BeamCruise))
#                table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'engine03', self:GetArmy(), self.BeamCruise))
        end                
        ASubUnit.OnMotionHorzEventChange(self, new, old)
    end,

    OnMotionTurnEventChange = function(self, newEvent, oldEvent)
        if not self:IsDead() then
            if newEvent == 'SharpTurn' then
                if self.BeamExhaustEffectsBag then
                    ### Engine effect clean up
                    EffectUtil.CleanupEffectBag(self,'BeamExhaustEffectsBag')
                end
#                table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'L_Pod', self:GetArmy(), self.BeamCruise))
#                table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'R_Pod', self:GetArmy(), self.BeamCruise))
#                table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'engine03', self:GetArmy(), self.BeamCruise))
                if self:GetTargetEntity() and not self.OnWeaponFired then
                end
            end
        end
        ASubUnit.OnMotionTurnEventChange(self, newEvent, oldEvent)
    end,


    GuardCarrier = function(self)
        if not self:IsDead() and not self.Parent:IsDead() then
            ### Tells the drone to guard the carrier 
            IssueClearCommands(self)
            IssueGuard({self}, self.Parent)
            if self.BeamExhaustEffectsBag then
                ### Engine effect clean up
                EffectUtil.CleanupEffectBag(self,'BeamExhaustEffectsBag')
            end
            ### Increase all multi's to get back and guard the carrier quickly
            self:SetSpeedMult(1.0)
   	    self:SetAccMult(0.8)
            self:SetTurnMult(0.125)
#            table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'L_Pod', self:GetArmy(), self.BeamCruise))
#            table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'R_Pod', self:GetArmy(), self.BeamCruise))
#            table.insert(self.BeamExhaustEffectsBag, CreateBeamEmitterOnEntity( self, 'engine03', self:GetArmy(), self.BeamCruise))
        end
    end,



    OnKilled = function(self, instigator, type, overkillRatio)
        ### Disables weapons
        self:SetWeaponEnabledByLabel('Torp', false)

        ### Clears the current drone commands if any 
        IssueClearCommands(self)

        ### Engine effects clean up
        EffectUtil.CleanupEffectBag(self,'BeamExhaustEffectsBag')

        ### Notifies parent of drone death and clears the offending drone from the parents table
        if not self.Parent:IsDead() then
            self.Parent:NotifyOfSubDroneDeath(self.Drone)
            table.removeByValue(self.Parent.DroneTable, self)
            self.Parent = nil
        end 

        ### Final command to finish off the drones death event
        ASubUnit.OnKilled(self, instigator, type, overkillRatio)
    end,

}
TypeClass = TSKANT109
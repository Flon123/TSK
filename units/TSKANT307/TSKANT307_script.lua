#****************************************************************************
#**
#**  File     :  /cdimage/units/uas0203/uas0203_script.lua
#**  Author(s):  John Comes, Jessica St. Croix
#**
#**  Summary  :  Aeon Attack Sub Script
#**
#**  Copyright � 2005 Gas Powered Games, Inc.  All rights reserved.
#****************************************************************************

local ASubUnit = import('/lua/aeonunits.lua').ASubUnit
local AANChronoTorpedoWeapon = import('/lua/aeonweapons.lua').AANChronoTorpedoWeapon

UAS0203 = Class(ASubUnit) {
    DeathThreadDestructionWaitTime = 0,
    
    OnStopBeingBuilt = function(self,builder,layer)
    ASubUnit.OnStopBeingBuilt(self,builder,layer)
        if layer == 'Water' then
            ChangeState( self, self.OpenState )
        else
            ChangeState( self, self.ClosedState )
        end
    ### Initializes Drone spawn sequence and radar jammer energy useage
#    LOG('*WE ARE CHECKING THE LAYER OF THE SUB NOW')
    self:ForkThread(self.CheckLayer)
    self:ForkThread(self.SubDroneSpawn)
    self:RequestRefreshUI()
    self.UnitComplete = true

    ### Global Varibles###
    self.HitsTaken = 0
    self.DmgTotal = 0
    self.Side = 0
    self.TargetElevation = nil
    self.DroneTable = {}
    self.EffectsBag = {}

end,

OnLayerChange = function( self, new, old )
        ASubUnit.OnLayerChange(self, new, old)
        if new == 'Water' then
            ChangeState( self, self.OpenState )
        elseif new == 'Sub' then
            ChangeState( self, self.ClosedState )
        end
    end,
    
    OpenState = State() {
        Main = function(self)
            if not self.CannonAnim then
                self.CannonAnim = CreateAnimator(self)
                self.Trash:Add(self.CannonAnim)
            end
            local bp = self:GetBlueprint()
            self.CannonAnim:PlayAnim(bp.Display.CannonOpenAnimation)
            self.CannonAnim:SetRate(bp.Display.CannonOpenRate or 1)
            WaitFor(self.CannonAnim)
        end,
    },
    
    ClosedState = State() {
        Main = function(self)
            if self.CannonAnim then
                local bp = self:GetBlueprint()
                self.CannonAnim:SetRate( -1 * ( bp.Display.CannonOpenRate or 1 ) )
                WaitFor(self.CannonAnim)
            end
        end,
    },
    


InitialDroneSpawn = function(self)
    ### spawning a number of drones times equal to the number preset by numcreate
#    LOG('*SPAWNING FIRST SET OF DRONES')
    local numcreate = 4

    ### Randomly determines which launch bay will be the first to spawn a drone
    self.Side = Random(1,2) 

    ### Short delay after the carrier has been built
    WaitSeconds(2)

    ### Are we dead yet, if not spawn drones
    if not self:IsDead() then
        for i = 0, (numcreate -1) do
            if not self:IsDead() then 
                self:ForkThread(self.SpawnDrone) 
                ### Short delay between spawns to spread them out
                WaitSeconds(1)
            end
        end
    end
end,
SubDroneSpawn = function(self)
    ### spawning a number of drones times equal to the number preset by numcreate
#    LOG('*SPAWNING FIRST SET OF SUB DRONES')
    local numcreate = 10

    ### Randomly determines which launch bay will be the first to spawn a drone
    self.Side = Random(1,2) 

    ### Short delay after the carrier has been built
    WaitSeconds(2)

    ### Are we dead yet, if not spawn drones
    if not self:IsDead() then
        for i = 0, (numcreate -1) do
            if not self:IsDead() then 
                self:ForkThread(self.SpawnSubDrone) 
                ### Short delay between spawns to spread them out
                WaitSeconds(2)
            end
        end
    end
end,

SpawnDrone = function(self)
    ### Small respawn delay so the drones are not instantly respawned after death
#    LOG('*RESPAWNING LOST DRONES')
    WaitSeconds(1)

    ### Only respawns the drones if the parent unit is not dead
    if not self:IsDead() then 

        ### Sets up local Variables used and spawns a drone at the parents location 
        local myOrientation = self:GetOrientation()
      
        if self.Side == 1 then
            ### Gets the current position of the carrier launch bay in the game world
            local location = self:GetPosition('Drone_Launch01')

            ### Creates our drone in the left launch bay and directs the unit to face the same direction as its parent unit
            local drone = CreateUnit('TSKAAT205', self:GetArmy(), location[1], location[2], location[3], myOrientation[1], myOrientation[2], myOrientation[3], myOrientation[4], 'Air') 

            ### Adds the newly created drone to the parent carriers drone table
            table.insert (self.DroneTable, drone)

            ### Sets the Carrier unit as the drones parent
            drone:SetParent(self, 'TSKANT307')
            drone:SetCreator(self)  

            ### Issues the guard command
            IssueClearCommands({drone})
            IssueGuard({drone}, self)

            ### Flips from the left to the right self.Side after a drone has been spawned
            self.Side = 2

            ###Drone clean up scripts
            self.Trash:Add(drone)

        elseif self.Side == 2 then
            ### Gets the current position of the carrier launch bay in the game world
            local location = self:GetPosition('Drone_Launch02')

            ### Creates our drone in the right launch bay and directs the unit to face the same direction as its parent unit
            local drone = CreateUnit('TSKAAT205', self:GetArmy(), location[1], location[2], location[3], myOrientation[1], myOrientation[2], myOrientation[3], myOrientation[4], 'Air') 

            ### Adds the newly created drone to the parent carriers drone table
            table.insert (self.DroneTable, drone)

            ### Sets the Carrier unit as the drones parent
            drone:SetParent(self, 'TSKANT307')
            drone:SetCreator(self)

            ### Issues the guard command
            IssueClearCommands({drone})
            IssueGuard({drone}, self)

            ### Flips from the right to the left self.Side after a drone has been spawned
            self.Side = 3

            ###Drone clean up scripts
            self.Trash:Add(drone)
            
        elseif self.Side == 3 then
            ### Gets the current position of the carrier launch bay in the game world
            local location = self:GetPosition('Drone_Launch03')

            ### Creates our drone in the right launch bay and directs the unit to face the same direction as its parent unit
            local drone = CreateUnit('TSKAAT205', self:GetArmy(), location[1], location[2], location[3], myOrientation[1], myOrientation[2], myOrientation[3], myOrientation[4], 'Air') 

            ### Adds the newly created drone to the parent carriers drone table
            table.insert (self.DroneTable, drone)

            ### Sets the Carrier unit as the drones parent
            drone:SetParent(self, 'TSKANT307')
            drone:SetCreator(self)

            ### Issues the guard command
            IssueClearCommands({drone})
            IssueGuard({drone}, self)

            ### Flips from the right to the left self.Side after a drone has been spawned
            self.Side = 4

            ###Drone clean up scripts
            self.Trash:Add(drone)
            
        elseif self.Side == 4 then
            ### Gets the current position of the carrier launch bay in the game world
            local location = self:GetPosition('Drone_Launch04')

            ### Creates our drone in the right launch bay and directs the unit to face the same direction as its parent unit
            local drone = CreateUnit('TSKAAT205', self:GetArmy(), location[1], location[2], location[3], myOrientation[1], myOrientation[2], myOrientation[3], myOrientation[4], 'Air') 

            ### Adds the newly created drone to the parent carriers drone table
            table.insert (self.DroneTable, drone)

            ### Sets the Carrier unit as the drones parent
            drone:SetParent(self, 'TSKANT307')
            drone:SetCreator(self)

            ### Issues the guard command
            IssueClearCommands({drone})
            IssueGuard({drone}, self)

            ### Flips from the right to the left self.Side after a drone has been spawned
            self.Side = 1

            ###Drone clean up scripts
            self.Trash:Add(drone)
        end
    end
end,

SpawnSubDrone = function(self)
    ### Small respawn delay so the drones are not instantly respawned after death
#    LOG('*RESPAWNING LOST DRONES')
    WaitSeconds(1)

    ### Only respawns the drones if the parent unit is not dead
    if not self:IsDead() then 

        ### Sets up local Variables used and spawns a drone at the parents location 
        local myOrientation = self:GetOrientation()
      
        if self.Side == 1 then
            ### Gets the current position of the carrier launch bay in the game world
            local location = self:GetPosition('Drone_Launch05')

            ### Creates our drone in the left launch bay and directs the unit to face the same direction as its parent unit
            local drone = CreateUnit('TSKANT109', self:GetArmy(), location[1], location[2], location[3], myOrientation[1], myOrientation[2], myOrientation[3], myOrientation[4], 'Sub') 

            ### Adds the newly created drone to the parent carriers drone table
            table.insert (self.DroneTable, drone)

            ### Sets the Carrier unit as the drones parent
            drone:SetParent(self, 'TSKANT307')
            drone:SetCreator(self)  

            ### Issues the guard command
            IssueClearCommands({drone})
            IssueGuard({drone}, self)

            ### Flips from the left to the right self.Side after a drone has been spawned
            self.Side = 2

            ###Drone clean up scripts
            self.Trash:Add(drone)

        elseif self.Side == 2 then
            ### Gets the current position of the carrier launch bay in the game world
            local location = self:GetPosition('Drone_Launch05')

            ### Creates our drone in the right launch bay and directs the unit to face the same direction as its parent unit
            local drone = CreateUnit('TSKANT109', self:GetArmy(), location[1], location[2], location[3], myOrientation[1], myOrientation[2], myOrientation[3], myOrientation[4], 'Sub') 

            ### Adds the newly created drone to the parent carriers drone table
            table.insert (self.DroneTable, drone)

            ### Sets the Carrier unit as the drones parent
            drone:SetParent(self, 'TSKANT307')
            drone:SetCreator(self)

            ### Issues the guard command
            IssueClearCommands({drone})
            IssueGuard({drone}, self)

            ### Flips from the right to the left self.Side after a drone has been spawned
            self.Side = 1

            ###Drone clean up scripts
            self.Trash:Add(drone)
        end
    end
end,


NotifyOfDroneDeath = function(self) 
    ### Only respawns the drones if the parent unit is not dead 
    if not self:IsDead() then
        local mass = self:GetAIBrain():GetEconomyStored('Mass')
        local energy = self:GetAIBrain():GetEconomyStored('Energy')

        ### Check to see if the player has enough mass / energy
        ### And that the production is enabled.
        if self:GetScriptBit('RULEUTC_ProductionToggle') == false and mass >= 50 and energy >= 100 then 

            ###Remove the resources and spawn a single drone
            self:GetAIBrain():TakeResource('Mass',10) 
            self:GetAIBrain():TakeResource('Energy',100)
            self:ForkThread(self.CheckLayerAgain) 

        else
            ### If the above conditions are not met the carrier will wait a short time and try again
#            self:ForkThread(self.EconomyWait)
        end
    end    
end,

NotifyOfSubDroneDeath = function(self) 
    ### Only respawns the drones if the parent unit is not dead 
    if not self:IsDead() then
        local mass = self:GetAIBrain():GetEconomyStored('Mass')
        local energy = self:GetAIBrain():GetEconomyStored('Energy')

        ### Check to see if the player has enough mass / energy
        ### And that the production is enabled.
        if self:GetScriptBit('RULEUTC_ProductionToggle') == false and mass >= 50 and energy >= 100 then 

            ###Remove the resources and spawn a single drone
            self:GetAIBrain():TakeResource('Mass',10) 
            self:GetAIBrain():TakeResource('Energy',100)
            self:ForkThread(self.SpawnSubDrone) 

        else
            ### If the above conditions are not met the carrier will wait a short time and try again
            self:ForkThread(self.EconomyWaitSub)
        end
    end    
end,
EconomyWait = function(self)
    if not self:IsDead() then
    WaitSeconds(4)
        if not self:IsDead() then
            self:ForkThread(self.NotifyOfDroneDeath)
        end
    end
end,
EconomyWaitSub = function(self)
    if not self:IsDead() then
    WaitSeconds(4)
        if not self:IsDead() then
            self:ForkThread(self.NotifyOfSubDroneDeath)
        end
    end
end,
WaitDroneSpawn = function(self)
    if not self:IsDead() then
    WaitSeconds(4)
        if not self:IsDead() then
#        	LOG('*SUB IS UNDERWATER RUNNING CHECK AGAIN')
            self:ForkThread(self.CheckLayer)
        end
    end
end,

CheckLayer = function(self,builder,layer)
#	LOG('*WE ARE CHECKING THE LAYER OF THE SUB NOW')
	local layer = self:GetCurrentLayer()
   		 if(layer == 'Sub') then
   		 self:ForkThread(self.WaitDroneSpawn)
    elseif (layer == 'Water') then
   		 self:ForkThread(self.InitialDroneSpawn)
    end
end,

CheckLayerAgain = function(self,builder,layer)
#	LOG('*WE ARE CHECKING THE LAYER OF THE SUB AGAIN')
	local layer = self:GetCurrentLayer()
   		 if(layer == 'Sub') then
   		 self:ForkThread(self.EconomyWait)
    elseif (layer == 'Water') then
   		 self:ForkThread(self.SpawnDrone)
    end
end,

OnDamage = function(self, instigator, amount, vector, damagetype) 
    ### Check to make sure that the carrier isn't already dead and what just damaged it is a unit we can attack
    if self:IsDead() == false and IsUnit(instigator) then 

        ### Update of global Variables 

        self.HitsTaken = self.HitsTaken + 1 
        self.DmgTotal = self.DmgTotal + amount 

        ### Attack trigger command 
        if self.DmgTotal >= 500 or self.HitsTaken >= 10 then
 
            ###Issues the retaliation command to each of the drones on the carriers table 
            if table.getn({self.DroneTable}) > 0 then
                for k, v in self.DroneTable do 
                    IssueClearCommands({self.DroneTable[k]})
                    IssueAttack({self.DroneTable[k]}, instigator)
                end 
            end 

            ### Reset of global Variables 
            self.HitsTaken = 0 
            self.DmgTotal = 0 

        end
    end 
ASubUnit.OnDamage(self, instigator, amount, vector, damagetype) 
end,

OnKilled = function(self, instigator, type, overkillRatio)
    ### Small bit of table manipulation to sort thru all of the avalible drones and remove them after the carrier is dead
    if table.getn({self.DroneTable}) > 0 then
        for k, v in self.DroneTable do 
            IssueClearCommands({self.DroneTable[k]}) 
            IssueKillSelf({self.DroneTable[k]})
        end 
    end

 
    ### Final command to finish off the carriers death event
    ASubUnit.OnKilled(self, instigator, type, overkillRatio)
end,
}

TypeClass = TSKANT307
#**************************************************************************** 
#** 
#**  File     :  URA0405_script.lua 
#**  Author   :  Resin_Smoker, Optimus Prime 
#**  
#**  Summary  :  Cybran Retribution Mark II, Airborne Drone Carrier 
#** 
#**  Special Thanks to :  ChirmayaWrongEmail, Eni, Neruz, Goom, Gilbot-X, Sorian
#**
#**  Copyright � 2009, 4th Dimension
#**************************************************************************** 

#### Localy imported files #### 
local CAirUnit = import('/lua/cybranunits.lua').CAirUnit 
local util = import('/lua/utilities.lua')
local fxutil = import('/lua/effectutilities.lua')
local Buff = import('/lua/sim/buff.lua')

#### Weapon local files #### 
local CDFElectronBolterWeapon = import('/lua/cybranweapons.lua').CDFElectronBolterWeapon 
local CAAMissileNaniteWeapon = import('/lua/cybranweapons.lua').CAAMissileNaniteWeapon
local DroneWeapon  = import('/lua/cybranweapons.lua').CIFMissileLoaTacticalWeapon

local function SameTargets(a, b)
    if not a or not b or table.getn(a) ~= table.getn(b) then
        return false
    end
    for i = 1, table.getn(a) do
        if a[i] ~= b[i] then
            return false
        end
    end
    return true
end

TSKKAT305 = Class(CAirUnit) {

    Weapons = { 
        DualCannon_L = Class(CDFElectronBolterWeapon) {}, 
        DualCannon_R = Class(CDFElectronBolterWeapon) {},
        Missile_Turret = Class(CAAMissileNaniteWeapon) {}, 
        Launchbay_01 = Class(DroneWeapon) {},
        Launchbay_02 = Class(DroneWeapon) {}, 
        Launchbay_03 = Class(DroneWeapon) {},
        Launchbay_04 = Class(DroneWeapon) {},
        Launchbay_05 = Class(DroneWeapon) {},
        Launchbay_06 = Class(DroneWeapon) {},
        Launchbay_07 = Class(DroneWeapon) {},
        Launchbay_08 = Class(DroneWeapon) {},                                                      
    }, 
                                           
OnStopBeingBuilt = function(self,builder,layer) 
    CAirUnit.OnStopBeingBuilt(self,builder,layer)    
    ### landing animations   
    self.AnimManip = CreateAnimator(self)
    self.Trash:Add(self.AnimManip)

        
    ### Drone Globals
    self.ActiveBay = 0 
    self.DroneTable = {}
    self.PendingDroneSpawns = 0
    self.DronePatrolRadius = 26
    self.PatrolAnchor = nil
    self.CurrentDroneTargets = nil
    
    ### spawning a number of drones times equal to the number preset by numcreate 
    self.Numcreate = 8     

    ### Globals used for target assists and counter attacks
    self.CurrentTarget = nil 
    self.OldTarget = nil 
    self.MyAttacker = nil
    self.Retaliation = false 
    
    ### Globals used for Drone spawn
    self.UnitComplete = true 
    self.Army = self:GetArmy()
    self.InitialSpawn = true
    
    ### Дроны строятся родной кнопкой Build Tactical: движок сам тратит
    ### ресурсы и показывает прогресс, как у тактического силоса.
    self:ForkThread(self.InitialDroneSpawn)
end, 

InitialDroneSpawn = function(self)
    self.ActiveBay = Random(1, 8)
    WaitSeconds(1)
    self:ForkThread(self.DroneCheckHeartBeat)
end,

LaunchBays = { 
            'Launchbay_01','Launchbay_02','Launchbay_03','Launchbay_04', 
            'Launchbay_05','Launchbay_06','Launchbay_07','Launchbay_08', 
             },  

### Родная постройка силоса: движок списывает ресурсы из Economy снаряда
### и сам рисует прогресс кнопки Build Tactical.
OnSiloBuildStart = function(self, weapon)
    CAirUnit.OnSiloBuildStart(self, weapon)
    LOG('TSKKAT305: native drone build started')
end,

OnSiloBuildEnd = function(self, weapon)
    CAirUnit.OnSiloBuildEnd(self, weapon)
    LOG('TSKKAT305: native drone build finished')
    self:ForkThread(self.SpawnDroneFromBuild)
end,

### Счётчик силоса всегда равен числу живых/выпускаемых дронов.
SyncDroneAmmo = function(self)
    if not self.DroneTable then
        return
    end
    local target = table.getn(self.DroneTable) + (self.PendingDroneSpawns or 0)
    local limit = self.Numcreate or 8
    if target > limit then
        target = limit
    elseif target < 0 then
        target = 0
    end

    local current = self:GetTacticalSiloAmmoCount() or 0
    local guard = 0
    while current < target and guard < 64 do
        self:GiveTacticalSiloAmmo(1)
        current = current + 1
        guard = guard + 1
    end
    while current > target and guard < 64 do
        self:RemoveTacticalSiloAmmo(1)
        current = current - 1
        guard = guard + 1
    end
end,

SpawnDroneFromBuild = function(self)
    WaitTicks(1)
    if self:IsDead() then
        return
    end
    local count = table.getn(self.DroneTable) + (self.PendingDroneSpawns or 0)
    if count >= (self.Numcreate or 8) then
        self:SyncDroneAmmo()
        return
    end
    if (self:GetTacticalSiloAmmoCount() or 0) < 1 then
        self:GiveTacticalSiloAmmo(1)
    end
    self:SpawnDrone()
    self:SyncDroneAmmo()
end,

GiveDronePatrol = function(self, drone)
    if not drone or drone:IsDead() then
        return
    end
    local pos = self:GetPosition()
    local idx = table.getn(self.DroneTable)
    local radius = self.DronePatrolRadius or 26
    IssueClearCommands({drone})
    for j = 0, 3 do
        local ang = (idx / 8) * 2 * math.pi + j * math.pi / 2
        IssuePatrol({drone}, {
            pos[1] + math.cos(ang) * radius,
            pos[2] + 2 + math.mod(j, 2) * 3,
            pos[3] + math.sin(ang) * radius,
        })
    end
end,

### Все враги в радиусе видимости носителя, ближайшие первыми
FindDroneTargets = function(self)
    local pos = self:GetPosition()
    local radius = self:GetBlueprint().Intel.VisionRadius or 60
    local found = self:GetAIBrain():GetUnitsAroundPoint(categories.ALLUNITS, pos, radius, 'Enemy') or {}
    local sorted = {}
    for _, unit in found do
        if unit and not unit:IsDead() and unit.GetPosition then
            local ubp = unit:GetBlueprint()
            if ubp then
                local untargetable = false
                for _, cat in (ubp.Categories or {}) do
                    if cat == 'UNTARGETABLE' then
                        untargetable = true
                        break
                    end
                end
                if not untargetable then
                    local upos = unit:GetPosition()
                    table.insert(sorted, {
                        unit = unit,
                        dist = VDist2(pos[1], pos[3], upos[1], upos[3]),
                    })
                end
            end
        end
    end
    table.sort(sorted, function(a, b) return a.dist < b.dist end)
    local result = {}
    for i = 1, table.getn(sorted) do
        result[i] = sorted[i].unit
    end
    return result
end,

### Приоритет - атаковавший носитель, затем ближайшие враги; иначе патруль
UpdateDroneControl = function(self)
    local drones = {}
    for k, drone in self.DroneTable do
        if drone and not drone:IsDead() then
            table.insert(drones, drone)
        else
            self.DroneTable[k] = nil
            self:SyncDroneAmmo()
        end
    end
    self:SyncDroneAmmo()
    if table.getn(drones) == 0 then
        return
    end

    local targets = self:FindDroneTargets()
    if self.MyAttacker and not self.MyAttacker:IsDead() and self:GetDistanceToAttacker() <= 30 then
        local already = false
        for _, t in targets do
            if t == self.MyAttacker then
                already = true
            end
        end
        if not already then
            table.insert(targets, 1, self.MyAttacker)
        end
    end

    if table.getn(targets) > 0 then
        if not SameTargets(self.CurrentDroneTargets, targets) then
            self.CurrentDroneTargets = targets
            self.PatrolAnchor = nil
            local count = table.getn(targets)
            for i, drone in drones do
                IssueClearCommands({drone})
                IssueAttack({drone}, targets[math.mod(i - 1, count) + 1])
            end
        end
        return
    end

    self.CurrentDroneTargets = nil
    local pos = self:GetPosition()
    if not self.PatrolAnchor or VDist2(pos[1], pos[3], self.PatrolAnchor[1], self.PatrolAnchor[3]) > 12 then
        self.PatrolAnchor = {pos[1], pos[2], pos[3]}
        for _, drone in drones do
            self:GiveDronePatrol(drone)
        end
    end
end,

SpawnDrone = function(self)
    ### Only fires the drones if the parent unit is not dead 
    if not self:IsDead() and (self.PendingDroneSpawns or 0) < (self.Numcreate or 8) then
        self.PendingDroneSpawns = (self.PendingDroneSpawns or 0) + 1

        ### Оружие counted-projectile не выстрелит с пустым силосом
        if (self:GetTacticalSiloAmmoCount() or 0) < 1 then
            self:GiveTacticalSiloAmmo(1)
        end

        ### Fires the drone out of the specific launch bay
        self:GetWeaponByLabel(self.LaunchBays[self.ActiveBay]):FireWeapon()
                              
        ### changes to next launch bay in sequence 
        if self.ActiveBay >= 8 then
            self.ActiveBay = 1
        else
            self.ActiveBay = self.ActiveBay + 1
        end       
        self:SyncDroneAmmo()
    end 
end, 

### Дрон погиб: счётчик силоса обновится в SyncDroneAmmo
OnDroneLost = function(self)
    self:SyncDroneAmmo()
end,

DroneCheckHeartBeat = function(self)
    while not self:IsDead() do
        ### Счётчик 0/8 ... 8/8 всегда соответствует живым дронам
        self:SyncDroneAmmo()

        ### Дроны сами патрулируют и атакуют врагов в зоне видимости носителя
        self:UpdateDroneControl()
        WaitSeconds(1)
    end
end,


GetDistanceToAttacker = function(self)
    local tpos = self.MyAttacker:GetPosition() 
    local mpos = self:GetPosition()
    local dist = VDist2(mpos[1], mpos[3], tpos[1], tpos[3])
    return dist
end,

ReceiveKills = function(self, unitKills, massKilled, killedNumber)
    if not self:IsDead() then
		CAirUnit.OnKilledUnit(self, unitKills, massKilled)
    end   
end,


OnDamage = function(self, instigator, amount, vector, damagetype) 
    ### Check to make sure that the carrier isnt already dead and what just damaged it is a unit we can attack
    if self:IsDead() == false and damagetype == 'Normal' and self.MyAttacker == nil then 
        ### only attack if retaliation not already active
        if IsUnit(instigator) then
            self.MyAttacker = instigator
        end
    end 
    CAirUnit.OnDamage(self, instigator, amount, vector, damagetype) 
end,

    ExhaustBones = {'engine_exhaust01','engine_exhaust02',},         
    BeamExhaustCruise = '/effects/emitters/missile_exhaust_fire_beam_03_emit.bp',
    BeamExhaustIdle = '/effects/emitters/gunship_thruster_beam_01_emit.bp',

OnMotionVertEventChange = function(self, new, old)
    CAirUnit.OnMotionVertEventChange(self, new, old)

    if ((new == 'Top' or new == 'Up') and old == 'Down') then
        self.AnimManip:SetRate(-0.1)
    elseif (new == 'Down') then
        self.AnimManip:PlayAnim(self:GetBlueprint().Display.AnimationLand, false):SetRate(0.5)
    elseif (new == 'Up') then
        self.AnimManip:PlayAnim(self:GetBlueprint().Display.AnimationLand, false):SetRate(-0.1)
    end
end,

OnMotionHorzEventChange = function(self, new, old )
    CAirUnit.OnMotionHorzEventChange(self, new, old)
	
    if self.ThrustExhaustTT1 == nil then 
        if self.MovementAmbientExhaustEffectsBag then
            fxutil.CleanupEffectBag(self,'MovementAmbientExhaustEffectsBag')
        else
            self.MovementAmbientExhaustEffectsBag = {}
        end
        self.ThrustExhaustTT1 = self:ForkThread(self.MovementAmbientExhaustThread)
    end
		
    if new == 'Stopped' and self.ThrustExhaustTT1 ~= nil then
        KillThread(self.ThrustExhaustTT1)
        fxutil.CleanupEffectBag(self,'MovementAmbientExhaustEffectsBag')
        self.ThrustExhaustTT1 = nil
    end		 
end,

MovementAmbientExhaustBones = {
    'left_effects_front',
    'left_effects_mid_1',
    'left_effects_mid_2',
    'left_effects_rear',
    'right_effects_front',
    'right_effects_mid_1',
    'right_effects_mid_2',
    'right_effects_rear',		
},

MovementAmbientExhaustThread = function(self)
    while not self:IsDead() do
        local ExhaustEffects = {
            '/effects/emitters/dirty_exhaust_smoke_01_emit.bp',
            '/effects/emitters/dirty_exhaust_sparks_01_emit.bp',			
        }
        local ExhaustBeam = '/effects/emitters/missile_exhaust_fire_beam_03_emit.bp'	
			
        for kE, vE in ExhaustEffects do
            for kB, vB in self.MovementAmbientExhaustBones do
                table.insert( self.MovementAmbientExhaustEffectsBag, CreateAttachedEmitter(self, vB, self.Army, vE ))
                table.insert( self.MovementAmbientExhaustEffectsBag, CreateBeamEmitterOnEntity( self, vB, self.Army, ExhaustBeam ))
            end
        end
			
        WaitSeconds(2)
        fxutil.CleanupEffectBag(self,'MovementAmbientExhaustEffectsBag')
							
        WaitSeconds(util.GetRandomFloat(1,7))
    end	
end,

OnKilled = function(self, instigator, type, overkillRatio) 
    ### Disables weapons after death 
    self:SetWeaponEnabledByLabel('DualCannon_L', false) 
    self:SetWeaponEnabledByLabel('DualCannon_R', false) 
    self:SetWeaponEnabledByLabel('Missile_Turret', false) 
  
    ### Small bit of table manipulation to sort thru all of the avalible drones and remove them after the carrier is dead 
    if table.getn(self.DroneTable) > 0 then 
        for k, v in self.DroneTable do 
            IssueClearCommands({self.DroneTable[k]}) 
            IssueKillSelf({self.DroneTable[k]}) 
        end 
    end 

    ### Final command to finish off the carriers death event 
    CAirUnit.OnKilled(self, instigator, type, overkillRatio) 
end, 


#########################################################################################################
#																										#
#	Code copied from Unit.lua, Unit was unable to call this despite being of unit class type?	        #
#																										#
#                                                                                                       #
#########################################################################################################

    AddKills = function(self, numKills)
        #Add the kills, then check veterancy junk.
        local unitKills = self:GetStat('KILLS', 0).Value + numKills
        self:SetStat('KILLS', unitKills)
    end,

} 
TypeClass = TSKKAT305
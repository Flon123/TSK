#
# Cybran Drone spawning projectile
#
local CElectronBolterProjectile = import('/lua/cybranprojectiles.lua').CElectronBolterProjectile
TSKKAPJ01 = Class(CElectronBolterProjectile) {

    OnCreate = function(self)
        CElectronBolterProjectile.OnCreate(self)
        self:ForkThread(self.SpawnDrone) 
    end,
    
	SpawnDrone = function(self)  
        if not self:BeenDestroyed() and self:GetLauncher() then 
    
            ### Sets up local variables used and spawns a drone at the projectiles location 
            local launcher = self:GetLauncher() 
            local projOri = self:GetOrientation()           
            local projLoc = self:GetPosition()
            local drone = CreateUnit('tskkat123', launcher:GetArmy(), projLoc[1], projLoc[2], projLoc[3], projOri[1], projOri[2], projOri[3], projOri[4], 'Air')                         
                                           
            ### Возвращаем ссылку на носитель (в скрипте дрона это свой метод)
            drone:SetParent(launcher, 'ura0305')
            drone:SetCreator(launcher)
            
            ### Adds the new drone to the parents table 
            if launcher then     
                table.insert(launcher.DroneTable, drone)
                ### Дрон готов - слот запуска освобождён, счётчик обновит носитель
                launcher.PendingDroneSpawns = math.max((launcher.PendingDroneSpawns or 1) - 1, 0)
                if launcher.SyncDroneAmmo then
                    launcher:SyncDroneAmmo()
                end
                ### Сразу даем ему маршрут, пока носитель не выдал новую цель
                if launcher.GiveDronePatrol then
                    launcher:GiveDronePatrol(drone)
                end
            end
                    
            ### Remove the projectile from the game world
            self:Destroy()
            
        elseif not self:BeenDestroyed() then
            ### Remove the projectile from the game world
            self:Destroy()   
        end 
    end,

}
TypeClass = TSKKAPJ01
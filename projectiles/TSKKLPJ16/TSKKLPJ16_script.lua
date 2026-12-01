-------------------------------------------------------------------
-- File     :  /data/projectiles/XCannon0105/XCannon0105_script.lua
-- Author(s):  Gordon Duclos, Matt Vainio
-- Summary  :  Cybran Proton Artillery projectile script, TSKULT124
-- Copyright © 2007 Gas Powered Games, Inc.  All rights reserved.
-------------------------------------------------------------------

local XCannonProjectile = import('/mods/TSK/_assets/BrewLAN/lua/BlackOpsProjectiles.lua').XCannonProjectile

TSKKLPJ16 = Class(XCannonProjectile) {
    OnImpact = function(self, TargetType, TargetEntity)
        self:ShakeCamera(15, 0.25, 0, 0.2)
        XCannonProjectile.OnImpact (self, TargetType, TargetEntity)
    end,

    OnImpactDestroy = function(self, targetType, targetEntity)
        if targetEntity and not IsUnit(targetEntity) then
            XCannonProjectile.OnImpactDestroy(self, targetType, targetEntity)
            return
        end

        if self.counter then
            if self.counter >= 5 then
                XCannonProjectile.OnImpactDestroy(self, targetType, targetEntity)
                return
            else
                self.counter = self.counter + 1
            end
        else
            self.counter = 1
        end

        if targetEntity then
            self.lastimpact = targetEntity:GetEntityId()
        end
    end,
}

TypeClass = TSKKLPJ16

--
-- UEF Small Yield Nuclear Bomb
--
local TIFSmallYieldNuclearBombProjectile = import('/mods/TSK/lua/brewlan/exblackopsprojectiles.lua').UEFACUClusterMIssileProjectile02
local TMissileCruiseProjectile = import('/lua/terranprojectiles.lua').TMissileCruiseProjectile02
local CybranHailfire01Projectile = import('/mods/TSK/lua/brewlan/exblackopsprojectiles.lua').CybranHailfire01ChildProjectile

TSKULPJ27 = Class(CybranHailfire01Projectile) {

   OnCreate = function(self)
        CybranHailfire01Projectile.OnCreate(self)
        for k, v in self.FxTrails do
            CreateEmitterOnEntity(self,self:GetArmy(),v)
        end
   end,
}

TypeClass = TSKULPJ27
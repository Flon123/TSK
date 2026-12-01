local CSeaUnit = import('/lua/cybranunits.lua').CSeaUnit
local CybranWeaponsFile = import('/lua/cybranweapons.lua')
local CAAAutocannon = CybranWeaponsFile.CAAAutocannon
local CDFProtonCannonWeapon = CybranWeaponsFile.CDFProtonCannonWeapon
local DefaultProjectileWeapon = import('/lua/sim/DefaultWeapons.lua').DefaultProjectileWeapon
local CDFHvyProtonCannonWeapon = CybranWeaponsFile.CDFHvyProtonCannonWeapon
local CANNaniteTorpedoWeapon = CybranWeaponsFile.CANNaniteTorpedoWeapon
local CAMZapperWeapon02 = CybranWeaponsFile.CAMZapperWeapon02

       
TSKKNEX02= Class(CSeaUnit) {
    Weapons = {
        MainCannon01 = Class(DefaultProjectileWeapon) {
			CreateProjectileAtMuzzle = function(self, muzzle)
			local numProjectiles = 3
			for i = 0, (numProjectiles -1) do
			local proj = DefaultProjectileWeapon.CreateProjectileAtMuzzle(self, muzzle)
			end
		end,
	},
        MainCannon02 = Class(DefaultProjectileWeapon) {
			CreateProjectileAtMuzzle = function(self, muzzle)
			local numProjectiles = 3
			for i = 0, (numProjectiles -1) do
			local proj = DefaultProjectileWeapon.CreateProjectileAtMuzzle(self, muzzle)
			end
		end,
	},
        BackCannon01 = Class(CDFProtonCannonWeapon) {},
        RightCannon01 = Class(CDFProtonCannonWeapon) {},
        RightCannon02 = Class(CDFProtonCannonWeapon) {},
        LeftCannon01 = Class(CDFProtonCannonWeapon) {},
        LeftCannon02 = Class(CDFProtonCannonWeapon) {},
        AAGun01 = Class(CAAAutocannon) {},
        AAGun02 = Class(CAAAutocannon) {},
        LeftZapper = Class(CAMZapperWeapon02) {},
        RightZapper = Class(CAMZapperWeapon02) {},
        Torpedoes = Class(CANNaniteTorpedoWeapon) {},
    },
}

TypeClass = TSKKNEX02
local TSubUnit = import('/lua/terranunits.lua').TSubUnit
local WeaponFile = import('/lua/terranweapons.lua')
local TANTorpedoAngler = WeaponFile.TANTorpedoAngler
local TIFSmartCharge = WeaponFile.TIFSmartCharge
local TAAFlakArtilleryCannon = WeaponFile.TAAFlakArtilleryCannon
WeaponFile = nil

TSKUNT202 = Class(TSubUnit) {
    Weapons = {
        Torpedo = Class(TANTorpedoAngler) {},
        AntiTorpedo = Class(TIFSmartCharge) {},
        AAGun = Class(TAAFlakArtilleryCannon) {},
    },
}

TypeClass = TSKUNT202

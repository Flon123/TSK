------------------------------------------------------------------------------
--	File	 :	/mods/TSK/lua/4D_weapons.lua
--
--	Author(s):	EbolaSoup, Resin Smoker, Optimus Prime, Vissroid
--
--	Summary  :	Definition of 4DFAF weapons
--
--	Copyright � 2024 4DFAF, All rights reserved.
------------------------------------------------------------------------------

-- Local Weapon Files --
local WeaponFile = import('/lua/sim/defaultweapons.lua')

-- Projectiles --
local DefaultProjectileWeapon = WeaponFile.DefaultProjectileWeapon

-- Collision Beams --
local CollisionBeamFile = import('/lua/defaultcollisionbeams.lua')
local DefaultBeamWeapon = WeaponFile.DefaultBeamWeapon

-- Aeon Collision Beams --
local DisruptorBeamCollisionBeam = CollisionBeamFile.DisruptorBeamCollisionBeam
local PhasonLaserCollisionBeam = CollisionBeamFile.PhasonLaserCollisionBeam
local QuantumBeamGeneratorCollisionBeam = CollisionBeamFile.QuantumBeamGeneratorCollisionBeam
local TractorClawCollisionBeam = CollisionBeamFile.TractorClawCollisionBeam

-- Effects& Explosions Files --
local EffectTemplate = import('/lua/EffectTemplates.lua')
local Explosion = import('/lua/defaultexplosions.lua')

-- Custom Files --
local Custom_4D_BeamFile = import('/mods/TSK/lua/4D_defaultcollisionbeams.lua')
local Custom_4D_EffectTemplate = import('/mods/TSK/lua/4D_EffectTemplates.lua')

-- Aeon Files --
UAL0216_CannonWeapon = Class(DefaultProjectileWeapon) {
	FxMuzzleFlash = Custom_4D_EffectTemplate.TMidCannonMuzzleFlash,
	FxMuzzleFlashScale = 0.3,
}

xsl0310_LightningWeapon = Class(DefaultBeamWeapon) {
	BeamType = Custom_4D_BeamFile.xsl0310_LightningBeam,
	FxMuzzleFlash = {},
	FxChargeMuzzleFlash = {},
	FxUpackingChargeEffects = EffectTemplate.CMicrowaveLaserCharge01,
	FxUpackingChargeEffectScale = 0.75,
}

LaserPhalanxWeapon = Class(DefaultProjectileWeapon) {
	FxMuzzleFlash = {
		'/effects/emitters/flash_04_emit.bp',
	},
}

BFGShellWeapon = Class(DefaultProjectileWeapon) {
	FxChargeMuzzleFlash = {
		'/effects/emitters/aeon_sonance_muzzle_01_emit.bp',
		'/effects/emitters/aeon_sonance_muzzle_02_emit.bp',
		'/effects/emitters/aeon_sonance_muzzle_03_emit.bp',
	},
	FxMuzzleFlashScale = 2.0,
}

-- Cybran Files --

-- Seraphem Files --

-- UEF Files --
BalrogMagmaCannonWeapon = Class(DefaultProjectileWeapon) {
	FxMuzzleFlash = Custom_4D_EffectTemplate.TMagmaCannonMuzzleFlash,
	FxMuzzleFlashScale = 1.25,
}

Over_ChargeProjectile = Class(DefaultProjectileWeapon) {}

Rapid_PlasmaProjectile = Class(DefaultProjectileWeapon) {}

TAMPhalanxWeapon2 = Class(DefaultProjectileWeapon) {
	FxMuzzleFlash = EffectTemplate.TPhalanxGunMuzzleFlash,
}

RocketCannonWeapon = Class(DefaultProjectileWeapon) {
	FxMuzzleFlash = Custom_4D_EffectTemplate.TRocketCannonMuzzleFlash,
	FxMuzzleFlashScale = 0.55,
}

BigGausCannonWeapon = Class(DefaultProjectileWeapon) {
	FxMuzzleFlash = Custom_4D_EffectTemplate.TBigGausCannonMuzzleFlash,
	FxMuzzleFlashScale = 0.65,
}

RailCannonWeapon = Class(DefaultProjectileWeapon) {
	FxMuzzleFlash = Custom_4D_EffectTemplate.TRailCannonMuzzleFlash,
	FxMuzzleFlashScale = 0.45,
}
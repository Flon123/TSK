
local AWalkingLandUnit = import('/lua/aeonunits.lua').AWalkingLandUnit
local AGuns = import('/lua/aeonweapons.lua').ADFLaserHighIntensityWeapon
local utilities = import('/lua/utilities.lua')
local explosion = import('/lua/defaultexplosions.lua')
-- local ADFLaserHighIntensityWeapon = AGuns.ADFLaserHighIntensityWeapon
local CreateAeonTempestBuildingEffects = import("/lua/effectutilities.lua").CreateAeonTempestBuildingEffects

UAL0401 = Class(AWalkingLandUnit) {    
    Weapons = {
        FrontGun1 = Class(AGuns) {},
        FrontGun2 = Class(AGuns) {},
        FrontGun3 = Class(AGuns) {},
        MainCannon = Class(AGuns) {
            FxMuzzleFlash = { 
                '/effects/emitters/aeon_heavy_artillery_flash_01_emit.bp', 
                '/effects/emitters/aeon_heavy_artillery_flash_02_emit.bp', 
            },
		},
        LeftGun1 = Class(AGuns) {},
        LeftGun2 = Class(AGuns) {},
        RightGun1 = Class(AGuns) {},
        RightGun2 = Class(AGuns) {},
        LeftAA = Class(AGuns) {},
        RightAA = Class(AGuns) {},
        RearGun = Class(AGuns) {}
    },
	
    StartBeingBuiltEffects = function(self, builder, layer)
        AWalkingLandUnit.StartBeingBuiltEffects(self, builder, layer)
        CreateAeonTempestBuildingEffects(self)
    end,
	
    ShieldEffects = {
        '/effects/emitters/aeon_shield_generator_t2_01_emit.bp',
        '/effects/emitters/aeon_shield_generator_t3_02_emit.bp',
        '/effects/emitters/aeon_shield_generator_t3_03_emit.bp',
        '/effects/emitters/aeon_shield_generator_t3_04_emit.bp',
    },
	
    OnStopBeingBuilt = function(self,builder,layer)
        AWalkingLandUnit.OnStopBeingBuilt(self, builder, layer)
        self.ShieldEffectsBag = {}
    end,
	
    OnShieldEnabled = function(self)
        AWalkingLandUnit.OnShieldEnabled(self)
        if self.ShieldEffectsBag then
            for k, v in self.ShieldEffectsBag do
                v:Destroy()
            end
            self.ShieldEffectsBag = {}
        end
        for k, v in self.ShieldEffects do
            -- table.insert(self.ShieldEffectsBag, CreateAttachedEmitter(self, 0, self.Army, v):ScaleEmitter(0.45):OffsetEmitter(0,4,-0.75))
            table.insert(self.ShieldEffectsBag, CreateAttachedEmitter(self, 'MG_Turret', self.Army, v):ScaleEmitter(0.45):OffsetEmitter(0,0.25,-0.25))
        end
    end,

    OnShieldDisabled = function(self)
        AWalkingLandUnit.OnShieldDisabled(self)
        if self.ShieldEffectsBag then
            for k, v in self.ShieldEffectsBag do
                v:Destroy()
            end
            self.ShieldEffectsBag = {}
        end
    end,
	
	
	
	DeathThread = function(self, overkillRatio , instigator)
        self:PlayUnitSound('Destroyed')
        explosion.CreateDefaultHitExplosionAtBone(self, 'UIX0117RV', 5.0)
        explosion.CreateDebrisProjectiles(self, explosion.GetAverageBoundingXYZRadius(self), {self:GetUnitSizes()})
        explosion.CreateDefaultHitExplosionAtBone(self, 'R_Leg01', 2.0)
        explosion.CreateDefaultHitExplosionAtBone(self, 'L_Leg02', 2.0)
        explosion.CreateDefaultHitExplosionAtBone(self, 'R_Leg03', 2.0)
        explosion.CreateDefaultHitExplosionAtBone(self, 'L_Dust01', 2.0)
        explosion.CreateDefaultHitExplosionAtBone(self, 'R_Thigh02', 2.0)
        explosion.CreateDefaultHitExplosionAtBone(self, 'L_Thigh02', 2.0)
        WaitSeconds(0.1)
        explosion.CreateDefaultHitExplosionAtBone(self, 'UIX0117RV', 7.0)
        explosion.CreateDefaultHitExplosionAtBone(self, 'MG_Turret', 10.0)

        --[[if self.DeathAnimManip then
            WaitFor(self.DeathAnimManip)
        end]]

        local bp = self:GetBlueprint()
        local position = self:GetPosition()
        local qx, qy, qz, qw = unpack(self:GetOrientation())
        local a = math.atan2(2.0 * (qx * qz + qw * qy), qw * qw + qx * qx - qz * qz - qy * qy)
        for i, numWeapons in bp.Weapon do
            if bp.Weapon[i].Label == 'CollossusDeath' then
                position[3] = position[3]+5*math.cos(a)
                position[1] = position[1]+5*math.sin(a)
                DamageArea(self, position, bp.Weapon[i].DamageRadius, bp.Weapon[i].Damage, bp.Weapon[i].DamageType, bp.Weapon[i].DamageFriendly)
                break
            end
        end

        self:DestroyAllDamageEffects()
        self:CreateWreckage(overkillRatio)

        -- CURRENTLY DISABLED UNTIL DESTRUCTION
        -- Create destruction debris out of the mesh, currently these projectiles look like crap,
        -- since projectile rotation and terrain collision doesn't work that great. These are left in
        -- hopes that this will look better in the future.. =)
        if self.ShowUnitDestructionDebris and overkillRatio then
            if overkillRatio <= 1 then
                self.CreateUnitDestructionDebris(self, true, true, false)
            elseif overkillRatio <= 2 then
                self.CreateUnitDestructionDebris(self, true, true, false)
            elseif overkillRatio <= 3 then
                self.CreateUnitDestructionDebris(self, true, true, true)
                self.CreateUnitDestructionDebris(self, true, true, true)
            else -- Vaporized
                self.CreateUnitDestructionDebris(self, true, true, true)
            end
        end

        self:Destroy()
    end,
	
}

TypeClass = TSKALT410
local SSubUnit = import('/lua/seraphimunits.lua').SSubUnit
local SWeapon = import('/lua/seraphimweapons.lua')
local SDFThauCannon = SWeapon.SDFThauCannon
local SDFUltraChromaticBeamGenerator = SWeapon.SDFUltraChromaticBeamGenerator02
local SANAnaitTorpedo = SWeapon.SANAnaitTorpedo

tsksnt202 = Class(SSubUnit) {
    Weapons = {
	
        MainGun = Class(SDFUltraChromaticBeamGenerator){},
        MainGun2 = Class(SDFUltraChromaticBeamGenerator){},
        Torpedo = Class(SANAnaitTorpedo){},
    },
	
    OnKilled = function(self, instigator, type, overkillRatio)
        local wep1 = self:GetWeaponByLabel('MainGun')
        local bp1 = wep1:GetBlueprint()
        if bp1.Audio.BeamStop then
            wep1:PlaySound(bp1.Audio.BeamStop)
        end
        if bp1.Audio.BeamLoop and wep1.Beams[1].Beam then
            wep1.Beams[1].Beam:SetAmbientSound(nil, nil)
        end
        for k, v in wep1.Beams do
            v.Beam:Disable()
        end     
        
        local wep2 = self:GetWeaponByLabel('MainGun2')
        local bp2 = wep2:GetBlueprint()
        if bp2.Audio.BeamStop then
            wep2:PlaySound(bp2.Audio.BeamStop)
        end
        if bp2.Audio.BeamLoop and wep2.Beams[1].Beam then
            wep2.Beams[1].Beam:SetAmbientSound(nil, nil)
        end
        for k, v in wep2.Beams do
            v.Beam:Disable()
        end
        
        SSubUnit.OnKilled(self, instigator, type, overkillRatio)
    end,
	
    OnMotionVertEventChange = function( self, new, old )
        SSubUnit.OnMotionVertEventChange(self, new, old)
        if new == 'Top' then
            self:SetWeaponEnabledByLabel('MainGun', true)
            self:SetWeaponEnabledByLabel('MainGun2', true)
        elseif new == 'Down' then
            self:SetWeaponEnabledByLabel('MainGun', false)
            self:SetWeaponEnabledByLabel('MainGun2', false)
        end
    end,
    
	OnStopBeingBuilt = function(self, builder, layer)
		SSubUnit.OnStopBeingBuilt(self, builder, layer)
		IssueDive({self})
	end,
}

TypeClass = tsksnt202

local SingleBeamProjectile = import('/lua/sim/defaultprojectiles.lua').SingleBeamProjectile2
local RandomFloat = import('/lua/utilities.lua').GetRandomFloat

TSKUUPJ21 = Class(SingleBeamProjectile) {
    
			
			
    OnCreate = function(self)
	SingleBeamProjectile.OnCreate(self)
		self.Bomb = import('/lua/sim/Entity.lua').Entity()
		BombMesh = '/mods/TSK/meshes/UEF/BluBomb/TSKUUPJ21_mesh',
        self.Bomb:AttachBoneTo(-1, self, 'AttachPoint' )
        self.Bomb:SetMesh(BombMesh)
        self.Bomb:SetDrawScale(0.040)
    end,
	
    
	
	BeamName = '/mods/TSK/effects/emitters/empty_exhaust_beam_emit.bp',

	OnImpact = function(self, TargetType, TargetEntity)
        if not TargetEntity or not EntityCategoryContains(categories.PROJECTILE, TargetEntity) then
		self.Bomb:Destroy()
            # Play the explosion sound
            local myBlueprint = self:GetBlueprint()
            if myBlueprint.Audio.Explosion then
                self:PlaySound(myBlueprint.Audio.Explosion)
            end
			CreateLightParticle(self, -1, self:GetArmy(), 35, 10, 'glow_02', 'ramp_red_02')
           	local rotation = RandomFloat(0,2*math.pi)
			local size = RandomFloat(42.75,42.0)
			CreateDecal(self:GetPosition(), rotation, 'scorch_001_albedo', '', 'Albedo', size, size, 150, 150, self:GetArmy())
			self:CreateProjectile('/mods/TSK/effects/entities/tskulpj126/tskulpj126_proj.bp', 0, 0, 0, 0, 0, 1)
			nukeProjectile = self:CreateProjectile('/mods/TSK/effects/entities/blu3000/tskulpj93/tskulpj93_proj.bp', 0, 0, 0, nil, nil, nil):SetCollision(false)
            nukeProjectile:PassData(self.Data)
        end
        SingleBeamProjectile.OnImpact(self, TargetType, TargetEntity)
    end, 
	
}

TypeClass = TSKUUPJ21

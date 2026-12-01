------------------------------------------------------------------------------
--	File	 : /mods/TSK/lua/4D_DeathFX.lua
--
--	Author(s): EbolaSoup, Resin Smoker, Optimus Prime, Vissroid, Eddy, Domino
--
--	Copyright � 2024 4DFAF, All rights reserved.
------------------------------------------------------------------------------

local effectTemplate = import('/lua/EffectTemplates.lua')
local utilities = import('/lua/Utilities.lua')

	function CreateDamageEffects( self, bone, army, power )
		for k, v in effectTemplate.TNapalmCarpetBombHitLand01 do
			local dmgFX = CreateAttachedEmitter( self, bone, army, v ):ScaleEmitter(power)
			self.Trash:Add(dmgFX)
		end
	end

	function CreateExplosionDebris( self, army, power )
		for k, v in effectTemplate.ExplosionEffectsSml01 do
			local expEmitter = CreateAttachedEmitter(self, 'uel0402', army, v):ScaleEmitter(power)
			self.Trash:Add(expEmitter)
		end
	end
	
    function CreateFirePlumes( self, army, bones, power, duration )--individual bones only, no tables
    	local myDebug = false
        local basePos = self:GetPosition()
		if myDebug then WARN('basePos: '..repr(basePos)) end	           
        local pos = self:GetPosition(bones)
		if myDebug then WARN('pos: '..repr(pos)) end	                 
        local offset = utilities.GetDifferenceVector( pos, basePos )
		if myDebug then WARN('offset: '..repr(offset)) end        
        local velocity = utilities.GetDirectionVector( pos, basePos )  
        velocity.x = velocity.x + utilities.GetRandomFloat(-0.45, 0.45)
        velocity.z = velocity.z + utilities.GetRandomFloat(-0.45, 0.45)
        velocity.y = velocity.y + utilities.GetRandomFloat(0.5, 1.0)
		if myDebug then WARN('velocity: '..repr(velocity)) end	        
        local proj = self:CreateProjectile('/effects/entities/DestructionFirePlume01/DestructionFirePlume01_proj.bp', offset.x, offset.y, offset.z, velocity.x, velocity.y, velocity.z)
        proj:SetBallisticAcceleration(utilities.GetRandomFloat(-power, -power * 2)):SetVelocity(utilities.GetRandomFloat(2, 4)):SetCollision(false)            
        CreateEmitterOnEntity(proj, army, '/effects/emitters/destruction_explosion_fire_plume_01_emit.bp'):ScaleEmitter(power / 2):SetEmitterParam('LIFETIME', power * 10)
    end	

	function CreateRandomFirePlumes( self, army, numPlumes, scale, speed, lifetime )
    	local myDebug = false	
		if myDebug then WARN('numPlumes: ', numPlumes) end
		if myDebug then WARN('scale: ', scale) end
		if myDebug then WARN('accel: ', accel) end
		if myDebug then WARN('lifetime: ', lifetime) end					
		for i = 1, numPlumes do	
			local v1 = utilities.GetRandomFloat(-0.85, 0.85)
			local v2 = utilities.GetRandomFloat( 0.5, i)
			local v3 = utilities.GetRandomFloat(-0.85, 0.85)
			if myDebug then WARN('post randomization velocity: ', v1, v2, v3) end							
        	local proj = self:CreateProjectile('/effects/entities/DestructionFirePlume01/DestructionFirePlume01_proj.bp', 0, 0, 0, v1, v2, v3)
        	proj:SetBallisticAcceleration(utilities.GetRandomFloat(-0.25, -1.0)):SetVelocity(speed):SetCollision(false)            
        	local emitter = CreateEmitterOnEntity(proj, army, '/effects/emitters/destruction_explosion_fire_plume_01_emit.bp'):ScaleEmitter(scale / 2):SetEmitterParam('LIFETIME', lifetime )
		end				
	end	
	
	function CreateConcussionRing(self, bone, army , scale)
		--Concussion ring
		local ringFX = CreateAttachedEmitter(self, bone, army, '/effects/emitters/destruction_explosion_concussion_ring_03_emit.bp'):ScaleEmitter(scale)	
	end	
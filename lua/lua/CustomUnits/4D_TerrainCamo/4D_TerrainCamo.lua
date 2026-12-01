----------------------------------------------------------------------------
--	File		  : /mods/4DFAF/lua/4D_TerrainCamo/4D_TerrainCamo.lua
--
--	Author		  : Resin_Smoker
--
--	Summary 	  : Allows a unit to take the appearance of nearby props.
--

--	Copyright © 2024 4DFAF,  All rights reserved.
----------------------------------------------------------------------------
--
--	Add the following within a units PlayFxMuzzleSequence or other OnFire type event to remove Terrain Camo	
--
-- 	-- Remove the Camo entity and cloaking during the units weapon firing event
-- 	if self.unit.TerrainCamoEntity then
--		self.unit.TerrainCamoEntity:Destroy()
--		self.unit.TerrainCamoEntity = nil
--		if self.TerrainCamo_Unit_BP.Intel.Cloak then self.unit:DisableIntel('Cloak') end
--		if self.TerrainCamo_Unit_BP.Intel.RadarStealth then self.unit:DisableIntel('RadarStealth') end
--		self.unit:SetVizToFocusPlayer('Always')
--		self.unit:SetVizToAllies('Always')
--	end
--
--	Add these two line within the units lua script, adjusting the local unit info called as nessisary
--
--	local CLandUnit = import('/lua/cybranunits.lua').CLandUnit
--	ClandUnit = import('/mods/4DFAF/lua/CustomAbilities/4D_TerrainCamo/4D_TerrainCamo.lua').TerrainCamo( CLandUnit )
--
----------------------------------------------------------------------------

-- Misc Lua called
local utilities = import('/lua/utilities.lua')

-- Set flag "true" to see script progress within the error log
local myDebug = false

### Start of TerrainCamo(SuperClass) ###
function TerrainCamo(SuperClass)
	return Class(SuperClass) {
	
	OnCreate = function(self,builder,layer)
		SuperClass.OnCreate(self)
		self.TerrainCamo_Unit_BP = self:GetBlueprint()
		
		-- Disable unit cloak / stealth until TerrainCamo goes active
		if self.TerrainCamo_Unit_BP.Intel.Cloak then
			self:DisableIntel('Cloak')
		end
		if self.TerrainCamo_Unit_BP.Intel.RadarStealth then
			self:DisableIntel('RadarStealth')
		end
		
		-- Global for our camo entity		
		self.TerrainCamoEntity = nil
	end,	
	
	
	OnMotionHorzEventChange = function(self, new, old)
		if myDebug then WARN('OnMotionHorzEventChange') end
		if self and not self:IsDead() then
			
			-- When the units stops engage cloak / camo
			if new == 'Stopped' then
				if myDebug then WARN('	Stopped') end
				local propTbl = self:GetPropsInRadius(2)
				local propBp = propTbl[1].prop.Blueprint
				if myDebug then WARN('	prop blueprint '..repr(propBp) ) end
				local fade = self:GetBlueprint().Display.CustomFadeMeshBlueprint
				local fadeScale = self:GetBlueprint().Display.UniformScale
				local propMesh = propBp.Display.MeshBlueprint or nil								
				local propScale = propBp.Display.UniformScale
				if myDebug then WARN('	Fade / Mesh / Scale: ', fade, fadeScale, propMesh, propScale) end
				if fade and propMesh then
					self:EnableIntel('Cloak')
					self:EnableIntel('RadarStealth')					
					self:SetVizToFocusPlayer('Never')
					self:SetVizToAllies('Never')
					self:ForkThread(self.CreateCamoEntity, fade, fadeScale, propMesh, propScale)
				end
			else
				-- Remove cloak . camo
				if myDebug then WARN('	moving') end
				if self.CamoEntity then
					self.CamoEntity:Destroy()
					self.CamoEntity = nil
					self:DisableIntel('Cloak')
					self:DisableIntel('RadarStealth')					
					self:SetVizToFocusPlayer('Always')
					self:SetVizToAllies('Always')
				end

			end
		end
		SuperClass.OnMotionHorzEventChange(self, new, old)
	end,
	
	CreateCamoEntity = function(self, fade, fadeScale, propMesh, propScale)
		if not self:BeenDestroyed() then
			if myDebug then WARN('CreateCloakEntity') end	
			ent = import('/lua/sim/Entity.lua').Entity({Owner = self,})
			self.CamoEntity = ent
			self.Trash:Add(ent)		
			ent:AttachBoneTo( -1, self, 0 )
			ent:SetMesh(fade)
			ent:SetDrawScale(fadeScale)
			ent:SetVizToFocusPlayer('Always')
			ent:SetVizToAllies('Always')
			ent:SetVizToNeutrals('Intel')
			ent:SetVizToEnemies('Intel')				
			WaitTicks(10)
			if not ent:BeenDestroyed() then
				ent:SetMesh(propMesh)
				ent:SetDrawScale(propScale)
			end
		end
	end,
	
	GetPropsInRadius = function(self, radius)
		if myDebug then WARN('GetPropsInRadius') end
		radius = radius or 1
		local pos = self:GetPosition()
		local props = GetReclaimablesInRect(Rect(pos[1] - radius, pos[3] - radius, pos[1] + radius, pos[3] + radius))
		if table.getn(props) then
			local propsByDist = {}
			for a, b in props do
				if not b:BeenDestroyed() then
					if not IsUnit(b) and not b.IsWreckage then
						table.insert(propsByDist, {dist = utilities.XZDistanceTwoVectors(pos, b:GetPosition()), prop = b})
					end
				end
			end
			if myDebug then WARN('	num props after filter: ', table.getn(propsByDist)) end
			table.sort(propsByDist, sort_by('dist'))
			return propsByDist
		else
			if myDebug then WARN('	no props in radius') end
			return false
		end
	end,	

}
end
### End of TerrainCamo(SuperClass) ###
local AEnergyStorageUnit = import('/lua/defaultunits.lua').BrewLANEnergyStorageUnit

TSKAST205 = Class(AEnergyStorageUnit) {

    OnCreate = function(self)
        AEnergyStorageUnit.OnCreate(self)
        self:SetCollisionShape(
            'Sphere',
            __blueprints.tskast205.CollisionSphereOffsetX or 0,
            __blueprints.tskast205.CollisionSphereOffsetY or 0,
            __blueprints.tskast205.CollisionSphereOffsetZ or 0,
            __blueprints.tskast205.SizeSphere
        )
    end,

    OnStopBeingBuilt = function(self,builder,layer)
        AEnergyStorageUnit.OnStopBeingBuilt(self,builder,layer)
        self.Trash:Add(CreateStorageManip(self, 'Slider', 'ENERGY', 0, 0, 0, 0, 23.097 * __blueprints.tskast205.Display.UniformScale, 0))
    end,
}

TypeClass = TSKAST205

local AEnergyStorageUnit = import('/lua/defaultunits.lua').BrewLANEnergyStorageUnit

TSKAST213 = Class(AEnergyStorageUnit) {

    OnCreate = function(self)
        AEnergyStorageUnit.OnCreate(self)
        self:SetCollisionShape(
            'Sphere',
            __blueprints.TSKAST213.CollisionSphereOffsetX or 0,
            __blueprints.TSKAST213.CollisionSphereOffsetY or 0,
            __blueprints.TSKAST213.CollisionSphereOffsetZ or 0,
            __blueprints.TSKAST213.SizeSphere
        )
    end,

    OnStopBeingBuilt = function(self,builder,layer)
        AEnergyStorageUnit.OnStopBeingBuilt(self,builder,layer)
        self.Trash:Add(CreateStorageManip(self, 'Slider', 'ENERGY', 0, 0, 0, 0, 23.097 * __blueprints.TSKAST213.Display.UniformScale, 0))
    end,
}

TypeClass = TSKAST213

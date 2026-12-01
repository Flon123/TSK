local AEnergyStorageUnit = import('/lua/defaultunits.lua').BrewLANEnergyStorageUnit

TSKALT210 = Class(AEnergyStorageUnit) {

    OnCreate = function(self)
        AEnergyStorageUnit.OnCreate(self)
        self:SetCollisionShape(
            'Sphere',
            __blueprints.TSKALT210.CollisionSphereOffsetX or 0,
            __blueprints.TSKALT210.CollisionSphereOffsetY or 0,
            __blueprints.TSKALT210.CollisionSphereOffsetZ or 0,
            __blueprints.TSKALT210.SizeSphere
        )
    end,

    OnStopBeingBuilt = function(self,builder,layer)
        AEnergyStorageUnit.OnStopBeingBuilt(self,builder,layer)
        self.Trash:Add(CreateStorageManip(self, 'Slider', 'ENERGY', 0, 0, 0, 0, 23.097 * __blueprints.TSKALT210.Display.UniformScale, 0))
    end,
}

TypeClass = TSKALT210

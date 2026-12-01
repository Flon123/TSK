local AMassStorageUnit = import('/lua/aeonunits.lua').AMassStorageUnit

TSKAST214 = Class(AMassStorageUnit) {

    OnCreate = function(self)
        AMassStorageUnit.OnCreate(self)
        self:SetCollisionShape(
            'Sphere',
            __blueprints.TSKAST213.CollisionSphereOffsetX or 0,
            __blueprints.TSKAST213.CollisionSphereOffsetY or 0,
            __blueprints.TSKAST213.CollisionSphereOffsetZ or 0,
            __blueprints.TSKAST213.SizeSphere
        )
    end,

    OnStopBeingBuilt = function(self,builder,layer)
        AMassStorageUnit.OnStopBeingBuilt(self,builder,layer)
        local s = 23
        for i = 1, 5 do
            if i == 2 then s = 5.75 end
            self.Trash:Add(CreateStorageManip(self, 'B0'..i, 'MASS', 0, 0, 0, 0, s * __blueprints.TSKAST214.Display.UniformScale, 0))
        end
    end,
}

TypeClass = TSKAST214

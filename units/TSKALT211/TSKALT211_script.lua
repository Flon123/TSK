local AMassStorageUnit = import('/lua/aeonunits.lua').AMassStorageUnit

TSKALT211 = Class(AMassStorageUnit) {

    OnCreate = function(self)
        AMassStorageUnit.OnCreate(self)
        self:SetCollisionShape(
            'Sphere',
            __blueprints.TSKALT210.CollisionSphereOffsetX or 0,
            __blueprints.TSKALT210.CollisionSphereOffsetY or 0,
            __blueprints.TSKALT210.CollisionSphereOffsetZ or 0,
            __blueprints.TSKALT210.SizeSphere
        )
    end,

    OnStopBeingBuilt = function(self,builder,layer)
        AMassStorageUnit.OnStopBeingBuilt(self,builder,layer)
        local s = 23
        for i = 1, 5 do
            if i == 2 then s = 5.75 end
            self.Trash:Add(CreateStorageManip(self, 'B0'..i, 'MASS', 0, 0, 0, 0, s * __blueprints.TSKALT211.Display.UniformScale, 0))
        end
    end,
}

TypeClass = TSKALT211

-- imports for functionality
local MegaBuildBeams01 = import("/mods/TSK/lua/MEeffecttemplates.lua").MegaBuildBeams01
local MegaBuildBeams02 = import("/mods/TSK/lua/MEeffecttemplates.lua").MegaBuildBeams02

local AttachBeamEntityToEntity = AttachBeamEntityToEntity
local CreateAttachedEmitter = CreateAttachedEmitter
local CreateEmitterOnEntity = CreateEmitterOnEntity
local WaitTicks = WaitTicks
local MathMin = math.min
local TrashBagAdd = TrashBag.Add


--- The build animation of the Megalith.

function CreateMegalithBuildingEffects(builder, unitBeingBuilt, buildEffectBones, buildEffectsBag)
    local army = builder.Army
    -- create beam builder -> target
    for _, bone in buildEffectBones do
        TrashBagAdd(buildEffectsBag, CreateAttachedEmitter(builder, bone, army, '/effects/emitters/cybran_laser_muzzle_flash_02_emit.bp'))
        for _, effect in MegaBuildBeams01 do
            TrashBagAdd(buildEffectsBag, AttachBeamEntityToEntity(builder, bone, unitBeingBuilt, -1, army, effect))
        end
    end
end


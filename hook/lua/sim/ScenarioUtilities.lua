do
    local OldCreateInitialArmyGroup = CreateInitialArmyGroup

    -- GAF uses a strict Lua env: reading a missing global (AddRestriction) throws.
    -- Probe optional restriction APIs with rawget() only.
    local function TSKRestrictById(army, id)
        id = string.lower(tostring(id or ''))
        if id == '' then return end
        local cat = categories[id]
        if cat then
            local addB = rawget(_G, 'AddBuildRestriction')
            if addB then pcall(addB, army, cat) end
            local add = rawget(_G, 'AddRestriction')
            if add then pcall(add, cat, army) end
        end
        local get = rawget(_G, 'GetRestrictions')
        if get then
            local ok, r = pcall(get)
            if ok and type(r) == 'table' then
                r.PerArmy = r.PerArmy or {}
                r.PerArmy[army] = r.PerArmy[army] or {}
                r.PerArmy[army][id] = true
                local set = rawget(_G, 'SetRestrictions')
                if set then pcall(set, r) end
            end
        end
    end

    local apiLogged = false
    function CreateInitialArmyGroup(strArmy, createCommander)
        if createCommander then
            if not apiLogged then
                apiLogged = true
                LOG('TSK restrictions api: AddBuildRestriction=' .. tostring(rawget(_G, 'AddBuildRestriction') ~= nil)
                    .. ' AddRestriction=' .. tostring(rawget(_G, 'AddRestriction') ~= nil)
                    .. ' GetRestrictions=' .. tostring(rawget(_G, 'GetRestrictions') ~= nil))
            end
            -- TSK: every RESEARCHLOCKED blueprint is blocked by its own ID.
            for id, bp in pairs(__blueprints or {}) do
                if bp and bp.Categories and table.find(bp.Categories, 'RESEARCHLOCKED') then
                    if categories[id] then
                        TSKRestrictById(strArmy, id)
                    end
                end
            end
        end
        return OldCreateInitialArmyGroup(strArmy, createCommander)
    end
end

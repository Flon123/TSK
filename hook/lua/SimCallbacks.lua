-- === TSK research panel: UI -> sim bridge ===
-- The UI sends {army = GetFocusArmy(), id = fullResearchId}. All queue logic
-- lives in hook/lua/defaultunits.lua next to the registries it maintains.
-- This port keeps per-file module tables, so lookup tries _G first and then
-- the defaultunits module (import is a cache hit).
do
    local function TSKLookup(sFn)
        local fn = rawget(_G, sFn)
        if fn then return fn end
        local okM, defu = pcall(import, '/lua/defaultunits.lua')
        if okM and defu then fn = rawget(defu, sFn) end
        return fn
    end

    local function TSKQueueCmd(data, sFn)
        if not (data and data.army and data.id) then
            LOG('TSK research panel: ' .. tostring(sFn) .. ' missing data army/id')
            return
        end
        local fn = TSKLookup(sFn)
        if not fn then
            LOG('TSK research panel: ' .. sFn .. ' handler not found (_G nor defaultunits module)')
            return
        end
        local ok, err = pcall(fn, data.army, data.id)
        if not ok then
            LOG('TSK research panel: ' .. sFn .. ' error: ' .. tostring(err))
        end
    end

    Callbacks.TSKResearchEnqueue = function(data)
        TSKQueueCmd(data, 'TSKResearchEnqueue')
    end

    Callbacks.TSKResearchCancel = function(data)
        TSKQueueCmd(data, 'TSKResearchCancel')
    end

    Callbacks.TSKResearchCancelAll = function(data)
        if not (data and data.army) then return end
        local fn = TSKLookup('TSKResearchCancelAll')
        if not fn then
            LOG('TSK research panel: TSKResearchCancelAll handler not found')
            return
        end
        local ok, err = pcall(fn, data.army, data.prefix)
        if not ok then
            LOG('TSK research panel: TSKResearchCancelAll error: ' .. tostring(err))
        end
    end

    -- hbar sliders: share of the army's CURRENT mass/energy stock per tick.
    Callbacks.TSKResearchSetRates = function(data)
        if not (data and data.army) then return end
        local fn = TSKLookup('TSKResearchSetRates')
        if not fn then
            LOG('TSK research panel: TSKResearchSetRates handler not found')
            return
        end
        local ok, err = pcall(fn, data.army, data.mass, data.energy)
        if not ok then
            LOG('TSK research panel: TSKResearchSetRates error: ' .. tostring(err))
        end
    end
end

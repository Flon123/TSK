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
-- Research Mode - UI -> sim entry points. This file is APPENDED to the
-- base one, so the local Callbacks table is already in scope.
-- Explicit parameters only (no ...), or the FA hook parser breaks the
-- whole base file.


-- Every error is reported ONCE instead of being silently swallowed: a
-- quiet pcall around our own entry points once hid a real bug for a
-- whole version - the button "pretended" to work while the log stayed
-- silent.
local RSR_REPORTED = {}
local function RSR_Call(name, fn)
    local ok, err = pcall(fn)
    if not ok and not RSR_REPORTED[name] then
        RSR_REPORTED[name] = true
        LOG('Research Mode: ERROR in ' .. name .. ': ' .. tostring(err)
            .. ' (reported once)')
    end
end

Callbacks.RSR_Buy = function(data)
    RSR_Call('RSR_Buy', function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnBuy then M.OnBuy(data) end
    end)
end

Callbacks.RSR_Cancel = function(data)
    RSR_Call('RSR_Cancel', function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnCancel then M.OnCancel(data) end
    end)
end

-- Cancel an EXACT queue entry (the per-entry X button of the queue
-- list): data.q = 'buff' / 'tier' / 'unit', data.idx = 1-based index.
Callbacks.RSR_CancelIdx = function(data)
    RSR_Call('RSR_CancelIdx', function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnCancelIdx then M.OnCancelIdx(data) end
    end)
end

-- Full upgrade reset of the army with an 80% refund.
Callbacks.RSR_Reset = function(data)
    RSR_Call('RSR_Reset', function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnReset then M.OnReset(data) end
    end)
end

-- v68 (owner order 2026-10-18): reset a SINGLE upgrade (the RESET
-- button under a buff card) - the same 80% refund, one buff only.
Callbacks.RSR_ResetOne = function(data)
    RSR_Call('RSR_ResetOne', function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnResetOne then M.OnResetOne(data) end
    end)
end

-- Instant finish of a research: remainder of the price x1.25 in the
-- active currency. Available to buff and unit queue entries only
-- (tiers can never be rushed).
Callbacks.RSR_Instant = function(data)
    RSR_Call('RSR_Instant', function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnInstant then M.OnInstant(data) end
    end)
end

-- Queue pause ('buff' / 'tier' / 'unit'): while paused nothing is
-- drained and nothing progresses. data.set (true/false) sets an
-- absolute state (the "pause all" button), without it - a toggle.
Callbacks.RSR_Pause = function(data)
    RSR_Call('RSR_Pause', function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnPause then M.OnPause(data) end
    end)
end

-- v56 (owner order 2026-10-07): one-shot gift to an ally - the chosen
-- percent of the sender's current research currency. data.to = ally
-- army index, data.pct = 0.01..1; the sim re-checks the alliance.
Callbacks.RSR_Transfer = function(data)
    RSR_Call('RSR_Transfer', function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnTransfer then M.OnTransfer(data) end
    end)
end

-- v69 (queue task 16): enqueue a research template - data.steps is the
-- ordered list { id, lvl } (a preset or a saved own template); the sim
-- runs every level through the regular Enqueue with all its gates.
Callbacks.RSR_Template = function(data)
    RSR_Call('RSR_Template', function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnTemplate then M.OnTemplate(data) end
    end)
end

-- v74: fire a researched SUPPORT ability at a map point. data.id is
-- the research id, data.pos = {x, y, z} from the ping command mode;
-- the engine re-checks level/cooldown/tier and the vision rule.
Callbacks.RSR_AbilityFire = function(data)
    RSR_Call('RSR_AbilityFire', function()
        local M = rawget(_G, 'RSR_Control')
        if M and M.OnAbilityFire then M.OnAbilityFire(data) end
    end)
end

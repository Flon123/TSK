-- TSK research panel: one sim thread pushes the UI snapshot and spends the
-- budget of the active project once per second. The base BeginSession MUST run first:
-- importing engine modules any earlier breaks the engine state behind them.
local TSKOldBeginSession = BeginSession
function BeginSession()
    -- Research Mode: start the RSR control thread BEFORE the base
    -- BeginSession (same order the standalone mod used), so a broken
    -- map script cannot abort it.
    ForkThread(function()
        local ok, err = pcall(import, '/mods/tsk/modules/sim/control.lua')
        if not ok then
            LOG('Research Mode: ERROR loading control.lua: ' .. tostring(err))
        end
        local M = rawget(_G, 'RSR_Control')
        if type(M) == 'table' and type(M.Start) == 'function' then
            M.Start()
        end
    end)

    TSKOldBeginSession()

    ForkThread(function()
        local bAlive = false
        local bMissing = false
        local bCatalog = false
        local fnCatalog = nil
        local function TSKResolve(sName)
            local fn = rawget(_G, sName)
            if not fn then
                local okD, defu = pcall(import, '/lua/defaultunits.lua')
                if okD and defu then fn = rawget(defu, sName) end
            end
            return fn
        end
        local iBeat = 0
        while true do
            -- WaitSeconds stays OUTSIDE pcall: yielding inside pcall kills the thread.
            WaitSeconds(0.25)
            iBeat = iBeat + 1

            if not fnCatalog then fnCatalog = TSKResolve('TSKResearchPublishCatalog') end
            if fnCatalog then
                if not bCatalog or math.mod(iBeat, 80) == 0 then
                    bCatalog = true
                    local okC, errC = pcall(fnCatalog)
                    if not okC then LOG('TSK research panel: catalog publish error: ' .. tostring(errC)) end
                end
            end

            local fnSnap = TSKResolve('TSKResearchSyncSnapshot')
            if fnSnap then
                local okS, errS = pcall(fnSnap)
                if not okS then LOG('TSK research panel: snapshot push error: ' .. tostring(errS)) end
            end

            local fn = TSKResolve('TSKResearchDispatchTick')
            if fn then
                if not bAlive then
                    bAlive = true
                    LOG('TSK research panel: resource tick thread alive')
                end
                local ok, err = pcall(fn)
                if not ok then LOG('TSK research panel: dispatch error: ' .. tostring(err)) end
            elseif not bMissing then
                bMissing = true
                LOG('TSK research panel: dispatch handler not found (_G nor defaultunits module)')
            end
        end
    end)
end

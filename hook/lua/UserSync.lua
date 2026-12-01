-- Research Mode - sim -> UI bridge. Panel data arrives in Sync.RSR.Tick
-- once a second, the effective lobby settings in Sync.RSR.Cfg.
-- Runs after the original OnSync.
--
-- The ACU enhancement block list is published HERE, independently of
-- the panel: even if the panel module ever fails to load again, the
-- enhancement window keeps hiding the gated entries. A visible button
-- that silently does nothing is the worst outcome (owner report
-- 2026-09-25). rawset bypasses the strict-globals guard.
local RSR_OnSync = OnSync

-- File-scope LOCAL on purpose: a global read before the first write
-- would trip the strict-globals guard itself (the v7.1.1 ENH_CLASS
-- lesson). Locals never touch the environment.
local RSR_PanelWarned = false

function OnSync()
    RSR_OnSync()

    if Sync.RSR == nil then return end

    if Sync.RSR.Tick ~= nil then
        pcall(function()
            local focus = GetFocusArmy()
            if focus == nil or focus == -1 then return end
            local t = Sync.RSR.Tick[focus]
            if t ~= nil then
                rawset(_G, 'RSR_EnhanceBlock', t.enhBlock)
            end
        end)
        -- v102 (owner 25.11: "the shield buff gives shields, but the
        -- shield HP is not shown on them"): the unit view hook derives
        -- the personal-shield bar from max HP x level multiplier, so it
        -- needs the multiplier of every army (an observer selects units
        -- of any army). Same table as the sim passive (abilities.lua
        -- ab_shieldall, AtLevel): { 2, 5, 10 }, level capped at the top.
        pcall(function()
            local tMult = { 2, 5, 10 }
            local tOut = {}
            for iArmy, t in Sync.RSR.Tick do
                if t ~= nil and t.levels ~= nil then
                    local lvl = tonumber(t.levels.ab_shieldall) or 0
                    if lvl >= 1 then
                        if lvl > 3 then lvl = 3 end
                        tOut[iArmy] = tMult[lvl]
                    end
                end
            end
            rawset(_G, 'RSR_ShieldMult', tOut)
        end)
        -- A swallowed panel error used to be invisible: the panel stayed
        -- "half alive" with no clue in the log. Report the FIRST failure
        -- once with the full error (file + line), then stay quiet.
        if not RSR_PanelWarned then
            local ok, err = pcall(function()
                import('/mods/tsk/modules/ui/panel.lua')
                    .OnTick(Sync.RSR.Tick, Sync.RSR.Cfg)
            end)
            if not ok then
                RSR_PanelWarned = true
                LOG('Research Mode: panel OnTick FAILED (reported once): '
                    .. tostring(err))
            end
        else
            pcall(function()
                import('/mods/tsk/modules/ui/panel.lua')
                    .OnTick(Sync.RSR.Tick, Sync.RSR.Cfg)
            end)
        end
    end
end

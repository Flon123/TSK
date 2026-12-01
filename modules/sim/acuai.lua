-- =====================================================================
-- v85 (owner order 27.10 night, queue item d): AI armies BUY LACU ACU
-- enhancements. The enhancement data lives on the ACU blueprints
-- (LegacyACU injects the tree); purchases go through the same
-- EnhanceTask command the selftest used. One enhancement at a time per
-- ACU, economy-gated (1.1x the cost in storage), personality picks
-- the line order. FA Lua 5.0: no #, copy loop vars into closures.
-- =====================================================================
local EnhCommon = import('/lua/enhancementcommon.lua')

ACUAI = {}

-- profile -> upgrade class order (ClassOf below maps ids to classes)
local PRIO = {
    rush = { 'ENG', 'RES', 'GUN', 'AUR', 'SH' },
    adaptive = { 'ENG', 'RES', 'GUN', 'AUR', 'SH' },
    land = { 'ENG', 'RES', 'GUN', 'AUR', 'SH' },
    air = { 'ENG', 'RES', 'AUR', 'GUN', 'SH' },
    navy = { 'ENG', 'RES', 'AUR', 'GUN', 'SH' },
    tech = { 'ENG', 'RES', 'AUR', 'SH', 'GUN' },
    turtle = { 'SH', 'ENG', 'RES', 'AUR', 'GUN' },
    easy = { 'ENG', 'RES', 'GUN', 'AUR', 'SH' },
}
local DEF_PRIO = { 'ENG', 'RES', 'GUN', 'AUR', 'SH' }

local function ClassOf(id)
    local s = string.upper(id)
    if string.find(s, 'ENG') ~= nil then return 'ENG' end
    if string.find(s, 'RES') ~= nil then return 'RES' end
    if string.find(s, 'GUN') ~= nil then return 'GUN' end
    if string.find(s, 'AUR') ~= nil then return 'AUR' end
    if string.find(s, 'SH') ~= nil
       or string.find(s, 'SHIELD') ~= nil then return 'SH' end
    return 'OTHER'
end

local function PrioIndex(profile, class)
    local order = PRIO[profile] or DEF_PRIO
    for i = 1, table.getn(order) do
        if order[i] == class then return i end
    end
    return table.getn(order) + 1
end

local function AcuOfBrain(brain)
    -- NOTE: IsInCategory needs a real CATEGORY value (categories.*
    -- are numbers); a plain string throws and a single pcall around the
    -- whole loop swallowed it into a silent 'no_acu'
    local out = nil
    local list = {}
    pcall(function()
        list = brain:GetListOfUnits(categories.COMMAND, true) or {}
    end)
    for k, u in list do
        if u ~= nil then
            local dead = true
            pcall(function() dead = u:IsDead() end)
            local sub = false
            pcall(function()
                sub = u:IsInCategory(categories.SUBCOMMANDER)
            end)
            if not dead and not sub then
                out = u
            end
        end
    end
    return out
end

local function BusyEnhancing(acu)
    local busy = false
    pcall(function()
        local q = acu:GetCommandQueue()
        if q ~= nil and q[1] ~= nil
           and q[1].type == 'Enhance' then
            busy = true
        end
    end)
    return busy
end

-- one attempt for one army; returns (boughtId, reasonWhyNot).
-- `done` maps already-issued enhancement ids to true for this army.
function ACUAI.TryArmyEx(army, brain, profile, done)
    local acu = AcuOfBrain(brain)
    if acu == nil then return nil, 'no_acu' end
    if BusyEnhancing(acu) then return nil, 'busy' end

    local installed = {}
    pcall(function()
        local t = EnhCommon.GetEnhancements(acu:GetEntityId())
        if t ~= nil then
            for slot, id in t do
                installed[id] = true
            end
        end
    end)

    local bp = nil
    pcall(function() bp = acu:GetBlueprint() end)
    if bp == nil or bp.Enhancements == nil then
        return nil, 'no_bp'
    end

    -- candidates: real records, not installed, prerequisite met,
    -- tier gate respected (owner order 27.10 evening: level N needs
    -- the tier-N research when tier research is on)
    local M = rawget(_G, 'RSR_Control')
    local best = nil
    -- ranks are PrioIndex * 1000000 + cost; the sentinel is a plain
    -- number: FA Lua 5.0 has NO math.huge (it read as nil and every
    -- `rank < nil` silently evaluated false - 16 candidates, no pick)
    local bestRank = 1000000000000
    local nCand = 0
    for id, def in bp.Enhancements do
        if def ~= nil and def.Slot ~= nil and not installed[id]
           and string.find(id, 'Remove') == nil
           and (done == nil or not done[id]) then
            local okPrereq = true
            if def.Prerequisite ~= nil
               and not installed[def.Prerequisite]
               and (done == nil or not done[def.Prerequisite]) then
                okPrereq = false
            end
            -- tier gate (IsEnhanceBlocked is a no-op with tier
            -- research off in the lobby)
            if okPrereq and M ~= nil and M.IsEnhanceBlocked ~= nil then
                local _id = id
                local _def = def
                local _army = army
                pcall(function()
                    if M.IsEnhanceBlocked(_army, _id, _def) == true then
                        okPrereq = false
                    end
                end)
            end
            if okPrereq then
                nCand = nCand + 1
                local rank = PrioIndex(profile, ClassOf(id)) * 1000000
                    + (def.BuildCostMass or 0)
                if rank < bestRank then
                    bestRank = rank
                    best = { id = id, def = def }
                end
            end
        end
    end
    if best == nil then
        local dbg = ''
        local cnt = 0
        for id, def in bp.Enhancements do
            if def ~= nil and def.Slot ~= nil
               and string.find(id, 'Remove') == nil and cnt < 3 then
                cnt = cnt + 1
                dbg = dbg .. ' [' .. tostring(id) .. ' slot='
                    .. tostring(def.Slot) .. ' m='
                    .. tostring(def.BuildCostMass) .. ']'
            end
        end
        LOG('LACU AI diag: bestRank=' .. tostring(bestRank)
            .. ' nCand=' .. tostring(nCand) .. dbg)
        return nil, 'no_cands(' .. tostring(nCand) .. ')'
    end

    -- economy gate. v85.3: 1.1x never passed on a live M28 economy.
    -- v87.3 (репорт владельца 27.10, FFA-16): даже 0.6x по энергии
    -- непроходимы - ИИ держит хранилище энергии 1-1.5к против порога
    -- 6к у T3Engineering и вставал на второй покупке НАВСЕГДА.
    -- 0.35x масса / 0.25x энергия: апгрейды идут на боевой экономике.
    local m = best.def.BuildCostMass or 0
    local e = best.def.BuildCostEnergy or 0
    local sm, se = 0, 0
    pcall(function()
        sm = brain:GetEconomyStored('MASS') or 0
        se = brain:GetEconomyStored('ENERGY') or 0
    end)
    if sm < m * 0.35 or se < e * 0.25 then
        return nil, 'eco ' .. math.floor(sm) .. '/' .. math.floor(m)
            .. ' m, ' .. math.floor(se) .. '/' .. math.floor(e) .. ' e'
    end

    local bid = best.id
    local ok = pcall(function()
        IssueScript({ acu },
            { TaskName = 'EnhanceTask', Enhancement = bid })
    end)
    if ok then return bid, nil end
    return nil, 'issue_failed'
end

function ACUAI.TryArmy(army, brain, profile)
    local id = ACUAI.TryArmyEx(army, brain, profile)
    return id
end

function ACUAI.Thread()
    -- the control state (army list + profiles) comes up over the first
    -- seconds; poll slowly, one enhancement per army per pass. A bought
    -- enhancement only lands in `installed` when its build FINISHES -
    -- hold the army for 150 s after an order so the buyer does not
    -- re-issue the same upgrade while it builds.
    local bought = {}
    local told = {}
    local pending = {}
    -- [army][enhId] = true: never re-issue the same enhancement (the
    -- parallel-line slot system flips installed entries around and
    -- the buyer used to re-buy the cheapest line forever)
    local doneIds = {}
    while true do
        WaitSeconds(8)
        local M = rawget(_G, 'RSR_Control')
        if M ~= nil and M.Armies ~= nil then
            local armies = M.Armies()
            local now = GetGameTimeSeconds()
            -- v87.3 (репорт владельца 27.10: союзные ИИ встали на
            -- «завод + 4 мекса + гидра»): покупатель заказывал
            -- апгрейд в первые СЕКУНДЫ - БМК уходил в самопрокачку
            -- вместо базы. Первые 5 минут БМК строит, качаемся после.
            if now >= 300 then
            for k, army in armies do
                local a = army
                local p = pending[a]
                if p ~= nil and now > p.untilT then
                    pending[a] = nil
                    p = nil
                end
                local brain = ArmyBrains[a]
                if p == nil and brain ~= nil and not brain:IsDefeated()
                   and M.IsHumanArmy ~= nil
                   and not M.IsHumanArmy(a) then
                    local profile = 'adaptive'
                    if M.ProfileOf ~= nil then
                        profile = M.ProfileOf(a) or 'adaptive'
                    end
                    if doneIds[a] == nil then doneIds[a] = {} end
                    local ok, got, why = pcall(ACUAI.TryArmyEx, a, brain,
                        profile, doneIds[a])
                    if ok and got ~= nil then
                        bought[a] = (bought[a] or 0) + 1
                        doneIds[a][got] = true
                        pending[a] = { untilT = now + 150 }
                        LOG('LACU AI: army ' .. tostring(a) .. ' buys "'
                            .. tostring(got) .. '" (#'
                            .. tostring(bought[a]) .. ') t='
                            .. tostring(now))
                    elseif ok and why ~= nil then
                        -- дедуп по КЛАССУ причины (без цифр): эко-строка
                        -- меняется каждые 8 с и заваливала лог
                        local whyClass = string.gsub(tostring(why),
                            '%d', '#')
                        if told[a] ~= whyClass then
                            told[a] = whyClass
                            LOG('LACU AI: army ' .. tostring(a)
                                .. ' holds: ' .. tostring(why))
                        end
                    end
                end
            end
            end
        end
    end
end

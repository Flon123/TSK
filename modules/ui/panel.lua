-- =====================================================================
-- Research Mode - research panel (UI), Supreme Commander 2 styling, v7.
--
-- Big flask icon at the screen edge (draggable, position saved in
-- prefs) carrying a live balance badge: research points (RP economy)
-- or the kill bank (resource economy). A click opens the panel that
-- covers most of the screen.
--
-- Three pages (the last one is remembered):
--   UPGRADES - every upgrade on ONE page; the column count is picked
--              automatically (5..9) so everything fits without
--              scrolling; scrolling stays as a fallback for small
--              resolutions;
--   TIERS    - tech tier 2 / 3 cards (never accelerated by anything);
--   UNITS    - window with scrolling and filters, own parallel queue.
--
-- Footer: ONE progress bar row (the tech tier; buff and unit queues are
-- listed by the "QUEUES" expander) with a PAUSE button (nothing is
-- drained while paused) and a payment line; a global PAUSE ALL button;
-- an UPGRADES RESET; and a "QUEUES (n)" tab that opens the expander
-- overlay listing ALL THREE queues with a per-entry cancel (X) and
-- instant finish.
--
-- Dual economy (lobby option): RP or mass+energy. All prices, payment
-- lines and INSTANT labels switch automatically.
--
-- Hotkeys (category "Research Mode", actual bindings):
--   Ctrl-Alt-R      - show/hide the panel
--   Alt+1..8        - buy the upgrade of the slot (UPGRADES page only)
--   Shift-Alt+1..8  - cancel the upgrade of the slot
--   Alt+9 / Alt+0   - previous / next page
--
-- LMB on a card - queue the research (paid gradually while it runs),
-- RMB - cancel with a full refund of what was paid. The INSTANT button
-- of a queued buff/unit entry finishes it for the remainder x1.25
-- (tiers can never be rushed).
--
-- All player-facing text is localized through modules/loc.lua.
--
-- FA Lua: no % operator, no #, no goto, loop variables are not
-- captured by closures (copy them to locals); bar animation - OnFrame.
-- =====================================================================

local UIUtil        = import('/lua/ui/uiutil.lua')
local LayoutHelpers = import('/lua/maui/layouthelpers.lua')
local Bitmap        = import('/lua/maui/bitmap.lua').Bitmap
local Group         = import('/lua/maui/group.lua').Group
local Dragger       = import('/lua/maui/dragger.lua').Dragger
local Slider        = import('/lua/maui/slider.lua').Slider
local Edit          = import('/lua/maui/edit.lua').Edit

-- v67+ desk fixes (owner order 2026-10-18): multi-order and multi-
-- cancel (shift x5 / ctrl+shift x50), the ctrl+LMB order popup with a
-- 1-50 slider and a numeric field, and the per-buff RESET button.
LOG('Research Mode: v79 (24.10) online (pages OK - fixes: row strips no longer eat BUY/FIRE clicks, next-level prices on every row)')
local Prefs         = import('/lua/user/prefs.lua')

local DATA = import('/mods/tsk/data/researches.lua')

-- FAF import() returns the module SANDBOX (module-scope globals) and
-- discards the chunk's return value - that is why loc.lua exposes its
-- helpers as module globals. Do NOT call T()/TF() at file scope below:
-- if loc.lua is ever unreachable again, that call aborts the load of
-- the whole panel (the v7 outage - flask icon, hotkeys and everything
-- disappeared, silently, behind a pcall).
local LOC  = import('/mods/tsk/modules/loc.lua')

-- v78: the SUPPORT/ABILITY page targeting runs through the engine ping
-- command mode (LMB = fire at the point, RMB = cancel). The pages
-- themselves are built NATIVELY in BuildAbilitiesWindow below - the
-- separate abilityui module of v74-v76 never produced a single log
-- trace of its build and the pages stayed empty; native helpers (the
-- same CT/Track/TexBg every other page uses) leave no room for
-- sandbox/module surprises.
local cmdMode = import('/lua/ui/game/commandmode.lua')

-- v70: everything from the v69 TEMPLATES window lives in this table
-- (TPL.SyncBuffPowerOf joined it too). FA Lua 5.0 caps a chunk at 200
-- locals; the flat Tpl*/TPL_* locals pushed panel.lua to 204 in v69
-- and the whole file stopped compiling - the panel vanished.
local TPL = {}

local KeyMapper = import('/lua/keymap/keymapper.lua')

local ICON_DIR = '/mods/tsk/textures/icons/'
local LAUNCHER = '/mods/tsk/textures/tskhbar/research_btn_up.dds'

local LAUNCHER_PREF = 'ResearchModeIcon'
local PANEL_PREF    = 'ResearchModePanel'
local EXPANDER_PREF = 'ResearchModeExpander'   -- v20 side window place
local LABS_WIN_PREF  = 'ResearchModeLabsWin'   -- v48 labs window place
local LABS_ICON_PREF = 'ResearchModeLabsIcon'  -- v48 observer launcher place

-- Shorthands into the localization module.
local function T(key) return LOC.T(key) end
local function TF(key, a) return LOC.TF(key, a) end
local function TF2(key, a, b) return LOC.TF2(key, a, b) end
local function TF3(key, a, b, c) return LOC.TF3(key, a, b, c) end
local function TF4(key, a, b, c, d) return LOC.TF4(key, a, b, c, d) end
local function SEP() return T('sep') end
local function SEC() return T('sec_short') end

-- ---------------------------------------------------------------------
-- Hotkeys of the mod (category "Research Mode" in the controls list,
-- F1). A default is assigned only to an action with no existing bind -
-- the player's choice is never touched.
-- ---------------------------------------------------------------------

local MOD_PANEL = '/mods/tsk/modules/ui/panel.lua'

-- Hotkey entries carry the localization KEY (dkey + optional darg);
-- the visible description is resolved lazily in RegisterHotkey(). No
-- localization call may happen at file scope - see the LOC import note
-- above (a load-time T() call is what killed the panel in v7).
local HOTKEYS = {
    { id = 'researchmode_toggle', key = 'Ctrl-Alt-R', dkey = 'hk_toggle',
      cmd  = 'UI_Lua import("' .. MOD_PANEL .. '").TogglePanel()' },
}

for i = 1, 8 do
    table.insert(HOTKEYS, {
        id   = 'researchmode_buy_' .. tostring(i),
        key  = 'Alt-' .. tostring(i),
        dkey = 'hk_buy', darg = tostring(i),
        cmd  = 'UI_Lua import("' .. MOD_PANEL .. '").HotBuy(' .. tostring(i) .. ')',
    })
end

for i = 1, 8 do
    table.insert(HOTKEYS, {
        id   = 'researchmode_cancel_' .. tostring(i),
        key  = 'Shift-Alt-' .. tostring(i),
        dkey = 'hk_cancel', darg = tostring(i),
        cmd  = 'UI_Lua import("' .. MOD_PANEL .. '").HotCancel(' .. tostring(i) .. ')',
    })
end

table.insert(HOTKEYS, {
    id = 'researchmode_tab_prev',
    key = 'Alt-9',
    dkey = 'hk_prev',
    cmd = 'UI_Lua import("' .. MOD_PANEL .. '").HotTab(-1)',
})
table.insert(HOTKEYS, {
    id = 'researchmode_tab_next',
    key = 'Alt-0',
    dkey = 'hk_next',
    cmd = 'UI_Lua import("' .. MOD_PANEL .. '").HotTab(1)',
})

-- ---------------------------------------------------------------------
-- Palette
-- ---------------------------------------------------------------------

-- Common (dark SC2 style with a cold glow)
local COL = {
    bg       = 'e80a0a12',
    head     = 'ff161626',
    body     = 'ff0d0d18',
    btnBg    = 'ff151526',
    btnHover = 'ff232340',
    btnOff   = 'ff101020',
    border   = 'ff2e2e4c',
    accent   = 'ff58a6ff',
    text     = 'ffc8c8d6',
    dim      = 'ff8a8a9e',
    good     = 'ffe6e6f0',
    bad      = 'ffd07878',
    maxed    = 'ff6a6a7c',
    queued   = 'ff44cc66',
    barBg    = 'ff1d1d32',
    danger   = 'ffe05555',
    dangerBg = 'ff3a1218',
    afford   = 'ffa0e0a0',   -- price when affordable
    instantBg = 'ff3a2a10',  -- INSTANT button (amber)
    instant  = 'ffffc93c',
    pauseOn  = 'ff2a3a1a',   -- PAUSE button in the pressed state
}

-- Category glow (frames, underlines, progress bars)
local TINT = {
    LAND = 'ff6ee86e',
    AIR  = 'ff5bd7ff',
    NAVY = 'ff6e9bff',
    BASE = 'ffffb35b',
    ACU  = 'ffffd94c',
    ECON = 'ff4ce0c0',
    INTEL = 'ffd9dcff',   -- silver-lavender, distinct from every domain
    SPEC = 'ffc06bff',
    TIER = 'ffff5c5c',
    UNIT = 'ffff6ec7',
}

-- Faction neon colors for the RP badge (player decision 2026-09-24:
-- electric / lime / scarlet / amber, gold as the fallback).
local RP_COL = {
    UEF      = 'ff3fa9f5',
    Aeon     = 'ff7cfc00',
    Cybran   = 'ffff3b4e',
    Seraphim = 'ffffc93c',
}
local RP_COL_DEF = 'ffffd24c'

-- Faction-colored atom icon for the badge.
local RP_ICON = {
    UEF      = ICON_DIR .. 'rp_uef.png',
    Aeon     = ICON_DIR .. 'rp_aeon.png',
    Cybran   = ICON_DIR .. 'rp_cybran.png',
    Seraphim = ICON_DIR .. 'rp_sera.png',
}
local RP_ICON_DEF = ICON_DIR .. 'rp_def.png'

-- ---------------------------------------------------------------------
-- SC2-style skins (owner request 2026-09-25: "a more modern interface,
-- with shadows, gloss, depth - like the research panel in Supreme
-- Commander 2"). MAUI cannot draw gradients from code, so the looks
-- live in generated textures under textures/ui/ (rounded corners,
-- vertical gradients, a gloss band on top and an inner bottom shadow).
-- Every application is guarded: a missing file falls back to the plain
-- palette color, the mod keeps working with solid colors.
-- ---------------------------------------------------------------------

local UI_TEX_DIR = '/mods/tsk/textures/ui/'

-- Texture background with a solid-color fallback.
local function TexBg(ctrl, name, fallback)
    if ctrl == nil then return end
    local ok = pcall(function()
        ctrl:SetTexture(UI_TEX_DIR .. name .. '.png')
    end)
    if not ok then ctrl:SetSolidColor(fallback) end
end

-- Card skin states. IMPORTANT: card bitmaps are textured, so state
-- changes must NEVER call SetSolidColor on them (that would drop the
-- texture and leave a flat rectangle after the first Refresh).
local function CardSkin(ctrl, mode)
    if ctrl == nil or IsDestroyed(ctrl) then return end
    if mode == 'hover' then
        TexBg(ctrl, 'card_hover', COL.btnHover)
    elseif mode == 'off' then
        TexBg(ctrl, 'card_off', COL.btnOff)
    else
        TexBg(ctrl, 'card_bg', COL.btnBg)
    end
end

-- Hexagonal icon frame states (the hex-hybrid upgrade cards; same
-- texture-only rule as CardSkin - never SetSolidColor on these).
local function HexSkin(ctrl, mode)
    if ctrl == nil or IsDestroyed(ctrl) then return end
    if mode == 'hover' then
        TexBg(ctrl, 'hex_hover', COL.btnHover)
    elseif mode == 'off' then
        TexBg(ctrl, 'hex_off', COL.btnOff)
    else
        TexBg(ctrl, 'hex_bg', COL.btnBg)
    end
end

-- Glass highlight strip over the upper half of a progress fill: the
-- fill keeps its solid tint, the overlay adds the SC2 gloss. Width
-- follows the fill automatically (FillParent), height is half of it.
local function BarGloss(fill, halfH)
    if fill == nil then return nil end
    local gloss = Bitmap(fill)
    gloss:SetSolidColor('46FFFFFF')
    LayoutHelpers.FillParent(gloss, fill)
    LayoutHelpers.SetHeight(gloss, halfH)
    gloss:DisableHitTest()
    LayoutHelpers.DepthOverParent(gloss, fill, 2)
    return gloss
end

-- Panel fonts: Trebuchet MS - rounder and "informal" next to the stern
-- Arial; the bold cut has both larger and softer letters.
local FONT_H = 'Trebuchet MS'   -- big headers (bold)
local FONT_B = 'Trebuchet MS'   -- labels, numbers, statuses (bold)
local FONT_R = 'Trebuchet MS'   -- plain small text

-- ---------------------------------------------------------------------
-- Scale (owner request 2026-09-25: "the font on BUFFS/UNITS is terribly
-- small"). All UI metrics below are fixed pixels, so on a 1440p screen
-- everything designed at 1080p renders ~25% smaller - that was the root
-- cause. FS is the resolution scale (1 at 1080p, capped at 2), set in
-- Build(). F() scales a FONT and additionally boosts it by 1.45 (the
-- owner asked for clearly larger text, not just proportional restore);
-- M() scales a layout metric (sizes, offsets, paddings).
-- ---------------------------------------------------------------------
local FS = 1
-- v22 owner sliders (settings window behind the gear in the panel
-- header): extra multipliers ON TOP of the resolution scale, persisted
-- in the profile prefs. cell scales EVERY layout metric, font scales
-- every text. They are baked in at BUILD time - releasing a slider
-- schedules a full UI rebuild (ApplyScale), F()/M() need no other
-- change. Continuous 60..200 per the owner decision 2026-09-30.
-- v24 defaults (owner order 2026-10-01): 60% cells / 60% font.
local SCALE = { cell = 0.6, font = 0.6 }
local SCALE_PREF = 'ResearchModeScale'
-- v24 forced one-time reset: profiles saved by v22/v23 (or missing the
-- stamp) are rewritten to the new defaults once; whatever the player
-- picks AFTER that is respected as usual (owner decision 2026-10-01).
local SCALE_VER = 24

local function ScaleClamp(v)
    if v == nil then return 1 end
    v = tonumber(v) or 1
    if v < 0.6 then v = 0.6 end
    if v > 2.0 then v = 2.0 end
    return v
end

local function SaveScale()
    pcall(function()
        Prefs.SetToCurrentProfile(SCALE_PREF,
            { v = SCALE_VER, cell = SCALE.cell, font = SCALE.font })
        SavePreferences()
    end)
end

local function LoadScale()
    local p = nil
    pcall(function() p = Prefs.GetFromCurrentProfile(SCALE_PREF) end)
    if type(p) == 'table' and p.v == SCALE_VER then
        SCALE.cell = ScaleClamp(p.cell)
        SCALE.font = ScaleClamp(p.font)
    else
        -- v24 one-time reset to the new defaults (see the note above)
        SCALE.cell = 0.6
        SCALE.font = 0.6
        SaveScale()
    end
end

local function F(n) return math.floor(n * FS * 1.45 * SCALE.font + 0.5) end
local function M(n) return math.floor(n * FS * SCALE.cell + 0.5) end

-- Text factory: every label in this file is created through CT() so the
-- size always carries the scale. Plain pass-through besides the size.
local function CT(parent, text, size, font, shadow)
    return UIUtil.CreateText(parent, text, F(size), font, shadow)
end

-- Panel pages (the last opened one is remembered). Owner order 01.12:
-- the RM-only BUFF/ABILITY/SUPPORT tabs left the tab row - the panel
-- carries the TSK pages (tiers, units) plus the economy spending
-- sliders brought back from the old compact research panel.
local PAGES = {
    { key = 'ECON',    tabKey = 'page_econ' },
    { key = 'TIER',    tabKey = 'page_tiers' },
    { key = 'UNIT',    tabKey = 'page_units' },
}

-- Section order on the UPGRADES page. Land / air / navy are SPLIT back
-- into their own sections (owner order 2026-09-25: "why did you merge
-- them? I did not ask for that - split them back"); veterancy sits in
-- its domain section. 8 sections since v27 (+INTEL sensors), the page
-- scrolls when tall.
local BUFF_ORDER = { 'LAND', 'AIR', 'NAVY', 'BASE', 'ACU', 'ECON', 'INTEL', 'SPEC' }

local PAGE_TINT = {
    ECON    = COL.accent,
    BUFF    = COL.accent,
    ABILITY = 'ffb06cf5',
    SUPPORT = 'ffff8c5a',
    TIER    = TINT.TIER,
    UNIT    = TINT.UNIT,
}

local L = {
    -- W/H and card sizes are recomputed in Build() from the screen
    -- resolution (v26: the panel defaults to the FULL screen, the size
    -- saved by the corner resize handle overrides it); safe fallback
    -- values here.
    W = 640, H = 452,
    HEAD = 46, TABS = 36, FOOT = 110, PAD = 12,

    COLS = 4,
    BAR_W = 138, BAR_H = 14,

    ICON_SZ = 64,     -- flask icon at the screen edge (halved, owner
                      -- order 2026-09-25 night: "the research icon is
                      -- too big - make it two times smaller")
}

local S = {
    built     = false,
    isReplay  = false,
    keyDone   = false,
    page      = 'ECON',   -- last opened page is remembered
    panelOpen = false,
    tick      = nil,
    tickAt    = 0,
    lastClick = 0,
    resetArmed = 0,
    hintShown = '',
    legendShown = '',
    tintShown  = '',
    badgeFac   = '',   -- faction whose atom sits on the badge

    cfg        = nil,   -- effective lobby settings (Sync.RSR.Cfg)
    costSynced = false, -- price multiplier applied to the local DATA copy
    rateM      = 15,    -- research spending rate, mass %
    rateE      = 15,    -- research spending rate, energy %
    econSent   = false, -- rates pushed to the sim at least once
    lastInstant = 0,    -- INSTANT button debounce

    -- v20 page cache: tabs and pages are built ONCE, a switch only
    -- flips the visibility of the three persistent window containers
    -- (the old destroy-and-rebuild per tab click was the tab lag the
    -- owner reported 2026-09-30)
    pageBuilt = {},     -- { buff = true, unit = true, tier = true }
    tierWin   = nil,    -- persistent TIER page container
    unitChips = {},     -- filter chips, re-skinned in place (no rebuild)

    tierRows   = {},    -- tier id -> card elements
    buffRows   = {},    -- buff id -> card elements (visible)
    buffItems  = nil,   -- flat list of the UPGRADES page (headers+cards)
    buffWin    = nil,   -- upgrades window built
    buffCards  = {},    -- rebuildable elements of the UPGRADES page

    unitRows   = {},    -- 'U_'..id -> unit card elements
    unitWin    = nil,   -- units window built
    unitCards  = {},    -- rebuildable unit cards (scroll)
    unitView   = nil,   -- filtered unit list
    unitScroll = 0,     -- index of the first visible entry
    unitDefaults = nil, -- v27: UNITS filters already defaulted this game
    unitFTech  = 0,     -- tech filter (0 = all)
    unitFFac   = '',    -- faction filter ('' = all)
    unitFCat   = '',    -- category filter (v99): ''/'EXP_LAND'/'EXP_AIR'/'EXP_NAVY'/'EXP_STRUCT'/'ECON'/'DEF'/'SUP'/'LAND'/'AIR'/'NAVY'
    unitPauseLocal = nil, -- local mirror of the units pause (until Sync)
    unitCountTx = nil,  -- researched counter
    unitScrollTx = nil, -- scroll label

    -- queue expander (footer tab)
    expandOpen   = false,
    expandWin    = nil,
    expandCards  = {},
    expandTab    = nil,
    expandTx     = nil,
    expandShown  = -1,  -- total shown on the tab (cache)
    expandScrollY = 0,  -- pixel offset of the queue list (wheel, v18)

    -- v48: LABS window - the per-player research overview (observer
    -- mode). One window, two entry points: the LABS button in the
    -- panel header (player mode) and a standalone launcher icon at the
    -- screen edge (observer / replay mode, where the panel is not
    -- built at all - GetFocusArmy() == -1 skips Build()).
    labsOpen    = false,
    labsWin     = nil,
    labsCards   = {},   -- rebuildable rows of the labs window
    labsExpand  = -1,   -- army index whose queues are expanded
    labsScrollY = 0,    -- wheel offset (v18 expander idiom)
    labsIcon    = nil,  -- observer-mode launcher button
    labsBtn     = nil,  -- header LABS button; v50: gone in player mode
    labsBtnTx   = nil,
    labsLogged  = false, -- v48 one-shot boot marker (game log)

    -- v56: TRANSFER window - a one-shot gift of a percentage of the
    -- current research currency to an ALLY (owner order 2026-10-07,
    -- queue task 3; percent sliders like the FAF resource-gift panel)
    trOpen      = false,
    trWin       = nil,
    trCards     = {},   -- persistent chrome of the transfer window
    trRows      = {},   -- rebuildable per-ally rows
    trRowTx     = {},   -- ally index -> his stock text (live refresh)
    trKey       = nil,  -- compact key of the ally set (rebuild trigger)
    trYouTx     = nil,  -- "your balance" line
    trBtn       = nil,  -- header button (left of the gear)
    trBtnTx     = nil,

    -- v69 (queue task 16): TEMPLATES window - presets and the local
    -- queue editor. tplMark registers the badges on the buff cards so
    -- TPL.UpdateMarks can light up the template path in place.
    tplOpen     = false,
    tplWin      = nil,
    tplBtn      = nil,  -- header button (left of the transfer one)
    tplBtnTx    = nil,
    tplMark     = {},   -- buff id -> badge control on its card
    tplCards    = {},   -- persistent chrome of the templates window
    tplRowCards = {},   -- rebuildable rows of the editor

    icon       = nil,   -- flask mini-icon
    iconBorder = nil,
    badgeTx    = nil,   -- balance on the flask
    badgeIcon  = nil,   -- atom on the flask
    panel      = nil,
    win        = nil,   -- [RMv90] maui Window - рамка панели (скин миникарты)
    head       = nil,
    body       = nil,
    hintTx     = nil,
    rpTx       = nil,   -- balance in the header
    rateTx     = nil,   -- RP/s income in the header
    bpTx       = nil,   -- army build power in the header
    closeBtn   = nil,
    closeTx    = nil,
    ticker     = nil,   -- invisible control for OnFrame

    legendTx   = nil,
    headLine   = nil,
    resetBtn   = nil,
    resetTx    = nil,
    pauseAllBtn = nil,
    pauseAllTx  = nil,

    -- Footer: ONE universal progress row (v71: the tech tier only -
    -- the v18 seven-row variant overlapped once buff slots went
    -- parallel; buff and unit queues live in the expander window).
    -- The row hides without an entry and the footer height follows.
    -- S.footRow[i] = { pauseBtn, pauseTx, barBg, fill, barTx, payTx,
    -- curQName } - curQName is the pause target of the entry currently
    -- shown in the row ('tier1'), kept by Refresh.
    footRow    = {},
    barW       = 300,

    tabs   = {},   -- key -> { bmp, tx, line }
    parts  = {},   -- rebuildable (tabs and pages)
}

-- ---------------------------------------------------------------------
-- Helpers
-- ---------------------------------------------------------------------

local function SavePlacement(pref, ctrl)
    pcall(function()
        if ctrl == nil or IsDestroyed(ctrl) then return end
        Prefs.SetToCurrentProfile(pref, {
            x = math.floor(ctrl.Left()),
            y = math.floor(ctrl.Top()),
        })
        SavePreferences()
    end)
end

local function LoadPlacement(pref)
    local p = nil
    pcall(function() p = Prefs.GetFromCurrentProfile(pref) end)
    if type(p) ~= 'table' then return nil end
    return p
end

-- ---------------------------------------------------------------------
-- [RMv90] каркас окна = ТАК ЖЕ, КАК ТАБЛИЦА RQ (владелец 13.11: «переде-
-- лай таблицу RM также как таблицу RQ»): maui Window со скином ваниль-
-- ной миникарты (/game/mini-map-brd - тот же класс и скин, что в
-- minimap.lua), тайтлбар с крестиком, драг за заголовок, ресайз за
-- края/углы, позиция в собственном префе окна.
--
-- ВСЁ НОВОЕ - ГЛОБАЛАМИ МОДУЛЯ (паттерн ToggleSettings/ShowRPTooltip):
-- BuildPanel сидит на 30/32 апвелью (кап Lua 5.0 = 32, билд v22 умирал
-- на компиляции) - локал здесь сдвинул бы его за кап.
-- S.panel остаётся КОНТЕЙНЕРОМ КОНТЕНТА внутри клиентской области
-- окна: каждый якорь страниц/футера ниже читает S.panel.* и не меняет
-- координат. Синк контента/окна - как в RQ (boot-урок: функции,
-- зовущиеся из рендеров, объявлять ВЫШЕ вызовов).
-- ---------------------------------------------------------------------
RM_WinCls = import('/lua/maui/window.lua').Window
RM_WINSKIN = {
    tl = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_ul.dds'),
    tr = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_ur.dds'),
    tm = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_horz_um.dds'),
    ml = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_vert_l.dds'),
    m  = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_m.dds'),
    mr = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_vert_r.dds'),
    bl = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_ll.dds'),
    bm = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_lm.dds'),
    br = UIUtil.UIFile('/game/mini-map-brd/mini-map_brd_lr.dds'),
    borderColor = 'ff415055',
}
RM_IX = 10   -- рамка слева+справа (5+5)
RM_IY = 35   -- тайтлбар + рамка снизу (30+5)
RM_WIN_PREF = 'ResearchModePanelWin'

-- Фон/окантовка как у интерфейса фракции: тот же скин, что у уже работающих
-- окон TSK (панель юнита, компактная панель исследований) --
-- UIUtil.SkinnableFile('/game/orders-panel/order-panel_bmp.dds') сам
-- подхватывает скин текущей фракции. Глобалы модуля: BuildPanel сидит на
-- 30/32 апвелью (кап Lua 5.0), новые ссылки только через глобалы.
RM_FactionTex = function()
    return UIUtil.SkinnableFile('/game/orders-panel/order-panel_bmp.dds')
end

function RM_TexFaction(ctrl, fallback)
    if ctrl == nil or IsDestroyed(ctrl) then return end
    local ok = pcall(function()
        ctrl:SetTexture(RM_FactionTex())
    end)
    if not ok and fallback then ctrl:SetSolidColor(fallback) end
end

-- Окантовка окна скином фракции: движковые биты рамки миникарты прячем,
-- фракционная текстура лежит ПОД контентом (ClientGroup рисуется сверху).
function RM_FactionFrame(win)
    if win == nil or IsDestroyed(win) then return end
    pcall(function()
        for _, k in {'window_tl', 'window_tr', 'window_tm', 'window_ml',
                     'window_m', 'window_mr', 'window_bl', 'window_bm', 'window_br'} do
            local b = win[k]
            if b then b:SetAlpha(0, true) end
        end
        local frame = Bitmap(win)
        frame:SetTexture(RM_FactionTex())
        LayoutHelpers.FillParent(frame, win)
        frame:DisableHitTest()
        local wg = rawget(win, '_windowGroup')
        if wg then
            frame.Depth:Set(function() return wg.Depth() - 1 end)
        else
            frame.Depth:Set(1)
        end
    end)
end

-- Контент задал размер (ресайз-обработки/пересчёт L) - окно следует.
function RMSyncWindow()
    if S.win ~= nil and not IsDestroyed(S.win) then
        S.win.Right:Set(S.win.Left() + L.W + RM_IX)
        S.win.Bottom:Set(S.win.Top() + L.H + RM_IY)
    end
end

-- Рамку ресайзнули за край - контент (L.W/L.H) следует за окном.
function RMSyncContent()
    if S.win == nil or IsDestroyed(S.win) then return end
    L.W = S.win.Width() - RM_IX
    L.H = S.win.Height() - RM_IY
end

-- Позиция/размер окна - в его собственный преф (top/left/right/bottom).
function RMSaveWindow()
    if S.win ~= nil and not IsDestroyed(S.win) then
        S.win:SaveWindowLocation()
        pcall(function() SavePreferences() end)
    end
end

-- Apply a saved position, keeping the control inside the screen.
local function ApplyPlacement(ctrl, pref, defX, defY)
    local root = GetFrame(0)
    local saved = LoadPlacement(pref)
    local x, y = defX, defY
    if saved ~= nil and type(saved.x) == 'number' and type(saved.y) == 'number' then
        x, y = saved.x, saved.y
    end
    local fw, fh = root.Width(), root.Height()
    local cw = ctrl.Width()
    local ch = ctrl.Height()
    if x > fw - cw - 4 then x = fw - cw - 4 end
    if y > fh - ch - 4 then y = fh - ch - 4 end
    if x < 0 then x = 0 end
    if y < 0 then y = 0 end
    ctrl.Left:Set(x)
    ctrl.Top:Set(y)
end

-- v26: persist the panel SIZE (the minimap-style corner resize handle,
-- owner order 2026-10-01: "panel on the full screen, resizable by the
-- corner like the minimap"). x/y ride along so the position survives a
-- size-only change. A module-scope GLOBAL on purpose: the resize handle
-- handler lives inside BuildPanel (32-upvalue cap, see the SndWin note)
-- and must not take Prefs/SavePlacement as upvalues.
function SavePanelSize(w, h)
    local saved = LoadPlacement(PANEL_PREF)
    local x, y
    if saved ~= nil then
        x, y = saved.x, saved.y
    end
    pcall(function()
        Prefs.SetToCurrentProfile(PANEL_PREF, {
            x = x, y = y,
            w = math.floor(tonumber(w) or 0),
            h = math.floor(tonumber(h) or 0),
        })
        SavePreferences()
    end)
end

-- v20: clip a footer bar label to its bar width. FA UI has no text
-- measurement, so the glyph width is estimated from the font size
-- (bold 14 -> ~7 px per average glyph). The cut is rolled back to a
-- UTF-8 boundary so a Russian name never shows a broken half-char.
local function ClipBarText(s, px)
    if s == nil then return '' end
    local maxChars = math.floor(px / M(7))
    if maxChars < 8 then maxChars = 8 end
    if string.len(s) <= maxChars then return s end
    local cut = string.sub(s, 1, maxChars)
    while string.len(cut) > 4 do
        local b = string.byte(string.sub(cut, -1))
        if b ~= nil and b >= 0x80 then
            cut = string.sub(cut, 1, -2)
        else
            break
        end
    end
    return cut .. '...'
end

local function Fmt1(v)
    if v == nil then return '?' end
    if v < 0 then v = 0 end
    local frac = math.floor((v - math.floor(v)) * 10 + 0.5)
    if frac >= 10 then
        return tostring(math.floor(v) + 1) .. '.0'
    end
    return tostring(math.floor(v)) .. '.' .. tostring(frac)
end

-- Number format: digit groups separated by spaces ("12 450").
-- Player decision 2026-09-24.
local function FmtRP(v)
    if v == nil then return '?' end
    if v < 0 then v = 0 end
    local n = math.floor(v + 0.5)
    local s = tostring(n)
    local len = string.len(s)
    if len <= 3 then return s end
    local out = ''
    local c = 0
    for i = len, 1, -1 do
        if c == 3 then
            out = ' ' .. out
            c = 0
        end
        out = string.sub(s, i, i) .. out
        c = c + 1
    end
    return out
end

-- Blending of 'ffRRGGBB' colors (t=0 -> a, t=1 -> b).
local function HexRGB(c)
    local r = tonumber(string.sub(c, 3, 4), 16) or 0
    local g = tonumber(string.sub(c, 5, 6), 16) or 0
    local b = tonumber(string.sub(c, 7, 8), 16) or 0
    return r, g, b
end

local function Mix(a, b, t)
    local r1, g1, b1 = HexRGB(a)
    local r2, g2, b2 = HexRGB(b)
    local r = math.floor(r1 + (r2 - r1) * t + 0.5)
    local g = math.floor(g1 + (g2 - g1) * t + 0.5)
    local b = math.floor(b1 + (b2 - b1) * t + 0.5)
    return string.format('ff%02x%02x%02x', r, g, b)
end

-- v24 upvalue economy: a precomputed tint for the QUEUES tab, kept as
-- a module-scope GLOBAL (NO `local`!). BuildPanel sits at the Lua 5.0
-- cap of 32 upvalues: a file-scope LOCAL constant would cost it one
-- upvalue exactly like the Mix() call did - only a global is free.
EXPAND_TAB_TINT = Mix(COL.btnBg, COL.accent, 0.35)

-- RP color of this army (faction neon, gold fallback).
local function RpColor(t)
    if t ~= nil and t.faction ~= nil then
        return RP_COL[t.faction] or RP_COL_DEF
    end
    return RP_COL_DEF
end

-- Actual key binding of an action, or nil.
local function CurrentKey(action)
    local key = nil
    pcall(function() key = KeyMapper.GetCurrentKeyBinding(action) end)
    if key == nil or key == false or key == '' then return nil end
    return key
end

-- Key for display on the panel: 'Alt-3' -> 'Alt+3'.
local function KeyText(action)
    local key = CurrentKey(action)
    if key == nil then return '' end
    local s = string.gsub(key, '%-', '+')
    return s
end

local function MyArmy()
    local army = GetFocusArmy()
    if army == nil or army == -1 then return nil end
    return army
end

local function MyTick()
    if S.tick == nil then return nil end
    local army = MyArmy()
    if army == nil then return nil end
    return S.tick[army], army
end

-- v22 FAF interface sounds (owner order 2026-09-30: "standard FAF
-- sounds"; menu decision: clicks + research finished, NOT failures).
-- Cue names verified against the shipped FAF corpus (Interface bank -
-- the same calls button.lua makes).
local CUE_CLICK = 'UI_MFD_Click'          -- action button clicks
local CUE_TAB   = 'UI_Tab_Click_01'       -- page tab switches
local CUE_OPEN  = 'UI_Score_Window_Open'  -- a window opens
local CUE_CLOSE = 'UI_Score_Window_Close' -- a window closes
local CUE_DONE  = 'UI_Skirmish_Map_Select' -- one of our researches finished
local function Snd(cue)
    pcall(function()
        PlaySound(Sound({ Cue = cue, Bank = 'Interface' }))
    end)
end

-- UPVALUE BUDGET (v23 outage fix): Lua 5.0 caps a function at 32
-- upvalues, and a nested closure PROMOTES every file-scope local it
-- touches into the upvalue set of EVERY enclosing prototype. BuildPanel
-- already sat near the cap, the v22 handlers added Snd/CUE_OPEN/
-- CUE_CLOSE/ToggleSettings, and the whole chunk stopped compiling -
-- "too many upvalues (limit=32)" (game_27879878) - so the flask icon
-- and the panel vanished completely. This helper is deliberately a
-- module-scope GLOBAL (like TogglePanel): calling it from big builder
-- functions adds ZERO upvalues to them.
function SndWin(open)
    if open then Snd(CUE_OPEN) else Snd(CUE_CLOSE) end
end

-- count > 1 (shift+LMB on a buff card, v13) queues that many levels of
-- the research at once; the sim re-checks the cap on every copy.
-- v81: the click throttle is PER-ID (owner report 25.10: «исследуются
-- только после нескольких кликов»). The v13 form shared ONE timestamp
-- for every BUY button of the panel, so buying two abilities in a row
-- silently dropped the second click; rapid browsing killed whole
-- salvos of purchases.
local function SendBuy(id, count)
    if S.isReplay then return end
    local army = MyArmy()
    if army == nil then return end
    local now = GetGameTimeSeconds()
    if S.lastBuy == nil then S.lastBuy = {} end
    if now - (S.lastBuy[id] or 0) < 0.25 then return end
    S.lastBuy[id] = now
    if count == nil then count = 1 end
    Snd(CUE_CLICK)
    pcall(function()
        SimCallback({ Func = 'RSR_Buy',
            Args = { army = army, id = id, count = count } })
    end)
end

-- count > 1 (v68, owner order 2026-10-18: shift+RMB x5 /
-- ctrl+shift+RMB x50) cancels several copies of the same research;
-- the sim stops at the first copy it cannot find.
local function SendCancel(id, count)
    if S.isReplay then return end
    local army = MyArmy()
    if army == nil then return end
    Snd(CUE_CLICK)
    pcall(function()
        SimCallback({ Func = 'RSR_Cancel',
            Args = { army = army, id = id, count = count or 1 } })
    end)
end

-- Cancel an EXACT queue entry (the per-entry X of the expander):
-- q = 'buff' / 'tier' / 'unit', idx = 1-based index in that queue.
local function SendCancelIdx(q, idx)
    if S.isReplay then return end
    local army = MyArmy()
    if army == nil then return end
    Snd(CUE_CLICK)
    pcall(function()
        SimCallback({ Func = 'RSR_CancelIdx',
            Args = { army = army, q = q, idx = idx } })
    end)
end

local function SendReset()
    if S.isReplay then return end
    local army = MyArmy()
    if army == nil then return end
    Snd(CUE_CLICK)
    pcall(function()
        SimCallback({ Func = 'RSR_Reset', Args = { army = army } })
    end)
end

-- v68 (owner order 2026-10-18, task 3): reset ONE upgrade - the RESET
-- button under a buff card. The sim refunds exactly like the full
-- reset (queue entries 100%, finished levels 80%).
local function SendResetOne(id)
    if S.isReplay then return end
    local army = MyArmy()
    if army == nil then return end
    Snd(CUE_CLICK)
    pcall(function()
        SimCallback({ Func = 'RSR_ResetOne',
            Args = { army = army, id = id } })
    end)
end

-- Instant finish of a buff/unit queue entry for the remainder x1.25.
local function SendInstant(id)
    if S.isReplay then return end
    local army = MyArmy()
    if army == nil then return end
    local now = GetGameTimeSeconds()
    if now - S.lastInstant < 0.4 then return end
    S.lastInstant = now
    Snd(CUE_CLICK)
    pcall(function()
        SimCallback({ Func = 'RSR_Instant', Args = { army = army, id = id } })
    end)
end

-- Pause a queue ('buff' / 'tier' / 'unit') or ONE entry of it
-- ('buff1'..'buff10', 'tier1', 'unit1'... - a universal footer row
-- button). Without `set` - a toggle; with set (true/false) - an
-- absolute state (the "pause all" button).
local function SendPause(q)
    if S.isReplay then return end
    local army = MyArmy()
    if army == nil then return end
    Snd(CUE_CLICK)
    pcall(function()
        SimCallback({ Func = 'RSR_Pause', Args = { army = army, q = q } })
    end)
end

local function SendPauseSet(q, set)
    if S.isReplay then return end
    local army = MyArmy()
    if army == nil then return end
    Snd(CUE_CLICK)
    pcall(function()
        SimCallback({ Func = 'RSR_Pause',
            Args = { army = army, q = q, set = set } })
    end)
end


-- ---------------------------------------------------------------------
-- Units: names, descriptions, icons (UI side)
-- ---------------------------------------------------------------------

-- Unit display name. Hand-written table first (see data/unitnames.lua),
-- then the "Name - T<tech> Class" template from the blueprint:
-- Name = General.UnitName, then top-level Name, then Interface.HelpText;
-- Class = Description, then Interface.HelpText. Name == Class collapses
-- to "Name - T<tech>". Land mobile units get a "(Hover)"/"(Amphibious)"
-- tag from Categories when the class does not already mention it.
--
-- loc() is BULLETPROOF on purpose (owner report + game log 2026-09-25:
-- every name came out as the raw id): the old code ran all lookups in
-- ONE pcall and called the shadowed name LOC (the loc-MODULE TABLE, not
-- the engine function) - the throw killed the rest, name and class
-- stayed empty and the card fell back to the id. Every lookup is now
-- nil-safe and pcall-isolated (see loc() below).
local UNIT_NAMES = nil
local function UnitNameOf(bp, id, tech)
    if UNIT_NAMES == nil then
        pcall(function()
            UNIT_NAMES = import('/mods/tsk/data/unitnames.lua').UNIT_NAMES
        end)
    end
    if UNIT_NAMES ~= nil then
        if UNIT_NAMES[id] ~= nil then return UNIT_NAMES[id] end
        -- keys are runtime ids (lowercase, no "_unit" suffix) - the
        -- lowercased retry is insurance against uppercase ids
        local lid = string.lower(id)
        if UNIT_NAMES[lid] ~= nil then return UNIT_NAMES[lid] end
    end
    local function loc(s)
        if s == nil or s == '' then return '' end
        if type(s) ~= 'string' then return tostring(s) end
        -- panel.lua shadows the engine's global LOC with the loc-module
        -- import (line ~58): a bare LOC(s) called the module TABLE,
        -- threw, and killed every name lookup (cards fell back to raw
        -- ids - game log 2026-09-25). Reach the real one through _G and
        -- strip the "<LOC tag>text" prefix manually as the fallback.
        local f = _G.LOC
        if f ~= nil then
            local ok, l = pcall(f, s)
            if ok and l ~= nil and l ~= '' then return tostring(l) end
        end
        local v = string.gsub(s, '^<LOC[^>]*>', '')
        return v
    end
    local name = ''
    local class = ''
    if bp.General ~= nil then name = loc(bp.General.UnitName) end
    if name == '' then name = loc(bp.Name) end
    -- v90.2 (owner live test 05.11: "вместо названия - описание юнита"):
    -- units WITHOUT UnitName/Name (LegacyACU engineers, T1 storages,
    -- walls) fell through to Interface.HelpText - the long stat essay -
    -- as the card TITLE. The short type line (bp.Description) is the
    -- proper name stand-in; HelpText stays the last resort.
    if name == '' then name = loc(bp.Description) end
    if name == '' and bp.Interface ~= nil then
        name = loc(bp.Interface.HelpText)
    end
    class = loc(bp.Description)
    if class == '' and bp.Interface ~= nil then
        class = loc(bp.Interface.HelpText)
    end
    if tech == nil then tech = 1 end
    if name == '' and class == '' then return tostring(id) end
    if name == '' then name = class end
    if class == '' or name == class then
        return name .. ' - T' .. tech
    end
    local tag = ''
    pcall(function()
        local cats = bp.Categories
        if cats ~= nil and table.find(cats, 'LAND') ~= nil
           and table.find(cats, 'STRUCTURE') == nil then
            if table.find(cats, 'HOVER') ~= nil and not string.find(class, 'Hover') then
                tag = ' (Hover)'
            elseif table.find(cats, 'AMPHIBIOUS') ~= nil and not string.find(class, 'Amphibious') then
                tag = ' (Amphibious)'
            end
        end
    end)
    return name .. ' - T' .. tech .. ' ' .. class .. tag
end

-- Short description: Description, then Interface.HelpText.
-- Same pcall-per-field armor as UnitNameOf (see the note there).
local function UnitDescOf(bp)
    local function loc(s)
        if s == nil or s == '' then return '' end
        if type(s) ~= 'string' then return tostring(s) end
        -- panel.lua shadows the engine's global LOC with the loc-module
        -- import (line ~58): a bare LOC(s) called the module TABLE,
        -- threw, and killed every name lookup (cards fell back to raw
        -- ids - game log 2026-09-25). Reach the real one through _G and
        -- strip the "<LOC tag>text" prefix manually as the fallback.
        local f = _G.LOC
        if f ~= nil then
            local ok, l = pcall(f, s)
            if ok and l ~= nil and l ~= '' then return tostring(l) end
        end
        local v = string.gsub(s, '^<LOC[^>]*>', '')
        return v
    end
    local d = loc(bp.Description)
    if d == '' and bp.Interface ~= nil then
        d = loc(bp.Interface.HelpText)
    end
    return tostring(d)
end

-- Unit icon: the stock build icon path, default when missing.
local function SetUnitIcon(ctrl, id)
    pcall(function()
        local f = UIUtil.UIFile('/icons/units/' .. id .. '_icon.dds', true)
        if f ~= nil and DiskGetFileInfo(f) then
            ctrl:SetTexture(f)
        else
            ctrl:SetTexture(UIUtil.UIFile('/icons/units/default_icon.dds'))
        end
    end)
end

-- ---------------------------------------------------------------------
-- Unit tooltip (owner design 2026-09-25; v42 stat block; v44 owner
-- order "the same menu as the buffs have"): on unit card hover the
-- FULL stat block plus the research price renders through the SAME
-- ShowInfoTooltip slot as the buff icons - one shared frame-rooted
-- tooltip with auto-fit width, separator bars and flip/clamp placement.
-- The dedicated unit-tooltip machinery (its own TT slot, fixed width)
-- is gone; the v20 lifecycle rules live on inside ShowInfoTooltip
-- (cached by id, hidden on mouse exit, destroyed on card rebuilds and
-- panel hide - see DestroyUnitCards / HidePanel / ApplyScale).
--
-- ShowInfoTooltip is defined further down the file, so it is FORWARD
-- DECLARED here and assigned by its definition below; the calls only
-- happen from event handlers, long after the whole file is loaded.
-- ---------------------------------------------------------------------
local ShowInfoTooltip   -- forward declaration (assigned below)

-- Sum of Damage * RateOfFire over the real weapons (death/teleport
-- weapons skipped via the same labels the sim side uses).
-- v42 (owner order 2026-10-02 evening): full stat block for the unit
-- research tooltip. The old aggregate DPS line is REPLACED by one block
-- PER WEAPON (damage, range, rate of fire), plus health, shield (dash
-- when none), speed, death damage (dash when none), build cost in both
-- resources and build time.
local function UnitStatLines(bp)
    local out = {}
    -- v46 FIX (owner report "the hover menu has no stat info at all"):
    -- SkipWeapons lives INSIDE CONFIG in researches.lua, but this line
    -- read DATA.SkipWeapons - a nonexistent MODULE-scope global. FAF's
    -- import() sandbox turns that read into a strict-env error; the
    -- pcall swallowed it silently BEFORE the first insert, the stat
    -- block came out EMPTY and the hover showed name/price/time only.
    -- Same nonexistent-global family as the v44/v45 fix, one level
    -- deeper. The pcall now logs, so this cannot stay invisible again.
    local ok, err = pcall(function()
        local skip = DATA.CONFIG.SkipWeapons or {}
        local dash = T('tt_none')

        -- health / shield / speed
        local hp = 0
        if bp.Defense ~= nil then hp = tonumber(bp.Defense.MaxHealth) or 0 end
        table.insert(out, TF('tt_hp', tostring(hp)))
        local shTxt = dash
        pcall(function()
            if bp.Defense ~= nil and bp.Defense.Shield ~= nil then
                local smh = tonumber(bp.Defense.Shield.ShieldMaxHealth)
                if smh ~= nil and smh > 0 then
                    shTxt = tostring(math.floor(smh + 0.5))
                end
            end
        end)
        table.insert(out, TF('tt_shield', shTxt))
        local spd = 0
        if bp.Physics ~= nil then spd = tonumber(bp.Physics.MaxSpeed) or 0 end
        table.insert(out, TF('tt_speed', string.format('%.1f', spd)))

        -- one block per weapon (death/teleport weapons are skipped:
        -- death is reported on its own line below)
        local w = bp.Weapon
        if w ~= nil then
            for i = 1, table.getn(w) do
                local wd = w[i]
                if wd ~= nil and not skip[wd.Label or ''] then
                    local nm = wd.DisplayName or wd.Label or '?'
                    nm = string.gsub(tostring(nm), '^<LOC[^>]*>', '')
                    local dmg = math.floor(tonumber(wd.Damage) or 0)
                    local rng = math.floor(tonumber(wd.MaxRadius) or 0)
                    local rof = tonumber(wd.RateOfFire) or 0
                    table.insert(out, TF4('tt_wpn', tostring(nm),
                        tostring(dmg), tostring(rng),
                        string.format('%.2f', rof)))
                end
            end
        end

        -- death damage: a FireOnDeath weapon (nuke-style deaths report
        -- their inner ring; plain deaths the direct damage)
        local deathTx = dash
        if w ~= nil then
            for i = 1, table.getn(w) do
                local wd = w[i]
                if wd ~= nil and wd.FireOnDeath == true then
                    local dn = tonumber(wd.Damage) or 0
                    local dr = tonumber(wd.DamageRadius) or 0
                    if dn <= 0 then
                        dn = tonumber(wd.NukeInnerRingDamage) or 0
                        dr = tonumber(wd.NukeInnerRingRadius) or dr
                    end
                    deathTx = tostring(math.floor(dn))
                        .. ' / ' .. tostring(dr)
                    break
                end
            end
        end
        table.insert(out, TF('tt_death', deathTx))

        -- build cost (both resources) and build time of the UNIT itself
        local bcm = 0
        local bce = 0
        local bct = 0
        pcall(function()
            if bp.Economy ~= nil then
                bcm = tonumber(bp.Economy.BuildCostMass) or 0
                bce = tonumber(bp.Economy.BuildCostEnergy) or 0
                bct = tonumber(bp.Economy.BuildTime) or 0
            end
        end)
        table.insert(out, TF2('tt_cost', tostring(bcm), tostring(bce)))
        table.insert(out, TF('tt_bt', tostring(bct)))
    end)
    if not ok then
        LOG('Research Mode: unit stat block failed: ' .. tostring(err))
    end
    return out
end

-- True when the unit belongs to a faction this army can never build:
-- its factories simply do not offer the blueprint, so a research would
-- pay for nothing (owner decision 2026-09-26: other factions stay
-- view-only). Unknown faction on either side keeps the old behavior.
local function IsForeignUnit(t, e)
    if t == nil or e == nil then return false end
    local own = t.faction
    if own == nil or own == '' then return false end
    local f = e.faction
    if f == nil or f == '' then return false end
    -- v90: 'ALL' = cross-faction unit (3+ faction categories), buildable
    -- by everyone - never foreign.
    if f == 'ALL' then return false end
    return f ~= own
end

-- ---------------------------------------------------------------------
-- v21 INFO TOOLTIP: one shared frame-rooted slot for the buff icons,
-- the two launcher zones (RP badge / flask guide, owner order
-- 2026-09-30) and - since v44 - the unit research cards. Lifecycle:
-- cached by id, HIDDEN on mouse exit (the v20 lag fix), destroyed on
-- card rebuilds, page switches and panel hide. One slot is enough -
-- the zones never overlap and every Enter destroys the previous
-- content anyway. v44: assigned to the local declared above
-- ShowUnitTooltip (forward declaration).
-- ---------------------------------------------------------------------
local TT2 = nil

local function DestroyInfoTooltip()
    if TT2 ~= nil then
        if TT2.grp ~= nil and not IsDestroyed(TT2.grp) then
            TT2.grp:Destroy()
        end
        TT2 = nil
    end
end

local function HideInfoTooltip()
    if TT2 ~= nil and TT2.grp ~= nil and not IsDestroyed(TT2.grp) then
        TT2.grp:Hide()
    end
end

-- lines: array of { tx = text, size = n, font = f, col = color } or
-- { sep = true } for a thin separator bar. W = MINIMUM width in M() -
-- v26 auto-fit: the texts are created FIRST and measured (a moho Text
-- knows its own extent - AtHorizontalCenterIn relies on it), then the
-- backdrop is sized to the widest line. The old fixed M(360) left the
-- long guide lines hanging far past the black backdrop (owner order
-- 2026-10-01: "the text is ~2x wider than the backdrop"). openLeft
-- (v26) opens the tooltip LEFT of the anchor - the RP counter sits at
-- the panel's right edge and its tooltip ran past the panel border.
ShowInfoTooltip = function(id, anchor, lines, W, openLeft)
    if id == nil or anchor == nil or IsDestroyed(anchor) then return end
    -- cache hit: same content, tooltip alive - just unhide it
    if TT2 ~= nil and TT2.id == id and TT2.grp ~= nil
       and not IsDestroyed(TT2.grp) then
        if S.panelOpen or TT2.frame == true then TT2.grp:Show() end
        return
    end
    DestroyInfoTooltip()
    local ok, err = pcall(function()
        local frame = GetFrame(0)
        local grp = Bitmap(frame)
        grp:SetSolidColor('F2040610')
        TT2 = { grp = grp, id = id, frame = true }

        -- pass 1: create the line controls, measure the widest one
        local maxW = (W or M(360)) - M(24)
        local rows = {}
        local y = M(8)
        for i = 1, table.getn(lines) do
            local ln = lines[i]
            -- SNAPSHOT the running offset (FA Lua 5.0 closure trap -
            -- see the unit tooltip)
            local yy = y
            if ln.sep == true then
                table.insert(rows, { sep = true, y = yy + M(8) })
                y = y + M(18)
            elseif ln.tx ~= nil and ln.tx ~= '' then
                local t2 = CT(grp, ln.tx, ln.size or 13, ln.font or FONT_R, true)
                t2:SetColor(ln.col or COL.text)
                t2:DisableHitTest()
                if t2.Width() > maxW then maxW = t2.Width() end
                local r = { t = t2, y = yy }
                -- second line of the same entry, directly under it
                if ln.tx2 ~= nil and ln.tx2 ~= '' then
                    local t3 = CT(grp, ln.tx2, ln.size2 or 11,
                        ln.font2 or FONT_R, true)
                    t3:SetColor(ln.col2 or COL.dim)
                    t3:DisableHitTest()
                    if t3.Width() > maxW then maxW = t3.Width() end
                    r.sub = t3
                    y = y + M(34)
                else
                    y = y + M(22)
                end
                table.insert(rows, r)
            end
        end
        local W2 = maxW + M(24)
        local H = y + M(6)
        if W2 > frame.Width() - M(16) then W2 = frame.Width() - M(16) end

        -- pass 2: lay the controls out inside the measured width
        for i = 1, table.getn(rows) do
            local r = rows[i]
            if r.sep == true then
                local sepB = Bitmap(grp)
                sepB:SetSolidColor('40FFFFFF')
                local sy = r.y
                LayoutHelpers.LayoutFor(sepB)
                    :Left(function() return grp.Left() + M(10) end)
                    :Top(function() return grp.Top() + sy end)
                    :Width(W2 - M(20)):Height(1)
                    :Over(grp, 2)
                sepB:DisableHitTest()
            else
                local t2 = r.t
                local yy = r.y
                LayoutHelpers.LayoutFor(t2)
                    :Left(function() return grp.Left() + M(12) end)
                    :Top(function() return grp.Top() + yy end)
                    :Over(grp, 2)
                if r.sub ~= nil then
                    local t3 = r.sub
                    local y3 = yy + M(20)
                    LayoutHelpers.LayoutFor(t3)
                        :Left(function() return grp.Left() + M(12) end)
                        :Top(function() return grp.Top() + y3 end)
                        :Over(grp, 2)
                end
            end
        end

        -- placement: LEFT of the anchor when asked (the RP counter),
        -- otherwise right of it with a flip on screen overflow
        local left
        if openLeft then
            left = anchor.Left() - W2 - M(6)
        else
            left = anchor.Right() + M(6)
            if left + W2 > frame.Width() then
                left = anchor.Left() - W2 - M(6)
            end
        end
        if left < 0 then left = 0 end
        local top = anchor.Top()
        if top + H > frame.Height() then
            top = frame.Height() - H - M(6)
        end
        if top < 0 then top = 0 end

        LayoutHelpers.LayoutFor(grp)
            :Left(function() return left end)
            :Top(function() return top end)
            :Width(W2):Height(H)
        LayoutHelpers.DepthOverParent(grp, frame, 1100)
        grp:DisableHitTest()
    end)
    if not ok then
        DestroyInfoTooltip()
        LOG('Research Mode: info tooltip failed: ' .. tostring(err))
    end
end

-- Lazy list of mod units (the same selection and order as the sim).
local UNIT_LIST = nil
local function UnitDefs()
    if UNIT_LIST ~= nil then return UNIT_LIST end
    local raw = DATA.CollectModUnits()
    UNIT_LIST = {}
    for i = 1, table.getn(raw) do
        local e = raw[i]
        local bp = __blueprints[e.id]
        if bp ~= nil then
            -- Full template "Name - T<tech> Class"; the card splits it:
            -- bold "Name" line and a "T<tech> Class" line below.
            local full = UnitNameOf(bp, e.id, e.tech)
            local namePart, restLine = full, ''
            local s = string.find(full, ' - T')
            if s ~= nil then
                namePart = string.sub(full, 1, s - 1)
                restLine = string.sub(full, s + 3)
            end
            table.insert(UNIT_LIST, {
                id      = e.id,
                tech    = e.tech,
                faction = e.faction,
                domain  = e.domain,
                cat     = e.cat or 'LAND',
                name    = namePart,
                desc    = restLine,
            })
        end
    end
    -- One-time build report: the next game log proves the table content
    -- (total + name samples + how many cards still show the raw id).
    pcall(function()
        local n = table.getn(UNIT_LIST)
        if n > 0 then
            local mid = math.floor((n + 1) / 2)
            local raw = 0
            local rawFirst = ''
            for i = 1, n do
                if UNIT_LIST[i].name == UNIT_LIST[i].id then
                    raw = raw + 1
                    if rawFirst == '' then rawFirst = UNIT_LIST[i].id end
                end
            end
            LOG('Research Mode: unit table ready: ' .. tostring(n)
                .. ' units; name samples: ' .. tostring(UNIT_LIST[1].name)
                .. ' / ' .. tostring(UNIT_LIST[mid].name)
                .. ' / ' .. tostring(UNIT_LIST[n].name)
                .. '; raw id names: ' .. tostring(raw)
                .. (raw > 0 and (' first ' .. rawFirst) or ''))
        end
    end)
    return UNIT_LIST
end

-- How many entries of this research sit in the queues (all three).
local function QueuedFromTick(tick, id)
    local n = 0
    if tick ~= nil and tick.queue ~= nil then
        for i = 1, table.getn(tick.queue) do
            if tick.queue[i].id == id then n = n + 1 end
        end
    end
    if tick ~= nil and tick.tqueue ~= nil then
        for i = 1, table.getn(tick.tqueue) do
            if tick.tqueue[i].id == id then n = n + 1 end
        end
    end
    if tick ~= nil and tick.uqueue ~= nil then
        for i = 1, table.getn(tick.uqueue) do
            if tick.uqueue[i].id == id then n = n + 1 end
        end
    end
    return n
end

-- Units queue entry by id (units run in parallel - all are active).
local function UQueueEntry(tick, rid)
    if tick == nil or tick.uqueue == nil then return nil end
    for i = 1, table.getn(tick.uqueue) do
        if tick.uqueue[i].id == rid then return tick.uqueue[i] end
    end
    return nil
end

local function Track(c)
    table.insert(S.parts, c)
    return c
end

local function DestroyCards(list)
    for i = 1, table.getn(list) do
        local c = list[i]
        if c ~= nil and not IsDestroyed(c) then c:Destroy() end
    end
end

-- v20 forward declarations: the tab builder (further down) references
-- the page-switch helpers that are only assigned later in the file -
-- a local must be DECLARED before BuildTabs to be visible in its
-- closures.
local SwitchPage, ShowPage, ApplyTabSkin, UnitFilterApply, Refresh

-- v20: HARD rebuild - destroys the tabs and ALL THREE page containers.
-- Nothing calls it in the normal flow anymore (a tab switch is a pure
-- Show/Hide of the persistent windows); kept for the v21 layout-scale
-- sliders that will need a full re-layout.
local function ClearParts()
    -- the tooltips are frame-rooted: a rebuild must not leave them
    -- floating over the panel
    DestroyInfoTooltip()
    DestroyCards(S.parts)
    S.parts = {}
    S.tabs = {}
    S.tierRows = {}
    S.buffRows = {}
    S.buffCards = {}
    -- the units cards/chips live inside the window (destroyed below);
    -- the bookkeeping lists are dropped either way
    S.unitCards = {}
    S.unitRows = {}
    S.unitChips = {}
    S.unitCountTx = nil
    S.unitScrollTx = nil
    local wins = { S.buffWin, S.unitWin, S.tierWin, S.econWin }
    for i = 1, 4 do
        if wins[i] ~= nil and not IsDestroyed(wins[i]) then
            wins[i]:Destroy()
        end
    end
    S.buffWin = nil
    S.unitWin = nil
    S.tierWin = nil
    S.econWin = nil
    S.pageBuilt = {}
end

-- Fill animation between Sync ticks: q.left is the remainder at the
-- tick moment; every frame the time passed since the tick is
-- subtracted from it. IMPORTANT (v7 pause fix): the caller passes
-- elapsed = 0 for a PAUSED queue and for a STALLED entry - otherwise
-- the bar creeps forward for up to a second and snaps back on the next
-- tick, which looked exactly like "pause does not work".
-- v24: module-scope GLOBAL, not a local - the ONLY caller is the
-- ticker closure inside BuildPanel, and a local would burn one of its
-- 32 Lua 5.0 upvalue slots (see the UPVALUE BUDGET note at SndWin).
function AnimFill(q, row, elapsed)
    if q == nil or q.left == nil or q.total == nil then return end
    if row == nil then return end
    if row.fill == nil or IsDestroyed(row.fill) then return end
    local left = q.left - elapsed
    if left < 0 then left = 0 end
    local total = q.total
    if total <= 0 then total = 0.01 end
    local frac = 1 - left / total
    if frac < 0 then frac = 0 end
    if frac > 1 then frac = 1 end
    local barW = row.barW or L.BAR_W
    row.fill.Width:Set(math.floor(barW * frac + 0.5))
end

-- Instant fill width from the current entry values (between Sync ticks
-- OnFrame keeps smoothing it).
local function SetFillNow(q, fill, barW)
    if fill == nil or IsDestroyed(fill) then return end
    local left = q.left or 0
    local tot = q.total or q.duration or 0.01
    if tot <= 0 then tot = 0.01 end
    local frac = 1 - left / tot
    if frac < 0 then frac = 0 end
    if frac > 1 then frac = 1 end
    fill.Width:Set(math.floor(barW * frac + 0.5))
end

-- v17 universal footer rows: show/hide the controls of one row.
-- Show() is ONLY ever called with the panel open (the MAUI visibility
-- rule - see the block comment at ShowPanel); Hide() is always safe.
-- barTx is a child of barBg and the gloss a child of fill, but the
-- panel-wide Show() cascade clears the hidden flags of EVERY
-- descendant, so each control is touched explicitly.
local function HideFootRow(fr)
    fr.pauseBtn:Hide()
    fr.barBg:Hide()
    fr.fill:Hide()
    fr.barTx:Hide()
    fr.payTx:Hide()
end

local function ShowFootRow(fr)
    fr.pauseBtn:Show()
    fr.barBg:Show()
    fr.fill:Show()
    fr.barTx:Show()
    fr.payTx:Show()
end

-- Default filters of the UNITS page: own faction (published by the
-- sim - reliable) and own current tier. v27: runs ONCE per game (the
-- unitDefaults flag) - after that the filters and the scroll persist
-- across page switches and panel close/open; a new game is a fresh UI
-- session, so the reset happens by itself.
local function UnitDefaultFilters()
    local t = MyTick()

    local tech = 1
    if t ~= nil then
        if (t.levels['tier3'] or 0) >= 1 then
            tech = 3
        elseif (t.levels['tier2'] or 0) >= 1 then
            tech = 2
        end
    end
    S.unitFTech = tech

    -- The faction is published by the sim (GetFactionIndex + ACU
    -- blueprint); the old UI way via GetArmyInfo often returned empty.
    local name = ''
    if t ~= nil and t.faction ~= nil then name = t.faction end
    if RP_COL[name] == nil then name = '' end
    S.unitFFac = name
    S.unitFCat = ''
    S.unitScroll = 0
    S.unitDefaults = true
end

-- ---------------------------------------------------------------------
-- v7 data helpers: classes/stats format, display grouping
-- ---------------------------------------------------------------------

local function HasClass(def, key)
    if def.classes == nil then return false end
    for i = 1, table.getn(def.classes) do
        if def.classes[i] == key then return true end
    end
    return false
end

-- Display section of a research def (per-domain format):
--   TIER                 -> nil (own page)
--   BASE / ACU / ECON / INTEL / SPEC -> that section
--   LAND / AIR / NAVY    -> that domain section (split back, owner
--                           order 2026-09-25)
local function DisplayClass(def)
    if HasClass(def, 'TIER') then return nil end
    if HasClass(def, 'BASE') then return 'BASE' end
    if HasClass(def, 'ACU')  then return 'ACU'  end
    if HasClass(def, 'ECON') then return 'ECON' end
    if HasClass(def, 'INTEL') then return 'INTEL' end
    if HasClass(def, 'SPEC') then return 'SPEC' end
    if HasClass(def, 'LAND') then return 'LAND' end
    if HasClass(def, 'AIR')  then return 'AIR'  end
    if HasClass(def, 'NAVY') then return 'NAVY' end
    return nil
end

-- Localized name / description of a research by id.
local function ResName(id)
    return T('res_' .. tostring(id) .. '_name')
end

local function ResDesc(id)
    return T('res_' .. tostring(id) .. '_desc')
end

-- Total effect of the accumulated levels for the card label. v7: a
-- def carries a LIST of stats, each becomes a suffix.
-- v42: the buff strength the LOBBY selected, as the sim sees it. The UI
-- lives in its own Lua state where data/researches.lua CONFIG keeps the
-- file defaults - the lobby multipliers arrive only via Sync.RSR.Cfg.
-- Without this the per-level/total lines would ignore the lobby option
-- (same bug class as the price labels, owner order 2026-10-02 evening).
local function SyncBuffPower()
    if S.cfg == nil then return 1 end
    return tonumber(S.cfg.buffPower) or 1
end

-- v69 (task 22): the PER-BUFF power multiplier of one research from
-- Sync.RSR.Cfg (missing = x1). Composes with the global knob above.
function TPL.SyncBuffPowerOf(def)
    local m = SyncBuffPower()
    if S.cfg ~= nil and type(S.cfg.buffPow) == 'table' then
        local pm = tonumber(S.cfg.buffPow[def.id])
        if pm ~= nil and pm > 0 then m = m * pm end
    end
    return m
end

-- v42 UI-StepOf: DATA.StepOf logic with the SYNC lobby multiplier
-- (veterancy and tiers are never scaled, same guards as the sim).
-- v69 (bug 1 fix): the v53 MASSRATE immunity is REPEALED here too -
-- the sim-side [RMFlatScale] already scales the flat extractor yield
-- by the lobby buff power, and the card label must mirror it.
-- v69 (task 22): the per-buff multiplier joins the product, so the
-- card label matches the sim exactly.
local function StepOfSync(def, sd)
    if sd == nil then return 0 end
    if sd.stat == 'VETERAN' then return sd.step end
    if def.classes ~= nil and def.classes[1] == 'TIER' then return sd.step end
    return sd.step * TPL.SyncBuffPowerOf(def)
end

local function FmtEffect(def, lvl)
    local parts = {}
    local n = 0
    if def.stats ~= nil then n = table.getn(def.stats) end
    for i = 1, n do
        local sd = def.stats[i]
        local stat = sd.stat
        -- StepOfSync applies the lobby BuffPowerMult, so the label
        -- always matches what RecomputeStats really grants.
        local v = StepOfSync(def, sd) * lvl
        local key = nil
        local val = nil
        if stat == 'VETERAN' then
            key = 'eff_veteran'; val = tostring(v)
        elseif stat == 'REGEN' then
            -- v67: fixed regen per tech tier (T1=2 .. T4=30 HP/s per
            -- level); v holds 0.5-levels (buff power included), so the
            -- per-level tier range is 4v..60v
            key = 'eff_regen'; val = Fmt1(v * 4) .. '-' .. Fmt1(v * 60)
        elseif stat == 'MASSRATE' then
            -- v53: flat army-wide mass income per second
            key = 'eff_massrate'; val = Fmt1(v)
        elseif stat == 'UNITCOST' or stat == 'BUILDCOST' then
            key = 'eff_cost'; val = Fmt1(v)
        elseif stat == 'SHIELD' then
            key = 'eff_shield'; val = Fmt1(v)
        elseif stat == 'SHIELDREGEN' then
            key = 'eff_sregen'; val = Fmt1(v)
        elseif stat == 'SHIELDSIZE' then
            key = 'eff_ssize'; val = Fmt1(v)
        elseif stat == 'DAMAGE' then
            key = 'eff_dmg'; val = Fmt1(v)
        elseif stat == 'RANGE' then
            key = 'eff_rng'; val = Fmt1(v)
        elseif stat == 'HEALTH' then
            key = 'eff_hp'; val = Fmt1(v)
        elseif stat == 'ROF' then
            key = 'eff_rof'; val = Fmt1(v)
        elseif stat == 'SPEED' then
            key = 'eff_spd'; val = Fmt1(v)
        elseif stat == 'BUILDPOWER' then
            key = 'eff_bp'; val = Fmt1(v)
        elseif stat == 'MASSPROD' then
            key = 'eff_massprod'; val = Fmt1(v)
        elseif stat == 'ENERGYPROD' then
            key = 'eff_energyprod'; val = Fmt1(v)
        elseif stat == 'VISION' then
            key = 'eff_vision'; val = Fmt1(v)
        elseif stat == 'RADAR' then
            key = 'eff_radar'; val = Fmt1(v)
        elseif stat == 'PSPEED' then
            key = 'eff_pspeed'; val = Fmt1(v)
        elseif stat == 'PLIFE' then
            key = 'eff_plife'; val = Fmt1(v)
        else
            key = 'eff_pct'; val = Fmt1(v)
        end
        table.insert(parts, TF(key, val))
    end
    return table.concat(parts, ', ')
end

-- Display name of a queue entry (buff, tier or unit).
local function QueueEntryName(q)
    if q == nil or q.id == nil then return '?' end
    local id = tostring(q.id)
    if string.sub(id, 1, 2) == 'U_' then
        local uid = string.sub(id, 3)
        local bp = __blueprints[uid]
        if bp ~= nil then return UnitNameOf(bp, uid, DATA.ModUnitTech(bp)) end
        return uid
    end
    return ResName(id)
end

-- ---------------------------------------------------------------------
-- Dual economy text (v7): RP or mass+energy
-- ---------------------------------------------------------------------

local function IsResMode()
    return S.cfg ~= nil and S.cfg.economy == 'resources'
end

-- ---------------------------------------------------------------------
-- v48: LABS - the per-player research overview (plan item 56: "show
-- all laboratories in observer mode"). A frame-rooted window with one
-- summary row per player: army color chip, nickname, faction, tech
-- tier, current research with progress, RP/bank + income, destroyed
-- mass. LMB on a row expands the FULL queue listing of that player
-- (all three queues: progress bars, waiting / paused / stalled flags).
--
-- Two entry points, ONE window:
--   * player mode  - the LABS button in the panel header (tab band,
--     left of the gear);
--   * observer / replay mode - a standalone launcher icon at the
--     screen edge (the RM panel is not built at all when
--     GetFocusArmy() == -1, so the header button cannot exist there).
--
-- All builders below are module-scope GLOBALS: they are called from
-- OnTick and from BuildPanel handlers, and BuildPanel sits at the
-- Lua 5.0 upvalue cap - a global call costs it nothing.
-- ---------------------------------------------------------------------

local function LabsDestroyCards()
    for i = 1, table.getn(S.labsCards) do
        local c = S.labsCards[i]
        if c ~= nil and not IsDestroyed(c) then c:Destroy() end
    end
    S.labsCards = {}
end

-- Mouse wheel over the labs window: one notch = one army row.
LabsWheel = function(event)
    pcall(function()
        local d = event.WheelRotation
        if d == nil then d = 0 end
        if d > 0 then
            S.labsScrollY = S.labsScrollY - M(30)
        elseif d < 0 then
            S.labsScrollY = S.labsScrollY + M(30)
        end
        if S.labsScrollY < 0 then S.labsScrollY = 0 end
        RefreshLabs()
    end)
end

-- Army color as an 'ffRRGGBB' string (armiesTable color is a hex
-- string in FAF; a {r,g,b} table gets converted as a fallback).
local function LabsArmyColor(col)
    if type(col) == 'string' then return col end
    local r, g, b = 1, 1, 1
    if type(col) == 'table' then
        r = tonumber(col[1]) or 1
        g = tonumber(col[2]) or 1
        b = tonumber(col[3]) or 1
    end
    local function ch(v)
        local c = math.floor(v * 255 + 0.5)
        if c < 0 then c = 0 end
        if c > 255 then c = 255 end
        return c
    end
    return string.format('ff%02x%02x%02x', ch(r), ch(g), ch(b))
end

-- Readable army color for TEXT: dark army colors are lifted toward
-- white so the nickname stays legible on the dark window.
local function LabsNickColor(col)
    local cc = LabsArmyColor(col)
    local r, g, b = HexRGB(cc)
    if math.max(r, g, b) < 120 then
        cc = Mix(cc, 'ffffffff', 0.55)
    end
    return cc
end

-- Localized short faction label ('UEF'/'Aeon'/'Cybran'/'Seraphim').
local function LabsFacLabel(f)
    if f == nil or f == '' then return '' end
    local s = T('fac_' .. tostring(f))
    if string.sub(s, 1, 4) == 'fac_' then return tostring(f) end
    return s
end

function ToggleLabs()
    S.labsOpen = not S.labsOpen
    if S.labsOpen then
        BuildLabsWindow()
        if S.labsWin ~= nil and not IsDestroyed(S.labsWin) then
            S.labsWin:Show()
        end
        S.labsScrollY = 0
        Snd(CUE_OPEN)
        RefreshLabs()
    else
        if S.labsWin ~= nil and not IsDestroyed(S.labsWin) then
            S.labsWin:Hide()
        end
        LabsDestroyCards()
        Snd(CUE_CLOSE)
    end
end

-- =====================================================================
-- v56 TRANSFER WINDOW (owner order 2026-10-07, queue task 3)
--
-- One-shot gift: pick an ALLY, pick the percent of YOUR current
-- research currency (RP, or the mass bank in the resource mode) and
-- press the button - the chosen share moves at once. The percent
-- sliders imitate the FAF resource-gift panel. The rows are rebuilt
-- ONLY when the ally set changes (alliances shift mid-game); the
-- numbers refresh every tick without a rebuild, so a slider never
-- dies mid-drag.
-- =====================================================================

-- The currency label key of the active economy.
local function TrCurKey()
    if IsResMode() then return 'tr_cur_mass' end
    return 'tr_cur_rp'
end

-- The current research-currency stock of an army Sync record.
local function TrStock(rec)
    if rec == nil then return 0 end
    if IsResMode() then return rec.bank or 0 end
    return rec.rp or 0
end

-- Ordered ally list from the sim-published alliance map
-- (Sync.RSR.Tick[..].allies, built by control.lua AlliesOf - the SIM
-- is the single source of truth for alliances).
local function TrAllyList()
    local me = MyArmy()
    if me == nil or S.tick == nil then return {} end
    local t = S.tick[me]
    if t == nil or t.allies == nil then return {} end
    local armies = nil
    pcall(function() armies = GetArmiesTable().armiesTable end)
    local list = {}
    if type(armies) == 'table' then
        for idx, ad in armies do
            local _idx, _ad = idx, ad
            if t.allies[_idx] == true
               and type(_ad) == 'table' and _ad.civilian ~= true
               and S.tick[_idx] ~= nil then
                table.insert(list, { idx = _idx, data = _ad })
            end
        end
    end
    return list
end

-- Compact key of an ally list - the rebuild trigger.
local function TrKeyOf(list)
    local key = ''
    for i = 1, table.getn(list) do
        key = key .. tostring(list[i].idx) .. ','
    end
    return key
end

-- Rebuild the per-ally rows (called on open and when the ally set
-- changes). Destroys and recreates the rows only - the window chrome
-- and the sliders' siblings live on.
local function TrRebuildRows(list)
    local win = S.trWin
    if win == nil or IsDestroyed(win) then return end

    for k, c in S.trRows do
        local _k, _c = k, c
        if not IsDestroyed(_c) then _c:Destroy() end
    end
    S.trRows = {}
    S.trRowTx = {}
    S.trKey = TrKeyOf(list)

    local n = table.getn(list)
    local rowH = M(64)
    local h = M(68) + n * rowH + M(10)
    if n == 0 then h = M(150) end
    LayoutHelpers.SetHeight(win, h)

    if n == 0 then
        local none = CT(win, T('tr_none'), 13, FONT_B, true)
        table.insert(S.trRows, none)
        none:SetColor(COL.dim)
        none:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(none, win, M(20), M(78))
        LayoutHelpers.DepthOverParent(none, win, 3)
        return
    end

    for i = 1, n do
        local _row = list[i]
        local y = M(66) + (i - 1) * rowH

        -- army color chip
        local chip = Bitmap(win)
        table.insert(S.trRows, chip)
        chip:SetSolidColor(LabsArmyColor(_row.data.color))
        LayoutHelpers.LayoutFor(chip)
            :Left(function() return win.Left() + M(16) end)
            :Top(function() return win.Top() + y + M(5) end)
            :Width(M(12)):Height(M(12))
            :Over(win, 3)

        -- nickname in the (lifted) army color
        local nick = CT(win, tostring(_row.data.nickname or '?'),
            13, FONT_B, true)
        table.insert(S.trRows, nick)
        nick:SetColor(LabsNickColor(_row.data.color))
        nick:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(nick, win, M(36), y)
        LayoutHelpers.DepthOverParent(nick, win, 3)

        -- the ally's current stock, refreshed every tick
        local stock = CT(win, '', 11, FONT_R, true)
        table.insert(S.trRows, stock)
        stock:SetColor(COL.dim)
        stock:DisableHitTest()
        LayoutHelpers.LayoutFor(stock)
            :Right(function() return win.Right() - M(16) end)
            :Top(function() return win.Top() + y + M(2) end)
            :Over(win, 3)
        S.trRowTx[_row.idx] = stock

        -- the percent slider (the exact control of the settings window
        -- and the game options screen), 0..100 with a live label
        local cur = { v = 50 }
        local pct = CT(win, '50%', 12, FONT_B, true)
        table.insert(S.trRows, pct)
        pct:SetColor(COL.good)
        pct:DisableHitTest()
        LayoutHelpers.LayoutFor(pct)
            :Left(function() return win.Left() + M(156) end)
            :Top(function() return win.Top() + y + M(30) end)
            :Over(win, 3)

        local sl = Slider(win, false, 0, 100,
            UIUtil.SkinnableFile('/slider02/slider_btn_up.dds'),
            UIUtil.SkinnableFile('/slider02/slider_btn_over.dds'),
            UIUtil.SkinnableFile('/slider02/slider_btn_down.dds'),
            UIUtil.SkinnableFile('/slider02/slider-back_bmp.dds'))
        table.insert(S.trRows, sl)
        LayoutHelpers.AtLeftTopIn(sl, win, M(20), y + M(32))
        LayoutHelpers.DepthOverParent(sl, win, 3)
        sl:SetValue(50)
        sl.OnScrub = function(self, v)
            pct:SetText(tostring(math.floor(v + 0.5)) .. '%')
        end
        sl.OnValueSet = function(self, v)
            cur.v = tonumber(v) or 50
            pct:SetText(tostring(math.floor(cur.v + 0.5)) .. '%')
        end

        -- the one-shot GIVE button
        local btn = Bitmap(win)
        table.insert(S.trRows, btn)
        TexBg(btn, 'btn_bg', COL.btnBg)
        LayoutHelpers.LayoutFor(btn)
            :Right(function() return win.Right() - M(14) end)
            :Top(function() return win.Top() + y + M(28) end)
            :Width(M(92)):Height(M(26))
            :Over(win, 3)
        local btx = CT(btn, T('tr_btn'), 12, FONT_B, true)
        table.insert(S.trRows, btx)
        btx:SetColor(COL.accent)
        btx:DisableHitTest()
        LayoutHelpers.AtCenterIn(btx, btn)
        LayoutHelpers.DepthOverParent(btx, btn, 2)
        btn.HandleEvent = function(self, event)
            if event.Type == 'MouseEnter' then
                TexBg(self, 'btn_hover', COL.btnHover)
            elseif event.Type == 'MouseExit' then
                TexBg(self, 'btn_bg', COL.btnBg)
            elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
                Snd(CUE_DONE)
                SimCallback({ Func = 'RSR_Transfer',
                    Args = { army = MyArmy(), to = _row.idx,
                             pct = cur.v / 100 } })
            end
            return true
        end
    end
end

-- The window chrome: head, close button, hint, the "your balance"
-- line. The rows live in S.trRows and are rebuilt by TrRebuildRows.
local function BuildTransferWindow(root)
    S.trWin = Bitmap(root)
    RM_TexFaction(S.trWin, COL.bg)
    LayoutHelpers.SetWidth(S.trWin, M(370))
    LayoutHelpers.SetHeight(S.trWin, M(150))
    LayoutHelpers.AtCenterIn(S.trWin, root)
    LayoutHelpers.DepthOverParent(S.trWin, root, 1060)
    S.trCards = {}
    S.trRows = {}
    S.trRowTx = {}

    local head = Bitmap(S.trWin)
    table.insert(S.trCards, head)
    TexBg(head, 'head_bg', COL.head)
    LayoutHelpers.LayoutFor(head)
        :Left(function() return S.trWin.Left() end)
        :Top(function() return S.trWin.Top() end)
        :Width(function() return S.trWin.Width() end)
        :Height(M(30))
        :Over(S.trWin, 1)

    local title = CT(head, T('tr_title'), 14, FONT_H, true)
    table.insert(S.trCards, title)
    title:SetColor(COL.accent)
    title:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(title, head, M(10), M(5))
    LayoutHelpers.DepthOverParent(title, head, 3)

    local xBtn = Bitmap(head)
    table.insert(S.trCards, xBtn)
    TexBg(xBtn, 'btn_bg', COL.btnBg)
    LayoutHelpers.LayoutFor(xBtn)
        :Right(function() return head.Right() - M(8) end)
        :Top(function() return head.Top() + M(4) end)
        :Width(M(22)):Height(M(22))
        :Over(head, 3)
    local xTx = CT(xBtn, T('exp_close'), 12, FONT_B, true)
    table.insert(S.trCards, xTx)
    xTx:SetColor(COL.text)
    xTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(xTx, xBtn)
    LayoutHelpers.DepthOverParent(xTx, xBtn, 2)
    xBtn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            ToggleTransfer()
        end
        return true
    end

    local hint = CT(S.trWin, T('tr_hint'), 10, FONT_R, true)
    table.insert(S.trCards, hint)
    hint:SetColor(COL.dim)
    hint:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(hint, S.trWin, M(14), M(34))
    LayoutHelpers.DepthOverParent(hint, S.trWin, 3)

    S.trYouTx = CT(S.trWin, '', 12, FONT_B, true)
    table.insert(S.trCards, S.trYouTx)
    S.trYouTx:SetColor(COL.good)
    S.trYouTx:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(S.trYouTx, S.trWin, M(14), M(48))
    LayoutHelpers.DepthOverParent(S.trYouTx, S.trWin, 3)
end

-- Live refresh (every tick while open): numbers only, plus a rebuild
-- if the ally set changed. A slider mid-drag is never touched.
local function RefreshTransfer()
    if not S.trOpen then return end
    if S.trWin == nil or IsDestroyed(S.trWin) then return end
    if MyArmy() == nil then
        ToggleTransfer()
        return
    end

    local list = TrAllyList()
    if TrKeyOf(list) ~= S.trKey then
        TrRebuildRows(list)
    end

    if S.trYouTx ~= nil and not IsDestroyed(S.trYouTx) then
        S.trYouTx:SetText(T('tr_you') .. ': '
            .. tostring(math.floor(TrStock(MyTick()) + 0.5)) .. ' '
            .. T(TrCurKey()))
    end
    for idx, tx in S.trRowTx do
        local _idx, _tx = idx, tx
        if not IsDestroyed(_tx) and S.tick ~= nil then
            local rec = S.tick[_idx]
            _tx:SetText(T('tr_ally') .. ': '
                .. tostring(math.floor(TrStock(rec) + 0.5)) .. ' '
                .. T(TrCurKey()))
        end
    end
end

-- Module-scope GLOBAL on purpose (the ToggleSettings rule, v23): the
-- header button handler calls it, and a local here would ride into
-- BuildPanel's upvalue set over the Lua 5.0 limit of 32.
function ToggleTransfer()
    if S.trOpen and S.trWin ~= nil and not IsDestroyed(S.trWin) then
        Snd(CUE_CLOSE)
        S.trWin:Destroy()
        S.trWin = nil
        S.trCards = {}
        S.trRows = {}
        S.trRowTx = {}
        S.trKey = nil
        S.trYouTx = nil
        S.trOpen = false
        return
    end
    Snd(CUE_OPEN)
    S.trOpen = true
    local ok, err = pcall(function()
        BuildTransferWindow(GetFrame(0))
        TrRebuildRows(TrAllyList())
    end)
    if not ok then
        LOG('Research Mode: transfer window failed: ' .. tostring(err))
        if S.trWin ~= nil and not IsDestroyed(S.trWin) then
            S.trWin:Destroy()
        end
        S.trWin = nil
        S.trCards = {}
        S.trRows = {}
        S.trRowTx = {}
        S.trKey = nil
        S.trYouTx = nil
        S.trOpen = false
    end
end

-- =====================================================================
-- v69 (queue task 16): RESEARCH TEMPLATES.
--
-- Preset archetypes + a queue editor, saved per faction in the local
-- profile (the RQ prefs pattern: Prefs.SetToCurrentProfile +
-- SavePreferences). RUN enqueues every step through ONE RSR_Template
-- callback - the sim runs each level through the regular Enqueue, so
-- all gates (off kinds, tier order, caps) stay intact. The active
-- template is mirrored into the GLOBAL RSR_TPL_ACTIVE map (id ->
-- step index): BuildBuffCard badges its hexes from it, and no local
-- of this section ever leaks into BuildPanel's upvalue set (the
-- ToggleSettings rule) - the header button calls the module global
-- ToggleTemplates().
-- =====================================================================

TPL.PREF = 'ResearchModeTemplates'
TPL.SLOTS = 6
TPL.MAX_STEPS = 12
TPL.PICK = { 'LAND', 'AIR', 'NAVY', 'BASE', 'ACU', 'ECON',
                   'INTEL', 'SPEC', 'TIER' }

-- Built-in preset archetypes, common for every faction (buffs and
-- tiers only - unit unlocks are per-blueprint and stay on the UNITS
-- page). Prices are NOT precomputed: the sim prices each level with
-- the live lobby multipliers at enqueue time.
TPL.PRESETS = {
    { key = 'assault', loc = 'tpl_p_assault',
      steps = { { id = 'land_dmg', lvl = 5 }, { id = 'land_rof', lvl = 4 },
                { id = 'land_hp', lvl = 3 }, { id = 'acu_dmg', lvl = 3 } } },
    { key = 'tech', loc = 'tpl_p_tech',
      steps = { { id = 'tier2', lvl = 1 }, { id = 'econ_mass', lvl = 4 },
                { id = 'tier3', lvl = 1 }, { id = 'econ_massrate', lvl = 5 } } },
    { key = 'econ', loc = 'tpl_p_econ',
      steps = { { id = 'econ_mass', lvl = 3 }, { id = 'econ_massrate', lvl = 4 },
                { id = 'econ_bp', lvl = 3 }, { id = 'econ_energy', lvl = 3 } } },
    { key = 'turtle', loc = 'tpl_p_turtle',
      steps = { { id = 'base_hp', lvl = 4 }, { id = 'spec_shield', lvl = 4 },
                { id = 'base_dmg', lvl = 4 }, { id = 'base_rng', lvl = 3 } } },
    { key = 'air', loc = 'tpl_p_air',
      steps = { { id = 'air_dmg', lvl = 4 }, { id = 'air_rof', lvl = 3 },
                { id = 'air_hp', lvl = 3 }, { id = 'air_vet', lvl = 2 } } },
    { key = 'navy', loc = 'tpl_p_navy',
      steps = { { id = 'navy_dmg', lvl = 4 }, { id = 'navy_hp', lvl = 3 },
                { id = 'navy_rof', lvl = 3 }, { id = 'navy_vet', lvl = 2 } } },
}

rawset(_G, 'RSR_TPL_ACTIVE', {})

-- Same rule as the later GroupOff (v58: kinds the lobby switched off),
-- re-declared HERE because the file-scope local GroupOff is declared
-- below this section - a reference from here would hit the nil GLOBAL
-- instead (the Lua 5.0 lexical scope lesson).
function TPL.Off(id)
    if S.cfg == nil or S.cfg.off == nil then return false end
    return S.cfg.off[id] == true
end

function TPL.SendTemplate(name, steps)
    if S.isReplay then return end
    local army = MyArmy()
    if army == nil then return end
    Snd(CUE_CLICK)
    pcall(function()
        SimCallback({ Func = 'RSR_Template',
            Args = { army = army, name = name, steps = steps } })
    end)
end

-- Saved own templates: { UEF = { slot1 = { {id,lvl},... }, ... }, ... }.
function TPL.Prefs()
    local p = nil
    pcall(function() p = Prefs.GetFromCurrentProfile(TPL.PREF) end)
    if type(p) ~= 'table' then return {} end
    return p
end

function TPL.SavePrefs(p)
    pcall(function()
        Prefs.SetToCurrentProfile(TPL.PREF, p)
        SavePreferences()
    end)
end

function TPL.Faction()
    local t = MyTick()
    if t ~= nil and t.faction ~= nil and t.faction ~= '' then
        return tostring(t.faction)
    end
    return 'UEF'
end

function TPL.CopySteps(steps)
    local out = {}
    if type(steps) == 'table' then
        for i = 1, table.getn(steps) do
            local s = steps[i]
            if type(s) == 'table' and s.id ~= nil then
                table.insert(out, { id = s.id,
                    lvl = tonumber(s.lvl) or 1 })
            end
        end
    end
    return out
end

function TPL.OwnSlots()
    local p = TPL.Prefs()
    local f = p[TPL.Faction()]
    if type(f) ~= 'table' then return {} end
    return f
end

-- Short button label of a research: the localized name with the
-- parenthesised domain suffix cut off ("Атака (наземные)" -> "Атака").
function TPL.ShortName(id)
    if id == 'tier2' then return T('tpl_t2') end
    if id == 'tier3' then return T('tpl_t3') end
    local n = T('res_' .. tostring(id) .. '_name')
    local cut = string.gsub(n, ' %b()', '')
    if cut == nil or cut == '' then cut = n end
    return cut
end

-- Highlight of the active template on the buff cards: every card
-- registers its badge control in S.tplMark, this flips them.
function TPL.UpdateMarks()
    local ta = rawget(_G, 'RSR_TPL_ACTIVE')
    if type(ta) ~= 'table' then
        ta = {}
        rawset(_G, 'RSR_TPL_ACTIVE', ta)
    end
    if S.tplMark == nil then S.tplMark = {} end
    for id, mk in S.tplMark do
        if mk ~= nil and not IsDestroyed(mk) then
            local st = ta[id]
            if st ~= nil then
                mk:SetText(tostring(st))
                mk:Show()
            else
                mk:Hide()
            end
        end
    end
end

-- Editor state (built once per window open):
--   S.tplEd = { name, steps = { {id,lvl} }, kind = 'new'|'preset'|'own',
--               slot = n }
function TPL.NewEd()
    return { name = T('tpl_new'), steps = {}, kind = 'new', slot = nil }
end

function TPL.TotalLevels(steps)
    local n = 0
    for i = 1, table.getn(steps) do
        n = n + (tonumber(steps[i].lvl) or 0)
    end
    return n
end

-- The redraw functions are TPL fields assigned below (a table needs
-- no forward declarations); TPL.BuildWindow's handlers reach
-- them through the table.

function TPL.BuildWindow(root)
    S.tplWin = Bitmap(root)
    RM_TexFaction(S.tplWin, COL.bg)
    -- v71: 452 -> 512 - the picker got TWO chip rows + TWO research
    -- button rows and the footer buttons a band of their own (the old
    -- single rows layered their labels, SAVE hid under START QUEUE)
    LayoutHelpers.SetWidth(S.tplWin, M(664))
    LayoutHelpers.SetHeight(S.tplWin, M(512))
    LayoutHelpers.AtCenterIn(S.tplWin, root)
    LayoutHelpers.DepthOverParent(S.tplWin, root, 1060)
    S.tplCards = {}
    S.tplRowCards = {}
    if S.tplEd == nil then S.tplEd = TPL.NewEd() end
    if S.tplPick == nil then S.tplPick = 'LAND' end

    local function Card(c)
        table.insert(S.tplCards, c)
        return c
    end

    local function TplStatus(txt, col)
        if S.tplStatusTx ~= nil and not IsDestroyed(S.tplStatusTx) then
            S.tplStatusTx:SetText(txt)
            if col ~= nil then S.tplStatusTx:SetColor(col) end
        end
    end

    -- ---- header ------------------------------------------------------
    local head = Card(Bitmap(S.tplWin))
    TexBg(head, 'head_bg', COL.head)
    LayoutHelpers.LayoutFor(head)
        :Left(function() return S.tplWin.Left() end)
        :Top(function() return S.tplWin.Top() end)
        :Width(function() return S.tplWin.Width() end)
        :Height(M(34))
        :Over(S.tplWin, 1)

    local title = Card(CT(head, T('tpl_title'), 16, FONT_H, true))
    title:SetColor(COL.accent)
    title:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(title, head, M(12), M(6))
    LayoutHelpers.DepthOverParent(title, head, 3)

    local xBtn = Card(Bitmap(head))
    TexBg(xBtn, 'btn_bg', COL.btnBg)
    LayoutHelpers.LayoutFor(xBtn)
        :Right(function() return head.Right() - M(8) end)
        :Top(function() return head.Top() + M(6) end)
        :Width(M(22)):Height(M(22))
        :Over(head, 3)
    local xTx = Card(CT(xBtn, T('exp_close'), 12, FONT_B, true))
    xTx:SetColor(COL.text)
    xTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(xTx, xBtn)
    LayoutHelpers.DepthOverParent(xTx, xBtn, 2)
    xBtn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            ToggleTemplates()
        end
        return true
    end

    -- ---- left column: presets and own slots --------------------------
    local lph = Card(CT(S.tplWin, T('tpl_presets'), 12, FONT_B, true))
    lph:SetColor(COL.dim)
    lph:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(lph, S.tplWin, M(12), M(42))
    LayoutHelpers.DepthOverParent(lph, S.tplWin, 3)

    local function TplRowBtn(parent, y, w, h)
        local b = Card(Bitmap(parent))
        TexBg(b, 'btn_bg', COL.btnBg)
        LayoutHelpers.AtLeftTopIn(b, parent, M(0), y)
        LayoutHelpers.SetWidth(b, w)
        LayoutHelpers.SetHeight(b, h)
        b.HandleEvent = function(self, event)
            if event.Type == 'MouseEnter' then
                TexBg(self, 'btn_hover', COL.btnHover)
            elseif event.Type == 'MouseExit' then
                TexBg(self, 'btn_bg', COL.btnBg)
            end
            return true
        end
        return b
    end

    local left = Card(Bitmap(S.tplWin))
    left:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(left, S.tplWin, M(12), M(62))
    LayoutHelpers.SetWidth(left, M(186))
    LayoutHelpers.SetHeight(left, M(158))

    local function TplLoadPreset(i)
        local p = TPL.PRESETS[i]
        if p == nil then return end
        S.tplEd = { name = T(p.loc), steps = TPL.CopySteps(p.steps),
                    kind = 'preset', slot = nil }
        TPL.RedrawAll()
    end

    for i = 1, table.getn(TPL.PRESETS) do
        local b = TplRowBtn(left, M((i - 1) * 26), M(186), M(24))
        local tx = Card(CT(b, T(TPL.PRESETS[i].loc), 12, FONT_B, true))
        tx:SetColor(COL.text)
        tx:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(tx, b, M(8), M(3))
        LayoutHelpers.DepthOverParent(tx, b, 2)
        local _i = i
        b.HandleEvent = function(self, event)
            if event.Type == 'MouseEnter' then
                TexBg(self, 'btn_hover', COL.btnHover)
            elseif event.Type == 'MouseExit' then
                TexBg(self, 'btn_bg', COL.btnBg)
            elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
                TplLoadPreset(_i)
            end
            return true
        end
    end

    local loh = Card(CT(S.tplWin, TF('tpl_own', TPL.Faction()), 12,
                         FONT_B, true))
    loh:SetColor(COL.dim)
    loh:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(loh, S.tplWin, M(12), M(226))
    LayoutHelpers.DepthOverParent(loh, S.tplWin, 3)

    S.tplSlotLeft = Card(Bitmap(S.tplWin))
    S.tplSlotLeft:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(S.tplSlotLeft, S.tplWin, M(12), M(246))
    LayoutHelpers.SetWidth(S.tplSlotLeft, M(186))
    LayoutHelpers.SetHeight(S.tplSlotLeft, M(158))

    -- ---- right column: editor ----------------------------------------
    local rx = M(212)
    local rw = M(440)

    S.tplNameTx = Card(CT(S.tplWin, '', 14, FONT_B, true))
    S.tplNameTx:SetColor(COL.accent)
    S.tplNameTx:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(S.tplNameTx, S.tplWin, rx, M(42))
    LayoutHelpers.DepthOverParent(S.tplNameTx, S.tplWin, 3)

    local clrBtn = TplRowBtn(S.tplWin, M(40), M(110), M(24))
    LayoutHelpers.LayoutFor(clrBtn)
        :Left(function() return S.tplWin.Left() + rx + rw - M(110) end)
    local clrTx = Card(CT(clrBtn, T('tpl_clear'), 12, FONT_B, true))
    clrTx:SetColor(COL.text)
    clrTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(clrTx, clrBtn)
    LayoutHelpers.DepthOverParent(clrTx, clrBtn, 2)
    clrBtn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            S.tplEd = TPL.NewEd()
            TPL.RedrawAll()
        end
        return true
    end

    -- steps list container (rows rebuilt by TPL.RedrawSteps)
    S.tplStepsHost = Card(Bitmap(S.tplWin))
    S.tplStepsHost:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(S.tplStepsHost, S.tplWin, rx, M(72))
    LayoutHelpers.SetWidth(S.tplStepsHost, rw)
    LayoutHelpers.SetHeight(S.tplStepsHost, M(244))

    S.tplStatusTx = Card(CT(S.tplWin, '', 11, FONT_R, true))
    S.tplStatusTx:SetColor(COL.dim)
    S.tplStatusTx:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(S.tplStatusTx, S.tplWin, rx, M(320))
    LayoutHelpers.DepthOverParent(S.tplStatusTx, S.tplWin, 3)

    -- v71: totals sit on the RIGHT of the status line - their old
    -- footer band became the three-button band (see below)
    S.tplTotTx = Card(CT(S.tplWin, '', 11, FONT_B, true))
    S.tplTotTx:SetColor(COL.text)
    S.tplTotTx:DisableHitTest()
    LayoutHelpers.AtRightTopIn(S.tplTotTx, S.tplWin, M(12), M(320))
    LayoutHelpers.DepthOverParent(S.tplTotTx, S.tplWin, 3)

    -- picker: class chips + research buttons of the picked class
    -- (v71: chips and buttons each get TWO even rows - the single
    -- rows layered labels over the neighbours)
    local addh = Card(CT(S.tplWin, T('tpl_add'), 11, FONT_B, true))
    addh:SetColor(COL.dim)
    addh:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(addh, S.tplWin, rx, M(340))
    LayoutHelpers.DepthOverParent(addh, S.tplWin, 3)

    -- 9 short chips (tpl_c_*), two rows of five - see loc.lua v71
    S.tplChipHost = Card(Bitmap(S.tplWin))
    S.tplChipHost:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(S.tplChipHost, S.tplWin, rx, M(356))
    LayoutHelpers.SetWidth(S.tplChipHost, rw)
    LayoutHelpers.SetHeight(S.tplChipHost, M(44))

    -- research buttons of the picked class, up to two rows of four
    -- (laid out evenly by TPL.RedrawAll)
    S.tplResHost = Card(Bitmap(S.tplWin))
    S.tplResHost:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(S.tplResHost, S.tplWin, rx, M(406))
    LayoutHelpers.SetWidth(S.tplResHost, rw)
    LayoutHelpers.SetHeight(S.tplResHost, M(52))

    -- footer band (v71: three buttons side by side, never stacked):
    -- stop-highlight | save | start queue. The totals moved onto the
    -- status line above - the old footer text band is where SAVE hid
    -- under START QUEUE.
    local hlBtn = TplRowBtn(S.tplWin, M(470), M(122), M(30))
    LayoutHelpers.LayoutFor(hlBtn)
        :Left(function() return S.tplWin.Left() + rx end)
    local hlTx = Card(CT(hlBtn, T('tpl_unmark'), 11, FONT_B, true))
    hlTx:SetColor(COL.text)
    hlTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(hlTx, hlBtn)
    LayoutHelpers.DepthOverParent(hlTx, hlBtn, 2)
    hlBtn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            rawset(_G, 'RSR_TPL_ACTIVE', {})
            TPL.UpdateMarks()
            TplStatus(T('tpl_unmarked'), COL.dim)
        end
        return true
    end

    local svBtn = TplRowBtn(S.tplWin, M(470), M(130), M(30))
    LayoutHelpers.LayoutFor(svBtn)
        :Left(function() return S.tplWin.Left() + rx + M(131) end)
    local svTx = Card(CT(svBtn, T('tpl_save'), 11, FONT_B, true))
    svTx:SetColor(COL.text)
    svTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(svTx, svBtn)
    LayoutHelpers.DepthOverParent(svTx, svBtn, 2)
    svBtn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            local p = TPL.Prefs()
            local fac = TPL.Faction()
            if type(p[fac]) ~= 'table' then p[fac] = {} end
            local slot = S.tplEd.slot
            if slot == nil then
                slot = 1
                for i = 1, TPL.SLOTS do
                    if p[fac]['s' .. tostring(i)] == nil then
                        slot = i
                        break
                    end
                end
            end
            p[fac]['s' .. tostring(slot)] = S.tplEd.steps
            TPL.SavePrefs(p)
            S.tplEd.kind = 'own'
            S.tplEd.slot = slot
            S.tplEd.name = TF('tpl_slot', slot)
            TPL.RedrawAll()
            TplStatus(TF('tpl_saved', slot), COL.good)
        end
        return true
    end

    local runBtn = TplRowBtn(S.tplWin, M(470), M(170), M(30))
    LayoutHelpers.LayoutFor(runBtn)
        :Left(function() return S.tplWin.Left() + rx + rw - M(170) end)
        :Top(function() return S.tplWin.Top() + M(470) end)
    TexBg(runBtn, 'btn_bg', COL.btnBg)
    local runTx = Card(CT(runBtn, T('tpl_run'), 13, FONT_B, true))
    runTx:SetColor(COL.good)
    runTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(runTx, runBtn)
    LayoutHelpers.DepthOverParent(runTx, runBtn, 2)
    runBtn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            local ed = S.tplEd
            if ed == nil or table.getn(ed.steps) < 1 then
                TplStatus(T('tpl_empty_list'), COL.bad)
                return
            end
            TPL.SendTemplate(ed.name, ed.steps)
            local act = {}
            for i = 1, table.getn(ed.steps) do
                act[ed.steps[i].id] = i
            end
            rawset(_G, 'RSR_TPL_ACTIVE', act)
            TPL.UpdateMarks()
            TplStatus(TF('tpl_ran', TPL.TotalLevels(ed.steps)), COL.good)
        end
        return true
    end
end

-- Destroy every rebuildable element of the window body (rows, chips,
-- research buttons, slots) - the static frame stays.
function TPL.KillRows()
    for i = 1, table.getn(S.tplRowCards) do
        local c = S.tplRowCards[i]
        if c ~= nil and not IsDestroyed(c) then c:Destroy() end
    end
    S.tplRowCards = {}
end

-- One step row of the editor. The row closures receive the index as a
-- FACTORY PARAMETER (the GPG UI-closure lesson: never capture loop
-- variables directly).
function TPL.StepRow(host, ed, i, y)
    local s = ed.steps[i]
    local _i = i

    local row = Bitmap(host)
    table.insert(S.tplRowCards, row)
    -- parity without % (v24 lesson: no modulo operator in FA Lua)
    local odd = _i - 2 * math.floor(_i / 2)
    if odd == 1 then
        row:SetSolidColor('14ffffff')
    else
        row:SetSolidColor('08ffffff')
    end
    LayoutHelpers.AtLeftTopIn(row, host, M(0), y)
    LayoutHelpers.SetWidth(row, M(440))
    LayoutHelpers.SetHeight(row, M(22))
    row:DisableHitTest()

    local lbl = CT(row, tostring(_i) .. '. '
        .. TPL.ShortName(s.id) .. ' x' .. tostring(s.lvl),
        12, FONT_B, true)
    table.insert(S.tplRowCards, lbl)
    lbl:SetColor(COL.text)
    lbl:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(lbl, row, M(6), M(2))
    LayoutHelpers.DepthOverParent(lbl, row, 2)

    local function MiniBtn(x, label, fn)
        local b = Bitmap(row)
        table.insert(S.tplRowCards, b)
        TexBg(b, 'btn_bg', COL.btnBg)
        LayoutHelpers.AtLeftTopIn(b, row, x, M(2))
        LayoutHelpers.SetWidth(b, M(18))
        LayoutHelpers.SetHeight(b, M(18))
        local t = CT(b, label, 10, FONT_B, true)
        table.insert(S.tplRowCards, t)
        t:SetColor(COL.text)
        t:DisableHitTest()
        LayoutHelpers.AtCenterIn(t, b)
        LayoutHelpers.DepthOverParent(t, b, 2)
        b.HandleEvent = function(self, event)
            if event.Type == 'MouseEnter' then
                TexBg(self, 'btn_hover', COL.btnHover)
            elseif event.Type == 'MouseExit' then
                TexBg(self, 'btn_bg', COL.btnBg)
            elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
                fn()
            end
            return true
        end
    end

    MiniBtn(M(300), '-', function()
        local l = (tonumber(ed.steps[_i].lvl) or 1) - 1
        if l < 1 then l = 1 end
        ed.steps[_i].lvl = l
        TPL.RedrawAll()
    end)
    MiniBtn(M(320), '+', function()
        local l = (tonumber(ed.steps[_i].lvl) or 1) + 1
        if l > 50 then l = 50 end
        ed.steps[_i].lvl = l
        TPL.RedrawAll()
    end)
    MiniBtn(M(340), '^', function()
        if _i <= 1 then return end
        local a = ed.steps[_i]
        ed.steps[_i] = ed.steps[_i - 1]
        ed.steps[_i - 1] = a
        TPL.RedrawAll()
    end)
    MiniBtn(M(360), 'v', function()
        if _i >= table.getn(ed.steps) then return end
        local a = ed.steps[_i]
        ed.steps[_i] = ed.steps[_i + 1]
        ed.steps[_i + 1] = a
        TPL.RedrawAll()
    end)
    MiniBtn(M(380), 'X', function()
        table.remove(ed.steps, _i)
        TPL.RedrawAll()
    end)
end

-- Add one level of a research to the editor (a new step, or +1 level
-- of the existing step).
function TPL.AddStep(id)
    local ed = S.tplEd
    if ed == nil or id == nil then return end
    for i = 1, table.getn(ed.steps) do
        if ed.steps[i].id == id then
            local l = (tonumber(ed.steps[i].lvl) or 1) + 1
            if l > 50 then l = 50 end
            ed.steps[i].lvl = l
            TPL.RedrawAll()
            return
        end
    end
    if table.getn(ed.steps) >= TPL.MAX_STEPS then return end
    table.insert(ed.steps, { id = id, lvl = 1 })
    TPL.RedrawAll()
end

TPL.RedrawSteps = function()
    -- NOTE: no TPL.KillRows here - TPL.RedrawAll kills the row set ONCE
    -- (slots, chips, research buttons and step rows share the registry)
    -- and then calls this builder; a kill inside would wipe them all.
    if S.tplStepsHost == nil or IsDestroyed(S.tplStepsHost) then return end
    local ed = S.tplEd
    if ed == nil then return end
    local n = table.getn(ed.steps)
    local shown = n
    if shown > 10 then shown = 10 end
    for i = 1, shown do
        TPL.StepRow(S.tplStepsHost, ed, i, M((i - 1) * 24))
    end
    if n > shown then
        local more = CT(S.tplStepsHost, '+' .. tostring(n - shown), 11,
                        FONT_B, true)
        table.insert(S.tplRowCards, more)
        more:SetColor(COL.dim)
        more:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(more, S.tplStepsHost, M(6), M(10 * 24 + 2))
        LayoutHelpers.DepthOverParent(more, S.tplStepsHost, 3)
    end
end

TPL.RedrawAll = function()
    if S.tplWin == nil or IsDestroyed(S.tplWin) then return end
    local ed = S.tplEd
    if ed == nil then ed = TPL.NewEd() S.tplEd = ed end

    -- header of the editor: template name
    if S.tplNameTx ~= nil and not IsDestroyed(S.tplNameTx) then
        S.tplNameTx:SetText(ed.name)
    end

    -- own-slot buttons (fresh read of the prefs every redraw)
    TPL.KillRows()
    if S.tplSlotLeft ~= nil and not IsDestroyed(S.tplSlotLeft) then
        local slots = TPL.OwnSlots()
        for i = 1, TPL.SLOTS do
            local _i = i
            local saved = slots['s' .. tostring(_i)]
            local b = Bitmap(S.tplSlotLeft)
            table.insert(S.tplRowCards, b)
            TexBg(b, 'btn_bg', COL.btnBg)
            LayoutHelpers.AtLeftTopIn(b, S.tplSlotLeft, M(0),
                                      M((_i - 1) * 26))
            LayoutHelpers.SetWidth(b, M(186))
            LayoutHelpers.SetHeight(b, M(24))
            local label = TF('tpl_slot', _i)
            if type(saved) == 'table' then
                label = label .. ' (' .. tostring(table.getn(saved)) .. ')'
            end
            local t = CT(b, label, 12, FONT_B, true)
            table.insert(S.tplRowCards, t)
            t:SetColor(COL.text)
            t:DisableHitTest()
            LayoutHelpers.AtLeftTopIn(t, b, M(8), M(3))
            LayoutHelpers.DepthOverParent(t, b, 2)
            b.HandleEvent = function(self, event)
                if event.Type == 'MouseEnter' then
                    TexBg(self, 'btn_hover', COL.btnHover)
                elseif event.Type == 'MouseExit' then
                    TexBg(self, 'btn_bg', COL.btnBg)
                elseif event.Type == 'ButtonPress'
                       and event.Modifiers.Left then
                    S.tplEd = {
                        name  = TF('tpl_slot', _i),
                        steps = TPL.CopySteps(slots['s' .. tostring(_i)]),
                        kind  = 'own',
                        slot  = _i,
                    }
                    TPL.RedrawAll()
                end
                return true
            end
        end
    end

    -- class chips (v71: two rows of five, SHORT tpl_c_* labels - the
    -- one-row full-name chips layered over each other)
    if S.tplChipHost ~= nil and not IsDestroyed(S.tplChipHost) then
        for i = 1, table.getn(TPL.PICK) do
            local _i = i
            local key = TPL.PICK[_i]
            local row = math.floor((_i - 1) / 5)
            local col = (_i - 1) - row * 5
            local b = Bitmap(S.tplChipHost)
            table.insert(S.tplRowCards, b)
            if key == S.tplPick then
                TexBg(b, 'btn_hover', COL.btnHover)
            else
                TexBg(b, 'btn_bg', COL.btnBg)
            end
            LayoutHelpers.AtLeftTopIn(b, S.tplChipHost,
                                      M(col * 86), M(row * 24))
            LayoutHelpers.SetWidth(b, M(82))
            LayoutHelpers.SetHeight(b, M(20))
            local label = T('tpl_c_' .. key)
            local t = CT(b, label, 10, FONT_B, true)
            table.insert(S.tplRowCards, t)
            t:SetColor(COL.text)
            t:DisableHitTest()
            LayoutHelpers.AtCenterIn(t, b)
            LayoutHelpers.DepthOverParent(t, b, 2)
            b.HandleEvent = function(self, event)
                if event.Type == 'MouseEnter' then
                    TexBg(self, 'btn_hover', COL.btnHover)
                elseif event.Type == 'MouseExit' then
                    if key == S.tplPick then
                        TexBg(self, 'btn_hover', COL.btnHover)
                    else
                        TexBg(self, 'btn_bg', COL.btnBg)
                    end
                elseif event.Type == 'ButtonPress'
                       and event.Modifiers.Left then
                    S.tplPick = key
                    TPL.RedrawAll()
                end
                return true
            end
        end
    end

    -- research buttons of the picked class (v71: collected first, then
    -- spread EVENLY - one row of up to four, two rows for more; every
    -- button one width, no label can reach its neighbour any more)
    if S.tplResHost ~= nil and not IsDestroyed(S.tplResHost) then
        local ids = {}
        for j = 1, table.getn(DATA.RESEARCH) do
            local def = DATA.RESEARCH[j]
            local dcls = DisplayClass(def)
            if def.classes ~= nil and def.classes[1] == 'TIER' then
                dcls = 'TIER'
            end
            if dcls == S.tplPick and not TPL.Off(def.id) then
                table.insert(ids, def.id)
            end
        end
        local n = table.getn(ids)
        if n > 0 then
            local perRow = n
            if perRow > 4 then perRow = math.ceil(n / 2) end
            if perRow > 4 then perRow = 4 end
            local gap = 6
            -- 440 = rw, the host width set in TPL.BuildWindow
            local wBtn = 440 - (perRow - 1) * gap
            wBtn = math.floor(wBtn / perRow)
            for c = 1, n do
                local _id = ids[c]
                local row = math.floor((c - 1) / perRow)
                local col = (c - 1) - row * perRow
                local b = Bitmap(S.tplResHost)
                table.insert(S.tplRowCards, b)
                TexBg(b, 'btn_bg', COL.btnBg)
                LayoutHelpers.AtLeftTopIn(b, S.tplResHost,
                                          M(col * (wBtn + gap)), M(row * 28))
                LayoutHelpers.SetWidth(b, M(wBtn))
                LayoutHelpers.SetHeight(b, M(24))
                local t = CT(b, TPL.ShortName(_id), 9, FONT_B, true)
                table.insert(S.tplRowCards, t)
                t:SetColor(COL.accent)
                t:DisableHitTest()
                LayoutHelpers.AtCenterIn(t, b)
                LayoutHelpers.DepthOverParent(t, b, 2)
                b.HandleEvent = function(self, event)
                    if event.Type == 'MouseEnter' then
                        TexBg(self, 'btn_hover', COL.btnHover)
                    elseif event.Type == 'MouseExit' then
                        TexBg(self, 'btn_bg', COL.btnBg)
                    elseif event.Type == 'ButtonPress'
                           and event.Modifiers.Left then
                        TPL.AddStep(_id)
                    end
                    return true
                end
            end
        end
    end

    -- step rows (TPL.RedrawSteps reuses S.tplRowCards, so it runs last)
    TPL.RedrawSteps()

    -- totals
    if S.tplTotTx ~= nil and not IsDestroyed(S.tplTotTx) then
        S.tplTotTx:SetText(TF('tpl_total',
            tostring(table.getn(ed.steps)) .. ' / '
            .. tostring(TPL.TotalLevels(ed.steps))))
    end
end

-- Module-scope GLOBAL on purpose (the ToggleSettings rule): the header
-- button handler calls it, and a local would ride into BuildPanel's
-- upvalue set over the Lua 5.0 limit of 32.
function ToggleTemplates()
    if S.tplOpen and S.tplWin ~= nil and not IsDestroyed(S.tplWin) then
        Snd(CUE_CLOSE)
        S.tplWin:Destroy()
        S.tplWin = nil
        S.tplCards = {}
        S.tplRowCards = {}
        S.tplOpen = false
        return
    end
    Snd(CUE_OPEN)
    S.tplOpen = true
    local ok, err = pcall(function()
        TPL.BuildWindow(GetFrame(0))
        TPL.RedrawAll()
    end)
    if not ok then
        LOG('Research Mode: templates window failed: ' .. tostring(err))
        if S.tplWin ~= nil and not IsDestroyed(S.tplWin) then
            S.tplWin:Destroy()
        end
        S.tplWin = nil
        S.tplCards = {}
        S.tplRowCards = {}
        S.tplOpen = false
    end
end

-- The labs window itself: a Group (wheel events reach only Group
-- containers), dragged by its head, remembers its place - the same
-- construction as the v20 queue expander.
function BuildLabsWindow()
    if S.labsWin ~= nil and not IsDestroyed(S.labsWin) then
        return
    end
    local xFrame = GetFrame(0)
    -- v85.1 (owner order 12.11): the labs window is now RESIZABLE (the
    -- fixed 760px width made text columns overlap on some setups). Size
    -- is remembered in the placement pref alongside position.
    local w = M(760)
    local h = math.floor(xFrame.Height() * 0.66)
    -- restore saved size if any (Prefs system, same as position)
    do
        local sizePref = LoadPlacement(LABS_WIN_PREF .. 'Size')
        if type(sizePref) == 'table' and sizePref.w and sizePref.h then
            w = math.max(M(500), math.min(sizePref.w, xFrame.Width() - M(20)))
            h = math.max(M(200), math.min(sizePref.h, xFrame.Height() - M(40)))
        end
    end

    local win = Group(xFrame)
    local winBg = Bitmap(win)
    RM_TexFaction(winBg, COL.head)
    LayoutHelpers.FillParent(winBg, win)
    winBg:DisableHitTest()
    LayoutHelpers.SetWidth(win, w)
    LayoutHelpers.SetHeight(win, h)
    -- default place: beside the panel in player mode, centered on the
    -- screen for a pure observer (replays land there too)
    local defX = math.floor(xFrame.Width() / 2 - w / 2)
    local defY = math.floor(xFrame.Height() * 0.12)
    if S.panel ~= nil and not IsDestroyed(S.panel) then
        defX = S.panel.Right() + 10
        defY = S.panel.Top()
    end
    ApplyPlacement(win, LABS_WIN_PREF, defX, defY)
    LayoutHelpers.DepthOverParent(win, xFrame, 1050)
    win.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            LabsWheel(event)
            return true
        end
        return false
    end

    -- head strip: title, hint, close button, drag by the head
    local head = Bitmap(win)
    TexBg(head, 'head_bg', COL.head)
    LayoutHelpers.LayoutFor(head)
        :Left(function() return win.Left() end)
        :Right(function() return win.Right() end)
        :Top(function() return win.Top() end)
        :Height(M(32))
        :Over(win, 2)
    local headTx = CT(head, T('labs_title'), 15, FONT_B, true)
    headTx:SetColor(COL.accent)
    headTx:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(headTx, head, M(10), M(3))
    LayoutHelpers.DepthOverParent(headTx, head, 2)
    local hintTx = CT(head, T('labs_hint'), 10, FONT_R, true)
    hintTx:SetColor(COL.dim)
    hintTx:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(hintTx, head, M(10), M(19))
    LayoutHelpers.DepthOverParent(hintTx, head, 2)

    local xBtn = Bitmap(head)
    TexBg(xBtn, 'danger_bg', COL.dangerBg)
    LayoutHelpers.LayoutFor(xBtn)
        :Right(function() return head.Right() - M(4) end)
        :Top(function() return head.Top() + M(3) end)
        :Width(M(26)):Height(M(26))
        :Over(head, 2)
    local xTx = CT(xBtn, 'X', 13, FONT_B, true)
    xTx:SetColor(COL.danger)
    xTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(xTx, xBtn)
    LayoutHelpers.DepthOverParent(xTx, xBtn, 2)
    xBtn.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            LabsWheel(event)
            return true
        end
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            ToggleLabs()
        end
        return true
    end

    head.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            LabsWheel(event)
            return true
        end
        if event.Type == 'ButtonPress' then
            local drag = Dragger()
            local offX = event.MouseX - win.Left()
            local offY = event.MouseY - win.Top()
            drag.OnMove = function(ds, x, y)
                win.Left:Set(x - offX)
                win.Top:Set(y - offY)
            end
            drag.OnRelease = function(ds)
                drag:Destroy()
                SavePlacement(LABS_WIN_PREF, win)
            end
            PostDragger(win:GetRootFrame(), event.KeyCode, drag)
        end
        return true
    end

    -- v85.1: resize grip (bottom-right corner, RQ observer pattern)
    local grip = Bitmap(win)
    TexBg(grip, 'head_bg', COL.accent)
    grip:DisableHitTest(false)
    LayoutHelpers.LayoutFor(grip)
        :Left(function() return win.Right() - M(14) end)
        :Top(function() return win.Bottom() - M(14) end)
        :Width(M(14)):Height(M(14))
        :Over(win, 10)
    local gripTx = CT(grip, '↘', 9, COL.dim, true)
    LayoutHelpers.AtCenterIn(gripTx, grip)
    LayoutHelpers.DepthOverParent(gripTx, grip, 2)
    grip.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' then
            local drag = Dragger()
            drag.OnMove = function(ds, x, y)
                local fw = GetFrame(0).Width()
                local fh = GetFrame(0).Height()
                local nw = math.max(M(500), math.min(x - win.Left() + M(7), fw - M(20)))
                local nh = math.max(M(200), math.min(y - win.Top() + M(7), fh - M(40)))
                LayoutHelpers.SetWidth(win, nw)
                LayoutHelpers.SetHeight(win, nh)
            end
            drag.OnRelease = function(ds)
                drag:Destroy()
                SavePlacement(LABS_WIN_PREF, win)
                pcall(function()
                    Prefs.SetToCurrentProfile(LABS_WIN_PREF .. 'Size', {
                        w = math.floor(win.Width()),
                        h = math.floor(win.Height()),
                    })
                    SavePreferences()
                end)
                RefreshLabs()
            end
            PostDragger(win:GetRootFrame(), event.KeyCode, drag)
        end
        return true
    end

    win:Hide()
    S.labsWin = win
end

-- Standalone launcher for observer / replay mode: a small framed mod
-- icon at the screen edge (the RM panel does not exist there).
function BuildLabsLauncher()
    if S.labsIcon ~= nil and not IsDestroyed(S.labsIcon) then
        return
    end
    local root = GetFrame(0)
    local btn = Bitmap(root)
    btn:SetSolidColor(COL.border)
    LayoutHelpers.SetWidth(btn, M(40))
    LayoutHelpers.SetHeight(btn, M(40))
    ApplyPlacement(btn, LABS_ICON_PREF,
        math.floor(root.Width() - M(52)),
        math.floor(root.Height() * 0.30))
    LayoutHelpers.DepthOverParent(btn, root, 1010)

    local ico = Bitmap(btn)
    pcall(function() ico:SetTexture(LAUNCHER) end)
    LayoutHelpers.FillParent(ico, btn)
    LayoutHelpers.DepthOverParent(ico, btn, 2)
    ico:DisableHitTest()

    -- a dark strip with the LABS label at the bottom of the icon (the
    -- same shape as the flask balance badge)
    local badge = Bitmap(btn)
    badge:SetSolidColor('dd050508')
    LayoutHelpers.LayoutFor(badge)
        :Left(function() return btn.Left() end)
        :Right(function() return btn.Right() end)
        :Bottom(function() return btn.Bottom() end)
        :Height(M(14))
        :Over(btn, 3)
    badge:DisableHitTest()
    local bdTx = CT(badge, T('labs_btn'), 9, FONT_B, true)
    bdTx:SetColor(COL.accent)
    bdTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(bdTx, badge)
    LayoutHelpers.DepthOverParent(bdTx, badge, 2)

    btn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            self:SetSolidColor(COL.accent)
        elseif event.Type == 'MouseExit' then
            self:SetSolidColor(COL.border)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            ToggleLabs()
        end
        return true
    end
    S.labsIcon = btn
    pcall(function()
        LOG('Research Mode v48: observer labs launcher built')
    end)
end

-- Rebuild every row of the labs window from S.tick (called once a
-- second from OnTick while the window is open, and at once after a
-- wheel notch / an expand click). Rows are created VISIBLE, so this
-- runs only while the window is open - the same leak rule as the
-- queue expander.
function RefreshLabs()
    if S.labsWin == nil or IsDestroyed(S.labsWin) then return end
    if not S.labsOpen then return end
    if S.tick == nil then return end

    LabsDestroyCards()
    local win = S.labsWin
    local isRes = IsResMode()

    -- ordered list of RM armies: civilians and hidden score lines are
    -- skipped (the same filter the FAF score tab uses)
    local armies = nil
    pcall(function() armies = GetArmiesTable().armiesTable end)
    local list = {}
    if type(armies) == 'table' then
        for idx, ad in armies do
            local _idx, _ad = idx, ad
            if type(_ad) == 'table' and _ad.civilian ~= true
               and _ad.showScore ~= false and S.tick[_idx] ~= nil then
                table.insert(list, { idx = _idx, data = _ad })
            end
        end
    end

    local rowH = M(30)
    local subH = M(22)
    local winW = win.Width()
    local winH = win.Height()

    -- the full listing height, for the scroll clamp (rows snap to the
    -- grid so a row is never cut in half - MAUI does not clip children)
    local totalH = M(44)
    local n = table.getn(list)
    for i = 1, n do
        local t = S.tick[list[i].idx]
        totalH = totalH + rowH
        if list[i].idx == S.labsExpand then
            totalH = totalH + subH
            local counts = { t.queue, t.tqueue, t.uqueue }
            for s = 1, 3 do
                local cnt = 0
                if counts[s] ~= nil then cnt = table.getn(counts[s]) end
                if cnt > 0 then
                    totalH = totalH + subH
                    local cap = cnt
                    if cap > 8 then cap = 8 end
                    totalH = totalH + cap * subH
                    if cnt > 8 then totalH = totalH + subH end
                end
            end
        end
    end
    local maxScroll = totalH - winH + M(8)
    if maxScroll < 0 then maxScroll = 0 end
    maxScroll = rowH * math.floor(maxScroll / rowH)
    if S.labsScrollY < 0 then S.labsScrollY = 0 end
    if S.labsScrollY > maxScroll then S.labsScrollY = maxScroll end
    local top = S.labsScrollY

    local function inBand(dy, h)
        return dy + h > 0 and dy < winH - M(8)
    end

    if n == 0 then
        local none = CT(win, T('labs_none'), 14, FONT_B, true)
        table.insert(S.labsCards, none)
        none:SetColor(COL.dim)
        none:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(none, win, M(20), M(60))
        return
    end

    -- v48 one-shot boot marker: the next game log proves the labs
    -- refresh really ran with data
    if not S.labsLogged then
        S.labsLogged = true
        pcall(function()
            LOG('Research Mode v48: labs refresh OK, '
                .. tostring(n) .. ' armies listed')
        end)
    end

    local y = M(44)
    for i = 1, n do
        local t = S.tick[list[i].idx]
        local _i, _e, _t = i, list[i], t
        local _dy = y - top

        if inBand(_dy, rowH) then
            local row = Bitmap(win)
            table.insert(S.labsCards, row)
            TexBg(row, 'card_bg', COL.btnBg)
            LayoutHelpers.LayoutFor(row)
                :Left(function() return win.Left() + M(10) end)
                :Right(function() return win.Right() - M(10) end)
                :Top(function() return win.Top() + _dy end)
                :Height(rowH)
                :Over(win, 3)

            -- an accent edge on the expanded row
            if _e.idx == S.labsExpand then
                local edge = Bitmap(row)
                table.insert(S.labsCards, edge)
                edge:SetSolidColor(COL.accent)
                LayoutHelpers.LayoutFor(edge)
                    :Left(function() return row.Left() end)
                    :Top(function() return row.Top() end)
                    :Width(M(3)):Height(rowH)
                    :Over(row, 2)
                edge:DisableHitTest()
            end

            -- army color chip
            local chip = Bitmap(row)
            table.insert(S.labsCards, chip)
            chip:SetSolidColor(LabsArmyColor(_e.data.color))
            LayoutHelpers.LayoutFor(chip)
                :Left(function() return row.Left() + M(10) end)
                :Top(function() return row.Top() + M(10) end)
                :Width(M(10)):Height(M(10))
                :Over(row, 2)
            chip:DisableHitTest()

            -- nickname (lifted army color), faction, tech tier
            local nick = CT(row,
                ClipBarText(tostring(_e.data.nickname or ('Army '
                    .. tostring(_e.idx))), M(116)),
                15, FONT_B, true)
            table.insert(S.labsCards, nick)
            nick:SetColor(LabsNickColor(_e.data.color))
            nick:DisableHitTest()
            LayoutHelpers.LayoutFor(nick)
                :Left(function() return row.Left() + M(26) end)
                :Top(function() return row.Top() + M(5) end)
                :Over(row, 2)

            -- v85.2: proportional column positions (percent of row width)
            -- so they never overlap regardless of window resize.
            -- 20.11 fix (owner screenshot "текст всё так же слипшийся"):
            -- the row is laid out by Left+Right anchors, its Width() stays
            -- at the creation-time value while Right() tracks the window -
            -- so every 0.x*iRowW column collapsed to the left edge. Derive
            -- the width from the live anchors instead.
            local iRowW = function()
                return math.max(row.Width(), row.Right() - row.Left())
            end
            local facTx = CT(row, LabsFacLabel(_t.faction), 12, FONT_R, true)
            table.insert(S.labsCards, facTx)
            facTx:SetColor(COL.dim)
            facTx:DisableHitTest()
            LayoutHelpers.LayoutFor(facTx)
                :Left(function() return row.Left() + math.floor(iRowW() * 0.18) end)
                :Top(function() return row.Top() + M(8) end)
                :Over(row, 2)

            local tierTxt = 'T1'
            local tierCol = COL.dim
            if _t.levels ~= nil then
                if _t.levels.tier3 ~= nil then
                    tierTxt = 'T3'; tierCol = TINT.TIER
                elseif _t.levels.tier2 ~= nil then
                    tierTxt = 'T2'; tierCol = TINT.TIER
                end
            end
            local tierTx = CT(row, tierTxt, 13, FONT_B, true)
            table.insert(S.labsCards, tierTx)
            tierTx:SetColor(tierCol)
            tierTx:DisableHitTest()
            LayoutHelpers.LayoutFor(tierTx)
                :Left(function() return row.Left() + math.floor(iRowW() * 0.26) end)
                :Top(function() return row.Top() + M(7) end)
                :Over(row, 2)

            -- current research: the first RUNNING entry of the three
            -- queues (buffs and tiers run one at a time, units are all
            -- parallel); waiting copies fall back to the raw label
            local cur = nil
            if _t.queue ~= nil and table.getn(_t.queue) > 0 then
                cur = _t.queue[1]
            end
            if cur == nil and _t.tqueue ~= nil
               and table.getn(_t.tqueue) > 0 then
                cur = _t.tqueue[1]
            end
            if cur == nil and _t.uqueue ~= nil
               and table.getn(_t.uqueue) > 0 then
                cur = _t.uqueue[1]
            end
            local nowTxt = T('labs_idle')
            local nowCol = COL.dim
            if cur ~= nil then
                local nm = QueueEntryName(cur)
                local isUnit = (string.sub(tostring(cur.id or ''), 1, 2) == 'U_')
                if not isUnit and cur.level ~= nil then
                    nm = nm .. ' ' .. TF('level_short', tostring(cur.level))
                end
                if cur.left ~= nil and cur.total ~= nil and cur.total > 0 then
                    local pct = math.floor(
                        (1 - (cur.left / cur.total)) * 100 + 0.5)
                    if pct < 0 then pct = 0 end
                    if pct > 100 then pct = 100 end
                    nowTxt = TF2('labs_now', nm, tostring(pct))
                else
                    nowTxt = TF('labs_now_raw', nm)
                end
                nowCol = COL.queued
                if cur.left == nil then nowCol = COL.dim end
            end
            -- v85 (owner report 11.11): the research name was clipped at
            -- ~230px and long buff names read half-written. Wider clip +
            -- the full name as the row tooltip.
            -- v85.2: clip to available space between tier col and econ col.
            -- v87 HOTFIX (owner screenshot 12.11): ClipBarText takes a
            -- NUMBER - the v85.2 closure arg killed RefreshLabs with
            -- "attempt to perform arithmetic" at panel.lua:585, leaving
            -- the labs rows without text. Plain number from the window
            -- width snapshot (row = window minus 10px margins); the
            -- refresh re-runs on every resize, so it tracks the grip.
            local nowTx = CT(row, ClipBarText(nowTxt,
                math.max(M(60), (winW - M(20)) * 0.38)), 13, FONT_B, true)
            pcall(function() nowTx:SetTooltipText(nowTxt) end)
            table.insert(S.labsCards, nowTx)
            nowTx:SetColor(nowCol)
            nowTx:DisableHitTest()
            LayoutHelpers.LayoutFor(nowTx)
                :Left(function() return row.Left() + math.floor(iRowW() * 0.30) end)
                :Top(function() return row.Top() + M(7) end)
                :Over(row, 2)

            -- economy: RP + income (or the kill bank), destroyed mass
            local econ
            if isRes then
                econ = TF('bank_head', FmtRP(_t.bank or 0))
            else
                -- v85.1: reverted the (net X/s) suffix from labs rows -
                -- it made lines too long and overlapped the neighbouring
                -- columns (owner screenshot 12.11). Gross rate only here;
                -- the net/drain split lives in the main panel header.
                econ = TF('rp_head', FmtRP(_t.rp or 0))
                    .. ' ' .. TF('rate_head', Fmt1(_t.rpRate or 0))
            end
            local econTx = CT(row, econ, 14, FONT_B, true)
            table.insert(S.labsCards, econTx)
            econTx:SetColor(RpColor(_t))
            econTx:DisableHitTest()
            LayoutHelpers.LayoutFor(econTx)
                :Right(function() return row.Right() - math.floor(iRowW() * 0.14) end)
                :Top(function() return row.Top() + M(6) end)
                :Over(row, 2)

            -- 20.11 fix (owner screenshot "текст накладывается друг на
            -- друга"): the "сейчас: <имя>" clip was a flat 38% of the
            -- window while the econ counter grows LEFT from its right
            -- anchor at 0.86*iRowW. Clip the name to the gap between the
            -- 0.30 column and the econ counter's reserved zone (0.86 minus
            -- a fixed reserve for the counter text itself) - computed from
            -- the live row width, no lazy-layout reads.
            local nowLeftPos = row.Left() + math.floor(iRowW() * 0.30)
            local availPx = math.floor(iRowW() * 0.56) - M(150)
            if availPx < M(50) then availPx = M(50) end
            nowTx:SetText(ClipBarText(nowTxt, availPx))

            local killTx = CT(row,
                TF('labs_mass_killed', FmtRP(_t.killTotal or 0)),
                12, FONT_R, true)
            table.insert(S.labsCards, killTx)
            killTx:SetColor(COL.dim)
            killTx:DisableHitTest()
            LayoutHelpers.LayoutFor(killTx)
                :Right(function() return row.Right() - M(8) end)
                :Top(function() return row.Top() + M(8) end)
                :Over(row, 2)

            row.HandleEvent = function(self, event)
                if event.Type == 'WheelRotation' then
                    LabsWheel(event)
                    return true
                elseif event.Type == 'MouseEnter' then
                    TexBg(self, 'card_hover', COL.btnHover)
                elseif event.Type == 'MouseExit' then
                    TexBg(self, 'card_bg', COL.btnBg)
                elseif event.Type == 'ButtonPress'
                       and event.Modifiers.Left then
                    if S.labsExpand == _e.idx then
                        S.labsExpand = -1
                    else
                        S.labsExpand = _e.idx
                    end
                    RefreshLabs()
                end
                return true
            end
        end
        y = y + rowH

        -- the expanded listing of this player's queues
        if _e.idx == S.labsExpand then
            local _dy2 = y - top
            if inBand(_dy2, subH) then
                local sm = TF2('bp_head',
                        tostring(math.floor(t.bp or 0)), Fmt1(t.speed or 1))
                    .. '  ·  ' .. TF3('kill_line',
                        FmtRP(t.killTotal or 0),
                        FmtRP(isRes and (t.bankGained or 0)
                                 or (t.rpKills or 0)),
                        T(isRes and 'kill_cur_bank' or 'kill_cur_rp'))
                local smTx = CT(win, sm, 12, FONT_R, true)
                table.insert(S.labsCards, smTx)
                smTx:SetColor(COL.dim)
                smTx:DisableHitTest()
                LayoutHelpers.LayoutFor(smTx)
                    :Left(function() return win.Left() + M(24) end)
                    :Top(function() return win.Top() + _dy2 + M(2) end)
                    :Over(win, 3)
            end
            y = y + subH

            local sections = {
                { labelKey = 'q_sec_buffs', tint = COL.accent,
                  list = t.queue },
                { labelKey = 'q_sec_tiers', tint = TINT.TIER,
                  list = t.tqueue },
                { labelKey = 'q_sec_units', tint = TINT.UNIT,
                  list = t.uqueue },
            }
            for s = 1, 3 do
                local sec = sections[s]
                local cnt = 0
                if sec.list ~= nil then cnt = table.getn(sec.list) end
                if cnt > 0 then
                    local _sec = sec
                    local _dyh = y - top
                    if inBand(_dyh, subH) then
                        local hTx = CT(win, T(_sec.labelKey)
                            .. ' (' .. tostring(cnt) .. ')',
                            13, FONT_B, true)
                        table.insert(S.labsCards, hTx)
                        hTx:SetColor(_sec.tint)
                        hTx:DisableHitTest()
                        LayoutHelpers.LayoutFor(hTx)
                            :Left(function()
                                return win.Left() + M(24)
                            end)
                            :Top(function()
                                return win.Top() + _dyh + M(2)
                            end)
                            :Over(win, 3)
                    end
                    y = y + subH

                    local cap = cnt
                    if cap > 8 then cap = 8 end
                    for j = 1, cap do
                        local q = sec.list[j]
                        local _dyq, _q = y - top, q
                        local _tint = sec.tint
                        if inBand(_dyq, subH) then
                            local bw = M(120)
                            local pct = -1
                            if _q.left ~= nil and _q.total ~= nil
                               and _q.total > 0 then
                                pct = math.floor(
                                    (1 - (_q.left / _q.total)) * 100 + 0.5)
                                if pct < 0 then pct = 0 end
                                if pct > 100 then pct = 100 end
                            end

                            local barBg = Bitmap(win)
                            table.insert(S.labsCards, barBg)
                            TexBg(barBg, 'bar_bg', COL.barBg)
                            LayoutHelpers.LayoutFor(barBg)
                                :Left(function()
                                    return win.Left() + M(24)
                                end)
                                :Top(function()
                                    return win.Top() + _dyq + M(6)
                                end)
                                :Width(bw):Height(M(10))
                                :Over(win, 3)
                            barBg:DisableHitTest()

                            local fill = Bitmap(barBg)
                            table.insert(S.labsCards, fill)
                            fill:SetSolidColor(_tint)
                            LayoutHelpers.LayoutFor(fill)
                                :Left(function() return barBg.Left() end)
                                :Top(function() return barBg.Top() end)
                                :Width(1):Height(M(10))
                                :Over(barBg, 2)
                            fill:DisableHitTest()
                            if pct >= 0 then
                                local fw = math.floor(bw * pct / 100)
                                if fw < 1 then fw = 1 end
                                LayoutHelpers.SetWidth(fill, fw)
                                table.insert(S.labsCards,
                                    BarGloss(fill, M(5)))
                            end

                            local nm = QueueEntryName(_q)
                            if string.sub(tostring(_q.id or ''), 1, 2)
                               ~= 'U_' and _q.level ~= nil then
                                nm = nm .. ' '
                                    .. TF('level_short',
                                        tostring(_q.level))
                            end
                            if _q.left == nil then
                                nm = nm .. ' - ' .. T('q_waiting')
                            end
                            if _q.paused == true then
                                nm = nm .. T('labs_flag_paused')
                            end
                            if _q.stalled == true then
                                nm = nm .. T('labs_flag_stalled')
                            end
                            if pct >= 0 then
                                nm = nm .. '  ' .. tostring(pct) .. '%'
                            end
                            local nmTx = CT(win,
                                ClipBarText(nm, M(360)), 13, FONT_B, true)
                            table.insert(S.labsCards, nmTx)
                            if _q.left ~= nil then
                                nmTx:SetColor(COL.good)
                            else
                                nmTx:SetColor(COL.dim)
                            end
                            nmTx:DisableHitTest()
                            LayoutHelpers.LayoutFor(nmTx)
                                :Left(function()
                                    return win.Left() + M(154)
                                end)
                                :Top(function()
                                    return win.Top() + _dyq + M(2)
                                end)
                                :Over(win, 3)
                        end
                        y = y + subH
                    end
                    if cnt > 8 then
                        local _dym = y - top
                        if inBand(_dym, subH) then
                            local mTx = CT(win,
                                TF('labs_more', tostring(cnt - 8)),
                                12, FONT_R, true)
                            table.insert(S.labsCards, mTx)
                            mTx:SetColor(COL.dim)
                            mTx:DisableHitTest()
                            LayoutHelpers.LayoutFor(mTx)
                                :Left(function()
                                    return win.Left() + M(24)
                                end)
                                :Top(function()
                                    return win.Top() + _dym + M(2)
                                end)
                                :Over(win, 3)
                        end
                        y = y + subH
                    end
                end
            end
        end
    end
end

-- v47 NOTE: the v42 "layer the Sync multipliers on top of DATA prices"
-- helper (SyncCostMults) is GONE. OnTick now pours the lobby multipliers
-- ONCE into DATA.CONFIG, so DATA.CostOf/RpCostOf already return the real
-- sim prices; multiplying by S.cfg again on top doubled every displayed
-- price (x3 lobby -> x9 card, tier 2 showed 90000 instead of 30000, the
-- owner's report 2026-10-03). Only unit prices keep a dedicated helper
-- (SyncUnitPriceOf): the unit RpMult never enters DATA.CONFIG.

-- v42: unit research price with the lobby unit/cost multipliers (the
-- sim computes mass * Units.RpMult * CostMult, floored at RpMin; the
-- UI-side CONFIG defaults are 1 so nothing doubles up). Returns the
-- RP price and the resource-mode ENERGY price.
local function SyncUnitPriceOf(bp)
    local mass = 100
    pcall(function()
        if bp ~= nil and bp.Economy ~= nil
           and bp.Economy.BuildCostMass ~= nil then
            mass = bp.Economy.BuildCostMass
        end
    end)
    local um, cm, er = 1, 1, 40
    if S.cfg ~= nil then
        um = tonumber(S.cfg.unitMult) or 1
        cm = tonumber(S.cfg.costMult) or 1
        er = tonumber(S.cfg.energyRatio) or 40
    end
    local v = mass * um * cm
    if v < 1 then v = 1 end
    v = math.floor(v + 0.5)
    local vmin = 100
    pcall(function()
        if DATA.CONFIG ~= nil and DATA.CONFIG.Units ~= nil
           and DATA.CONFIG.Units.RpMin ~= nil then
            vmin = DATA.CONFIG.Units.RpMin
        end
    end)
    if v < vmin then v = vmin end
    return v, math.floor(v * er + 0.5)
end

-- v61 (owner order 2026-10-09, poll vote "add the builder line"): the
-- "built by" signature of a unit card - a readable builder list built
-- from the BUILTBY* categories (the same tags CollectModUnits filters
-- on). Factories, engineers, commanders and the quantum gate are
-- grouped with their tiers; contiguous tier sets collapse to ranges
-- ({1,2,3} -> "T1-T3"), sparse ones join with "/" ({2,3} -> "T2/T3").
-- Anything exotic (field engineers, gantries...) falls through to the
-- raw tag tail so no builder is ever silently dropped. Returns nil for
-- tag-less blueprints (the card then simply shows no line).
local function BuiltByTierSpan(tiers)
    if table.getn(tiers) == 0 then return nil end
    table.sort(tiers)
    local parts = {}
    local runStart = tiers[1]
    local prev = tiers[1]
    for i = 2, table.getn(tiers) + 1 do
        local t = tiers[i]
        if t == nil or t ~= prev + 1 then
            if runStart == prev then
                table.insert(parts, tostring(runStart))
            elseif prev == runStart + 1 then
                table.insert(parts, tostring(runStart) .. '/' .. tostring(prev))
            else
                table.insert(parts, tostring(runStart) .. '-' .. tostring(prev))
            end
            if t ~= nil then runStart = t end
        end
        prev = t
    end
    return table.concat(parts, '/')
end

local function BuiltByLine(bp)
    local fac, eng, com = {}, {}, {}
    local gate, baseCom = false, false
    local extra = {}
    if bp ~= nil and bp.Categories ~= nil then
        for ci = 1, table.getn(bp.Categories) do
            local c = bp.Categories[ci]
            if c == 'BUILTBYTIER1FACTORY' then table.insert(fac, 1)
            elseif c == 'BUILTBYTIER2FACTORY' then table.insert(fac, 2)
            elseif c == 'BUILTBYTIER3FACTORY' then table.insert(fac, 3)
            elseif c == 'BUILTBYTIER1ENGINEER' then table.insert(eng, 1)
            elseif c == 'BUILTBYTIER2ENGINEER' then table.insert(eng, 2)
            elseif c == 'BUILTBYTIER3ENGINEER' then table.insert(eng, 3)
            elseif c == 'BUILTBYCOMMANDER' then baseCom = true
            elseif c == 'BUILTBYTIER2COMMANDER' then table.insert(com, 2)
            elseif c == 'BUILTBYTIER3COMMANDER' then table.insert(com, 3)
            elseif c == 'BUILTBYQUANTUMGATE' then gate = true
            elseif string.sub(tostring(c), 1, 7) == 'BUILTBY' then
                local tail = string.sub(tostring(c), 8)
                if tail ~= '' and not table.find(extra, tail) then
                    table.insert(extra, tail)
                end
            end
        end
    end
    local parts = {}
    local s = BuiltByTierSpan(fac)
    if s ~= nil then table.insert(parts, TF('bb_factory', s)) end
    s = BuiltByTierSpan(eng)
    if s ~= nil then table.insert(parts, TF('bb_engineer', s)) end
    if baseCom then table.insert(parts, T('bb_commander_base')) end
    s = BuiltByTierSpan(com)
    if s ~= nil then table.insert(parts, TF('bb_commander', s)) end
    if gate then table.insert(parts, T('bb_gate')) end
    for ei = 1, table.getn(extra) do
        table.insert(parts, extra[ei])
    end
    if table.getn(parts) == 0 then return nil end
    return TF('tt_builtby', table.concat(parts, ' · '))
end

-- v44/v45 UNIT RESEARCH TOOLTIP. v45 HOTFIX: this function lives BELOW
-- SyncUnitPriceOf and DestroyInfoTooltip ON PURPOSE. Lua locals are
-- invisible above their declaration - when v44 defined it earlier in
-- the file, SyncUnitPriceOf and DestroyInfoTooltip resolved to
-- nonexistent globals, every hover errored out ("access to nonexistent
-- global variable") and NOTHING appeared on screen.
-- v90.2: word wrap for the long unit descriptions in tooltips.
-- ShowInfoTooltip measures every row and stretches the box to the
-- widest one (no wrapping of its own) - a 200-char essay would blow
-- the box to the screen edge. ~58 chars keeps rows near the tooltip's
-- natural width.
local function WrapText(s, limit)
    local out = {}
    local line = ''
    for word in string.gmatch(tostring(s), '%S+') do
        if line == '' then
            line = word
        elseif string.len(line) + 1 + string.len(word) <= limit then
            line = line .. ' ' .. word
        else
            table.insert(out, line)
            line = word
        end
    end
    if line ~= '' then table.insert(out, line) end
    return out
end

local function ShowUnitTooltip(e, anchor)
    if e == nil or anchor == nil or IsDestroyed(anchor) then return end
    local bp = __blueprints[e.id]
    if bp == nil then return end

    local ok, err = pcall(function()
        local rp, ut = DATA.UnitRpOf(bp)

        -- v42: research price with the lobby unit/cost multipliers
        -- (SyncUnitPriceOf); the plain DATA.* prices run on file
        -- defaults only.
        local srp, se = SyncUnitPriceOf(bp)

        -- price line follows the active economy (same check as the
        -- footer labels: S.cfg.economy, absent until the first tick).
        -- v27 currency split: unit research is ENERGY ONLY in the
        -- resource mode.
        local priceTx
        if S.cfg ~= nil and S.cfg.economy == 'resources' then
            priceTx = TF('tt_price_res_energy', tostring(se))
        else
            priceTx = TF('tt_price_rp', tostring(srp))
        end

        -- v42 stat block: health, shield, speed, one block per weapon,
        -- death damage, build cost, build time (owner order). v44: it
        -- renders through ShowInfoTooltip - the same menu mechanics as
        -- the buff icons (shared slot, auto-fit width, separators).
        local statLines = UnitStatLines(bp)
        local lines = {
            { tx = tostring(e.name), size = 17, font = FONT_B, col = TINT.UNIT },
            { tx = tostring(e.desc), size = 13, col = COL.dim },
            { sep = true },
        }
        for si = 1, table.getn(statLines) do
            table.insert(lines, { tx = statLines[si] })
        end
        table.insert(lines, { sep = true })
        -- v90.2 (owner live test 05.11: "описаний нет в лабе - добавь"):
        -- the long unit description under the stat block - the same
        -- text the unit info window shows (the unitdescription.lua
        -- table, the pack hooks fill it for every mod unit); the
        -- English HelpText is the fallback for units without an entry
        local longDesc = nil
        pcall(function()
            local ud = import('/lua/ui/help/unitdescription.lua').Description
            if ud ~= nil then longDesc = ud[e.id] end
        end)
        if longDesc == nil and bp.Interface ~= nil then
            longDesc = bp.Interface.HelpText
        end
        if longDesc ~= nil and longDesc ~= '' then
            local wrapped = WrapText(longDesc, 58)
            for wi = 1, table.getn(wrapped) do
                table.insert(lines, { tx = wrapped[wi], size = 12,
                                      col = COL.dim })
            end
        end
        -- v61: the "built by" signature (owner poll vote) - who can
        -- actually build the unit once researched
        local bbTx = BuiltByLine(bp)
        if bbTx ~= nil then
            table.insert(lines, { tx = bbTx, col = COL.dim })
        end
        -- a foreign-faction unit carries no price: it can never be
        -- researched by this army (view-only, owner 2026-09-26)
        if IsForeignUnit(MyTick(), e) then
            table.insert(lines, { tx = T('st_foreign'), font = FONT_B,
                                  col = COL.bad })
            table.insert(lines, { tx = T('st_foreign_d'), col = COL.bad })
        else
            table.insert(lines, { tx = priceTx })
            table.insert(lines, { tx = TF('tt_time', tostring(ut)), col = COL.dim })
        end

        ShowInfoTooltip('unit:' .. tostring(e.id), anchor, lines, M(340))
    end)
    if not ok then
        DestroyInfoTooltip()
        LOG('Research Mode: unit tooltip failed: ' .. tostring(err))
    end
end

-- Price of one level in the ACTIVE currency. v27 currency split: only
-- the currencies the entry actually costs in are shown (buff research
-- is mass-only, tiers pay both). v47: no manual multiplier layering any
-- more - DATA prices already carry the lobby coefficients (OnTick pours
-- them into DATA.CONFIG once), the v42 on-top multiplication doubled
-- every displayed price.
local function PriceText(def, level)
    if IsResMode() then
        local m, e = DATA.CostOf(def, level)
        if e <= 0 and m > 0 then
            return TF('price_res_mass', FmtRP(m))
        end
        return TF2('price_res', FmtRP(m), FmtRP(e))
    end
    local v = math.floor(DATA.RpCostOf(def, level) + 0.5)
    return FmtRP(v) .. ' ' .. T('rp_unit')
end

-- "Paid X of Y" line of a queue entry in the active currency. v27
-- split: mass-only / energy-only / dual, by the entry's own prices.
local function PaidText(q)
    if q == nil then return '' end
    if IsResMode() then
        local ratio = 40
        if S.cfg ~= nil and S.cfg.energyRatio ~= nil then
            ratio = S.cfg.energyRatio
        end
        local pm = (q.paidMass or 0) + (q.paidBankM or 0)
        local pe = (q.paidEnergy or 0) + (q.paidBankE or 0) * ratio
        if (q.mass or 0) <= 0 and (q.energy or 0) > 0 then
            return TF2('pay_res_energy', FmtRP(pe), FmtRP(q.energy or 0))
        end
        if (q.energy or 0) <= 0 and (q.mass or 0) > 0 then
            return TF2('pay_res_mass', FmtRP(pm), FmtRP(q.mass or 0))
        end
        return TF4('pay_res', FmtRP(pm), FmtRP(q.mass or 0),
                   FmtRP(pe), FmtRP(q.energy or 0))
    end
    return TF2('paid_of', FmtRP(q.paidRp or 0), FmtRP(q.rp or 0))
        .. ' ' .. T('rp_unit')
end

-- Instant finish costs: (mass, energy) in resource mode,
-- (rp, nil) in RP mode.
local function InstantCostsOf(q, cfg)
    local m = 1.25
    if cfg ~= nil and cfg.instantMult ~= nil then m = cfg.instantMult end
    if IsResMode() then
        local ratio = 40
        if cfg ~= nil and cfg.energyRatio ~= nil then ratio = cfg.energyRatio end
        local leftM = (q.mass or 0) - (q.paidMass or 0) - (q.paidBankM or 0)
        local leftE = (q.energy or 0) - (q.paidEnergy or 0)
            - (q.paidBankE or 0) * ratio
        if leftM < 0 then leftM = 0 end
        if leftE < 0 then leftE = 0 end
        return math.floor(leftM * m + 0.5), math.floor(leftE * m + 0.5)
    end
    local left = (q.rp or 0) - (q.paidRp or 0)
    if left < 0 then left = 0 end
    return math.floor(left * m + 0.5), nil
end

-- INSTANT button label with the price in the active currency. v27
-- split: label in the currency(s) the entry actually carries.
local function InstantLabel(q, cfg)
    local cm, ce = InstantCostsOf(q, cfg)
    if IsResMode() then
        if cm <= 0 and ce > 0 then
            return TF('inst_res_energy', FmtRP(ce))
        end
        if ce <= 0 and cm > 0 then
            return TF('inst_res_mass', FmtRP(cm))
        end
        return TF2('inst_res', FmtRP(cm), FmtRP(ce))
    end
    return T('instant') .. ' ' .. FmtRP(cm) .. ' ' .. T('rp_unit')
end

-- Stalled marker in the active currency.
local function StalledText()
    if IsResMode() then return T('no_res') end
    return T('no_rp')
end

-- ---------------------------------------------------------------------
-- Hotkeys
-- ---------------------------------------------------------------------

local function RegisterHotkey()
    if S.keyDone then return end
    S.keyDone = true

    local ok = pcall(function()
        pcall(function()
            local kd = import('/lua/keymap/keydescriptions.lua').keyDescriptions
            for i = 1, table.getn(HOTKEYS) do
                local h = HOTKEYS[i]
                local desc = h.id
                if h.dkey ~= nil then
                    if h.darg ~= nil then
                        desc = TF(h.dkey, h.darg)
                    else
                        desc = T(h.dkey)
                    end
                end
                kd[h.id] = desc
            end
        end)

        for i = 1, table.getn(HOTKEYS) do
            local h = HOTKEYS[i]
            KeyMapper.SetUserKeyAction(h.id, {
                action   = h.cmd,
                category = 'Research Mode',
                order    = i,
            })
            if CurrentKey(h.id) == nil then
                KeyMapper.SetUserKeyMapping(h.key, nil, h.id)
            end
        end

        SavePreferences()
        IN_AddKeyMapTable(KeyMapper.GetKeyMappings())
    end)
    if not ok then
        LOG('Research Mode: hotkeys did not register '
            .. '(the panel opens by clicking the flask icon)')
    end
end

-- ---------------------------------------------------------------------
-- Building: page tabs
-- ---------------------------------------------------------------------

-- Forward declaration: BuildPage is defined below BuildTabs, and the
-- tab click handler rebuilds the content.
local BuildPage

local function BuildTabs()
    local n = table.getn(PAGES)
    -- v76: the header buttons (gear / GIVE RP / TEMPLATES) reach into
    -- the tab band from the right (v22 design: "the right half of the
    -- band is empty" - true for THREE tabs, false for five). The tab
    -- row now reserves the right band so nothing overlaps.
    local btnBand = M(320)
    local tabW = math.floor((L.W - 2 * L.PAD - (n - 1) * 4 - btnBand) / n)

    for i = 1, n do
        local pg = PAGES[i]
        local _i, _pg = i, pg
        local tint = PAGE_TINT[_pg.key] or COL.accent
        local label = T(_pg.tabKey)

        local bmp = Track(Bitmap(S.body))
        TexBg(bmp, 'tab_bg', COL.btnOff)
        LayoutHelpers.LayoutFor(bmp)
            :Left(function() return S.panel.Left() + L.PAD + (_i - 1) * (tabW + 4) end)
            :Top(function() return S.panel.Top() + L.HEAD + 4 end)
            :Width(tabW):Height(M(34))
            :Over(S.body, 2)

        local tx = Track(CT(bmp, label, 17, FONT_B, true))
        tx:SetColor(COL.dim)
        tx:DisableHitTest()
        LayoutHelpers.AtHorizontalCenterIn(tx, bmp)
        LayoutHelpers.AtVerticalCenterIn(tx, bmp)
        LayoutHelpers.DepthOverParent(tx, bmp, 2)

        local line = Track(Bitmap(bmp))
        line:SetSolidColor(tint)
        LayoutHelpers.LayoutFor(line)
            :Left(function() return bmp.Left() + 8 end)
            :Right(function() return bmp.Right() - 8 end)
            :Top(function() return bmp.Bottom() - 3 end)
            :Height(3)
            :Over(bmp, 2)
        line:DisableHitTest()
        line:Hide()

        -- registered so Refresh can re-apply the underline states (the
        -- panel-wide Show() may clear the hidden flags of ALL children,
        -- see the visibility note at ShowPanel)
        S.tabs[_pg.key] = { bmp = bmp, tx = tx, line = line }

        if _pg.key == S.page then
            TexBg(bmp, 'tab_active', Mix(COL.btnBg, tint, 0.30))
            tx:SetColor(tint)
            line:Show()
        end

        bmp.HandleEvent = function(self, event)
            if event.Type == 'ButtonPress' and event.Modifiers.Left then
                if S.page ~= _pg.key then
                    -- v20: an instant visibility flip, no rebuild
                    SwitchPage(_pg.key)
                end
            end
            return true
        end
    end
end

-- ---------------------------------------------------------------------
-- UPGRADES page: ICON-ONLY (owner order 2026-09-30: "all buffs on ONE
-- page without scrolling, remove all the values, keep only the icons" -
-- every value moved into the hover tooltip, INSTANT lives only in the
-- QUEUES window). One row of hex icons per section, seven sections,
-- sized to the worst-case page height so the page NEVER scrolls.
-- ---------------------------------------------------------------------

local BW = nil   -- upgrades page layout (filled at build)

local function DestroyBuffCards()
    -- the buff tooltip is frame-rooted - never leave it floating
    DestroyInfoTooltip()
    -- the order popup (v68) is parented to the buffs page too
    if S.ordWin ~= nil then
        if not IsDestroyed(S.ordWin) then S.ordWin:Destroy() end
        S.ordWin = nil
    end
    DestroyCards(S.buffCards)
    S.buffCards = {}
    S.buffRows = {}
    -- v69: the badges died with the cards, drop the stale registry
    S.tplMark = {}
end

-- Flat list of page elements (v24 two-column): sections sit in PAIRS on
-- a section row (left / right half of the page). it.y is the ABSOLUTE
-- pixel offset inside the page, it.px the ABSOLUTE pixel X of a hex -
-- the icons of a section are JUSTIFIED inside their half column (equal
-- gaps from the first to the last icon, not piled at the left edge).
-- v58: research kinds the lobby switched off (Sync.RSR.Cfg.off is the
-- id -> true MAP published by the sim; v73 fixed it - it used to sync
-- a plain id list no key lookup could ever match).
local function GroupOff(id)
    if S.cfg == nil or S.cfg.off == nil then return false end
    return S.cfg.off[id] == true
end

local function BuffItems()
    if S.buffItems ~= nil then return S.buffItems end
    local items = {}
    local y = 0
    for i = 1, table.getn(BUFF_ORDER) do
        local key = BUFF_ORDER[i]
        local _key = key
        -- parity of (i-1): FA Lua has NO `%` operator (v24 died at
        -- compile with "unexpected symbol near '%'", game_27880177),
        -- so the 0/1 column comes from floor arithmetic
        local colX = (i - 1) - 2 * math.floor((i - 1) / 2)
        if colX == 0 and i > 1 then
            y = y + BW.rowFixed + BW.hexH + BW.rowGap   -- next section row
        end
        table.insert(items, { hdr = true, clsKey = _key, colX = colX, y = y })

        -- justified horizontal spread inside the half column
        local cnt = BW.counts[_key] or 0
        local gx = 0
        if cnt > 0 then
            gx = math.floor((BW.halfW - cnt * BW.hexW) / (cnt + 1))
            if gx < BW.gap then gx = BW.gap end
        end
        local colBase = colX * (BW.halfW + BW.midGap)
        local c = 0
        for j = 1, table.getn(DATA.RESEARCH) do
            local def = DATA.RESEARCH[j]
            if DisplayClass(def) == _key and not GroupOff(def.id) then
                local px = colBase + gx + c * (BW.hexW + gx)
                table.insert(items,
                    { def = def, px = px, y = y + BW.hdrH + BW.gap })
                c = c + 1
            end
        end
    end
    -- hotkey slots Alt+1..8 - the first 8 cards of the list
    local slot = 0
    for i = 1, table.getn(items) do
        local it = items[i]
        if it.def ~= nil then
            slot = slot + 1
            if slot <= 8 then
                it.slot = slot
            end
        end
    end
    S.buffItems = items
    return items
end

-- v21 buff hover tooltip (owner order 2026-09-30): name, level (+ queue
-- count), next-level price in the ACTIVE currency, per-level gain and
-- the total already gained. Cached by id - repeated hovers are instant.
local function ShowBuffTooltip(def, anchor)
    if def == nil or anchor == nil or IsDestroyed(anchor) then return end
    local t = MyTick()
    local lvl = 0
    local queued = 0
    if t ~= nil then
        lvl = t.levels[def.id] or 0
        queued = QueuedFromTick(t, def.id)
    end
    local dcls = DisplayClass(def)
    local tint = TINT[dcls] or COL.accent
    local nextLvl = lvl + queued + 1
    local maxed = nextLvl > DATA.MaxOf(def)

    -- level line: plain level, or level + queued copies
    local lvlTx
    if maxed then
        lvlTx = TF('tt_buff_level', tostring(lvl))
            .. ' ' .. T('maxed')
    elseif queued > 0 then
        lvlTx = TF2('tt_buff_level_q', tostring(lvl), tostring(queued))
    else
        lvlTx = TF('tt_buff_level', tostring(lvl))
    end

    local lines = {
        { tx = ResName(def.id), size = 16, font = FONT_B, col = tint },
        { tx = ResDesc(def.id), size = 12, col = COL.dim },
        { sep = true },
        { tx = lvlTx, font = FONT_B },
        { tx = T('tt_buff_per') .. ' ' .. FmtEffect(def, 1), col = tint },
    }
    if lvl > 0 then
        -- v42 FIX (owner report: the accumulated total showed a bare
        -- "%"): tt_buff_total carries TWO %s placeholders but was fed
        -- to TF, which substitutes only the first - the second stayed
        -- on screen as the literal "%s". TF2 fills both.
        table.insert(lines, { tx = TF2('tt_buff_total',
            tostring(lvl), FmtEffect(def, lvl)) })
    end
    if not maxed then
        table.insert(lines, { sep = true })
        table.insert(lines, { tx = T('tt_buff_price') .. ' '
            .. PriceText(def, nextLvl), font = FONT_B, col = COL.text })
    end
    ShowInfoTooltip('buff:' .. def.id, anchor, lines, M(340))
end

-- Section header (v24): a colored strip across the section's HALF of
-- the page (left or right column).
local function BuildBuffHeader(it, sy)
    local _it = it
    local clsKey = _it.clsKey
    local tint = TINT[clsKey] or COL.accent
    local colBase = _it.colX * (BW.halfW + BW.midGap)

    local bar = Bitmap(S.buffWin)
    table.insert(S.buffCards, bar)
    TexBg(bar, 'hdr_bg', Mix(COL.head, tint, 0.18))
    LayoutHelpers.LayoutFor(bar)
        :Left(function() return BW.x() + colBase end)
        :Top(function() return BW.y() + sy end)
        :Width(BW.halfW)
        :Height(BW.hdrH)
        :Over(S.buffWin, 3)

    local mark = Bitmap(bar)
    table.insert(S.buffCards, mark)
    mark:SetSolidColor(tint)
    LayoutHelpers.LayoutFor(mark)
        :Left(function() return bar.Left() end)
        :Top(function() return bar.Top() end)
        :Width(3):Height(BW.hdrH)
        :Over(bar, 2)
    mark:DisableHitTest()

    local tx = CT(bar, T('cls_' .. clsKey), 12, FONT_B, true)
    table.insert(S.buffCards, tx)
    tx:SetColor(tint)
    tx:SetDropShadow(true)
    tx:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(tx, bar, M(12), M(1))
    LayoutHelpers.DepthOverParent(tx, bar, 2)
end

-- v68 (owner order 2026-10-18, task 2): the ORDER popup. Ctrl+LMB on a
-- buff card opens it: a 1..50 slider plus a numeric field; ORDER queues
-- that many copies at once (every copy re-checks the caps sim-side, so
-- a maxed research simply queues less). Lives in S.ordWin, parented to
-- the buffs page - DestroyBuffCards tears it down with the cards.
local function OpenOrderPopup(id, def)
    if S.buffWin == nil or IsDestroyed(S.buffWin) then return end
    if def == nil then return end
    if S.ordWin ~= nil and not IsDestroyed(S.ordWin) then
        S.ordWin:Destroy()
    end
    S.ordWin = nil

    local win = Bitmap(S.buffWin)
    S.ordWin = win
    RM_TexFaction(win, COL.bg)
    LayoutHelpers.SetWidth(win, M(320))
    LayoutHelpers.SetHeight(win, M(150))
    LayoutHelpers.AtCenterIn(win, S.buffWin)
    LayoutHelpers.DepthOverParent(win, S.buffWin, 1200)

    local cur = { n = 1 }
    local ed = nil
    local amt = nil

    local function closeWin()
        if S.ordWin == win then S.ordWin = nil end
        if not IsDestroyed(win) then win:Destroy() end
    end

    local function setAmt(n)
        n = math.floor(tonumber(n) + 0.5)
        if n < 1 then n = 1 end
        if n > 50 then n = 50 end
        cur.n = n
        amt:SetText('x' .. tostring(n))
        if ed ~= nil and not IsDestroyed(ed) then
            pcall(function() ed:SetText(tostring(n)) end)
        end
    end

    -- head with the close cross
    local head = Bitmap(win)
    TexBg(head, 'head_bg', COL.head)
    LayoutHelpers.LayoutFor(head)
        :Left(function() return win.Left() end)
        :Top(function() return win.Top() end)
        :Width(function() return win.Width() end)
        :Height(M(24))
        :Over(win, 1)
    local title = CT(head, T('ord_title'), 13, FONT_H, true)
    title:SetColor(COL.accent)
    title:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(title, head, M(10), M(3))
    LayoutHelpers.DepthOverParent(title, head, 3)

    local xbtn = Bitmap(head)
    TexBg(xbtn, 'btn_bg', COL.btnBg)
    LayoutHelpers.LayoutFor(xbtn)
        :Right(function() return head.Right() - M(4) end)
        :Top(function() return head.Top() + M(4) end)
        :Width(M(16)):Height(M(16))
        :Over(head, 3)
    local xtx = CT(xbtn, 'X', 10, FONT_B, true)
    xtx:SetColor(COL.dim)
    xtx:DisableHitTest()
    LayoutHelpers.AtCenterIn(xtx, xbtn)
    LayoutHelpers.DepthOverParent(xtx, xbtn, 2)
    xbtn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            Snd(CUE_CLOSE)
            closeWin()
        end
        return true
    end

    -- which buff is being ordered
    local nm = CT(win, T('res_' .. tostring(id) .. '_name'), 12, FONT_B, true)
    nm:SetColor(COL.text)
    nm:DisableHitTest()
    LayoutHelpers.AtTopCenterIn(nm, win, M(30), 0)
    LayoutHelpers.DepthOverParent(nm, win, 3)

    -- live amount caption
    amt = CT(win, 'x1', 12, FONT_B, true)
    amt:SetColor(COL.good)
    amt:DisableHitTest()
    LayoutHelpers.LayoutFor(amt)
        :Left(function() return win.Left() + M(272) end)
        :Top(function() return win.Top() + M(34) end)
        :Over(win, 3)

    -- the slider: 1..50, integer steps (the exact control of the
    -- transfer window and the settings screen)
    local sl = Slider(win, false, 1, 50,
        UIUtil.SkinnableFile('/slider02/slider_btn_up.dds'),
        UIUtil.SkinnableFile('/slider02/slider_btn_over.dds'),
        UIUtil.SkinnableFile('/slider02/slider_btn_down.dds'),
        UIUtil.SkinnableFile('/slider02/slider-back_bmp.dds'))
    LayoutHelpers.AtLeftTopIn(sl, win, M(16), M(58))
    LayoutHelpers.SetWidth(sl, M(240))
    LayoutHelpers.DepthOverParent(sl, win, 3)
    sl.OnScrub = function(self, v) setAmt(v) end
    sl.OnValueSet = function(self, v) setAmt(v) end
    sl:SetValue(1)

    -- the numeric field: a typed number WINS on ORDER (clamped 1..50)
    pcall(function()
        ed = Edit(win)
        pcall(function() ed:SetMaxChars(2) end)
        -- v87.10: SetNewFont on Edit triggers a LazyVar
        -- recursion (width re-evaluates from the font on the
        -- NEXT layout tick, outside this pcall; owner report:
        -- order buttons die after a few buys). Default font
        -- is fine for a 2-char number.

        pcall(function() ed:SetNewForegroundColor('FFFFFFFF') end)
        pcall(function() ed:SetNewBackgroundColor('FF1E1E1E') end)
        pcall(function() ed:ShowBackground(true) end)
        LayoutHelpers.SetWidth(ed, M(48))
        LayoutHelpers.SetHeight(ed, M(18))
        LayoutHelpers.AtLeftTopIn(ed, win, M(266), M(52))
        LayoutHelpers.DepthOverParent(ed, win, 3)
        pcall(function() ed:SetText('1') end)
        pcall(function() ed:EnableInput() end)
    end)

    -- hint
    local hint = CT(win, T('ord_hint'), 9, FONT_R, true)
    hint:SetColor(COL.dim)
    hint:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(hint, win, M(14), M(120))
    LayoutHelpers.DepthOverParent(hint, win, 3)

    -- ORDER
    local ok = Bitmap(win)
    TexBg(ok, 'btn_bg', COL.btnBg)
    LayoutHelpers.LayoutFor(ok)
        :Right(function() return win.Right() - M(14) end)
        :Bottom(function() return win.Bottom() - M(10) end)
        :Width(M(96)):Height(M(26))
        :Over(win, 3)
    local oktx = CT(ok, T('ord_ok'), 12, FONT_B, true)
    oktx:SetColor(COL.accent)
    oktx:DisableHitTest()
    LayoutHelpers.AtCenterIn(oktx, ok)
    LayoutHelpers.DepthOverParent(oktx, ok, 2)
    ok.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            Snd(CUE_DONE)
            local n = cur.n
            if ed ~= nil and not IsDestroyed(ed) then
                local v = nil
                pcall(function() v = tonumber(ed:GetText()) end)
                if v ~= nil then
                    v = math.floor(v + 0.5)
                    if v < 1 then v = 1 end
                    if v > 50 then v = 50 end
                    n = v
                end
            end
            SendBuy(id, n)
            closeWin()
        end
        return true
    end

    Snd(CUE_OPEN)
end

-- Buff card = ONE HEXAGONAL ICON (owner order 2026-09-30: "remove all
-- the values, keep only the icons"; v24 layout order). The hexagon
-- bitmap IS the button (hex_bg/hex_hover/hex_off textures - state
-- changes ONLY via HexSkin, never SetSolidColor). v24: the count
-- caption ("lv.5 x2 · 34s" - level, queued copies, time left) sits
-- UNDER the hexagon, next to the progress strip - NOT on the icon
-- itself (owner order 2026-10-01: "put the count caption NEAR the
-- icon, not right on it"). The hotkey badge stays on the hex (top
-- left). All the other values live in the hover tooltip
-- (ShowBuffTooltip); INSTANT is owned by the QUEUES window.
local function BuildBuffCard(it)
    local _it = it
    local def = _it.def
    local dcls = DisplayClass(def)
    local tint = TINT[dcls] or COL.accent
    local px = _it.px
    local sy = _it.y

    local hex = Bitmap(S.buffWin)
    table.insert(S.buffCards, hex)
    HexSkin(hex, 'bg')
    LayoutHelpers.LayoutFor(hex)
        :Left(function() return BW.x() + px end)
        :Top(function() return BW.y() + sy end)
        :Width(BW.hexW):Height(BW.hexH)
        :Over(S.buffWin, 3)

    local iSz = math.floor(math.min(BW.hexW, BW.hexH) * 0.58)
    local icon = Bitmap(hex)
    table.insert(S.buffCards, icon)
    pcall(function()
        icon:SetTexture(ICON_DIR .. def.id .. '.png')
    end)
    LayoutHelpers.LayoutFor(icon)
        :Width(iSz):Height(iSz)
        :Over(hex, 2)
    LayoutHelpers.AtCenterIn(icon, hex)
    icon:DisableHitTest()

    -- hotkey badge (top left of the hex)
    local hk = CT(hex, '', 9, FONT_B, true)
    table.insert(S.buffCards, hk)
    hk:SetColor(COL.dim)
    hk:SetDropShadow(true)
    hk:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(hk, hex, M(4), M(2))
    LayoutHelpers.DepthOverParent(hk, hex, 3)

    -- v69 (queue task 16): template badge (top right of the hex) - the
    -- number of levels of THIS research inside the launched template.
    -- Hidden by default; TPL.UpdateMarks flips the registered badges.
    -- If the card is (re)built while a template is running, show at
    -- once from the global (cards rebuild on tab switches).
    local _tid = def.id
    local tmark = CT(hex, '', 9, FONT_B, true)
    table.insert(S.buffCards, tmark)
    tmark:SetColor('ffffd54a')
    tmark:SetDropShadow(true)
    tmark:DisableHitTest()
    LayoutHelpers.AtRightTopIn(tmark, hex, M(4), M(2))
    LayoutHelpers.DepthOverParent(tmark, hex, 3)
    S.tplMark[_tid] = tmark
    local _ta = rawget(_G, 'RSR_TPL_ACTIVE')
    if type(_ta) == 'table' and _ta[_tid] ~= nil then
        tmark:SetText(tostring(_ta[_tid]))
        tmark:Show()
    else
        tmark:Hide()
    end

    -- v24 count caption UNDER the hex (under the progress strip):
    -- "lv.N" + "xM · time" merged into one short line, centered on the
    -- hex - it may stick out a few pixels on narrow hexes, that is fine
    -- (MAUI never clips children)
    local lbl = CT(hex, '', 9, FONT_B, true)
    table.insert(S.buffCards, lbl)
    lbl:SetColor(COL.text)
    lbl:SetDropShadow(true)
    lbl:DisableHitTest()
    LayoutHelpers.AtTopCenterIn(lbl, hex, BW.hexH + M(7), 0)
    LayoutHelpers.DepthOverParent(lbl, hex, 3)

    -- progress strip: a separate bar under the hexagon (active
    -- research - animated by the ticker; queued copies - green).
    local fill = Bitmap(S.buffWin)
    table.insert(S.buffCards, fill)
    fill:SetSolidColor(tint)
    LayoutHelpers.LayoutFor(fill)
        :Left(function() return hex.Left() end)
        :Top(function() return hex.Top() + BW.hexH + M(2) end)
        :Width(0):Height(3)
        :Over(S.buffWin, 3)
    fill:DisableHitTest()

    -- v68 (owner order 2026-10-18, task 3): the per-buff RESET button
    -- UNDER the card, below the count caption. Hidden by default - a
    -- permanent button would collide with the v24 layout math - and
    -- revealed on hex hover (hovering another card hides it again).
    local _id = def.id
    local _def = def
    local rst = Bitmap(S.buffWin)
    table.insert(S.buffCards, rst)
    TexBg(rst, 'btn_bg', COL.btnBg)
    LayoutHelpers.AtTopCenterIn(rst, hex, BW.hexH + M(19), 0)
    LayoutHelpers.SetWidth(rst, M(42))
    LayoutHelpers.SetHeight(rst, M(12))
    LayoutHelpers.DepthOverParent(rst, S.buffWin, 6)
    local rtx = CT(rst, T('reset_one'), 8, FONT_B, true)
    table.insert(S.buffCards, rtx)
    rtx:SetColor(COL.accent)
    rtx:DisableHitTest()
    LayoutHelpers.AtCenterIn(rtx, rst)
    LayoutHelpers.DepthOverParent(rtx, rst, 2)
    rst:Hide()
    rst.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
            self:Hide()
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            SendResetOne(_id)
        end
        return true
    end

    hex.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            HexSkin(self, 'hover')
            ShowBuffTooltip(_def, self)
            -- reveal THIS card's RESET button, hide every other's
            for _rid, _row in S.buffRows do
                if _row.rst ~= nil and not IsDestroyed(_row.rst) then
                    if _rid == _id then _row.rst:Show() else _row.rst:Hide() end
                end
            end
            rst:Show()
        elseif event.Type == 'MouseExit' then
            HexSkin(self, 'bg')
            HideInfoTooltip()
        elseif event.Type == 'ButtonPress' then
            if event.Modifiers.Left then
                -- shift+LMB queues five levels at once (v13, owner
                -- order 2026-09-26 - "fingers hurt from clicking");
                -- ctrl+shift+LMB queues fifty, ctrl+LMB opens the
                -- quantity popup (v68, owner order 2026-10-18).
                -- NOTE: mouse events carry the key as Modifiers.Ctrl -
                -- there IS no Modifiers.Control in this engine (base
                -- game worldview.lua reads .Ctrl); with the wrong name
                -- every ctrl combo silently fell back to a plain click
                if event.Modifiers.Ctrl and event.Modifiers.Shift then
                    SendBuy(_id, 50)
                elseif event.Modifiers.Ctrl then
                    OpenOrderPopup(_id, _def)
                elseif event.Modifiers.Shift then
                    SendBuy(_id, 5)
                else
                    SendBuy(_id)
                end
            elseif event.Modifiers.Right then
                -- RMB cancels one queued copy (full refund); shift x5,
                -- ctrl+shift x50 (v68, owner order 2026-10-18;
                -- .Ctrl, not .Control - see the LMB branch note)
                if event.Modifiers.Ctrl and event.Modifiers.Shift then
                    SendCancel(_id, 50)
                elseif event.Modifiers.Shift then
                    SendCancel(_id, 5)
                else
                    SendCancel(_id)
                end
            end
        end
        return true
    end

    S.buffRows[_id] = {
        btn = hex, hex = hex, lbl = lbl, fill = fill, rst = rst,
        def = def, id = _id, hk = hk, tint = tint, barW = BW.hexW,
        slot = _it.slot,
    }
end

-- v21: everything is built once - the page NEVER scrolls (icon size is
-- derived from the worst-case page height in BuildBuffsWindow), so the
-- pixel-offset virtualization of v8 is gone.
local function RebuildBuffCards()
    DestroyBuffCards()
    if BW == nil or S.buffWin == nil or IsDestroyed(S.buffWin) then return end
    local items = BuffItems()
    for i = 1, table.getn(items) do
        local it = items[i]
        if it.hdr then
            BuildBuffHeader(it, it.y)
        else
            BuildBuffCard(it)
        end
    end
end


-- ---------------------------------------------------------------------
-- TIERS page: two big cards
-- ---------------------------------------------------------------------

local function BuildTierCard(def, cx)
    local _def, _cx = def, cx
    local tint = TINT.TIER

    local tierW = math.floor((L.W - 2 * L.PAD - L.PAD) / 2)
    local bodyTop = S.panel.Top() + L.HEAD + L.TABS + M(16)
    local tierH = S.panel.Height() - L.HEAD - L.TABS - M(16) - L.FOOT - M(36)
    -- v81.2 (owner crash report 26.10: the TIER tab hard-crashes the
    -- game): a squashed panel made tierH tiny/negative, and the
    -- watermark below then asked the engine for a giant or negative
    -- font - both kill the process outright. Keep the card sane.
    if tierH < M(120) then tierH = M(120) end
    if tierW < M(120) then tierW = M(120) end

    -- v20: parented to the persistent tier container (S.tierWin),
    -- never to S.body directly - the page cache needs one container
    -- per page to flip the visibility of
    local frame = Track(Bitmap(S.tierWin))
    frame:SetSolidColor('9604060e')
    LayoutHelpers.LayoutFor(frame)
        :Left(function()
            return S.panel.Left() + L.PAD + _cx * (tierW + L.PAD) - 3
        end)
        :Top(function() return bodyTop - 3 end)
        :Width(tierW + 6):Height(tierH + 6)
        :Over(S.tierWin, 1)

local btn = Track(Bitmap(S.tierWin))
CardSkin(btn, 'bg')
LayoutHelpers.LayoutFor(btn)
:Left(function()
return S.panel.Left() + L.PAD + _cx * (tierW + L.PAD)
end)
:Top(function() return bodyTop end)
:Width(tierW):Height(tierH)
:Over(frame, 2)

-- v81.4 (owner crash log 27.10: 'Clamping character u+0054' then
-- 'Right edge of character u+ffff is not black!' = the font renderer
-- dies on the giant watermark glyph): the watermark is REMOVED
-- entirely - the card already has the compact T2/T3 badge below.

    local badge = Track(CT(btn,
        (_def.id == 'tier3' and 'T3') or 'T2', 40, FONT_H, true))
    badge:SetColor(tint)
    badge:SetDropShadow(true)
    badge:DisableHitTest()
    LayoutHelpers.LayoutFor(badge)
        :Left(function() return btn.Left() + M(28) end)
        :Top(function() return btn.Top() + M(14) end)
        :Over(btn, 3)

    local name = Track(CT(btn, ResName(_def.id), 24, FONT_B, true))
    name:SetColor(COL.good)
    name:DisableHitTest()
    LayoutHelpers.LayoutFor(name)
        :Left(function() return btn.Left() + M(150) end)
        :Top(function() return btn.Top() + M(28) end)
        :Over(btn, 3)

    local status = Track(CT(btn, '', 19, FONT_B, true))
    status:SetColor(tint)
    status:DisableHitTest()
    LayoutHelpers.LayoutFor(status)
        :Right(function() return btn.Right() - M(18) end)
        :Top(function() return btn.Top() + M(22) end)
        :Over(btn, 3)

    local desc = Track(CT(btn, ResDesc(_def.id), 16, FONT_R, true))
    desc:SetColor(COL.dim)
    desc:DisableHitTest()
    LayoutHelpers.LayoutFor(desc)
        :Left(function() return btn.Left() + M(28) end)
        :Top(function() return btn.Top() + M(96) end)
        :Over(btn, 3)

    -- v47: the war line (mass destroyed + RP from kills) moved from
    -- the tier cards into the header, next to the RP counter; the
    -- freed vertical slot on the card stays empty.

    local cost = Track(CT(btn, '', 22, FONT_B, true))
    cost:DisableHitTest()
    LayoutHelpers.LayoutFor(cost)
        :Left(function() return btn.Left() + M(28) end)
        :Top(function() return btn.Top() + M(160) end)
        :Over(btn, 3)

    local timeTx = Track(CT(btn, '', 16, FONT_R, true))
    timeTx:SetColor(COL.dim)
    timeTx:DisableHitTest()
    LayoutHelpers.LayoutFor(timeTx)
        :Left(function() return btn.Left() + M(28) end)
        :Top(function() return btn.Top() + M(200) end)
        :Over(btn, 3)

    local payTx = Track(CT(btn, '', 16, FONT_B, true))
    payTx:SetColor(COL.dim)
    payTx:DisableHitTest()
    LayoutHelpers.LayoutFor(payTx)
        :Left(function() return btn.Left() + M(28) end)
        :Top(function() return btn.Top() + M(232) end)
        :Over(btn, 3)

    local queueTx = Track(CT(btn, '', 16, FONT_B, true))
    queueTx:SetColor(COL.queued)
    queueTx:DisableHitTest()
    LayoutHelpers.LayoutFor(queueTx)
        :Left(function() return btn.Left() + M(28) end)
        :Top(function() return btn.Top() + M(264) end)
        :Over(btn, 3)

    local barBg = Track(Bitmap(btn))
    TexBg(barBg, 'bar_bg', COL.barBg)
    LayoutHelpers.LayoutFor(barBg)
        :Left(function() return btn.Left() + M(28) end)
        :Top(function() return btn.Top() + tierH - M(50) end)
        :Width(tierW - M(52)):Height(M(20))
        :Over(btn, 3)
    barBg:DisableHitTest()

    local fill = Track(Bitmap(barBg))
    fill:SetSolidColor(tint)
    LayoutHelpers.AtLeftTopIn(fill, barBg, 0, 0)
    LayoutHelpers.SetHeight(fill, M(20))
    LayoutHelpers.SetWidth(fill, 0)
    fill:DisableHitTest()
    LayoutHelpers.DepthOverParent(fill, barBg, 2)
    Track(BarGloss(fill, M(10)))

    local _id = _def.id
    btn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            CardSkin(self, 'hover')
        elseif event.Type == 'MouseExit' then
            CardSkin(self, 'bg')
        elseif event.Type == 'ButtonPress' then
            if event.Modifiers.Left then
                SendBuy(_id)
            elseif event.Modifiers.Right then
                SendCancel(_id)
            end
        end
        return true
    end

    S.tierRows[_id] = {
        btn = btn, status = status,
        cost = cost, time = timeTx, pay = payTx, queue = queueTx,
        fill = fill, def = _def, id = _id,
        barW = tierW - M(52),
    }
end

-- ---------------------------------------------------------------------
-- UNITS page: window with scrolling and filters
-- ---------------------------------------------------------------------

local UW = nil   -- units window layout (filled at build)

local function DestroyUnitCards()
    -- the hover tooltip lives on the frame root - nothing else would
    -- ever hide it when the cards die (v44: same shared slot as the
    -- buff icons)
    DestroyInfoTooltip()
    DestroyCards(S.unitCards)
    S.unitCards = {}
    S.unitRows = {}
end

local function UpdateUnitScrollLabel()
    if UW == nil or S.unitView == nil then return end
    if S.unitScrollTx == nil or IsDestroyed(S.unitScrollTx) then return end
    local n = table.getn(S.unitView)
    if n <= 0 then
        S.unitScrollTx:SetText(T('nothing_found'))
        return
    end
    local last = S.unitScroll + UW.cap
    if last > n then last = n end
    S.unitScrollTx:SetText(TF3('range_of',
        tostring(S.unitScroll + 1), tostring(last), tostring(n)))
end

-- Forward declarations: unit cards reference the scroll and the wheel
-- before their main definition below, so those are defined by
-- ASSIGNMENT (otherwise a separate variable would come out and the
-- references would stay empty).
local ScrollUnits
local UnitWheel

local function BuildUnitCard(e, slot)
    local _e, _slot = e, slot
    local rid = 'U_' .. _e.id
    local row = math.floor((_slot - 1) / UW.cols)     -- no % operator
    local cx = (_slot - 1) - row * UW.cols

    local btn = Bitmap(S.unitWin)
    table.insert(S.unitCards, btn)
    CardSkin(btn, 'bg')
    LayoutHelpers.LayoutFor(btn)
        :Left(function() return UW.x() + cx * (UW.cardW + UW.gap) end)
        :Top(function() return UW.y() + row * (UW.cardH + UW.gap) end)
        :Width(UW.cardW):Height(UW.cardH)
        :Over(S.unitWin, 3)

    local icon = Bitmap(btn)
    table.insert(S.unitCards, icon)
    SetUnitIcon(icon, _e.id)
    LayoutHelpers.LayoutFor(icon)
        :Left(function() return btn.Left() + M(8) end)
        :Top(function() return btn.Top() + M(14) end)
        :Width(M(66)):Height(M(66))
        :Over(btn, 2)
    icon:DisableHitTest()

    local name = CT(btn, _e.name, 19, FONT_B, true)
    table.insert(S.unitCards, name)
    name:SetColor(COL.good)
    name:DisableHitTest()
    LayoutHelpers.LayoutFor(name)
        :Left(function() return btn.Left() + M(86) end)
        :Top(function() return btn.Top() + M(8) end)
        :Over(btn, 3)

    local cost = CT(btn, '', 15, FONT_R, true)
    table.insert(S.unitCards, cost)
    cost:DisableHitTest()
    LayoutHelpers.LayoutFor(cost)
        :Left(function() return btn.Left() + M(86) end)
        :Top(function() return btn.Top() + M(38) end)
        :Over(btn, 3)

    local status = CT(btn, '', 15, FONT_B, true)
    table.insert(S.unitCards, status)
    status:DisableHitTest()
    LayoutHelpers.LayoutFor(status)
        :Right(function() return btn.Right() - M(12) end)
        :Top(function() return btn.Top() + M(38) end)
        :Over(btn, 3)

    local desc = CT(btn, _e.desc, 14, FONT_R, true)
    table.insert(S.unitCards, desc)
    desc:SetColor(COL.dim)
    desc:DisableHitTest()
    LayoutHelpers.LayoutFor(desc)
        :Left(function() return btn.Left() + M(86) end)
        :Top(function() return btn.Top() + M(64) end)
        :Over(btn, 3)

    -- thin progress strip on top of the card (active research)
    local fill = Bitmap(btn)
    table.insert(S.unitCards, fill)
    fill:SetSolidColor(TINT.UNIT)
    LayoutHelpers.AtLeftTopIn(fill, btn, 0, 0)
    LayoutHelpers.SetHeight(fill, 3)
    LayoutHelpers.SetWidth(fill, 0)
    fill:DisableHitTest()
    LayoutHelpers.DepthOverParent(fill, btn, 2)

    -- INSTANT button (visible only on a queued unit).
    local instBtn = Bitmap(btn)
    table.insert(S.unitCards, instBtn)
    TexBg(instBtn, 'instant_bg', COL.instantBg)
    LayoutHelpers.LayoutFor(instBtn)
        :Right(function() return btn.Right() - M(10) end)
        :Top(function() return btn.Top() + UW.cardH - M(30) end)
        :Width(M(200)):Height(M(24))
        :Over(btn, 4)
    local instTx = CT(instBtn, '', 11, FONT_B, true)
    table.insert(S.unitCards, instTx)
    instTx:SetColor(COL.instant)
    instTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(instTx, instBtn)
    LayoutHelpers.DepthOverParent(instTx, instBtn, 2)
    instBtn.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            UnitWheel(event)
            return true
        end
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            SendInstant(rid)
        end
        return true
    end
    instBtn:Hide()

    btn.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            UnitWheel(event)
            return true
        elseif event.Type == 'MouseEnter' then
            -- v22: uniform hover highlight across ALL card types (the
            -- upgrade hexes and the tier cards already had one)
            CardSkin(self, 'hover')
            ShowUnitTooltip(_e, btn)
            return false
        elseif event.Type == 'MouseExit' then
            CardSkin(self, 'bg')
            HideInfoTooltip()
            return false
        elseif event.Type == 'ButtonPress' then
            -- foreign-faction cards are view-only (the sim refuses the
            -- purchase anyway - this guard keeps the click honest)
            if IsForeignUnit(MyTick(), _e) then
                return true
            end
            if event.Modifiers.Left then
                SendBuy(rid)
            elseif event.Modifiers.Right then
                SendCancel(rid)
            end
            return true
        end
        return false
    end

    S.unitRows[rid] = {
        btn = btn, cost = cost, status = status, fill = fill,
        e = _e, id = rid, barW = UW.cardW,
        instBtn = instBtn, instTx = instTx,
    }
end

local function RebuildUnitCards()
    DestroyUnitCards()
    if UW == nil or S.unitView == nil or S.unitWin == nil
       or IsDestroyed(S.unitWin) then return end
    local n = table.getn(S.unitView)
    local maxScroll = n - UW.cap
    if maxScroll < 0 then maxScroll = 0 end
    if S.unitScroll > maxScroll then S.unitScroll = maxScroll end
    if S.unitScroll < 0 then S.unitScroll = 0 end
    local last = S.unitScroll + UW.cap
    if last > n then last = n end
    for i = S.unitScroll + 1, last do
        BuildUnitCard(S.unitView[i], i - S.unitScroll)
    end
    UpdateUnitScrollLabel()
end

-- Scroll by rows of cards (a row = UW.cols units).
ScrollUnits = function(rows)
    if UW == nil or S.unitView == nil then return end
    local n = table.getn(S.unitView)
    local maxScroll = n - UW.cap
    if maxScroll < 0 then maxScroll = 0 end
    local ns = S.unitScroll + rows * UW.cols
    if ns > maxScroll then ns = maxScroll end
    if ns < 0 then ns = 0 end
    if ns ~= S.unitScroll then
        S.unitScroll = ns
        RebuildUnitCards()
    end
end

-- Mouse wheel over the UNITS page: one notch = one grid row. Caught
-- both by the Group window and by the cards/chips/buttons inside -
-- the event is forwarded here in any case.
UnitWheel = function(event)
    pcall(function()
        local d = event.WheelRotation
        if d == nil then d = 0 end
        if d > 0 then
            ScrollUnits(-4)
        elseif d < 0 then
            ScrollUnits(4)
        end
    end)
end

-- v20: forward-declared at the top - the chips below and SwitchPage
-- share this one function.
UnitFilterApply = function()
    local src = UnitDefs()
    local view = {}
    for i = 1, table.getn(src) do
        local e = src[i]
        local ok = true
        if S.unitFTech > 0 and e.tech ~= S.unitFTech then ok = false end
        -- v90: 'ALL' units (cross-faction) match EVERY faction chip
        if S.unitFFac ~= '' and e.faction ~= S.unitFFac
           and e.faction ~= 'ALL' then ok = false end
        -- v53: the chip filter works on the CATEGORY (owner's six
        -- groups), not the old domain.
        if S.unitFCat ~= '' and e.cat ~= S.unitFCat then ok = false end
        if ok then table.insert(view, e) end
    end
    S.unitView = view
    -- v27 scroll memory (owner order 2026-10-01): the scroll position
    -- SURVIVES filter changes and page switches - RebuildUnitCards
    -- clamps it to the new view size. The position still resets on a
    -- new game, because that is a fresh UI session (module state).
    RebuildUnitCards()
end

-- v20: a chip registers its kind+value so a filter change can
-- RE-SKIN it in place (TexBg + text color) instead of rebuilding the
-- whole units window.
local function UnitChip(win, label, x, y, w, isActive, onClick, kind, val)
    local _x, _y = x, y
    local chip = Track(Bitmap(win))
    if isActive then
        TexBg(chip, 'chip_active', Mix(COL.btnBg, TINT.UNIT, 0.45))
    else
        TexBg(chip, 'chip_bg', COL.btnOff)
    end
    -- v54 (owner order 2026-10-04: "the subcategory labels overlap -
    -- widen them"): the label is measured FIRST and the chip widens to
    -- fit it. The font scale and the cell scale are INDEPENDENT
    -- sliders, so a fixed chip width lets a large font spill the
    -- centered text onto the neighbour chip.
    local tx = Track(CT(chip, label, 14, FONT_B, true))
    if isActive then
        tx:SetColor(TINT.UNIT)
    else
        tx:SetColor(COL.dim)
    end
    tx:DisableHitTest()
    local txw = 0
    pcall(function() txw = tx:Width() or 0 end)
    local _w = w
    if txw + M(20) > _w then
        _w = math.floor(txw + M(20) + 0.5)
    end
    LayoutHelpers.LayoutFor(chip)
        :Left(function() return win.Left() + _x end)
        :Top(function() return win.Top() + _y end)
        :Width(_w):Height(M(28))
        :Over(win, 2)
    LayoutHelpers.AtCenterIn(tx, chip)
    LayoutHelpers.DepthOverParent(tx, chip, 2)
    table.insert(S.unitChips, { bmp = chip, tx = tx, kind = kind, val = val })
    chip.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            UnitWheel(event)
            return true
        end
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            onClick()
        end
        return true
    end
    return chip
end

-- Current "active" state of a chip by its kind+value.
local function ChipActive(kind, val)
    if kind == 'tech' then return S.unitFTech == val end
    if kind == 'fac'  then return S.unitFFac == val end
    if kind == 'dom'  then return S.unitFCat == val end
    if kind == 'upause' then
        if S.unitPauseLocal ~= nil then return S.unitPauseLocal end
        local t = MyTick()
        return (t ~= nil and t.paused ~= nil and t.paused.unit == true)
    end
    return false
end

local function ReSkinChips()
    for i = 1, table.getn(S.unitChips) do
        local c = S.unitChips[i]
        if c ~= nil and c.bmp ~= nil and not IsDestroyed(c.bmp) then
            if ChipActive(c.kind, c.val) then
                TexBg(c.bmp, 'chip_active', Mix(COL.btnBg, TINT.UNIT, 0.45))
                if c.tx ~= nil and not IsDestroyed(c.tx) then
                    c.tx:SetColor(TINT.UNIT)
                end
            else
                TexBg(c.bmp, 'chip_bg', COL.btnOff)
                if c.tx ~= nil and not IsDestroyed(c.tx) then
                    c.tx:SetColor(COL.dim)
                end
            end
        end
    end
end

local function BuildUnitsWindow()
    -- v20: fills the PERSISTENT Group container created by
    -- EnsurePageWins (built once per session; a tab switch only flips
    -- the visibility). The container is a Group, not a Bitmap: the
    -- engine delivers WheelRotation only to Group-based containers.
    local win = S.unitWin
    S.unitChips = {}
    win.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            UnitWheel(event)
            return true
        end
        return false
    end
    S.pageBuilt.unit = true

    local cols = 4
    local gap = M(8)
    local availW = S.panel.Width() - 4 * L.PAD
    local cardW = math.floor((availW - (cols - 1) * gap) / cols)
    local cardH = M(112)
    local areaY = M(152)  -- title + three filter rows (v99: the four
                          -- experimental subgroups got their own row)
    local barH = M(42)    -- scroll bar
    local availH = S.panel.Height() - L.HEAD - L.TABS - 10 - L.FOOT - 16
        - areaY - barH - L.PAD - 8
    local rows = math.floor(availH / (cardH + gap))
    if rows < 1 then rows = 1 end
    UW = {
        cols = cols, gap = gap, cardW = cardW, cardH = cardH,
        rows = rows, cap = cols * rows,
        x = function() return win.Left() + L.PAD end,
        y = function() return win.Top() + areaY end,
    }

    local title = Track(CT(win,
        T('units_title'), 19, FONT_H, true))
    title:SetColor(TINT.UNIT)
    title:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(title, win, M(12), M(8))

    S.unitCountTx = Track(CT(win, '', 15, FONT_B, true))
    S.unitCountTx:SetColor(COL.dim)
    S.unitCountTx:DisableHitTest()
    LayoutHelpers.LayoutFor(S.unitCountTx)
        :Right(function() return win.Right() - M(12) end)
        :Top(function() return win.Top() + M(10) end)
        :Over(win, 2)

    -- filters, row 1: tiers and factions
    local techLabels = { T('f_all'), 'T1', 'T2', 'T3', 'T4' }
    local facLabels  = { T('f_all'), 'UEF', T('f_cybran'), T('f_aeon'), T('f_sera') }
    local facValues  = { '', 'UEF', 'Cybran', 'Aeon', 'Seraphim' }
    local xTech = M(12)
    for i = 1, 5 do
        local _i = i
        local ch = UnitChip(win, techLabels[_i], xTech, M(38), M(54), (S.unitFTech == _i - 1), function()
            S.unitFTech = _i - 1
            UnitFilterApply()
            ReSkinChips()
        end, 'tech', _i - 1)
        xTech = xTech + ch.Width() + M(4)
    end
    local xFac = xTech + M(16)
    for i = 1, 5 do
        local _i = i
        local ch = UnitChip(win, facLabels[_i], xFac, M(38), M(54), (S.unitFFac == facValues[_i]), function()
            S.unitFFac = facValues[_i]
            UnitFilterApply()
            ReSkinChips()
        end, 'fac', facValues[_i])
        xFac = xFac + ch.Width() + M(4)
    end

    -- units queue pause (units run in parallel; the pause stops the
    -- drain for all of them)
    local pausedNow = S.unitPauseLocal
    if pausedNow == nil then
        local t = MyTick()
        pausedNow = (t ~= nil and t.paused ~= nil and t.paused.unit == true)
    end
    UnitChip(win, T('pause'), xFac + M(16), M(38), M(82), pausedNow, function()
        local cur = S.unitPauseLocal
        if cur == nil then
            local t = MyTick()
            cur = (t ~= nil and t.paused ~= nil and t.paused.unit == true)
        end
        S.unitPauseLocal = not cur
        SendPause('unit')
        ReSkinChips()
    end, 'upause', nil)

    -- row 2: the four EXPERIMENTAL subgroups (owner order 21.11: the
    -- MINI subgroup is retired, instead - "Наземные эксперименталы" /
    -- "Воздушные эксперименталы" / "Морские эксперименталы" /
    -- "Стационарные эксперименталы"). Wide chips, own row: the labels
    -- are long and the panel is resizable down to ~640px.
    local expLabels = { T('f_all'), T('f_expland'), T('f_expair'),
                        T('f_expnavy'), T('f_expstruct') }
    local expValues = { '', 'EXP_LAND', 'EXP_AIR', 'EXP_NAVY',
                        'EXP_STRUCT' }
    local xExp = M(12)
    for i = 1, 5 do
        local _i = i
        local ch = UnitChip(win, expLabels[_i], xExp, M(70), M(116), (S.unitFCat == expValues[_i]), function()
            S.unitFCat = expValues[_i]
            UnitFilterApply()
            ReSkinChips()
        end, 'dom', expValues[_i])
        xExp = xExp + ch.Width() + M(4)
    end

    -- row 3: the classic six groups (owner order 2026-10-04). A unit
    -- lands in the FIRST matching group by the owner's priority
    -- EXP > ECON > DEF > SUP > LAND > AIR > NAVY (ModUnitCat in
    -- data/researches.lua); units matching none stay under ALL only.
    -- v90 (owner order 04.11 "почистить лабу"): +SUP - support
    -- structures (engineering stations, reclaim turrets, radar/sonar,
    -- stealth fields) that used to fall into the LAND units chip.
    local domLabels = { T('f_econ'), T('f_def'), T('f_sup'),
                        T('f_land'), T('f_air'), T('f_navy') }
    local domValues = { 'ECON', 'DEF', 'SUP', 'LAND', 'AIR', 'NAVY' }
    local xDom = M(12)
    for i = 1, 6 do
        local _i = i
        local ch = UnitChip(win, domLabels[_i], xDom, M(106), M(96), (S.unitFCat == domValues[_i]), function()
            S.unitFCat = domValues[_i]
            UnitFilterApply()
            ReSkinChips()
        end, 'dom', domValues[_i])
        xDom = xDom + ch.Width() + M(4)
    end

    -- scroll bar: buttons and label
    local upBtn = Track(Bitmap(win))
    TexBg(upBtn, 'btn_bg', COL.btnBg)
    LayoutHelpers.LayoutFor(upBtn)
        :Right(function() return win.Right() - M(100) end)
        :Top(function() return win.Top() + win.Height() - M(36) end)
        :Width(M(40)):Height(M(30))
        :Over(win, 2)
    local upTx = Track(CT(upBtn, '/\\', 14, FONT_B, true))
    upTx:SetColor(COL.text)
    upTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(upTx, upBtn)
    LayoutHelpers.DepthOverParent(upTx, upBtn, 2)
    upBtn.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            UnitWheel(event)
            return true
        end
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            ScrollUnits(-3)
        end
        return true
    end

    local dnBtn = Track(Bitmap(win))
    TexBg(dnBtn, 'btn_bg', COL.btnBg)
    LayoutHelpers.LayoutFor(dnBtn)
        :Right(function() return win.Right() - M(58) end)
        :Top(function() return win.Top() + win.Height() - M(36) end)
        :Width(M(40)):Height(M(30))
        :Over(win, 2)
    local dnTx = Track(CT(dnBtn, '\\/', 14, FONT_B, true))
    dnTx:SetColor(COL.text)
    dnTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(dnTx, dnBtn)
    LayoutHelpers.DepthOverParent(dnTx, dnBtn, 2)
    dnBtn.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            UnitWheel(event)
            return true
        end
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            ScrollUnits(3)
        end
        return true
    end

    S.unitScrollTx = Track(CT(win, '', 13, FONT_R, true))
    S.unitScrollTx:SetColor(COL.dim)
    S.unitScrollTx:DisableHitTest()
    LayoutHelpers.LayoutFor(S.unitScrollTx)
        :Right(function() return win.Right() - M(150) end)
        :Top(function() return win.Top() + win.Height() - M(32) end)
        :Over(win, 2)

    local hintTx = Track(CT(win, T('hint_line'), 13, FONT_R, true))
    hintTx:SetColor(COL.dim)
    hintTx:DisableHitTest()
    LayoutHelpers.LayoutFor(hintTx)
        :Left(function() return win.Left() + M(12) end)
        :Top(function() return win.Top() + win.Height() - M(32) end)
        :Over(win, 2)

    UnitFilterApply()
end

-- ---------------------------------------------------------------------
-- UPGRADES page: window (auto column count)
-- ---------------------------------------------------------------------

local function BuildBuffsWindow()
    -- v24 TWO-COLUMN layout (owner order 2026-10-01: "spread the icons
    -- evenly across the panel instead of piling them at the left edge;
    -- two categories per row with a vertical divider"). Seven sections
    -- on FOUR section rows: LAND+AIR / NAVY+BASE / ACU+ECON / SPEC.
    -- Inside its half-width column the icons of a section are JUSTIFIED
    -- (equal gaps, first to last), the section rows are spread evenly
    -- over the page height, and the count caption lives UNDER the hex.
    -- Still one page, no scrollbar: the size comes from the worst-case
    -- footer height (all seven queue rows visible).
    local win = S.buffWin
    S.pageBuilt.buff = true

    local gap    = M(6)
    local hdrH   = M(18)
    local textH  = M(14)   -- count caption under the hex
    local barH   = 3       -- progress strip
    local rowGap = M(8)    -- minimum gap between section rows
    local midGap = M(28)   -- gutter between the two columns
    local areaY  = M(36)   -- window title row
    local nSec   = table.getn(BUFF_ORDER)
    local nRows  = math.ceil(nSec / 2)   -- 8 sections (v27) -> 4 rows

    -- per-section card counts (the widest section caps the icon width)
    local counts = {}
    local maxCnt = 1
    for i = 1, nSec do
        local key = BUFF_ORDER[i]
        local cnt = 0
        for j = 1, table.getn(DATA.RESEARCH) do
            if DisplayClass(DATA.RESEARCH[j]) == key
               and not GroupOff(DATA.RESEARCH[j].id) then cnt = cnt + 1 end
        end
        counts[key] = cnt
        if cnt > maxCnt then maxCnt = cnt end
    end

    local footMax = M(34 + 7 * 32 + 8)   -- L.FOOT at seven visible rows
    local viewMin = S.panel.Height() - L.HEAD - L.TABS - 10 - footMax
        - 16 - areaY - L.PAD
    if viewMin < nRows * M(40) then viewMin = nRows * M(40) end

    -- Height-driven size. v24: the CELL slider scales the icons
    -- DIRECTLY now (the freed height is spread between the section
    -- rows further down, so the page still fills top to bottom).
    -- v84.3 (owner bug report 27.10: "slider works BACKWARDS"): the
    -- panel keeps its RAW pixel size, but the furniture (head, tabs,
    -- footer, captions) was already SCALE.cell-scaled INSIDE the
    -- budget formula - shrinking the scale shrank the furniture,
    -- freed view height and made the hexes BIGGER. The base hexH0 now
    -- comes from a 100%-scale budget (inv = 1/SCALE.cell strips the
    -- scale back out of the scaled terms); hexMax caps the result so
    -- a large scale can never overflow the real view.
    local rowFixed = hdrH + gap + M(2) + barH + textH + gap
    local hexMax = math.floor((viewMin - nRows * rowFixed
        - (nRows - 1) * rowGap) / nRows)
    local inv = 1 / SCALE.cell
    local rowFixedU = math.floor((rowFixed - barH) * inv + 0.5) + barH
    local viewMinU = S.panel.Height() - 10 - 16
        - math.floor((L.HEAD + L.TABS + L.PAD + areaY + footMax) * inv + 0.5)
    local hexH0 = math.floor((viewMinU - nRows * rowFixedU
        - (nRows - 1) * math.floor(rowGap * inv + 0.5)) / nRows)
    if hexH0 < 1 then hexH0 = 1 end
    local hexH = math.floor(hexH0 * SCALE.cell)
    if hexMax >= 1 and hexH > hexMax then hexH = hexMax end
    local availW = S.panel.Width() - 4 * L.PAD
    local halfW = math.floor((availW - midGap) / 2)
    local hexW = math.floor(hexH * 56 / 62)
    local hexWcap = math.floor((halfW - 2 * M(4)) / maxCnt)
    if hexW > hexWcap then
        hexW = hexWcap
        hexH = math.floor(hexW * 62 / 56)
    end
    if hexH < M(20) then hexH = M(20) end
    if hexW < M(18) then hexW = M(18) end

    -- even vertical distribution: the leftover height becomes extra
    -- space BETWEEN the section rows
    local used = nRows * (rowFixed + hexH) + (nRows - 1) * rowGap
    local addBetween = 0
    if nRows > 1 and viewMin > used then
        addBetween = math.floor((viewMin - used) / (nRows - 1))
    end

    BW = {
        hexW = hexW, hexH = hexH, gap = gap, hdrH = hdrH, textH = textH,
        halfW = halfW, midGap = midGap, counts = counts, nRows = nRows,
        rowFixed = rowFixed, rowGap = rowGap + addBetween,
        x = function() return win.Left() + L.PAD end,
        y = function() return win.Top() + areaY end,
        w = function() return win.Width() - 2 * L.PAD end,
    }
    S.buffItems = nil   -- recompute positions for the new layout
    BuffItems()

    -- v24: the vertical divider between the two category columns
    local divider = Track(Bitmap(win))
    table.insert(S.buffCards, divider)
    divider:SetSolidColor(COL.border)
    LayoutHelpers.LayoutFor(divider)
        :Left(function()
            return BW.x() + halfW + math.floor(midGap / 2)
        end)
        :Top(function() return BW.y() - M(2) end)
        :Width(1)
        :Height(viewMin + M(2))
        :Over(win, 2)
    divider:DisableHitTest()

    -- One-time layout report (build discriminator); "2col" marks v24.
    pcall(function()
        LOG('Research Mode: buffs page: 2col, ' .. tostring(nSec)
            .. ' sections in ' .. tostring(nRows) .. ' rows, hex '
            .. tostring(hexW) .. 'x' .. tostring(hexH)
            .. ', rowGap ' .. tostring(BW.rowGap)
            .. ' (fits one page, no scroll)')
    end)

    local title = Track(CT(win, T('buffs_title'), 17, FONT_H, true))
    title:SetColor(COL.accent)
    title:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(title, win, M(12), M(4))

    local hintTx = Track(CT(win, T('buff_hint'), 13, FONT_R, true))
    hintTx:SetColor(COL.dim)
    hintTx:DisableHitTest()
    LayoutHelpers.LayoutFor(hintTx)
        :Left(function() return win.Left() + M(230) end)
        :Top(function() return win.Top() + M(10) end)
        :Over(win, 2)

    RebuildBuffCards()
end

-- v20: the three persistent page containers. Identical geometry: the
-- page area under the tabs, above the dynamic footer. Created hidden;
-- ShowPage reveals the active one.
-- ---------------------------------------------------------------------
-- ECONOMY page: research spending sliders (mass / energy). Ported from
-- the old compact left research panel (owner order 01.12: the sliders
-- return as a panel tab, the RM-only tabs left the tab row).
-- ---------------------------------------------------------------------
local function EconSendRates()
    local fa = GetFocusArmy()
    if not fa or fa <= 0 or not SimCallback then return end
    pcall(function()
        SimCallback({Func = 'TSKResearchSetRates',
            Args = {army = fa, mass = S.rateM, energy = S.rateE}}, false)
    end)
end

function RM_BuildEconWindow()
    local win = S.econWin
    if win == nil or IsDestroyed(win) then return end

    local title = Track(CT(win, T('econ_title'), 19, FONT_H, true))
    title:SetColor(COL.accent)
    title:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(title, win, M(12), M(8))

    local hint = Track(CT(win, T('econ_hint'), 13, FONT_B, true))
    hint:SetColor(COL.dim)
    hint:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(hint, win, M(12), M(36))

    local function GetRate(key)
        if key == 'm' then return S.rateM end
        return S.rateE
    end

    local function SetRate(key, n)
        n = math.floor(tonumber(n) or 0)
        if n < 0 then n = 0 elseif n > 100 then n = 100 end
        if key == 'm' then S.rateM = n else S.rateE = n end
        EconSendRates()
        return n
    end

    local function Slider(top, iconPath, labelTx, key, fillColor)
        local icon = Track(Bitmap(win))
        pcall(function()
            if DiskGetFileInfo(iconPath) then icon:SetTexture(iconPath) end
        end)
        icon.Width:Set(M(26))
        icon.Height:Set(M(26))
        icon:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(icon, win, M(14), top + M(4))

        local name = Track(CT(win, labelTx, 14, FONT_B, true))
        name:SetColor(COL.dim)
        name:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(name, win, M(48), top + M(6))

        local track = Track(Bitmap(win))
        track:SetSolidColor('FF1B242E')
        track.Width:Set(math.max(M(120), win.Width() - M(200)))
        track.Height:Set(M(16))
        LayoutHelpers.AtLeftTopIn(track, win, M(48), top + M(30))

        local fill = Track(Bitmap(track))
        fill:SetSolidColor(fillColor)
        fill.Height:Set(math.max(1, M(16) - 2))
        LayoutHelpers.AtLeftTopIn(fill, track, 1, 1)

        local thumb = Track(Bitmap(track))
        thumb:SetSolidColor('FFD8E8F5')
        thumb.Width:Set(M(6))
        thumb.Height:Set(M(16))
        LayoutHelpers.AtLeftTopIn(thumb, track, 0, 0)

        local pct = Track(CT(win, '', 14, FONT_B, true))
        pct:SetColor('FFE8F4FF')
        pct:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(pct, win,
            M(48) + track.Width() + M(10), top + M(30) - M(2))

        local function Refresh(v)
            local n = math.floor(tonumber(v) or 0)
            if n < 0 then n = 0 elseif n > 100 then n = 100 end
            local tw = track.Width()
            fill.Width:Set(math.floor((tw - 2) * n / 100))
            LayoutHelpers.AtLeftTopIn(thumb, track,
                math.floor((tw - M(6)) * n / 100), 0)
            pcall(function() pct:SetText(tostring(n) .. '%') end)
        end

        local function FromMouse(mx)
            local tw = track.Width()
            if not tw or tw <= 0 then return GetRate(key) end
            local f = (mx - track.Left()) / tw
            if f < 0 then f = 0 elseif f > 1 then f = 1 end
            return math.floor(f * 100 + 0.5)
        end

        track.HandleEvent = function(self, event)
            if event.Type == 'ButtonPress' or event.Type == 'ButtonDrag' then
                Refresh(SetRate(key, FromMouse(event.MouseX)))
                return true
            end
            return Bitmap.HandleEvent(self, event)
        end

        Refresh(GetRate(key))
    end

    Slider(M(70), '/mods/tsk/textures/tskhbar/mass_btn_up.dds',
        T('econ_mass'), 'm', 'FF5FA85B')
    Slider(M(136), '/mods/tsk/textures/tskhbar/energy_btn_up.dds',
        T('econ_energy'), 'e', 'FFC89A2B')

    if not S.econSent then
        S.econSent = true
        EconSendRates()
    end
end

local function EnsurePageWins()
    local function mkWin()
        local win = Track(Group(S.body))
        local winBg = Track(Bitmap(win))
        RM_TexFaction(winBg, COL.head)
        LayoutHelpers.FillParent(winBg, win)
        winBg:DisableHitTest()
        win:Hide()
        return win
    end
    if S.buffWin == nil or IsDestroyed(S.buffWin) then
        S.buffWin = mkWin()
        S.pageBuilt.buff = false
    end
    if S.unitWin == nil or IsDestroyed(S.unitWin) then
        S.unitWin = mkWin()
        S.pageBuilt.unit = false
    end
    if S.tierWin == nil or IsDestroyed(S.tierWin) then
        S.tierWin = mkWin()
        S.pageBuilt.tier = false
    end
    -- v78: the ability/support pages are PLAIN page windows now (the
    -- content is built natively by BuildAbilitiesWindow)
    if S.abWin == nil or IsDestroyed(S.abWin) then
        S.abWin = mkWin()
        S.pageBuilt.ability = false
    end
    if S.supWin == nil or IsDestroyed(S.supWin) then
        S.supWin = mkWin()
        S.pageBuilt.support = false
    end
    if S.econWin == nil or IsDestroyed(S.econWin) then
        S.econWin = mkWin()
        S.pageBuilt.econ = false
    end
    local function pageGeom(win)
        LayoutHelpers.LayoutFor(win)
            :Left(function() return S.panel.Left() + L.PAD end)
            :Top(function() return S.panel.Top() + L.HEAD + L.TABS + 10 end)
            :Width(function() return S.panel.Width() - 2 * L.PAD end)
            :Height(function()
                return S.panel.Height() - L.HEAD - L.TABS - 10
                    - L.FOOT - 16
            end)
            :Over(S.body, 5)
    end
    pageGeom(S.buffWin)
    pageGeom(S.unitWin)
    pageGeom(S.tierWin)
    if S.abWin ~= nil then pageGeom(S.abWin) end
    if S.supWin ~= nil then pageGeom(S.supWin) end
    if S.econWin ~= nil then pageGeom(S.econWin) end
end

-- ---------------------------------------------------------------------
-- v81: the ABILITY / SUPPORT pages, rebuilt as CARD PAGES in the buff
-- page's visual language (owner order 25.10: «оформи не списком, а как
-- панель с бафами, у каждой способности и ауры своя иконка, распредели
-- по категориям, сделай описания»). One hex card per research: icon,
-- level caption + progress strip under the hex, hover tooltip with the
-- description; LMB buys (shift x5, ctrl+shift x50), RMB cancels;
-- ctrl+LMB on a SUPPORT card FIRES it (target ping mode, the sim
-- re-checks the vision rule). (v84.4: the right-edge strip that
-- mirrored the actives on the main screen is deleted - the SUPPORT
-- button of the ping-group launcher owns that now.)
-- ---------------------------------------------------------------------

-- ordered categories per page: { loc key, tint, member ids }
local AB_CATS = {
    { key = 'abcat_auras', tint = 'ffc06bff', ids = {
        'ab_aur_regen', 'ab_aur_rage', 'ab_aur_speed', 'ab_aur_rof',
        'ab_aur_vision', 'ab_aur_shield', 'ab_aur_build', 'ab_aur_stead',
         } },
    { key = 'abcat_combat', tint = 'ffff5c5c', ids = {
        'ab_vamp', 'ab_vetfury', 'ab_crit',
        'ab_sheath' } },
    { key = 'abcat_surv', tint = 'ff6ee86e', ids = {
        'ab_rebirth', 'ab_laststand', 'ab_trance',
        'ab_hospital', 'ab_shieldall' } },
    { key = 'abcat_econ', tint = 'ff4ce0c0', ids = {
        'ab_soulharvest', 'ab_deathdealer', 'ab_invest',
        'ab_wareco',  } },
    { key = 'abcat_intel', tint = 'ff5bd7ff', ids = {
        'ab_battlerecon' } },
}
local SUP_CATS = {
    -- v90 PHASE B: RF actives return one per ability
    { key = 'supcat_field', tint = 'ffffb35b', ids = {
        'sup_eng_t1', 'sup_field_aa', 'sup_jam',
        'sup_field_shield', 'sup_field_assault', 'sup_sacu',
        'sup_field_intel', 'sup_field_repair' } },
    { key = 'supcat_strike', tint = 'ffff5c5c', ids = {
       
        'sup_arty', 'sup_mlr',
        } },
    { key = 'supcat_reinf', tint = 'ffffb35b', ids = {
        'sup_armor', 'sup_airwing', 'sup_convoy',
        'sup_reserve' } },
}
-- id -> category tint + page kind, filled once
local AB_TINT = {}
local AB_PAGE = {}
do
    local function fill(cats, page)
        for i = 1, table.getn(cats) do
            local ids = cats[i].ids
            for j = 1, table.getn(ids) do
                AB_TINT[ids[j]] = cats[i].tint
                AB_PAGE[ids[j]] = page
            end
        end
    end
    fill(AB_CATS, 'ABILITY')
    fill(SUP_CATS, 'SUPPORT')
end

-- FIRE path, shared by the cards and the right-edge strip: targeted
-- actives enter the engine ping command mode (cursor + LMB pick,
-- RMB cancel); no-target actives (evac / overdrive) fire at once.
local function SendAbFire(id)
    local army = MyArmy()
    if army == nil then return end
    local def = DATA.INDEX[id]
    if def == nil or def.ab == nil then return end
    local spec = def.ab
    if spec.k == 'evac' or spec.k == 'acuBuff' then
        SimCallback({ Func = 'RSR_AbilityFire',
            Args = { army = army, id = id, pos = nil } })
        return
    end
    local cursor = 'MESSAGE'
    if spec.k == 'nuke' then
        cursor = 'RULEUCC_Nuke'
    elseif spec.k == 'summon' or spec.k == 'merc'
        or spec.k == 'tmd' or spec.k == 'airraid'
        or spec.k == 'masstele' then
        -- v90.1: RULEUCC_Teleport breaks the teleport reticle every
        -- frame in ping mode (GetSelectedUnits is nil there)
        cursor = 'RULEUCC_Attack'
    end
    cmdMode.StartCommandMode('ping',
        { cursor = cursor, pingType = 'marker' })
    -- v90.1: bare AddEndBehavior APPENDS and never removes - every
    -- targeting click re-fired all previous abilities. Self-disarm +
    -- identifier (overwrites instead of accumulating).
    local fired = false
    local function EndBehavior(mode, data)
        if fired then return end
        fired = true
        if mode == 'ping' and not data.isCancel then
            SimCallback({ Func = 'RSR_AbilityFire',
                Args = { army = army, id = id,
                         pos = GetMouseWorldPos() } })
        end
    end
    cmdMode.AddEndBehavior(EndBehavior, 'RSR_AB_FIRE')
end

-- card tooltip: name, description, level/queue, next price, cooldown
-- and the fire hint for support actives
local function ShowAbTooltip(def, anchor)
    if def == nil or anchor == nil or IsDestroyed(anchor) then return end
    local t = MyTick()
    local lvl = 0
    local queued = 0
    if t ~= nil then
        lvl = t.levels[def.id] or 0
        queued = QueuedFromTick(t, def.id)
    end
    local tint = AB_TINT[def.id] or COL.accent
    local nextLvl = lvl + queued + 1
    local maxed = nextLvl > DATA.MaxOf(def)

    local lvlTx
    if maxed then
        lvlTx = TF('ab_lvl', tostring(lvl)) .. ' ' .. T('ab_maxed')
    elseif queued > 0 then
        lvlTx = TF('tt_buff_level_q', tostring(lvl), tostring(queued))
    else
        lvlTx = TF('ab_lvl', tostring(lvl))
    end

    local lines = {
        { tx = ResName(def.id), size = 16, font = FONT_B, col = tint },
        { tx = ResDesc(def.id), size = 12, col = COL.dim },
        { sep = true },
        { tx = lvlTx, font = FONT_B },
    }
    if not maxed then
        table.insert(lines, { tx = T('tt_buff_price') .. ' '
            .. PriceText(def, nextLvl), font = FONT_B, col = COL.text })
    end
    if def.ab ~= nil then
        table.insert(lines, { sep = true })
        table.insert(lines, { tx = TF('tt_ab_cd',
            tostring(def.ab.cd or 60)), col = tint })
        table.insert(lines, { tx = T('tt_ab_fire'), col = COL.dim })
    end
    ShowInfoTooltip('ab:' .. def.id, anchor, lines, M(340))
end

-- one hex card (see BuildBuffCard for the visual vocabulary)
local function BuildAbCard(kind, def, x, y, hexW, hexH, tint)
    local win = nil
    if kind == 'SUPPORT' then win = S.supWin else win = S.abWin end
    if win == nil or IsDestroyed(win) then return end
    local _id = def.id
    local _def = def

    local hex = Track(Bitmap(win))
    table.insert(S.abCards[kind], hex)
    HexSkin(hex, 'bg')
    LayoutHelpers.AtLeftTopIn(hex, win, x, y)
    LayoutHelpers.SetWidth(hex, hexW)
    LayoutHelpers.SetHeight(hex, hexH)

    local iSz = math.floor(math.min(hexW, hexH) * 0.62)
    local icon = Track(Bitmap(hex))
    table.insert(S.abCards[kind], icon)
    pcall(function()
        icon:SetTexture(ICON_DIR .. _id .. '.png')
    end)
    LayoutHelpers.SetWidth(icon, iSz)
    LayoutHelpers.SetHeight(icon, iSz)
    LayoutHelpers.AtCenterIn(icon, hex)
    icon:DisableHitTest()

    -- level caption under the hex (same idiom as the buff cards)
    local lbl = Track(CT(hex, '', 9, FONT_B, true))
    table.insert(S.abCards[kind], lbl)
    lbl:SetColor(COL.text)
    lbl:SetDropShadow(true)
    lbl:DisableHitTest()
    LayoutHelpers.AtTopCenterIn(lbl, hex, hexH + M(7), 0)
    LayoutHelpers.DepthOverParent(lbl, hex, 3)

    -- progress strip under the hexagon
    local fill = Track(Bitmap(win))
    table.insert(S.abCards[kind], fill)
    fill:SetSolidColor(tint)
    LayoutHelpers.LayoutFor(fill)
        :Left(function() return hex.Left() end)
        :Top(function() return hex.Top() + hexH + M(2) end)
        :Width(0):Height(3)
        :Over(win, 3)
    fill:DisableHitTest()

    hex.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            HexSkin(self, 'hover')
            ShowAbTooltip(_def, self)
        elseif event.Type == 'MouseExit' then
            HexSkin(self, 'bg')
            HideInfoTooltip()
        elseif event.Type == 'ButtonPress' then
            if event.Modifiers.Left then
                if _def.ab ~= nil and event.Modifiers.Ctrl then
                    HideInfoTooltip()
                    SendAbFire(_id)
                elseif event.Modifiers.Ctrl and event.Modifiers.Shift then
                    SendBuy(_id, 50)
                elseif event.Modifiers.Shift then
                    SendBuy(_id, 5)
                else
                    SendBuy(_id)
                end
            elseif event.Modifiers.Right then
                if event.Modifiers.Ctrl and event.Modifiers.Shift then
                    SendCancel(_id, 50)
                elseif event.Modifiers.Shift then
                    SendCancel(_id, 5)
                else
                    SendCancel(_id)
                end
            end
        end
        return true
    end

    S.abRows[_id] = { hex = hex, lbl = lbl, fill = fill, def = _def,
        tint = tint, barW = hexW }
end

local function BuildAbilitiesWindow(kind)
    local win = nil
    local cats = nil
    if kind == 'SUPPORT' then
        win = S.supWin
        cats = SUP_CATS
    else
        win = S.abWin
        cats = AB_CATS
    end
    if win == nil or IsDestroyed(win) then return end

    -- clear the previous build OF THIS PAGE ONLY (v78 lesson: the two
    -- pages share the id -> row map, but each keeps its own card list -
    -- rebuilding one page must not destroy the other's cards)
    if S.abCards == nil then S.abCards = {} end
    if S.abCards[kind] ~= nil then
        for i = 1, table.getn(S.abCards[kind]) do
            local c = S.abCards[kind][i]
            if c ~= nil and not IsDestroyed(c) then c:Destroy() end
        end
    end
    S.abCards[kind] = {}
    -- S.abRows is shared by id across BOTH pages and is NEVER reset
    -- here: the other page's rows must keep refreshing its cards
    if S.abRows == nil then S.abRows = {} end

    -- section header strip (half the column, like the buff page)
    local function header(catKey, tint, x, y, halfW)
        local bar = Track(Bitmap(win))
        table.insert(S.abCards[kind], bar)
        TexBg(bar, 'hdr_bg', Mix(COL.head, tint, 0.18))
        LayoutHelpers.AtLeftTopIn(bar, win, x, y)
        LayoutHelpers.SetWidth(bar, halfW)
        LayoutHelpers.SetHeight(bar, M(18))
        bar:DisableHitTest()
        local mark = Track(Bitmap(bar))
        table.insert(S.abCards[kind], mark)
        mark:SetSolidColor(tint)
        LayoutHelpers.AtLeftTopIn(mark, bar, 0, 0)
        LayoutHelpers.SetWidth(mark, 3)
        LayoutHelpers.SetHeight(mark, M(18))
        mark:DisableHitTest()
        local tx = Track(CT(bar, T(catKey), 12, FONT_B, true))
        table.insert(S.abCards[kind], tx)
        tx:SetColor(tint)
        tx:SetDropShadow(true)
        tx:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(tx, bar, M(10), M(1))
        LayoutHelpers.DepthOverParent(tx, bar, 2)
    end

    -- layout v81.1 (owner report 25.10: icons clipped at the right edge,
    -- captions overlapping): categories flow top-down inside their column
    -- and the icons of one category WRAP at perLine per line - a line
    -- width is computed WITH its gaps (the v81.0 cap divided by the icon
    -- count without gaps, so the last icons of БОЙ hung outside the page)
    local gap = M(6)
    local hdrH = M(18)
    local textH = M(14)
    local barH = 3
    local rowGap = M(10)
    local midGap = M(28)
    local areaY = M(52)
    local nSec = table.getn(cats)
    local perLine = 4

    -- live member lists first (lobby-off ids drop out)
    local lists = {}
    local maxCnt = 1
    local liveTotal = 0
    for i = 1, nSec do
        local ids = {}
        for j = 1, table.getn(cats[i].ids) do
            local id = cats[i].ids[j]
            if DATA.INDEX[id] ~= nil and not GroupOff(id) then
                table.insert(ids, id)
            end
        end
        lists[i] = ids
        liveTotal = liveTotal + table.getn(ids)
        if table.getn(ids) > maxCnt then maxCnt = table.getn(ids) end
    end
    -- v88 (owner order 28.10 night): with the trees removed the page is
    -- a clean sheet - no category headers, no divider, no hint; only
    -- the section title stays
    local clean = (liveTotal < 1)

    local availW = S.panel.Width() - 4 * L.PAD
    local halfW = math.floor((availW - midGap) / 2)

    -- icon size from the WIDTH (gaps included), then shrink until both
    -- columns fit the height budget
    local footMax = M(34 + 3 * 32 + 8)
    local viewMin = S.panel.Height() - L.HEAD - L.TABS - 10 - footMax
        - 16 - areaY - L.PAD
    if viewMin < M(120) then viewMin = M(120) end

    local hexW = math.floor((halfW - (perLine + 1) * gap) / perLine)
    local function linesOf(i)
        return math.ceil(table.getn(lists[i]) / perLine)
    end
    local function colHeight(hexH)
        local lineH = hexH + M(2) + barH + textH + gap
        local blockHdr = hdrH + gap
        -- sum per column
        local out = 0
        local hL, hR = 0, 0
        for i = 1, nSec do
            local colX = (i - 1) - 2 * math.floor((i - 1) / 2)
            local h = blockHdr + linesOf(i) * lineH + rowGap
            if colX == 0 then hL = hL + h else hR = hR + h end
        end
        if hL > out then out = hL end
        if hR > out then out = hR end
        return out
    end
    local hexH = math.floor(hexW * 62 / 56)
    while hexH > M(18) and colHeight(hexH) > viewMin do
        hexH = hexH - M(2)
        hexW = math.floor(hexH * 56 / 62)
    end
    if hexH < M(18) then hexH = M(18) end
    if hexW < M(16) then hexW = M(16) end
    local lineH = hexH + M(2) + barH + textH + gap

    -- vertical divider between the columns
    if not clean then
        local divider = Track(Bitmap(win))
        table.insert(S.abCards[kind], divider)
        divider:SetSolidColor(COL.border)
        LayoutHelpers.AtLeftTopIn(divider, win,
            L.PAD + halfW + math.floor(midGap / 2), areaY - M(2))
        LayoutHelpers.SetWidth(divider, 1)
        LayoutHelpers.SetHeight(divider, viewMin + M(2))
        divider:DisableHitTest()
    end

    -- title + hint
    local title = Track(CT(win,
        T(kind == 'SUPPORT' and 'ab_sup_title' or 'ab_ab_title'),
        16, FONT_H, true))
    table.insert(S.abCards[kind], title)
    title:SetColor(COL.accent)
    title:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(title, win, M(12), M(6))

    if not clean then
        local hint = Track(CT(win,
            T(kind == 'SUPPORT' and 'sup_hint2' or 'ab_hint2'),
            11, FONT_R, true))
        table.insert(S.abCards[kind], hint)
        hint:SetColor(COL.dim)
        hint:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(hint, win, M(12), M(28))
    end

    -- last sim-side fire error (top right, 4 s window)
    local errTx = Track(CT(win, '', 13, FONT_B, true))
    table.insert(S.abCards[kind], errTx)
    errTx:SetColor(COL.bad)
    errTx:DisableHitTest()
    LayoutHelpers.AtRightTopIn(errTx, win, M(12), M(8))
    if S.abErr == nil then S.abErr = {} end
    S.abErr[kind] = errTx

    -- place the sections: each column top-down, icons wrap perLine
    local made = 0
    local total = 0
    local colY = { areaY, areaY }
    for i = 1, nSec do
        local cat = cats[i]
        local colX = (i - 1) - 2 * math.floor((i - 1) / 2)
        local colBase = L.PAD + colX * (halfW + midGap)
        local y = colY[colX + 1]

        local ids = lists[i]
        local cnt = table.getn(ids)
        total = total + cnt
        -- v88: empty categories draw nothing - a clean sheet has no
        -- subcategory headers
        if cnt >= 1 then
            header(cat.key, cat.tint, colBase, y, halfW)
            local iconY = y + hdrH + gap
            for c = 1, cnt do
                local lineIdx = math.floor((c - 1) / perLine)
                local inLine = (c - 1) - lineIdx * perLine
                local inCnt = perLine
                local rem = cnt - lineIdx * perLine
                if rem < inCnt then inCnt = rem end
                -- justify the icons of ONE line inside the half column
                local lineW = inCnt * hexW + (inCnt + 1) * gap
                local px = colBase + math.floor((halfW - lineW) / 2)
                    + gap + inLine * (hexW + gap)
                local py = iconY + lineIdx * lineH
                local ok, err = pcall(function()
                    BuildAbCard(kind, DATA.INDEX[ids[c]], px, py,
                        hexW, hexH, cat.tint)
                end)
                if ok then
                    made = made + 1
                else
                    LOG('Research Mode: WARN ab card '
                        .. tostring(ids[c]) .. ': ' .. tostring(err))
                end
            end
            colY[colX + 1] = iconY + linesOf(i) * lineH + rowGap
        end
    end

    LOG('Research Mode: ability page ' .. tostring(kind) .. ' built: '
        .. tostring(made) .. '/' .. tostring(total) .. ' cards (v81.1 '
        .. 'perLine=' .. tostring(perLine) .. ', hex '
        .. tostring(hexW) .. 'x' .. tostring(hexH) .. ')')
end

local function RefreshAbilities(t)
    if S.abRows == nil then return end
    local cds = nil
    if t ~= nil and t.abCd ~= nil then cds = t.abCd end
    local errShown = nil
    if t ~= nil and t.abErr ~= nil then errShown = t.abErr end

    for id, row in S.abRows do
        local _id, _row = id, row
        pcall(function()
            local def = _row.def
            if def == nil then return end
            local lvl = 0
            local queued = 0
            if t ~= nil and t.levels ~= nil then
                lvl = t.levels[_id] or 0
                queued = QueuedFromTick(t, _id)
            end
            local nextLvl = lvl + queued + 1
            local maxed = nextLvl > DATA.MaxOf(def)

            -- the draining copy of this research (buff-page idiom)
            local q = nil
            local wait = nil
            if t ~= nil and t.queue ~= nil then
                local nq = table.getn(t.queue)
                for qi = 1, nq do
                    local e = t.queue[qi]
                    if e.id == _id then
                        if e.left ~= nil and q == nil then
                            q = e
                        elseif wait == nil then
                            wait = e
                        end
                    end
                end
            end
            if q == nil then q = wait end

            local cap = ''
            if queued > 0 then
                cap = TF('level_short', tostring(lvl)) .. ' x'
                    .. tostring(queued)
                if q ~= nil and q.left ~= nil then
                    cap = cap .. SEP() .. Fmt1(q.left or 0) .. SEC()
                    if q.stalled then cap = cap .. StalledText() end
                    if q.paused == true then
                        cap = cap .. T('paused_mark')
                    end
                end
            elseif lvl > 0 then
                cap = TF('level_short', tostring(lvl))
            end
            -- v81.1: the cooldown does NOT ride the caption any more -
            -- long captions overlapped on the denser perLine=4 grid;
            -- the cooldown lives in the tooltip and the screen strip
            if def.ab ~= nil and cds ~= nil then
                local left = cds[_id]
                if left ~= nil and left > 0 then
                    cap = cap .. SEP() .. tostring(left) .. SEC()
                end
            end
            if _row.lbl ~= nil and not IsDestroyed(_row.lbl) then
                _row.lbl:SetText(cap)
            end

            if maxed then
                HexSkin(_row.hex, 'off')
            else
                HexSkin(_row.hex, 'bg')
            end

            local barW = _row.barW or L.BAR_W
            if _row.fill ~= nil and not IsDestroyed(_row.fill) then
                if q ~= nil and q.left ~= nil then
                    _row.fill:SetSolidColor(_row.tint)
                    SetFillNow(q, _row.fill, barW)
                elseif queued > 0 then
                    _row.fill:SetSolidColor(COL.queued)
                    _row.fill.Width:Set(barW)
                else
                    _row.fill.Width:Set(0)
                end
            end
        end)
    end

    -- the sim-side fire error of the last 4 seconds
    if S.abErr ~= nil then
        for kind, tx in S.abErr do
            local _tx = tx
            pcall(function()
                if errShown ~= nil then
                    _tx:SetText(T('ab_err_' .. tostring(errShown)))
                else
                    _tx:SetText('')
                end
            end)
        end
    end
end

-- ---------------------------------------------------------------------
-- v84.4 (owner order 27.10): the MAIN-SCREEN ability strip at the
-- right edge is DELETED (BuildAbStrip/RefreshAbStrip/DestroyAbStrip).
-- The header text overlap was never confirmed fixed, and the SUPPORT
-- button of the ping-group launcher panel now owns this job: its
-- one-row bar shows the researched actives (colored) and fires them
-- with a click. The ABILITY/SUPPORT card pages inside the panel are
-- untouched.
-- ---------------------------------------------------------------------

-- ---------------------------------------------------------------------
-- v82: the launcher cluster - three framed icons stacked at the right
-- edge, middle height: RESEARCH (the panel on the upgrades page),
-- QUESTS (the RandomQuests window) and SUPPORT (the panel support
-- page), the labs launcher look. The whole column drags as one: every
-- icon press runs the flask drag-vs-click rule (4px), a release
-- without movement fires the action, a real drag moves the SHARED
-- anchor and saves one placement pref.
-- ---------------------------------------------------------------------
local CLUSTER_PREF = 'researchmode_cluster'

local function DestroyCluster()
    if S.cluster ~= nil then
        for i = 1, table.getn(S.cluster) do
            local c = S.cluster[i]
            if c ~= nil and not IsDestroyed(c) then c:Destroy() end
        end
    end
    S.cluster = nil
    S.clusterRM = nil
end

local function BuildCluster(root)
    if S.cluster ~= nil then return end

    -- v84 (owner TZ 27.10): the launcher panel in the exact ping-group
    -- look (border-group.dds frame + icon button), same size.
    -- v90 (owner order 04.11): the column moved from under the
    -- objectives to the RIGHT edge, spread vertically.
    -- Buttons: RM panel / RQ quests / DL auto-balance / SUPPORT (the
    -- support button opens the one-row ability bar: researched icons
    -- colored, unresearched gray; clicking a researched one closes
    -- the bar and starts the targeting cursor). The old right-edge
    -- collapse tabs are GONE.
    local kids = {}
    S.cluster = kids

    local frameTex = UIUtil.UIFile('/game/pinggroup/border-group.dds')

    -- the support one-row bar (hidden until the support button)
    local supRow = nil

    local function destroySupRow()
        if supRow ~= nil then
            for i = 1, table.getn(supRow) do
                if supRow[i] ~= nil and not IsDestroyed(supRow[i]) then
                    supRow[i]:Destroy()
                end
            end
            supRow = nil
        end
    end

    local function buildSupRow(anchorBtn)
        destroySupRow()
        -- v88 (owner report 28.10 night: «иконки остались, а должно быть
        -- пусто»): the strip only carries ids that still exist as
        -- researches - with the support tree removed the launcher button
        -- stays, the strip itself stays empty
        local live = {}
        for ci = 1, table.getn(SUP_CATS) do
            local cat = SUP_CATS[ci]
            for j = 1, table.getn(cat.ids) do
                local id = cat.ids[j]
                if DATA.INDEX[id] ~= nil then
                    table.insert(live, id)
                end
            end
        end
        if table.getn(live) < 1 then return end
        supRow = {}
        local t = MyTick()
        local bx = Bitmap(root)
        table.insert(supRow, bx)
        bx:SetSolidColor('e60a0a12')
        LayoutHelpers.SetHeight(bx, M(44))
        -- v90: the launcher column sits at the RIGHT screen edge now, so
        -- the strip opens LEFT (toward the screen center) - RightOf
        -- would push it off-screen
        LayoutHelpers.LeftOf(bx, anchorBtn, M(4))
        LayoutHelpers.DepthOverParent(bx, root, 1011)

        -- one pass: cells laid out left to right, each icon fills its
        -- own cell (the old two-pass version pulled the first icon out
        -- of its cell and floated it between cells)
        local n = 0
        local prev = nil
        for ci = 1, table.getn(live) do
            local id = live[ci]
            local lvl = 0
            if t ~= nil and t.levels ~= nil then
                lvl = t.levels[id] or 0
            end
                n = n + 1
                local cell = Bitmap(bx)
                table.insert(supRow, cell)
                cell:SetSolidColor('ff141428')
                if prev == nil then
                    LayoutHelpers.AtLeftTopIn(cell, bx, M(3), M(3))
                else
                    LayoutHelpers.RightOf(cell, prev, M(2))
                end
                LayoutHelpers.SetWidth(cell, M(38))
                LayoutHelpers.SetHeight(cell, M(38))
                prev = cell
                local ic = Bitmap(cell)
                table.insert(supRow, ic)
                pcall(function()
                    ic:SetTexture(ICON_DIR .. id .. '.png')
                end)
                LayoutHelpers.FillParent(ic, cell)
                LayoutHelpers.DepthOverParent(ic, cell, 2)
                ic:DisableHitTest()
                if lvl < 1 then
                    cell:SetAlpha(0.25, false)
                    ic:SetAlpha(0.25, false)
                end
                local _id = id
                cell.HandleEvent = function(self, event)
                    if event.Type == 'MouseEnter' then
                        ShowAbTooltip(DATA.INDEX[_id], self)
                    elseif event.Type == 'MouseExit' then
                        HideInfoTooltip()
                    elseif event.Type == 'ButtonPress' then
                        if event.Modifiers.Left and _id ~= nil then
                            local lv = 0
                            local tt = MyTick()
                            if tt ~= nil and tt.levels ~= nil then
                                lv = tt.levels[_id] or 0
                            end
                            if lv >= 1 then
                                HideInfoTooltip()
                                destroySupRow()
                                SendAbFire(_id)
                            end
                        end
                    end
                    return true
                end
        end
        LayoutHelpers.SetWidth(bx, M(6) + n * M(38) + (n - 1) * M(2))
    end

    -- one ping-group-style launcher button (v84.2: optional RMB action)
    -- v89 (owner order 28.10 night): every launcher icon is its own
    -- panel with FAF's own collapse tab (язычок) -
    -- UIUtil.CreateCollapseArrow, the same mechanic as the vanilla
    -- score panel and teamMouse's player panel. Collapsed: only the
    -- tab stays; the column closes the gap (the Below chain binds
    -- Top to the panel Bottom, a live LazyVar).
    local function pingBtn(iconTex, tipT, tipH, onClick, onRight,
                           onCollapse, tipRows)
        local p = Group(root)
        table.insert(kids, p)
        p:DisableHitTest()

        local b = Bitmap(p, frameTex)
        table.insert(kids, b)
        LayoutHelpers.AtLeftTopIn(b, p, 0, 0)
        local ic = Bitmap(b)
        table.insert(kids, ic)
        pcall(function() ic:SetTexture(iconTex) end)
        -- v84.1: vanilla ping groups center the icon INSIDE the frame;
        -- FillParent would paint over the border ring, so the icon is
        -- inset from the frame edges instead (parent dims only - no
        -- self-reference, see the v83.2 LazyVar lesson)
        ic.Left:Set(function() return b.Left() + math.floor(b.Width() * 0.10) end)
        ic.Right:Set(function() return b.Right() - math.floor(b.Width() * 0.10) end)
        ic.Top:Set(function() return b.Top() + math.floor(b.Height() * 0.10) end)
        ic.Bottom:Set(function() return b.Bottom() - math.floor(b.Height() * 0.10) end)
        LayoutHelpers.DepthOverParent(ic, b, 2)
        ic:DisableHitTest()
        b.HandleEvent = function(self, event)
            if event.Type == 'MouseEnter' then
                self:SetAlpha(1.0, false)
                -- v89.1: a detailed tooltip list when the caller passed
                -- one (owner order 28.10 night), the short two-liner
                -- otherwise
                local rows = tipRows
                if rows == nil then
                    rows = {
                        { tx = tipT, size = 14, font = FONT_B,
                          col = COL.accent },
                        { tx = tipH, size = 11, col = COL.dim },
                    }
                end
                ShowInfoTooltip('launch-' .. tostring(tipT), self, rows,
                    M(380))
            elseif event.Type == 'MouseExit' then
                self:SetAlpha(0.9, false)
                HideInfoTooltip()
            elseif event.Type == 'ButtonPress' then
                if event.Modifiers.Left then
                    onClick()
                elseif event.Modifiers.Right and onRight ~= nil then
                    onRight()
                end
            end
            return true
        end

        -- the panel follows the button; collapsed it shrinks to the
        -- tab strip so the next panel slides up
        local collapsed = false
        p.Right:Set(function() return b.Right() end)
        p.Bottom:Set(function()
            if collapsed then return p.Top() + M(26) end
            return b.Bottom()
        end)

        -- the vanilla collapse tab; v90.2 (owner live test 05.11): the
        -- column sits at the RIGHT screen edge now, so the tab hangs
        -- off the panel's RIGHT side ('r' textures, arrow pointing to
        -- the screen edge) - was 'l' from the left-edge v89 era
        local okA, arrow = pcall(UIUtil.CreateCollapseArrow, p, 'r')
        if okA and arrow ~= nil then
            table.insert(kids, arrow)
            arrow.Right:Set(function() return p.Right() + M(2) end)
            arrow.Top:Set(function()
                if collapsed then return p.Top() + M(1) end
                return p.Top() + M(12)
            end)
            arrow.Depth:Set(function() return p.Depth() + 10 end)
            arrow.OnCheck = function(self, checked)
                collapsed = checked
                if checked then
                    b:Hide()
                    if onCollapse ~= nil then onCollapse() end
                else
                    b:Show()
                end
                pcall(function()
                    PlaySound(Sound({ Cue = checked
                        and 'UI_Score_Window_Close'
                        or 'UI_Score_Window_Open',
                        Bank = 'Interface' }))
                end)
            end
        end

        p.btn = b
        return p
    end

    -- v89.1 (owner order 28.10 night): detailed hover tooltips for the
    -- RM / RQ / DL icons (the support icon keeps its short hint)
    local TIP_RM = {
        { tx = T('clu_tip_rm_1'), size = 14, font = FONT_B,
          col = COL.accent },
        { tx = T('clu_tip_rm_2') },
        { sep = true },
        { tx = T('clu_tip_rm_3'), tx2 = T('clu_tip_rm_3b') },
        { tx = T('clu_tip_rm_4'), tx2 = T('clu_tip_rm_4b') },
        { tx = T('clu_tip_rm_5') },
        { tx = T('clu_tip_rm_6') },
        { tx = T('clu_tip_rm_7') },
        { sep = true },
        { tx = T('clu_tip_rm_8') },
        { tx = T('clu_tip_rm_9') },
        { tx = T('clu_tip_rm_10') },
        { tx = T('clu_tip_rm_11') },
        { sep = true },
        { tx = T('clu_tip_rm_12'), tx2 = T('clu_tip_rm_12b') },
    }
    local TIP_RQ = {
        { tx = T('clu_tip_rq_1'), size = 14, font = FONT_B,
          col = COL.accent },
        { tx = T('clu_tip_rq_2') },
        { sep = true },
        { tx = T('clu_tip_rq_3') },
        { tx = T('clu_tip_rq_4') },
        { tx = T('clu_tip_rq_5') },
        { tx = T('clu_tip_rq_6') },
        { tx = T('clu_tip_rq_7') },
        { sep = true },
        { tx = T('clu_tip_rq_8'), tx2 = T('clu_tip_rq_8b') },
        { tx = T('clu_tip_rq_9') },
        { tx = T('clu_tip_rq_10') },
        { tx = T('clu_tip_rq_11') },
    }
    local TIP_AB = {
        { tx = T('clu_tip_ab_1'), size = 14, font = FONT_B,
          col = COL.accent },
        { tx = T('clu_tip_ab_2') },
        { sep = true },
        { tx = T('clu_tip_ab_3'), tx2 = T('clu_tip_ab_3b') },
        { tx = T('clu_tip_ab_4'), tx2 = T('clu_tip_ab_4b') },
        { tx = T('clu_tip_ab_5') },
        { tx = T('clu_tip_ab_6') },
        { tx = T('clu_tip_ab_7') },
    }

    -- v90 (owner order 04.11: "иконки раздвинуть по вертикали подальше,
    -- переместить на правую часть экрана"): the column anchors to the
    -- RIGHT edge of the screen now - clear of the objectives panel and
    -- the vanilla ping groups - and the buttons are spread out
    -- vertically instead of one tight 2px clump. Chain stays Below
    -- (prevBtn) so a collapsed tab still closes the gap.
    local prevBtn = nil
    local function place(btn)
        if prevBtn == nil then
            -- v90.2: M(34) off the edge so the RIGHT-side collapse tab
            -- (arrow.Right = p.Right() + M(2)) fits on screen
            LayoutHelpers.AtRightTopIn(btn, root, M(34),
                math.floor(root.Height() * 0.26))
        else
            LayoutHelpers.Below(btn, prevBtn, M(22))
        end
        -- v90.1: a CONCRETE size for the launcher group. The collapse
        -- arrow binds to btn.Left while the group's own Left derives
        -- from Right-Width; without a concrete Width that chain is
        -- circular (boot log: "circular dependency in lazy evaluation"
        -- through CreateCollapseArrow's AtHorizontalCenterIn).
        if btn.btn ~= nil and not IsDestroyed(btn.btn) then
            btn.Width:Set(function() return btn.btn.Width() end)
            btn.Height:Set(function() return btn.btn.Height() end)
        end
        LayoutHelpers.DepthOverParent(btn, root, 1010)
        prevBtn = btn
    end

    if S.observerMode or MyArmy() == nil then
        -- observer: RM labs + RQ observer
        local b1 = pingBtn(LAUNCHER, T('clu_tab_rmo_t'),
            T('clu_tab_rmo_h'),
            function() pcall(function() ToggleLabs() end) end)
        place(b1)
        local b2 = pingBtn('/mods/RandomQuests/RQicon.png',
            T('clu_tab_rqo_t'), T('clu_tab_rqo_h'),
            function()
                pcall(function()
                    import('/mods/RandomQuests/modules/ui/panel.lua')
                        .ToggleObsWin()
                end)
            end)
        place(b2)
    else
        -- RM panel (v84.2 owner order 27.10: the old right-edge flask
        -- launcher is GONE - its RP/bank counter now lives on this
        -- button, bottom strip, updated from Refresh)
        local b1 = pingBtn(LAUNCHER, T('clu_tab_rm_t'),
            T('clu_tab_rm_h'),
            function()
                SwitchPage('ECON')
                TogglePanel()
            end, nil, nil, TIP_RM)
        place(b1)
        -- v84.5 (owner order 27.10: "поправь положение очков РП"): the
        -- full-width bottom strip sat ON the frame's bottom border and
        -- covered the icon's RESEARCH caption. A compact pill in the
        -- top-right corner now, width driven by the number itself
        -- (FmtRP may yield "1 234"), clear of the border and caption.
        -- v89: parented to the BUTTON so it folds away with it.
        local badge = Bitmap(b1.btn)
        badge:SetSolidColor('ee0a0a12')
        S.clusterBadgeTx = CT(badge, '0', 9, FONT_B, true)
        S.clusterBadgeTx:SetColor(RP_COL_DEF)
        S.clusterBadgeTx:DisableHitTest()
        LayoutHelpers.LayoutFor(badge)
            :Right(function() return b1.btn.Right() - M(3) end)
            :Top(function() return b1.btn.Top() + M(3) end)
            :Width(function() return S.clusterBadgeTx.Width() + M(8) end)
            :Height(M(14))
            :Over(b1.btn, 3)
        badge:DisableHitTest()
        LayoutHelpers.AtCenterIn(S.clusterBadgeTx, badge)
        LayoutHelpers.DepthOverParent(S.clusterBadgeTx, badge, 2)
        table.insert(kids, badge)

        -- RQ quests (v84.2: RMB = the quest history window, the old
        -- RQ launcher icon's right-click moved here)
        local b2 = pingBtn('/mods/RandomQuests/RQicon.png',
            T('clu_tab_rq_t'), T('clu_tab_rq_h'),
            function()
                local ok = pcall(function()
                    import('/mods/RandomQuests/modules/ui/panel.lua')
                        .HotToggle()
                end)
                if not ok then
                    LOG('Research Mode: RandomQuests not mounted')
                end
            end,
            function()
                pcall(function()
                    import('/mods/RandomQuests/modules/ui/panel.lua')
                        .HotHistory()
                end)
            end, nil, TIP_RQ)
        place(b2)
        -- [v91] DL auto-balance button REMOVED: the DarkLegacy resource
        -- distribution panel was taken out of the build by owner order
        -- 16.11; only the mex auto-upgrade remains (no UI).
        -- SUPPORT: the one-row ability bar (v84.2: pack-style
        -- sup_launch.png - the green pixel-art sup_repair stuck out).
        -- v89: the strip anchors to the BUTTON; folding the panel
        -- closes the strip too.
        S.supBtn = pingBtn(ICON_DIR .. 'sup_launch.png',
            T('clu_tab_sup_t'), T('clu_tab_sup_h'),
            function()
                if supRow ~= nil then
                    destroySupRow()
                else
                    buildSupRow(S.supBtn.btn)
                end
            end, nil, destroySupRow)
        place(S.supBtn)
    end

    pcall(function()
        LOG('Research Mode: ping-group launcher panel built')
    end)
end

-- v20: flip the visibility of the persistent page containers. Show()
-- is gated on S.panelOpen - the MAUI cascade rule at ShowPanel: a
-- Show() on a panel descendant while the panel is closed would let it
-- float over the screen. Hide() is always safe.
ShowPage = function()
    local function flip(win, isIt)
        if win == nil or IsDestroyed(win) then return end
        if isIt and S.panelOpen then win:Show() else win:Hide() end
    end
    flip(S.buffWin, S.page == 'BUFF')
    flip(S.unitWin, S.page == 'UNIT')
    flip(S.tierWin, S.page == 'TIER')
    flip(S.abWin, S.page == 'ABILITY')
    flip(S.supWin, S.page == 'SUPPORT')
    flip(S.econWin, S.page == 'ECON')
end

-- v20: instant re-skin of the tab row for the current S.page (Refresh
-- re-applies the underline states every pass anyway - this covers the
-- moment of the click itself).
ApplyTabSkin = function()
    for key, tab in S.tabs do
        if tab ~= nil and tab.bmp ~= nil
           and not IsDestroyed(tab.bmp) then
            local tint = PAGE_TINT[key] or COL.accent
            if key == S.page then
                TexBg(tab.bmp, 'tab_active', Mix(COL.btnBg, tint, 0.30))
                if tab.tx ~= nil and not IsDestroyed(tab.tx) then
                    tab.tx:SetColor(tint)
                end
                if S.panelOpen and tab.line ~= nil
                   and not IsDestroyed(tab.line) then
                    tab.line:Show()
                end
            else
                TexBg(tab.bmp, 'tab_bg', COL.btnOff)
                if tab.tx ~= nil and not IsDestroyed(tab.tx) then
                    tab.tx:SetColor(COL.dim)
                end
                if tab.line ~= nil and not IsDestroyed(tab.line) then
                    tab.line:Hide()
                end
            end
        end
    end
end

-- v20 page switch: set the page, default the UNITS filters, re-skin
-- the tabs/chips, build the page on its FIRST visit only and flip the
-- visibility. No destroy/rebuild anymore - the old rebuild was the
-- tab-switch lag the owner reported.
-- v27 scroll/filter memory (owner order 2026-10-01): the UNITS filters
-- default ONCE per game (S.unitDefaults, survives the full UI rebuild
-- of a scale change) - after that they (and the scroll) persist across
-- page switches and panel close/open; a new game starts a fresh UI
-- session, so the reset happens by itself.
SwitchPage = function(key)
    if S.page == key then return end
    Snd(CUE_TAB)
    S.page = key
    if key == 'UNIT' and not S.unitDefaults then UnitDefaultFilters() end
    ApplyTabSkin()
    if key == 'UNIT' and S.pageBuilt.unit then
        UnitFilterApply()
        ReSkinChips()
    end
    BuildPage()
    -- the Show() cascade cleared the per-card hidden flags of the
    -- now-active page: re-apply the card states right now instead of
    -- flashing stale buttons for up to a second
    pcall(function() Refresh() end)
end

BuildPage = function()
    EnsurePageWins()
    if S.page == 'ECON' and not S.pageBuilt.econ then
        pcall(function() RM_BuildEconWindow() end)
        S.pageBuilt.econ = true
    end
    if S.page == 'UNIT' and not S.pageBuilt.unit then
        BuildUnitsWindow()
    end
    if S.page == 'TIER' and not S.pageBuilt.tier then
        local d2 = DATA.Find('tier2')
        local d3 = DATA.Find('tier3')
        if d2 ~= nil then BuildTierCard(d2, 0) end
        if d3 ~= nil then BuildTierCard(d3, 1) end
        S.pageBuilt.tier = true
    end
    if S.page == 'BUFF' and not S.pageBuilt.buff then
        BuildBuffsWindow()
    end
    if S.page == 'ABILITY' and not S.pageBuilt.ability then
        local ok = pcall(function() BuildAbilitiesWindow('ABILITY') end)
        -- v81.1: flag ONLY on success - a swallowed throw used to mark
        -- the page built forever (owner: icons vanish on cell-size change)
        S.pageBuilt.ability = ok
        if not ok then
            LOG('Research Mode: ABILITY page build FAILED, will retry')
        end
    end
    if S.page == 'SUPPORT' and not S.pageBuilt.support then
        local ok = pcall(function() BuildAbilitiesWindow('SUPPORT') end)
        S.pageBuilt.support = ok
        if not ok then
            LOG('Research Mode: SUPPORT page build FAILED, will retry')
        end
    end
    ShowPage()
end

-- ---------------------------------------------------------------------
-- Panel open/close, hotkey actions
-- ---------------------------------------------------------------------

-- Show/hide the panel TOGETHER with its drop shadow (a sibling bitmap,
-- so MAUI does not cascade the visibility by itself).
--
-- MAUI visibility mechanics (learned the hard way, owner report
-- 2026-09-25 "research time stays visible with the panel closed"):
-- Hide()/Show() cascade the hidden flag over the children that EXIST
-- at call time, and rendering checks each control's OWN flag only -
-- never the ancestors'. So a Show() on ANY descendant (e.g. from the
-- once-a-second Refresh) overrides the panel-wide Hide() and the
-- control floats over the screen. Rules below:
--   * never call Show()/Hide() on panel descendants while the panel
--     is closed - gate such calls on S.panelOpen;
--   * hide the panel only AFTER all children are built.
-- (Refresh is forward-declared near the top - see the v20 block at
-- ClearParts - so SwitchPage can re-apply card states right after a
-- page flip.)

local function ShowPanel()
    -- [RMv90] окно и контент показываются парой: Show() на контенте
    -- сбрасывает скрытые флаги ВСЕХ потомков (см. v20-комментарий ниже)
    if S.win ~= nil and not IsDestroyed(S.win) then
        S.win:Show()
    end
    if S.panel ~= nil and not IsDestroyed(S.panel) then
        S.panel:Show()
    end
    if S.panelShadow ~= nil and not IsDestroyed(S.panelShadow) then
        S.panelShadow:Show()
    end
    -- v20: the panel-wide Show() clears the hidden flags of EVERY
    -- descendant - the three page containers included. Bring back the
    -- "only the active page is visible" state right away.
    if ShowPage ~= nil then ShowPage() end
end

local function HidePanel()
    -- the info tooltip and the v20 expander window are frame-rooted;
    -- they must not float over the screen with the panel closed
    DestroyInfoTooltip()
    if S.expandWin ~= nil and not IsDestroyed(S.expandWin) then
        S.expandWin:Hide()
    end
    if S.win ~= nil and not IsDestroyed(S.win) then
        S.win:Hide()
    end
    if S.panel ~= nil and not IsDestroyed(S.panel) then
        S.panel:Hide()
    end
    if S.panelShadow ~= nil and not IsDestroyed(S.panelShadow) then
        S.panelShadow:Hide()
    end
end

-- Open/close the panel. Public: the hotkey is bound to it.
function TogglePanel()
    S.panelOpen = not S.panelOpen
    -- (v84.1: the old edge-tab sync is gone with the tabs themselves)
    if S.built then
        if S.panelOpen then
            Snd(CUE_OPEN)
            ShowPanel()
            -- ShowPanel() clears the hidden flags of ALL descendants
            -- (cards that must stay hidden included); re-apply the
            -- per-card states right now instead of flashing them for
            -- up to a second until the next sync tick
            pcall(function() Refresh() end)
        else
            Snd(CUE_CLOSE)
            HidePanel()
        end
    end
end

-- The upgrade definition of slot n (the first cards of the UPGRADES
-- page).
local function SlotDef(n)
    if S.page ~= 'BUFF' or S.buffItems == nil then return nil end
    local seen = 0
    for i = 1, table.getn(S.buffItems) do
        local it = S.buffItems[i]
        if it.def ~= nil then
            seen = seen + 1
            if seen == n then return it.def end
        end
    end
    return nil
end

function HotBuy(n)
    if not S.panelOpen then return end
    local def = SlotDef(n)
    if def ~= nil then SendBuy(def.id) end
end

function HotCancel(n)
    if not S.panelOpen then return end
    local def = SlotDef(n)
    if def ~= nil then SendCancel(def.id) end
end

-- Cycle the pages: dir = -1 left, +1 right.
function HotTab(dir)
    if not S.built or not S.panelOpen then return end
    local n = table.getn(PAGES)
    if n < 2 then return end
    local cur = 1
    for i = 1, n do
        if PAGES[i].key == S.page then cur = i end
    end
    local nxt = cur + dir
    if nxt < 1 then nxt = nxt + n end
    if nxt > n then nxt = nxt - n end
    -- v20: instant flip, no rebuild (the old ClearParts path was the
    -- tab-switch lag)
    SwitchPage(PAGES[nxt].key)
end

local function ClosePanel()
    S.panelOpen = false
    Snd(CUE_CLOSE)
    HidePanel()
end

-- v21 launcher tooltips (owner order 2026-09-30), v24 relocation: the
-- FLASK now carries ONLY the beginner guide ("what to click and how to
-- play", owner order 2026-10-01); the RP explanation moved to the "RP"
-- counter in the PANEL HEADER (ShowRPTooltip below). Both frame-rooted
-- via the shared info-tooltip slot, cached by id.
local function PctOf(v)
    local n = tonumber(v) or 0
    return tostring(math.floor(n * 100 + 0.5))
end

-- v24: the RP/bank explanation. Module-scope GLOBAL on purpose: it is
-- called from the rpTx handler inside BuildPanel, and a file-scope
-- local would add an upvalue to that builder (32 cap, see SndWin).
function ShowRPTooltip(anchor)
    if anchor == nil or IsDestroyed(anchor) then return end
    local incPct = '20'
    local killPct = '25'
    local ratio = '40'
    if S.cfg ~= nil then
        incPct = PctOf(S.cfg.incomePct or 0.2)
        killPct = PctOf(S.cfg.killPct or 0.25)
        ratio = tostring(S.cfg.energyRatio or 40)
    end
    if IsResMode() then
        local lines = {
            { tx = T('ltt_bank_title'), size = 16, font = FONT_B,
              col = COL.accent },
            { tx = T('ltt_b1') },
            { sep = true },
            { tx = TF('ltt_b2', killPct) },
            { tx = TF('ltt_b3', ratio) },
            { tx = T('ltt_b4'), col = COL.dim },
        }
        -- v26 openLeft: the RP counter sits at the panel's right edge -
        -- a tooltip to the RIGHT of it hung past the panel border
        ShowInfoTooltip('badge:res', anchor, lines, M(360), true)
    else
        local lines = {
            { tx = T('ltt_rp_title'), size = 16, font = FONT_B,
              col = COL.accent },
            { tx = T('ltt_r1') },
            { sep = true },
            { tx = TF('ltt_r2', incPct) },
            { tx = TF('ltt_r3', killPct) },
            { tx = T('ltt_r4'), col = COL.dim },
        }
        ShowInfoTooltip('badge:rp', anchor, lines, M(360), true)
    end
end

-- v24: the hover handler of the header RP counter - a module-scope
-- GLOBAL for the same upvalue reason as ShowRPTooltip above (an inline
-- handler inside BuildPanel would pull HideInfoTooltip into the
-- builder's upvalue set; BuildPanel hit 33/32 that way during v24).
function RpTxHover(self, event)
    if event.Type == 'MouseEnter' then
        ShowRPTooltip(self)
    elseif event.Type == 'MouseExit' then
        HideInfoTooltip()
    end
    return false
end

-- v84.2 (owner order 27.10): the old right-edge flask launcher
-- (ShowLauncherTooltip + BuildLauncher) is DELETED - the ping-group
-- cluster button next to the vanilla ping group carries its toggle,
-- its RP counter and its tooltip now. The how-to-play guide lives on
-- the clu_tab_rm tooltip; the RP/bank explanation stays on the panel
-- header counter (ShowRPTooltip above).


-- ---------------------------------------------------------------------
-- Panel: footer (three progress rows, expander, pause all, reset)
-- ---------------------------------------------------------------------

-- Forward declaration: the expander tab handler calls RefreshExpander,
-- which is defined below with the other refresh functions. ExpandWheel
-- (the wheel scroll of the queue list) follows the same pattern.
-- v22 ToggleSettings: the gear button of the panel header is built in
-- BuildPanel (above) but the settings window itself lives with the
-- expander code (it needs the frame-rooted window rules).
-- v23: ToggleSettings is a module-scope GLOBAL (defined near the
-- settings window), NOT a forward-declared local - a local would be a
-- 33rd upvalue of BuildPanel (see the UPVALUE BUDGET note at SndWin).
local RefreshExpander
local ExpandWheel

-- UPVALUE BUDGET WARNING: this function is near the Lua 5.0 cap of 32
-- upvalues (30/32 as of v24: the rpTx hover handler pulled
-- HideInfoTooltip in, then RpTxHover/EXPAND_TAB_TINT/AnimFill became
-- module globals to win the slots back). NEVER reference a new
-- file-scope local from its body or from any handler nested inside it -
-- Lua 5.0 promotes such references into this prototype's upvalue set.
-- Route new calls through module-scope globals instead (the SndWin /
-- ToggleSettings / ShowRPTooltip pattern; the v22 build died at compile
-- with "too many upvalues").
local function BuildPanel(root)
    -- [RMv90] каркас = maui Window (как таблица RQ): скин миникарты,
    -- тайтлбар с крестиком (OnClose ниже), драг за заголовок, ресайз
    -- за края/углы (OnResizeSet ниже), позиция в префе RM_WIN_PREF.
    -- Старая позиция из PANEL_PREF {x,y} больше не читается.
    local defX = math.floor((root.Width() - L.W) / 2)
    local defY = math.floor((root.Height() - L.H) / 2)
    local defR = defX + L.W + RM_IX
    local defB = defY + L.H + RM_IY
    if defR > root.Width() then defR = root.Width() end
    if defB > root.Height() then defB = root.Height() end
    S.win = RM_WinCls(root, T('panel_title'), nil, false, false, false, false,
        RM_WIN_PREF,
        { Left = defX, Top = defY, Right = defR, Bottom = defB },
        RM_WINSKIN)
    -- v20 family: panel 1000 (above the regular FAF UI), shadow 990,
    -- launcher 1010, expander side window 1050, tooltip 1100.
    S.win.Depth:Set(1000)
    S.win:SetMinimumResize(M(720) + RM_IX, M(520) + RM_IY)
    S.win.OnClose = function(control)
        ClosePanel()
    end
    S.win.OnResizeSet = function(control)
        RMSyncContent()
        -- полный пересбор вне обработчика события (путь слайдеров):
        -- карточки переносятся под новый размер
        S.scaleDirty = true
    end
    S.win.OnMoveSet = function(control)
        RMSaveWindow()
    end
    RMSyncContent()

    -- Контент: прежняя панель ВНУТРИ клиентской области окна - все
    -- якоря ниже (страницы/футер/шапка) читают S.panel.* без изменений.
    S.panel = Bitmap(S.win.ClientGroup)
    RM_TexFaction(S.panel, COL.bg)
    LayoutHelpers.AtLeftTopIn(S.panel, S.win.ClientGroup)
    LayoutHelpers.SetWidth(S.panel, L.W)
    LayoutHelpers.SetHeight(S.panel, L.H)
    LayoutHelpers.DepthOverParent(S.panel, S.win.ClientGroup, 1)

    -- SC2 depth cue: a soft drop shadow stretched behind the window
    -- (offset down/right; the texture is a fading frame, so only the
    -- rim is visible around the window).
    S.panelShadow = Bitmap(root)
    TexBg(S.panelShadow, 'shadow', '66000000')
    LayoutHelpers.LayoutFor(S.panelShadow)
        :Left(function() return S.win.Left() - 6 end)
        :Top(function() return S.win.Top() + 6 end)
        :Width(function() return S.win.Width() + 12 end)
        :Height(function() return S.win.Height() + 12 end)
        :Over(root, 990)
    -- NOTE: no HidePanel() here - hiding happens at the END of this
    -- function, after every child exists (see the visibility note at
    -- ShowPanel above).

    -- Header (drag by it).
    S.head = Bitmap(S.panel)
    TexBg(S.head, 'head_bg', COL.head)
    LayoutHelpers.LayoutFor(S.head)
        :Left(function() return S.panel.Left() end)
        :Top(function() return S.panel.Top() end)
        :Width(function() return S.panel.Width() end)
        :Height(L.HEAD)
        :Over(S.panel, 1)

    -- Colored strip under the header - recolored in Refresh to the
    -- active page color.
    S.headLine = Bitmap(S.head)
    S.headLine:SetSolidColor(COL.accent)
    LayoutHelpers.LayoutFor(S.headLine)
        :Left(function() return S.panel.Left() end)
        :Right(function() return S.panel.Right() end)
        :Top(function() return S.head.Bottom() - 3 end)
        :Height(3)
        :Over(S.head, 2)
    S.headLine:DisableHitTest()

    -- [RMv90] заголовок панели живёт в тайтлбаре окна (maui Window
    -- ставит его сам, шрифт/цвет из schook-styles) - дубликат здесь
    -- снят. Закрытие - крестик тайтлбара (S.win.OnClose = ClosePanel).

    S.hintTx = CT(S.head, '', 12, FONT_R, true)
    S.hintTx:SetColor(COL.dim)
    S.hintTx:DisableHitTest()
    LayoutHelpers.AtHorizontalCenterIn(S.hintTx, S.head)
    -- v47: top-anchored instead of vertically centered - the freed
    -- lower band of the header now belongs to the war line.
    LayoutHelpers.LayoutFor(S.hintTx)
        :Top(function() return S.head.Top() + M(5) end)
    LayoutHelpers.DepthOverParent(S.hintTx, S.head, 3)

    -- Header: balance (RP or kill bank), income, build power. Stacked
    -- right-to-left from the close button.
    S.bpTx = CT(S.head, '', 14, FONT_R, true)
    S.bpTx:SetColor(COL.dim)
    S.bpTx:DisableHitTest()
    LayoutHelpers.LayoutFor(S.bpTx)
        :Right(function() return S.head.Right() - 44 end)
        :Top(function() return S.head.Top() + M(18) end)
        :Over(S.head, 3)

    S.rateTx = CT(S.head, '', 14, FONT_R, true)
    S.rateTx:SetColor(COL.dim)
    S.rateTx:DisableHitTest()
    LayoutHelpers.LayoutFor(S.rateTx)
        :Right(function() return S.bpTx.Left() - M(14) end)
        :Top(function() return S.head.Top() + M(18) end)
        :Over(S.head, 3)

    -- v24: the RP counter is hoverable - the RP/bank explanation tooltip
    -- lives HERE now (owner order 2026-10-01: "on the panel, on the word
    -- RP"), not on the flask anymore. Hit test stays ON for this text;
    -- returning false lets the events bubble to the header drag handler.
    S.rpTx = CT(S.head, '', 18, FONT_B, true)
    S.rpTx:SetColor(RP_COL_DEF)
    LayoutHelpers.LayoutFor(S.rpTx)
        :Right(function() return S.rateTx.Left() - M(14) end)
        :Top(function() return S.head.Top() + M(14) end)
        :Over(S.head, 3)
    S.rpTx.HandleEvent = RpTxHover

    -- v47/v48: war line (used to live inside the tier cards): how much
    -- mass the army destroyed and what the kills gave - always visible
    -- in the header. v48 (owner order): same font as the RP counter
    -- (18pt bold), on the RP row itself, to the LEFT of it - the panel
    -- is full-screen since v26, so the row has room; the hint stays
    -- nudged up in its own band.
    S.warTx = CT(S.head, '', 18, FONT_B, true)
    S.warTx:SetColor(COL.accent)
    S.warTx:DisableHitTest()
    LayoutHelpers.LayoutFor(S.warTx)
        :Right(function() return S.rpTx.Left() - M(14) end)
        :Top(function() return S.head.Top() + M(14) end)
        :Over(S.head, 3)

    -- [RMv90] старая кнопка [X] снята: закрытие - крестик тайтлбара
    -- окна (S.win.OnClose = ClosePanel). Кнопки gear/transfer/templates
    -- ниже остались в своей полосе (висят под строкой заголовка).

    -- v22: the settings gear (scale sliders). v24 (owner order
    -- 2026-10-01): a 24 px button DIRECTLY UNDER the close button, the
    -- right edges aligned - it reaches into the tab band, which is empty
    -- on the right side (the three tabs sit on the left).
    S.gearBtn = Bitmap(S.head)
    TexBg(S.gearBtn, 'gear', COL.btnBg)
    LayoutHelpers.LayoutFor(S.gearBtn)
        :Right(function() return S.head.Right() - M(10) end)
        :Top(function() return S.head.Bottom() + M(2) end)
        :Width(M(24)):Height(M(24))
        :Over(S.head, 3)
    S.gearBtn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'gear', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            ToggleSettings()
        end
        return true
    end

    -- v56 (owner order 2026-10-07, queue task 3): the transfer button
    -- opening the ally gift window. Sits LEFT of the gear in the same
    -- empty right half of the tab band.
    -- v59 (owner order 2026-10-08): the button was too small - enlarged
    -- to 44x30 with a bigger font and moved further left.
    -- v60 (owner order 2026-10-09, queue task): the label now reads
    -- "GIVE RP" / "ПЕРЕДАТЬ РП" instead of a bare "RP" - widened to
    -- 112x30, growing LEFT (the right edge and the gear gap stay).
    S.trBtn = Bitmap(S.head)
    TexBg(S.trBtn, 'btn_bg', COL.btnBg)
    LayoutHelpers.LayoutFor(S.trBtn)
        :Right(function() return S.head.Right() - M(58) end)
        :Top(function() return S.head.Bottom() + M(0) end)
        :Width(M(112)):Height(M(30))
        :Over(S.head, 3)
    S.trBtnTx = CT(S.trBtn, T('tr_head_btn') .. '→', 13, FONT_B, true)
    S.trBtnTx:SetColor(COL.accent)
    S.trBtnTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(S.trBtnTx, S.trBtn)
    LayoutHelpers.DepthOverParent(S.trBtnTx, S.trBtn, 2)
    S.trBtn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            ToggleTransfer()
        end
        return true
    end

    -- v69 (queue task 16): the TEMPLATES button - same band as the
    -- transfer button, growing further left. The handler calls the
    -- module GLOBAL ToggleTemplates (the ToggleSettings rule: a local
    -- here would tip BuildPanel over the Lua 5.0 upvalue cap).
    S.tplBtn = Bitmap(S.head)
    TexBg(S.tplBtn, 'btn_bg', COL.btnBg)
    LayoutHelpers.LayoutFor(S.tplBtn)
        :Right(function() return S.head.Right() - M(178) end)
        :Top(function() return S.head.Bottom() + M(0) end)
        :Width(M(112)):Height(M(30))
        :Over(S.head, 3)
    S.tplBtnTx = CT(S.tplBtn, T('tpl_head_btn'), 13, FONT_B, true)
    S.tplBtnTx:SetColor(COL.accent)
    S.tplBtnTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(S.tplBtnTx, S.tplBtn)
    LayoutHelpers.DepthOverParent(S.tplBtnTx, S.tplBtn, 2)
    S.tplBtn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            ToggleTemplates()
        end
        return true
    end

    -- v48: LABS - the per-player research overview (plan item 56).
    -- v50 (owner decision 03.10, after his test): the overview is
    -- OBSERVER-ONLY intel. A live player must not see other players'
    -- research (free intel, disbalance), so the header LABS button is
    -- GONE in player mode - the window stays reachable through the
    -- observer/replay launcher icon only. ToggleLabs is still a module
    -- GLOBAL used by that launcher.

    -- Body.
    S.body = Bitmap(S.panel)
    TexBg(S.body, 'body_bg', COL.body)
    LayoutHelpers.LayoutFor(S.body)
        :Left(function() return S.panel.Left() end)
        :Top(function() return S.panel.Top() + L.HEAD end)
        :Width(function() return S.panel.Width() end)
        :Height(function() return S.panel.Height() - L.HEAD end)
        :Over(S.panel, 1)
    S.body:DisableHitTest()

    -- Separator above the footer.
    local sep = Bitmap(S.body)
    sep:SetSolidColor(COL.border)
    LayoutHelpers.LayoutFor(sep)
        :Left(function() return S.panel.Left() + L.PAD end)
        :Right(function() return S.panel.Right() - L.PAD end)
        :Top(function() return S.panel.Bottom() - L.FOOT - 1 end)
        :Height(1)
        :Over(S.body, 2)
    sep:DisableHitTest()

    S.legendTx = CT(S.body, '', 12, FONT_R, true)
    S.legendTx:SetColor(COL.dim)
    S.legendTx:DisableHitTest()
    LayoutHelpers.LayoutFor(S.legendTx)
        :Left(function() return S.panel.Left() + L.PAD end)
        :Top(function() return S.panel.Bottom() - L.FOOT - 18 end)
        :Over(S.body, 2)

    -- -----------------------------------------------------------------
    -- Footer: the QUEUES tab and ONE progress row - the tech tier only
    -- (v71 owner order: the v18 seven universal rows drew several
    -- parallel buff bars on top of each other; the queues live in the
    -- expander), PAUSE ALL, RESET.
    -- -----------------------------------------------------------------
    local payW = M(280)
    local resetW = M(190)
    local btnW = M(72)
    S.barW = L.W - 2 * L.PAD - btnW - M(10) - payW - M(10) - resetW - M(14)
    if S.barW < M(200) then S.barW = M(200) end
    local footBottom = function() return S.panel.Bottom() end

    -- the expander tab (opens the list of all three queues when more
    -- than one research is queued)
    S.expandTab = Bitmap(S.body)
    TexBg(S.expandTab, 'tab_active', EXPAND_TAB_TINT)
    LayoutHelpers.LayoutFor(S.expandTab)
        :Left(function() return S.panel.Left() + L.PAD end)
        :Top(function() return footBottom() - L.FOOT + M(4) end)
        :Width(M(210)):Height(M(26))
        :Over(S.body, 2)
    S.expandTx = CT(S.expandTab, '', 14, FONT_B, true)
    S.expandTx:SetColor(COL.text)
    S.expandTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(S.expandTx, S.expandTab)
    LayoutHelpers.DepthOverParent(S.expandTx, S.expandTab, 2)
    S.expandTab.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            S.expandOpen = not S.expandOpen
            -- v23: SndWin (a global) instead of Snd + CUE_* locals -
            -- this handler lives inside BuildPanel, and Lua 5.0 promotes
            -- everything a nested closure touches into the builder's
            -- upvalue set (32 cap, see the note at SndWin).
            SndWin(S.expandOpen)
            if not S.expandOpen and S.expandWin ~= nil
               and not IsDestroyed(S.expandWin) then
                S.expandWin:Hide()
            end
            local t = MyTick()
            if t ~= nil then
                pcall(function() RefreshExpander(t) end)
            end
        end
        return true
    end
    S.expandTab:Hide()

    -- The ONE universal progress row (v71): the running TIER takes it
    -- (assigned by Refresh; buff and unit queues are listed by the
    -- expander window instead - v18's seven rows overlapped once v69
    -- made buff slots parallel). The row stays hidden with no entry
    -- and the footer height follows (L.FOOT is recomputed there). The
    -- pause click targets the entry CURRENTLY shown in the row
    -- (row.curQName: 'tier1' - the sim ignores a slot with no entry,
    -- so the click is always safe).
    for i = 1, 1 do
        local ii = i   -- FA Lua 5.0: snapshot for the closures below
        local rowTop = 34 + (ii - 1) * 32

        local row = {}
        row.curQName = nil

        row.pauseBtn = Bitmap(S.body)
        TexBg(row.pauseBtn, 'btn_bg', COL.btnBg)
        LayoutHelpers.LayoutFor(row.pauseBtn)
            :Left(function() return S.panel.Left() + L.PAD end)
            :Top(function() return footBottom() - L.FOOT + M(rowTop) end)
            :Width(btnW):Height(M(26))
            :Over(S.body, 2)
        row.pauseTx = CT(row.pauseBtn, T('pause'), 14, FONT_B, true)
        row.pauseTx:SetColor(COL.text)
        row.pauseTx:DisableHitTest()
        LayoutHelpers.AtCenterIn(row.pauseTx, row.pauseBtn)
        LayoutHelpers.DepthOverParent(row.pauseTx, row.pauseBtn, 2)
        row.pauseBtn.HandleEvent = function(self, event)
            if event.Type == 'ButtonPress' and event.Modifiers.Left then
                if row.curQName ~= nil then
                    SendPause(row.curQName)
                end
            end
            return true
        end

        row.barBg = Bitmap(S.body)
        TexBg(row.barBg, 'bar_bg', COL.barBg)
        LayoutHelpers.LayoutFor(row.barBg)
            :Left(function() return row.pauseBtn.Right() + M(10) end)
            :Top(function()
                return footBottom() - L.FOOT + M(rowTop + 4)
            end)
            :Width(S.barW):Height(M(16))
            :Over(S.body, 2)
        row.barBg:DisableHitTest()

        row.fill = Bitmap(row.barBg)
        -- the accent is per entry kind and set by Refresh (a solid
        -- color bitmap - SetSolidColor is safe here, the CardSkin
        -- texture rule does not apply to fills)
        row.fill:SetSolidColor(COL.accent)
        LayoutHelpers.AtLeftTopIn(row.fill, row.barBg, 0, 0)
        LayoutHelpers.SetHeight(row.fill, M(16))
        LayoutHelpers.SetWidth(row.fill, 0)
        row.fill:DisableHitTest()
        LayoutHelpers.DepthOverParent(row.fill, row.barBg, 2)
        BarGloss(row.fill, M(8))

        row.barTx = CT(row.barBg, '', 14, FONT_B, true)
        row.barTx:SetColor(COL.dim)
        row.barTx:DisableHitTest()
        LayoutHelpers.AtCenterIn(row.barTx, row.barBg)
        LayoutHelpers.DepthOverParent(row.barTx, row.barBg, 3)

        row.payTx = CT(S.body, '', 14, FONT_R, true)
        row.payTx:SetColor(COL.dim)
        row.payTx:DisableHitTest()
        LayoutHelpers.LayoutFor(row.payTx)
            :Left(function() return row.barBg.Right() + M(10) end)
            :Top(function()
                return footBottom() - L.FOOT + M(rowTop + 5)
            end)
            :Width(payW):Height(M(16))
            :Over(S.body, 2)

        S.footRow[ii] = row
    end

    -- pause all three queues at once (absolute set semantics)
    S.pauseAllBtn = Bitmap(S.body)
    TexBg(S.pauseAllBtn, 'btn_bg', COL.btnBg)
    LayoutHelpers.LayoutFor(S.pauseAllBtn)
        :Right(function() return S.panel.Right() - L.PAD end)
        :Top(function() return footBottom() - L.FOOT + M(34) end)
        :Width(resetW):Height(M(26))
        :Over(S.body, 2)
    S.pauseAllTx = CT(S.pauseAllBtn, T('pause_all'), 14, FONT_B, true)
    S.pauseAllTx:SetColor(COL.text)
    S.pauseAllTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(S.pauseAllTx, S.pauseAllBtn)
    LayoutHelpers.DepthOverParent(S.pauseAllTx, S.pauseAllBtn, 2)
    S.pauseAllBtn.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            local allP = false
            local t = MyTick()
            if t ~= nil and t.paused ~= nil then
                allP = (t.paused.buff == true) and (t.paused.tier == true)
                    and (t.paused.unit == true)
            end
            local target = not allP
            SendPauseSet('buff', target)
            SendPauseSet('tier', target)
            SendPauseSet('unit', target)
        end
        return true
    end

    -- full upgrade reset with an 80% refund
    S.resetBtn = Bitmap(S.body)
    TexBg(S.resetBtn, 'danger_bg', COL.dangerBg)
    LayoutHelpers.LayoutFor(S.resetBtn)
        :Right(function() return S.panel.Right() - L.PAD end)
        :Top(function() return footBottom() - L.FOOT + M(66) end)
        :Width(resetW):Height(M(30))
        :Over(S.body, 2)
    S.resetTx = CT(S.resetBtn, T('reset_btn'), 15, FONT_B, true)
    S.resetTx:SetColor(COL.danger)
    S.resetTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(S.resetTx, S.resetBtn)
    LayoutHelpers.DepthOverParent(S.resetTx, S.resetBtn, 2)

    S.resetBtn.HandleEvent = function(self, event)
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            local now = GetGameTimeSeconds()
            if S.resetArmed > 0 and now - S.resetArmed < 3 then
                S.resetArmed = 0
                S.resetTx:SetText(T('reset_btn'))
                S.resetTx:SetColor(COL.danger)
                SendReset()
            else
                S.resetArmed = now
                S.resetTx:SetText(T('reset_confirm'))
                S.resetTx:SetColor('ffff9090')
            end
        end
        return true
    end

    -- v20: the expander is a SEPARATE frame-rooted window (owner order
    -- 2026-09-30: the old in-panel overlay shifted every icon whenever
    -- the footer grew). It docks to the RIGHT of the panel, is dragged
    -- by its head and remembers its place; the panel geometry does not
    -- depend on it in any way. The list scrolls with the wheel - long
    -- unit queues (the footer shows no unit rows since v71) stay fully
    -- reachable.
    local xFrame = GetFrame(0)
    local EXP_W = M(760)
    local EXP_H = math.floor(L.H * 0.62)
    local win = Group(xFrame)
    local winBg = Bitmap(win)
    RM_TexFaction(winBg, COL.head)
    LayoutHelpers.FillParent(winBg, win)
    winBg:DisableHitTest()
    LayoutHelpers.SetWidth(win, EXP_W)
    LayoutHelpers.SetHeight(win, EXP_H)
    ApplyPlacement(win, EXPANDER_PREF, S.panel.Right() + 10, S.panel.Top())
    LayoutHelpers.DepthOverParent(win, xFrame, 1050)
    win.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            ExpandWheel(event)
            return true
        end
        return false
    end

    -- head strip: title, close button, drag by the head (the same
    -- Dragger pattern as the panel head)
    local head = Bitmap(win)
    TexBg(head, 'head_bg', COL.head)
    LayoutHelpers.LayoutFor(head)
        :Left(function() return win.Left() end)
        :Right(function() return win.Right() end)
        :Top(function() return win.Top() end)
        :Height(M(32))
        :Over(win, 2)
    local headTx = CT(head, T('exp_title'), 15, FONT_B, true)
    headTx:SetColor(COL.accent)
    headTx:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(headTx, head, M(10), M(6))
    LayoutHelpers.DepthOverParent(headTx, head, 2)

    local xBtn = Bitmap(head)
    TexBg(xBtn, 'danger_bg', COL.dangerBg)
    LayoutHelpers.LayoutFor(xBtn)
        :Right(function() return head.Right() - M(4) end)
        :Top(function() return head.Top() + M(3) end)
        :Width(M(26)):Height(M(26))
        :Over(head, 2)
    local xTx = CT(xBtn, T('exp_close'), 13, FONT_B, true)
    xTx:SetColor(COL.danger)
    xTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(xTx, xBtn)
    LayoutHelpers.DepthOverParent(xTx, xBtn, 2)
    xBtn.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            ExpandWheel(event)
            return true
        end
        if event.Type == 'ButtonPress' and event.Modifiers.Left then
            S.expandOpen = false
            win:Hide()
        end
        return true
    end

    head.HandleEvent = function(self, event)
        if event.Type == 'WheelRotation' then
            ExpandWheel(event)
            return true
        end
        if event.Type == 'ButtonPress' then
            local drag = Dragger()
            local offX = event.MouseX - win.Left()
            local offY = event.MouseY - win.Top()
            drag.OnMove = function(ds, x, y)
                win.Left:Set(x - offX)
                win.Top:Set(y - offY)
            end
            drag.OnRelease = function(ds)
                drag:Destroy()
                SavePlacement(EXPANDER_PREF, win)
            end
            PostDragger(win:GetRootFrame(), event.KeyCode, drag)
        end
        return true
    end

    win:Hide()
    S.expandWin = win

    -- -----------------------------------------------------------------
    -- [RMv90] угловая ручка ресайза v26 снята: окно ресайзится за края
    -- и углы рамки (maui Window), OnResizeSet синкает L.W/L.H и ставит
    -- S.scaleDirty на полный пересбор. Драг панели за шапку снят: окно
    -- таскается за тайтлбар (maui Window), позиция в префе RM_WIN_PREF.

    -- Tabs and page content.
    BuildTabs()
    BuildPage()

    -- Smooth bar animation between Sync ticks + the stuck "SURE?"
    -- guard. PAUSE FIX (v7): a paused queue and a stalled entry get
    -- elapsed = 0 - the bar freezes instead of creeping forward and
    -- snapping back on the next Sync tick.
    S.ticker = Bitmap(S.panel)
    S.ticker:SetSolidColor('00000000')
    S.ticker:DisableHitTest()
    S.ticker:SetNeedsFrameUpdate(true)
    S.ticker.OnFrame = function(self, delta)
        pcall(function()
            local now = GetGameTimeSeconds()

            -- v20: the deferred rebuild block is GONE - tabs and pages
            -- are persistent now, a switch is an instant Show/Hide.

            if S.resetArmed > 0 and now - S.resetArmed >= 3 then
                S.resetArmed = 0
                if S.resetTx ~= nil and not IsDestroyed(S.resetTx) then
                    S.resetTx:SetText(T('reset_btn'))
                    S.resetTx:SetColor(COL.danger)
                end
            end

            local t = MyTick()
            if t == nil then return end
            if S.tick == nil then return end

            -- build power accelerates buffs and units, tiers never:
            -- the tier queue has its own time scale.
            local pausedB = (t.paused ~= nil and t.paused.buff == true)
            local pausedT = (t.paused ~= nil and t.paused.tier == true)
            local elapsedB = 0
            if not pausedB then elapsedB = (now - S.tickAt) * (t.speed or 1) end
            local elapsedT = 0
            if not pausedT then elapsedT = (now - S.tickAt) end

            -- v71 (owner order): the footer carries ONLY the tier row.
            -- The buff/unit queues live in the expander ("РАСШИРЕНИЕ"),
            -- and since v69's parallel buff slots several footer bars
            -- drew on top of each other. Cards on the pages still
            -- animate for every running entry regardless.
            if t.queue ~= nil then
                local n = table.getn(t.queue)
                if n > 10 then n = 10 end
                for i = 1, n do
                    local q = t.queue[i]
                    local e = elapsedB
                    if q.stalled then e = 0 end
                    if q.paused == true then e = 0 end
                    AnimFill(q, S.buffRows[q.id], e)
                end
            end

            local tq = nil
            if t.tqueue ~= nil and table.getn(t.tqueue) > 0 then
                tq = t.tqueue[1]
            end
            if tq ~= nil then
                local e = elapsedT
                if tq.stalled then e = 0 end
                if tq.paused == true then e = 0 end
                AnimFill(tq, S.tierRows[tq.id], e)
                local frT = S.footRow[1]
                if frT ~= nil then
                    AnimFill(tq, { fill = frT.fill, barW = S.barW }, e)
                end
            end

            -- units run in parallel: animate every visible card; the
            -- footer lists no unit rows - the expander shows them all
            if t.uqueue ~= nil then
                for i = 1, table.getn(t.uqueue) do
                    local uq = t.uqueue[i]
                    local row = S.unitRows[uq.id]
                    if row ~= nil then
                        local e = elapsedB
                        if uq.stalled then e = 0 end
                        if uq.paused == true then e = 0 end
                        AnimFill(uq, row, e)
                    end
                end
            end
        end)
    end

    -- Hide the panel ONLY after every child has been built: the
    -- Hide() cascade covers the children that EXIST at call time, so
    -- an earlier call left everything created later (header, footer,
    -- pages) visible on screen with the panel "closed" - the leaked
    -- values bug, owner report 2026-09-25.
    HidePanel()
end

local function Build()
    local root = GetFrame(0)

    -- The panel covers most of the screen; the sizes are computed once
    -- at build time from the current resolution.
    local fw = root.Width()
    local fh = root.Height()
    -- v22: the owner scale sliders ride on top of the resolution scale
    -- (persisted per profile; loaded before ANY M()/F() call below)
    LoadScale()
    -- v26 (owner order 2026-10-01: "panel on the full screen, resizable
    -- by the corner like the minimap"): the default is the FULL screen;
    -- a size saved by the corner resize handle (SavePanelSize) wins.
    -- Profiles from v25 and older hold only {x,y} - no w/h -> the full
    -- screen. The saved size is re-clamped so a resolution change or a
    -- scale change never leaves the panel bigger than the screen.
    L.W = fw
    L.H = fh
    local savedSz = LoadPlacement(PANEL_PREF)
    if savedSz ~= nil
       and type(savedSz.w) == 'number' and savedSz.w > 0
       and type(savedSz.h) == 'number' and savedSz.h > 0 then
        local mw = M(720)
        local mh = M(520)
        if savedSz.w < mw then savedSz.w = mw end
        if savedSz.h < mh then savedSz.h = mh end
        if savedSz.w > fw then savedSz.w = fw end
        if savedSz.h > fh then savedSz.h = fh end
        L.W = math.floor(savedSz.w)
        L.H = math.floor(savedSz.h)
    end

    -- Resolution scale (see the F()/M() note above): 1 at 1080p. The
    -- header/tabs/footer paddings scale with it so the bigger fonts
    -- still fit their bands.
    FS = fh / 1080
    if FS < 1 then FS = 1 end
    if FS > 2 then FS = 2 end
    L.HEAD = M(52)
    L.TABS = M(42)
    -- v17: the footer height is DYNAMIC - Refresh recomputes it from
    -- the number of visible universal rows (idle = the buttons-only
    -- band); this is just the idle starting value:
    -- 34 + 26 (pause all) + 6 + 30 (reset) + 8 = 104.
    L.FOOT = M(104)
    L.PAD = M(12)
    L.BAR_W = M(138)
    L.ICON_SZ = M(64)

    -- Build armor (owner report 2026-09-25: "the icon copies itself on
    -- a drag, the click does nothing"). S.built used to flip ONLY on a
    -- full success: a throw anywhere inside left it false, and OnTick
    -- re-ran Build() EVERY second - each pass stacked one more flask
    -- icon at the saved position (the pile looks like the icon copies
    -- itself when dragged), while TogglePanel stayed a silent no-op
    -- (S.panel nil). The build now runs ONCE: the failing step is
    -- logged with the exact error (line included) and never retried.
    -- v85.1 (owner observer report 27.10): focus switching must not
    -- flip the UI mode - an observer who clicks an army to spectate
    -- keeps the OBSERVER cluster (MyArmy() would start answering with
    -- the watched army and stack the player cluster on top)
    if S.observerMode == nil then
        S.observerMode = (MyArmy() == nil)
    end

    S.built = true
    local steps = {
        -- v84.2 (owner order 27.10): the old right-edge flask launcher
        -- is GONE - the ping-group cluster button carries its toggle
        -- and its RP counter now
        { name = 'panel',    fn = function() BuildPanel(root) end },
        -- v84.4 (owner order 27.10): the right-edge ability strip step
        -- is GONE (see the tombstone note above the cluster section)
        -- v82: the research/quests/support launcher cluster at the
        -- right edge, middle height (BuildCluster no-ops in observer)
        { name = 'cluster',  fn = function() BuildCluster(root) end },
    }
    local failed = false
    for i = 1, table.getn(steps) do
        local ok, err = pcall(steps[i].fn)
        if not ok then
            failed = true
            LOG('Research Mode: UI build FAILED at "' .. steps[i].name
                .. '": ' .. tostring(err))
            -- a half-built panel must not sit on the screen
            if steps[i].name == 'panel' and S.panel ~= nil then
                if S.win ~= nil and not IsDestroyed(S.win) then
                    pcall(function() S.win:Hide() end)
                end
                pcall(function() S.panel:Hide() end)
                S.panel = nil
            end
            break
        end
    end
    if not failed then
        -- v22 log discriminator: the scale pair proves this build and
        -- the slider values it came up with
        LOG('Research Mode: UI built (icon + panel), scale cell x'
            .. tostring(SCALE.cell) .. ', font x' .. tostring(SCALE.font))
    end
    if S.panelOpen then
        ShowPanel()
    end
end

-- ---------------------------------------------------------------------
-- Refresh: pages
-- ---------------------------------------------------------------------

-- Buff cards: prices in the active currency, statuses, INSTANT.
local function RefreshBuffs(t)
    if S.buffWin == nil or IsDestroyed(S.buffWin) then return end

    for id, row in S.buffRows do
        local _id, _row = id, row
        local def = _row.def
        if def ~= nil and _row.btn ~= nil and not IsDestroyed(_row.btn) then
            local lvl     = (t.levels[_id] or 0)
            local queued  = QueuedFromTick(t, _id)
            local nextLvl = lvl + queued + 1
            local maxed   = nextLvl > DATA.MaxOf(def)

            -- v21 sequential same-id research (owner order 2026-09-30
            -- "autopause"): duplicates of one buff id queue up - only
            -- the FIRST copy with left ~= nil is DRAINING, the rest
            -- wait with left == nil. The card shows the draining copy;
            -- if none drains yet, the first waiting copy (its pause
            -- flag still belongs to that entry).
            local q = nil
            local wait = nil
            if t.queue ~= nil then
                local nq = table.getn(t.queue)
                for qi = 1, nq do
                    local e = t.queue[qi]
                    if e.id == _id then
                        if e.left ~= nil and q == nil then
                            q = e
                        elseif wait == nil then
                            wait = e
                        end
                    end
                end
            end
            if q == nil then q = wait end

            -- v24 count caption UNDER the hex: "lv.N" merged with the
            -- queue info - "lv.5 x2 · 34s" (owner pick 2026-10-01)
            local cap = ''
            if queued > 0 then
                cap = TF('level_short', tostring(lvl)) .. ' x'
                    .. tostring(queued)
                if q ~= nil and q.left ~= nil then
                    cap = cap .. SEP() .. Fmt1(q.left or 0) .. SEC()
                    if q.stalled then cap = cap .. StalledText() end
                    if q.paused == true then
                        cap = cap .. T('paused_mark')
                    end
                end
            elseif lvl > 0 then
                cap = TF('level_short', tostring(lvl))
            end
            _row.lbl:SetText(cap)

            if _row.hk ~= nil and not IsDestroyed(_row.hk) then
                if _row.slot ~= nil then
                    _row.hk:SetText(KeyText('researchmode_buy_'
                        .. tostring(_row.slot)))
                else
                    _row.hk:SetText('')
                end
            end

            if maxed then
                HexSkin(_row.hex, 'off')
            else
                HexSkin(_row.hex, 'bg')
            end

            -- progress strip under the hexagon
            local barW = _row.barW or L.BAR_W
            if q ~= nil and q.left ~= nil then
                _row.fill:SetSolidColor(_row.tint)
                SetFillNow(q, _row.fill, barW)
            elseif queued > 0 then
                _row.fill:SetSolidColor(COL.queued)
                _row.fill.Width:Set(barW)
            else
                _row.fill.Width:Set(0)
            end
        end
    end
end

-- Tier cards: statuses, price in the active currency, payment.
-- No boost: a tier is never accelerated by anything (player
-- decision 2026-09-24). The war line moved to the header in v47.
local function RefreshTier(t)
    for id, row in S.tierRows do
        local _id, _row = id, row
        local def = _row.def
        if def ~= nil and _row.btn ~= nil and not IsDestroyed(_row.btn) then
            local lvl    = (t.levels[_id] or 0)
            local queued = QueuedFromTick(t, _id)
            local tiersOn = (S.cfg == nil) or (S.cfg.tiers ~= false)

            local q = nil
            if t.tqueue ~= nil and table.getn(t.tqueue) > 0
               and t.tqueue[1].id == _id then
                q = t.tqueue[1]
            end

            if not tiersOn then
                _row.status:SetText(T('st_off_lobby'))
                _row.status:SetColor(COL.maxed)
                _row.cost:SetText(T('st_tier_off'))
                _row.cost:SetColor(COL.maxed)
                _row.time:SetText('')
                _row.pay:SetText('')
                _row.queue:SetText('')
                CardSkin(_row.btn, 'off')
                _row.fill.Width:Set(0)
            elseif lvl >= 1 then
                _row.status:SetText(T('st_open'))
                _row.status:SetColor(COL.good)
                _row.cost:SetText(T('st_tier_open'))
                _row.cost:SetColor(COL.maxed)
                _row.time:SetText('')
                _row.pay:SetText('')
                _row.queue:SetText('')
                CardSkin(_row.btn, 'off')
                _row.fill.Width:Set(_row.barW)
            else
                if _id == 'tier3' and (t.levels['tier2'] or 0) < 1 then
                    _row.status:SetText(T('st_need_t2'))
                    _row.status:SetColor(COL.maxed)
                    _row.cost:SetText(T('st_need_t2_d'))
                    _row.cost:SetColor(COL.maxed)
                    _row.time:SetText('')
                    _row.pay:SetText('')
                    _row.queue:SetText('')
                    _row.fill.Width:Set(0)
                elseif queued > 0 then
                    CardSkin(_row.btn, 'bg')
                    _row.status:SetColor(TINT.TIER)
                    if q ~= nil and q.left ~= nil then
                        if q.stalled then
                            _row.status:SetText(StalledText())
                            _row.status:SetColor(COL.bad)
                        else
                            _row.status:SetText(T('st_researching'))
                        end
                        _row.time:SetText(TF('time_left',
                            Fmt1(t.activeTLeft or 0)))
                        _row.pay:SetText(PaidText(q))
                        SetFillNow(q, _row.fill, _row.barW or L.BAR_W)
                    else
                        _row.status:SetText(T('st_in_queue'))
                        _row.time:SetText(T('st_wait_start'))
                        _row.pay:SetText(T('st_pay_as_you_go'))
                        _row.fill.Width:Set(0)
                    end
                    _row.cost:SetText(PriceText(def, 1))
                    _row.cost:SetColor(COL.dim)
                    _row.queue:SetText('')
                else
                    _row.fill.Width:Set(0)
                    CardSkin(_row.btn, 'bg')
                    _row.status:SetText('')
                    _row.cost:SetText(PriceText(def, 1))
                    _row.cost:SetColor(COL.text)
                    -- v42: lobby tier-time multiplier (UI DATA.TimeOf
                    -- runs on file defaults only)
                    local ttm = 1
                    if S.cfg ~= nil then ttm = tonumber(S.cfg.tierTime) or 1 end
                    _row.time:SetText(TF('tier_time',
                        Fmt1(DATA.TimeOf(def, 1) * ttm)))
                    _row.pay:SetText('')
                    _row.queue:SetText('')
                end
            end
        end
    end
end

-- Unit cards: prices in the active currency, statuses, INSTANT.
local function RefreshUnits(t)
    if S.unitWin == nil or IsDestroyed(S.unitWin) then return end

    local unitsOn = (S.cfg == nil) or (S.cfg.units ~= false)
    local tiersOn = (S.cfg == nil) or (S.cfg.tiers ~= false)
    local rp = t.rp or 0
    local bank = t.bank or 0

    if S.unitCountTx ~= nil and not IsDestroyed(S.unitCountTx) then
        local list = UnitDefs()
        local done = 0
        for i = 1, table.getn(list) do
            if (t.levels['U_' .. list[i].id] or 0) >= 1 then
                done = done + 1
            end
        end
        S.unitCountTx:SetText(TF2('researched_count',
            tostring(done), tostring(table.getn(list))))
    end

    for rid, row in S.unitRows do
        local _rid, _row = rid, row
        local e = _row.e
        if e ~= nil and _row.btn ~= nil and not IsDestroyed(_row.btn) then
            local lvl = (t.levels[_rid] or 0)
            local uq = UQueueEntry(t, _rid)
            if lvl >= 1 then
                _row.status:SetText(T('st_done'))
                _row.status:SetColor(COL.maxed)
                _row.cost:SetText('')
                if _row.instBtn ~= nil and not IsDestroyed(_row.instBtn) then
                    _row.instBtn:Hide()
                end
                CardSkin(_row.btn, 'off')
                _row.fill.Width:Set(_row.btn.Width())
            elseif IsForeignUnit(t, e) then
                -- view-only card: never researchable, no price, no
                -- INSTANT (own decision 2026-09-26)
                CardSkin(_row.btn, 'off')
                _row.status:SetText(T('st_foreign'))
                _row.status:SetColor(COL.maxed)
                _row.cost:SetText('')
                _row.fill.Width:Set(0)
                if _row.instBtn ~= nil and not IsDestroyed(_row.instBtn) then
                    _row.instBtn:Hide()
                end
            else
                CardSkin(_row.btn, 'bg')
                local lockedTxt = nil
                if not unitsOn then
                    lockedTxt = T('st_off_lobby')
                elseif tiersOn then
                    local need = DATA.UnitTierNeeded(e.tech)
                    if need > 1
                       and (t.levels['tier' .. tostring(need)] or 0) < 1 then
                        lockedTxt = TF('st_need_tier', tostring(need))
                    end
                end
                if lockedTxt ~= nil then
                    _row.status:SetText(lockedTxt)
                    _row.status:SetColor(COL.maxed)
                    _row.cost:SetText('')
                    _row.fill.Width:Set(0)
                    if _row.instBtn ~= nil and not IsDestroyed(_row.instBtn) then
                        _row.instBtn:Hide()
                    end
                elseif uq ~= nil then
                    -- units run in parallel: every entry is active
                    if uq.stalled then
                        _row.status:SetText(StalledText())
                        _row.status:SetColor(COL.bad)
                    else
                        _row.status:SetText(T('st_researching'))
                        _row.status:SetColor(COL.queued)
                    end
                    _row.cost:SetText(PaidText(uq))
                    _row.cost:SetColor(COL.dim)
                    SetFillNow(uq, _row.fill, _row.barW or L.BAR_W)
                    if _row.instBtn ~= nil and not IsDestroyed(_row.instBtn) then
                        local cm = InstantCostsOf(uq, S.cfg)
                        local afford = false
                        if IsResMode() then
                            afford = bank >= cm
                        else
                            afford = rp >= cm
                        end
                        if afford then
                            _row.instTx:SetColor(COL.instant)
                        else
                            _row.instTx:SetColor(COL.dim)
                        end
                        _row.instTx:SetText(InstantLabel(uq, S.cfg))
                        -- Show() only while the panel is open (see the
                        -- visibility note at ShowPanel)
                        if S.panelOpen then _row.instBtn:Show() end
                    end
                else
                    _row.fill.Width:Set(0)
                    local bp = __blueprints[e.id]
                    if bp ~= nil then
                        local urp, ut = DATA.UnitRpOf(bp)
                        local um, ue = DATA.UnitResOf(bp)
                        -- v42: lobby unit/cost multipliers (Sync.RSR.Cfg)
                        local srp, se = SyncUnitPriceOf(bp)
                        if IsResMode() then
                            -- v27 currency split: units are ENERGY ONLY
                            _row.cost:SetText(TF('price_res_energy', FmtRP(se))
                                .. SEP() .. TF('build_time', Fmt1(ut)))
                        else
                            _row.cost:SetText(FmtRP(srp) .. ' ' .. T('rp_unit')
                                .. SEP() .. TF('build_time', Fmt1(ut)))
                        end
                        _row.cost:SetColor(COL.text)
                    end
                    _row.status:SetText('')
                    if _row.instBtn ~= nil and not IsDestroyed(_row.instBtn) then
                        _row.instBtn:Hide()
                    end
                end
            end
        end
    end
end

-- ---------------------------------------------------------------------
-- Refresh: the queue expander overlay
-- ---------------------------------------------------------------------
-- The tab shows up when MORE THAN ONE research is queued (player
-- request v7). The overlay lists all three queues with a per-entry
-- cancel (X) and INSTANT (not for tiers).

local function DestroyExpandRows()
    DestroyCards(S.expandCards)
    S.expandCards = {}
end

RefreshExpander = function(t)
    if S.expandTab == nil or IsDestroyed(S.expandTab) then return end

    local nB = 0
    if t.queue ~= nil then nB = table.getn(t.queue) end
    local nT = 0
    if t.tqueue ~= nil then nT = table.getn(t.tqueue) end
    local nU = 0
    if t.uqueue ~= nil then nU = table.getn(t.uqueue) end
    local total = nB + nT + nU

    -- the tab: visible when ANY entry is queued (owner report
    -- 28.10: with a single research running there was no way to
    -- pause/speed it) AND the panel itself is open (a Show() on this
    -- descendant would override the panel-wide Hide() cascade - see
    -- the visibility note at ShowPanel)
    if total >= 1 and S.panelOpen then
        S.expandTab:Show()
    else
        S.expandTab:Hide()
        if total <= 1 then
            S.expandOpen = false
        end
    end
    if S.expandShown ~= total then
        S.expandShown = total
        if S.expandTx ~= nil and not IsDestroyed(S.expandTx) then
            local arrow = T('expander_closed')
            if S.expandOpen then arrow = T('expander_open') end
            S.expandTx:SetText(TF('expander', tostring(total)) .. arrow)
        end
    elseif S.expandTx ~= nil and not IsDestroyed(S.expandTx) then
        -- keep the arrow in sync with the open state
        local arrow = T('expander_closed')
        if S.expandOpen then arrow = T('expander_open') end
        local want = TF('expander', tostring(total)) .. arrow
        local cur = ''
        pcall(function() cur = S.expandTx:GetText() end)
        if cur ~= want then S.expandTx:SetText(want) end
    end

    -- expander rows are recreated VISIBLE: never rebuild them while
    -- the panel is closed, they would render over the screen
    if not S.expandOpen or not S.panelOpen
       or S.expandWin == nil or IsDestroyed(S.expandWin) then
        DestroyExpandRows()
        if S.expandWin ~= nil and not IsDestroyed(S.expandWin) then
            S.expandWin:Hide()
        end
        S.expandScrollY = 0
        return
    end

    local win = S.expandWin
    win:Show()
    DestroyExpandRows()

    local sections = {
        { qname = 'buff', labelKey = 'q_sec_buffs', tint = COL.accent,
          list = t.queue,   n = nB, instant = true },
        { qname = 'tier', labelKey = 'q_sec_tiers', tint = TINT.TIER,
          list = t.tqueue,  n = nT, instant = false },
        { qname = 'unit', labelKey = 'q_sec_units', tint = TINT.UNIT,
          list = t.uqueue,  n = nU, instant = true },
    }

    -- v18 scroll: one row = rowH px; the list is offset by
    -- S.expandScrollY (wheel) and only the rows inside the visible
    -- band are created at all. The offset is clamped to the row grid,
    -- so a row is never cut in half (MAUI does not clip children).
    -- v20: the rows start under the head strip (32 px + padding) of
    -- the separate side window.
    local rowH = M(26)
    local winH = win.Height()
    local totalRows = 0
    for s = 1, table.getn(sections) do
        totalRows = totalRows + 1 + sections[s].n   -- header + entries
    end
    local maxScroll = M(44) + totalRows * rowH - winH
    if maxScroll < 0 then maxScroll = 0 end
    maxScroll = rowH * math.floor(maxScroll / rowH)
    if S.expandScrollY < 0 then S.expandScrollY = 0 end
    if S.expandScrollY > maxScroll then S.expandScrollY = maxScroll end
    local top = S.expandScrollY

    local function inBand(dy)
        return dy >= 0 and dy <= winH - rowH
    end

    local y = M(40)

    for s = 1, table.getn(sections) do
        local sec = sections[s]
        local _sec, _s, _dy0 = sec, s, y - top
        if inBand(_dy0) then
            local hdr = CT(win,
                _sec.labelKey ~= nil and T(_sec.labelKey) or '', 15, FONT_B, true)
            table.insert(S.expandCards, hdr)
            hdr:SetColor(_sec.tint)
            hdr:DisableHitTest()
            LayoutHelpers.LayoutFor(hdr)
                :Left(function() return win.Left() + M(12) + (_s - 1) * M(28) end)
                :Top(function() return win.Top() + _dy0 end)
                :Over(win, 3)
        end
        y = y + rowH
        for i = 1, _sec.n do
            local q = _sec.list[i]
            local _q, _i, _yy, _qname = q, i, y - top, _sec.qname
            local _tint = _sec.tint
            local _inst = _sec.instant

            if inBand(_yy) then
                local barBg = Bitmap(win)
                table.insert(S.expandCards, barBg)
                TexBg(barBg, 'bar_bg', COL.barBg)
                LayoutHelpers.LayoutFor(barBg)
                    :Left(function() return win.Left() + 12 end)
                    :Top(function() return win.Top() + _yy + M(5) end)
                    :Width(M(140)):Height(M(12))
                    :Over(win, 3)
                barBg:DisableHitTest()

                local fill = Bitmap(barBg)
                table.insert(S.expandCards, fill)
                fill:SetSolidColor(_tint)
                LayoutHelpers.AtLeftTopIn(fill, barBg, 0, 0)
                LayoutHelpers.SetHeight(fill, M(12))
                LayoutHelpers.SetWidth(fill, 0)
                fill:DisableHitTest()
                LayoutHelpers.DepthOverParent(fill, barBg, 2)
                table.insert(S.expandCards, BarGloss(fill, M(7)))

                local nm = QueueEntryName(_q)
                if _qname ~= 'unit' then
                    nm = nm .. ' ' .. TF('level_short', tostring(_q.level or 1))
                end
                if _q.left == nil and _qname ~= 'unit' then
                    nm = nm .. ' - ' .. T('q_waiting')
                end
                -- v20: the side window is narrower than the old in-panel
                -- overlay - clip the label so it never runs under the
                -- INSTANT / cancel buttons
                nm = ClipBarText(nm, M(250))
                local tx = CT(win, nm, 14, FONT_B, true)
                table.insert(S.expandCards, tx)
                if _q.left ~= nil or _qname == 'unit' then
                    tx:SetColor(COL.good)
                else
                    tx:SetColor(COL.dim)
                end
                tx:DisableHitTest()
                LayoutHelpers.LayoutFor(tx)
                    :Left(function() return win.Left() + M(160) end)
                    :Top(function() return win.Top() + _yy + M(3) end)
                    :Over(win, 3)

                if _q.left ~= nil then
                    SetFillNow(_q, fill, M(140))
                end

                -- INSTANT (buffs and units only, active entries only)
                if _inst and _q.left ~= nil then
                    local instBtn = Bitmap(win)
                    table.insert(S.expandCards, instBtn)
                    TexBg(instBtn, 'instant_bg', COL.instantBg)
                    LayoutHelpers.LayoutFor(instBtn)
                        :Right(function() return win.Right() - M(184) end)
                        :Top(function() return win.Top() + _yy + M(2) end)
                        :Width(M(150)):Height(M(22))
                        :Over(win, 4)
                    local instTx = CT(instBtn,
                        InstantLabel(_q, S.cfg), 10, FONT_B, true)
                    table.insert(S.expandCards, instTx)
                    instTx:SetColor(COL.instant)
                    instTx:DisableHitTest()
                    LayoutHelpers.AtCenterIn(instTx, instBtn)
                    LayoutHelpers.DepthOverParent(instTx, instBtn, 2)
                    local _qid = _q.id
                    instBtn.HandleEvent = function(self, event)
                        if event.Type == 'ButtonPress' and event.Modifiers.Left then
                            SendInstant(_qid)
                        end
                        return true
                    end
                end

                -- v22 per-entry pause toggle. Works for WAITING copies
                -- of a buff id too: the sim promotes the next copy of
                -- the id when the draining one pauses (and the pause of
                -- a waiting copy keeps it standing). '<queue><N>' with N
                -- = the 1-based index in THAT queue - exactly this row.
                local _paused = (_q.paused == true)
                local pBtn = Bitmap(win)
                table.insert(S.expandCards, pBtn)
                if _paused then
                    TexBg(pBtn, 'pause_on_bg', COL.pauseOn)
                else
                    TexBg(pBtn, 'btn_bg', COL.btnBg)
                end
                LayoutHelpers.LayoutFor(pBtn)
                    :Right(function() return win.Right() - M(118) end)
                    :Top(function() return win.Top() + _yy + M(2) end)
                    :Width(M(46)):Height(M(22))
                    :Over(win, 4)
                local pTx = nil
                if _paused then
                    pTx = CT(pBtn, T('q_resume'), 11, FONT_B, true)
                    pTx:SetColor(COL.queued)
                else
                    pTx = CT(pBtn, T('q_pause'), 11, FONT_B, true)
                    pTx:SetColor(COL.text)
                end
                table.insert(S.expandCards, pTx)
                pTx:DisableHitTest()
                LayoutHelpers.AtCenterIn(pTx, pBtn)
                LayoutHelpers.DepthOverParent(pTx, pBtn, 2)
                local _pq = _qname .. tostring(_i)
                pBtn.HandleEvent = function(self, event)
                    if event.Type == 'MouseEnter' then
                        TexBg(self, 'btn_hover', COL.btnHover)
                    elseif event.Type == 'MouseExit' then
                        if _paused then
                            TexBg(self, 'pause_on_bg', COL.pauseOn)
                        else
                            TexBg(self, 'btn_bg', COL.btnBg)
                        end
                    elseif event.Type == 'ButtonPress'
                           and event.Modifiers.Left then
                        SendPause(_pq)
                    end
                    return true
                end

                -- the per-entry cancel
                local xBtn = Bitmap(win)
                table.insert(S.expandCards, xBtn)
                TexBg(xBtn, 'danger_bg', COL.dangerBg)
                LayoutHelpers.LayoutFor(xBtn)
                    :Right(function() return win.Right() - M(28) end)
                    :Top(function() return win.Top() + _yy + M(2) end)
                    :Width(M(30)):Height(M(22))
                    :Over(win, 4)
                local xTx = CT(xBtn, T('q_cancel'), 12, FONT_B, true)
                table.insert(S.expandCards, xTx)
                xTx:SetColor(COL.danger)
                xTx:DisableHitTest()
                LayoutHelpers.AtCenterIn(xTx, xBtn)
                LayoutHelpers.DepthOverParent(xTx, xBtn, 2)
                xBtn.HandleEvent = function(self, event)
                    if event.Type == 'ButtonPress' and event.Modifiers.Left then
                        SendCancelIdx(_qname, _i)
                    end
                    return true
                end
            end
            y = y + rowH
        end
    end
end

-- v18: wheel scroll of the expander queue list. Three rows per notch;
-- RefreshExpander clamps the offset to the content height and to the
-- row grid (a row is never cut in half - MAUI does not clip).
ExpandWheel = function(event)
    pcall(function()
        if not S.expandOpen or S.expandWin == nil
           or IsDestroyed(S.expandWin) then return end
        local d = event.WheelRotation
        if d == nil then d = 0 end
        if d == 0 then return end
        local step = M(26) * 3
        if d > 0 then
            S.expandScrollY = S.expandScrollY - step
        else
            S.expandScrollY = S.expandScrollY + step
        end
        local t = MyTick()
        if t ~= nil then
            pcall(function() RefreshExpander(t) end)
        end
    end)
end


-- ---------------------------------------------------------------------
-- v22 Settings window: the gear in the panel header opens a small
-- frame-rooted window with TWO continuous sliders - cell size and font
-- size, 60..200% (owner decision 2026-09-30), applied at once and
-- remembered in the profile prefs. The scale is baked into F()/M() at
-- BUILD time, so releasing a slider schedules a FULL UI rebuild.
-- ---------------------------------------------------------------------

-- Destroy every built control and let the next OnTick run Build() with
-- the new scale. The frame-rooted pieces (launcher, expander, settings
-- window, tooltips) die by hand; every other control is a panel
-- descendant and goes with the panel cascade.
local function ApplyScale()
    SaveScale()

    DestroyInfoTooltip()

    if S.setWin ~= nil and not IsDestroyed(S.setWin) then
        S.setWin:Destroy()
    end
    S.setWin = nil
    S.setCards = {}
    S.setOpen = false

    if S.expandWin ~= nil and not IsDestroyed(S.expandWin) then
        S.expandWin:Destroy()
    end
    S.expandWin = nil
    S.expandCards = {}
    S.expandOpen = false
    S.expandScrollY = 0

    -- v48: the labs window and the observer launcher are frame-rooted
    -- as well - they die with a scale rebuild too
    if S.labsWin ~= nil and not IsDestroyed(S.labsWin) then
        S.labsWin:Destroy()
    end
    S.labsWin = nil
    S.labsCards = {}
    S.labsOpen = false
    S.labsExpand = -1
    S.labsScrollY = 0
    if S.labsIcon ~= nil and not IsDestroyed(S.labsIcon) then
        S.labsIcon:Destroy()
    end
    S.labsIcon = nil

    -- v56: the transfer window is frame-rooted as well
    if S.trWin ~= nil and not IsDestroyed(S.trWin) then
        S.trWin:Destroy()
    end
    S.trWin = nil
    S.trCards = {}
    S.trRows = {}
    S.trRowTx = {}
    S.trKey = nil
    S.trYouTx = nil
    S.trOpen = false

    if S.iconBorder ~= nil and not IsDestroyed(S.iconBorder) then
        S.iconBorder:Destroy()
    end
    S.iconBorder = nil
    S.icon = nil
    S.badgeIcon = nil
    S.badgeTx = nil

    -- [RMv90] окно умирает ПЕРВЫМ (контент - его потомок), потом
    -- остальные frame-rooted части
    if S.win ~= nil and not IsDestroyed(S.win) then
        S.win:Destroy()
    end
    S.win = nil
    if S.panel ~= nil and not IsDestroyed(S.panel) then
        S.panel:Destroy()
    end
    S.panel = nil
    if S.panelShadow ~= nil and not IsDestroyed(S.panelShadow) then
        S.panelShadow:Destroy()
    end
    S.panelShadow = nil

    S.head = nil
    S.headLine = nil
    S.hintTx = nil
    S.rpTx = nil
    S.rateTx = nil
    S.bpTx = nil
    S.warTx = nil
    S.closeBtn = nil
    S.closeTx = nil
    S.gearBtn = nil
    S.trBtn = nil
    S.trBtnTx = nil
    S.labsBtn = nil
    S.labsBtnTx = nil
    S.body = nil
    S.legendTx = nil
    S.resetBtn = nil
    S.resetTx = nil
    S.pauseAllBtn = nil
    S.pauseAllTx = nil
    S.footRow = {}
    S.tabs = {}
    S.parts = {}
    S.ticker = nil
    S.expandTab = nil
    S.expandTx = nil

S.buffWin = nil
S.unitWin = nil
S.tierWin = nil
-- v81.1: the ability/support pages ride the same rebuild (owner report:
-- after a cell-size change their icons vanished until a panel restart)
-- v84.4: the ability strip is deleted, only the cluster is frame-rooted
DestroyCluster()
S.abWin = nil
S.supWin = nil
S.abCards = nil
S.abRows = {}
S.abErr = {}
S.pageBuilt = {}
S.buffRows = {}
S.buffCards = {}
S.buffItems = nil
S.tierRows = {}
S.unitCards = {}
S.unitRows = {}
S.unitChips = {}
S.unitCountTx = nil
S.unitScrollTx = nil

    BW = nil
    UW = nil

    -- the next OnTick runs Build() with the new scale in F()/M()
    S.built = false
end

local function BuildSettingsWindow(root)
    S.setWin = Bitmap(root)
    RM_TexFaction(S.setWin, COL.bg)
    LayoutHelpers.SetWidth(S.setWin, M(440))
    LayoutHelpers.SetHeight(S.setWin, M(240))
    LayoutHelpers.AtCenterIn(S.setWin, root)
    -- depth family: panel 1000, launcher 1010, expander 1050, this
    -- window 1060, tooltips 1100
    LayoutHelpers.DepthOverParent(S.setWin, root, 1060)
    S.setCards = {}

    local head = Bitmap(S.setWin)
    TexBg(head, 'head_bg', COL.head)
    LayoutHelpers.LayoutFor(head)
        :Left(function() return S.setWin.Left() end)
        :Top(function() return S.setWin.Top() end)
        :Width(function() return S.setWin.Width() end)
        :Height(M(34))
        :Over(S.setWin, 1)

    local title = CT(head, T('set_title'), 16, FONT_H, true)
    title:SetColor(COL.accent)
    title:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(title, head, M(12), M(6))
    LayoutHelpers.DepthOverParent(title, head, 3)
    table.insert(S.setCards, title)

    local xBtn = Bitmap(head)
    table.insert(S.setCards, xBtn)
    TexBg(xBtn, 'btn_bg', COL.btnBg)
    LayoutHelpers.LayoutFor(xBtn)
        :Right(function() return head.Right() - M(8) end)
        :Top(function() return head.Top() + M(6) end)
        :Width(M(22)):Height(M(22))
        :Over(head, 3)
    local xTx = CT(xBtn, T('exp_close'), 12, FONT_B, true)
    table.insert(S.setCards, xTx)
    xTx:SetColor(COL.text)
    xTx:DisableHitTest()
    LayoutHelpers.AtCenterIn(xTx, xBtn)
    LayoutHelpers.DepthOverParent(xTx, xBtn, 2)
    xBtn.HandleEvent = function(self, event)
        if event.Type == 'MouseEnter' then
            TexBg(self, 'btn_hover', COL.btnHover)
        elseif event.Type == 'MouseExit' then
            TexBg(self, 'btn_bg', COL.btnBg)
        elseif event.Type == 'ButtonPress' and event.Modifiers.Left then
            ToggleSettings()
        end
        return true
    end

    local hint = CT(S.setWin, T('set_hint'), 11, FONT_R, true)
    hint:SetColor(COL.dim)
    hint:DisableHitTest()
    LayoutHelpers.AtLeftTopIn(hint, S.setWin, M(16), M(44))
    LayoutHelpers.DepthOverParent(hint, S.setWin, 3)
    table.insert(S.setCards, hint)

    -- One slider row: label + live percent + the standard FAF slider
    -- (the exact control of the game options screen). OnScrub only
    -- moves the percent label; OnValueSet (mouse release / background
    -- click) commits the value and asks for the full UI rebuild.
    local function MakeRow(y, labelKey, key)
        local lb = CT(S.setWin, T(labelKey), 13, FONT_B, true)
        lb:SetColor(COL.text)
        lb:DisableHitTest()
        LayoutHelpers.AtLeftTopIn(lb, S.setWin, M(16), y)
        LayoutHelpers.DepthOverParent(lb, S.setWin, 3)
        table.insert(S.setCards, lb)

        local valTx = CT(S.setWin,
            tostring(math.floor(SCALE[key] * 100 + 0.5)) .. '%',
            13, FONT_B, true)
        valTx:SetColor(COL.good)
        valTx:DisableHitTest()
        LayoutHelpers.LayoutFor(valTx)
            :Right(function() return S.setWin.Right() - M(16) end)
            :Top(function() return S.setWin.Top() + y end)
            :Over(S.setWin, 3)
        table.insert(S.setCards, valTx)

        local sl = Slider(S.setWin, false, 60, 200,
            UIUtil.SkinnableFile('/slider02/slider_btn_up.dds'),
            UIUtil.SkinnableFile('/slider02/slider_btn_over.dds'),
            UIUtil.SkinnableFile('/slider02/slider_btn_down.dds'),
            UIUtil.SkinnableFile('/slider02/slider-back_bmp.dds'))
        LayoutHelpers.AtLeftTopIn(sl, S.setWin, M(16), y + M(24))
        LayoutHelpers.DepthOverParent(sl, S.setWin, 3)
        table.insert(S.setCards, sl)

        sl:SetValue(SCALE[key] * 100)

        sl.OnScrub = function(self, v)
            valTx:SetText(tostring(math.floor(v + 0.5)) .. '%')
        end
        sl.OnValueSet = function(self, v)
            SCALE[key] = ScaleClamp((tonumber(v) or 100) / 100)
            valTx:SetText(tostring(math.floor(SCALE[key] * 100 + 0.5)) .. '%')
            -- NOT ApplyScale() right here: this callback runs inside the
            -- slider's own event handling, and the window (plus the
            -- slider) must not die mid-event. OnTick picks the flag up
            -- within a second.
            S.scaleDirty = true
        end
    end

    MakeRow(M(70), 'set_cell', 'cell')
    MakeRow(M(140), 'set_font', 'font')
end

-- Module-scope GLOBAL on purpose (v23): a forward-declared local here
-- would ride into BuildPanel's upvalue set through the gear button
-- handler and tip it over the Lua 5.0 limit of 32 (see SndWin note).
function ToggleSettings()
    if S.setOpen and S.setWin ~= nil and not IsDestroyed(S.setWin) then
        Snd(CUE_CLOSE)
        S.setWin:Destroy()
        S.setWin = nil
        S.setCards = {}
        S.setOpen = false
        return
    end
    Snd(CUE_OPEN)
    S.setOpen = true
    local ok, err = pcall(function()
        BuildSettingsWindow(GetFrame(0))
    end)
    if not ok then
        LOG('Research Mode: settings window failed: ' .. tostring(err))
        if S.setWin ~= nil and not IsDestroyed(S.setWin) then
            S.setWin:Destroy()
        end
        S.setWin = nil
        S.setCards = {}
        S.setOpen = false
    end
end


-- ---------------------------------------------------------------------
-- Refresh (once a second from OnTick). Assigned to the forward-declared
-- local so TogglePanel can re-apply card states right after ShowPanel().
-- ---------------------------------------------------------------------

Refresh = function()
    if not S.built then return end
    if S.panel == nil or IsDestroyed(S.panel) then return end

    local t = MyTick()
    if t == nil then return end

    local isRes = IsResMode()

    -- The strip under the header - the active page color.
    if S.tintShown ~= S.page then
        S.tintShown = S.page
        if S.headLine ~= nil and not IsDestroyed(S.headLine) then
            S.headLine:SetSolidColor(PAGE_TINT[S.page] or COL.accent)
        end
    end

    -- Tab underline states re-applied EVERY pass: these bitmaps are
    -- hidden statically at build time, and a panel-wide Show() may
    -- have cleared their flags - nothing else would re-hide them.
    -- Show() is gated on the panel being open (leak rules).
    for key, tab in S.tabs do
        if tab ~= nil and tab.line ~= nil
           and not IsDestroyed(tab.line) then
            if key == S.page and S.panelOpen then
                tab.line:Show()
            else
                tab.line:Hide()
            end
        end
    end

    -- Header: balance (RP or kill bank), income (RP only), BP.
    local rpCol = RpColor(t)
    if S.rpTx ~= nil and not IsDestroyed(S.rpTx) then
        if isRes then
            S.rpTx:SetText(T('bank_head') .. ' ' .. FmtRP(t.bank or 0))
        else
            S.rpTx:SetText(TF('rp_head', FmtRP(t.rp or 0)))
        end
        S.rpTx:SetColor(rpCol)
    end
    if S.rateTx ~= nil and not IsDestroyed(S.rateTx) then
        if isRes then
            S.rateTx:SetText('')
        else
            -- v85 (owner report 11.11): "+gross (net)" instead of the bare
            -- gross rate - with a full queue the balance grew at a fraction
            -- of the header number and the income option looked broken.
            local gross = Fmt1(t.rpRate or 0)
            local drain = t.drainRate or 0
            if drain > 0.05 then
                S.rateTx:SetText(TF('rate_head', gross)
                    .. ' (' .. TF('net_head', Fmt1(t.netRate or 0)) .. ')')
            else
                S.rateTx:SetText(TF('rate_head', gross))
            end
        end
    end
    if S.bpTx ~= nil and not IsDestroyed(S.bpTx) then
        S.bpTx:SetText(TF2('bp_head',
            tostring(math.floor(t.bp or 0)), Fmt1(t.speed or 1)))
    end

    -- v47: war line in the header (moved from the tier cards) - mass
    -- destroyed + what the kills gave (RP mode: RP from kills; resource
    -- mode: mass added to the bank).
    if S.warTx ~= nil and not IsDestroyed(S.warTx) then
        S.warTx:SetText(TF3('kill_line',
            FmtRP(t.killTotal or 0),
            FmtRP(isRes and (t.bankGained or 0) or (t.rpKills or 0)),
            T(isRes and 'kill_cur_bank' or 'kill_cur_rp')))
    end

    -- The flask badge: a faction atom + the balance (RP or bank).
    if S.badgeTx ~= nil and not IsDestroyed(S.badgeTx) then
        if isRes then
            S.badgeTx:SetText(FmtRP(t.bank or 0))
        else
            S.badgeTx:SetText(FmtRP(t.rp or 0))
        end
        S.badgeTx:SetColor(rpCol)
    end
    if S.badgeFac ~= t.faction then
        S.badgeFac = t.faction
        if S.badgeIcon ~= nil and not IsDestroyed(S.badgeIcon) then
            local p = RP_ICON_DEF
            if t.faction ~= nil and RP_ICON[t.faction] ~= nil then
                p = RP_ICON[t.faction]
            end
            pcall(function() S.badgeIcon:SetTexture(p) end)
        end
    end

    -- v84.2: the same balance on the ping-group launcher button (the
    -- old right-edge flask launcher is gone, owner order 27.10)
    if S.clusterBadgeTx ~= nil and not IsDestroyed(S.clusterBadgeTx) then
        if isRes then
            S.clusterBadgeTx:SetText(FmtRP(t.bank or 0))
        else
            S.clusterBadgeTx:SetText(FmtRP(t.rp or 0))
        end
        S.clusterBadgeTx:SetColor(rpCol)
    end

    -- The header hint and the grid legend: the ACTUAL bindings.
    local toggle = KeyText('researchmode_toggle')
    if toggle == '' then toggle = T('hint_nokey') end
    local hint = TF('hint_head', toggle)
    if hint ~= S.hintShown then
        S.hintShown = hint
        S.hintTx:SetText(hint)
    end

    local b1 = KeyText('researchmode_buy_1')
    local b8 = KeyText('researchmode_buy_8')
    local c1 = KeyText('researchmode_cancel_1')
    local tp = KeyText('researchmode_tab_prev')
    local tn = KeyText('researchmode_tab_next')
    local parts = {}
    if b1 ~= '' then
        local bs = b1
        if b8 ~= '' and b8 ~= b1 then
            bs = bs .. '..' .. string.gsub(b8, '^.*%+', '')
        end
        table.insert(parts, bs .. ' - ' .. T('leg_buy'))
    end
    if c1 ~= '' then
        table.insert(parts, c1 .. ' - ' .. T('leg_cancel'))
    end
    if tp ~= '' and tn ~= '' then
        table.insert(parts, tp .. '/' .. tn .. ' - ' .. T('leg_page'))
    end
    local legend = ''
    for i = 1, table.getn(parts) do
        if i > 1 then legend = legend .. SEP() end
        legend = legend .. parts[i]
    end
    if legend ~= S.legendShown then
        S.legendShown = legend
        if S.legendTx ~= nil and not IsDestroyed(S.legendTx) then
            S.legendTx:SetText(legend)
        end
    end

    -- Pages.
    if S.page == 'BUFF' then
        RefreshBuffs(t)
    elseif S.page == 'TIER' then
        RefreshTier(t)
    elseif S.page == 'ABILITY' or S.page == 'SUPPORT' then
        pcall(function() RefreshAbilities(t) end)
    elseif S.page == 'ECON' then
        -- static sliders page, nothing per-tick
    else
        RefreshUnits(t)
    end

    -- Visual hiding of the ACU enhancements gated by tiers. The exact
    -- per-army list comes from the sim (t.enhBlock): since v63 it is
    -- built from the army's OWN GW commander tree (per faction; owner
    -- poll 10.10 "full tier gate"), the BlackOps trees are retired from
    -- the gate. The two vanilla engineering ids stay as a fallback when
    -- the payload is missing. The sim blocks the same ids hard in
    -- Unit:OnWorkBegin.
    local tiersOn = (S.cfg == nil) or (S.cfg.tiers ~= false)
    local blk = nil
    if tiersOn then
        blk = t.enhBlock
        if blk == nil then
            blk = {}
            if (t.levels['tier2'] or 0) < 1 then
                blk.AdvancedEngineering = true
            end
            if (t.levels['tier3'] or 0) < 1 then
                blk.T3Engineering = true
            end
        end
    end
    rawset(_G, 'RSR_EnhanceBlock', blk)

    -- Universal footer row (v71): ONLY the tech tier - owner order,
    -- the v18 multi-row footer drew several parallel buff bars on top
    -- of each other. Buff and unit queues are listed by the expander
    -- window; the row without an entry stays hidden and the footer
    -- height follows (an idle queue leaves just the buttons band -
    -- the bars disappear when nothing is researched).
    local nT = 0
    if t.tqueue ~= nil then nT = table.getn(t.tqueue) end

    -- the display list: { q, kind, qname, tint, more }
    local disp = {}
    local function pushDisp(q, kind, qname, tint)
        table.insert(disp, {
            q = q, kind = kind, qname = qname, tint = tint, more = 0,
        })
    end
    if nT > 0 then
        pushDisp(t.tqueue[1], 'tier', 'tier1', TINT.TIER)
    end
    local nVis = table.getn(disp)

    -- dynamic footer height: the rows area 34 + n*32 + 8 against the
    -- right-hand buttons band 104 (pause all 34..60, reset 66..96).
    -- Every L.FOOT anchor in the file is a live closure, so the next
    -- layout pass moves the separator, the legend, the content windows
    -- and the expander on its own.
    local footPx = 34 + nVis * 32 + 8
    if footPx < 104 then footPx = 104 end
    L.FOOT = M(footPx)

    for k = 1, 1 do
        local fr = S.footRow[k]
        if fr ~= nil and fr.barTx ~= nil
           and not IsDestroyed(fr.barTx) then
            local d = disp[k]
            if d == nil then
                -- no entry for this row: hide it (always safe, even
                -- with the panel closed) and blank the texts
                fr.curQName = nil
                fr.barTx:SetText('')
                fr.payTx:SetText('')
                fr.fill.Width:Set(0)
                HideFootRow(fr)
            else
                local q = d.q
                fr.curQName = d.qname
                -- the panel-wide Show() cascade clears the hidden
                -- flags of every descendant - re-show only while the
                -- panel is open (MAUI rule, see ShowPanel)
                if S.panelOpen then ShowFootRow(fr) end
                -- per-entry accent (a solid fill - safe to recolor)
                fr.fill:SetSolidColor(d.tint)

                local slotPaused = (q.paused == true)
                local queuePaused = (t.paused ~= nil
                    and t.paused[d.kind] == true)
                if fr.pauseTx ~= nil and not IsDestroyed(fr.pauseTx) then
                    if slotPaused or queuePaused then
                        fr.pauseTx:SetText(T('resume'))
                        fr.pauseTx:SetColor(COL.queued)
                        TexBg(fr.pauseBtn, 'pause_on_bg', COL.pauseOn)
                    else
                        fr.pauseTx:SetText(T('pause'))
                        fr.pauseTx:SetColor(COL.text)
                        TexBg(fr.pauseBtn, 'btn_bg', COL.btnBg)
                    end
                end

                if q.left ~= nil then
                    local tt
                    if d.kind == 'tier' then
                        tt = TF('bar_tier',
                            tostring((q.id == 'tier3' and 3) or 2))
                    elseif d.kind == 'unit' then
                        tt = QueueEntryName(q)
                    else
                        tt = QueueEntryName(q) .. ' '
                            .. TF('level_short', tostring(q.level or 1))
                    end
                    tt = tt .. SEP() .. TF('time_left', Fmt1(q.left or 0))
                    if q.stalled then tt = tt .. StalledText() end
                    if slotPaused or queuePaused then
                        tt = tt .. T('paused_mark')
                    end
                    -- overflow of this class is listed by the expander
                    if d.more > 0 then
                        tt = tt .. TF('bar_more', tostring(d.more))
                    end
                    fr.barTx:SetText(ClipBarText(tt, S.barW - M(12)))
                    fr.payTx:SetText(ClipBarText(PaidText(q), M(272)))
                    SetFillNow(q, fr.fill, S.barW)
                else
                    -- not running yet (safety - with ten slots every
                    -- displayed buff entry drains): show it as waiting
                    fr.barTx:SetText(ClipBarText(QueueEntryName(q)
                        .. SEP() .. T('q_waiting'), S.barW - M(12)))
                    fr.payTx:SetText('')
                    fr.fill.Width:Set(0)
                end
            end
        end
    end

    -- PAUSE ALL: lit when all three queues are paused.
    if S.pauseAllTx ~= nil and not IsDestroyed(S.pauseAllTx) then
        local allP = (t.paused ~= nil and t.paused.buff == true
            and t.paused.tier == true and t.paused.unit == true)
        if allP then
            S.pauseAllTx:SetText(T('resume_all'))
            S.pauseAllTx:SetColor(COL.queued)
            TexBg(S.pauseAllBtn, 'pause_on_bg', COL.pauseOn)
        else
            S.pauseAllTx:SetText(T('pause_all'))
            S.pauseAllTx:SetColor(COL.text)
            TexBg(S.pauseAllBtn, 'btn_bg', COL.btnBg)
        end
    end

    -- The queue expander overlay.
    pcall(function() RefreshExpander(t) end)

    -- Units: pull the local pause mirror toward the sim.
    if S.unitPauseLocal ~= nil and t.paused ~= nil
       and S.unitPauseLocal ~= (t.paused.unit == true) then
        S.unitPauseLocal = nil
    end
end

-- ---------------------------------------------------------------------
-- Entry points
-- ---------------------------------------------------------------------

-- Called from hook/lua/ui/game/gamemain.lua when the UI is created.
function Init(isReplay)
    S.isReplay = (isReplay == true)
    RegisterHotkey()
end

-- Called from hook/lua/UserSync.lua once a second. cfg - the effective
-- lobby settings (Sync.RSR.Cfg), may be missing on the first tick.
function OnTick(data, cfg)
    if type(data) ~= 'table' then return end

    -- The lobby multipliers are applied ONCE to our own DATA copy:
    -- RpCostOf/UnitRpOf/CostOf/TimeOf/StepOf read CONFIG at call time,
    -- so every panel price and effect is immediately computed the same
    -- way the sim charges and grants it. The v10 category multipliers
    -- ride the same one-shot guard (they all arrive together in Cfg).
    if cfg ~= nil and type(cfg) == 'table' then
        if not S.costSynced and cfg.costMult ~= nil then
            S.costSynced = true
            if cfg.costMult ~= 1 then
                DATA.CONFIG.CostMult = cfg.costMult
            end
            if cfg.tierCost ~= nil then
                DATA.CONFIG.TierCostMult = cfg.tierCost
            end
            if cfg.tierTime ~= nil then
                DATA.CONFIG.TierTimeMult = cfg.tierTime
            end
            if cfg.buffCost ~= nil then
                DATA.CONFIG.BuffCostMult = cfg.buffCost
            end
            if cfg.buffPower ~= nil then
                DATA.CONFIG.BuffPowerMult = cfg.buffPower
            end
            -- v69 (task 22): per-buff fine multipliers ride the same
            -- one-shot sync - RpCostOf/CostOf/StepOf read CONFIG maps.
            if type(cfg.buffPow) == 'table' then
                DATA.CONFIG.BuffPower = cfg.buffPow
            end
            if type(cfg.buffPrc) == 'table' then
                DATA.CONFIG.BuffPrice = cfg.buffPrc
            end
        end
        S.cfg = cfg
    end

    S.tick = data
    S.tickAt = GetGameTimeSeconds()

    if S.observerMode or MyArmy() == nil then
        if S.built then
            if S.iconBorder ~= nil and not IsDestroyed(S.iconBorder) then
                S.iconBorder:Hide()
            end
            HidePanel()
        end
        -- v48: observer / replay mode - the live refresh of the labs
        -- window while it is open. v84.2 (owner order 27.10): the
        -- standalone labs launcher icon is GONE - the ping-group
        -- cluster (labs + RQ observer buttons) replaces it
        if S.tick ~= nil then
            local hasArmy = false
            for _k, _v in S.tick do
                hasArmy = true
                break
            end
            if hasArmy then
                pcall(function() BuildCluster(GetFrame(0)) end)
                -- v49 (owner's decision): observer mode is BUTTON-ONLY -
                -- the window never opens by itself; click to open,
                -- click again to close.
            end
        end
        RefreshLabs()
        return
    end

    -- v22: a released scale slider asked for the full UI rebuild. Runs
    -- OUTSIDE any control event handler - the settings window dies here
    -- safely, then Build() (right below) recreates everything at the
    -- new scale.
    if S.scaleDirty then
        S.scaleDirty = false
        ApplyScale()
    end
    if not S.built then Build() end
    if S.iconBorder ~= nil and not IsDestroyed(S.iconBorder) then
        S.iconBorder:Show()
    end
    if S.panelOpen then
        ShowPanel()
    end
    Refresh()

    -- v48: in player mode the observer launcher is not needed (the
    -- header LABS button replaces it); the labs window, if open, keeps
    -- refreshing the same way
    if S.labsIcon ~= nil and not IsDestroyed(S.labsIcon) then
        S.labsIcon:Hide()
    end
    RefreshLabs()
    RefreshTransfer()

    -- v22: one short FAF sound whenever OUR research completes (a buff
    -- level, a tier or a unit - the sim bumps the same counter; the
    -- panel does not have to be open, it is a notification). The first
    -- seen value only primes the baseline - no sound on game entry.
    local tMe = MyTick()
    if tMe ~= nil and tMe.total ~= nil then
        if S.lastTotal ~= nil and tMe.total > S.lastTotal then
            Snd(CUE_DONE)
        end
        S.lastTotal = tMe.total
    end
end


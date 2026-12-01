-- =====================================================================
-- Research Mode - localization (EN base + RU translation).
--
-- Language is picked automatically from the client: userInit.lua sets
-- the global __language from the profile option "selectedlanguage".
--   'ru*'  -> Russian
--   other  -> English
--   unset  -> Russian (fallback, per mod owner decision 2026-09-25)
--
-- Rule of the mod owner (2026-09-25): all code is English, all
-- player-facing text goes through this file. Keys are plain ASCII.
--
-- FAF import() NOTE (v7.1 panel outage): import() returns the module
-- SANDBOX - the table of module-scope GLOBALS - and DISCARDS the value
-- the chunk returns. A "local M = {} ... return M" pattern therefore
-- exports NOTHING: readers fall through the sandbox metatable to _G
-- and hit the strict-globals guard. Every public helper here MUST be
-- a module-scope global (T, TF..TF4, Lang), never a returned table.
--
-- FA Lua: no % operator, no #, no goto.
-- =====================================================================

local LANG = 'ru'
pcall(function()
    local l = __language
    if type(l) == 'string' and string.len(l) > 0 then
        l = string.lower(string.sub(l, 1, 2))
        if l == 'ru' then
            LANG = 'ru'
        else
            LANG = 'en'
        end
    end
end)
Lang = LANG

-- ---------------------------------------------------------------------
-- String table: key -> { en = '...', ru = '...' }
-- ---------------------------------------------------------------------

local S = {

    -- ---------------- panel chrome ----------------
    sep              = { en = ' · ',                 ru = ' · ' },     -- middle dot
    sec_short        = { en = 's',                   ru = 'с' },
    hk_toggle        = { en = 'Research Mode: show/hide the research panel',
                         ru = 'Research Mode: показать/скрыть панель исследований' },
    hk_buy           = { en = 'Research Mode: buy upgrade of slot %s',
                         ru = 'Research Mode: купить улучшение слота %s' },
    hk_cancel        = { en = 'Research Mode: cancel upgrade of slot %s',
                         ru = 'Research Mode: отменить улучшение слота %s' },
    hk_prev          = { en = 'Research Mode: panel page left',
                         ru = 'Research Mode: страница панели влево' },
    hk_next          = { en = 'Research Mode: panel page right',
                         ru = 'Research Mode: страница панели вправо' },

    panel_title      = { en = 'RESEARCH',            ru = 'ИССЛЕДОВАНИЯ' },
    page_buffs       = { en = 'UPGRADES',            ru = 'БАФФЫ' },
    page_tiers       = { en = 'TIERS',               ru = 'ТИРЫ' },
    page_units       = { en = 'UNITS',               ru = 'ЮНИТЫ' },
    page_econ        = { en = 'ECONOMY',            ru = 'ЭКОНОМИКА' },

    -- economy page: research spending sliders
    econ_title       = { en = 'RESEARCH SPENDING',  ru = 'РАСХОД НА ИССЛЕДОВАНИЯ' },
    econ_hint        = { en = 'How much of your income goes to research (0-100%). Click or drag the bars.',
                         ru = 'Какая часть дохода уходит на исследования (0-100%). Кликни или потяни ползунок.' },
    econ_mass        = { en = 'MASS',               ru = 'МАССА' },
    econ_energy      = { en = 'ENERGY',             ru = 'ЭНЕРГИЯ' },

    buffs_title      = { en = 'UPGRADES',            ru = 'УЛУЧШЕНИЯ' },
    units_title      = { en = 'UNIT RESEARCH',       ru = 'ИССЛЕДОВАНИЕ ЮНИТОВ' },

    hint_line        = { en = 'LMB - research · RMB - cancel · INSTANT - finish for x1.25',
                         ru = 'ЛКМ - исследовать · ПКМ - отмена · МГНОВЕННО - завершить за x1.25' },

    -- v21 icon-only buffs page: hint under the title + hover tooltip
    buff_hint        = { en = 'LMB - research · Shift+LMB x5 · Ctrl+Shift+LMB x50 · Ctrl+LMB - pick amount · RMB - cancel (Shift / Ctrl+Shift - x5 / x50) · RESET - button under the card · INSTANT - in the QUEUES window',
                         ru = 'ЛКМ - исследовать · Shift+ЛКМ x5 · Ctrl+Shift+ЛКМ x50 · Ctrl+ЛКМ - выбрать количество · ПКМ - отмена (Shift / Ctrl+Shift - x5 / x50) · СБРОС - кнопка под карточкой · МГНОВЕННО - в окне ОЧЕРЕДИ' },
    reset_one        = { en = 'RESET', ru = 'СБРОС' },
    reset_one_tip    = { en = 'Reset THIS upgrade only: queued copies refund 100%, finished levels 80%.',
                         ru = 'Обнулить только этот баф: очередь вернётся на 100%, изученные уровни на 80%.' },
    ord_title        = { en = 'ORDER RESEARCH', ru = 'ЗАКАЗ ИССЛЕДОВАНИЯ' },
    ord_hint         = { en = 'Slider or type a number 1-50, then press ORDER.',
                         ru = 'Ползунок или число 1-50, затем ЗАКАЗАТЬ.' },
    ord_ok           = { en = 'ORDER', ru = 'ЗАКАЗАТЬ' },
    tt_buff_level    = { en = 'Level: %s',                ru = 'Уровень: %s' },
    tt_buff_level_q  = { en = 'Level: %s · in queue: %s', ru = 'Уровень: %s · в очереди: %s' },
    tt_buff_per      = { en = 'Per level:',               ru = 'Даёт за уровень:' },
    tt_buff_total    = { en = 'Already gained (lv.%s): %s', ru = 'Уже усилено (ур.%s): %s' },
    tt_buff_price    = { en = 'Next level price:',        ru = 'Цена следующего уровня:' },

    -- v21 launcher tooltips: flask guide (beginner) + RP badge
    ltt_title        = { en = 'Research Mode',            ru = 'Режим исследований' },
    ltt_f1           = { en = 'Click the flask to open the research panel; drag it anywhere.',
                         ru = 'Клик по колбе открывает панель исследований; перетаскивается куда угодно.' },
    ltt_f2           = { en = 'UPGRADES - permanent army-wide bonuses, most without a level cap.',
                         ru = 'БАФФЫ - постоянные усиления всей армии, у большинства нет предела уровней.' },
    ltt_f3           = { en = 'TIERS - tech levels T2/T3: without them factory upgrades, ACU engineering and T3 units stay locked.',
                         ru = 'ТИРЫ - тех. уровни Т2/Т3: без них закрыты апгрейды заводов, инженерка БМК и Т3-юниты.' },
    ltt_f4           = { en = 'UNITS - one-by-one unlocks of the units added by mods.',
                         ru = 'ЮНИТЫ - постепенная разблокировка юнитов, добавленных модами.' },
    ltt_f5           = { en = 'LMB - research · Shift+LMB - five levels at once · Ctrl+Shift+LMB - fifty · Ctrl+LMB - pick the amount · RMB - cancel one (Shift / Ctrl+Shift - x5 / x50).',
                         ru = 'ЛКМ - исследовать · Shift+ЛКМ - сразу пять уровней · Ctrl+Shift+ЛКМ - пятьдесят · Ctrl+ЛКМ - выбрать количество · ПКМ - отменить одну (Shift / Ctrl+Shift - x5 / x50).' },
    ltt_f6           = { en = 'Research speed scales with your BUILD POWER (engineers, factories, ACU).',
                         ru = 'Скорость исследований растёт от СТРОЙМОЩНОСТИ (инженеры, заводы, БМК).' },
    ltt_f7           = { en = 'Up to ten DIFFERENT upgrades run at once; copies of one upgrade queue up strictly in order.',
                         ru = 'До десяти РАЗНЫХ бафов идут одновременно; копии одного бафа - строго по очереди.' },
    ltt_f8           = { en = 'Queues, the per-entry pause and INSTANT (finish for x1.25) live in the QUEUES window.',
                         ru = 'Очереди, пауза каждой записи и МГНОВЕННО (завершить за x1.25) - в окне ОЧЕРЕДИ.' },
    ltt_f9           = { en = 'The upgrades RESET refunds 80% of the paid price.',
                         ru = 'СБРОС БАФФОВ возвращает 80% уплаченной цены.' },
    -- v24 additions to the flask guide (owner order 2026-10-01)
    ltt_f10          = { en = 'The GEAR in the panel header opens the panel settings: icon size and font size sliders (applied at once, remembered).',
                         ru = 'ШЕСТЕРЁНКА в шапке панели открывает настройки: ползунки размера иконок и шрифта (применяются сразу, запоминаются).' },
    ltt_f11          = { en = 'Hotkeys: Ctrl+Alt+R - panel · Alt+1..8 - buy slot · Shift+Alt+1..8 - cancel slot · Alt+9 / Alt+0 - page left / right.',
                         ru = 'Горячие клавиши: Ctrl+Alt+R - панель · Alt+1..8 - купить слот · Shift+Alt+1..8 - отменить слот · Alt+9 / Alt+0 - страница влево / вправо.' },
    -- v60 (owner order 2026-10-09, queue task): transfer info in the
    -- flask guide
    ltt_f12          = { en = 'The GIVE RP button in the panel header opens a one-time transfer of a share of your RP to an ally.',
                         ru = 'Кнопка ПЕРЕДАТЬ РП в шапке панели открывает разовую передачу доли ваших РП союзнику.' },
    ltt_rp_title     = { en = 'Research Points (RP)',     ru = 'Очки исследований (РП)' },
    ltt_r1           = { en = 'RP is the research currency: upgrades, tiers and units all cost RP.',
                         ru = 'РП - валюта исследований: бафы, тиры и юниты стоят РП.' },
    ltt_r2           = { en = 'Income: %s% of your mass income turns into RP every tick.',
                         ru = 'Доход: %s% от добываемой массы превращается в РП каждый тик.' },
    ltt_r3           = { en = 'Kills: %s% of the mass of units you destroy becomes RP.',
                         ru = 'Убийства: %s% от массы уничтоженных вами юнитов становится РП.' },
    ltt_r4           = { en = 'The balance and income per second are shown in the panel header and on this badge.',
                         ru = 'Баланс и доход в секунду видны в шапке панели и на этой полосе.' },
    ltt_bank_title   = { en = 'Kill bank',                ru = 'Банк убийств' },
    ltt_b1           = { en = 'Resource mode: research costs mass + energy, drained while it runs.',
                         ru = 'Режим ресурсов: исследования стоят масса + энергия, списание идёт по ходу.' },
    ltt_b2           = { en = 'Kills: %s% of the mass of destroyed units goes into the BANK.',
                         ru = 'Убийства: %s% массы уничтоженных юнитов идёт в БАНК.' },
    ltt_b3           = { en = 'The bank is spent first: mass directly, energy through a 1:%s conversion.',
                         ru = 'Банк тратится первым: масса напрямую, энергия через конвертацию 1:%s.' },
    ltt_b4           = { en = 'INSTANT needs the whole remainder covered by bank + storage.',
                         ru = 'МГНОВЕННО требует покрытия всего остатка банком + хранилищем.' },

    -- unit tooltip (dark SC2-style panel on card hover)
    tt_hp            = { en = 'Health: %s',            ru = 'Прочность: %s' },
    tt_dps           = { en = 'Damage/s: %s',          ru = 'Урон/с: %s' },
    tt_speed         = { en = 'Speed: %s',             ru = 'Скорость: %s' },
    -- v42 unit stat block (owner order 2026-10-02 evening)
    tt_none          = { en = '-',                     ru = '—' },
    tt_shield        = { en = 'Shield: %s',            ru = 'Щит: %s' },
    tt_wpn           = { en = '%s: dmg %s · rng %s · rof %s/s',
                         ru = '%s: урон %s · дальность %s · скорострельность %s/с' },
    tt_death         = { en = 'Death damage: %s (dmg / radius)',
                         ru = 'Урон при смерти: %s (урон / радиус)' },
    tt_cost          = { en = 'Build cost: %s mass + %s energy',
                         ru = 'Стоимость: %s массы + %s энергии' },
    tt_bt            = { en = 'Build time: %s',        ru = 'Время постройки: %s' },
    tt_price_rp      = { en = 'Research: %s RP',       ru = 'Исследование: %s РП' },
    tt_price_res     = { en = 'Research: %s mass + %s energy',
                         ru = 'Исследование: %s массы + %s энергии' },
    tt_price_res_energy = { en = 'Research: %s energy', ru = 'Исследование: %s энергии' },
    tt_time          = { en = 'Time: %ss (build power speeds up)',
                         ru = 'Время: %sс (ускоряется строймощью)' },
    tt_builtby       = { en = 'Built by: %s',            ru = 'Строят: %s' },
    bb_factory       = { en = 'factory T%s',             ru = 'завод Т%s' },
    bb_engineer      = { en = 'engineer T%s',            ru = 'инженер Т%s' },
    bb_commander     = { en = 'ACU T%s',                 ru = 'БМК Т%s' },
    bb_commander_base= { en = 'ACU',                     ru = 'БМК' },
    bb_gate          = { en = 'quantum gate',            ru = 'квантовые врата' },
    hint_head        = { en = 'LMB - buy · RMB - cancel · %s - panel',
                         ru = 'ЛКМ - купить · ПКМ - отмена · %s - панель' },
    hint_nokey       = { en = 'panel key not bound (F1)',
                         ru = 'клавиша панели не назначена (F1)' },
    leg_buy          = { en = 'buy',                    ru = 'купить' },
    leg_cancel       = { en = 'cancel',                 ru = 'отмена' },
    leg_page         = { en = 'page',                   ru = 'страница' },

    pause            = { en = 'PAUSE',               ru = 'ПАУЗА' },
    resume           = { en = 'RESUME',               ru = 'ПУСК' },
    pause_all        = { en = 'PAUSE ALL',           ru = 'ПАУЗА ВСЕГО' },
    resume_all       = { en = 'RESUME ALL',          ru = 'ПУСК ВСЕГО' },
    instant          = { en = 'INSTANT',             ru = 'МГНОВЕННО' },

    reset_btn        = { en = 'RESET UPGRADES (80%)',ru = 'СБРОС БАФФОВ (80%)' },
    reset_confirm    = { en = 'SURE? CLICK AGAIN',   ru = 'ТОЧНО? ЛКМ ЕЩЁ РАЗ' },

    bar_empty_buff   = { en = 'Upgrades: queue is empty',
                         ru = 'Баффы: очередь пуста' },
    bar_empty_tier   = { en = 'Tier: not researched',
                         ru = 'Тир: не исследуется' },
    bar_empty_unit   = { en = 'Units: queue is empty',
                         ru = 'Юниты: очередь пуста' },
    bar_tier         = { en = 'Tech tier %s',        ru = 'Тех. уровень %s' },
    bar_more         = { en = ' · %s more in queue',  ru = ' · в очереди ещё %s' },
    paid_of          = { en = 'Paid %s of %s',        ru = 'Оплачено %s из %s' },
    time_left        = { en = '%ss left',             ru = 'осталось %sс' },
    no_rp            = { en = ' · NO RP',             ru = ' · НЕТ РП' },
    no_res           = { en = ' · NO RESOURCES',      ru = ' · НЕТ РЕСУРСОВ' },
    paused_mark      = { en = ' · PAUSED',            ru = ' · ПАУЗА' },

    level_short      = { en = 'lv.%s',                ru = 'ур.%s' },
    maxed            = { en = 'MAX LEVEL',            ru = 'МАКСИМАЛЬНЫЙ УРОВЕНЬ' },
    next_level       = { en = 'lv.%s: %s',            ru = 'ур.%s: %s' },
    build_time       = { en = 'time %ss',             ru = 'время %sс' },
    tier_time        = { en = 'time %ss (never accelerated)',
                         ru = 'время %sс (не ускоряется)' },

    -- queue expander (footer tab + v20 side window)
    expander         = { en = 'QUEUES (%s) ',         ru = 'РАСШИРЕНИЕ (%s) ' },
    expander_closed  = { en = '\25',                  ru = '\25' },   -- down arrow
    expander_open    = { en = '\24',                  ru = '\24' },   -- up arrow
    exp_title        = { en = 'QUEUES',               ru = 'ОЧЕРЕДИ' },
    exp_close        = { en = 'X',                    ru = 'X' },

    -- v22 settings window (the gear in the panel header)
    set_title        = { en = 'PANEL SETTINGS',       ru = 'НАСТРОЙКИ ПАНЕЛИ' },
    set_cell         = { en = 'Cell size',            ru = 'Размер ячеек' },
    set_font         = { en = 'Font size',            ru = 'Размер шрифта' },
    set_hint         = { en = 'Sliders apply at once and are remembered',
                         ru = 'Ползунки применяются сразу и запоминаются' },
    q_pause          = { en = 'II',                   ru = 'II' },
    q_resume         = { en = '>>',                   ru = '>>' },
    q_sec_buffs      = { en = 'Upgrades',             ru = 'Баффы' },
    q_sec_tiers      = { en = 'Tiers',                ru = 'Тиры' },
    q_sec_units      = { en = 'Units',                ru = 'Юниты' },
    q_waiting        = { en = 'waiting',              ru = 'ждёт' },
    q_active         = { en = 'researching',          ru = 'исследуется' },
    q_cancel         = { en = 'X',                    ru = 'X' },
    q_empty          = { en = 'empty',                ru = 'пусто' },

    -- research statuses
    st_researching   = { en = 'RESEARCHING',          ru = 'ИССЛЕДУЕТСЯ' },
    st_stalled       = { en = 'NO RP',                ru = 'НЕТ РП' },
    st_stalled_res   = { en = 'NO RESOURCES',         ru = 'НЕТ РЕСУРСОВ' },
    st_in_queue      = { en = 'QUEUED',               ru = 'В ОЧЕРЕДИ' },
    st_wait_start    = { en = 'waiting to start',     ru = 'ждёт начала исследования' },
    st_pay_as_you_go = { en = 'Paid while researching',
                         ru = 'Оплата идёт по ходу исследования' },
    st_open          = { en = 'UNLOCKED',             ru = 'ОТКРЫТ' },
    st_need_t2       = { en = 'T2 FIRST',             ru = 'СНАЧАЛА Т2' },
    st_need_t2_d     = { en = 'Unlock tier 2 first',  ru = 'Сначала откройте второй уровень' },
    st_need_t3       = { en = 'T3 FIRST',             ru = 'СНАЧАЛА Т3' },
    st_need_t3_d     = { en = 'Unlock tier 3 first',  ru = 'Сначала откройте третий уровень' },
    st_done          = { en = 'RESEARCHED',           ru = 'ИЗУЧЕНО' },
    st_off_lobby     = { en = 'DISABLED IN LOBBY',    ru = 'ОТКЛЮЧЕНО В ЛОББИ' },
    st_off_lobby_d   = { en = 'Disabled by a lobby option',
                         ru = 'Выключено опцией лобби' },
    st_foreign       = { en = 'OTHER FACTION',         ru = 'ДРУГАЯ ФРАКЦИЯ' },
    st_foreign_d     = { en = 'Not buildable by your faction',
                         ru = 'Ваши заводы не могут строить этот юнит' },
    st_need_tier     = { en = 'NEEDS T%s',            ru = 'НУЖЕН Т%s' },
    st_tier_open     = { en = 'Tech tier is unlocked',
                         ru = 'Технологический уровень открыт' },
    st_tier_off      = { en = 'Tier research is disabled',
                         ru = 'Исследование тиров выключено' },

    -- economy / prices
    rp_unit          = { en = 'RP',                   ru = 'РП' },
    mass_unit        = { en = 'M',                    ru = 'массы' },
    energy_unit      = { en = 'E',                    ru = 'эн' },
    -- v27 currency split (buffs = mass only, units = energy only,
    -- tiers = both): single-currency formats for the price / paid /
    -- instant labels
    price_res        = { en = '%s M + %s E',          ru = '%s массы + %s энергии' },
    price_res_mass   = { en = '%s M',                 ru = '%s массы' },
    price_res_energy = { en = '%s E',                 ru = '%s энергии' },
    pay_res          = { en = 'Mass %s/%s · E %s/%s', ru = 'Масса %s/%s · Э %s/%s' },
    pay_res_mass     = { en = 'Mass %s/%s',           ru = 'Масса %s/%s' },
    pay_res_energy   = { en = 'E %s/%s',              ru = 'Энергия %s/%s' },
    inst_res         = { en = 'INSTANT %s M + %s E',  ru = 'МГНОВЕННО %sм + %sэ' },
    inst_res_mass    = { en = 'INSTANT %s M',         ru = 'МГНОВЕННО %sм' },
    inst_res_energy  = { en = 'INSTANT %s E',         ru = 'МГНОВЕННО %sэ' },
    bar_units        = { en = 'Units: %s running · avg %s%',
                         ru = 'Юниты: %s идёт · ср %s%' },
    kill_line        = { en = 'Mass destroyed: %s · +%s %s from kills',
                         ru = 'Уничтожено массы: %s · +%s %s с убийств' },
    kill_cur_rp      = { en = 'RP',                   ru = 'РП' },
    kill_cur_bank    = { en = 'to bank',              ru = 'в банк' },
    bank_head        = { en = 'KILL BANK',            ru = 'БАНК УБИЙСТВ' },
    rp_head          = { en = 'RP %s',                ru = 'РП %s' },
    rate_head        = { en = '+%s/s',                ru = '+%s/с' },
    net_head         = { en = 'net %s/s',             ru = 'чист. %s/с' },
    bp_head          = { en = 'BP %s (x%s)',          ru = 'БП %s (x%s)' },

    -- filters (units page)
    f_all            = { en = 'ALL',                  ru = 'ВСЕ' },
    f_expland        = { en = 'GROUND EXPERIMENTALS', ru = 'Наземные эксперименталы' },
    f_expair         = { en = 'AIR EXPERIMENTALS',    ru = 'Воздушные эксперименталы' },
    f_expnavy        = { en = 'NAVAL EXPERIMENTALS',  ru = 'Морские эксперименталы' },
    f_expstruct      = { en = 'STATIC EXPERIMENTALS', ru = 'Стационарные эксперименталы' },
    f_mini           = { en = 'MINI-EXPS',            ru = 'МИНИ-ЭКСПЫ' },
    f_econ           = { en = 'ECONOMY',              ru = 'ЭКОНОМИКА' },
    f_def            = { en = 'DEFENSE',              ru = 'ОБОРОНА' },
    f_sup            = { en = 'SUPPORT',              ru = 'ПОДДЕРЖКА' },
    f_base           = { en = 'BUILDINGS',            ru = 'ЗДАНИЯ' },
    f_land           = { en = 'LAND',                 ru = 'ЗЕМЛЯ' },
    f_air            = { en = 'AIR',                  ru = 'ВОЗДУХ' },
    f_navy           = { en = 'NAVY',                 ru = 'МОРЕ' },
    f_uef            = { en = 'UEF',                  ru = 'УЕФ' },
    f_cybran         = { en = 'CYBRAN',               ru = 'КИБ' },
    f_aeon           = { en = 'AEON',                 ru = 'ЭОН' },
    f_sera           = { en = 'SERAPHIM',             ru = 'СЕРА' },
    researched_count = { en = 'Researched %s of %s',  ru = 'Изучено %s из %s' },
    nothing_found    = { en = 'nothing found',        ru = 'ничего не найдено' },
    scroll_all       = { en = 'all visible',          ru = 'всё видно' },
    scroll_pct       = { en = 'scroll %s%',           ru = 'прокрутка %s%' },
    range_of         = { en = '%s-%s of %s',          ru = '%s-%s из %s' },

    -- ---------------- classes ----------------
    cls_LAND         = { en = 'Land forces',         ru = 'Наземные войска' },
    cls_AIR          = { en = 'Air forces',          ru = 'Авиация' },
    cls_NAVY         = { en = 'Naval forces',        ru = 'Флот' },
    cls_BASE         = { en = 'Buildings and defense',ru = 'Здания и оборона' },
    cls_ACU          = { en = 'Commander (ACU)',      ru = 'Командир (БМК)' },
    cls_ECON         = { en = 'Economy',              ru = 'Экономика' },
    cls_INTEL        = { en = 'Recon and sensors',    ru = 'Разведка и сенсоры' },
    cls_SPEC         = { en = 'Special',              ru = 'Специальные' },
    cls_TIER         = { en = 'Tech tiers',           ru = 'Технологические уровни' },
    cls_UNIT         = { en = 'Unit research',        ru = 'Исследование юнитов' },

    -- ---------------- research names / descriptions ----------------
    -- domain buffs (split back per domain, owner order 2026-09-25)
    res_land_dmg_name = { en = 'Attack (land)',       ru = 'Атака (наземные)' },
    res_land_dmg_desc = { en = '+10% damage and range per level for land units',
                          ru = '+10% урона и дальности за уровень наземной технике' },
    res_land_hp_name  = { en = 'Defense (land)',      ru = 'Защита (наземные)' },
    res_land_hp_desc  = { en = '+10% health and +2..30 HP/s regen per level by tech tier for land units',
                          ru = '+10% здоровья и +2..30 HP/с регена за уровень (по тиру) наземной технике' },
    res_land_rof_name = { en = 'Mobility (land)',     ru = 'Мобильность (наземные)' },
    res_land_rof_desc = { en = '+10% rate of fire and +5% speed per level for land units',
                          ru = '+10% скорострельности и +5% скорости за уровень наземной технике' },

    res_air_dmg_name  = { en = 'Attack (air)',        ru = 'Атака (авиация)' },
    res_air_dmg_desc  = { en = '+10% damage and range per level for aircraft',
                          ru = '+10% урона и дальности за уровень авиации' },
    res_air_hp_name   = { en = 'Defense (air)',       ru = 'Защита (авиация)' },
    res_air_hp_desc   = { en = '+10% health and +2..30 HP/s regen per level by tech tier for aircraft',
                          ru = '+10% здоровья и +2..30 HP/с регена за уровень (по тиру) авиации' },
    res_air_rof_name  = { en = 'Mobility (air)',      ru = 'Мобильность (авиация)' },
    res_air_rof_desc  = { en = '+10% rate of fire and +5% speed per level for aircraft',
                          ru = '+10% скорострельности и +5% скорости за уровень авиации' },

    res_navy_dmg_name = { en = 'Attack (navy)',       ru = 'Атака (флот)' },
    res_navy_dmg_desc = { en = '+10% damage and range per level for the navy',
                          ru = '+10% урона и дальности за уровень флоту' },
    res_navy_hp_name  = { en = 'Defense (navy)',      ru = 'Защита (флот)' },
    res_navy_hp_desc  = { en = '+10% health and +2..30 HP/s regen per level by tech tier for the navy',
                          ru = '+10% здоровья и +2..30 HP/с регена за уровень (по тиру) флоту' },
    res_navy_rof_name = { en = 'Mobility (navy)',     ru = 'Мобильность (флот)' },
    res_navy_rof_desc = { en = '+10% rate of fire and +5% speed per level for the navy',
                          ru = '+10% скорострельности и +5% скорости за уровень флоту' },

    -- veterancy (kept separate per domain, owner decision 2026-09-25)
    res_land_vet_name = { en = 'Land veterancy',      ru = 'Ветеранство (земля)' },
    res_land_vet_desc = { en = '+1 veteran level to all land units',
                          ru = '+1 уровень ветеранства всей наземной технике' },
    res_air_vet_name  = { en = 'Air veterancy',       ru = 'Ветеранство (авиация)' },
    res_air_vet_desc  = { en = '+1 veteran level to all aircraft',
                          ru = '+1 уровень ветеранства всей авиации' },
    res_navy_vet_name = { en = 'Naval veterancy',     ru = 'Ветеранство (флот)' },
    res_navy_vet_desc = { en = '+1 veteran level to the whole navy',
                          ru = '+1 уровень ветеранства всему флоту' },

    -- base
    res_base_dmg_name = { en = 'Damage',              ru = 'Урон' },
    res_base_dmg_desc = { en = '+10% damage per level', ru = '+10% урона за уровень' },
    res_base_rof_name = { en = 'Rate of fire',        ru = 'Скорострельность' },
    res_base_rof_desc = { en = '+10% rate of fire per level', ru = '+10% скорострельности за уровень' },
    res_base_rng_name = { en = 'Range',               ru = 'Дальность' },
    res_base_rng_desc = { en = '+10% weapon range per level', ru = '+10% дальности за уровень' },
    res_base_hp_name  = { en = 'Armor',               ru = 'Броня' },
    res_base_hp_desc  = { en = '+10% health and +2..30 HP/s regen per level by tech tier',
                          ru = '+10% здоровья и +2..30 HP/с регена за уровень (по тиру)' },
    res_base_vet_name = { en = 'Veterancy',           ru = 'Ветеранство' },
    res_base_vet_desc = { en = '+1 veteran level to all buildings', ru = '+1 уровень вет. всем зданиям' },

    -- ACU
    res_acu_dmg_name  = { en = 'Damage',              ru = 'Урон' },
    res_acu_dmg_desc  = { en = '+10% damage per level', ru = '+10% урона за уровень' },
    res_acu_rof_name  = { en = 'Rate of fire',        ru = 'Скорострельность' },
    res_acu_rof_desc  = { en = '+10% rate of fire per level', ru = '+10% скорострельности за уровень' },
    res_acu_rng_name  = { en = 'Range',               ru = 'Дальность' },
    res_acu_rng_desc  = { en = '+10% weapon range per level', ru = '+10% дальности за уровень' },
    res_acu_hp_name   = { en = 'Armor',               ru = 'Броня' },
    res_acu_hp_desc   = { en = '+10% health and +8 HP/s regen per level',
                          ru = '+10% здоровья и +8 HP/с регена за уровень' },
    res_acu_spd_name  = { en = 'Speed',               ru = 'Скорость' },
    res_acu_spd_desc  = { en = '+5% speed per level', ru = '+5% скорости за уровень' },
    res_acu_bp_name   = { en = 'Build power',         ru = 'Мощность стр-ва' },
    res_acu_bp_desc   = { en = '+10% build power per level', ru = '+10% БП за уровень' },
    res_acu_vet_name  = { en = 'Veterancy',           ru = 'Ветеранство' },
    res_acu_vet_desc  = { en = '+1 veteran level to the commander', ru = '+1 уровень вет. командиру' },

    -- econ
    -- [RMPctX2]/[RMFlatScale] (owner order 2026-10-21): percentage
    -- extraction base doubled (price x2 matched); the flat extractor
    -- yield now scales with the lobby buff multiplier like every other
    -- econ effect.
    res_econ_mass_name  = { en = 'Mass extraction',   ru = 'Добыча массы' },
    res_econ_mass_desc  = { en = '+20% mass income per level', ru = '+20% добычи за уровень' },
    res_econ_energy_name= { en = 'Energy generation', ru = 'Выработка энергии' },
    res_econ_energy_desc= { en = '+10% energy per level', ru = '+10% энергии за уровень' },
    res_econ_massrate_name = { en = 'Extractor yield (flat)', ru = 'Добыча мексов (фикс)' },
    -- v69 (bug 1 fix): the yield scales with the lobby buff power
    -- ([RMFlatScale] repealed the x1 immunity) - say so, no hard numbers
    res_econ_massrate_desc = { en = '+0.25 mass/s to each of YOUR extractors per level, MULTIPLIED by the lobby buff power, unlimited levels; stacks with the percentage extraction',
                              ru = '+0,25 массы/с каждому СВОЕМУ мексу за уровень (умножается на силу бафов из лобби), уровней без ограничения; складывается с процентной добычей' },
    res_econ_bp_name    = { en = 'Build power (all)', ru = 'БП всех юнитов' },
    res_econ_bp_desc    = { en = '+10% build power per level', ru = '+10% БП за уровень' },

    -- intel (v27, owner order 2026-10-01)
    res_intel_optics_name = { en = 'Optics',          ru = 'Оптика' },
    res_intel_optics_desc = { en = '+8% vision radius per level for ALL your units',
                              ru = '+8% обзора за уровень всей своей технике' },
    res_intel_radar_name  = { en = 'Radar network',   ru = 'Радарная сеть' },
    res_intel_radar_desc  = { en = '+10% radar radius per level (only units that carry a radar)',
                              ru = '+10% радара за уровень (только юниты с радаром)' },

    -- spec (regen is merged into troops Defense since v7)
    res_spec_shield_name      = { en = 'Shield strength', ru = 'Мощь щитов' },
    res_spec_shield_desc      = { en = '+10% shield health and regen per level',
                                  ru = '+10% прочности и регена щитов' },
    res_spec_shield_regen_name= { en = 'Shield regen',   ru = 'Реген щитов' },
    res_spec_shield_regen_desc= { en = '+10% shield regeneration per level',
                                  ru = '+10% восстановления щитов' },
    res_spec_shield_size_name = { en = 'Shield radius',  ru = 'Радиус щитов' },
    res_spec_shield_size_desc = { en = '+5% shield radius per level', ru = '+5% радиуса щитов' },
    res_spec_unit_cost_name   = { en = 'Unit discount',  ru = 'Скидка на юнитов' },
    res_spec_unit_cost_desc   = { en = '-5% unit cost per level', ru = '-5% цены юнитов за уровень' },
    res_spec_base_cost_name   = { en = 'Building discount', ru = 'Скидка на здания' },
    res_spec_base_cost_desc   = { en = '-5% building cost per level', ru = '-5% цены зданий за уровень' },

    -- v56 transfer window (owner order 2026-10-07, queue task 3)
    tr_title     = { en = 'Transfer research points', ru = 'Передача РП союзнику' },
    tr_hint      = { en = 'One-shot: the chosen percent of your balance goes to the ally at once',
                     ru = 'Разовая передача: выбранный процент вашего запаса сразу уходит союзнику' },
    tr_none      = { en = 'No allies to transfer to', ru = 'Союзников для передачи нет' },
    tr_btn       = { en = 'Give', ru = 'Передать' },
    tr_you       = { en = 'Your balance', ru = 'Ваш запас' },
    tr_ally      = { en = 'has', ru = 'в наличии' },
    tr_cur_rp    = { en = 'RP', ru = 'РП' },
    tr_cur_mass  = { en = 'mass', ru = 'массы' },
    -- v60 (owner order 2026-10-09, queue task): the header button said
    -- just "RP" - now it says what it does
    tr_head_btn  = { en = 'GIVE RP', ru = 'ПЕРЕДАТЬ РП' },

    -- v69 templates window (owner order 22.10 evening, queue task 16)
    tpl_head_btn = { en = 'TEMPLATES',  ru = 'ШАБЛОНЫ' },
    tpl_title    = { en = 'Research templates', ru = 'Шаблоны исследований' },
    tpl_presets  = { en = 'Presets',     ru = 'Пресеты' },
    tpl_own      = { en = 'Own (%s)',    ru = 'Свои (%s)' },
    tpl_new      = { en = 'New template', ru = 'Новый шаблон' },
    tpl_add      = { en = 'Add a research:', ru = 'Добавить исследование:' },
    tpl_run      = { en = 'START QUEUE', ru = 'ЗАПУСТИТЬ ОЧЕРЕДЬ' },
    tpl_save     = { en = 'SAVE',        ru = 'СОХРАНИТЬ' },
    tpl_clear    = { en = 'Clear',       ru = 'Очистить' },
    tpl_unmark   = { en = 'Clear marks', ru = 'Снять подсветку' },
    tpl_unmarked = { en = 'Highlights cleared', ru = 'Подсветка снята' },
    tpl_saved    = { en = 'Saved to slot %s', ru = 'Сохранено в слот %s' },
    tpl_ran      = { en = 'Queued: %s levels total', ru = 'В очереди: уровней всего — %s' },
    tpl_empty_list = { en = 'The template is empty', ru = 'Шаблон пуст' },
    tpl_slot     = { en = 'Slot %s',     ru = 'Слот %s' },
    tpl_total    = { en = 'Steps/levels: %s', ru = 'Шагов/уровней: %s' },
    -- v71: SHORT class chips for the templates picker (the full cls_*
    -- names overflow a chip and layer over the neighbours)
    -- v81.1 fix (owner: «что это за технические термины?»): the picker
    -- chips build keys as 'tpl_c_' .. TPL.PICK[i] - UPPERCASE. The v71
    -- entries were lowercase, T() missed and printed the raw key.
    tpl_c_LAND   = { en = 'Land',    ru = 'Земля' },
    tpl_c_AIR    = { en = 'Air',     ru = 'Воздух' },
    tpl_c_NAVY   = { en = 'Navy',    ru = 'Море' },
    tpl_c_BASE   = { en = 'Build.',  ru = 'Здания' },
    tpl_c_ACU    = { en = 'ACU',     ru = 'БМК' },
    tpl_c_ECON   = { en = 'Eco',     ru = 'Эко' },
    tpl_c_INTEL  = { en = 'Intel',   ru = 'Разведка' },
    tpl_c_SPEC   = { en = 'Spec',    ru = 'Спец' },
    tpl_c_TIER   = { en = 'TIER',    ru = 'ТИР' },
    tpl_t2       = { en = 'T2',          ru = 'Т2' },
    tpl_t3       = { en = 'T3',          ru = 'Т3' },
    tpl_p_assault = { en = 'Land assault', ru = 'Наземный штурм' },
    tpl_p_tech   = { en = 'Tech rush',   ru = 'Рывок технологий' },
    tpl_p_econ   = { en = 'Economy',     ru = 'Экономика' },
    tpl_p_turtle = { en = 'Fortify',     ru = 'Оборона' },
    tpl_p_air    = { en = 'Air wing',    ru = 'Авиакрыло' },
    tpl_p_navy   = { en = 'Navy',        ru = 'Флот' },

    -- v74: the ABILITY / SUPPORT sections (names; full mechanics in
    -- docs/support_abilities_concept.md)
    page_abilities = { en = 'ABILITIES', ru = 'СПОСОБНОСТИ' },
    page_support   = { en = 'SUPPORT',   ru = 'ПОДДЕРЖКА' },
    ab_ab_title  = { en = 'Abilities (passive)', ru = 'Способности (пассивные)' },
    ab_ab_hint   = { en = 'Auras of veterans, vampirism, crits - buy levels, they work on their own',
                     ru = 'Ауры ветеранам, вампиризм, криты - покупайте уровни, работают сами' },
    ab_sup_title = { en = 'Command support (active)', ru = 'Поддержка командования (активные)' },
    ab_sup_hint  = { en = 'FIRE - LMB picks a target on the map, RMB cancels; only in your vision',
                     ru = 'ПРИМЕНИТЬ - ЛКМ ставит цель на карте, ПКМ отмена; только по видимой местности' },
    ab_fire   = { en = 'FIRE',      ru = 'ПРИМЕНИТЬ' },
    ab_buy    = { en = 'BUY',       ru = 'КУПИТЬ' },
    ab_cd     = { en = '%ss',       ru = '%sс' },
    ab_lvl    = { en = 'lv.%s',     ru = 'ур.%s' },
    ab_lvl_max = { en = 'lv.%s/%s', ru = 'ур.%s/%s' },
    ab_maxed  = { en = 'MAX',       ru = 'МАКС' },
    ab_err_not_researched  = { en = 'Not researched', ru = 'Не изучено' },
    ab_err_cooldown        = { en = 'Recharging', ru = 'Перезарядка' },
    ab_err_tier            = { en = 'Requires a higher tier', ru = 'Нужен выше тир' },
    ab_err_no_vision       = { en = 'No vision of the target area', ru = 'Нет обзора в точке цели' },
    ab_err_no_target       = { en = 'Pick a target', ru = 'Укажите цель' },
    ab_err_emp_no_shields  = { en = 'No enemy shields in range', ru = 'Нет щитов врага в радиусе' },
    ab_err_summon_no_units = { en = 'Nothing to summon (wrong terrain?)', ru = 'Нечего призывать (не тот рельеф?)' },
    ab_err_merc_none       = { en = 'No mod units in this match', ru = 'В матче нет модовых юнитов' },
    ab_err_tmd_none        = { en = 'No anti-missile blueprint', ru = 'Нет блюпринта ПРО' },
    ab_err_error           = { en = 'Ability failed (see log)', ru = 'Сбой способности (см. лог)' },
    ab_err_unknown         = { en = 'Unknown ability', ru = 'Неизвестная способность' },

    -- auras (31-40)
    res_ab_aur_regen_name  = { en = 'Aura: regeneration', ru = 'Аура: регенерация' },
    res_ab_aur_rage_name   = { en = 'Aura: rage', ru = 'Аура: ярость' },
    res_ab_aur_speed_name  = { en = 'Aura: speed', ru = 'Аура: скорость' },
    res_ab_aur_rof_name    = { en = 'Aura: rate of fire', ru = 'Аура: скорострельность' },
    res_ab_aur_vision_name = { en = 'Aura: vision', ru = 'Аура: обзор' },
    res_ab_aur_shield_name = { en = 'Aura: durability', ru = 'Аура: живучесть' },
    res_ab_aur_build_name  = { en = 'Aura: build rate', ru = 'Аура: строительство' },
    res_ab_aur_stead_name  = { en = 'Aura: steadfast', ru = 'Аура: стойкость' },
    res_ab_aur_banner_name = { en = 'Veteran banner', ru = 'Знамя ветеранов' },
    res_ab_aur_legend_name = { en = 'Legend', ru = 'Легенда' },
    -- passives (41-70)
    res_ab_vamp_name        = { en = 'Vampirism', ru = 'Вампиризм' },
    res_ab_rebirth_name     = { en = 'Rebirth', ru = 'Перерождение' },
    res_ab_vetfury_name     = { en = 'Veteran fury', ru = 'Ярость ветерана' },
    res_ab_trance_name      = { en = 'Battle trance', ru = 'Боевой транс' },
    res_ab_doublevolley_name = { en = 'Double volley', ru = 'Двойной залп' },
    res_ab_crit_name        = { en = 'Critical hit', ru = 'Критический удар' },
    res_ab_laststand_name   = { en = 'Last stand', ru = 'Последний рубеж' },
    res_ab_ram_name         = { en = 'Ram', ru = 'Таран' },
    res_ab_discipline_name  = { en = 'Discipline', ru = 'Дисциплина' },
    res_ab_hospital_name    = { en = 'Field hospital', ru = 'Полевой госпиталь' },
    res_ab_shieldall_name   = { en = 'Personal shields', ru = 'Персональные щиты' },
    res_spec_rpinc_name     = { en = 'Passive RP income', ru = 'Пассивный доход РП' },
    res_ab_plague_name      = { en = 'Plague field', ru = 'Чумное поле' },
    res_ab_soulharvest_name = { en = 'Soul harvest', ru = 'Жатва душ' },
    res_ab_deathdealer_name = { en = 'Death dealer', ru = 'Торговец смертью' },
    res_ab_salvage_name     = { en = 'Salvage', ru = 'Утилизация' },
    res_ab_camouflage_name  = { en = 'Camouflage', ru = 'Маскировка' },
    res_ab_optics_name      = { en = 'Sniper optics', ru = 'Снайперская оптика' },
    res_ab_sensornet_name   = { en = 'Sensor net', ru = 'Сеть сенсоров' },
    res_ab_battlerecon_name = { en = 'Recon in force', ru = 'Разведка боем' },
    res_ab_repairdebt_name  = { en = 'Repair duty', ru = 'Ремонтный долг' },
    res_ab_shieldrecycle_name = { en = 'Shield durability', ru = 'Стойкость щитов' },
    res_ab_invest_name      = { en = 'Investment', ru = 'Инвестиция' },
    res_ab_flak_name        = { en = 'Flak barrage', ru = 'Заградительный огонь' },
    res_ab_shrapnel_name    = { en = 'Shrapnel death', ru = 'Осколочная смерть' },
    res_ab_sheath_name      = { en = 'Veterans dread', ru = 'Гнет ветеранов' },
    res_ab_vetsteel_name    = { en = 'Veteran steel', ru = 'Ветеранская сталь' },
    res_ab_thunder_name     = { en = 'Thunder volley', ru = 'Громовой залп' },
    res_ab_bloodpact_name   = { en = 'Blood pact', ru = 'Кровавый договор' },
    res_ab_backtoback_name  = { en = 'Back to back', ru = 'Спина к спине' },
    res_ab_wareco_name      = { en = 'War economy', ru = 'Военная экономия' },
    res_ab_autofix_name     = { en = 'Auto-repair', ru = 'Аварийный ремонт' },
    -- support actives (1-30)
    res_sup_arty_name       = { en = 'Artillery strike', ru = 'Артиллерийский удар' },
    res_sup_mlr_name        = { en = 'MLRS salvo', ru = 'Залп РСЗО' },
    res_sup_teleport_name   = { en = 'Mass teleport', ru = 'Массовый телепорт' },
    res_sup_blackhole_name  = { en = 'Black hole field', ru = 'Поле чёрных дыр' },
    res_sup_scan_name       = { en = 'Strategic scan', ru = 'Стратегическая разведка' },
    res_sup_teleport_desc   = { en = 'Warp all own mobile units around the point with teleport effects', ru = 'Варп всех своих мобильных юнитов вокруг точки с телепорт-эффектами; радиус 20/25/30' },
    res_sup_blackhole_desc  = { en = 'UEF-pattern grid of micro black holes, 20/30/40 s', ru = 'Решётка микро-чёрных-дыр (узор УЕФ), пожирает наземных врагов; 20/30/40 с' },
    res_sup_scan_desc       = { en = '10/15/20 s attack pings on every VISIBLE enemy nuke silo / Mavor / Paragon', ru = 'Атакующие пинги 10/15/20 с на все ВИДИМЫЕ шахты ПРО/Мавор/Парагон врага' },
    res_sup_tac_name        = { en = 'Tactical missile', ru = 'Тактическая ракета' },
    res_sup_nuke_name       = { en = 'Nuclear strike', ru = 'Ядерный удар' },
    res_sup_laser_name      = { en = 'Orbital sweep', ru = 'Орбитальная прочистка' },
    res_sup_airraid_name    = { en = 'Air raid', ru = 'Авианалёт' },
    res_sup_cluster_name    = { en = 'Cluster carpet', ru = 'Кассетный ковёр' },
    res_sup_emp_name        = { en = 'EMP strike', ru = 'ЭМИ-удар' },
    res_sup_help_name       = { en = 'Reinforcements', ru = 'Отряд подмоги' },
    res_sup_engs_name       = { en = 'Field engineers', ru = 'Полевые инженеры' },
    res_sup_turrets_name    = { en = 'Defense drop', ru = 'Аэродесан обороны' },
    res_sup_armor_name      = { en = 'Armor column', ru = 'Бронеколонна' },
    res_sup_airwing_name    = { en = 'Air wing', ru = 'Авиазвено' },
    res_sup_convoy_name     = { en = 'Sea convoy', ru = 'Морской конвой' },
    res_sup_mercs_name      = { en = 'Mercenaries', ru = 'Наёмники' },
    res_sup_reserve_name    = { en = 'HQ reserve', ru = 'Резерв ставки' },
    res_sup_eye_name        = { en = 'Orbital eye', ru = 'Орбитальный зонд' },
    res_sup_omni_name       = { en = 'Omni pulse', ru = 'Омни-импульс' },
    res_sup_intercept_name  = { en = 'Intercept', ru = 'Перехват связи' },
    res_sup_blips_name      = { en = 'Fake blips', ru = 'Ложные блипы' },
    res_sup_jam_name        = { en = 'Stealth veil', ru = 'Маскировочная вуаль' },
    res_sup_repair_name     = { en = 'Repair pulse', ru = 'Ремонт-импульс' },
    res_sup_forsage_name    = { en = 'Full speed order', ru = 'Форсаж-приказ' },
    res_sup_stim_name       = { en = 'Combat stimulant', ru = 'Боевой стимулятор' },
    res_sup_aaumbrella_name = { en = 'Flak umbrella', ru = 'Зенитный зонт' },
    res_sup_smoke_name      = { en = 'Smoke screen', ru = 'Дымовая завеса' },
    res_sup_shieldwave_name = { en = 'Shield wave', ru = 'Щит-волна' },
    res_sup_evac_name       = { en = 'Emergency evac', ru = 'Аварийная эвакуация' },
    res_sup_overdrive_name  = { en = 'ACU overdrive', ru = 'Перегрузка БМК' },
    res_sup_nshield_name    = { en = 'TMD umbrella', ru = 'Ракетный зонт' },


    -- tiers
    res_tier2_name = { en = 'Tech tier 2',            ru = 'Тех. уровень 2' },
    res_tier2_desc = { en = 'Unlocks all T2: units, buildings, factory upgrades and ACU enhancements',
                       ru = 'Открывает все Т2: юниты, здания, апгрейды заводов и БМК' },
    res_tier3_name = { en = 'Tech tier 3',            ru = 'Тех. уровень 3' },
    res_tier3_desc = { en = 'Unlocks all T3 and experimental units',
                       ru = 'Открывает все Т3 и экспериментальных юнитов' },

    -- effect suffixes on cards (single % in VALUES: the %% escape is
    -- only needed inside gsub patterns, display would show it doubled)
    eff_veteran   = { en = '+%s vet. lv.',            ru = '+%s ур. вет.' },
    eff_regen     = { en = '+%s HP/s by tech tier',   ru = '+%s HP/с по тиру' },
    eff_massrate  = { en = '+%s mass/s per mex',      ru = '+%s массы/с каждому мексу' },
    eff_cost      = { en = '-%s% cost',               ru = '-%s% цены' },
    eff_shield    = { en = '+%s% shields',            ru = '+%s% щитов' },
    eff_sregen    = { en = '+%s% regen',              ru = '+%s% регена' },
    eff_ssize     = { en = '+%s% radius',             ru = '+%s% радиуса' },
    eff_pct       = { en = '+%s%',                    ru = '+%s%' },
    eff_dmg       = { en = '+%s% dmg',                ru = '+%s% урона' },
    eff_rng       = { en = '+%s% range',              ru = '+%s% дальности' },
    eff_hp        = { en = '+%s% hp',                 ru = '+%s% здоровья' },
    eff_rof       = { en = '+%s% rof',                ru = '+%s% скорострельности' },
    eff_spd       = { en = '+%s% speed',              ru = '+%s% скорости' },
    eff_bp        = { en = '+%s% build power',        ru = '+%s% БП' },
    eff_massprod  = { en = '+%s% mass',               ru = '+%s% массы' },
    eff_energyprod= { en = '+%s% energy',             ru = '+%s% энергии' },
    eff_vision    = { en = '+%s% vision',             ru = '+%s% обзора' },
    eff_radar     = { en = '+%s% radar',              ru = '+%s% радара' },
    eff_pspeed    = { en = '+%s% proj. speed',        ru = '+%s% скорости снарядов' },
    eff_plife     = { en = '+%s% proj. lifetime',     ru = '+%s% времени полёта' },

    -- v48: LABS window - the per-player research overview (observer
    -- mode, plan item 56). Reused from elsewhere: kill_line, rp_head,
    -- bank_head, rate_head, bp_head, q_waiting, q_sec_buffs/tiers/units,
    -- level_short.
    labs_title     = { en = 'RESEARCH OVERVIEW', ru = 'СВОДКА ИССЛЕДОВАНИЙ' },
    labs_hint      = { en = 'LMB on a player - the full queue; wheel - scroll',
                       ru = 'ЛКМ по игроку — вся очередь; колесо — прокрутка' },
    labs_btn       = { en = 'LABS',  ru = 'ЛАБЫ' },
    labs_now       = { en = 'now: %s (%s%)',      ru = 'сейчас: %s (%s%)' },
    labs_now_raw   = { en = 'now: %s',            ru = 'сейчас: %s' },
    labs_idle      = { en = 'idle',               ru = 'простой' },
    labs_mass_killed = { en = 'destroyed %s',     ru = 'уничтожено %s' },
    labs_more      = { en = '+%s more...',        ru = 'ещё %s...' },
    labs_none      = { en = 'nobody is researching yet',
                       ru = 'пока никто не исследует' },
    labs_flag_paused  = { en = ' [paused]',       ru = ' [пауза]' },
    labs_flag_stalled = { en = ' [no resources]', ru = ' [нет ресурсов]' },
    fac_UEF        = { en = 'UEF',      ru = 'УЕФ' },
    fac_Aeon       = { en = 'AEON',     ru = 'ЭОН' },
    fac_Cybran     = { en = 'CYBRAN',   ru = 'КИБ' },
    fac_Seraphim   = { en = 'SERAPHIM', ru = 'СЕРА' },

    -- =================================================================
    -- v81: ability/support DESCRIPTIONS (owner order 25.10: «сделай
    -- описания для каждой») + categories + the main-screen strip.
    -- =================================================================
    -- ability categories
    abcat_auras  = { en = 'AURAS OF VETERANS',  ru = 'АУРЫ ВЕТЕРАНОВ' },
    abcat_combat = { en = 'COMBAT',             ru = 'БОЙ' },
    abcat_surv   = { en = 'SURVIVAL',           ru = 'ВЫЖИВАНИЕ' },
    abcat_econ   = { en = 'ECONOMY & ENGINEERS',ru = 'ЭКОНОМИКА И ИНЖЕНЕРИЯ' },
    abcat_intel  = { en = 'INTEL',              ru = 'РАЗВЕДКА' },
    -- support categories
    supcat_strike = { en = 'STRIKES',          ru = 'УДАРЫ' },
    supcat_reinf  = { en = 'REINFORCEMENTS',   ru = 'ПОДКРЕПЛЕНИЕ' },
    supcat_buff   = { en = 'AREA BUFFS',       ru = 'УСИЛЕНИЕ' },
    supcat_intel  = { en = 'INTEL',            ru = 'РАЗВЕДКА' },
    supcat_field  = { en = 'FIELD SUPPORTS',   ru = 'ПОЛЕВАЯ ПОДДЕРЖКА' },

    res_sup_eng_t1_name = { en = 'Field engineer T1', ru = 'Полевой инженер Т1' },
    res_sup_eng_t1_desc = { en = 'RF: drop T1 engineers of your faction: 1/2/3 units',
        ru = 'ResearchFAF: высадка инженеров Т1 своей фракции: 1/2/3 юнита' },
    res_sup_field_aa_name = { en = 'Remote field AA', ru = 'Полевая ПВО' },
    res_sup_field_aa_desc = { en = 'RF: drop mobile AA of your faction: 1/2/3 units',
        ru = 'ResearchFAF: высадка мобильной ПВО своей фракции: 1/2/3 юнита' },
    res_sup_jam_name = { en = 'Jamming crystal', ru = 'Глушащий кристалл' },
    res_sup_jam_desc = { en = 'RF: a jamming crystal at the point - fake blips on the enemy radar',
        ru = 'ResearchFAF: глушащий кристалл в точке - ложные метки на радаре врага' },
    res_sup_field_shield_name = { en = 'Remote field shield', ru = 'Полевой щит' },
    res_sup_field_shield_desc = { en = 'RF: drop a mobile shield (Cybran: stealth shield): 1/1/2 units',
        ru = 'ResearchFAF: высадка мобильного щита (у Кибрана стелс-щит): 1/1/2 юнита' },
    res_sup_field_assault_name = { en = 'Remote field assault', ru = 'Полевой штурмовой отряд' },
    res_sup_field_assault_desc = { en = 'RF: drop a T3 siege unit of your faction: 1/1/2 units',
        ru = 'ResearchFAF: высадка Т3 штурмового юнита своей фракции: 1/1/2 юнита' },
    res_sup_sacu_name = { en = 'Sub-commander', ru = 'Суб-командир' },
    res_sup_sacu_desc = { en = 'RF: drop one T4 support armored commander of your faction',
        ru = 'ResearchFAF: высадка одного суб-командира (сАКУ) своей фракции' },
    res_sup_field_intel_name = { en = 'Remote field intel', ru = 'Полевая разведка' },
    res_sup_field_intel_desc = { en = 'RF: a 120 s intel post - vision 100, radar 150, omni 100, stealth field 150',
        ru = 'ResearchFAF: разведпост на 120 с - обзор 100, радар 150, омни 100, поле стелса 150' },
    res_sup_portal_tx_name = { en = 'Portal In (TX)', ru = 'Портал: передатчик (TX)' },
    res_sup_portal_tx_desc = { en = 'RF: a field gate TX; it warps your guarded land mobiles (12 r) to the RX you guard',
        ru = 'ResearchFAF: полевой шлюз-передатчик. Поставь TX и RX, прикажи TX охранять RX - и TX будет перебрасывать свои наземные юниты (радиус 12) к RX' },
    res_sup_portal_rx_name = { en = 'Portal Out (RX)', ru = 'Портал: приёмник (RX)' },
    res_sup_portal_rx_desc = { en = 'RF: the receiver half of the portal pair',
        ru = 'ResearchFAF: приёмная половина портальной пары (второй конец для TX)' },
    res_sup_nuke_name = { en = 'Nuke strike', ru = 'Ядерный удар' },
    res_sup_nuke_desc = { en = 'RF: instant nuke(s) at the point (launch altitude keeps a single SMD salvo able to intercept); 1/3/9 warheads',
        ru = 'ResearchFAF: мгновенный ядерный удар по точке (высота пуска - один залп ПРО может перехватить); 1/3/9 боеголовок' },
    res_sup_field_repair_name = { en = 'Field repair', ru = 'Полевой ремонт' },
    res_sup_field_repair_desc = { en = 'RF: one-time repair field - every own unit in 20/25/30 r gets +3%/s regen (cap 200/s) and a repair ping',
        ru = 'ResearchFAF: разовое ремонтное поле - все свои юниты в радиусе 20/25/30 получают +3%/с регена (потолок 200/с) и метку ремонта' },
    res_sup_blackhole_name = { en = 'Black hole field', ru = 'Поле чёрных дыр' },
    res_sup_blackhole_desc = { en = 'RF: 45 micro black holes in a UEF-logo grid devour enemy land units for 20/25/30 s',
        ru = 'ResearchFAF: 45 микро-чёрных дыр решёткой-логотипом УЕФ пожирают наземных врагов 20/25/30 с' },
    res_sup_masstele_name = { en = 'Mass teleport', ru = 'Массовый телепорт' },
    res_sup_masstele_desc = { en = 'RF: first use drops the TX gate, second use warps your mobiles around it to the point (12/16/20 r); the gate stays',
        ru = 'ResearchFAF: первое применение ставит шлюз TX, второе - переносит все свои мобильные юниты вокруг него в точку (радиус 12/16/20); шлюз остаётся' },

    -- page hints (v81 cards)
    ab_hint2  = { en = 'LMB - buy level (shift x5) · RMB - cancel · hover - details',
                  ru = 'ЛКМ - купить уровень (shift x5) · ПКМ - отмена · наведение - подробности' },
    sup_hint2 = { en = 'LMB - buy · RMB - cancel · ctrl+LMB - FIRE at a target',
                  ru = 'ЛКМ - купить · ПКМ - отмена · ctrl+ЛКМ - ПРИМЕНИТЬ по цели' },
    tt_ab_cd   = { en = 'Cooldown: %ss',     ru = 'Перезарядка: %s с' },
    tt_ab_fire = { en = 'ctrl+LMB or the right-edge strip - FIRE',
                   ru = 'ctrl+ЛКМ или полоса у правого края - ПРИМЕНИТЬ' },
    strip_title  = { en = 'Abilities', ru = 'Способности' },
    strip_hint   = { en = 'LMB - fire (pick a target) · RMB - hide',
                     ru = 'ЛКМ - применить (выбрать цель) · ПКМ - скрыть' },
    strip_no_research = { en = 'nothing researched yet',
                          ru = 'пока ничего не изучено' },
    -- v82 launcher cluster (right edge, middle height)
    clu_res  = { en = 'RSCH', ru = 'ИССЛ' },
    clu_qst  = { en = 'QEST', ru = 'КВЕСТ' },
    clu_sup  = { en = 'SUP',  ru = 'ПОДД' },
    clu_res_t = { en = 'Research', ru = 'Исследования' },
    clu_res_h = { en = 'LMB - open the panel (upgrades page) · drag any icon to move',
                  ru = 'ЛКМ - открыть панель (страница БАФФЫ) · перетащите любую иконку, чтобы сдвинуть блок' },
    clu_qst_t = { en = 'Quests', ru = 'Квесты' },
    clu_qst_h = { en = 'LMB - open/close the quest table (RandomQuests)',
                  ru = 'ЛКМ - открыть/закрыть таблицу квестов (RandomQuests)' },
    clu_sup_t = { en = 'Support', ru = 'Поддержка' },
    clu_sup_h = { en = 'LMB - open the panel (support page)',
                  ru = 'ЛКМ - открыть панель (страница ПОДДЕРЖКА)' },
    -- v82.2 vanilla edge tabs (score-panel collapse arrows)
    clu_tab_rm_t = { en = 'Research panel', ru = 'Панель исследований' },
    clu_tab_rm_h = { en = 'Click - show/hide the panel',
                     ru = 'Клик - показать/спрятать панель' },
    clu_tab_rq_t = { en = 'Quests', ru = 'Квесты' },
    clu_tab_rq_h = { en = 'Click - open/close the quest table; RMB - the quest history',
                     ru = 'Клик - открыть/закрыть таблицу квестов; ПКМ - история заданий' },
    clu_tab_ab_t = { en = 'Auto-balance panel', ru = 'Автобаланс' },
    clu_tab_ab_h = { en = 'Click - open/close in the screen center (RMB on a slider = 100%)',
                     ru = 'Клик - открыть/закрыть (панель в центре экрана; ПКМ по ползунку = 100%)' },
    clu_tab_rmo_t = { en = 'Labs (observer)', ru = 'Лаборатории (наблюдатель)' },
    clu_tab_rmo_h = { en = 'Click - open/close the labs window',
                      ru = 'Клик - открыть/закрыть окно лабораторий' },
    clu_tab_rqo_t = { en = 'Quests (observer)', ru = 'Квесты (наблюдатель)' },
    clu_tab_rqo_h = { en = 'Click - open/close the observer quest window',
                      ru = 'Клик - открыть/закрыть окно квестов (наблюдатель)' },
    clu_tab_sup_t = { en = 'Support abilities', ru = 'Способности поддержки' },
    clu_tab_sup_h = { en = 'Click - the ability row (colored = ready); pick one, then LMB the target',
                      ru = 'Клик - строка способностей (цветные = изучены); выбери и кликни ЛКМ по цели' },

    -- v89.1 (owner order 28.10 night): detailed launcher hover tooltips
    clu_tip_rm_1  = { en = 'Research Mode - research panel', ru = 'Research Mode - панель исследований' },
    clu_tip_rm_2  = { en = 'Click - show/hide the research panel', ru = 'Клик - показать/спрятать панель исследований' },
    clu_tip_rm_3  = { en = 'RP (research points): 40% of your mass income, reclaim included',
                      ru = 'РП (очки исследований): 40% массового дохода, включая реклейм' },
    clu_tip_rm_3b = { en = 'the multiplier is a lobby option - up to 500%',
                      ru = 'множитель задаётся в лобби - до 500%' },
    clu_tip_rm_4  = { en = 'Tabs: UPGRADES, ABILITIES, SUPPORT, TIERS, UNITS',
                      ru = 'Вкладки: БАФФЫ, СПОСОБНОСТИ, ПОДДЕРЖКА, ТИРЫ, ЮНИТЫ' },
    clu_tip_rm_4b = { en = 'abilities and support are reserved (empty for now)',
                      ru = 'способности и поддержка пока пусты - разделы зарезервированы' },
    clu_tip_rm_5  = { en = 'UPGRADES - permanent army buffs: base, ACU, economy, intel, spec',
                      ru = 'БАФФЫ - постоянные улучшения армии: база, БМК, экономика, разведка, спец' },
    clu_tip_rm_6  = { en = 'TIERS - tiers 2/3 unlock tech, units and upgrades',
                      ru = 'ТИРЫ - тиры 2/3 открывают технологии, юниты и апгрейды' },
    clu_tip_rm_7  = { en = 'UNITS - research pack units; once researched they build in factories',
                      ru = 'ЮНИТЫ - изучение модовых юнитов: после исследования строятся в заводах' },
    clu_tip_rm_8  = { en = 'Buy: LMB - 1 level, Shift+LMB - x5, Ctrl+Shift+LMB - x50',
                      ru = 'Покупка: ЛКМ - 1 уровень, Shift+ЛКМ - x5, Ctrl+Shift+ЛКМ - x50' },
    clu_tip_rm_9  = { en = 'RMB - cancel a research with a full refund',
                      ru = 'ПКМ - отмена исследования с полным возвратом РП и ресурсов' },
    clu_tip_rm_10 = { en = '"Extended" button - pause the queue and speed it up for mass',
                      ru = 'Кнопка "Расширенные" - пауза очереди и ускорение за массу' },
    clu_tip_rm_11 = { en = 'Templates - ready research chains and your own lists',
                      ru = 'Шаблоны - готовые цепочки исследований и собственные списки' },
    clu_tip_rm_12 = { en = 'The badge in the corner - your current RP balance',
                      ru = 'Бейдж в углу иконки - текущий баланс РП' },
    clu_tip_rm_12b= { en = 'AI players research automatically by their own priorities',
                      ru = 'ИИ исследует автоматически по своим приоритетам' },

    clu_tip_rq_1  = { en = 'Random Quests - quests', ru = 'Random Quests - задания' },
    clu_tip_rq_2  = { en = 'Click - the quest pick window; RMB - the quest history',
                      ru = 'Клик - окно выбора заданий; ПКМ - история выполненных' },
    clu_tip_rq_3  = { en = 'Random quests with rewards for every player and AI',
                      ru = 'Случайные задания с наградой каждому игроку и ИИ' },
    clu_tip_rq_4  = { en = '100 templates x 6 rarities x 5 scales = 3000 combinations',
                      ru = '100 шаблонов x 6 редкостей x 5 масштабов = 3000 сочетаний' },
    clu_tip_rq_5  = { en = 'Types: combat (legendary+), economic (epic+), research, survival',
                      ru = 'Виды: боевые (с легендарной), экономические (с эпической), исследования, выживание' },
    clu_tip_rq_6  = { en = '7 rarities = difficulty: from common to impossible; timer per the lobby time class',
                      ru = '7 редкостей = сложность: от обычных до невозможных; таймер - по классу времени лобби' },
    clu_tip_rq_7  = { en = 'Streak: a done quest raises the rarity, a fail resets it; the endless track always grows',
                      ru = 'Стрик: выполнение повышает редкость, провал сбрасывает; бессрочный трек растёт всегда' },
    clu_tip_rq_8  = { en = 'Reward: RP or Research Mode buffs - the buff type follows the quest type',
                      ru = 'Награда: РП или бафы Research Mode - вид бафа = тип задания' },
    clu_tip_rq_8b = { en = 'combat - veterancy of the target domain; eco - mass/energy/build; research - a random buff; survival - shields',
                      ru = 'боевые - ветеранство домена цели; экономика - масс/энергия/стройка; исследования - случайный баф; выживание - щиты' },
    clu_tip_rq_9  = { en = 'COMPETITIONS - global chains without a timer (1-7 stages); solo jackpot up to +128 levels',
                      ru = 'СОРЕВНОВАНИЯ - глобальные цепочки без таймера (1-7 этапов); соло-джекпот до +128 уровней' },
    clu_tip_rq_10 = { en = 'Pick window: every 60 s, or chained when a slot frees (a lobby option)',
                      ru = 'Окно выбора: каждые 60 с или цепочкой при свободном слоте (опция лобби)' },
    clu_tip_rq_11 = { en = 'Active quest table, history, sounds, hotkeys; replays get a window for all players',
                      ru = 'Таблица активных заданий, история, звуки, горячие клавиши; в повторах - окно по всем игрокам' },

    clu_tip_ab_1  = { en = 'DarkLegacy - auto-balance', ru = 'DarkLegacy - автобаланс' },
    clu_tip_ab_2  = { en = 'Click - the battle settings panel in the screen center',
                      ru = 'Клик - панель настроек боя в центре экрана' },
    clu_tip_ab_3  = { en = 'Auto-pause of mex upgrades when resources run short - toggle by a click',
                      ru = 'Автопауза апгрейдов мексов при нехватке ресурсов - вкл/выкл кликом' },
    clu_tip_ab_3b = { en = 'the panel shows how many upgrades are paused right now',
                      ru = 'в панели видно число приостановленных апгрейдов' },
    clu_tip_ab_4  = { en = '9 sliders for the builders work share:',
                      ru = '9 ползунков долей работ строителей:' },
    clu_tip_ab_4b = { en = 'mex upgrades, land, navy, air, economy, defense, factories, other, ACU/sACU upgrades',
                      ru = 'апгрейд мексов, наземные, морские, воздушные, экономика, оборона, заводы, иное, апгрейды БМК/сАКУ' },
    clu_tip_ab_5  = { en = 'RMB on a slider - set it to 100%',
                      ru = 'ПКМ по ползунку - выставить 100%' },
    clu_tip_ab_6  = { en = 'Drag the panel by its title bar; the position is remembered between games',
                      ru = 'Панель таскается за заголовок, позиция запоминается между играми' },
    clu_tip_ab_7  = { en = 'The "-" button in the title bar folds the panel',
                      ru = 'Кнопка "-" в заголовке сворачивает панель' },

    -- ---- ability descriptions (numbers = data/researches.lua) ----
    res_ab_aur_regen_desc = { en = 'Ветераны (5+ звёзд) лечат соседние свои юниты: +3/6/9 HP/с, радиус 12',
        ru = 'Ветераны (5+ звёзд) лечат соседние свои юниты: +3/6/9 HP/с, радиус 12' },
    res_ab_aur_rage_desc = { en = 'Ветераны (5+ звёзд) дают соседним юнитам +5/10/15% урона, радиус 12',
        ru = 'Ветераны (5+ звёзд) дают соседним юнитам +5/10/15% урона, радиус 12' },
    res_ab_aur_speed_desc = { en = 'Ветераны (5+ звёзд) ускоряют соседние юниты: +8/12/16%, радиус 12',
        ru = 'Ветераны (5+ звёзд) ускоряют соседние юниты: +8/12/16%, радиус 12' },
    res_ab_aur_rof_desc = { en = 'Ветераны (5+ звёзд) повышают скорострельность рядом: +8/12/16%, радиус 12',
        ru = 'Ветераны (5+ звёзд) повышают скорострельность рядом: +8/12/16%, радиус 12' },
    res_ab_aur_vision_desc = { en = 'Ветераны (5+ звёзд) расширяют обзор соседних юнитов: +3/6/9, радиус 12',
        ru = 'Ветераны (5+ звёзд) расширяют обзор соседних юнитов: +3/6/9, радиус 12' },
    res_ab_aur_shield_desc = { en = 'Ветераны (5+ звёзд) повышают макс. HP соседних юнитов: +8/16/24%, радиус 12',
        ru = 'Ветераны (5+ звёзд) повышают макс. HP соседних юнитов: +8/16/24%, радиус 12' },
    res_ab_aur_build_desc = { en = 'Ветераны (5+ звёзд) усиливают соседних инженеров: +10/18/25% к стройке, радиус 12',
        ru = 'Ветераны (5+ звёзд) усиливают соседних инженеров: +10/18/25% к стройке, радиус 12' },
    res_ab_aur_stead_desc = { en = 'Юниты рядом с ветеранами (5+ звёзд) получают на 10/15/20% меньше урона, радиус 12',
        ru = 'Юниты рядом с ветеранами (5+ звёзд) получают на 10/15/20% меньше урона, радиус 12' },
    res_ab_aur_banner_desc = { en = 'Battle banner: units near veterans deal +10% damage, radius 12',
        ru = 'Боевое знамя: юниты рядом с ветеранами наносят +10% урона, радиус 12' },
    res_ab_aur_legend_desc = { en = 'Living legend: veterans heal neighbours +8 HP/s, radius 14',
        ru = 'Живая легенда: ветераны лечат соседей +8 HP/с, радиус 14' },
    res_ab_vamp_desc = { en = 'Убийства лечат убийцу: 5/10/15% от макс. HP жертвы',
        ru = 'Убийства лечат убийцу: 5/10/15% от макс. HP жертвы' },
    res_ab_rebirth_desc = { en = 'Юнит, который должен погибнуть, возвращается с 25/50/100% HP (один раз). Не работает на экспы и миниэкспы',
        ru = 'Юнит, который должен погибнуть, возвращается с 25/50/100% HP (один раз). Не работает на экспы и миниэкспы' },
    res_ab_vetfury_desc = { en = 'Убийство с шансом 1/2/3% даёт убийце мгновенную звезду ветерана',
        ru = 'Убийство с шансом 1/2/3% даёт убийце мгновенную звезду ветерана' },
    res_ab_trance_desc = { en = 'Ниже 25% HP юнит получает на 25/50/75% меньше урона',
        ru = 'Ниже 25% HP юнит получает на 25/50/75% меньше урона' },
    res_ab_doublevolley_desc = { en = 'All weapons: +30% fire rate, -10% damage',
        ru = 'Всё оружие: +30% скорострельности, -10% урона' },
    res_ab_crit_desc = { en = '5/10/25% шанс критического удара с двойным уроном',
        ru = '5/10/25% шанс критического удара с двойным уроном' },
    res_ab_laststand_desc = { en = 'Смертельный удар оставляет юнит с 1 HP и отражается в обидчика 3/10/25-кратно (один раз)',
        ru = 'Смертельный удар оставляет юнит с 1 HP и отражается в обидчика 3/10/25-кратно (один раз)' },
    res_ab_ram_desc = { en = 'Below 30% HP: -30/40% damage taken, combat boost',
        ru = 'Ниже 30% HP: -30/40% получаемого урона, боевой подъём' },
    res_ab_discipline_desc = { en = 'Own ACU deals +10/20% damage to everything around it',
        ru = 'Свой БМК наносит +10/20% урона всему вокруг' },
    res_ab_hospital_desc = { en = 'Юниты вне боя более 10 с восстанавливают 1/2/3% макс. HP в секунду',
        ru = 'Юниты вне боя более 10 с восстанавливают 1/2/3% макс. HP в секунду' },
    res_ab_shieldall_desc = { en = 'Every own mobile unit gets a personal shield = unit max HP x2/x5/x10',
        ru = 'Каждый свой мобильный юнит получает щит = макс. ХП юнита x2/x5/x10' },
    res_spec_rpinc_desc = { en = 'Passive research point income: +20% per level (x2 at level 5, x3 at level 10)',
        ru = 'Пассивный прирост очков исследований: +20% за уровень (x2 на 5-м, x3 на 10-м)' },
    res_ab_plague_desc = { en = 'Enemies near veterans burn: 0.5/1% max HP per tick, radius 12',
        ru = 'Враги рядом с ветеранами горят: 0.5/1% макс. HP за тик, радиус 12' },
    res_ab_soulharvest_desc = { en = 'Увеличивает прирост РП от убитой массы на 10/25/50%',
        ru = 'Увеличивает прирост РП от убитой массы на 10/25/50%' },
    res_ab_deathdealer_desc = { en = 'Каждое убийство: +10/25/100 массы в хранилище',
        ru = 'Каждое убийство: +10/25/100 массы в хранилище' },
    res_ab_salvage_desc = { en = 'Every kill: +5/10 mass',
        ru = 'Каждое убийство: +5/10 массы' },
    res_ab_camouflage_desc = { en = 'Ур.1: наземные юниты скрыты (стелс); ур.2: + флот; ур.3: + авиация и оптическая маскировка',
        ru = 'Ур.1: наземные юниты скрыты (стелс); ур.2: + флот; ур.3: + авиация и оптическая маскировка' },
    res_ab_optics_desc = { en = 'ACU and sACU vision +25/50%',
        ru = 'Обзор БМК и сБМК +25/50%' },
    res_ab_sensornet_desc = { en = 'Radar vision +15/30% (flat bonus per tick)',
        ru = 'Обзор радаров +15/30% (плоская прибавка за тик)' },
    res_ab_battlerecon_desc = { en = 'Погибающий свой юнит оставляет глаз разведки на 10/60/постоянно с',
        ru = 'Погибающий свой юнит оставляет глаз разведки на 10/60/постоянно с' },
    res_ab_repairdebt_desc = { en = 'Engineers build +25% faster',
        ru = 'Инженеры строят на +25% быстрее' },
    res_ab_shieldrecycle_desc = { en = 'Shielded units: +10/20% max HP',
        ru = 'Юниты со щитом: +10/20% макс. HP' },
    res_ab_invest_desc = { en = 'Скопленная масса возвращает до 1/2/4% в секунду как доход',
        ru = 'Скопленная масса возвращает до 1/2/4% в секунду как доход' },
    res_ab_flak_desc = { en = 'All AA weapons fire +50/100% faster',
        ru = 'Всё ПВО-оружие стреляет на +50/100% быстрее' },
    res_ab_shrapnel_desc = { en = 'A dying own unit damages enemy aircraft around: 50/100',
        ru = 'Гибель своего юнита бьёт по вражескому воздуху рядом: 50/100' },
    res_ab_sheath_desc = { en = 'Враги рядом с ветеранами (5+ звёзд) замедлены до 90/75/50% скорости, радиус 12',
        ru = 'Враги рядом с ветеранами (5+ звёзд) замедлены до 90/75/50% скорости, радиус 12' },
    res_ab_vetsteel_desc = { en = 'Veteran units take 10/20% less damage',
        ru = 'Юниты-ветераны получают на 10/20% меньше урона' },
    res_ab_thunder_desc = { en = 'Veteran attackers deal +15/25% damage',
        ru = 'Атакующие ветераны наносят +15/25% урона' },
    res_ab_bloodpact_desc = { en = 'Vampirism heals also nearby allies for 50% of the heal',
        ru = 'Вампиризм лечит также соседних союзников на 50% от лечения' },
    res_ab_backtoback_desc = { en = 'Big hits (50+) share 25% to a mate, both take 25% less',
        ru = 'Сильные удары (50+) делят 25% на соседа, оба получают -25%' },
    res_ab_wareco_desc = { en = 'Скопленная энергия возвращает до 1/2/4% в секунду как доход',
        ru = 'Скопленная энергия возвращает до 1/2/4% в секунду как доход' },
    res_ab_autofix_desc = { en = 'A unit dropped below 20% HP self-repairs to 40% (once)',
        ru = 'Юнит, упавший ниже 20% HP, чинится до 40% (один раз)' },

    -- ---- support descriptions ----
    res_sup_arty_desc = { en = 'Артиллерийский удар по точке: 10 снарядов, кд 90 с. Т1 | Артиллерийский удар по точке: 10 снарядов, кд 90 с. Т2 | Артиллерийский удар по точке: 10 снарядов, кд 90 с. Т3',
        ru = 'Артиллерийский удар по точке: 10 снарядов, кд 90 с. Т1 | Артиллерийский удар по точке: 10 снарядов, кд 90 с. Т2 | Артиллерийский удар по точке: 10 снарядов, кд 90 с. Т3' },
    res_sup_mlr_desc = { en = 'Залп РСЗО по области: 12-24 ракеты, кд 60 с | Залп РСЗО по области: 24-48 ракеты, кд 60 с | Залп РСЗО по области: 48-96 ракеты, кд 60 с',
        ru = 'Залп РСЗО по области: 12-24 ракеты, кд 60 с | Залп РСЗО по области: 24-48 ракеты, кд 60 с | Залп РСЗО по области: 48-96 ракеты, кд 60 с' },
    res_sup_tac_desc = { en = 'Точные тактические ракеты: 1-3 попадания, малый разброс, кд 120 с | Точные ядерные тактические ракеты: 1-3 попадания, малый разброс, кд 120 с | Точные ядерные тактические ракеты: 5-10 попадания, средний  разброс, кд 120 с',
        ru = 'Точные тактические ракеты: 1-3 попадания, малый разброс, кд 120 с | Точные ядерные тактические ракеты: 1-3 попадания, малый разброс, кд 120 с | Точные ядерные тактические ракеты: 5-10 попадания, средний  разброс, кд 120 с' },
    res_sup_nuke_desc = { en = 'Ядерный удар, кд 300 с. Тир 1/2/3',
        ru = 'Ядерный удар, кд 300 с. Тир 1/2/3' },
    res_sup_laser_desc = { en = 'Орбитальный лазер по линии: 6-10 / 10-25 / 25-50 точек, кд 180 с. Т3',
        ru = 'Орбитальный лазер по линии: 6-10 / 10-25 / 25-50 точек, кд 180 с. Т3' },
    res_sup_airraid_desc = { en = 'A raid wing of own fighters-bombers for 90s, cd 120s. T2',
        ru = 'Штурмовое звено своих самолётов на 90 с, кд 120 с. Т2' },
    res_sup_cluster_desc = { en = 'Кассетный удар по области, широкий разлёт, кд 90 с, Т1 бомбардировщики фракции (10-15 штук) | Кассетный удар по области, широкий разлёт, кд 90 с, Т2бомбардировщики фракции (10-15 штук) | Кассетный удар по области, широкий разлёт, кд 90 с, Т3 бомбардировщики фракции (10-15 штук)',
        ru = 'Кассетный удар по области, широкий разлёт, кд 90 с, Т1 бомбардировщики фракции (10-15 штук) | Кассетный удар по области, широкий разлёт, кд 90 с, Т2бомбардировщики фракции (10-15 штук) | Кассетный удар по области, широкий разлёт, кд 90 с, Т3 бомбардировщики фракции (10-15 штук)' },
    res_sup_emp_desc = { en = 'ЭМИ: вражеские щиты в радиусе 26 гаснут на 10/25/50 с, кд 180 с. Т3',
        ru = 'ЭМИ: вражеские щиты в радиусе 26 гаснут на 10/25/50 с, кд 180 с. Т3' },
    res_sup_help_desc = { en = 'Призыв 25 наземных юнитов своего тира в точку (ур.2: +1-2 миниэкспы, ур.3: +3), кд 300 с',
        ru = 'Призыв 25 наземных юнитов своего тира в точку (ур.2: +1-2 миниэкспы, ур.3: +3), кд 300 с' },
    res_sup_engs_desc = { en = 'Призыв 2-3 / 4-8 / 10-20 боевых инженеров своего тира, кд 180 с',
        ru = 'Призыв 2-3 / 4-8 / 10-20 боевых инженеров своего тира, кд 180 с' },
    res_sup_turrets_desc = { en = 'Развернуть 1-2 / 3-4 / 5-8 турелей на 120 с, кд 180 с',
        ru = 'Развернуть 1-2 / 3-4 / 5-8 турелей на 120 с, кд 180 с' },
    res_sup_armor_desc = { en = 'Призыв 1 миниэкспы своего тира, кд 300 с. | Призыв 2 миниэкспы своего тира, кд 300 с. | Призыв 3 миниэкспы своего тира, кд 300 с.',
        ru = 'Призыв 1 миниэкспы своего тира, кд 300 с. | Призыв 2 миниэкспы своего тира, кд 300 с. | Призыв 3 миниэкспы своего тира, кд 300 с.' },
    res_sup_airwing_desc = { en = 'Призыв 10-20 перехватчиков своего тира, кд 120 с | Призыв 25-50 перехватчиков своего тира, кд 120 с | Призыв 75-100 перехватчиков своего тира, кд 120 с',
        ru = 'Призыв 10-20 перехватчиков своего тира, кд 120 с | Призыв 25-50 перехватчиков своего тира, кд 120 с | Призыв 75-100 перехватчиков своего тира, кд 120 с' },
    res_sup_convoy_desc = { en = 'Призыв 1-2 кораблей своего тира, кд 300 с | Призыв 3-5 кораблей своего тира, кд 300 с | Призыв 6-10 кораблей своего тира, кд 300 с',
        ru = 'Призыв 1-2 кораблей своего тира, кд 300 с | Призыв 3-5 кораблей своего тира, кд 300 с | Призыв 6-10 кораблей своего тира, кд 300 с' },
    res_sup_mercs_desc = { en = 'Hire 1-3 units from other factions (mod units), cd 240s',
        ru = 'Нанять 1-3 юнита других фракций (модовые), кд 240 с' },
    res_sup_reserve_desc = { en = 'Резервный корпус: 150 случайных юнитов фракции своего тира , кд 360 с | Резервный корпус: 250 случайных юнитов фракции своего тира , кд 360 с | Резервный корпус: 400 случайных юнитов фракции своего тира , кд 360 с',
        ru = 'Резервный корпус: 150 случайных юнитов фракции своего тира , кд 360 с | Резервный корпус: 250 случайных юнитов фракции своего тира , кд 360 с | Резервный корпус: 400 случайных юнитов фракции своего тира , кд 360 с' },
    res_sup_eye_desc = { en = 'Глаз разведки над точкой на 15/25/35 с, кд 120 с',
        ru = 'Глаз разведки над точкой на 15/25/35 с, кд 120 с' },
    res_sup_omni_desc = { en = 'Omni reveal of an area from three eyes, 15-35s, cd 90s',
        ru = 'Омни-подсветка области тремя глазами, 15-35 с, кд 90 с' },
    res_sup_intercept_desc = { en = 'Глаз разведки над выбранным врагом на 60/90/120 с, кд 240 с',
        ru = 'Глаз разведки над выбранным врагом на 60/90/120 с, кд 240 с' },
    res_sup_blips_desc = { en = '3-9 / 10-25 / 30-100 ложных меток разведки на 30 с, кд 120 с',
        ru = '3-9 / 10-25 / 30-100 ложных меток разведки на 30 с, кд 120 с' },
    res_sup_jam_desc = { en = 'Поле стелса для своих мобильных: радиус 25/35/45, 25/35/45 с, кд 180 с',
        ru = 'Поле стелса для своих мобильных: радиус 25/35/45, 25/35/45 с, кд 180 с' },
    res_sup_repair_desc = { en = 'Ремонт области: +5% HP/с своим юнитам, радиус 25/45/80, длительность 5/10/25 с, кд 45 с',
        ru = 'Ремонт области: +5% HP/с своим юнитам, радиус 25/45/80, длительность 5/10/25 с, кд 45 с' },
    res_sup_forsage_desc = { en = 'Ускорение передвижения в области +30% на 15/30/45 с, радиус 25/35/45, кд 120 с',
        ru = 'Ускорение передвижения в области +30% на 15/30/45 с, радиус 25/35/45, кд 120 с' },
    res_sup_stim_desc = { en = 'Скорострельность в области +25% на 15/30/45 с, радиус 25/35/45, кд 120 с',
        ru = 'Скорострельность в области +25% на 15/30/45 с, радиус 25/35/45, кд 120 с' },
    res_sup_aaumbrella_desc = { en = 'AA umbrella: fire rate +100% for 30s, radius 20-30, cd 90s',
        ru = 'ПВО-зонт: скорострельность +100% на 30 с, радиус 20-30, кд 90 с' },
    res_sup_smoke_desc = { en = 'Дымовая завеса: урон по зоне -25/30/35%, 15 с, кд 120 с',
        ru = 'Дымовая завеса: урон по зоне -25/30/35%, 15 с, кд 120 с' },
    res_sup_shieldwave_desc = { en = 'Импульс щитов: свои щиты перезапускаются полными, радиус 30, кд 180 с',
        ru = 'Импульс щитов: свои щиты перезапускаются полными, радиус 30, кд 180 с' },
    res_sup_evac_desc = { en = 'Аварийная телепортация БМК на стартовую позицию, кд 480/360/240 с',
        ru = 'Аварийная телепортация БМК на стартовую позицию, кд 480/360/240 с' },
    res_sup_overdrive_desc = { en = 'Овердрайв БМК: +40% скорости и скорострельности на 30/45/60 с, кд 60/90/120 с',
        ru = 'Овердрайв БМК: +40% скорости и скорострельности на 30/45/60 с, кд 60/90/120 с' },
    res_sup_nshield_desc = { en = 'Deploy 2-4 TMD for 30s, cd 300s. T3',
        ru = 'Развернуть 2-4 противоракеты ПМО на 30 с, кд 300 с. Т3' },
}

-- ---------------------------------------------------------------------
-- Translate: T(key) -> string for the detected language.
-- All helpers below are module-scope GLOBALS (see the import() note in
-- the file header): import() hands out this sandbox, not a return
-- value, so "local M = {}" would export nothing.
-- ---------------------------------------------------------------------

function T(key)
    local e = S[key]
    if e == nil then return tostring(key) end
    local v = e[LANG]
    if v == nil then v = e.en end
    if v == nil then return tostring(key) end
    return v
end

-- Translate with substituted values ('%s' placeholders replaced in
-- order; FA Lua string.gsub takes a max-count argument, which keeps the
-- remaining placeholders intact for the next call).
--
-- RETURN EXACTLY ONE VALUE (the v7.1.2 panel outage): string.gsub
-- returns a PAIR (string, replacement count). A bare `return
-- string.gsub(...)` therefore leaked the count as a second value, and
-- every DIRECT pass like ctrl:SetText(TF(...)) handed the engine TWO
-- arguments - the luabind throw "Text:SetText(text): expected 2 args,
-- but got 3" killed the very first panel build (the scroll label of the
-- upgrades page). Every helper below stores the final gsub in a local
-- and returns that local alone.
local function Pick(key)
    local e = S[key]
    if e == nil then return nil end
    local v = e[LANG]
    if v == nil then v = e.en end
    return v
end

function TF(key, a)
    local v = Pick(key)
    if v == nil then return tostring(key) .. tostring(a) end
    local s = string.gsub(v, '%%s', tostring(a), 1)
    return s
end

function TF2(key, a, b)
    local v = Pick(key)
    if v == nil then
        return tostring(key) .. tostring(a) .. ',' .. tostring(b)
    end
    v = string.gsub(v, '%%s', tostring(a), 1)
    v = string.gsub(v, '%%s', tostring(b), 1)
    return v
end

function TF3(key, a, b, c)
    local v = Pick(key)
    if v == nil then
        return tostring(key) .. tostring(a) .. ',' .. tostring(b) .. ',' .. tostring(c)
    end
    v = string.gsub(v, '%%s', tostring(a), 1)
    v = string.gsub(v, '%%s', tostring(b), 1)
    v = string.gsub(v, '%%s', tostring(c), 1)
    return v
end

function TF4(key, a, b, c, d)
    local v = Pick(key)
    if v == nil then
        return tostring(key) .. tostring(a) .. ',' .. tostring(b)
            .. ',' .. tostring(c) .. ',' .. tostring(d)
    end
    v = string.gsub(v, '%%s', tostring(a), 1)
    v = string.gsub(v, '%%s', tostring(b), 1)
    v = string.gsub(v, '%%s', tostring(c), 1)
    v = string.gsub(v, '%%s', tostring(d), 1)
    return v
end

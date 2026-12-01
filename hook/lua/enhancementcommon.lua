-- Research Mode - визуальное скрытие тир-гейтед энхансментов БМК.
-- Файл дописывается к базовому enhancementcommon.lua, который читают
-- ОБЕ стороны. Сим жёстко блокирует работу в Unit:OnWorkBegin; здесь
-- мы только прячем КНОПКИ, чтобы закрытый тир не было видно "даже
-- визуально". Таблицу RSR_EnhanceBlock ставит панель (UI-сторона) в
-- Refresh; в симе её нет - там происходит простая передача базового
-- списка. Хук обязан работать без vararg и замыканий на переменные
-- циклов - здесь их нет.
do
    local RSR_oldGetRestricted = GetRestricted

    function GetRestricted()
        local base = RSR_oldGetRestricted()
        local extra = rawget(_G, 'RSR_EnhanceBlock')
        if extra == nil then
            return base
        end
        local merged = {}
        for k, v in base do
            merged[k] = v
        end
        for k, v in extra do
            merged[k] = v
        end
        return merged
    end
end

do
    local oldCreateUI = CreateUI
    function CreateUI(isReplay)
        oldCreateUI(isReplay)
        -- One failing UI module must not abort the rest of CreateUI.
        local okRW, errRW = pcall(function()
            import('/mods/TSK/lua/TSKResearchWindow.lua').Install()
        end)
        if not okRW then
            LOG('TSK CreateUI: TSKResearchWindow Install failed: ' .. tostring(errRW))
        end
        local okUI, errUI = pcall(function()
            import('/mods/TSK/lua/TSKUnitInfoPanel.lua').Install()
        end)
        if not okUI then
            LOG('TSK CreateUI: TSKUnitInfoPanel Install failed: ' .. tostring(errUI))
        end
        local okRM, errRM = pcall(function()
            import('/mods/tsk/modules/ui/panel.lua').Init(isReplay)
        end)
        if not okRM then
            LOG('TSK CreateUI: Research Mode panel Init failed: ' .. tostring(errRM))
        end
    end

    -- Vanilla layout switches re-anchor the orders panel; re-apply the compact
    -- research panel's bottom-stack binding afterwards.
    local oldSetLayout = SetLayout
    function SetLayout(layout)
        oldSetLayout(layout)
        pcall(function()
            import('/mods/TSK/lua/TSKResearchWindow.lua').RefreshPanel()
        end)
    end
end

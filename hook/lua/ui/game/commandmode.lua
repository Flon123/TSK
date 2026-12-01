-- Research Mode (29.10): SetIgnoreSelection stuck true forever
-- (an error between set(true) and set(false) anywhere in the UI)
-- blocks EndCommandMode for the rest of the game - abilities
-- enter target mode but can never fire. Watchdog: the flag can
-- never survive longer than 2 seconds.
local RSR_OldSetIgnore = SetIgnoreSelection
local RSR_IgnoreThread = nil
function SetIgnoreSelection(ignore)
    if RSR_IgnoreThread then
        KillThread(RSR_IgnoreThread)
        RSR_IgnoreThread = nil
    end
    RSR_OldSetIgnore(ignore)
    if ignore then
        RSR_IgnoreThread = ForkThread(function()
            WaitSeconds(2)
            RSR_IgnoreThread = nil
            RSR_OldSetIgnore(false)
        end)
    end
end

-- CSK_Ammo UI shim for TSK.
-- The original CSK_Ammo UI was not shipped with this mod. TSK unit scripts
-- only call ManageButton and UnitDialog, so safe no-ops are provided here.

function ManageButton(unit)
    if not unit then return end
end

function UnitDialog(unit, text, show)
    if not unit or not text then return end
    if unit.AmmoDialog then return end
end

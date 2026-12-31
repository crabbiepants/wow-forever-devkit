local addonName, ns = ...

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, loadedName)
    if event == "ADDON_LOADED" and loadedName == addonName then
        __ADDON_NAME__DB = __ADDON_NAME__DB or {}
        self:UnregisterEvent("ADDON_LOADED")
    end
end)

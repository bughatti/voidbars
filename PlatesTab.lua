----------------------------------------------------------------------
-- VoidBars window: Nameplates (the part moved in from VoidPlates, merge stage 3): its Options page (a subcategory under
-- VoidBars), read back from Blizzard's list so nothing is declared twice. Only while the part runs inside VoidBars.
----------------------------------------------------------------------
local _, VB = ...
local K = VB.Kit

local function build(host)
    local VP = VB.Plates
    local blocks = VP and VP.optionsCategory and K.FromBlizzardSettings(VP.optionsCategory, "Nameplates")
    if not blocks or #blocks == 0 then
        local t = K.Text(host, "GameFontDisableSmall", "The nameplate settings aren't ready yet: open this again in a moment.")
        t:SetPoint("TOPLEFT", 16, -16)
        return t
    end
    return K.SettingsPage(host, blocks, 300)
end

VB:AddTab({ key = "plates", setupNote = "saved in setup %s", label = "Nameplates", icon = "Interface\\Icons\\Spell_Shadow_Shadowform", build = build,
    available = function() return VB.partRunning.plates and VB.Plates and VB.Plates.optionsCategory and true or false end })

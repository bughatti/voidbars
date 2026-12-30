----------------------------------------------------------------------
-- VoidBars window: Gear (the part moved in from VoidGear, merge stage 5). VoidGear's views are big panels of their
-- own (lists, item rows, a planner), so this tab is their front door: one button per view, each opening VoidGear's
-- panel straight on it. WoW Forever: Your gear / Dungeon / Quest / Gear sets / Plan; retail: its gear planner.
-- Only while the part runs inside VoidBars.
----------------------------------------------------------------------
local _, VB = ...
local K = VB.Kit

local FOREVER_VIEWS = {
    { "gear", "Your gear", "What you wear, scored for your class, and the best piece in your bags for each slot." },
    { "dungeons", "Dungeon upgrades", "Upgrades from the dungeons around your level, best first." },
    { "quests", "Quest upgrades", "Quest rewards that beat what you wear." },
    { "sets", "Gear sets", "Tier, PvP, reputation and crafted sets for your class: what drops where, and which pieces you have." },
    { "plan", "Plan", "Plan your gear slot by slot and see where each piece comes from." },
}

local function build(host)
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints()
    local VG = _G.VoidGear
    local hd = K.Text(P, "GameFontNormal", "|cff8fd6ffGear|r"); hd:SetPoint("TOPLEFT", 16, -14)
    local sub = K.Text(P, "GameFontDisableSmall", "Each opens the gear panel on that page. /vgear opens it too.")
    sub:SetPoint("TOPLEFT", 16, -32)
    -- the gear panel gets a "< VoidBars" button back to this tab (VB:HandOff, MainWindow.lua)
    local function open(key)
        local frame
        if VG and VG.IS_FOREVER and VG.ForeverUI then
            VG.ForeverUI:Open(key)
            frame = _G.VoidGearForeverPanel
        elseif VG and VG.UI and VG.UI.Toggle then
            if not (_G.VoidGear_Panel and _G.VoidGear_Panel:IsShown()) then VG.UI:Toggle() end   -- Toggle would close an open one
            frame = _G.VoidGear_Panel
        end
        if frame and frame:IsShown() then VB:HandOff(frame) else VB:HideWindow() end
    end
    local views = (VG and VG.IS_FOREVER) and FOREVER_VIEWS
        or { { "planner", "Gear planner", "What the top players of your spec wear, and your upgrades from raid, Mythic+ and the vault." } }
    for i, v in ipairs(views) do
        local y = -58 - (i - 1) * 52
        local b = K.Button(P, v[2], 170, function() open(v[1]) end)
        b:SetHeight(28)
        b:SetPoint("TOPLEFT", 16, y)
        local d = K.Text(P, "GameFontHighlightSmall", v[3])
        d:SetPoint("LEFT", b, "RIGHT", 12, 0); d:SetPoint("RIGHT", P, "RIGHT", -16, 0); d:SetJustifyH("LEFT")
    end
    return P
end

VB:AddTab({ key = "gear", setupNote = "worn gear saved in setup %s", label = "Gear", icon = "Interface\\Icons\\INV_Chest_Chain_04", build = build,
    available = function() return VB.partRunning.gear and _G.VoidGear and true or false end })

local said = CreateFrame("Frame")
said:RegisterEvent("PLAYER_LOGIN")
said:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if VB.gearHandedOver then
        print("|cff8fd6ffVoidBars|r: your VoidGear settings and plans are in VoidBars now (/vbars, Gear). Keep VoidGear installed until every character that used it has logged in once.")
    end
end)

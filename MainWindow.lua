----------------------------------------------------------------------
-- VoidBars window (the merge, 2026-12-20): one window for every part, drawn with the one Void look (VoidKit), small
-- icon tabs down its right edge like VoidCraft's (the user: "i do like how we did tabs in voidcraft"). Home first, then
-- one tab per part that runs inside VoidBars. Works in every game; on WoW Forever VoidHub shows the SAME tabs as
-- VoidBars' one page (built by the same functions, so the two never drift apart).
--   VB:AddTab{ key, label, icon, build(host) -> panel, available() }   panels are built once, on first show
--   VB:OpenWindow(key) / VB:ToggleWindow()
----------------------------------------------------------------------
local _, VB = ...
local K = VB.Kit

local W, H, TAB = 680, 470, 30
VB.TABS = {}
function VB:AddTab(def) VB.TABS[#VB.TABS + 1] = def end

local F, host
local buttons, panels = {}, {}
local current

local function shown(def) return not def.available or def.available() end

local function select(key)
    local def
    for _, d in ipairs(VB.TABS) do if d.key == key and shown(d) then def = d end end
    def = def or VB.TABS[1]
    current = def.key
    VoidBarsCharDB = VoidBarsCharDB or {}
    VoidBarsCharDB.winTab = current
    -- a tab may need more room (the rotation key's editor: its step list sits above a button pinned to the bottom):
    -- the window grows downward for it and shrinks back for the others, its top edge staying where it is (12-20)
    local want = def.height or H
    if math.abs((F:GetHeight() or H) - want) > 1 then
        local left, top = F:GetLeft(), F:GetTop()
        F:SetHeight(want)
        if left and top then F:ClearAllPoints(); F:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, top) end
    end
    for k, p in pairs(panels) do if k ~= current then p:Hide() end end
    if not panels[current] then
        panels[current] = def.build(host)
        panels[current]:Hide()   -- built under a shown window it never got OnShow (Codex 12-20): show it fresh
    end
    panels[current]:Show()
    -- what the setup on keeps from this tab (ModeSwap.lua; the plan: "saved in setup ..." on every part tab)
    local setup = VoidBarsCharDB.modeCur and VB.ModeSwap and VB.ModeSwap.Label and VB.ModeSwap.Label(VoidBarsCharDB.modeCur)
    local note = setup and def.setupNote and ("   |cff6e7480" .. def.setupNote:format(setup) .. "|r") or ""
    F.title:SetText("|cff8fd6ffVoidBars|r  " .. K.GREY .. def.label .. "|r" .. note)
    for _, b in ipairs(buttons) do b:SetOn(b.key == current) end
end

local function layoutTabs()
    local y = -36
    for _, b in ipairs(buttons) do
        b:ClearAllPoints()
        if shown(b.def) then
            b:SetPoint("TOPLEFT", F, "TOPRIGHT", -1, y)
            b:Show()
            y = y - (TAB + 4)
        else
            b:Hide()
        end
    end
end

-- the VoidBars close button (also on the gear panel, so every VoidBars window closes the same way)
function VB:CloseX(parent, onClick)
    local x = K.Button(parent, "", 24, onClick)
    x:SetHeight(24)
    x:SetPoint("TOPRIGHT", -4, -4)
    for _, angle in ipairs({ math.pi / 4, -math.pi / 4 }) do
        local l = x:CreateTexture(nil, "OVERLAY")
        l:SetTexture("Interface\\Buttons\\WHITE8X8")
        l:SetSize(14, 2)
        l:SetPoint("CENTER")
        l:SetRotation(angle)
        l:SetVertexColor(0.85, 0.85, 0.9)
    end
    return x
end

local function build()
    F = CreateFrame("Frame", "VoidBarsWindow", UIParent)
    F:SetSize(W, H)
    F:SetPoint("CENTER", 0, 40)
    F:SetFrameStrata("HIGH")
    F:SetToplevel(true)
    F:SetClampedToScreen(true)
    F:SetClampRectInsets(0, TAB + 2, 0, 0)   -- the tabs stay on screen too
    F:EnableMouse(true)
    K.Box(F, K.BG, K.EDGE)
    tinsert(UISpecialFrames, "VoidBarsWindow")   -- Esc closes it

    local icon = F:CreateTexture(nil, "ARTWORK")
    icon:SetSize(16, 16); icon:SetPoint("TOPLEFT", 10, -8)
    icon:SetTexture("Interface\\Icons\\Spell_Shadow_Shadesofdarkness"); icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    F.title = K.Text(F, "GameFontNormal"); F.title:SetPoint("LEFT", icon, "RIGHT", 6, 0)
    -- close: a 24 px box centred in the 31 px title bar, the cross drawn from two lines (the user, 12-20: "the x ...
    -- needs to be bigger and centered"; a text "x" sat small and high)
    VB:CloseX(F, function() F:Hide() end)
    local line = F:CreateTexture(nil, "ARTWORK"); line:SetTexture("Interface\\Buttons\\WHITE8X8")
    line:SetVertexColor(K.EDGE[1], K.EDGE[2], K.EDGE[3], 1); line:SetHeight(1)
    line:SetPoint("TOPLEFT", 1, -31); line:SetPoint("TOPRIGHT", -1, -31)

    host = CreateFrame("Frame", nil, F)
    host:SetPoint("TOPLEFT", 1, -32); host:SetPoint("BOTTOMRIGHT", -1, 1)

    for _, def in ipairs(VB.TABS) do
        local b = CreateFrame("Button", nil, F)
        b:SetSize(TAB, TAB)
        b.key, b.def = def.key, def
        K.Box(b, K.BG, K.EDGE)
        b.icon = b:CreateTexture(nil, "ARTWORK")
        b.icon:SetPoint("TOPLEFT", 3, -3); b.icon:SetPoint("BOTTOMRIGHT", -3, 3)
        b.icon:SetTexture(def.icon); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.bar = b:CreateTexture(nil, "OVERLAY"); b.bar:SetTexture("Interface\\Buttons\\WHITE8X8")
        b.bar:SetVertexColor(K.A[1], K.A[2], K.A[3], 1); b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT"); b.bar:SetWidth(2)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.12)
        function b:SetOn(on)
            self.bar:SetShown(on)
            self.icon:SetDesaturated(not on); self.icon:SetAlpha(on and 1 or 0.75)
        end
        b:SetScript("OnClick", function(s) select(s.key) end)
        b:SetScript("OnEnter", function(s)
            GameTooltip:SetOwner(s, "ANCHOR_RIGHT"); GameTooltip:SetText(def.label); GameTooltip:Show()
        end)
        b:SetScript("OnLeave", function() GameTooltip:Hide() end)
        buttons[#buttons + 1] = b
    end

    if VB.Move then VB.Move(F, { db = function() return VoidBarsDB end, key = "window" }) end
    F:SetScript("OnShow", function() layoutTabs(); select(current or (VoidBarsCharDB and VoidBarsCharDB.winTab) or "home") end)
    F:Hide()
end

function VB:OpenWindow(key)
    if not F then build() end
    if key then current = key end
    if F:IsShown() then layoutTabs(); select(current) else F:Show() end
end

function VB:HideWindow() if F then F:Hide() end end
-- the setup changed while the window is open: redraw the tab it shows (title note, Home's Setup row)
function VB:RefreshWindow()
    if not (F and F:IsShown() and current) then return end
    -- hidden first: Show() on a panel already shown fires no OnShow, so Home's Setup row stayed stale (Codex Sol 12-21)
    if panels[current] then panels[current]:Hide() end
    select(current)
end

function VB:ToggleWindow()
    if F and F:IsShown() then F:Hide() else VB:OpenWindow() end
end

----------------------------------------------------------------------
-- VoidHub (WoW Forever): VoidBars' one page shows these same tabs as its sections. Registered after the hub loads
-- (its files come after ours in the TOC); replaces the older separate "VoidBars" page from Pages\Combat.lua.
----------------------------------------------------------------------
local reg = CreateFrame("Frame")
reg:RegisterEvent("PLAYER_LOGIN")
reg:SetScript("OnEvent", function()
    local hub = _G.VoidHubWin
    if not (hub and hub.RegisterPage) then return end
    local sections = {}
    for _, def in ipairs(VB.TABS) do
        sections[#sections + 1] = { key = def.key, label = def.label, build = def.build, available = def.available }
    end
    hub.RegisterPage("VoidBars", { available = function() return true end, sections = sections })
end)

-- Move bars / keybind mode work on the bars themselves: the window gets out of the way (laptop test 12-20: it stayed
-- open over the bars you were dragging; the old Options page closed itself the same way)
-- ... and comes back on the tab you were on when the mode ends (the user, 2026-12-21: "there needs a way back from
-- everything"). Not in a fight (combat ends both modes), not while the other mode is still on.
local modeReturn
local function outOfTheWay(_, on)
    if on then
        if F and F:IsShown() then modeReturn = current; F:Hide() end
    elseif modeReturn and not (VB.unlocked or VB.keybinding) then
        local tab = modeReturn
        modeReturn = nil
        if not InCombatLockdown() and not UnitAffectingCombat("player") then VB:OpenWindow(tab) end
    end
end

-- A window of its own that a tab opens (the gear panel, the rotation test): it opens right where this window was (its
-- top-left corner on ours: no jump, the user 12-21) and gets a "< VoidBars" button in its own title bar, left of its
-- close button, back to the tab you came from. Only when it was opened from here (the window was up); opened by
-- /vgear or a minimap button it has no such button and keeps its own spot. Call it AFTER showing the other window.
-- right, top = where the button sits from the window's top-right corner (default: beside a 24 px close button).
local backs = {}
function VB:HandOff(frame, right, top)
    if not (frame and F and F:IsShown()) then return end
    local tab = current
    local l, t = F:GetLeft(), F:GetTop()
    if l and t then
        local k = F:GetEffectiveScale() / frame:GetEffectiveScale()
        frame:ClearAllPoints()
        frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", l * k, t * k)
    end
    F:Hide()
    local b = backs[frame]
    if not b then
        b = K.Button(frame, "< VoidBars", 84)
        b:SetHeight(20)
        b:SetFrameLevel(frame:GetFrameLevel() + 30)
        b:SetScript("OnClick", function(s) s:Hide(); frame:Hide(); VB:OpenWindow(s.tab) end)
        frame:HookScript("OnHide", function() b:Hide() end)
        backs[frame] = b
    end
    b.tab = tab
    b:ClearAllPoints()
    b:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -(right or 34), -(top or 6))
    b:Show()
end
if VB.SetUnlocked then hooksecurefunc(VB, "SetUnlocked", outOfTheWay) end
if VB.SetKeybindMode then hooksecurefunc(VB, "SetKeybindMode", outOfTheWay) end

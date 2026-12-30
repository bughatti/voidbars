----------------------------------------------------------------------
-- VoidBars window: Rotation key (the part moved in from VoidSequencer, merge stage 4). Its hand-drawn options panel
-- (Rotation\Options.lua: rotation steps, modifiers, keys, builds) is borrowed while this tab shows, the same way
-- Blizzard's Options window shows it (and VoidHub did): parented in here, given back when Options opens it.
-- Only while the part runs inside VoidBars.
----------------------------------------------------------------------
local _, VB = ...
local K = VB.Kit

----------------------------------------------------------------------
-- The Void look on the borrowed panel (the user, 2026-12-21: the red buttons and gold labels looked off next to the
-- other tabs; "keep the color idea ... a cyan bubble color with white letters"). Blizzard's red panel buttons become
-- cyan bubbles with white text, gold labels go white, the title cyan, check ticks cyan. Each object is done once;
-- a pass runs when the tab shows and the frame after a rotation change (new rows / tiles).
----------------------------------------------------------------------
local CY = { 0.56, 0.84, 1, 1 }
local BUBBLE = K.SEL                                  -- (the kit's Void colours, 12-28)
local BUBBLE_HI = { 0.16, 0.30, 0.44, 1 }
local OFF = K.ROW

local function paint(b)
    if not b._box then return end
    if b:IsEnabled() then K.Recolor(b, b:IsMouseOver() and BUBBLE_HI or BUBBLE, CY)
    else K.Recolor(b, OFF, K.EDGE) end
end

local function fontName(fs)
    local fo = fs and fs.GetFontObject and fs:GetFontObject()
    return fo and fo.GetName and fo:GetName() or nil
end

local function skinButton(b)
    if b.vbSkin then paint(b) return end
    b.vbSkin = true
    for _, k in ipairs({ "Left", "Middle", "Right" }) do if b[k] and b[k].SetAlpha then b[k]:SetAlpha(0) end end
    for _, t in ipairs({ b:GetNormalTexture(), b:GetPushedTexture(), b:GetDisabledTexture(), b:GetHighlightTexture() }) do
        if t then t:SetAlpha(0) end
    end
    K.Box(b)
    local small = (fontName(b:GetFontString()) or ""):find("Small") ~= nil
    b:SetNormalFontObject(small and "GameFontHighlightSmall" or "GameFontHighlight")
    b:SetHighlightFontObject(small and "GameFontHighlightSmall" or "GameFontHighlight")
    b:SetDisabledFontObject(small and "GameFontDisableSmall" or "GameFontDisable")
    b:HookScript("OnEnter", paint); b:HookScript("OnLeave", paint)
    b:HookScript("OnEnable", paint); b:HookScript("OnDisable", paint)
    paint(b)
end

local function skinText(fs)
    if fs.vbSkin then return end
    local n = fontName(fs)
    if n == "GameFontNormalLarge" then fs:SetTextColor(CY[1], CY[2], CY[3]); fs.vbSkin = true
    elseif n == "GameFontNormal" or n == "GameFontNormalSmall" then fs:SetTextColor(1, 1, 1); fs.vbSkin = true end
end

local function skin(f)
    if f:IsObjectType("CheckButton") then
        if not f.vbSkin then
            f.vbSkin = true
            local t = f:GetCheckedTexture(); if t then t:SetVertexColor(CY[1], CY[2], CY[3]) end
            if f.Text then f.Text:SetTextColor(1, 1, 1) end
        end
    elseif f:IsObjectType("Button") and (f.Middle or (f.GetFontString and f:GetFontString() and f:GetNormalTexture())) then
        skinButton(f)
    end
    for _, r in ipairs({ f:GetRegions() }) do
        if r:IsObjectType("FontString") then skinText(r) end
    end
    for _, c in ipairs({ f:GetChildren() }) do skin(c) end
end

local function skinPanel()
    local panel = VB.Seq and VB.Seq.optionsPanel
    if panel and panel:IsVisible() then skin(panel) end
end

local function build(host)
    local holder = CreateFrame("Frame", nil, host)
    holder:SetAllPoints()
    local wait = CreateFrame("Frame")   -- opened in a fight: attached when it ends (the panel holds secure-adjacent bits)
    local function attach(h)
        local panel = VB.Seq and VB.Seq.optionsPanel
        if not panel then return end
        panel:SetParent(h)
        panel:ClearAllPoints()
        panel:SetAllPoints(h)
        panel:Show()
        skin(panel)
        C_Timer.After(0, skinPanel)   -- rows its OnShow refresh just made
    end
    wait:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        if holder:IsVisible() and not InCombatLockdown() then attach(holder) end
    end)
    holder:SetScript("OnShow", function(h)
        if InCombatLockdown() then wait:RegisterEvent("PLAYER_REGEN_ENABLED") return end
        attach(h)
    end)
    return holder
end

VB:AddTab({ key = "rotation", setupNote = "follows setup %s", label = "Rotation key", icon = "Interface\\Icons\\Ability_Rogue_SliceDice", build = build, height = 700,
    available = function() return VB.partRunning.rotation and VB.Seq and VB.Seq.optionsPanel and true or false end })

-- after a rotation change: skin the rows / tiles the panel makes for it (next frame, once its list redraw ran);
-- "Test my rotation": its window gets a "< VoidBars" button back here (VB:HandOff)
local hooked = CreateFrame("Frame")
hooked:RegisterEvent("PLAYER_LOGIN")
hooked:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    local VS = VB.Seq
    if not (VS and VS.optionsPanel) then return end
    if type(VS.Apply) == "function" then
        hooksecurefunc(VS, "Apply", function()
            if VS.optionsPanel:IsVisible() then C_Timer.After(0, skinPanel) end
        end)
    end
    if type(VS.OpenRotationTest) == "function" then
        hooksecurefunc(VS, "OpenRotationTest", function()
            local w = _G.VoidSeqTestWindow
            if w and w:IsShown() then VB:HandOff(w, 28, 2) end   -- its title bar is 22 px
        end)
    end
end)

-- said once, at the login after VoidBars took over your VoidSequencer settings (Parts.lua)
local said = CreateFrame("Frame")
said:RegisterEvent("PLAYER_LOGIN")
said:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if VB.seqHandedOver then
        print("|cff8fd6ffVoidBars|r: your VoidSequencer rotation settings are in VoidBars now (/vbars, Rotation key). Keep VoidSequencer installed until every character that used it has logged in once: each hands its own settings over.")
    end
end)

----------------------------------------------------------------------
-- VoidBars window: Party frames (the part moved in from VoidFrames, merge stage 2). Two views:
--   Settings        the frames' own Options page (a subcategory under VoidBars), read back from Blizzard's list
--   Click bindings  mouse button x modifier -> a spell or target / focus / menu / assist, per character and spec
--                   (moved here from VoidHub's Pages\Combat.lua so the window and VoidHub show the same thing)
-- Only while the part runs inside VoidBars. Instance-based: each host gets its own copy.
----------------------------------------------------------------------
local _, VB = ...
local K = VB.Kit

local function spellFromCursor()
    local kind, _, _, spellID = GetCursorInfo()
    if kind == "spell" and spellID then return C_Spell.GetSpellName(spellID) end
end

local function settings(host)
    local VF = VB.Frames
    local blocks = VF and VF.optionsCategory and K.FromBlizzardSettings(VF.optionsCategory, "Party & raid frames")
    if not blocks or #blocks == 0 then
        local t = K.Text(host, "GameFontDisableSmall", "The frames' settings aren't ready yet: open this again in a moment.")
        t:SetPoint("TOPLEFT", 16, -16)
        return t
    end
    for _, b in ipairs(blocks) do   -- "Click bindings" is its own view here
        for i = #b.items, 1, -1 do if b.items[i][2] == "Click bindings" then table.remove(b.items, i) end end
    end
    return K.SettingsPage(host, blocks, 300)
end

local function bindings(host)
    local VF = VB.Frames
    local CB = CreateFrame("Frame", nil, host)
    CB:SetAllPoints()
    CB.spec = K.Text(CB, "GameFontHighlightSmall"); CB.spec:SetPoint("TOPLEFT", 16, -10)
    CB.note = K.Text(CB, "GameFontHighlightSmall"); CB.note:SetPoint("TOPRIGHT", -16, -10)
    local CELL_W, CELL_H, LABEL_W, top = 130, 22, 86, -34
    local function render()
        if not CB:IsVisible() then return end
        local b = VF:GetBindings()
        local getSpec = (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetSpecialization
        local spec = getSpec and getSpec()
        local getInfo = (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo) or GetSpecializationInfo
        local name = spec and getInfo and select(2, getInfo(spec))
        CB.spec:SetText((UnitName("player") or "") .. (name and (" - " .. name) or ""))
        for _, box in ipairs(CB.boxes) do
            if not box:HasFocus() then box:SetText(b[box.key] or ""); box:SetCursorPosition(0) end
        end
    end
    local function commit(box)
        VF:SetBinding(box.key, box:GetText())
        box:ClearFocus()
        CB.note:SetText(InCombatLockdown() and "|cffffd100Saved: applies when combat ends.|r" or "|cff33ff33Saved.|r")
    end
    for c, m in ipairs(VF.MODIFIERS) do
        local h = K.Text(CB, "GameFontNormal", m.label)
        h:SetPoint("TOPLEFT", 16 + LABEL_W + (c - 1) * (CELL_W + 6), top)
    end
    CB.boxes = {}
    for r, btn in ipairs(VF.BUTTONS) do
        local y = top - 20 - (r - 1) * (CELL_H + 8)
        local lab = K.Text(CB, "GameFontHighlight", btn.label); lab:SetPoint("TOPLEFT", 16, y - 4)
        for c, m in ipairs(VF.MODIFIERS) do
            local box = CreateFrame("EditBox", nil, CB)
            box:SetSize(CELL_W, CELL_H)
            box:SetPoint("TOPLEFT", 16 + LABEL_W + (c - 1) * (CELL_W + 6), y)
            box:SetAutoFocus(false); box:SetFontObject("GameFontHighlightSmall"); box:SetTextInsets(6, 6, 0, 0)
            K.Box(box, { 0.03, 0.03, 0.05, 1 }, K.EDGE)
            box.key = m.id .. btn.id
            box:SetScript("OnEnterPressed", commit)
            box:SetScript("OnEscapePressed", function(s) s:ClearFocus(); render() end)
            box:SetScript("OnEditFocusGained", function(s) K.Recolor(s, nil, { K.A[1], K.A[2], K.A[3], 0.9 }) end)
            box:SetScript("OnEditFocusLost", function(s) K.Recolor(s, nil, K.EDGE) end)
            box:SetScript("OnHide", box.ClearFocus)
            local function drop(s)
                local n = spellFromCursor()
                if n then ClearCursor(); s:SetText(n); commit(s) end
            end
            box:SetScript("OnReceiveDrag", drop)
            box:SetScript("OnMouseUp", drop)
            CB.boxes[#CB.boxes + 1] = box
        end
    end
    local help = K.Text(CB, "GameFontDisableSmall", "Type a spell name, or target / focus / menu / assist. Drag a spell from your spellbook onto a box. Enter saves; empty = unbound. Saved per character and spec.")
    help:SetPoint("BOTTOMLEFT", 16, 12); help:SetPoint("RIGHT", -16, 0); help:SetJustifyH("LEFT")
    CB:SetScript("OnShow", render)
    K.LiveEvents(CB, { "PLAYER_SPECIALIZATION_CHANGED" }, render)
    return CB
end

local function build(host)
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints()
    local body = CreateFrame("Frame", nil, P)
    body:SetPoint("TOPLEFT", 0, -30); body:SetPoint("BOTTOMRIGHT")
    local views, made = { settings = settings, binds = bindings }, {}
    local seg
    local function show(key)
        for k, v in pairs(made) do v:SetShown(k == key) end
        if not made[key] then made[key] = views[key](body); made[key]:Hide() end   -- so its OnShow runs
        made[key]:Show()
        seg:Select(key)
        P.view = key
    end
    seg = K.Segments(P, { { "settings", "Settings" }, { "binds", "Click bindings" } }, 110, show)
    seg[1]:SetPoint("TOPLEFT", 8, -6)
    P:SetScript("OnShow", function() show(VB.framesView or P.view or "settings"); VB.framesView = nil end)
    return P
end

VB:AddTab({ key = "frames", setupNote = "saved in setup %s", label = "Party & raid frames", icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing02", build = build,
    available = function() return VB.partRunning.frames and VB.Frames and VB.Frames.GetBindings and true or false end })

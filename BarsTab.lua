----------------------------------------------------------------------
-- VoidBars window: Bars. Two views on one tab: "Each bar" (one bar's own settings: on / off, fade, buttons, per row,
-- size, spacing, when it shows; applied by VB.BarSettingsHub) and "Settings" (VoidBars' own Options page, read back
-- from Blizzard's settings list, so nothing is declared twice). Moved here from VoidHub's Pages\Combat.lua (2026-12-20),
-- so the window and VoidHub show the same thing. Instance-based: each host gets its own copy.
----------------------------------------------------------------------
local _, VB = ...
local K = VB.Kit

local function eachBar(host)
    local BP = CreateFrame("Frame", nil, host)
    BP:SetAllPoints()
    local function render()
        if not BP:IsVisible() then return end
        BP.list:SetData(VB.bars or {}, true)
        local bar = BP.bar or (VB.bars or {})[1]
        BP.bar = bar
        if not bar then return end
        local def, cfg = bar.def, VB:BarConfig(bar.def.key)
        BP.title:SetText("|cff8fd6ff" .. (def.label or def.key) .. "|r")
        BP.enabled:SetChecked(cfg.enabled and true or false)
        BP.fade:SetChecked(cfg.fade and true or false)
        local smart = def.kind == "smart"
        local fixed = def.kind == "pet" or def.kind == "stance" or def.kind == "markers"
        local n = #bar.buttons
        BP.loading = true
        BP.num:SetShown(not smart and not fixed)
        if smart then
            BP.vals = { num = n, cols = cfg.cols or 12, size = cfg.size or 36, spacing = cfg.spacing or 3 }
        else
            local cols, spacing, size = VB.BarSettingsHub.Shape(cfg, bar)
            BP.vals = { num = math.min(cfg.num or n, n), cols = cols, size = size, spacing = spacing }
        end
        BP.maxButtons = n
        for _, s in ipairs({ BP.num, BP.cols, BP.size, BP.spacing }) do s:Sync() end
        BP.loading = false
        BP.rule:Select(cfg.show or "always")
        local custom = (cfg.show or "always") == "custom"
        BP.custom:SetShown(custom); BP.customHint:SetShown(custom)
        if not BP.custom:HasFocus() then BP.custom:SetText(cfg.showCustom or "") end
    end

    if not (VB.BarSettingsHub and VB.bars and #VB.bars > 0) then
        local t = K.Text(BP, "GameFontDisableSmall", "Your bars aren't built yet (they wait for combat to end). Open this again in a moment.")
        t:SetPoint("TOPLEFT", 16, -16)
        BP.placeholder = true   -- built again once the bars exist
        return BP
    end

    local left = CreateFrame("Frame", nil, BP)
    left:SetPoint("TOPLEFT", 8, -8); left:SetPoint("BOTTOMLEFT", 8, 8); left:SetWidth(170)
    K.Box(left, K.PANEL, K.EDGE)
    BP.list = K.List(left, 20, function(b)
        b:SetHighlightTexture("Interface\\Buttons\\WHITE8X8")
        b:GetHighlightTexture():SetVertexColor(K.A[1], K.A[2], K.A[3], 0.12)
        b.text = K.Text(b, "GameFontHighlightSmall"); b.text:SetPoint("LEFT", 4, 0); b.text:SetPoint("RIGHT", -4, 0); b.text:SetWordWrap(false)
        b:SetScript("OnClick", function(s) BP.bar = s.item; render() end)
    end, function(b, bar)
        local on = VB:BarConfig(bar.def.key).enabled
        b.text:SetText((BP.bar == bar and "|cff8fd6ff" or (on and "|cffffffff" or "|cff8c8c9e")) .. (bar.def.label or bar.def.key) .. "|r")
    end)
    BP.list:SetPoint("TOPLEFT", 6, -6); BP.list:SetPoint("BOTTOMRIGHT", -4, 6)

    local x = 196
    BP.title = K.Text(BP, "GameFontNormalLarge"); BP.title:SetPoint("TOPLEFT", x, -12)
    BP.enabled = K.Check(BP, "Show this bar", function(_, on) VB.BarSettingsHub.SetEnabled(BP.bar, on); render() end)
    BP.enabled:SetPoint("TOPLEFT", x, -44)
    BP.fade = K.Check(BP, "Fade out of combat (back on mouseover)", function(_, on) VB.BarSettingsHub.SetFade(BP.bar, on) end)
    BP.fade:SetPoint("TOPLEFT", x, -68)
    -- the sliders apply once a drag settles, per bar AND field (Codex 11-25)
    local pending = {}
    local function slider(field, label, lo, hi, y)
        local s = K.Slider(BP, 300, label, lo, hi, 1, function(v) return tostring(math.floor(v + 0.5)) end,
            function() return BP.vals and BP.vals[field] or lo end,
            function(v)
                if BP.loading or not BP.bar then return end
                if field == "num" or field == "cols" then v = math.min(v, BP.maxButtons or hi) end
                BP.vals[field] = v
                local bar, token = BP.bar, {}
                pending[bar] = pending[bar] or {}
                pending[bar][field] = token
                C_Timer.After(0.15, function()
                    if pending[bar][field] == token then pending[bar][field] = nil; VB.BarSettingsHub.SetLayout(bar, field, v) end
                end)
            end)
        s:SetPoint("TOPLEFT", x, y)
        return s
    end
    BP.num = slider("num", "Buttons", 1, 12, -100)
    BP.cols = slider("cols", "Buttons per row", 1, 12, -140)
    BP.size = slider("size", "Button size", 20, 64, -180)
    BP.spacing = slider("spacing", "Spacing", 0, 12, -220)
    local rl = K.Text(BP, "GameFontHighlightSmall", "Show"); rl:SetPoint("TOPLEFT", x, -268)
    local defs = {}
    for _, r in ipairs(VB.SHOW_RULES or {}) do defs[#defs + 1] = { r.value, r.label } end
    BP.rule = K.Segments(BP, defs, 100, function(v)
        VB:BarConfig(BP.bar.def.key).show = v
        VB.BarSettingsHub.ApplyShown(BP.bar)
        render()
    end)
    if BP.rule[1] then BP.rule[1]:SetPoint("TOPLEFT", x + 40, -264) end
    BP.custom = K.Search(BP, 400, "[mod:shift] show; hide", function() end)
    BP.custom:SetPoint("TOPLEFT", x, -298)
    BP.custom.mag:Hide(); BP.custom.hint:ClearAllPoints(); BP.custom.hint:SetPoint("LEFT", 6, 0); BP.custom:SetTextInsets(6, 20, 0, 0)   -- not a search
    local HINT = "Macro conditions, e.g.  [mod:shift] show; hide   (Enter to apply)"
    -- the answer shows on the line under the box, where you typed (laptop 12-20: a chat warning drowned in trade chat)
    BP.custom:SetScript("OnEnterPressed", function(e)
        local text = strtrim(e:GetText() or "")
        if text ~= "" and not (text:find("show") or text:find("hide")) then
            BP.customHint:SetText("|cffff5555Needs \"show\" and/or \"hide\", e.g.  [combat] show; hide   (not saved)|r")
            return   -- keep the text and the keyboard: fix it and press Enter again
        end
        VB:BarConfig(BP.bar.def.key).showCustom = text
        VB.BarSettingsHub.ApplyShown(BP.bar)
        BP.customHint:SetText("|cff73d973Saved.|r  " .. HINT)
        e:ClearFocus()
    end)
    BP.custom:SetScript("OnEscapePressed", function(e)   -- Esc = back to what's saved
        e:SetText(VB:BarConfig(BP.bar.def.key).showCustom or ""); BP.customHint:SetText(HINT); e:ClearFocus()
    end)
    BP.customHint = K.Text(BP, "GameFontDisableSmall", HINT)
    BP.customHint:SetPoint("TOPLEFT", BP.custom, "BOTTOMLEFT", 0, -4)
    local note = K.Text(BP, "GameFontDisableSmall", "Changes apply out of combat (in a fight they wait for it to end).")
    note:SetPoint("BOTTOMLEFT", x, 40)
    local move = K.Button(BP, "Move bars", 100, function() VB:SetUnlocked(true) end); move:SetPoint("BOTTOMLEFT", x, 10)
    local bind = K.Button(BP, "Bind keys", 100, function() VB:SetKeybindMode(true) end); bind:SetPoint("LEFT", move, "RIGHT", 6, 0)
    local sug = K.Button(BP, "Suggest spells", 110, function() VB:ShowSuggestion() end); sug:SetPoint("LEFT", bind, "RIGHT", 6, 0)
    BP:SetScript("OnShow", render)
    return BP
end

local function settings(host)
    local blocks = VB.settingsCategory and K.FromBlizzardSettings(VB.settingsCategory, "Bars")
    -- "Bar settings" opens the old per-bar window: here "Each bar" is that (laptop test 12-20)
    for _, b in ipairs(blocks or {}) do
        for i = #b.items, 1, -1 do if b.items[i][2] == "Bar settings" then table.remove(b.items, i) end end
    end
    if not blocks or #blocks == 0 then
        local t = K.Text(host, "GameFontDisableSmall", "VoidBars' settings aren't registered yet: open this again after loading in.")
        t:SetPoint("TOPLEFT", 16, -16)
        return t
    end
    return K.SettingsPage(host, blocks, 300)
end

local function build(host)
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints()
    local body = CreateFrame("Frame", nil, P)
    body:SetPoint("TOPLEFT", 0, -30); body:SetPoint("BOTTOMRIGHT")
    local views, made = { each = eachBar, settings = settings }, {}
    local seg
    local function show(key)
        if made.each and made.each.placeholder and VB.bars and #VB.bars > 0 then made.each:Hide(); made.each = nil end
        for k, v in pairs(made) do v:SetShown(k == key) end
        if not made[key] then made[key] = views[key](body); made[key]:Hide() end   -- so its OnShow runs (Codex 12-20)
        made[key]:Show()
        seg:Select(key)
        P.view = key
    end
    seg = K.Segments(P, { { "each", "Each bar" }, { "settings", "Settings" } }, 100, show)
    seg[1]:SetPoint("TOPLEFT", 8, -6)
    P:SetScript("OnShow", function() show(P.view or "each") end)
    return P
end

VB:AddTab({ key = "bars", setupNote = "keys 2-7 and Shift 1-7 saved in setup %s", label = "Action bars", icon = "Interface\\Icons\\Spell_Shadow_Shadesofdarkness", build = build,
    available = function() return not (VB.partRunning and VB.partRunning.bars == false) end })

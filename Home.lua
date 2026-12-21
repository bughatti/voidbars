----------------------------------------------------------------------
-- VoidBars window: Home. Which parts you use (check / uncheck; a change takes a reload) and what VoidBars is.
-- Instance-based: the window and VoidHub each build their own copy.
----------------------------------------------------------------------
local _, VB = ...
local K = VB.Kit

local function statusText(p, s)
    if s.where == "missing" then return K.GREY .. "not installed|r" end
    if s.where == "old" then return "|cffffd100your old " .. (p.old or "") .. " addon runs it|r" end
    if VB:PartChanged(s) then return "|cffffd100" .. (s.wanted and "on after a reload" or "off after a reload") .. "|r" end
    if s.wanted and not s.running then return "|cffffd100on, but didn't load|r " .. K.GREY .. "(see the AddOns list)|r" end
    if not s.running then return K.GREY .. "off|r" end
    return s.where == "own" and "|cff73d973on|r " .. K.GREY .. "(still its own addon)|r" or "|cff73d973on|r"
end

local function build(host)
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints()
    local x = 16
    local hd = K.Text(P, "GameFontNormal", "|cff00c7ffParts|r"); hd:SetPoint("TOPLEFT", x, -14)
    local sub = K.Text(P, "GameFontDisableSmall", "Uncheck what you don't want. A part that's off runs nothing, and Blizzard's own version stays. Its settings are kept.")
    sub:SetPoint("TOPLEFT", x, -32); sub:SetPoint("RIGHT", -16, 0); sub:SetJustifyH("LEFT")

    P.rows = {}
    for i, p in ipairs(VB.PARTS) do
        local r = CreateFrame("Frame", nil, P)
        r:SetHeight(44)
        r:SetPoint("TOPLEFT", x - 4, -54 - (i - 1) * 48); r:SetPoint("RIGHT", -12, 0)
        K.Box(r, K.ROW, K.EDGE)
        r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(28, 28); r.icon:SetPoint("LEFT", 8, 0)
        r.icon:SetTexture(p.icon); r.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        r.check = K.Check(r, "", function(_, on)
            VB:SetPartWanted(p, on)
            P:Sync()
        end)
        r.check:SetPoint("LEFT", r.icon, "RIGHT", 10, 6)
        r.name = K.Text(r, "GameFontHighlight", p.label); r.name:SetPoint("LEFT", r.check, "RIGHT", 6, 0)
        r.desc = K.Text(r, "GameFontDisableSmall", p.desc); r.desc:SetPoint("TOPLEFT", r.check, "BOTTOMLEFT", 0, -4)
        r.desc:SetPoint("RIGHT", -150, 0); r.desc:SetJustifyH("LEFT"); r.desc:SetWordWrap(false)
        r.state = K.Text(r, "GameFontHighlightSmall"); r.state:SetPoint("RIGHT", -10, 0); r.state:SetJustifyH("RIGHT")
        r.p = p
        P.rows[i] = r
    end

    -- Setup: the activity the rotation key's switch is on, and the setup that goes with it (ModeSwap.lua: keys 2-7 and
    -- Shift 1-7, gear, talents, party frames, nameplates). A click picks it the same way the switch's menu does.
    local sy = -54 - #VB.PARTS * 48 - 6
    local shd = K.Text(P, "GameFontNormal", "|cff00c7ffSetup|r"); shd:SetPoint("TOPLEFT", x, sy)
    local ssub = K.Text(P, "GameFontDisableSmall", "Keys 2-7 and Shift 1-7, gear, talents, party & raid frames and nameplates. What you change is kept in it when you switch.")
    ssub:SetPoint("LEFT", shd, "RIGHT", 10, 0); ssub:SetPoint("RIGHT", -16, 0); ssub:SetJustifyH("LEFT"); ssub:SetWordWrap(false)
    P.acts = {}
    for i = 1, 4 do
        local t = K.Tab(P, 24)
        t:SetPoint("TOPLEFT", x + (i - 1) * 104, sy - 20)
        t:SetScript("OnClick", function(self)
            local VS = VB.Seq
            if not (self.key and self.ok and VS and VS.SetActivity) then return end
            VS.SetActivity(self.key)
            C_Timer.After(0.3, function() if P:IsVisible() then P:Sync() end end)
        end)
        t:SetScript("OnEnter", function(self)
            if not self.key then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            GameTooltip:SetText(self.label or "", 1, 1, 1)
            GameTooltip:AddLine(self.ok and "Click: switch to this setup (out of combat; in a fight it switches when the fight ends)."
                or "Not available for your character yet.", 0.8, 0.8, 0.8, true)
            if self.why then GameTooltip:AddLine(self.why, 1, 0.82, 0, true) end
            GameTooltip:Show()
        end)
        t:SetScript("OnLeave", function() GameTooltip:Hide() end)
        P.acts[i] = t
    end
    P.noSetup = K.Text(P, "GameFontDisableSmall", "Setups follow the rotation key's activity: turn the Rotation key part on to use them.")
    P.noSetup:SetPoint("TOPLEFT", x, sy - 24)

    local bar = CreateFrame("Frame", nil, P)
    bar:SetHeight(30)
    bar:SetPoint("BOTTOMLEFT", x - 4, 36); bar:SetPoint("RIGHT", -12, 0)
    K.Box(bar, { 0.04, 0.18, 0.24, 1 }, { K.A[1], K.A[2], K.A[3], 0.8 })
    bar.text = K.Text(bar, "GameFontHighlight"); bar.text:SetPoint("LEFT", 10, 0)
    bar.btn = K.Button(bar, "Reload now", 110, function() ReloadUI() end); bar.btn:SetPoint("RIGHT", -6, 0)
    P.bar = bar

    local ver = C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("VoidBars", "Version") or "?"
    -- the parts still to move in (the merge, stage by stage), named from the list so it stays true
    local waiting = {}
    for _, p in ipairs(VB.PARTS) do if not VB.PART_MOVED[p.key] then waiting[#waiting + 1] = p.label:lower() end end
    local foot = K.Text(P, "GameFontDisableSmall", "VoidBars " .. tostring(ver) .. (#waiting > 0 and ("  ·  Still their own addon until they move in: " .. table.concat(waiting, ", ") .. ".") or ""))
    foot:SetPoint("BOTTOMLEFT", x, 12); foot:SetPoint("RIGHT", -16, 0); foot:SetJustifyH("LEFT")

    function P:Sync()
        for _, r in ipairs(self.rows) do
            local s = VB:PartState(r.p)
            r.check:SetChecked(s.wanted)
            r.check:SetEnabled(not r.p.always and s.where ~= "missing" and s.where ~= "old")
            r.check:SetAlpha((r.p.always or s.where == "missing" or s.where == "old") and 0.4 or 1)
            r.name:SetTextColor(s.where == "missing" and 0.55 or 1, s.where == "missing" and 0.55 or 1, s.where == "missing" and 0.6 or 1)
            r.state:SetText(statusText(r.p, s))
        end
        -- the setup row
        local VS = VB.Seq
        local list = VB.partRunning and VB.partRunning.rotation and VS and VS.ActivityList and VS.ActivityList() or nil
        local on = VS and VS.Activity and VS.Activity()
        self.noSetup:SetShown(not list)
        for i, t in ipairs(self.acts) do
            local a = list and list[i]
            if a then
                t.key, t.label, t.ok, t.why = a.key, a.label, a.ok, a.why
                t:Set(a.label, nil, a.key == on, not a.ok)
            else
                t.key = nil
                t:Hide()
            end
        end
        local n = VB:PartsPending()
        self.bar:SetShown(n > 0)
        self.bar.text:SetText(n == 1 and "1 change: needs a reload" or (n .. " changes: need a reload"))
    end
    P:SetScript("OnShow", P.Sync)
    return P
end

VB:AddTab({ key = "home", label = "Home", icon = "Interface\\Icons\\INV_Misc_Gear_01", build = build })

----------------------------------------------------------------------
-- VoidBars window: Run report (RunReport.lua). Your last dungeon / raid runs on the left (the one going on first), the
-- picked run's report on the right. Only when you open it: nothing pops up (the user 12-22: "not annoying, but actually
-- beneficial"). Instance-based like the other tabs: each host gets its own copy.
----------------------------------------------------------------------
local _, VB = ...
local K = VB.Kit

local function build(host)
    local R = VB.RunReport
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints()
    local title = K.Text(P, "GameFontNormal", "Your dungeon and raid runs")
    title:SetPoint("TOPLEFT", 16, -10)
    local note = K.Text(P, "GameFontDisableSmall", "From Blizzard's damage meter after each fight, your poisons and your presses. Newest first.")
    note:SetPoint("TOPLEFT", 16, -28)

    local detail = CreateFrame("Frame", nil, P)
    detail:SetPoint("TOPLEFT", 232, -52)
    detail:SetPoint("BOTTOMRIGHT", -14, 12)
    detail.lines = {}
    local sel, list
    local function show(r)
        local lines = (r and R and R.Lines(r)) or { "No runs yet.", "Do a dungeon or raid: it shows up here." }
        for i, t in ipairs(lines) do
            local fs = detail.lines[i]
            if not fs then
                fs = K.Text(detail, i == 1 and "GameFontNormal" or "GameFontHighlightSmall")
                fs:SetPoint("TOPLEFT", 0, -(i - 1) * 17)
                fs:SetPoint("RIGHT")
                fs:SetWordWrap(false)
                detail.lines[i] = fs
            end
            fs:SetText(t)
            fs:Show()
        end
        for i = #lines + 1, #detail.lines do detail.lines[i]:Hide() end
    end

    list = K.List(P, 36, function(row)
        K.Box(row, K.ROW, K.EDGE)
        row.t1 = K.Text(row, "GameFontHighlightSmall")
        row.t1:SetPoint("TOPLEFT", 6, -5); row.t1:SetPoint("RIGHT", -4, 0); row.t1:SetWordWrap(false)
        row.t2 = K.Text(row, "GameFontDisableSmall")
        row.t2:SetPoint("BOTTOMLEFT", 6, 5); row.t2:SetPoint("RIGHT", -4, 0); row.t2:SetWordWrap(false)
        row:SetScript("OnClick", function(self) sel = self.item; show(sel); list:Refresh() end)
    end, function(row, r)
        local s = R.Summary(r)
        row.t1:SetText((VoidBarsCharDB and r == VoidBarsCharDB.runNow and "Now: " or "") .. tostring(r.inst))
        row.t2:SetText(date("%m-%d %H:%M", r.started) .. "  ·  " .. s.dps .. " DPS" .. (s.place and ("  ·  " .. s.place .. " of " .. #s.list) or ""))
        K.Recolor(row, nil, r == sel and { K.A[1], K.A[2], K.A[3], 0.9 } or K.EDGE)
    end)
    list:SetPoint("TOPLEFT", 12, -52)
    list:SetPoint("BOTTOMLEFT", 12, 12)
    list:SetWidth(208)

    P:SetScript("OnShow", function()
        local all = R and R.All() or {}
        local keep = false
        for _, r in ipairs(all) do if r == sel then keep = true end end
        if not keep then sel = all[1] end
        list:SetData(all)
        show(sel)
    end)
    return P
end

VB:AddTab({ key = "runs", label = "Run report", icon = "Interface\\Icons\\INV_Misc_Note_01", build = build })

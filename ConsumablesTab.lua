----------------------------------------------------------------------
-- VoidBars window: Consumables (12-24, the user: "i did like bufftaps ui, their tabs, pages, how do we get that").
-- A page of its own with a small side menu: Items & where (which places each item counts in, what it learned), Buffs
-- from others (want / never), Asking (whisper or party, share asks with VoidBars users), Look (sigil or bar, size, put it
-- back). The art is the game's own icons; nothing borrowed. Instance-based like the other tabs (VoidHub builds its own).
----------------------------------------------------------------------
local _, VB = ...
local K = VB.Kit

local SIDE_W = 150
local PAGES = {
    { key = "items", label = "Items & where", icon = "Interface\\Icons\\INV_Potion_32" },
    { key = "given", label = "Buffs from others", icon = "Interface\\Icons\\Spell_Magic_MageArmor" },
    { key = "ask", label = "Asking", icon = "Interface\\Icons\\INV_Letter_15" },
    { key = "look", label = "Look", icon = "Interface\\Icons\\Spell_Arcane_Arcane04" },
}
local CLASS_COLOR = { PALADIN = "|cfff58cba", PRIEST = "|cffffffff", DRUID = "|cffff7d0a", MAGE = "|cff69ccf0" }
local CLASS_WORD = { PALADIN = "Paladin", PRIEST = "Priest", DRUID = "Druid", MAGE = "Mage" }

local function R() return VB.Reminder end
local function refresh() local r = R(); if r then r.dirty = true; if r.SigilRender then r:SigilRender() end end end

-- a page header: title, a grey line under it
local function header(p, title, note)
    local t = K.Text(p, "GameFontNormalLarge", title); t:SetPoint("TOPLEFT", 0, 0)
    local n = K.Text(p, "GameFontDisableSmall", note); n:SetPoint("TOPLEFT", 0, -22); n:SetPoint("RIGHT", 0, 0)
    n:SetJustifyH("LEFT")
    local l = p:CreateTexture(nil, "ARTWORK"); l:SetTexture("Interface\\Buttons\\WHITE8X8")
    l:SetVertexColor(K.EDGE[1], K.EDGE[2], K.EDGE[3], 1); l:SetHeight(1)
    l:SetPoint("TOPLEFT", 0, -38); l:SetPoint("TOPRIGHT", 0, -38)
    return t, n
end

-- a banner: a soft violet-to-dark strip with a few big icons and a line of text
local function banner(p, y)
    local b = CreateFrame("Frame", nil, p)
    b:SetPoint("TOPLEFT", 0, y); b:SetPoint("TOPRIGHT", 0, y); b:SetHeight(54)
    local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(); bg:SetTexture("Interface\\Buttons\\WHITE8X8")
    if bg.SetGradient and CreateColor then
        bg:SetGradient("HORIZONTAL", CreateColor(0.22, 0.12, 0.38, 0.95), CreateColor(0.05, 0.05, 0.09, 0.95))
    else
        bg:SetVertexColor(0.14, 0.09, 0.24, 0.95)
    end
    K.Box(b, nil, { 0.36, 0.26, 0.55, 1 })
    b.icons = {}
    for i = 1, 5 do
        local t = b:CreateTexture(nil, "ARTWORK"); t:SetSize(36, 36); t:SetPoint("LEFT", 10 + (i - 1) * 40, 0)
        t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.icons[i] = t
    end
    b.big = K.Text(b, "GameFontHighlight"); b.big:SetPoint("TOPLEFT", 222, -12)
    b.small = K.Text(b, "GameFontDisableSmall"); b.small:SetPoint("TOPLEFT", 222, -30)
    return b
end

----------------------------------------------------------------------
-- Items & where
----------------------------------------------------------------------
local function itemsPage(p)
    header(p, "Items & where you use them", "Tick where each one counts: the sigil only shows what fits where you are. In an instance, right-click a row: only there.")
    -- what's on your list: add from your bags (a menu of the consumables you carry), take off with the x on a row
    local add = K.Button(p, "+ Add from your bags", 150, function(self)
        local r = R()
        if not (r and MenuUtil and MenuUtil.CreateContextMenu) then return end
        local items = r:BagChoices()
        MenuUtil.CreateContextMenu(self, function(_, root)
            root:CreateTitle(#items > 0 and "Consumables in your bags" or "No other consumables in your bags")
            for _, it in ipairs(items) do
                root:CreateButton(it.name, function() r:AddItem(it.id); C_Timer.After(0.2, function() if p:IsVisible() then p:Fill() end end) end)
            end
        end)
    end)
    add:SetPoint("TOPRIGHT", 0, 2)
    local bn = banner(p, -46)
    local preview
    local seg = K.Segments(p, { { "world", "Open world" }, { "dungeon", "Dungeons" }, { "raid", "Raids" }, { "pvp", "PvP" } }, 74,
        function(k) preview = k; p:Fill() end)
    local lbl = K.Text(p, "GameFontDisableSmall", "Try a place:"); lbl:SetPoint("TOPLEFT", 0, -112)
    seg[1]:SetPoint("LEFT", lbl, "RIGHT", 8, 0)
    local cnt = K.Text(p, "GameFontDisableSmall"); cnt:SetPoint("LEFT", seg[#seg], "RIGHT", 10, 0)

    -- what it learned: one at a time
    local lb = CreateFrame("Frame", nil, p)
    lb:SetPoint("TOPLEFT", 0, -132); lb:SetPoint("TOPRIGHT", 0, -132); lb:SetHeight(26)
    K.Box(lb, { K.GOLD[1] * 0.18, K.GOLD[2] * 0.18, K.GOLD[3] * 0.18, 1 }, K.GOLD)
    lb.t = K.Text(lb, "GameFontHighlightSmall"); lb.t:SetPoint("LEFT", 8, 0); lb.t:SetPoint("RIGHT", -170, 0)
    lb.t:SetJustifyH("LEFT"); lb.t:SetWordWrap(false)
    lb.no = K.Button(lb, "Not now", 70, function() if lb.o then R():RefuseWhere(lb.o) end; p:Fill() end)
    lb.no:SetPoint("RIGHT", -3, 0)
    lb.yes = K.Button(lb, "Set it", 80, function() if lb.o then R():AcceptWhere(lb.o); refresh() end; p:Fill() end)
    lb.yes:SetPoint("RIGHT", lb.no, "LEFT", -4, 0)

    -- column heads
    local COLX = { world = -258, dungeon = -196, raid = -134, pvp = -72 }
    local heads = CreateFrame("Frame", nil, p)
    heads:SetHeight(14)
    for _, pl in ipairs({ "world", "dungeon", "raid", "pvp" }) do
        local h = K.Text(heads, "GameFontDisableSmall", R() and R().PLACE_NAME[pl] or pl)
        h:SetPoint("CENTER", heads, "RIGHT", COLX[pl] + 8, 0)
    end
    local list = K.List(p, 30, function(row)
        K.Box(row, K.ROW, K.EDGE)
        row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(24, 24); row.icon:SetPoint("LEFT", 4, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.name = K.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("TOPLEFT", 34, -4); row.name:SetPoint("RIGHT", -290, 0)
        row.name:SetJustifyH("LEFT"); row.name:SetWordWrap(false)
        row.sub = K.Text(row, "GameFontDisableSmall"); row.sub:SetPoint("BOTTOMLEFT", 34, 4); row.sub:SetPoint("RIGHT", -290, 0)
        row.sub:SetJustifyH("LEFT"); row.sub:SetWordWrap(false)
        row.cb = {}
        for _, pl in ipairs({ "world", "dungeon", "raid", "pvp" }) do
            local c = K.Check(row, "", function(_, on) if row.item then R():SetWhere(row.item, pl, on); refresh(); p:Fill() end end)
            c:SetPoint("CENTER", row, "RIGHT", COLX[pl], 0)
            row.cb[pl] = c
        end
        row.x = VB.CloseX and VB:CloseX(row, function()
            if not row.item then return end
            if InCombatLockdown() then VB:Print("after the fight.") return end
            VB:RemoveReminder(row.item.kind .. ":" .. tostring(row.item.id)); refresh(); p:Fill()
        end)
        if row.x then row.x:ClearAllPoints(); row.x:SetPoint("RIGHT", -3, 0); row.x:SetSize(20, 20) end
        row:RegisterForClicks("RightButtonUp")
        row:SetScript("OnClick", function(self)
            local inst = R().InstName()
            if not (self.item and inst) then return end
            R():SetWhere(self.item, "only", R():Where(self.item).only ~= inst and inst or nil)
            refresh(); p:Fill()
        end)
    end, function(row, e)
        local r = R()
        local w = r:Where(e)
        row.icon:SetTexture(r.IconOf(e))
        row.name:SetText(r.NameOf(e))
        local kind = r.KIND_NAME[r.KindOf(e)] or ""
        row.sub:SetText(w.only and (kind .. "  ·  |cffffd24donly in " .. w.only .. "|r") or kind)
        for pl, c in pairs(row.cb) do c:SetChecked(w[pl] and true or false); c:SetAlpha(w.only and 0.35 or 1) end
        local fits = w.only and false or (w[preview] and true or false)
        row:SetAlpha(fits and 1 or 0.5)
    end)
    list:SetPoint("TOPLEFT", 0, -182); list:SetPoint("BOTTOMRIGHT", 0, 0)
    heads:SetPoint("BOTTOMLEFT", list, "TOPLEFT", 0, 3); heads:SetPoint("BOTTOMRIGHT", list, "TOPRIGHT", -9, 3)

    function p:Fill()
        local r = R()
        if not r then return end
        local entries = {}
        for _, e in ipairs(r:Entries()) do if not e.temp then entries[#entries + 1] = e end end
        preview = preview or r.Place()
        seg:Select(preview)
        -- the banner: your first few items, where you are now
        for i, t in ipairs(bn.icons) do
            local e = entries[i]
            t:SetTexture(e and r.IconOf(e) or nil); t:SetShown(e ~= nil)
        end
        bn.big:SetText("Where you are decides what counts")
        bn.small:SetText("Now: " .. r.PLACE_NAME[r.Place()] .. (r.InstName() and (", " .. r.InstName()) or ""))
        local n = 0
        for _, e in ipairs(entries) do
            local w = r:Where(e)
            if not w.only and w[preview] then n = n + 1 end
        end
        cnt:SetText(("the sigil counts %d of %d there"):format(n, #entries))
        local o = r:WhereOffers()[1]
        lb.o = o
        lb:SetShown(o ~= nil)
        if o then lb.t:SetText("|cffffd24dLearned:|r " .. o.text) end
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", 0, o and -182 or -152); list:SetPoint("BOTTOMRIGHT", 0, 0)
        list:SetData(entries, true)
    end
end

----------------------------------------------------------------------
-- Buffs from others
----------------------------------------------------------------------
local function givenPage(p)
    header(p, "Buffs from others", "Want: it gets a rune, and a click asks whoever gave it (or one in your group who can). Never: it shows red if someone puts it on you.")
    local list = K.List(p, 30, function(row)
        K.Box(row, K.ROW, K.EDGE)
        row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(24, 24); row.icon:SetPoint("LEFT", 4, 0)
        row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        row.name = K.Text(row, "GameFontHighlightSmall"); row.name:SetPoint("TOPLEFT", 34, -4)
        row.sub = K.Text(row, "GameFontDisableSmall"); row.sub:SetPoint("BOTTOMLEFT", 34, 4)
        row.seg = K.Segments(row, { { "want", "Want" }, { "none", "-" }, { "never", "Never" } }, 52, function(v)
            if row.item then R():SetWant(row.item.key, v ~= "none" and v or nil); refresh(); row.seg:Select(v) end
        end)
        row.seg[1]:SetPoint("RIGHT", row, "RIGHT", -128, 0)
    end, function(row, g)
        row.icon:SetTexture(R().givenIcon[g.key] or g.icon)
        row.name:SetText(g.names[1])
        row.sub:SetText((CLASS_COLOR[g.class] or "") .. (CLASS_WORD[g.class] or g.class) .. "|r" .. (g.names[2] and ("  ·  also " .. g.names[2]) or ""))
        row.seg:Select(R():Want(g.key) or "none")
    end)
    list:SetPoint("TOPLEFT", 0, -46); list:SetPoint("BOTTOMRIGHT", 0, 0)
    function p:Fill() list:SetData(R() and R().GIVEN or {}, true) end
end

----------------------------------------------------------------------
-- Asking
----------------------------------------------------------------------
local function askPage(p)
    header(p, "Asking for a buff", "Nothing is ever sent without your click, and only once every 30 seconds per buff.")
    local via = K.Choice(p, "Ask by", { { "whisper", "Whisper" }, { "party", "Party" } },
        function() return VoidBarsCharDB.askVia or "whisper" end, function(v) VoidBarsCharDB.askVia = v end)
    via:SetPoint("TOPLEFT", 0, -52)
    local n1 = K.Text(p, "GameFontDisableSmall", "Whisper: \"Kings please (1:00 left)\" to the one who gave it.  Party: \"Name, Kings please\" in party or raid chat.")
    n1:SetPoint("TOPLEFT", 0, -80); n1:SetPoint("RIGHT", 0, 0); n1:SetJustifyH("LEFT")
    local share = K.Check(p, "Share asks with VoidBars users in my group", function(_, on)
        VoidBarsCharDB.shareAsks = on or nil
        local r = R(); if r and on then r.helloAt = nil; r:Hello() end
    end)
    share:SetPoint("TOPLEFT", 0, -112)
    local n2 = K.Text(p, "GameFontDisableSmall", "Off unless you switch it on. When both of you have it on, your ask shows on their sigil (\"Vede needs Kings\") instead of a whisper, and theirs on yours. Only the buff and its time left are sent, to your group.")
    n2:SetPoint("TOPLEFT", 22, -132); n2:SetPoint("RIGHT", 0, 0); n2:SetJustifyH("LEFT"); n2:SetWordWrap(true)
    local n3 = K.Text(p, "GameFontDisableSmall", "If you can give group buffs yourself (paladin, priest, druid, mage), the sigil also lists who in your group lacks yours, out of a fight.")
    n3:SetPoint("TOPLEFT", 0, -180); n3:SetPoint("RIGHT", 0, 0); n3:SetJustifyH("LEFT"); n3:SetWordWrap(true)
    function p:Fill() via:Sync(); share:SetChecked(VoidBarsCharDB.shareAsks and true or false) end
end

----------------------------------------------------------------------
-- Look
----------------------------------------------------------------------
local function lookPage(p)
    header(p, "Look", "The sigil, or the old Reminder bar. Drag the sigil anywhere: it stays there.")
    -- on / off (GitHub voidbars#1, 12-30: "get this Sigil off of my screen with ... another tick box"); the same switch as
    -- Options "Show the consumables sigil" (the Reminder bar's enabled)
    local show = K.Check(p, "Show the sigil (untick to hide it; your action bars stay)", function(box, on)
        if InCombatLockdown() then box:SetChecked(not on); VB:Print("after the fight.") return end
        VB:BarConfig("reminder").enabled = on and true or false
        VB:RunOutOfCombat("visibility", function() VB:ApplyVisibility(); VB:ApplyBindings() end)
        refresh()
    end)
    show:SetPoint("TOPLEFT", 0, -52)
    local look = K.Choice(p, "Show as", { { "sigil", "Sigil" }, { "bar", "Bar" } },
        function() return VoidBarsCharDB.reminderLook == "bar" and "bar" or "sigil" end,
        function(v)
            if InCombatLockdown() then VB:Print("after the fight.") return end
            VoidBarsCharDB.reminderLook = v == "bar" and "bar" or nil
            VB:RebuildSmartBars(); refresh()
        end)
    look:SetPoint("TOPLEFT", 0, -84)
    local size = K.Slider(p, 300, "Sigil size", 0.6, 2.5, 0.05, function(v) return ("%.2f"):format(v) end,
        function() return tonumber(VoidBarsCharDB.sigilScale) or 1.7 end,
        function(v) VoidBarsCharDB.sigilScale = v; refresh() end)
    size:SetPoint("TOPLEFT", 0, -118)
    local back = K.Button(p, "Put the sigil back where it started", 230, function()
        local r = R()
        if InCombatLockdown() then VB:Print("after the fight.") return end
        if r and r.SG and VB.MoveReset then VB.MoveReset(r.SG) end
    end)
    back:SetPoint("TOPLEFT", 0, -166)
    function p:Fill() show:SetChecked(VB:BarConfig("reminder").enabled ~= false); look:Sync(); if size.Sync then size:Sync() end end
end

local BUILD = { items = itemsPage, given = givenPage, ask = askPage, look = lookPage }

local function build(host)
    local P = CreateFrame("Frame", nil, host)
    P:SetAllPoints()
    -- the side menu
    local side = CreateFrame("Frame", nil, P)
    side:SetPoint("TOPLEFT", 0, 0); side:SetPoint("BOTTOMLEFT", 0, 0); side:SetWidth(SIDE_W)
    K.Box(side, K.PANEL, nil)
    local sec = K.Text(side, "GameFontNormalSmall", "CONSUMABLES"); sec:SetPoint("TOPLEFT", 12, -12)
    local pages, navs, cur = {}, {}, nil
    local function pick(key)
        cur = key
        VoidBarsCharDB.consumPage = key
        for k, nv in pairs(navs) do nv:SetOn(k == key) end
        for k, pg in pairs(pages) do pg:SetShown(k == key) end
        if not pages[key] then
            local pg = CreateFrame("Frame", nil, P)
            pg:SetPoint("TOPLEFT", SIDE_W + 14, -12); pg:SetPoint("BOTTOMRIGHT", -12, 10)
            BUILD[key](pg)
            pages[key] = pg
        end
        pages[key]:Show()
        if pages[key].Fill then pages[key]:Fill() end
    end
    for i, d in ipairs(PAGES) do
        local b = CreateFrame("Button", nil, side)
        b:SetSize(SIDE_W - 12, 26); b:SetPoint("TOPLEFT", 6, -28 - (i - 1) * 30)
        b.bg = b:CreateTexture(nil, "BACKGROUND"); b.bg:SetAllPoints(); b.bg:SetColorTexture(1, 1, 1, 0)
        b.bar = b:CreateTexture(nil, "ARTWORK"); b.bar:SetTexture("Interface\\Buttons\\WHITE8X8")
        b.bar:SetVertexColor(K.A[1], K.A[2], K.A[3], 1); b.bar:SetPoint("TOPLEFT"); b.bar:SetPoint("BOTTOMLEFT"); b.bar:SetWidth(2)
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(18, 18); b.icon:SetPoint("LEFT", 8, 0)
        b.icon:SetTexture(d.icon); b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        b.t = K.Text(b, "GameFontHighlightSmall", d.label); b.t:SetPoint("LEFT", b.icon, "RIGHT", 7, 0)
        local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.06)
        function b:SetOn(on)
            self.bar:SetShown(on)
            self.bg:SetColorTexture(K.A[1], K.A[2], K.A[3], on and 0.12 or 0)
            self.t:SetTextColor(on and 1 or 0.8, on and 1 or 0.82, on and 1 or 0.86)
        end
        b:SetScript("OnClick", function() pick(d.key) end)
        navs[d.key] = b
    end
    P:SetScript("OnShow", function() pick(cur or (VoidBarsCharDB and VoidBarsCharDB.consumPage) or "items") end)
    P.Pick = pick   -- (open a page by key: the sigil menu, tests)
    return P
end

VB:AddTab({ key = "consumables", label = "Consumables", icon = "Interface\\Icons\\INV_Potion_32", build = build,
    available = function() return not (VB.partRunning and VB.partRunning.bars == false) end })   -- part of Action bars (voidbars#1)

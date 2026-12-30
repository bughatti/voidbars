-- Moved in from VoidGear (VoidBars merge stage 5, 2026-12-20): stands down while the old full VoidGear runs or the gear
-- part is off (decided at VoidBars file load, Parts.lua). The global VoidGear table keeps its name (VoidAH, VoidAsk, VoidBags read it).
local _, VB = ...
if VB and VB.partRunning and (VB.oldGear or not VB.partRunning.gear) then return end   -- (no VB table: a test loading this file alone)
-- VoidGear ForeverPlan -- the Plan tab on WoW Forever: a gear planner (the user, 2026-12-17: "wowhead has a gear
-- planner, how do we get our voidgear to be just as good", then "yes build it").
--
-- One character sheet per plan: a slot list where each slot holds the piece you plan to wear there.
--   * Click a slot: every piece the gear planner knows for it (dungeon drops, open raids' boss drops, quest rewards, set pieces,
--     vendor gear, your bags, what you wear), scored with your class's weights, best first. Click one to plan it.
--   * Drop an item on a slot (from your bags or character window). Right-click a slot: empty it.
--   * Fill best: the best piece you can get at your level in every slot (the BiS tab's search). From worn: start from
--     what you wear. Several plans per character (dungeons, raid, PvP...).
--   * Totals: the plan's stats and set bonuses next to what you wear, from the same reads the scorer uses.
-- Saved per character: VoidBarsGearCharDB.plans = { cur = n, list = { { name, items = { [slot] = { link, where, qid } } } } }.
if (select(4, GetBuildInfo()) or 0) >= 100000 then return end   -- WoW Forever only

local VG = VoidGear
local F = VG.ForeverUI
if not F then return end
local P = {}
VG.ForeverPlan = P

local GetItemInfo = C_Item.GetItemInfo
local GetItemInfoInstant = C_Item.GetItemInfoInstant
local GREY, GREEN, GOLD, ORANGE, RED = "|cff9a9aa6", "|cff66ff66", "|cffffd200", "|cffff8800", "|cffff5555"
local FONT = "Fonts\\FRIZQT__.TTF"

----------------------------------------------------------------------
-- Saved plans
----------------------------------------------------------------------
local function DB()
    VoidBarsGearCharDB = VoidBarsGearCharDB or {}
    local d = VoidBarsGearCharDB
    if type(d.plans) ~= "table" then d.plans = { cur = 1, list = {} } end
    if #d.plans.list == 0 then d.plans.list[1] = { name = "Plan 1", items = {} } end
    if not d.plans.list[d.plans.cur] then d.plans.cur = 1 end
    return d.plans
end
local function Cur()
    local d = DB()
    local p = d.list[d.cur]
    p.items = p.items or {}
    return p
end

----------------------------------------------------------------------
-- Slot rules
----------------------------------------------------------------------
local PAIR = { [11] = 12, [12] = 11, [13] = 14, [14] = 13 }
local function Loc(link) return link and select(4, GetItemInfoInstant(link)) end
local function IdOf(link) return link and (GetItemInfoInstant(link)) end

-- Can this piece go in this slot, for you? (your class can wear it; a second one-hander only with dual wield)
local function Fits(link, slot)
    local id = IdOf(link)
    if not (id and F.CanWear and F.CanWear(id)) then return false end
    local loc = Loc(link)
    local dw = F.CanDualWield and F.CanDualWield()
    if loc == "INVTYPE_WEAPONOFFHAND" then return slot == 17 and dw end
    if loc == "INVTYPE_WEAPON" and slot == 17 then return dw end
    for _, s in ipairs((F.SLOTS and F.SLOTS[loc]) or {}) do if s == slot then return true end end
    return false
end
-- the slot a piece dropped on `slot` really goes in: that slot if it fits, else the first one it fits
local function SlotFor(link, slot)
    if slot and Fits(link, slot) then return slot end
    for _, s in ipairs(F.GEAR_SLOTS or {}) do if Fits(link, s) then return s end end
end

-- "Unique" / "Unique-Equipped" on its tooltip: one per character (two of them can't fill both ring / trinket slots)
local function IsUnique(link)
    local tt = link and C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink(link)
    for _, l in ipairs((tt and tt.lines) or {}) do
        local t = l.leftText
        if type(t) == "string" and not (issecretvalue and issecretvalue(t)) and t:find("^Unique") then return true end
    end
    return false
end
-- the item version a link stands for: its id and random suffix ("of the Monkey"), without the enchant
local function Variant(link)
    local s = link and (link:match("|H(item:[^|]+)|h") or link:match("(item:[%-%d:]+)")) or nil
    return s and s:gsub("^(item:%d+):%d*", "%1:") or link
end

-- put a piece in the plan; a two-hander empties the off hand, an off-hand piece takes a two-hander out.
-- false if a Unique ring / trinket is already in the other slot (Codex Sol 12-17: an impossible plan)
local function Put(slot, link, where, qid)
    local items = Cur().items
    local other = PAIR[slot] and items[PAIR[slot]]
    if other and other.link and IdOf(other.link) == IdOf(link) and IsUnique(link) then
        VG:Print("That one is Unique: your plan already has it in the other slot.")
        return false
    end
    items[slot] = { link = link, where = where, qid = qid }
    if slot == 16 and Loc(link) == "INVTYPE_2HWEAPON" then items[17] = nil end
    if slot == 17 and items[16] and Loc(items[16].link) == "INVTYPE_2HWEAPON" then items[16] = nil end
    return true
end

local function Owned(link)
    local id = IdOf(link)
    if not id then return false end
    if IsEquippedItem and IsEquippedItem(id) then return true end
    local n = (C_Item.GetItemCount and C_Item.GetItemCount(id, true)) or 0
    return (n or 0) > 0
end

----------------------------------------------------------------------
-- Stats: the raw numbers the scorer reads (its item stats plus the Classic "Equip: +X" lines it adds), so the plan's
-- totals and its score always agree
----------------------------------------------------------------------
local SKIP = { DPS = true, WandDPS = true, WeaponDPS = true, Effects = true }   -- per weapon, not a total
local function RawStats(link, out)
    local Sc = VG.Scorer
    if not (Sc and Sc.ScoreLink and link) then return end
    local w, primary = F.Context()
    local ok, _, _, stats, ed = pcall(Sc.ScoreLink, Sc, link, w, primary)
    if not (ok and stats) then return end
    local map, have = Sc.STAT_KEY_MAP or {}, {}
    for k, v in pairs(stats) do
        local n = map[k]
        if n and type(v) == "number" then have[n] = (have[n] or 0) + v end
    end
    for n, v in pairs(have) do if not SKIP[n] then out[n] = (out[n] or 0) + v end end
    -- an "Equip: +24 Attack Power" line GetItemStats already lists is counted once (as ScoreLink does)
    for key, amt in pairs((ed and ed.classicStat) or {}) do
        local add = amt - math.min(have[key] or 0, amt)
        if add ~= 0 and not SKIP[key] then out[key] = (out[key] or 0) + add end
    end
end

-- a set of slot -> link: its score (pieces + the set bonuses they turn on), stat totals, set counts
local function Sum(links)
    local total, stats, counts = 0, {}, {}
    for _, link in pairs(links) do
        total = total + (F.Score(link) or 0)
        RawStats(link, stats)
        local sid = F.SetOf(IdOf(link))
        if sid then counts[sid] = (counts[sid] or 0) + 1 end
    end
    local w, primary = F.Context()
    for sid, n in pairs(counts) do
        local set = VG.FOREVER_SETS and VG.FOREVER_SETS[sid]
        for _, b in ipairs((set and set[3]) or {}) do
            if n >= b[1] then total = total + ((F.BonusValue(b[2], w, primary)) or 0) end
        end
    end
    return total, stats, counts
end

local function WornLinks()
    local out = {}
    for _, s in ipairs(F.GEAR_SLOTS or {}) do
        local l = GetInventoryItemLink("player", s)
        if l then out[s] = l end
    end
    return out
end
local function PlanLinks()
    local out = {}
    for s, e in pairs(Cur().items) do if e.link then out[s] = e.link end end
    return out
end

----------------------------------------------------------------------
-- Candidates: everything VoidGear's BiS search knows (F.all: better than what you wear or not), plus your bags
----------------------------------------------------------------------
local function Search(all)
    local S = VG.ForeverSetsUI
    if not (S and S.Best) then return {} end
    local cls = UnitClass("player") or ""
    local fac = UnitFactionGroup("player")
    local side = fac == "Horde" and "H" or fac == "Alliance" and "A" or ""
    F.all = all and true or nil
    local ok, cand = pcall(S.Best, UnitLevel("player") or 1, cls, side)
    F.all = nil
    return ok and cand or {}
end

local function BagLinks()
    local out = {}
    if not (C_Container and C_Container.GetContainerNumSlots) then return out end
    for bag = 0, 4 do
        for i = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local l = C_Container.GetContainerItemLink(bag, i)
            if l and Loc(l) and Loc(l) ~= "" then out[#out + 1] = l end
        end
    end
    return out
end

-- every piece for one slot, best first: { link, score, where, qid }
local function Pool(slot)
    local seen, out = {}, {}
    local function add(link, where, qid)
        -- one row per item version: a green's random suffixes are different items (Codex Sol 12-17)
        local key = Variant(link)
        if not key or seen[key] or not Fits(link, slot) then return end
        seen[key] = true
        out[#out + 1] = { link = link, score = F.Score(link) or 0, where = where, qid = qid }
    end
    local worn = GetInventoryItemLink("player", slot)
    if worn then add(worn, "what you wear") end
    local pair = PAIR[slot] and GetInventoryItemLink("player", PAIR[slot])
    if pair then add(pair, "what you wear") end
    for _, l in ipairs(BagLinks()) do add(l, "in your bags") end
    for _, list in pairs(Search(true)) do
        for _, c in ipairs(list) do
            local link = c.link or select(2, GetItemInfo(c.id))
            if link then add(link, c.where, c.qid) end
        end
    end
    table.sort(out, function(a, b) return a.score > b.score end)
    return out
end

-- Fill best: per slot the best piece the BiS search finds at your level, else what you wear there
local function FillBest()
    local cand = Search(false)
    local items = Cur().items
    wipe(items)
    -- the first usable entry; `first` (rings / trinkets) = the piece already picked for the other slot: that entry is
    -- skipped, and another copy of the same item only counts if it isn't Unique and you have two (Codex Sol 12-17: two
    -- worn copies of a plain ring left one slot empty)
    local function top(list, first)
        for _, c in ipairs(list or {}) do
            local link = c.link or select(2, GetItemInfo(c.id))
            local ok = link and c ~= (first and first.entry)
            if ok and first and IdOf(link) == IdOf(first.link) then
                local n = (C_Item.GetItemCount and C_Item.GetItemCount(IdOf(link), true)) or 0
                ok = not IsUnique(link) and n >= 2
            end
            if ok then return { link = link, where = c.where, qid = c.qid, entry = c } end
        end
    end
    for _, s in ipairs(F.GEAR_SLOTS or {}) do
        if not PAIR[s] or s < PAIR[s] then
            if PAIR[s] then
                -- rings / trinkets: the two best of the candidates for either slot and the two you wear, by score
                local list = {}
                for _, q in ipairs({ s, PAIR[s] }) do
                    for _, c in ipairs(cand[q] or {}) do list[#list + 1] = c end
                    local l = GetInventoryItemLink("player", q)
                    if l then list[#list + 1] = { link = l, where = "what you wear" } end
                end
                for _, c in ipairs(list) do c.sc = F.Score(c.link or select(2, GetItemInfo(c.id))) or 0 end
                table.sort(list, function(a, b) return a.sc > b.sc end)
                local a = top(list)
                local b = a and top(list, a)
                if a then a.entry = nil; items[s] = a end
                if b then b.entry = nil; items[PAIR[s]] = b end
            else
                local e = top(cand[s])
                if e then e.entry = nil end
                if not e then
                    local l = GetInventoryItemLink("player", s)
                    e = l and { link = l, where = "what you wear" } or nil
                end
                if e and not (s == 17 and items[16] and Loc(items[16].link) == "INVTYPE_2HWEAPON") then
                    items[s] = e
                end
            end
        end
    end
end

----------------------------------------------------------------------
-- The rows
----------------------------------------------------------------------
local STAT_NAME = { Stamina = "Stamina", Strength = "Strength", Agility = "Agility", Intellect = "Intellect",
    Spirit = "Spirit", Armor = "Armor", AttackPower = "Attack power", RangedAttackPower = "Ranged AP",
    CritPct = "Crit %", HitPct = "Hit %", SpellPower = "Spell power", Healing = "Healing", SchoolPower = "School spell dmg",
    SpellCritPct = "Spell crit %", SpellHitPct = "Spell hit %", MP5 = "Mana per 5", HP5 = "Health per 5",
    Defense = "Defense", DodgePct = "Dodge %", ParryPct = "Parry %", BlockPct = "Block %", BlockValue = "Block value",
    WeaponSkill = "Weapon skill" }
local STAT_ORDER = { "Stamina", "Strength", "Agility", "Intellect", "Spirit", "Armor", "AttackPower", "RangedAttackPower",
    "CritPct", "HitPct", "SpellPower", "Healing", "SchoolPower", "SpellCritPct", "SpellHitPct", "MP5", "HP5", "Defense",
    "DodgePct", "ParryPct", "BlockPct", "BlockValue", "WeaponSkill" }

local function Num(v)
    if math.abs(v - math.floor(v + 0.5)) < 0.05 then return ("%d"):format(math.floor(v + 0.5)) end
    return ("%.1f"):format(v)
end
local function Diff(v)
    if math.abs(v) < 0.05 then return "" end
    return (v > 0 and GREEN .. " +" or RED .. " ") .. Num(v) .. "|r"
end

P.picking = nil   -- the slot whose picker is open, or nil

local function Refresh() F:Refresh() end

local function PickerLines(slot)
    local name = (F.SLOT_NAME and F.SLOT_NAME[slot]) or "?"
    local lines = {
        { text = GOLD .. "<< Back to the plan|r", onClick = function() P.picking = nil; Refresh() end },
        { text = GREY .. "Empty this slot|r", onClick = function() Cur().items[slot] = nil; P.picking = nil; Refresh() end },
    }
    local worn = GetInventoryItemLink("player", slot)
    local wornScore = worn and F.Score(worn) or 0
    local list = Pool(slot)
    for i = 1, math.min(40, #list) do
        local c = list[i]
        local d = c.score - wornScore
        local pct = wornScore > 0 and math.floor(d / wornScore * 100 + 0.5) or nil
        local vs = pct and ((pct >= 0 and GREEN .. "+" or RED) .. (pct > 500 and "500+" or pct) .. "%|r") or GREEN .. "new|r"
        lines[#lines + 1] = { link = c.link,
            hint = "Click: put it in your plan's " .. name .. " slot",
            onClick = function() if Put(slot, c.link, c.where, c.qid) then P.picking = nil end; Refresh() end,
            text = ("%s%6s|r %5s  %s  %s%s|r"):format(GOLD, Num(c.score), vs, c.link, GREY, c.where or "") }
    end
    if #list == 0 then
        lines[#lines + 1] = { text = GREY .. ((F.IsLoading and F.IsLoading()) and "Loading item data..." or
            "Nothing the gear planner knows of fits this slot for you. Drop an item on the slot in your plan.") .. "|r" }
    end
    local note = ("%s: every piece the gear planner knows for it at your level, best first (your class's weights; %% = vs what you wear). Click one."):format(name)
    return lines, note
end

local function PlanLines()
    local plan = Cur()
    local lines = {}
    for _, slot in ipairs(F.GEAR_SLOTS or {}) do
        local e = plan.items[slot]
        local name = (F.SLOT_NAME and F.SLOT_NAME[slot]) or ""
        local worn = GetInventoryItemLink("player", slot)
        local row = { slot = slot, hint = "Click: pick from every piece the gear planner knows for this slot. Right-click: empty it. Drop an item here to put it in." }
        row.onClick = function(button)
            if button == "RightButton" then plan.items[slot] = nil else P.picking = slot end
            Refresh()
        end
        row.onDrop = function(_, link)
            if not link then return end
            local s = SlotFor(link, slot)
            if s then
                Put(s, link, Owned(link) and "you have it" or nil)
            else
                VG:Print("That can't go in your plan: your class can't wear it (or it isn't gear).")
            end
            Refresh()
        end
        if e and e.link then
            row.link = e.link
            local sc = F.Score(e.link) or 0
            local wsc = worn and F.Score(worn) or 0
            local mark = (worn and IdOf(worn) == IdOf(e.link)) and (GREY .. "worn|r")
                or (Owned(e.link) and (GREEN .. "have|r") or (ORANGE .. "need|r"))
            row.qid = e.qid
            -- what the character-tab view shows on the slot (P.ShowDoll)
            row.score, row.diff, row.where = sc, sc - wsc, e.where
            row.state = (worn and IdOf(worn) == IdOf(e.link)) and "worn" or (Owned(e.link) and "have" or "need")
            row.text = ("%s%-9s|r %s %s  %s%s|r%s  %s%s|r"):format(GREY, name, mark, e.link, GOLD, Num(sc), Diff(sc - wsc),
                GREY, e.where or "")
        elseif slot == 17 and plan.items[16] and Loc(plan.items[16].link) == "INVTYPE_2HWEAPON" then
            row.twoHand = true
            row.text = ("%s%-9s|r %s(two-hander in the main hand)|r"):format(GREY, name, GREY)
        else
            row.text = ("%s%-9s|r %s(empty: click to pick, or drop an item here)|r"):format(GREY, name, GREY)
        end
        lines[#lines + 1] = row
    end

    -- totals: the plan against what you wear
    local pScore, pStats, pSets = Sum(PlanLinks())
    local wScore, wStats, wSets = Sum(WornLinks())
    local pct = wScore > 0 and math.floor((pScore - wScore) / wScore * 100 + 0.5) or nil
    -- the score on top: below the 17 slots it was cut off by the window's edge (seen 2026-12-20)
    table.insert(lines, 1, { text = ("%sScore|r %s%s|r  %s(what you wear: %s)|r%s"):format(GOLD, GOLD, Num(pScore), GREY, Num(wScore),
        pct and ((pct >= 0 and GREEN .. "  +" or RED .. "  ") .. pct .. "%|r") or "") })
    lines[#lines + 1] = { text = " " }
    local shown, keys = {}, {}
    for _, k in ipairs(STAT_ORDER) do keys[#keys + 1] = k; shown[k] = true end
    local extra = {}
    for k in pairs(pStats) do if not shown[k] then extra[#extra + 1] = k end end
    for k in pairs(wStats) do if not shown[k] and not pStats[k] then extra[#extra + 1] = k end end
    table.sort(extra)
    for _, k in ipairs(extra) do keys[#keys + 1] = k end
    local cells = {}
    for _, k in ipairs(keys) do
        local pv, wv = pStats[k] or 0, wStats[k] or 0
        if pv ~= 0 or wv ~= 0 then
            cells[#cells + 1] = ("%s%s|r %s%s"):format(GREY, STAT_NAME[k] or k, Num(pv), Diff(pv - wv))
        end
    end
    for i = 1, #cells, 4 do
        lines[#lines + 1] = { text = "   " .. table.concat({ cells[i], cells[i + 1], cells[i + 2], cells[i + 3] }, "     ") }
    end
    -- set bonuses the plan has pieces of: which are on (green), and what you wear has of that set
    local sids = {}
    for sid in pairs(pSets) do sids[#sids + 1] = sid end
    table.sort(sids, function(a, b) return (pSets[a] or 0) > (pSets[b] or 0) end)
    for _, sid in ipairs(sids) do
        local set = VG.FOREVER_SETS and VG.FOREVER_SETS[sid]
        if set then
            local n, parts = pSets[sid], {}
            for _, b in ipairs(set[3] or {}) do
                local on = n >= b[1]
                parts[#parts + 1] = (on and GREEN or GREY) .. b[1] .. ": " .. (b[2] or ""):gsub("%.$", "") .. "|r"
            end
            lines[#lines + 1] = { text = ("   %s%s|r %d/%d %s(you wear %d)|r  %s"):format(GOLD, set[1] or "?", n, #(set[2] or {}),
                GREY, wSets[sid] or 0, table.concat(parts, "  ")) }
        end
    end
    local note = "Click a slot to pick a piece, or drop an item on it. Right-click empties it."
    return lines, note
end

function P.Lines()
    if P.picking then return PickerLines(P.picking) end
    return PlanLines()
end
P._FillBestForTest = FillBest   -- tools/cmd/vgear-plan-test

----------------------------------------------------------------------
-- The button bar (where the Gear sets tab has its tabs)
----------------------------------------------------------------------
local bar
local function Btn(parent, label, w, x, tipText, fn)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, 20)
    b:SetPoint("TOPLEFT", x, 0)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    b.bg:SetColorTexture(0.1, 0.1, 0.12, 1)
    b.text = b:CreateFontString(nil, "OVERLAY")
    b.text:SetFont(FONT, 10, "OUTLINE")
    b.text:SetPoint("CENTER")
    b.text:SetText(label)
    b:SetScript("OnEnter", function(self)
        self.bg:SetColorTexture(0, 0.3, 0.45, 1)
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(label, 1, 1, 1)
        GameTooltip:AddLine(tipText, 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) self.bg:SetColorTexture(0.1, 0.1, 0.12, 1); GameTooltip:Hide() end)
    b:SetScript("OnClick", function() fn(); Refresh() end)
    return b
end

StaticPopupDialogs["VOIDGEAR_PLAN_NAME"] = {
    text = "Name this plan:", button1 = ACCEPT or "Accept", button2 = CANCEL or "Cancel", hasEditBox = true,
    timeout = 0, whileDead = true, hideOnEscape = true,
    -- data = the plan it was opened for (switching plans meanwhile can't rename another; Codex Sol 12-17)
    OnShow = function(self, data)
        local eb = self.editBox or self.EditBox
        if eb then eb:SetText((data and data.name) or ""); eb:HighlightText() end
    end,
    OnAccept = function(self, data)
        local eb = self.editBox or self.EditBox
        local t = eb and eb:GetText() or ""
        t = t:gsub("^%s+", ""):gsub("%s+$", "")
        if t ~= "" and data then data.name = t:sub(1, 30) end
        Refresh()
    end,
    EditBoxOnEnterPressed = function(self)
        local p = self:GetParent()
        StaticPopupDialogs["VOIDGEAR_PLAN_NAME"].OnAccept(p, p.data)
        p:Hide()
    end,
}
StaticPopupDialogs["VOIDGEAR_PLAN_DELETE"] = {
    text = "Delete the plan \"%s\"?", button1 = YES or "Yes", button2 = NO or "No",
    timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(_, data)
        local d = DB()
        for i, p in ipairs(d.list) do
            if p == data then
                table.remove(d.list, i)
                if d.cur > i or d.cur > #d.list then d.cur = math.max(1, d.cur - 1) end
                break
            end
        end
        DB()
        Refresh()
    end,
}

local function Build(panel)
    bar = CreateFrame("Frame", nil, panel)
    bar:SetPoint("TOPLEFT", 14, -62)
    bar:SetSize(650, 20)
    local function step(d)
        local db = DB()
        db.cur = ((db.cur - 1 + d) % #db.list) + 1
        P.picking = nil
    end
    -- the build picker (the user, 12-21: "select a build"): your saved plans, and two ready starts
    local pick = Btn(bar, "Plans", 180, 0, "Pick one of your plans, or start one from what you wear or from the best you can get.", function() end)
    pick.text:ClearAllPoints(); pick.text:SetPoint("LEFT", 6, 0); pick.text:SetPoint("RIGHT", -16, 0)
    pick.text:SetJustifyH("LEFT"); pick.text:SetWordWrap(false)
    local arrow = pick:CreateFontString(nil, "OVERLAY"); arrow:SetFont(FONT, 10, "OUTLINE")
    arrow:SetPoint("RIGHT", -5, 0); arrow:SetText("v")
    bar.name = pick.text
    local function newPlan(name)
        local db = DB()
        db.list[#db.list + 1] = { name = name, items = {} }
        db.cur = #db.list
        P.picking = nil
    end
    pick:SetScript("OnClick", function(self)
        if not (MenuUtil and MenuUtil.CreateContextMenu) then step(1); Refresh() return end   -- no menus: next plan
        MenuUtil.CreateContextMenu(self, function(_, root)
            root:CreateTitle("Your plans")
            local db = DB()
            for i, p in ipairs(db.list) do
                root:CreateRadio(p.name or ("Plan " .. i), function() return DB().cur == i end,
                    function() DB().cur = i; P.picking = nil; Refresh() end)
            end
            root:CreateDivider()
            root:CreateTitle("Start a new plan")
            root:CreateButton("What I wear now", function()
                newPlan("What I wear")
                for sl, l in pairs(WornLinks()) do Cur().items[sl] = { link = l, where = "what you wear" } end
                Refresh()
            end)
            root:CreateButton("Best I can get at my level", function() newPlan("Best I can get"); FillBest(); Refresh() end)
            root:CreateButton("Empty", function() newPlan("Plan " .. (#DB().list + 1)); Refresh() end)
        end)
    end)
    local x = 186
    for _, b in ipairs({
        { "New", 44, "A new, empty plan (keep one for dungeons, one for raids, one for PvP...).", function()
            local db = DB()
            db.list[#db.list + 1] = { name = "Plan " .. (#db.list + 1), items = {} }
            db.cur = #db.list
            P.picking = nil
        end },
        { "Rename", 58, "Give this plan a name.", function() StaticPopup_Show("VOIDGEAR_PLAN_NAME", nil, nil, Cur()) end },
        { "Delete", 52, "Delete this plan.", function()
            if #DB().list <= 1 then wipe(Cur().items) return end   -- the last one: just empty it
            StaticPopup_Show("VOIDGEAR_PLAN_DELETE", Cur().name or "", nil, Cur())
        end },
        { "From worn", 76, "Start this plan from what you wear now.", function()
            local items = Cur().items
            wipe(items)
            for s, l in pairs(WornLinks()) do items[s] = { link = l, where = "what you wear" } end
            P.picking = nil
        end },
        { "Fill best", 70, "Every slot: the best piece you can get at your level (dungeon drops, open raids, quests, sets, vendors), or what you wear where nothing beats it.", function()
            FillBest()
            P.picking = nil
        end },
        { "Clear", 50, "Empty every slot of this plan.", function() wipe(Cur().items); P.picking = nil end },
    }) do
        Btn(bar, b[1], b[2], x, b[3], b[4])
        x = x + b[2] + 4
    end
end

----------------------------------------------------------------------
-- The character-tab view (the user, 2026-12-21: "build the character tab version"): the plan laid out like the
-- character window (C): slot squares down the left and right, the weapons under your 3D model wearing the plan, the
-- totals on the right. The squares are the plan's slot rows (PlanLines: the same click / right-click / drop rules),
-- so the list and this view can never disagree. Clicking a square opens the picker list ("<< Back to the plan").
----------------------------------------------------------------------
local SLOT_KEY = { [1] = "HeadSlot", [2] = "NeckSlot", [3] = "ShoulderSlot", [4] = "ShirtSlot", [5] = "ChestSlot",
    [6] = "WaistSlot", [7] = "LegsSlot", [8] = "FeetSlot", [9] = "WristSlot", [10] = "HandsSlot", [11] = "Finger0Slot",
    [12] = "Finger1Slot", [13] = "Trinket0Slot", [14] = "Trinket1Slot", [15] = "BackSlot", [16] = "MainHandSlot",
    [17] = "SecondaryHandSlot", [18] = "RangedSlot", [19] = "TabardSlot" }
-- the character window's order; shirt and tabard are drawn (so it reads as that window) but aren't planned
local LEFT = { 1, 2, 3, 15, 5, 4, 19, 9 }
local RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }
local BOTTOM = { 16, 17, 18 }
local SQ, GAP = 35, 4
local doll

local function EmptyIcon(slot)
    local key = SLOT_KEY[slot]
    local ok, _, tex = pcall(GetInventorySlotInfo, key or "")
    return ok and tex or "Interface\\PaperDoll\\UI-Backpack-EmptySlot"
end

local function QualityColor(link)
    local q = link and select(3, GetItemInfo(link))
    local c = q and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
    if c then return c.r, c.g, c.b end
    return 0.3, 0.3, 0.35
end

local function MakeSquare(parent, slot)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(SQ, SQ)
    b.slot = slot
    b:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
    b:SetBackdropColor(0.03, 0.03, 0.05, 1)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 2, -2); b.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    b.diff = b:CreateFontString(nil, "OVERLAY")
    b.diff:SetFont(FONT, 10, "OUTLINE"); b.diff:SetPoint("BOTTOMRIGHT", -1, 2)
    b.dot = b:CreateTexture(nil, "OVERLAY")   -- top-left: green = you have it, orange = you still need it
    b.dot:SetTexture("Interface\\Buttons\\WHITE8X8"); b.dot:SetSize(6, 6); b.dot:SetPoint("TOPLEFT", 3, -3)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b.icon); hl:SetColorTexture(1, 1, 1, 0.15)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local function drop(self)
        if not (self.row and self.row.onDrop) then return false end
        local kind, id, link = GetCursorInfo()
        if kind ~= "item" then return false end
        ClearCursor()
        self.row.onDrop(id, link)
        return true
    end
    b:SetScript("OnReceiveDrag", drop)
    b:SetScript("OnClick", function(self, button)
        if drop(self) then return end
        local r = self.row
        if not r then return end
        if IsModifiedClick("CHATLINK") and r.link then
            local ins = (ChatFrameUtil and ChatFrameUtil.InsertLink) or _G.ChatEdit_InsertLink
            if ins then ins(r.link) end
            return
        end
        if IsControlKeyDown() and r.qid and _G.VoidQuest and VoidQuest.Forever and VoidQuest.Forever.Go then
            VoidQuest.Forever:Go(r.qid) return
        end
        if r.onClick then r.onClick(button) end
    end)
    b:SetScript("OnEnter", function(self)
        local r = self.row
        GameTooltip:SetOwner(self, self.side == "left" and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
        local name = (F.SLOT_NAME and F.SLOT_NAME[self.slot]) or ""
        if not r then
            GameTooltip:SetText(name ~= "" and name or (self.slot == 4 and "Shirt" or "Tabard"), 1, 1, 1)
            GameTooltip:AddLine("Not part of a plan: it doesn't change your stats.", 0.6, 0.6, 0.65, true)
        elseif r.link then
            GameTooltip:SetHyperlink(r.link)
            local st = r.state == "worn" and (GREY .. "You wear it.|r") or r.state == "have" and (GREEN .. "You have it.|r")
                or (ORANGE .. "You still need it" .. (r.where and (": " .. r.where) or "") .. ".|r")
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine(("%sScore %s|r%s"):format(GOLD, Num(r.score or 0), Diff(r.diff or 0)) .. GREY .. " vs what you wear|r")
            GameTooltip:AddLine(st, 1, 1, 1, true)
            GameTooltip:AddLine(r.hint, 0.56, 0.84, 1, true)
            if r.qid then GameTooltip:AddLine("Ctrl-click: the way to its quest giver.", 0.56, 0.84, 1, true) end
        else
            GameTooltip:SetText(name, 1, 1, 1)
            GameTooltip:AddLine(r.twoHand and "Your plan has a two-hander in the main hand." or "Empty in this plan.", 0.6, 0.6, 0.65, true)
            GameTooltip:AddLine(r.hint, 0.56, 0.84, 1, true)
        end
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    return b
end

local function BuildDoll(panel)
    doll = CreateFrame("Frame", nil, panel)
    doll:SetPoint("TOPLEFT", 10, -104)
    doll:SetPoint("BOTTOMRIGHT", -10, 10)
    doll.sq = {}
    local colH = #LEFT * SQ + (#LEFT - 1) * GAP
    local modelX, modelW = SQ + 12, 230
    for i, slot in ipairs(LEFT) do
        local b = MakeSquare(doll, slot); b.side = "left"
        b:SetPoint("TOPLEFT", 4, -(i - 1) * (SQ + GAP))
        doll.sq[slot] = b
    end
    for i, slot in ipairs(RIGHT) do
        local b = MakeSquare(doll, slot)
        b:SetPoint("TOPLEFT", modelX + modelW + 8, -(i - 1) * (SQ + GAP))
        doll.sq[slot] = b
    end
    local bw = #BOTTOM * SQ + (#BOTTOM - 1) * 8
    for i, slot in ipairs(BOTTOM) do
        local b = MakeSquare(doll, slot)
        b:SetPoint("TOPLEFT", modelX + (modelW - bw) / 2 + (i - 1) * (SQ + 8), -(colH + 8))
        doll.sq[slot] = b
    end
    -- you, wearing the plan (drag to turn). The character window's own setup: a model scene (scene 595) whose player
    -- actor is built from your unit (your look, face, hair, form). The old dress-up model drew a stand-in orc, not
    -- you (the user, 12-21: "the char is not me"). It stays only as a fallback if the scene template is missing.
    local m
    local okScene = pcall(function() m = CreateFrame("ModelScene", nil, doll, "PanningModelSceneMixinTemplate") end)
    if not (okScene and m and m.TransitionToModelSceneID) then
        m = CreateFrame("DressUpModel", nil, doll)
        m.old = true
        m:EnableMouse(true)
        local function turn(self) self:SetFacing(self.turn0 + (GetCursorPosition() - self.turnX) / 80) end
        -- the frame script only runs while the mouse button is held on the model
        m:SetScript("OnMouseDown", function(self)
            self.turnX = GetCursorPosition(); self.turn0 = self:GetFacing() or 0
            self:SetScript("OnUpdate", turn)
        end)
        local function stop(self) self:SetScript("OnUpdate", nil) end
        m:SetScript("OnMouseUp", stop)
        m:SetScript("OnHide", stop)
    end
    m:SetPoint("TOPLEFT", modelX, 0)
    m:SetSize(modelW, colH)
    local mbg = doll:CreateTexture(nil, "BACKGROUND")
    mbg:SetPoint("TOPLEFT", m, -2, 2); mbg:SetPoint("BOTTOMRIGHT", m, 2, -2)
    mbg:SetColorTexture(0.07, 0.07, 0.1, 1)
    doll.model = m
    -- Plan / Worn: the model in the plan, or exactly as you are now (the user, 12-21: "the char is not me")
    local sw = CreateFrame("Button", nil, doll)
    sw:SetSize(84, 16)
    sw:SetPoint("TOPLEFT", m, "TOPLEFT", 4, -4)
    sw:SetFrameLevel(m:GetFrameLevel() + 5)
    sw.text = sw:CreateFontString(nil, "OVERLAY"); sw.text:SetFont(FONT, 10, "OUTLINE"); sw.text:SetPoint("LEFT")
    sw:SetScript("OnClick", function() doll.worn = not doll.worn; Refresh() end)
    sw:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText("Plan / Worn", 1, 1, 1)
        GameTooltip:AddLine("Click: show yourself in this plan, or as you are now.", 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    sw:SetScript("OnLeave", function() GameTooltip:Hide() end)
    doll.switch = sw
    -- totals beside the right column
    local tx = modelX + modelW + 8 + SQ + 16
    local function fs(size, y)
        local t = doll:CreateFontString(nil, "OVERLAY")
        t:SetFont(FONT, size, "")
        t:SetJustifyH("LEFT"); t:SetJustifyV("TOP")
        t:SetPoint("TOPLEFT", tx, y)
        return t
    end
    doll.score = fs(13, 0)
    doll.score:SetPoint("RIGHT", doll, "RIGHT", -4, 0)
    doll.statsL = fs(11, -40)
    doll.statsR = fs(11, -40)
    doll.statsR:ClearAllPoints(); doll.statsR:SetPoint("TOPLEFT", doll.statsL, "TOPLEFT", 150, 0)
    doll.sets = fs(10, -40)
    doll.sets:SetPoint("RIGHT", doll, "RIGHT", -4, 0)
    doll.sets:SetWordWrap(true)
end

local function Totals()
    local pScore, pStats, pSets = Sum(PlanLinks())
    local wScore, wStats, wSets = Sum(WornLinks())
    local pct = wScore > 0 and math.floor((pScore - wScore) / wScore * 100 + 0.5) or nil
    doll.score:SetText(("%sPlan score %s|r%s\n%sWhat you wear: %s|r"):format(GOLD, Num(pScore),
        pct and ((pct >= 0 and GREEN .. "  +" or RED .. "  ") .. pct .. "%|r") or "", GREY, Num(wScore)))
    local L, R, n = {}, {}, 0
    for _, k in ipairs(STAT_ORDER) do
        local pv, wv = pStats[k] or 0, wStats[k] or 0
        if pv ~= 0 or wv ~= 0 then
            n = n + 1
            local line = ("%s%s|r %s%s"):format(GREY, STAT_NAME[k] or k, Num(pv), Diff(pv - wv))
            if n % 2 == 1 then L[#L + 1] = line else R[#R + 1] = line end
        end
    end
    doll.statsL:SetText(table.concat(L, "\n"))
    doll.statsR:SetText(table.concat(R, "\n"))
    local sids, out = {}, {}
    for sid in pairs(pSets) do sids[#sids + 1] = sid end
    table.sort(sids, function(a, b) return (pSets[a] or 0) > (pSets[b] or 0) end)
    for _, sid in ipairs(sids) do
        local set = VG.FOREVER_SETS and VG.FOREVER_SETS[sid]
        if set then
            local cnt, parts = pSets[sid], {}
            for _, bn in ipairs(set[3] or {}) do
                parts[#parts + 1] = ((cnt >= bn[1]) and GREEN or GREY) .. bn[1] .. ": " .. (bn[2] or ""):gsub("%.$", "") .. "|r"
            end
            out[#out + 1] = ("%s%s|r %d/%d %s(you wear %d)|r\n%s"):format(GOLD, set[1] or "?", cnt, #(set[2] or {}), GREY,
                wSets[sid] or 0, table.concat(parts, "\n"))
        end
    end
    doll.sets:ClearAllPoints()
    doll.sets:SetPoint("TOPLEFT", doll.statsL, "BOTTOMLEFT", 0, -12)
    doll.sets:SetPoint("RIGHT", doll, "RIGHT", -4, 0)
    doll.sets:SetText(table.concat(out, "\n\n"))
end

-- shown = the Plan tab without a picker open; the list (scroll) shows otherwise
function P.ShowDoll(panel, scroll, shown)
    if not shown then
        if doll then doll:Hide() end
        if scroll then scroll:Show() end
        return
    end
    if not doll then BuildDoll(panel) end
    if scroll then scroll:Hide() end
    local rows = PlanLines()
    local bySlot = {}
    for _, r in ipairs(rows) do if r.slot then bySlot[r.slot] = r end end
    for slot, b in pairs(doll.sq) do
        local r = bySlot[slot]
        b.row = r
        local link = r and r.link
        if link then
            b.icon:SetTexture(C_Item.GetItemIconByID(IdOf(link)) or EmptyIcon(slot))
            b.icon:SetDesaturated(false); b.icon:SetAlpha(1)
            b:SetBackdropBorderColor(QualityColor(link))
            local d = r.diff or 0
            b.diff:SetText(math.abs(d) < 0.5 and "" or ((d > 0 and GREEN .. "+" or RED) .. Num(d) .. "|r"))
            b.dot:SetShown(r.state ~= "worn")
            if r.state == "have" then b.dot:SetVertexColor(0.4, 1, 0.4) else b.dot:SetVertexColor(1, 0.53, 0) end
        else
            b.icon:SetTexture(EmptyIcon(slot))
            b.icon:SetDesaturated(true); b.icon:SetAlpha(r and 0.7 or 0.35)
            b:SetBackdropBorderColor(0.22, 0.24, 0.29, 1)
            b.diff:SetText(r and r.twoHand and (GREY .. "2H|r") or "")
            b.dot:Hide()
        end
    end
    -- the model: you as you are, then every planned piece tried on
    local m = doll.model
    local who = m
    if m.old then
        m:SetUnit("player")
    else
        if not m.sceneSet then
            m:TransitionToModelSceneID(595, CAMERA_TRANSITION_TYPE_IMMEDIATE, CAMERA_MODIFICATION_TYPE_DISCARD, true)
            m.sceneSet = true
        end
        who = m:GetPlayerActor()
        if who then
            local alt = C_PlayerInfo and C_PlayerInfo.GetAlternateFormInfo and select(2, C_PlayerInfo.GetAlternateFormInfo())
            who:SetModelByUnit("player", GetSheathState() == 1, true, false, not alt)
            if Enum and Enum.ModelBlendOperation then who:SetAnimationBlendOperation(Enum.ModelBlendOperation.None) end
        end
    end
    -- only the pieces that differ from what you wear are tried on (the model already wears yours: trying a worn piece on
    -- again drew it the dress-up way, a hidden helm or cloak included; the user 12-21: "if from worn its wrong"),
    -- and a helm / cloak only when you show yours
    if who and not doll.worn then
        local hide = { [1] = ShowingHelm and not ShowingHelm(), [15] = ShowingCloak and not ShowingCloak() }
        -- weapons: the scene's actor wants the hand for each (without it the planned main / off hand weren't put on;
        -- the user 12-21: "its not showing the new weapons"). A tried-on ranged weapon goes in the hands over the
        -- melee ones (12-21: a gun in the hands), so it's left to its square, not the model.
        local HAND = { [16] = "MAINHANDSLOT", [17] = "SECONDARYHANDSLOT" }
        for _, slot in ipairs(F.GEAR_SLOTS or {}) do
            local r = bySlot[slot]
            local worn = GetInventoryItemLink("player", slot)
            local same = worn and r and r.link and Variant(worn) == Variant(r.link)
            if r and r.link and not same and not hide[slot] and not (slot == 18 and not m.old) then
                if HAND[slot] and not m.old then pcall(who.TryOn, who, r.link, HAND[slot])
                else pcall(who.TryOn, who, r.link) end
            end
        end
    end
    -- weapons drawn, so the planned ones show in the hands (not on the hip / back)
    if who and not m.old and who.SetSheathed then pcall(who.SetSheathed, who, false) end
    doll.switch.text:SetText(doll.worn and (GREY .. "Plan|r | |cffffffffWorn|r") or ("|cffffffffPlan|r | " .. GREY .. "Worn|r"))
    Totals()
    doll:Show()
end

function P.ShowBar(panel, shown)
    if not shown then
        if bar then bar:Hide() end
        return
    end
    if not bar then Build(panel) end
    local db = DB()
    bar.name:SetText(("%s |cff9a9aa6(%d/%d)|r"):format(Cur().name or "Plan", db.cur, #db.list))
    bar:Show()
end

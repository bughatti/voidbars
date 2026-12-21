----------------------------------------------------------------------
-- VoidBars — setups that follow VoidSequencer's activity: Dungeon, PvP, Farming (the user, 2026-11-27: "when i
-- select pvp it swaps gear and my naga buttons 2-7 and shift 1-7, 1 will stay the sequancer"; 2026-12-05: "i like
-- the idea of dungeon, pvp and farming with the ability in dungeon to switch between st and aoe, i just need it
-- clean, not confusing").
--
-- One setup per activity, per character: "pve" (Dungeon: its Single Target and AoE alike), "raid", "pvp", "farm".
-- Raid (the user, 2026-12-14: "my primary talents is for sub for raid, we dont have a button for it and it needs to
-- switch talents and bars"): the first time you pick it, the talent spec none of your other setups uses goes on.
-- Each holds:
--   actions  what sits behind keys 2-7 and Shift 1-7: every page those keys can show (keys 2-7 on the main bar also
--            flip to the stealth / form pages), read from your bindings, so it follows wherever you bound them
--   gear     every worn piece but shirt and tabard (an empty slot is left as it is, never stripped)
--   spec     with dual spec: which talent spec was on when you left it; switching to it activates that spec first
--            (12-06; see "Talents" below)
-- Picking another activity on VoidSequencer's switch saves the setup you're leaving and puts that one on. The first
-- time into an activity nothing changes: set up your keys and gear, and the next switch saves them. ST <-> AoE never
-- swaps. Key 1 is VoidSequencer's own binding and is never touched; its rotation follows the activity by itself.
-- Out of combat only (placing actions and changing armor are blocked in combat): a switch in a fight swaps the
-- moment it ends. Without VoidSequencer there's no activity to follow and nothing happens.
-- VoidBarsCharDB.modeSets = { pve = {actions, gear}, pvp = {...}, farm = {...} }, VoidBarsCharDB.modeCur = the one on.
-- (The named setups and "Bars:" dropdown of 12-03, never released, became the Farming setup: see Migrate.)
----------------------------------------------------------------------
local _, VB = ...

local M = {}
VB.ModeSwap = M

M.KEYS = { "2", "3", "4", "5", "6", "7", "SHIFT-1", "SHIFT-2", "SHIFT-3", "SHIFT-4", "SHIFT-5", "SHIFT-6", "SHIFT-7" }
local GEAR = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }   -- no shirt (4) / tabard (19)
local MAIN_PAGES = { 1, 7, 8, 9, 10 }   -- bar1: normal, stealth / forms (Bars.lua PageDriver)
local Equip = (C_Item and C_Item.EquipItemByName) or EquipItemByName

-- the action slots behind M.KEYS: "MULTIACTIONBAR1BUTTON3" -> bar2 page 6 -> slot 63
function M.Slots()
    local slots, seen = {}, {}
    local function add(s) if s >= 1 and s <= 180 and not seen[s] then seen[s] = true; slots[#slots + 1] = s end end
    for _, key in ipairs(M.KEYS) do
        local cmd = GetBindingAction(key) or ""
        for _, def in ipairs(VB.BAR_DEFS) do
            local n = def.bind and def.page and tonumber((cmd:match("^" .. def.bind .. "(%d+)$")))
            if n and n >= 1 and n <= 12 then
                for _, page in ipairs(def.paging and MAIN_PAGES or { def.page }) do add((page - 1) * 12 + n) end
            end
        end
    end
    table.sort(slots)
    return slots
end

-- riding gear on for a ride (MountGear.lua) isn't part of a setup: what it replaced is
local function worn()
    local g = {}
    local ride = VoidBarsCharDB and VoidBarsCharDB.mountSaved or {}
    local mg = VB.MountGear
    for _, slot in ipairs(GEAR) do
        local r = ride[slot]
        if r and r.back ~= nil then g[slot] = r.back or false else g[slot] = GetInventoryItemLink("player", slot) or false end
        -- riding gear still on without a ride record (the user's PvP setup of 11-28 held spurred boots, riding gloves
        -- and Carrot on a Stick, so PvP mode put them on): leave the slot out (false = not swapped) rather than save it
        local link = g[slot]
        if link and mg and mg.IsRiding and mg.IsRiding(link, function() return C_TooltipInfo.GetHyperlink(link) end) then
            g[slot] = false
        end
    end
    return g
end

-- Talents (the user, 12-06: "yes add it to the switch"; his Subtlety spec with Dirty Tricks is for PvP AND farming, his
-- Dungeon one is Combat): each setup also keeps which of your two talent specs was on when you left it, and switching
-- to it activates that spec first (Blizzard's own Activate button calls C_SpecializationInfo.SetActiveSpecGroup, not
-- protected in the Forever 1.60.1 source; a 5 sec cast). Keys and gear go on once the cast is done (a spec change can
-- bring its own action bars). It didn't start, you moved, a fight broke it: keys and gear still go on, you're told.
local SPEC_CAST = { [63644] = true, [63645] = true }   -- Activate Secondary / Primary Spec
local function specNow()
    local SI = C_SpecializationInfo
    local g = SI and SI.GetActiveSpecGroup and SI.GetActiveSpecGroup()
    return type(g) == "number" and g or nil
end
local function dualSpec() return GetNumSpecGroups and (GetNumSpecGroups() or 0) > 1 or false end
local function specName(g) return g == 1 and "Primary" or "Secondary" end
M.SpecNow, M.DualSpec = specNow, dualSpec

-- Party frames and nameplates are part of a setup too (merge stage 6, 2026-12-21: "a Setup switches ... frames, plates,
-- rotation together"): a copy of every setting of each part that runs inside VoidBars. A setup saved before keeps
-- them as they are until you leave it once (nil = not part of it yet).
local function deep(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = deep(x) end
    return t
end
local PART_SETTINGS = {
    frames = function() return VB.Frames, VB.Frames and VB.Frames.DEFAULTS, "VoidBarsFramesDB" end,
    plates = function() return VB.Plates, VB.Plates and VB.Plates.DEFAULTS, "VoidBarsPlatesDB" end,
}
local function partCopy(part)
    local mod, defaults, dbName = PART_SETTINGS[part]()
    local live = _G[dbName]
    if not (mod and defaults and type(live) == "table" and VB.partRunning and VB.partRunning[part]) then return nil end
    local t = {}
    for k in pairs(defaults) do if live[k] ~= nil then t[k] = deep(live[k]) end end
    return t
end
-- put a part's saved settings back (a key the setup doesn't have goes back to its default); true when it did
local function partApply(part, saved)
    if type(saved) ~= "table" then return false end
    local mod, defaults, dbName = PART_SETTINGS[part]()
    local live = _G[dbName]
    if not (mod and defaults and type(live) == "table" and VB.partRunning and VB.partRunning[part]) then return false end
    for k in pairs(defaults) do live[k] = deep(saved[k]) end
    if part == "frames" then
        if mod.Relayout then pcall(mod.Relayout, mod) end
        if mod.ApplyBindings then pcall(mod.ApplyBindings, mod) end   -- the cleanse squares follow showCleanse
    elseif mod.RefreshAll then
        pcall(mod.RefreshAll, mod, true)
    end
    return true
end
M.PartCopy, M.PartApply = partCopy, partApply   -- (tools/cmd/vbars-setups-test)

function M.Snapshot()
    local s = { saved = time(), actions = {}, gear = worn(), spec = dualSpec() and specNow() or nil,
        frames = partCopy("frames"), plates = partCopy("plates") }
    for _, slot in ipairs(M.Slots()) do s.actions[slot] = VB.DescribeSlot(slot) or false end
    return s
end

local function inBags(link)
    local id = link and tonumber((link:match("item:(%d+)")))
    local same
    for bag = 0, (NUM_BAG_SLOTS or 4) do
        for s = 1, C_Container.GetContainerNumSlots(bag) do
            local l = C_Container.GetContainerItemLink(bag, s)
            if l == link then return true end
            if l and id and tonumber((l:match("item:(%d+)"))) == id then same = true end
        end
    end
    return same
end

-- put a saved setup on; returns placed, cleared, pieces, missing (names), away
-- away = { [slot] = { want = the setup's piece, had = what that slot held instead } } for the pieces that weren't in
-- your bags (in the bank, mailed...): leaving the setup keeps them in it unless you changed that slot yourself (the
-- user's PvP setup, 12-07: its PvP pieces were in the bank, and leaving PvP saved his PvE gear over them).
-- keysOnly: the keys, not the gear (the recheck after a talent switch: Sol 12-07, gear you changed in those seconds
-- was put back)
function M.Apply(set, keysOnly)
    local placed, cleared, pieces, missing, away = 0, 0, 0, {}, {}
    local wornNow
    ClearCursor()
    -- only slots your keys use now: rebinding since the save must not land old buttons on other keys (Codex 11-27)
    local now = {}
    for _, s in ipairs(M.Slots()) do now[s] = true end
    for slot, want in pairs(set.actions or {}) do
        want = want or nil
        local have = VB.DescribeSlot(slot)
        local skip = not now[slot] or (want and want.skip) or (have and have.skip)
        if not skip and not VB.SameEntry(want, have) then
            if want then
                if VB.PickupEntry(want) then PlaceAction(slot); placed = placed + 1 end
            elseif have then
                ClearCursor()
                PickupAction(slot)
                cleared = cleared + 1
            end
            ClearCursor()
        end
    end
    -- main hand before off hand (a new main hand can push the off hand off)
    for _, slot in ipairs(keysOnly and {} or GEAR) do
        local link = set.gear and set.gear[slot]
        if link and GetInventoryItemLink("player", slot) ~= link then
            -- worn in another slot (rings, trinkets or weapons the other way round): swap the two, like dragging it
            -- on the character sheet (Codex 11-27: both were "not in your bags" and nothing moved)
            local from
            for _, o in ipairs(GEAR) do
                if o ~= slot and GetInventoryItemLink("player", o) == link then from = o break end
            end
            if from then
                ClearCursor()
                PickupInventoryItem(from)
                PickupInventoryItem(slot)
                ClearCursor()
                pieces = pieces + 1
            elseif inBags(link) then
                Equip(link, slot)
                pieces = pieces + 1
            else
                missing[#missing + 1] = link
                wornNow = wornNow or worn()
                away[slot] = { want = link, had = wornNow[slot] or false }
            end
        end
    end
    ClearCursor()
    -- party frames and nameplates (a setup saved before they were part of one leaves them as they are)
    local parts = {}
    if not keysOnly then
        if partApply("frames", set.frames) then parts[#parts + 1] = "party & raid frames" end
        if partApply("plates", set.plates) then parts[#parts + 1] = "nameplates" end
    end
    return placed, cleared, pieces, missing, away, parts
end

local function db()
    VoidBarsCharDB.modeSets = VoidBarsCharDB.modeSets or {}
    return VoidBarsCharDB
end

M.LABEL = { pve = "Dungeon", raid = "Raid", pvp = "PvP", farm = "Farming" }
-- VoidSequencer offers its Raid activity only when this is set (an older VoidBars would treat Raid as Dungeon)
VB.RAID_SETUP = true
local function label(key) return M.LABEL[key] or key end
M.Label = label

-- VoidSequencer's activity -> our setup key; nil without VoidSequencer. Its 1.4.x only knows PvP (IsPvpMode).
local function seqSet()
    local api = _G.VoidSequencerAPI
    if not api then return nil end
    if api.Activity then
        local a = api.Activity()
        return (a == "pvp" and "pvp") or (a == "farm" and "farm") or (a == "raid" and "raid") or "pve"
    end
    if api.IsPvpMode then return api.IsPvpMode() and "pvp" or "pve" end
    return nil
end
M.SeqSet = seqSet

-- The unreleased named setups (12-03, the "Bars:" dropdown; only the user ever had them): the first one that ran the
-- farming rotation becomes the Farming setup. Every other one is KEPT, out of the way, in VoidBarsCharDB.oldSetups
-- (nothing is thrown away; Codex 12-05: a setup someone named "farm" sat on the new Farming key). The setups' saved
-- key-1 rotation (rot) is gone: the activity decides key 1 now.
function M.Migrate()
    local d = db()
    if d.modeNames then
        local farm, curNamed
        for _, n in ipairs(d.modeNames) do
            if n == d.modeCur then curNamed = true end   -- the one on was a named setup (even one called "farm")
            local s = d.modeSets[n]
            if s then
                d.modeSets[n] = nil
                if not farm and type(s.rot) == "string" and s.rot:find(":Farming$") then
                    farm = s
                else
                    d.oldSetups = d.oldSetups or {}
                    d.oldSetups[n] = s
                end
            end
        end
        if farm then d.modeSets.farm = farm end
        -- a named setup was on: what you wear now belongs to whatever VoidSequencer's switch says at the first sync
        -- (first-run rule: nothing swaps, nothing saved over). The old code only swapped on PvP changes, so a named
        -- setup could stay "on" while you played something else: the user's was BRDFarm while he ran dungeons with his
        -- Mutilate keys (12-05); treating BRDFarm as still on would have saved those over it and pulled the old
        -- Dungeon setup on mid-run.
        if curNamed then d.modeCur = nil end
        d.modeNames = nil
    end
    d.modeSeq = nil
    for _, s in pairs(d.modeSets) do if type(s) == "table" then s.rot = nil end end
end

-- the talent swap under way: { want, token, started, done }. M.busy covers it until keys and gear are on, so no
-- switch saves a half-done setup meanwhile (the switch is read again when it's over).
local wait
local sw = CreateFrame("Frame")
local function endWait(ok)
    local w = wait
    if not w then return end
    wait = nil
    sw:UnregisterAllEvents()
    w.done(ok or specNow() == w.want)
end
sw:SetScript("OnEvent", function(_, event, unit, _, spellID)
    if not wait then return end
    if event == "ACTIVE_TALENT_GROUP_CHANGED" then
        if specNow() == wait.want then endWait(true) end
    elseif unit == "player" and SPEC_CAST[spellID] then
        if event == "UNIT_SPELLCAST_START" then
            wait.started = true
        elseif event == "UNIT_SPELLCAST_INTERRUPTED" or event == "UNIT_SPELLCAST_FAILED" then
            endWait(false)
        end
    end
end)

local function swapSpec(want, done)
    local token = {}
    wait = { want = want, token = token, done = done }
    for _, e in ipairs({ "ACTIVE_TALENT_GROUP_CHANGED", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_INTERRUPTED",
        "UNIT_SPELLCAST_FAILED" }) do sw:RegisterEvent(e) end
    C_SpecializationInfo.SetActiveSpecGroup(want)
    -- never started (the game said no): 3 sec; started but no change came: 12 sec (the cast is 5)
    C_Timer.After(3, function() if wait and wait.token == token and not wait.started then endWait(false) end end)
    C_Timer.After(12, function() if wait and wait.token == token then endWait(false) end end)
end

local function putOn(target, set, note)
    local placed, cleared, pieces, missing, away, parts = M.Apply(set)
    VoidBarsCharDB.away = next(away) and { key = target, slots = away } or nil
    -- other pieces moved too: a swap can still change a slot whose piece is away (Sol 12-07: ring A in the bank for
    -- slot 11, which held B, and B wanted in 12: 11 ends up holding 12's old ring). What the slot holds is read once
    -- the moves are done; until then (had = nil) leaving keeps the setup's piece.
    if next(away) and pieces > 0 then
        for _, a in pairs(away) do a.had = nil end
        C_Timer.After(1.5, function()
            local cur = VoidBarsCharDB.away
            if not (cur and cur.slots == away) then return end
            local w = worn()
            for slot, a in pairs(away) do if a.had == nil then a.had = w[slot] or false end end
        end)
    end
    VB:Print(("%s setup on: %d buttons placed, %d cleared, %d gear pieces%s%s%s."):format(label(target), placed, cleared,
        pieces, (parts and #parts > 0) and (", " .. table.concat(parts, " and ")) or "", #missing > 0 and (", not in your bags (they stay in the setup): " .. table.concat(missing, ", ")) or "",
        note or ""))
end

-- For VoidSequencer (12-07): may an activity stand while the talents its rotation needs aren't on? Yes when its setup
-- keeps talents of its own that switching to it activates: on the way in, during the cast, once they're on (before the
-- spellbook catches up), and after a cast that failed (you're told to activate them). A change you make by hand while
-- in it isn't one of those: key 1 drops to Dungeon then, as before. -> the spec number, or nil
function M.TalentsFor(key)
    local d = VoidBarsCharDB
    local set = d and d.modeSets and d.modeSets[key]
    if not (set and set.spec and dualSpec()) then return nil end
    if d.modeCur ~= key or set.spec == specNow() or M.busy or (d.specMissed and d.specMissed.key == key) then
        return set.spec
    end
    return nil
end
-- VoidSequencer's activity name ("dungeon" | "raid" | "pvp" | "farm") -> "Primary" / "Secondary", or nil
function VB.ActivityTalents(act)
    local g = M.TalentsFor((act == "pvp" and "pvp") or (act == "farm" and "farm") or (act == "raid" and "raid") or "pve")
    return g and specName(g) or nil
end
-- whether those talents are the ones on right now (then nothing is "activated" by picking it: 12-14, the menu said
-- "activates your Secondary talents" for Farming while Secondary was on)
function VB.ActivityTalentsOn(act)
    local g = M.TalentsFor((act == "pvp" and "pvp") or (act == "farm" and "farm") or (act == "raid" and "raid") or "pve")
    return g ~= nil and g == specNow()
end

-- A spec's own bars load a moment after its talents go on and land over the keys (12-07). After a switch, the setup's
-- keys (not its gear) are checked again 3 sec later. Until then the setup is "settling": leaving it saves its own
-- keys, not the late bars (Sol 12-07). `after` = sec before the first check (the bars still to come).
local settling   -- { key, set, token }
local function settle(target, set, spec, after)
    local d = VoidBarsCharDB
    local token = {}
    settling = { key = target, set = set, token = token }
    local function check(final)
        if not (settling and settling.token == token) then return end
        if M.busy or d.modeCur ~= target or d.modeSets[target] ~= set then settling = nil return end
        VB:RunOutOfCombat("modeswap-recheck", function()
            if not (settling and settling.token == token) then return end
            if M.busy or d.modeCur ~= target or d.modeSets[target] ~= set then settling = nil return end
            local placed, cleared = M.Apply(set, true)   -- keys only, only what differs; quiet unless it fixed something
            if placed + cleared > 0 then
                VB:Print(("%s setup: %d keys put back (your %s talents' own bars came in late)."):format(
                    label(target), placed + cleared, specName(spec)))
            end
            if final then settling = nil end
        end)
    end
    if after then C_Timer.After(after, check) end
    C_Timer.After((after or 0) + 3, function() check(true) end)
end

-- With dual spec: the spec no setup but target keeps (and that isn't on now), when exactly one is in use; else nil
function M.UnusedSpec(d, target)
    if not dualSpec() then return nil end
    local used = {}
    for k, s in pairs(d.modeSets or {}) do
        if k ~= target and type(s) == "table" and s.spec then used[s.spec] = true end
    end
    local free
    if used[1] and not used[2] then free = 2 elseif used[2] and not used[1] then free = 1 end
    if free and free ~= specNow() then return free end
    return nil
end

-- save the setup you're leaving, put the other on (out of combat; called inside RunOutOfCombat)
local function switchNow(d, target)
    if M.busy or not target or d.modeCur == target then return end
    if d.modeCur then
        local snap = M.Snapshot()
        if settling and settling.key == d.modeCur and settling.set == d.modeSets[d.modeCur] then
            snap.actions = settling.set.actions   -- its keys hadn't settled yet: what's on them now are the late bars
        end
        settling = nil
        -- its talent swap failed and you haven't changed talents since: it keeps the spec it wanted, not the one that
        -- happened to stay on (Sol 12-06: a pick mid-cast + an interrupt saved Dungeon's talents into PvP)
        local miss = d.specMissed
        if miss and miss.key == d.modeCur then snap.spec = miss.spec end
        -- its pieces that weren't in your bags stay in it, where the slot still holds what it held instead
        local away = d.away
        if away and away.key == d.modeCur and type(away.slots) == "table" then
            for slot, a in pairs(away.slots) do
                if a.had == nil or (snap.gear[slot] or false) == (a.had or false) then snap.gear[slot] = a.want end
            end
        end
        -- a part that's off now (or its old addon runs it) keeps what the setup had for it
        local old = d.modeSets[d.modeCur]
        if type(old) == "table" then
            snap.frames = snap.frames or old.frames
            snap.plates = snap.plates or old.plates
        end
        d.modeSets[d.modeCur] = snap
    end
    d.specMissed, d.away = nil, nil
    local set = d.modeSets[target]
    local was = d.modeCur
    d.modeCur = target
    if VB.RefreshWindow then VB:RefreshWindow() end   -- the open window's Setup row and "saved in setup" title
    if not set then
        -- Raid, the first time: the talent spec none of your other setups uses (Vede: Dungeon, PvP and Farming all on
        -- Secondary, Primary = his raid talents). Then you set its keys and gear, and leaving saves them.
        local other = target == "raid" and M.UnusedSpec(d, target)
        if other then
            M.busy = true
            VB:Print(("%s setup: first time. Activating your %s talents, the ones none of your other setups use (5 sec, stand still)."):format(
                label(target), specName(other)))
            swapSpec(other, function(ok)
                if not ok then d.specMissed = { key = target, spec = other } end
                local function finish()
                    VB:RunOutOfCombat("modeswap-talents", function()
                        M.busy = nil
                        if ok then
                            VB:Print(("%s setup: your %s talents are on. Put your %s keys and gear on now; switching away saves them%s."):format(
                                label(target), specName(other), label(target), was and (" and puts your " .. label(was) .. " setup on") or ""))
                        else
                            VB:Print(("%s setup: your talents did NOT switch: activate your %s talents yourself (talent window, N), then set your %s keys and gear."):format(
                                label(target), specName(other), label(target)))
                        end
                        M.Sync()   -- the switch was moved meanwhile
                    end)
                end
                -- the spec's own bars load a moment after the switch: busy until then, so a pick made during the cast
                -- can't save the old talents' keys as Raid's (Sol review)
                if ok then C_Timer.After(1.5, finish) else finish() end
            end)
            return
        end
        VB:Print(("%s setup: first time. Put your %s keys, gear%s on now; switching away saves them%s."):format(
            label(target), label(target), dualSpec() and " and talents" or "",
            was and (" and puts your " .. label(was) .. " setup on") or ""))
        return
    end
    local want, have = dualSpec() and set.spec, specNow()
    if not (want and have and want ~= have) then
        -- a setup saved before talents were kept: the ones on when you leave it are kept from then on
        putOn(target, set, (dualSpec() and not set.spec) and
            ("; talents stay as they are (the ones on when you leave " .. label(target) .. " are kept for it)") or nil)
        return
    end
    M.busy = true
    VB:Print(("%s setup: activating your %s talents first (5 sec, stand still)."):format(label(target), specName(want)))
    swapSpec(want, function(ok)
        if not ok then d.specMissed = { key = target, spec = want } end
        -- Each spec keeps its own action bars, and the game loads them a moment AFTER the switch (12-07: Cold Blood
        -- came back on key 1 after VoidSequencer had taken it off): the keys go on once they've settled, and are
        -- checked again a few seconds later in case the load came late.
        local function finish()
            -- a fight broke the cast: keys and gear go on when it ends
            VB:RunOutOfCombat("modeswap-talents", function()
                M.busy = nil
                putOn(target, set, ok and (", " .. specName(want) .. " talents") or
                    ("; your talents did NOT switch: activate your " .. specName(want) .. " talents yourself (talent window, N)"))
                if ok then settle(target, set, want) end
                M.Sync()   -- the switch was moved meanwhile
            end)
        end
        if ok then C_Timer.After(1.5, finish) else finish() end   -- no new bars come when it failed
    end)
end

-- VoidSequencer's activity was set (a pick, ST <-> AoE, the login push): put its setup on when it differs. In a fight
-- it waits; the activity is read again when the fight ends, so picking and picking back inside one fight does nothing.
function M.Sync()
    if not VoidBarsCharDB or M.busy then return end   -- a talent swap is on: its end calls Sync again
    local want = seqSet()
    if not want then return end
    local d = db()
    if not d.modeCur then d.modeCur = want return end   -- first run: what you wear now belongs to this activity
    if d.modeCur == want then return end
    VB:RunOutOfCombat("modeswap", function() switchNow(d, seqSet()) end)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
f:SetScript("OnEvent", function(_, event)
    -- talents changed (by hand, or a late swap): the setup on keeps whatever you have when you leave it
    if event == "ACTIVE_TALENT_GROUP_CHANGED" then
        local d = VoidBarsCharDB
        if not d then return end
        -- the cast failed and you activated the setup's talents yourself, as told: their bars load over its keys like
        -- after our own switch, so its keys go back the same way (Sol 12-07)
        local miss = d.specMissed
        if miss and not M.busy and miss.key == d.modeCur and miss.spec == specNow() and d.modeSets then
            local set = d.modeSets[miss.key]
            if set then settle(miss.key, set, miss.spec, 1.5) end
        end
        d.specMissed = nil
        return
    end
    if VoidBarsCharDB then M.Migrate() end
    local api = _G.VoidSequencerAPI
    if not (api and api.OnModeChange) then return end
    api.OnModeChange(M.Sync)
    -- the activity as it stands after login (VoidSequencer pushes it again when its rotation loads)
    C_Timer.After(3, M.Sync)
end)

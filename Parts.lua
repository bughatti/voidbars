----------------------------------------------------------------------
-- VoidBars parts (the merge, 2026-12-20). VoidBars becomes ONE addon for your character in a fight: bars, rotation key,
-- party and raid frames, nameplates, gear. The user: "taking 4 addons and shoving them into 1 download is not properly
-- combining" and "users may not want all the other pieces ... the ability for a person to check and uncheck which pieces
-- they want to keep".
--
-- A part is either INSIDE VoidBars (its code moved in, stage by stage: VB.PART_MOVED[key]) or still its OWN addon
-- (VoidFrames, VoidPlates, VoidSequencer, VoidGear) until it moves. The Home tab's checkboxes work for both:
--   inside   on / off saved here per character (VoidBarsCharDB.parts); an off part makes no frames and runs nothing
--   own      the game's own addon switch for this character (C_AddOns.EnableAddOn / DisableAddOn)
-- Either way a change takes a /reload ("Reload now"). Turning a part off never deletes its settings.
----------------------------------------------------------------------
local _, VB = ...

VB.PARTS = {
    { key = "bars", label = "Action bars", icon = "Interface\\Icons\\Spell_Shadow_Shadesofdarkness",
      desc = "Your action bars, the bars that fill themselves (consumables, reminder, travel, professions, pets, PvP) and riding gear." },
    { key = "rotation", label = "Rotation key", old = "VoidSequencer", icon = "Interface\\Icons\\Ability_Rogue_SliceDice",
      desc = "One key that casts your rotation, with talent builds for every spec." },
    { key = "frames", label = "Party & raid frames", old = "VoidFrames", icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing02",
      desc = "Clean group frames with click casting on any mouse button." },
    { key = "plates", label = "Nameplates", old = "VoidPlates", icon = "Interface\\Icons\\Spell_Shadow_Shadowform",
      desc = "Readable enemy nameplates: who's casting, what to kick and who it's aimed at." },
    { key = "gear", label = "Gear sets and plan", old = "VoidGear", icon = "Interface\\Icons\\INV_Chest_Chain_04",
      desc = "Your best gear, upgrades, gear sets and a gear plan." },
}
VB.PART_MOVED = { bars = true, frames = true, plates = true, rotation = true, gear = true }   -- the parts whose code lives inside VoidBars now
VB.OLD_STUB = { VoidFrames = 2, VoidPlates = 2, VoidSequencer = 2, VoidGear = 2 }   -- from this version on the old addon is only a stub that hands its settings over
VB.partRunning = {}               -- what runs this session (fixed at load: a change needs a reload)
-- "## LoadSavedVariablesFirst: 1" (VoidBars.toc; measured on WoW Forever 12-20: the saved data is there before the files run):
-- the parts are decided right here, at file load (end of this file), so a part'"'"'s files can stand down on their first
-- line. The rotation key needs that: VoidSequencer'"'"'s code builds its secure key-1 button while it loads.
VB.svFirst = type(VoidBarsCharDB) == "table"

-- The old FULL addon (before its stub version) is installed and on for this character: the part's copy inside VoidBars
-- stays idle at file load so nothing runs twice (same idea as VoidDungeon -> VoidMap). Read at file load: the addon list
-- and its versions are known then; the files of a moved part check VB.old<Part> on their first line.
local function oldFullOn(name)
    local A = C_AddOns
    if not (A and A.GetAddOnMetadata) then return false end
    local ok, v = pcall(A.GetAddOnMetadata, name, "Version")
    if not ok or not v then return false end                                         -- not installed
    if (tonumber(tostring(v):match("^(%d+)")) or 0) >= (VB.OLD_STUB[name] or 999) then return false end   -- the stub
    local ok2, st = pcall(A.GetAddOnEnableState, name, UnitGUID and UnitGUID("player") or nil)
    if not ok2 or type(st) ~= "number" then return false end
    return st > 0
end
VB.oldFrames = oldFullOn("VoidFrames")
VB.oldPlates = oldFullOn("VoidPlates")
VB.oldSeq = oldFullOn("VoidSequencer")
VB.oldGear = oldFullOn("VoidGear")
VB.OLD_RUNNING = { frames = VB.oldFrames, plates = VB.oldPlates, rotation = VB.oldSeq, gear = VB.oldGear }
VB.partStart = {}                 -- each checkbox as it was when this session loaded (pending = moved since)

-- the character for the game's addon switches: its GUID, as Blizzard's own AddOns list passes (AddonList.lua). A NAME is
-- silently ignored (seen on WoW Forever 12-20: DisableAddOn(name, "Death Bobb") left the state at 2).
local function me() return (UnitGUID and UnitGUID("player")) or (UnitName and UnitName("player")) end

-- installed in this game (C_AddOns.GetAddOnInfo answers "MISSING" for an addon the list knows but the folder lacks)
local function installed(name)
    if not (C_AddOns and C_AddOns.GetAddOnInfo) then return false end
    local ok, n, _, _, _, reason = pcall(C_AddOns.GetAddOnInfo, name)
    return ok and n ~= nil and reason ~= "MISSING"
end

-- the game's own switch for an addon, this character (true = enabled)
local function addonEnabled(name)
    if not (C_AddOns and C_AddOns.GetAddOnEnableState) then return false end
    local ok, st = pcall(C_AddOns.GetAddOnEnableState, name, me())
    return ok and (tonumber(st) or 0) > 0
end

local function charParts()
    VoidBarsCharDB = VoidBarsCharDB or {}
    if type(VoidBarsCharDB.parts) ~= "table" then VoidBarsCharDB.parts = {} end
    return VoidBarsCharDB.parts
end

function VB:PartByKey(key)
    for _, p in ipairs(VB.PARTS) do if p.key == key then return p end end
end

-- state of a part: wanted (the checkbox), running (this session), where ("inside" / "own" / "missing")
function VB:PartState(p)
    if p.always then return { wanted = true, running = true, where = "inside" } end
    if VB.PART_MOVED[p.key] then
        if VB.OLD_RUNNING[p.key] then return { wanted = true, running = true, where = "old" } end   -- on, by the old addon
        local w = charParts()[p.key]
        return { wanted = w ~= false, running = VB.partRunning[p.key] and true or false, where = "inside",
                 start = VB.partStart[p.key] }
    end
    if not installed(p.old) then return { wanted = false, running = false, where = "missing" } end
    local running = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(p.old) and true or false
    return { wanted = addonEnabled(p.old), running = running, where = "own", start = VB.partStart[p.key] }
end

function VB:SetPartWanted(p, on)
    if p.always then return end
    if VB.PART_MOVED[p.key] then
        charParts()[p.key] = on and true or false
    elseif C_AddOns then
        if on then C_AddOns.EnableAddOn(p.old, me()) else C_AddOns.DisableAddOn(p.old, me()) end
    end
end

-- parts whose checkbox moved since this session loaded: a reload applies them (Codex 12-20: an addon that's on but
-- can't load, e.g. a missing dependency, is NOT pending: a reload wouldn't change it)
function VB:PartsPending()
    local n = 0
    for _, p in ipairs(VB.PARTS) do
        local s = VB:PartState(p)
        if VB:PartChanged(s) then n = n + 1 end
    end
    return n
end

function VB:PartChanged(s)
    return s.where ~= "missing" and s.start ~= nil and s.wanted ~= s.start
end

-- Action bars can be turned off too (the user, 12-21: "make action bars a part you can turn off"). The first time: on
-- for a character that already has VoidBars bars, and for a fresh VoidBars install; OFF for a character that comes from
-- one of the old addons (VoidFrames, VoidPlates, VoidSequencer, VoidGear) and never had VoidBars bars: someone who only
-- wanted nameplates keeps Blizzard's own bars.
function VB:BarsDefault()
    local c = VoidBarsCharDB
    if type(c) == "table" and (c.imported or c.bars) then return true end
    for _, name in ipairs({ "VoidFrames", "VoidPlates", "VoidSequencer", "VoidGear" }) do
        if addonEnabled(name) then return false end
    end
    return true
end

-- fixed when VoidBars loads (VB:OnLoadParts, called from Core's ADDON_LOADED)
function VB:OnLoadParts()
    local parts = charParts()
    for _, p in ipairs(VB.PARTS) do
        if VB.PART_MOVED[p.key] and not p.always and VB.OLD_RUNNING[p.key] then
            VB.partRunning[p.key] = false   -- the old full addon runs it; decided once that turns into its stub
        elseif VB.PART_MOVED[p.key] and not p.always then
            -- first time inside: on if this character had the old addon on
            if parts[p.key] == nil then
                if p.key == "bars" then parts.bars = VB:BarsDefault()
                else parts[p.key] = p.old and addonEnabled(p.old) or false end
            end
            VB.partRunning[p.key] = parts[p.key] and true or false
            VB.partStart[p.key] = VB.partRunning[p.key]
        elseif not p.always then
            VB.partStart[p.key] = addonEnabled(p.old)
        end
    end
end

-- decided now, at file load (see VB.svFirst above); Core's ADDON_LOADED calls it again, which changes nothing
VB:OnLoadParts()

----------------------------------------------------------------------
-- The rotation key's saved data, handed over from VoidSequencer once (VoidBars merge stage 4). VoidBars lists
-- VoidSequencer in OptionalDeps, so its 2.0 stub loads FIRST and its saved data (VoidSequencerDB, VoidSequencerCharDB,
-- per character) is already there now, before the rotation code below reads anything: the first session already
-- runs on your own rotation settings. Old wins where VoidBars has nothing yet; what VoidBars has is kept.
----------------------------------------------------------------------
local function copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = copy(x) end
    return t
end
-- top level only: a whole entry VoidBars lacks comes over; one it has stays as it is. Never merged entry by entry: the
-- rotation lists are arrays, and merging slot by slot made hybrids of two different rotations (Codex Astra 12-20).
local function fill(from, into)
    for k, v in pairs(from) do
        if into[k] == nil then into[k] = copy(v) end
    end
end
if VB.partRunning.rotation and not VB.oldSeq then
    VoidBarsSeqCharDB = type(VoidBarsSeqCharDB) == "table" and VoidBarsSeqCharDB or {}
    VoidBarsSeqDB = type(VoidBarsSeqDB) == "table" and VoidBarsSeqDB or {}
    if not VoidBarsSeqCharDB.fromVoidSequencer and (type(VoidSequencerDB) == "table" or type(VoidSequencerCharDB) == "table") then
        if type(VoidSequencerDB) == "table" then fill(VoidSequencerDB, VoidBarsSeqDB) end
        if type(VoidSequencerCharDB) == "table" then fill(VoidSequencerCharDB, VoidBarsSeqCharDB) end
        VoidBarsSeqCharDB.fromVoidSequencer = time and time() or true
        VB.seqHandedOver = true   -- said once in chat at login (Rotation\Handover.lua)
    end
end
VB.Seq = VB.Seq or {}

-- the gear part's saved data, the same way (VoidGear 2.0 stub in OptionalDeps loads first): VoidGearDB account-wide,
-- VoidGearCharDB per character, each taken over once (account: VoidBarsGearDB.fromVoidGear; character: its own flag)
if VB.partRunning.gear and not VB.oldGear then
    VoidBarsGearDB = type(VoidBarsGearDB) == "table" and VoidBarsGearDB or {}
    VoidBarsGearCharDB = type(VoidBarsGearCharDB) == "table" and VoidBarsGearCharDB or {}
    if not VoidBarsGearDB.fromVoidGear and type(VoidGearDB) == "table" then
        fill(VoidGearDB, VoidBarsGearDB)
        VoidBarsGearDB.fromVoidGear = time and time() or true
        VB.gearHandedOver = true
    end
    if not VoidBarsGearCharDB.fromVoidGear and type(VoidGearCharDB) == "table" then
        fill(VoidGearCharDB, VoidBarsGearCharDB)
        VoidBarsGearCharDB.fromVoidGear = time and time() or true
        VB.gearHandedOver = true
    end
end

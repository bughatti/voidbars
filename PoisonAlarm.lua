-- Poison alarm (rogues). 2026-12-22, the user: "yes do both" after his own logs showed whole dungeons with no poison
-- at all (Shaper's Terrace and Blackmaw Hold on 12-21: 0 poison damage; Stratholme: 16 of 47 fights) while poisons
-- were 6-12% of his damage when they were on. The Reminder bar only glows for poisons you dragged onto it; this needs
-- nothing set up.
-- A big raid-warning line + sound when a weapon has no poison (a stone alone doesn't count, 12-22):
--   - when you enter a dungeon or raid (3 s after the load screen),
--   - 1 s after a fight ENDS (any fight, solo too), then at most every 2 minutes while it stays missing,
--   - out of combat in a dungeon or raid, once per coating, when it has a minute left or few charges.
--   - in a fight (12-25): no sound or line; the sigil shows the bare hand and pulses (see the end of this file).
-- 12-23 (the user: "it doesn't seem accurately timed"; his Strat log): it used to speak when a fight STARTED, the one
-- moment you can't coat a weapon, and the between-pull check ran on a 10 s timer that chain pulls (10-15 s gaps)
-- slipped past. Deadly Poison ran out 1 s into a pull (02:44:12) and the line came at the next pull. Now it speaks as
-- you leave combat; the 10 s timer stays as the backup.
-- WoW Forever, level 20+ rogues only (poisons come at 20; on retail poisons are buffs, not weapon coatings). Off: Settings > VoidBars > "Warn when a weapon has no poison".
-- Reads only: C_Item.GetWeaponEnchantInfo (not secret per the API docs; a secret answer is skipped anyway).
local _, VB = ...
local IsSecret = VB.IsSecret

local P = {}
VB.PoisonAlarm = P
local SOON = 60            -- seconds left that count as "about to run out"
local MISSING_GAP = 120    -- still missing: say it again at most every 2 minutes

-- WoW Forever only: on retail, rogue poisons are buffs on the player, not weapon coatings (Codex Sol 12-22).
local FOREVER = (select(4, GetBuildInfo()) or 0) < 100000

local function isRogue()
    if not FOREVER then return false end
    local _, class = UnitClass("player")
    return class == "ROGUE" and (UnitLevel("player") or 0) >= 20
end

local function inInstance()
    local inside, kind = IsInInstance()
    return inside and (kind == "party" or kind == "raid")
end

local function hasOffhandWeapon()
    if C_PaperDollInfo and C_PaperDollInfo.OffhandHasWeapon then
        local ok, v = pcall(C_PaperDollInfo.OffhandHasWeapon)
        if ok and not IsSecret(v) then return v == true end
    end
    return false
end

-- 12-22 (his Stratholme log): on Forever a weapon carries the stone AND the poison at once, as two coatings, and the
-- poison runs out by CHARGES (Deadly Poison IV gone 13 and 23 min after it went on, the stone still there). So the old
-- "any coating" check stayed quiet with only the stone left. A poison = a coating with charges (stones have none). Used
-- once a charged coating was ever seen on this character (VoidBarsCharDB.poisonCharges): if Forever reported poisons
-- without charges, it keeps the old any-coating rule rather than nag.
P.LOW_CHARGES = 15
P.LOW_SHARE = 0.25   -- or a quarter of what the coating started with, if that's more (a big stack goes in one pull)
local function chargesSeen() return VoidBarsCharDB and VoidBarsCharDB.poisonCharges end

-- seconds left on the slot's poison: 0 = none, nil = can't tell (no weapon, unreadable); 2nd = its charges (or nil)
local function coating(weaponSlot, invSlot)
    if not GetInventoryItemID("player", invSlot) then return nil end
    if C_Item and C_Item.GetWeaponEnchantInfo and Enum and Enum.WeaponSlot then
        local ok, list = pcall(C_Item.GetWeaponEnchantInfo, weaponSlot)
        if not ok or IsSecret(list) or type(list) ~= "table" then return nil end
        -- 12-23 (the user: "no poison on my offhand, but I have 23 minutes on poisons on both daggers"): Crippling
        -- Poison runs out by TIME (his log: gone 30 min after it went on) and shows no charges, so "poison = charges"
        -- called it a stone. The game tells each coating's kind (enchantType: Temporary / Imbue); a stone and a poison
        -- sit side by side, so they're of different kinds. The kind of a charged coating = this character's poison
        -- kind (VoidBarsCharDB.poisonType); then any coating of that kind is a poison, charges or not. Unknown kind:
        -- the charges rule as before. What it saw is kept per enchant (poisonSeen) to check after a run.
        local any, poison, charges = 0, 0, nil
        local db = VoidBarsCharDB
        for _, en in pairs(list) do
            if IsSecret(en.hasEnchant) or IsSecret(en.timeLeft) or IsSecret(en.charges) then return nil end
            if en.hasEnchant and (en.timeLeft or 0) > 0 then
                any = math.max(any, en.timeLeft / 1000)
                local c = tonumber(en.charges) or 0
                local kind = en.enchantType
                if IsSecret(kind) or type(kind) ~= "number" then kind = nil end
                if db then
                    if c > 0 then
                        db.poisonCharges = true
                        if kind ~= nil then db.poisonType = kind end
                    end
                    local id = not IsSecret(en.enchantID) and tonumber(en.enchantID) or nil
                    if id then
                        db.poisonSeen = db.poisonSeen or {}
                        local s = db.poisonSeen[id] or {}
                        db.poisonSeen[id] = s
                        s.kind, s.slot, s.maxCharges = kind, invSlot, math.max(s.maxCharges or 0, c)
                        s.minutes = math.max(s.minutes or 0, math.floor(en.timeLeft / 60000 + 0.5))
                    end
                end
                local isPoison
                if db and db.poisonType ~= nil and kind ~= nil then isPoison = kind == db.poisonType else isPoison = c > 0 end
                if isPoison then
                    poison = math.max(poison, en.timeLeft / 1000)
                    if c > 0 then charges = math.max(charges or 0, c) end
                end
            end
        end
        if chargesSeen() then return poison, charges end
        return any
    elseif GetWeaponEnchantInfo then
        local mh, mhLeft, _, _, oh, ohLeft = GetWeaponEnchantInfo()
        local has, left = mh, mhLeft
        if invSlot == 17 then has, left = oh, ohLeft end
        if IsSecret(has) or IsSecret(left) then return nil end
        return has and (left or 0) / 1000 or 0
    end
    return nil
end

-- { mh = seconds or nil, oh = seconds or nil, charges = { mh = n, oh = n } (charged poisons only) }
function P.Read()
    local out = { charges = {} }
    out.mh, out.charges.mh = coating(Enum and Enum.WeaponSlot and Enum.WeaponSlot.MainHand, 16)
    if hasOffhandWeapon() then out.oh, out.charges.oh = coating(Enum and Enum.WeaponSlot and Enum.WeaponSlot.OffHand, 17) end
    return out
end

-- the warning line for a reading, or nil when both weapons are coated
function P.Message(r)
    local mhOff, ohOff = r.mh == 0, r.oh == 0
    if mhOff and ohOff then return "No poison on either weapon!" end
    if mhOff then return "No poison on your main hand!" end
    if ohOff then return "No poison on your off hand!" end
    return nil
end

function P.Enabled()
    -- part of Action bars (consumables, like the sigil; audit 12-30: it warned players who had switched that part off)
    return not VB.BarsOff() and VB:Get("poisonAlarm") ~= false and isRogue()
end

local function warn(text)
    local color = ChatTypeInfo and ChatTypeInfo.RAID_WARNING or { r = 1, g = 0.3, b = 0.1 }
    if RaidWarningUtil and RaidWarningUtil.AddMessage then
        RaidWarningUtil.AddMessage(text, color, 5)
    elseif RaidNotice_AddMessage and RaidWarningFrame then
        RaidNotice_AddMessage(RaidWarningFrame, text, color, 5)
    else
        UIErrorsFrame:AddMessage(text, 1, 0.3, 0.1)
    end
    if SOUNDKIT and SOUNDKIT.RAID_WARNING then PlaySound(SOUNDKIT.RAID_WARNING) end
    P.last = { text = text, at = GetTime() }
end
P._warn = warn

-- what it said and when (last 40), to lay beside the combat log's ENCHANT_REMOVED lines after a run
local function note(why, text)
    if not VoidBarsCharDB then return end
    local log = VoidBarsCharDB.poisonLog or {}
    VoidBarsCharDB.poisonLog = log
    log[#log + 1] = { t = time(), why = why, text = text }
    while #log > 40 do table.remove(log, 1) end
end

local lastMissing, soonSaid, startCharges = -999, {}, {}
function P.Check(why)
    if not P.Enabled() then return end
    local r = P.Read()
    local msg = P.Message(r)
    if msg then
        -- a load screen always says it; after a fight / between pulls: once, then every 2 minutes while still missing
        if why ~= "enter" and GetTime() - lastMissing < MISSING_GAP then return end
        lastMissing = GetTime()
        warn(msg)
        note(why, msg)
        return msg
    end
    lastMissing = -999   -- coated again: the next time it goes missing is said at once
    -- about to run out (out of combat only: a warning mid-pull is no use)
    if why == "tick" or why == "after" then
        for _, slot in ipairs({ "mh", "oh" }) do
            local left = r[slot]
            local hand = slot == "mh" and "Main hand" or "Off hand"
            local key = slot .. ":" .. math.floor((GetTime() + (left or 0)) / 30)   -- one warning per coating
            if left and left > 0 and left <= SOON and not soonSaid[key] then
                soonSaid[key] = true
                local text = hand .. " poison runs out in under a minute"
                warn(text)
                note(why, text)
                return text
            end
            -- most of the time it's the charges that run out (12-22): once per coating, when few are left
            local c = r.charges and r.charges[slot]
            local ckey = slot .. ":c:" .. math.floor((GetTime() + (left or 0)) / 30)
            if c then startCharges[ckey] = math.max(startCharges[ckey] or 0, c) end
            local low = math.max(P.LOW_CHARGES, math.floor((startCharges[ckey] or 0) * P.LOW_SHARE))
            if c and c <= low and not soonSaid[ckey] then
                soonSaid[ckey] = true
                local text = hand .. " poison: " .. c .. " charges left"
                warn(text)
                note(why, text)
                return text
            end
        end
    end
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
f:SetScript("OnEvent", function(self, ev)
    if VB.BarsOff() then self:UnregisterAllEvents() return end   -- (Action bars off: runs nothing, audit 12-30)
    if ev == "PLAYER_REGEN_ENABLED" then
        -- the fight is over: the moment you can coat a weapon (1 s, so a chain pull that starts at once stays quiet)
        C_Timer.After(1, function() if not InCombatLockdown() then P.Check("after") end end)
    elseif ev == "PLAYER_ENTERING_WORLD" and inInstance() then
        C_Timer.After(3, function() if not InCombatLockdown() then P.Check("enter") end end)
    end
end)
local t10
t10 = C_Timer.NewTicker(10, function()
    if VB.BarsOff() then t10:Cancel() return end   -- (Action bars off: runs nothing, audit 12-30)
    if not InCombatLockdown() and inInstance() then P.Check("tick") end
end)
-- In a fight (the user 12-25: coatings CAN go on mid-fight on Forever; "I don't know about speaking, like it could
-- flash"): no sound, no raid-warning line. When a hand goes bare (or comes back), the sigil redraws: it shows that
-- hand's coating with the click that puts it on, and its ring pulses. Out of a fight everything above is unchanged.
local t2
t2 = C_Timer.NewTicker(2, function()
    if VB.BarsOff() then t2:Cancel() return end   -- (Action bars off: runs nothing, audit 12-30)
    if not InCombatLockdown() or not P.Enabled() then P.fightMiss = nil return end
    local miss = P.Message(P.Read())
    if miss ~= P.fightMiss then
        P.fightMiss = miss
        local R = VB.Reminder
        if R and R.SigilRender then R.dirty = true; R:SigilRender() end
    end
end)

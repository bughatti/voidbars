----------------------------------------------------------------------
-- Run report (2026-12-22, the user picked it from the list of things the game still answers: "continue with 6"). One
-- page after a dungeon or raid, only when you open it (VoidBars window, Runs tab): your damage and place in the group
-- (Blizzard's own damage meter, read after each fight: it's secret during one), each boss, time with a weapon missing
-- its poison (rogues, WoW Forever), presses that failed ("not behind", "out of range"), enemy casts that finished or
-- got kicked, and time with no press of yours. The same things his own logs showed today, without logs.
-- Reads only. Kept per character: VoidBarsCharDB.runNow (the run going on; a /reload keeps it) and .runs (the last 10).
----------------------------------------------------------------------
local _, VB = ...
local IsSecret = VB.IsSecret or function(v) return issecretvalue and issecretvalue(v) or false end

local R = {}
VB.RunReport = R
R.KEEP = 10            -- runs kept
R.AWAY = 1200          -- out of the instance this long (s) = that run is over (a corpse run continues it)
R.IDLE = 3             -- no press of yours for longer than this in a fight = idle

local function readable(v) if IsSecret(v) or v == nil then return nil end return v end   -- (secret first: comparing one errors)
local function db() VoidBarsCharDB = VoidBarsCharDB or {} return VoidBarsCharDB end

-- failed presses worth knowing (not "not ready" / "not enough energy": a rotation macro makes those on purpose)
local ERRS = {
    { "SPELL_FAILED_NOT_BEHIND", "Not behind the target" },
    { "ERR_BADATTACKFACING", "Facing the wrong way" },
    { "SPELL_FAILED_UNIT_NOT_INFRONT", "Facing the wrong way" },
    { "SPELL_FAILED_OUT_OF_RANGE", "Out of range" },
    { "ERR_OUT_OF_RANGE", "Out of range" },
    { "SPELL_FAILED_LINE_OF_SIGHT", "No line of sight" },
}
-- interrupt spells by a known spell id of each (their names in the client's language are read from these; Codex 12-22):
-- Kick, Pummel, Shield Bash, Earth Shock, Counterspell, Wind Shear, Rebuke, Mind Freeze, Skull Bash, Spear Hand Strike,
-- Solar Beam, Silence, Spell Lock, Quell, Disrupt, Muzzle
local KICK_IDS = { 1766, 6552, 72, 8042, 2139, 57994, 96231, 47528, 106839, 116705, 78675, 15487, 19244, 351338, 183752, 187707 }
local KICK_EN = { "Kick", "Pummel", "Shield Bash", "Earth Shock", "Counterspell", "Wind Shear", "Rebuke", "Mind Freeze", "Skull Bash",
    "Spear Hand Strike", "Solar Beam", "Silence", "Spell Lock", "Quell", "Disrupt", "Muzzle" }
local kicks
local function isKick(name)
    if not kicks then
        kicks = {}
        for i, id in ipairs(KICK_IDS) do
            local n = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
            kicks[(type(n) == "string" and not IsSecret(n)) and n or KICK_EN[i]] = true
        end
    end
    return kicks[name] == true
end
R.KICK_WINDOW = 0.6   -- an enemy cast stopped this soon after your interrupt spell = yours

----------------------------------------------------------------------
-- the run
----------------------------------------------------------------------
local function where()
    local inside, kind = IsInInstance()
    if not inside or not (kind == "party" or kind == "raid") then return nil end
    local name, _, _, _, _, _, _, map = GetInstanceInfo()
    if IsSecret(name) or IsSecret(map) then return nil end
    return name, map, kind
end

local function newRun(name, map, kind)
    return { inst = name, map = map, kind = kind, started = time(), fights = 0, fightTime = 0, my = 0, group = {},
        bosses = {}, errors = {}, casts = { done = 0, kicked = 0 }, kicks = 0, poisonOff = 0, poisonSeen = false, idle = 0 }
end

-- the run that's over goes to the list (newest first); one with no fight isn't kept
function R.Finish()
    local c = db()
    local r = c.runNow
    c.runNow = nil
    if not (r and r.fights > 0) then return nil end
    r.ended = r.leftAt or time()
    c.runs = c.runs or {}
    table.insert(c.runs, 1, r)
    while #c.runs > R.KEEP do table.remove(c.runs) end
    return r
end

function R.Enter()
    local name, map, kind = where()
    local c = db()
    local r = c.runNow
    if not name then
        if r and not r.leftAt then
            r.leftAt = time()
            if r.fights > 0 and not R.quiet then
                print("|cff00c7ffVoidBars|r: your " .. r.inst .. " report is in the VoidBars window, Runs tab.")
            end
        end
        return
    end
    if r and (r.map ~= map or (r.leftAt and time() - r.leftAt > R.AWAY)) then R.Finish(); r = nil end
    if not r then c.runNow = newRun(name, map, kind) else r.leftAt = nil end
end

----------------------------------------------------------------------
-- a fight
----------------------------------------------------------------------
local fight          -- { t0, sid, casts = { times }, boss }
local open = {}      -- nameplate unit -> true while it casts

local function plausible(d, dur)
    d = readable(d)
    return type(d) == "number" and d > 0 and math.abs(d - dur) <= math.max(15, dur * 0.75)
end

-- the meter's damage-done list for the fight that just ended: { { name, dmg, me }, ... } or nil
function R.Meter(dur, sid)
    local M = C_DamageMeter
    if not M then return nil end
    local kind = Enum and Enum.DamageMeterType and Enum.DamageMeterType.DamageDone or 0
    local sess
    if sid and M.GetCombatSessionFromID then
        local ok, s = pcall(M.GetCombatSessionFromID, sid, kind)
        if ok and type(s) == "table" and plausible(s.durationSeconds, dur) then sess = s end
    end
    if not sess and M.GetCombatSessionFromType then
        local st = Enum and Enum.DamageMeterSessionType and Enum.DamageMeterSessionType.Current or 1
        local ok, s = pcall(M.GetCombatSessionFromType, st, kind)
        if ok and type(s) == "table" and plausible(s.durationSeconds, dur) then sess = s end
    end
    if not (sess and type(sess.combatSources) == "table") then return nil end
    local out = {}
    for _, src in ipairs(sess.combatSources) do
        local okn, nm = pcall(function() return src.name end)
        local oka, amt = pcall(function() return src.totalAmount end)
        local okc, cls = pcall(function() return src.classFilename end)
        local okm, me = pcall(function() return src.isLocalPlayer end)
        nm, amt = okn and readable(nm), oka and readable(amt)
        cls = okc and readable(cls)
        if type(nm) == "string" and nm ~= "" and type(amt) == "number" and type(cls) == "string" and cls ~= "" then
            out[#out + 1] = { name = nm, dmg = amt, me = (okm and readable(me)) == true }
        end
    end
    return #out > 0 and out or nil, readable(sess.durationSeconds)
end

-- one fight into the run (also the offline test's way in)
function R.AddFight(r, list, dur, boss)
    if not (r and list) then return end
    r.fights = r.fights + 1
    r.fightTime = r.fightTime + dur
    local mine = 0
    for _, e in ipairs(list) do
        r.group[e.name] = (r.group[e.name] or 0) + e.dmg
        if e.me then mine = e.dmg; r.me = e.name end
    end
    r.my = r.my + mine
    local place = 1
    for _, e in ipairs(list) do if e.dmg > mine then place = place + 1 end end
    -- per fight, like the meter shows it (the user 12-22: "i was top dps most of the run and at 1 point hit 700+"):
    -- how often you were 1st, and your best fight of 8 s or more
    if place == 1 and #list > 1 then r.firsts = (r.firsts or 0) + 1 end
    local dps = dur > 0 and math.floor(mine / dur + 0.5) or 0
    if dur >= 8 and dps > ((r.best and r.best.dps) or 0) then r.best = { dps = dps, dur = math.floor(dur + 0.5) } end
    if boss then boss.dps, boss.place, boss.of = dps, place, #list end
end

local function idleOf(f, t1)
    local idle, last = 0, f.t0
    for _, t in ipairs(f.casts) do
        if t - last > R.IDLE then idle = idle + (t - last) end
        last = t
    end
    if t1 - last > R.IDLE then idle = idle + (t1 - last) end
    return idle
end

-- Fights wait here until the meter can be read (out of combat). A pull started within the 1.5 s keeps the earlier
-- fight waiting: it's read after the next one, by its own session id (Codex 12-22). Each carries its run: a late read
-- never lands in the next dungeon's report.
local pending = {}   -- { run, dur, sid, boss, idle, poisonOff }
-- what each meter session already gave (12-26, Astra): a session the meter carried on into the next pull is read again
-- later and holds the earlier fight too, so a read credits only what is new since then. { [sid] = { dur, by = { name = dmg } } }
local credited, nCredited = {}, 0
local function onlyNew(sid, list, d)
    local c = credited[sid]
    if c then
        local out = {}
        for _, e in ipairs(list) do
            local add = e.dmg - (c.by[e.name] or 0)
            if add > 0 then out[#out + 1] = { name = e.name, dmg = add, me = e.me } end
        end
        if d then d = d - c.dur end
        list = #out > 0 and out or nil
    else
        if nCredited >= 50 then wipe(credited); nCredited = 0 end
        c = { dur = 0, by = {} }
        credited[sid], nCredited = c, nCredited + 1
    end
    if list then for _, e in ipairs(list) do c.by[e.name] = (c.by[e.name] or 0) + e.dmg end end
    if d and d > 0 then c.dur = c.dur + d end
    return list, (d and d > 0) and d or nil
end
local function readPending()
    if InCombatLockdown() or #pending == 0 then return end
    local n = #pending
    -- 12-26 (Astra): two fights the meter counted as ONE session (a chain pull: out of combat for a moment between
    -- packs) have the same id, and each read the whole session, so its damage counted twice. Such fights join the
    -- later one: one read, the times added up.
    for i = 1, n - 1 do
        local p, q = pending[i], pending[i + 1]
        if p.sid and p.sid == q.sid and p.run == q.run then
            q.dur, q.idle, q.poisonOff = q.dur + p.dur, q.idle + p.idle, q.poisonOff + p.poisonOff
            q.boss = q.boss or p.boss
            p.joined = true
        end
    end
    for i, p in ipairs(pending) do
        if p.joined then -- read with the next one
        else
        -- only the newest may fall back to the meter's "Current" fight; an older one needs its own id
        local list, d
        if p.sid or i == n then
            local before = p.sid and credited[p.sid]
            list, d = R.Meter(p.dur + (before and before.dur or 0), p.sid)
            if list and p.sid then list, d = onlyNew(p.sid, list, d) end
        end
        if list then
            R.AddFight(p.run, list, d or p.dur, p.boss)
            -- (idle and poison time only for fights that count: both are shares of the fight time read)
            p.run.idle = p.run.idle + p.idle
            p.run.poisonOff = p.run.poisonOff + p.poisonOff
        end
        end
    end
    wipe(pending)
end
R.ReadPending = readPending

local function fightEnd()
    local f, r = fight, db().runNow
    fight = nil
    wipe(open)
    if not (f and r) or not where() then return end
    local t1 = GetTime()
    local dur = t1 - f.t0
    if dur < 3 then return end
    pending[#pending + 1] = { run = r, dur = dur, sid = f.sid, boss = f.boss, idle = idleOf(f, t1), poisonOff = f.poisonOff }
    C_Timer.After(1.5, readPending)
end

-- poisons (rogues, WoW Forever): every 2 s of a fight, a weapon without one counts (into that fight)
local function poisonTick()
    local r = db().runNow
    local P = VB.PoisonAlarm
    if not (fight and r and P and P.Enabled and P.Enabled()) then return end
    local ok, read = pcall(P.Read)
    if not ok or type(read) ~= "table" then return end
    r.poisonSeen = true
    if read.mh == 0 or read.oh == 0 then fight.poisonOff = fight.poisonOff + 2 end
end

----------------------------------------------------------------------
-- events
----------------------------------------------------------------------
local errText   -- error message -> label (built on first use: the strings are the game's own)
local function errLabel(msg)
    if not errText then
        errText = {}
        for _, e in ipairs(ERRS) do local s = _G[e[1]] if type(s) == "string" then errText[s] = e[2] end end
    end
    return errText[msg]
end

-- "Stratholme has been reset." (the game's own words): a reset ends that dungeon's run
local function resetOf(msg)
    local fmt = _G.INSTANCE_RESET_SUCCESS
    if type(fmt) ~= "string" or not fmt:find("%s", 1, true) then fmt = "%s has been reset." end
    local pat = "^" .. fmt:gsub("([%%%^%$%(%)%.%[%]%*%+%-%?])", "%%%1"):gsub("%%%%s", "(.+)", 1) .. "$"
    return msg:match(pat)
end

local f = CreateFrame("Frame")
-- (enemy channels aren't counted: a finished one can't be told from a stopped one; casts only)
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ENCOUNTER_START", "ENCOUNTER_END",
    "UI_ERROR_MESSAGE", "DAMAGE_METER_COMBAT_SESSION_UPDATED", "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP",
    "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "CHAT_MSG_SYSTEM" }) do
    pcall(f.RegisterEvent, f, e)
end
local bossNow, lastKick = nil, -99
-- the rotation key's own tries (12-26, the user picked it): its fallback steps (a second Ambush try, Backstab from the
-- front) fail by design, so errors right after a press of the rotation key aren't "failed presses" of yours. A PreClick
-- hook (runs before the secure click, changes nothing; the sigil hooks its button the same way).
local seqAt, seqHooked = -99, false
local function hookSeq()
    local b = not seqHooked and _G.VoidSeqButton
    if b and b.HookScript then
        seqHooked = true
        b:HookScript("PreClick", function() seqAt = GetTime() end)
    end
end
R.HookSeq = hookSeq
f:SetScript("OnEvent", function(_, e, a1, a2, a3, a4, a5)
    if e == "PLAYER_ENTERING_WORLD" then hookSeq(); R.Enter() return end
    local r = db().runNow
    if e == "CHAT_MSG_SYSTEM" then
        local name = r and type(a1) == "string" and not IsSecret(a1) and resetOf(a1)
        if name and name == r.inst then R.Finish() end
        return
    end
    if not r or r.leftAt then return end
    if e == "PLAYER_REGEN_DISABLED" then
        fight = { t0 = GetTime(), casts = {}, poisonOff = 0 }
    elseif e == "PLAYER_REGEN_ENABLED" then
        fightEnd()
    elseif e == "DAMAGE_METER_COMBAT_SESSION_UPDATED" then
        local id = readable(a2)
        if fight and type(id) == "number" and (not fight.sid or id > fight.sid) then fight.sid = id end
    elseif e == "ENCOUNTER_START" then
        local name = readable(a2) or "Boss"
        -- a boss this run already killed, fought again: a fresh instance (reset by someone else): a new run
        for _, b in ipairs(r.bosses) do
            if b.win and b.name == name then
                R.Finish()
                local n, m, k = where()
                if n then db().runNow = newRun(n, m, k) end
                break
            end
        end
        bossNow = { name = name, t = GetTime() }
    elseif e == "ENCOUNTER_END" then
        local b = bossNow or { name = readable(a2) or "Boss", t = fight and fight.t0 or GetTime() }
        bossNow = nil
        local entry = { name = readable(a2) or b.name, dur = math.floor(GetTime() - b.t + 0.5), win = readable(a5) == 1 }
        local run = db().runNow
        run.bosses[#run.bosses + 1] = entry
        if fight then fight.boss = entry end
    elseif e == "UI_ERROR_MESSAGE" then
        if fight and type(a2) == "string" and not IsSecret(a2) and GetTime() - seqAt > 0.25 then
            local label = errLabel(a2)
            if label then r.errors[label] = (r.errors[label] or 0) + 1 end
        end
    elseif a1 == "player" then
        if e == "UNIT_SPELLCAST_SUCCEEDED" and fight then
            fight.casts[#fight.casts + 1] = GetTime()
            local id = readable(a3)
            local nm = id and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(id)
            if type(nm) == "string" and not IsSecret(nm) and isKick(nm) then lastKick = GetTime() end
        end
    elseif fight and type(a1) == "string" and a1:find("^nameplate") then
        -- an enemy's cast: which spell is hidden in dungeons, but that it started, finished or was interrupted isn't
        -- (measured 12-22, his Stratholme run: "finished" comes before "stop"; 208 finished, 70 interrupted, 8 stopped)
        if e == "UNIT_SPELLCAST_START" then
            local okp, isP = pcall(UnitIsPlayer, a1)
            if not (okp and readable(isP)) then open[a1] = true end
        elseif open[a1] then
            if e == "UNIT_SPELLCAST_INTERRUPTED" then
                r.casts.kicked = r.casts.kicked + 1
                if GetTime() - lastKick <= R.KICK_WINDOW then r.kicks = r.kicks + 1 end   -- your interrupt did it
                open[a1] = nil
            elseif e == "UNIT_SPELLCAST_SUCCEEDED" then r.casts.done = r.casts.done + 1; open[a1] = nil
            elseif e == "UNIT_SPELLCAST_STOP" then open[a1] = nil end   -- (moved / died: neither)
        end
    end
end)
C_Timer.NewTicker(2, poisonTick)
-- a run you left long ago is over (also checked when you enter the next one)
C_Timer.NewTicker(60, function()
    local r = db().runNow
    if r and r.leftAt and time() - r.leftAt > R.AWAY then R.Finish() end
end)

----------------------------------------------------------------------
-- the report as lines (the Runs tab shows them; the test reads them)
----------------------------------------------------------------------
local function fmtTime(s) s = math.floor(s + 0.5) return s >= 60 and ("%d:%02d"):format(math.floor(s / 60), s % 60) or (s .. " s") end

function R.Summary(r)
    local list = {}
    local total = 0
    for name, dmg in pairs(r.group) do list[#list + 1] = { name = name, dmg = dmg }; total = total + dmg end
    table.sort(list, function(a, b) return a.dmg > b.dmg end)
    local place
    for i, e in ipairs(list) do if e.name == r.me then place = i end end
    local ft = math.max(1, r.fightTime)
    return { list = list, total = total, place = place, dps = math.floor(r.my / ft + 0.5), share = total > 0 and r.my / total or 0, ft = ft }
end

function R.Lines(r)
    local s = R.Summary(r)
    local out = {}
    local function add(t) out[#out + 1] = t end
    add(("%s  ·  %s  ·  %d fights, %s fighting"):format(r.inst, date("%m-%d %H:%M", r.started), r.fights, fmtTime(r.fightTime)))
    if s.place then
        add(("You: %d DPS over the whole run, %s of %d, %d%% of the group's damage"):format(s.dps, s.place == 1 and "1st" or s.place == 2 and "2nd" or s.place == 3 and "3rd" or (s.place .. "th"), #s.list, math.floor(s.share * 100 + 0.5)))
    end
    if r.best then
        add(("Best fight: %d DPS (%s)  ·  1st in %d of %d fights"):format(r.best.dps, fmtTime(r.best.dur), r.firsts or 0, r.fights))
    end
    for i, e in ipairs(s.list) do
        if i > 6 then break end
        add(("   %d. %-16s %5d DPS  %3d%%"):format(i, e.name, math.floor(e.dmg / s.ft + 0.5), s.total > 0 and math.floor(e.dmg / s.total * 100 + 0.5) or 0))
    end
    if #r.bosses > 0 then
        add("Bosses:")
        for _, b in ipairs(r.bosses) do
            add(("   %s  %s%s%s"):format(b.name, fmtTime(b.dur), b.win and "" or "  (wipe)", b.dps and ("  ·  you %d DPS, %d of %d"):format(b.dps, b.place, b.of) or ""))
        end
    end
    if r.poisonSeen then
        add(r.poisonOff > 0 and ("Poisons: a weapon had none for %s of %s fighting (%d%%)"):format(fmtTime(r.poisonOff), fmtTime(r.fightTime), math.floor(r.poisonOff / s.ft * 100 + 0.5))
            or "Poisons: on the whole time")
    end
    add(("Idle (no press for over %d s): %s, %d%% of fight time"):format(R.IDLE, fmtTime(r.idle), math.floor(r.idle / s.ft * 100 + 0.5)))
    local errs = {}
    for label, n in pairs(r.errors) do errs[#errs + 1] = { label, n } end
    table.sort(errs, function(a, b) return a[2] > b[2] end)
    if #errs > 0 then
        local t = {}
        for _, e in ipairs(errs) do t[#t + 1] = e[1] .. " " .. e[2] .. "x" end
        add("Failed presses: " .. table.concat(t, ", "))
    end
    local c = r.casts.done + r.casts.kicked
    if c > 0 then add(("Enemy casts: %d, %d finished, %d interrupted (%d by you)"):format(c, r.casts.done, r.casts.kicked, r.kicks)) end
    return out
end

-- every run to show: the one going on first, then the kept ones
function R.All()
    local c = db()
    local out = {}
    if c.runNow and c.runNow.fights > 0 then out[1] = c.runNow end
    for _, r in ipairs(c.runs or {}) do out[#out + 1] = r end
    return out
end

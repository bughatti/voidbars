----------------------------------------------------------------------
-- GroundCursor: ground spells land at your mouse (2026-12-30).
-- The user: "cast an aoe based on where my mouse is so i dont have to click it, move the green area around and click".
--
-- On (per character, Options: "Ground spells land at your mouse"): every bar button holding one of the spells below
-- becomes a character macro named "@<spell>" ("#showtooltip <spell>" + "/cast [@cursor] <spell>"), so a press drops the
-- spell under the mouse: no green circle, no second click. The macro casts the spell by name, so a newly trained rank is
-- used at once. Off: the plain spell goes back on those buttons. The macros stay in your list (Astra 12-30: a dual-spec
-- character's other bars still point at them; deleting one would empty that button), and while the option is off every
-- login and spec change puts the plain spells back on any button still holding one.
--
-- The list = the WoW Forever class spells whose effect targets a ground spot (the game's SpellEffect data, implicit
-- target 87, read 12-30). Consecration is left out: it drops at your feet.
--
-- Cost: nothing per frame. It runs out of combat only: when the setting changes, once after login / reload and after a
-- spec change (on or off), and, while on, half a second
-- after a button changes (a spell dragged onto a bar, the suggested layout); while something is still on the cursor
-- it looks again once a second, at most 10 times. Its own button swaps fire that event too;
-- the next pass finds nothing to change and stops.
----------------------------------------------------------------------
local _, VB = ...

local GROUND = {
    ["Blizzard"] = true, ["Flamestrike"] = true,                       -- Mage
    ["Rain of Fire"] = true,                                           -- Warlock
    ["Hurricane"] = true, ["Efflorescence"] = true,                    -- Druid
    ["Volley"] = true, ["Flare"] = true, ["Enchanted Flare"] = true,   -- Hunter
    ["Healing Rain"] = true,                                           -- Shaman
    ["Power Word: Barrier"] = true,                                    -- Priest
}
VB.GROUND_SPELLS = GROUND

local MAX_SLOT = 180
-- the global is only a deprecation shim on 12.x (Blizzard_DeprecatedActionBar), which a client can switch off (Astra 12-30)
local ActionText = (C_ActionBar and C_ActionBar.GetActionText) or GetActionText
local PREFIX = "@"

local function MacroName(spell) return (PREFIX .. spell):sub(1, 16) end
local function MacroBody(spell) return "#showtooltip " .. spell .. "\n/cast [@cursor] " .. spell end

local function SpellName(id)
    if C_Spell and C_Spell.GetSpellName then return C_Spell.GetSpellName(id) end
    return GetSpellInfo and (GetSpellInfo(id)) or nil
end

local function MaxCharMacros()
    return (Constants and Constants.MacroConsts and Constants.MacroConsts.MAX_CHARACTER_MACROS)
        or MAX_CHARACTER_MACROS or 18
end
local function MaxAccountMacros()
    return (Constants and Constants.MacroConsts and Constants.MacroConsts.MAX_ACCOUNT_MACROS)
        or MAX_ACCOUNT_MACROS or 120
end

-- The ground spell a macro of ours casts (by macro index), else nil. A macro of the player's that only shares the name
-- (another body) isn't ours and is never touched.
local function OurMacroSpell(idx)
    if not idx or idx == 0 then return nil end
    local name, _, body = GetMacroInfo(idx)
    if type(name) ~= "string" or name:sub(1, #PREFIX) ~= PREFIX or type(body) ~= "string" then return nil end
    -- the game reloads macros from macros-cache.txt at login: the text can come back with CR or a line break at the end,
    -- which made our own macro look like the player's after a relog (spells stayed plain: green circle, 12-31)
    body = body:gsub("\r", ""):gsub("%s+$", "")
    local sp = body:match("/cast %[@cursor%] ([^\n]+)")
    if sp and GROUND[sp] and MacroName(sp) == name and body == MacroBody(sp) then return sp end
    return nil
end

-- The ground spell on a bar button when it's one of our macros, else nil. GetActionInfo's id isn't reliably the macro
-- index (a spell macro reports its spell), so the macro is found by its name.
-- two macros with this name (a player's own copy): we can't tell which one a button holds, so it's never treated as ours
-- (Astra 12-30)
local function NameTwice(name)
    local n, nChar = GetNumMacros()
    local seen = 0
    for i = 1, (n or 0) do if GetMacroInfo(i) == name then seen = seen + 1 end end
    for i = MaxAccountMacros() + 1, MaxAccountMacros() + (nChar or 0) do if GetMacroInfo(i) == name then seen = seen + 1 end end
    return seen > 1
end

local function GroundMacroAt(slot)
    local t = GetActionInfo(slot)
    if VB.IsSecret(t) or t ~= "macro" then return nil end
    local name = ActionText(slot)
    if VB.IsSecret(name) or type(name) ~= "string" or name:sub(1, #PREFIX) ~= PREFIX then return nil end
    if NameTwice(name) then return nil end
    return OurMacroSpell(GetMacroIndexByName(name))
end
VB.GroundMacroAt = GroundMacroAt

-- index of our macro for this spell, made if missing; nil + "full" when the character's macro list is full, nil +
-- "taken" when a macro of the player's already has that name
local function EnsureMacro(spell)
    local idx = GetMacroIndexByName(MacroName(spell))
    if idx and idx > 0 then
        -- (a name present twice can't be told apart later: treated like a name of the player's, Astra 12-30)
        if OurMacroSpell(idx) == spell and not NameTwice(MacroName(spell)) then return idx end
        return nil, "taken"
    end
    local _, nChar = GetNumMacros()
    if (nChar or 0) >= MaxCharMacros() then return nil, "full" end
    local made = CreateMacro(MacroName(spell), "INV_MISC_QUESTIONMARK", MacroBody(spell), true)
    if made and made > 0 then return made end
    return nil, "full"
end

local busy, warned = false, {}
local restoreOwed = false   -- turned off while something was on the cursor: resume at the next button change
local waitRoom = false   -- a conversion failed on a full macro list: try again when the macros change
local Later              -- (below)

local function Swap(on)
    local changed = 0
    for slot = 1, MAX_SLOT do
        local t, id = GetActionInfo(slot)
        if not (VB.IsSecret(t) or VB.IsSecret(id)) then
            if on and t == "spell" and id then
                local sp = SpellName(id)
                if sp and GROUND[sp] then
                    local idx, why = EnsureMacro(sp)
                    if idx then
                        PickupMacro(idx)
                        PlaceAction(slot)   -- the plain spell comes back on the cursor ...
                        ClearCursor()       -- ... and is dropped: this button now casts at the mouse
                        changed = changed + 1
                    elseif why == "full" then
                        waitRoom = true
                    end
                    if not idx and not warned[why] then
                        warned[why] = true
                        if why == "full" then
                            VB:Print("your character's macro list is full, so " .. sp .. " can't be set to land at your mouse. Delete a character macro (/macro) to make room.")
                        else
                            VB:Print("you already have a macro named " .. MacroName(sp) .. ", so " .. sp .. " stays as it is.")
                        end
                    end
                end
            elseif not on and t == "macro" then
                local sp = GroundMacroAt(slot)
                if sp then
                    if C_Spell and C_Spell.PickupSpell then C_Spell.PickupSpell(sp) elseif PickupSpell then PickupSpell(sp) end
                    if GetCursorInfo() then
                        PlaceAction(slot)   -- the plain spell back; our macro comes onto the cursor and is dropped
                        changed = changed + 1
                    end
                    ClearCursor()
                end
            end
        end
    end
    return changed
end

function VB:ApplyGroundCursor()
    if busy then return end
    -- part of Action bars: with that part off nothing here runs (seen live 12-30: it changed Blizzard's own bar)
    if VB.partRunning and VB.partRunning.bars == false then return end
    if InCombatLockdown() then
        self:RunOutOfCombat("groundCursor", function() VB:ApplyGroundCursor() end)
        return
    end
    local on = self:Get("groundAtCursor") and true or false
    if GetCursorInfo() then   -- the player is holding something: look again shortly (on AND off: Sol 12-30)
        if not on then restoreOwed = true end
        Later(1)
        return
    end
    busy = true
    local ok, err = pcall(Swap, on)
    busy = false
    if ok and not on then restoreOwed = false end
    if not ok then geterrorhandler()(err) end
end

-- half a second after the last button change (the events below only while the setting is on). Something still on the
-- cursor (a spell swapped off a button): look again each second, at most 10 times.
local pending = false
function Later(delay, tries)
    if pending then return end
    pending = true
    C_Timer.After(delay, function()
        pending = false
        if GetCursorInfo() and not InCombatLockdown() then
            if (tries or 0) < 10 then Later(1, (tries or 0) + 1) end
            return
        end
        VB:ApplyGroundCursor()
    end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_ENTERING_WORLD")
ev:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
ev:RegisterEvent("UPDATE_MACROS")
ev:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")   -- dual spec: the other spec's bars load
pcall(ev.RegisterEvent, ev, "TRAIT_CONFIG_UPDATED")   -- retail: a talent loadout switch can load other bars (Astra 12-30)
ev:SetScript("OnEvent", function(self, event, a1, a2)
    if VB.partRunning and VB.partRunning.bars == false then self:UnregisterAllEvents() return end
    if not VoidBarsDB then return end
    -- login / reload and a spec change: on, convert what's there; off, put back any plain spell a macro still holds
    -- (turned off in a fight and reloaded before it ended, or the other spec's bars; Astra 12-30)
    if event == "PLAYER_ENTERING_WORLD" then
        if a1 or a2 then Later(2) end   -- (spells are read by then), not every loading screen
        return
    elseif event == "ACTIVE_TALENT_GROUP_CHANGED" or event == "TRAIT_CONFIG_UPDATED" then
        Later(1)
        return
    end
    if not VB:Get("groundAtCursor") then
        if restoreOwed and event == "ACTIONBAR_SLOT_CHANGED" and not busy then Later(0.5) end   -- the held thing dropped
        return
    end
    if event == "UPDATE_MACROS" then
        if waitRoom and not busy then waitRoom = false Later(0.5) end   -- a macro deleted: room for the one that failed
    elseif not busy then
        Later(0.5)
    end
end)

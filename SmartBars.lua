----------------------------------------------------------------------
-- VoidBars — smart bars: bars that fill themselves from your bags instead
-- of action slots (they never use any of the 180 server-side slots).
--
-- Consumables (one button per JOB, best version only, current expansion only):
--   healthstone, health potion, bandage, combat potion, flask/phial, buff food, feast,
--   weapon oil/stone, augment rune, vantus rune (raids only); also plain food (eat)
--   and water (drink, mana users) to recover between pulls, mage food included;
--   plus one recovery spell you know (Cannibalize, Gift of the Naaru, ...) and your
--   class's group buff (Mark of the Wild, Arcane Intellect, ...), first on the bar.
-- Shift+right-click a button to hide that item from the bar for good (reset in options);
-- a plain right-click uses it, like left-click.
-- Travel: hearthstone, class teleport, Teleport Home, Switch Flight Style,
-- random mount + your own list of mounts/toys/items/spells (drag to add).
-- Random: only your own list, whatever you drag onto it.
--
-- Buttons are secure "item" buttons. Which item each one holds is a secure
-- attribute, so the bar is rebuilt out of combat; counts and cooldowns keep
-- updating live in combat.
----------------------------------------------------------------------
local _, VB = ...

local IsSecret = VB.IsSecret
local SUB = Enum.ItemConsumableSubclass
local CLASS_CONSUMABLE = Enum.ItemClass and Enum.ItemClass.Consumable or 0
local CLASS_TRADEGOODS = Enum.ItemClass and Enum.ItemClass.Tradegoods or 7
local IS_FOREVER = (select(4, GetBuildInfo()) or 0) < 100000
local MAX_BUTTONS = 12

local HEALTHSTONES = { [5512] = true, [224464] = true }

-- eat / drink go last: a bar holds 12 buttons, so with every job stocked it's plain food
-- that drops off, never a raid flask or rune.
local JOB_ORDER = { "buff", "healthstone", "health", "bandage", "mana", "combat", "energy", "flask", "food", "feast", "recover", "oil", "rune", "vantus", "eat", "drink" }

-- Class GROUP buffs: cast before the pull / after a wipe, out of combat, so they sit with
-- the consumables (the player, 2026-10-27: "the druid has a buff... shouldn't it be on the
-- bar with consumables"). First known one wins; Shift+right-click hides it.
local GROUP_BUFFS = { "Mark of the Wild", "Arcane Intellect", "Power Word: Fortitude", "Battle Shout",
    "Blessing of the Bronze", "Skyfury" }

-- Out-of-combat recovery SPELLS that belong with food and potions rather than on a
-- combat key (the player, 2026-10-25: "Cannibalize ... warlocks can swap health for
-- mana"). Racials + class ones; each shows only if this character knows it, best first.
local RECOVER_SPELLS = { "Cannibalize", "Gift of the Naaru", "Regeneratin'", "Life Tap" }

-- Pets bar: a pet class's own pet buttons, apart from Blizzard's pet bar (which holds the
-- PET's abilities). The player, 2026-10-29: "for hunter it almost means it needs its own
-- pet bar". Hunter Call Pet 1-5 are spell ids by stable slot (each button shows its pet).
local CALL_PET = { 883, 83242, 83243, 83244, 83245 }
local PET_SPELLS = {
    HUNTER = { "Revive Pet", "Mend Pet", "Dismiss Pet" },
    WARLOCK = { "Summon Felguard", "Summon Imp", "Summon Voidwalker", "Summon Felhunter", "Summon Sayaad",
        "Fel Domination" },
    MAGE = { "Summon Water Elemental" },
}
local JOB_RANK = {}
for i, j in ipairs(JOB_ORDER) do JOB_RANK[j] = i end

VB.smartBars = {}

----------------------------------------------------------------------
-- Classification
----------------------------------------------------------------------
-- Lower-cased tooltip text, plus whether it was actually available (it can be
-- missing right after login; callers then retry instead of guessing).
-- English text matching -- fine for this (English-client, private) build.
local function UseText(itemID)
    local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
    if not ok or not data or not data.lines or #data.lines < 2 then return "", false end
    local parts = {}
    for _, line in ipairs(data.lines) do
        local t = line.leftText
        if t and not IsSecret(t) then parts[#parts + 1] = t end
    end
    return table.concat(parts, "\n"):lower(), true
end

-- A red "Requires ..." line on the item's tooltip: this character can't use it yet (a Heavy
-- Silk Bandage before First Aid 150). The game colours an unmet requirement red on every
-- client, so no skill lookup is needed. nil = tooltip not loaded yet.
local function UnmetRequirement(itemID)
    local ok, data = pcall(C_TooltipInfo.GetItemByID, itemID)
    if not ok or not data or not data.lines or #data.lines < 2 then return nil end
    for _, line in ipairs(data.lines) do
        local t, c = line.leftText, line.leftColor
        if t and not IsSecret(t) and t:find("^Requires") and c and c.r and c.g
            and c.r > 0.9 and c.g < 0.3 then
            return true
        end
    end
    return false
end

local function CurrentExpansion()
    return LE_EXPANSION_LEVEL_CURRENT or (GetExpansionLevel and GetExpansionLevel()) or 0
end

-- Scrolls (the user 12-26): only the basic stat scrolls (Agility, Strength, Stamina, Intellect, Spirit, Protection,
-- ranks I-IV) are offered anywhere automatic: the Consumables bar, the sigil's "not applied yet", its add list, "used
-- from another bar". A Forever mage's Comprehension scrolls (imbues, familiars, utility: dozens) never: "there's so many
-- you could choose from, and having to click what you don't want to use". One you drop on a bar yourself stays.
local BASIC_SCROLL = { Agility = true, Strength = true, Stamina = true, Intellect = true, Spirit = true, Protection = true }
local function ScrollOK(name)
    if type(name) ~= "string" or not name:find("^Scroll") then return true end
    local stat = name:match("^Scroll of (%a+)$") or name:match("^Scroll of (%a+) [IVX]+$")
    return stat ~= nil and BASIC_SCROLL[stat] == true
end
VB.ScrollOK = ScrollOK

-- Returns job, or nil when the item doesn't belong on the bar.
-- `pending` is true when item data isn't loaded yet (try again later).
local function Classify(itemID)
    if HEALTHSTONES[itemID] then return "healthstone" end
    local name, _, _, _, minLevel, _, _, _, _, _, _, classID, subID, _, expac = C_Item.GetItemInfo(itemID)
    if not name or expac == nil then
        C_Item.RequestLoadItemDataByID(itemID)
        return nil, true
    end
    if not ScrollOK(name) then return nil end   -- (a Comprehension scroll: "Imbue a dagger ..." took the oil spot, 12-26)
    if classID ~= CLASS_CONSUMABLE then
        -- WoW Forever: raw fish (Raw Sunscale Salmon, Raw Rockscale Cod...) are cooking materials you can also
        -- eat, with no buff: plain food for between pulls. The user, 2026-11-13: "i have fish in my bag that
        -- is just reg food". Blizzard files them as Trade Goods, so the consumable check skipped them.
        if IS_FOREVER and classID == CLASS_TRADEGOODS then
            if minLevel and minLevel > UnitLevel("player") then return nil end
            local txt, ready = UseText(itemID)
            if not ready then return nil, true end
            if txt:find("while eating") and txt:find("restores.-health") and not txt:find("well fed") then
                return "eat"
            end
        end
        return nil
    end
    -- At max level only current-expansion items count (no old leveling food in
    -- M+). While leveling, anything usable at your level does; the best one
    -- wins by item level below.
    -- Mage food (Conjured Mana Bun) is an old item but the best free food at any level.
    local lname = name:lower()
    local conjured = subID == SUB.Fooddrink and lname:find("^conjured")
    local leveling = GetMaxLevelForPlayerExpansion and UnitLevel("player") < GetMaxLevelForPlayerExpansion()
    if not leveling and not conjured and expac < CurrentExpansion() then return nil end
    if minLevel and minLevel > UnitLevel("player") then return nil end
    if subID == SUB.Potion then
        local txt, ready = UseText(itemID)
        if not ready then return nil, true end
        if txt:find("restores? [%d,%.]+ health") or txt:find("heal") then return "health" end
        if txt:find("restores? [%d,%.]+ mana") then return "mana" end
        -- combat potions are identified positively (primary stat / damage);
        -- invisibility, water-breathing and other utility potions get no button
        -- WoW Forever: Frenzy potions (energy / rage users' raid potion; the user, 2026-12-11: "how do i get
        -- thistle tea, frenzy on the same bar as the major healing")
        if txt:find("strength") or txt:find("agility") or txt:find("intellect")
            or txt:find("primary stat") or txt:find("damage") or txt:find("attack power") or txt:find("haste")
            or txt:find("attack speed") or txt:find("[%d,%.]+ energy") or txt:find("[%d,%.]+ rage") then
            return "combat"
        end
        return nil
    elseif subID == SUB.Bandage then
        -- the user, 2026-11-12: "why is bandages not in the bar with the potions and food"
        local unmet = UnmetRequirement(itemID)
        if unmet == nil then return nil, true end
        if unmet then return nil end
        return "bandage"
    elseif subID == SUB.Flasksphials then
        return "flask"
    elseif subID == SUB.Fooddrink then
        local txt, ready = UseText(itemID)
        if not ready then return nil, true end
        if lname:find("feast") or txt:find("set out") or txt:find("feast") then return "feast" end
        if txt:find("well fed") then return "food" end
        -- plain food / water (no buff): eat / drink slots, to recover between pulls.
        -- Food that restores both (Bobbing Apple) is also a drink candidate.
        local hp, mp = txt:find("restores.-health"), txt:find("restores.-mana")
        if hp then return "eat", nil, mp and "drink" or nil end
        if mp then return "drink" end
        return nil
    elseif subID == SUB.Itemenhancement then
        return "oil"
    elseif subID == SUB.VantusRune then
        return "vantus"
    elseif lname:find("augment rune") then
        return "rune"
    elseif subID == SUB.Other then
        -- Midnight files weapon oils/stones as consumable "Other" (e.g. Thalassian
        -- Phoenix Oil = class 0 / subclass 8), not "Item Enhancement".
        if lname:find(" oil$") or lname:find("whetstone") or lname:find("weightstone")
            or lname:find("sharpening") or UseText(itemID):find("your weapon") then
            return "oil"
        end
    end
    -- energy / rage right now that isn't a potion (Thistle Tea: "Instantly restores 100 energy"), so it has its
    -- own cooldown and its own button next to the combat potion (the user, 2026-12-11)
    if subID ~= SUB.Fooddrink and subID ~= SUB.Bandage then
        -- (a tooltip not loaded yet is no reason to retry: this runs for every other consumable, and the next bag
        -- change rebuilds anyway)
        local txt = UseText(itemID)
        if txt:find("restores? [%d,%.]+ energy") or txt:find("restores? [%d,%.]+ rage") then return "energy" end
    end
    return nil
end

-- What a buff food's buff is worth to THIS character, so a fishing-skill fish doesn't win
-- over an attack-power one just by being the bigger stack (the user, 2026-11-06, WoW
-- Forever). 30 = your main stat (attack power / strength / agility for physical fighters,
-- intellect / spell power / healing for casters), 20 = secondary combat stats, 10 =
-- stamina / spirit / regen, 0 = anything else (fishing skill, swim speed, ...).
-- Your main stat: "str" / "agi" / "int", or nil when it can't be told (then all three
-- count). Strength and agility are kept apart (Codex review: a hunter's agility food
-- shouldn't tie with strength food).
local CLASS_STAT = { WARRIOR = "str", DEATHKNIGHT = "str", ROGUE = "agi", HUNTER = "agi",
    DEMONHUNTER = "agi", MAGE = "int", PRIEST = "int", WARLOCK = "int", EVOKER = "int" }
local STAT_IDS = { [1] = "str", [2] = "agi", [4] = "int" }
-- The main stats each class's specs can have: a spec answer outside the set is wrong
-- (Demon Hunter includes Devourer, the intellect spec; Codex review).
local CLASS_STATS = {
    WARRIOR = { str = true }, DEATHKNIGHT = { str = true }, PALADIN = { str = true, int = true },
    ROGUE = { agi = true }, HUNTER = { agi = true }, DEMONHUNTER = { agi = true, int = true },
    MONK = { agi = true, int = true }, DRUID = { agi = true, int = true }, SHAMAN = { agi = true, int = true },
    MAGE = { int = true }, PRIEST = { int = true }, WARLOCK = { int = true }, EVOKER = { int = true },
}
local function MainStat()
    local _, class = UnitClass("player")
    -- WoW Forever: the spec data is a placeholder for its Classic-style characters (a rogue
    -- reported spec 1 with intellect as main stat, 2026-11-07, so attack power food lost to a
    -- fishing fish again). Go by class there.
    local forever = (select(4, GetBuildInfo()) or 0) < 100000
    if not forever then
        -- retail: the spec's primary stat, through C_SpecializationInfo (the old globals can
        -- be turned off; Codex review)
        local SI = C_SpecializationInfo
        local getSpec = (SI and SI.GetSpecialization) or _G.GetSpecialization
        local getInfo = (SI and SI.GetSpecializationInfo) or _G.GetSpecializationInfo
        if getSpec and getInfo then
            local ok, spec = pcall(getSpec)
            if ok and type(spec) == "number" and spec > 0 then
                local ok2, _, _, _, _, _, primary = pcall(getInfo, spec)
                local stat = ok2 and STAT_IDS[primary]
                -- never trust an answer the class can't have (an intellect rogue)
                local allowed = CLASS_STATS[class]
                if stat and (not allowed or allowed[stat]) then return stat end
            end
        end
    end
    return CLASS_STAT[class]   -- nil for hybrids with no spec to go by (druid, paladin, shaman, monk)
end
local MAIN_WORDS = {
    str = { "strength", "attack power" },
    agi = { "agility", "attack power" },
    int = { "intellect", "spell power", "spell damage", "healing done", "healing and damage" },
}
local SECONDARY_WORDS = { "critical", "haste", "mastery", "versatility", "hit rating", "chance to hit", "expertise" }
local SURVIVAL_WORDS = { "stamina", "spirit", "mana every", "mana per", "health every", "armor" }
local function anyOf(txt, words)
    for _, w in ipairs(words) do if txt:find(w, 1, true) then return true end end
    return false
end
local function FoodScore(itemID)
    local txt = UseText(itemID)
    local stat = MainStat()
    if stat then
        if anyOf(txt, MAIN_WORDS[stat]) then return 30 end
    elseif anyOf(txt, MAIN_WORDS.str) or anyOf(txt, MAIN_WORDS.agi) or anyOf(txt, MAIN_WORDS.int) then
        return 30
    end
    if anyOf(txt, SECONDARY_WORDS) then return 20 end
    if anyOf(txt, SURVIVAL_WORDS) then return 10 end
    return 0
end

local function Quality(itemID)
    local fn = C_TradeSkillUI and C_TradeSkillUI.GetItemCraftedQualityByItemInfo
    local ok, q = pcall(fn or function() end, itemID)
    return (ok and q) or 0
end

-- Is this job wanted where the player is right now?
local function JobWanted(job)
    -- eat / drink at max level too: buff food is for the pull, not for topping off between
    -- packs (the player, 2026-10-30: "i am not going to constantly use harandar celebration to heal")
    if job == "mana" or job == "drink" then   -- only for characters with a mana pool
        return (UnitPowerMax("player", Enum.PowerType.Mana) or 0) > 0
    end
    if job == "energy" then   -- energy or rage users only
        return (UnitPowerMax("player", Enum.PowerType.Energy) or 0) > 0 or (UnitPowerMax("player", Enum.PowerType.Rage) or 0) > 0
    end
    if job == "vantus" then
        local inInst, instType = IsInInstance()
        return inInst and instType == "raid"
    end
    return true
end

-- WoW Forever: plain vendor food and water by level, for the eat / drink spot when your bags hold none. The
-- user, 2026-11-13: "we have an item that gives well fed, but i also need a spot for just normal food, im not
-- gonna waste well fed food on grinding to heal between pulls". On Forever most cooked food is well fed
-- (Mithril Head Trout: +20 attack power), and the trout was the only food in the bags, so no eat spot showed.
-- Every item below is from Blizzard's Forever item data (checked 2026-11-13): no buff, sold by innkeepers and
-- food vendors, and each tier restores more than the well-fed food of its level.
local VENDOR_FOOD = {
    eat = {
        { 45, { 8952, 8950, 8932, 8953, 8948 } },   -- Roasted Quail, Homemade Cherry Pie, Alterac Swiss, Deep Fried Plantains, Dried King Bolete
        { 35, { 4599, 4601, 3927, 4602 } },         -- Cured Ham Steak, Soft Banana Bread, Fine Aged Cheddar, Moon Harvest Pumpkin
        { 25, { 3771, 4544, 1707 } },               -- Wild Hog Shank, Mulgore Spice Bread, Stormwind Brie
        { 15, { 3770, 4542, 422 } },                -- Mutton Chop, Moist Cornbread, Dwarven Mild
        { 5,  { 2287, 4541, 414 } },                -- Haunch of Meat, Freshly Baked Bread, Dalaran Sharp
        { 1,  { 117, 4540 } },                      -- Tough Jerky, Tough Hunk of Bread
    },
    drink = {
        { 45, { 8766 } }, { 35, { 1645 } }, { 25, { 1708 } },   -- Morning Glory Dew, Moonberry Juice, Sweet Nectar
        { 15, { 1205 } }, { 5, { 1179 } }, { 1, { 159 } },      -- Melon Juice, Ice Cold Milk, Refreshing Spring Water
    },
}
-- the item of your level's tier sold nearest to you (VoidGPS), else the tier's first; plus that vendor
local function VendorFood(job)
    local lvl = UnitLevel("player") or 1
    local goods = _G.VoidGPS and _G.VoidGPS.Goods
    for _, tier in ipairs(VENDOR_FOOD[job]) do
        if lvl >= tier[1] then
            local pick, vendor, yards
            for _, id in ipairs(tier[2]) do
                local ok, e = pcall(goods and goods.Get or function() end, goods, id)
                local v = ok and e and e.vendors and e.vendors[1]
                if v and v.yards and (not yards or v.yards < yards) then pick, vendor, yards = id, v, v.yards end
            end
            return pick or tier[2][1], vendor
        end
    end
end

-- Best item per job from the bags.
function VB:CollectConsumables()
    local hidden = VoidBarsCharDB.hiddenItems or {}
    local best, pending = {}, false
    local seen = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not seen[id] and not hidden[id] then
                seen[id] = true
                local job1, wait, job2 = Classify(id)   -- job2: food that also restores mana
                if wait then pending = true end
                for _, job in ipairs({ job1 or false, job2 or false }) do
                if job and JobWanted(job) then
                    local cand = {
                        kind = "item", id = id, job = job,
                        q = Quality(id),
                        ilvl = select(4, C_Item.GetItemInfo(id)) or 0,
                        fleeting = (C_Item.GetItemNameByID(id) or ""):lower():find("fleeting") and 1 or 0,
                        count = C_Item.GetItemCount(id, false, true) or 0,
                        -- buff food: what the buff is worth to you comes first
                        score = (job == "food") and FoodScore(id) or 0,
                    }
                    local cur = best[job]
                    -- better = the more useful buff (buff food), then higher item level
                    -- (newer/stronger, matters while leveling), then crafted quality,
                    -- then free cauldron flask, then stack
                    local better
                    if not cur then better = true
                    elseif cand.score ~= cur.score then better = cand.score > cur.score
                    elseif cand.ilvl ~= cur.ilvl then better = cand.ilvl > cur.ilvl
                    elseif cand.q ~= cur.q then better = cand.q > cur.q
                    elseif cand.fleeting ~= cur.fleeting then better = cand.fleeting > cur.fleeting
                    else better = cand.count > cur.count end
                    if better then best[job] = cand end
                end
                end
            end
        end
    end
    -- WoW Forever: no plain food / water in the bags -> the spot stays, greyed, showing what to buy; a click
    -- routes you to the vendor (VendorFood above). Shift+right-click hides it like any item. Before the
    -- one-button rule below, so a food that does both doesn't get a "buy water" spot next to it (Sol review).
    if IS_FOREVER then
        for _, job in ipairs({ "eat", "drink" }) do
            if not best[job] and JobWanted(job) then
                local id, vendor = VendorFood(job)
                if id and not hidden[id] then
                    best[job] = { kind = "item", id = id, job = job, missing = true, vendor = vendor }
                end
            end
        end
    end
    -- one food that does both (Bobbing Apple) gets one button, not eat + drink
    if best.drink and best.eat and best.drink.id == best.eat.id then best.drink = nil end
    -- recovery spell: the first one this character knows (Shift+right-click hides it)
    for _, name in ipairs(RECOVER_SPELLS) do
        local info = C_Spell.GetSpellInfo(name)
        local sid = info and info.spellID
        if sid and not hidden["s" .. sid] and C_SpellBook.IsSpellKnownOrInSpellBook(sid) then
            best.recover = { kind = "spell", id = sid, job = "recover" }
            break
        end
    end
    -- group buff: the one this class has (Mark of the Wild, Arcane Intellect, ...)
    for _, name in ipairs(GROUP_BUFFS) do
        local info = C_Spell.GetSpellInfo(name)
        local sid = info and info.spellID
        if sid and not hidden["s" .. sid] and C_SpellBook.IsSpellKnownOrInSpellBook(sid) then
            best.buff = { kind = "spell", id = sid, job = "buff" }
            break
        end
    end
    local list = {}
    for _, job in ipairs(JOB_ORDER) do
        if best[job] then list[#list + 1] = best[job] end
    end
    return list, pending
end

-- Pets: hunter Call Pet for each stable slot holding a pet (Call Pet 1 alone when the
-- stable list isn't known), then the class's other pet buttons you know. Shift+right-click
-- hides one, like a consumable.
function VB:CollectPets()
    local _, class = UnitClass("player")
    local hidden = VoidBarsCharDB.hiddenItems or {}
    local list = {}
    local function add(sid)
        if sid and not hidden["s" .. sid] and C_SpellBook.IsSpellKnownOrInSpellBook(sid) then
            list[#list + 1] = { kind = "spell", id = sid, job = "pet" }
        end
    end
    if class == "HUNTER" then
        local pets = C_StableInfo and C_StableInfo.GetActivePetList and C_StableInfo.GetActivePetList()
        local slotted = {}
        for _, p in ipairs(pets or {}) do slotted[p.slotID] = true end
        if not next(slotted) then slotted[1] = true end
        for slot, sid in ipairs(CALL_PET) do
            if slotted[slot] then add(sid) end
        end
    end
    for _, name in ipairs(PET_SPELLS[class] or {}) do
        local info = C_Spell.GetSpellInfo(name)
        add(info and info.spellID)
    end
    return list, false
end

----------------------------------------------------------------------
-- Travel: hearthstone, class teleport, Teleport Home (housing), Switch
-- Flight Style, random mount, then YOUR list (mounts / toys / items /
-- spells). Drag a mount, toy, item or spell onto the bar to add it;
-- shift+right-click removes. Hidden in dungeons and raids by default.
----------------------------------------------------------------------
local HEARTHSTONE = 6948
local SWITCH_FLIGHT_STYLE = 460002
local RANDOM_FAVORITE_MOUNT = 150544
local CLASS_TRAVEL = {
    50977,    -- Death Gate (DK)
    193753,   -- Dreamwalk (druid)
    126892,   -- Zen Pilgrimage (monk)
    556,      -- Astral Recall (shaman)
}

VB.house = nil   -- first owned house (from PLAYER_HOUSE_LIST_UPDATED)

-- Identity for hiding / dedup: a swap-back entry (normal helm shown while the
-- fishing hat is worn) keeps the PROFESSION item's identity.
local function EntryKey(e) return e.kind .. ":" .. tostring(e.swapFor or e.id) end

-- Known by this character, including general/account spells like Switch Flight
-- Style that IsPlayerSpell() alone does not report.
local function Known(spellID)
    local sb = C_SpellBook
    -- IsPlayerSpell only exists with Blizzard's deprecation fallbacks on
    if IsPlayerSpell and IsPlayerSpell(spellID) then return true end
    if sb and sb.IsSpellKnown and sb.IsSpellKnown(spellID) then return true end
    return sb and sb.IsSpellKnownOrInSpellBook and sb.IsSpellKnownOrInSpellBook(spellID) or false
end

-- The smart bars' lists, hidden buttons and first-run seeding are PER CHARACTER
-- (VoidBarsCharDB). Up to 1.0.3 they were account-wide (VoidBarsDB), so a mount
-- dragged on as one character showed on all of them (the player, 2026-11-02).
local MOVED = { "lists", "hiddenBy", "hiddenItems", "travelSeeded", "professionsSeeded" }

local function DeepCopy(t)
    if type(t) ~= "table" then return t end
    local o = {}
    for k, v in pairs(t) do o[k] = DeepCopy(v) end
    return o
end

-- ADDON_LOADED: a character that already used VoidBars keeps what it saw (a copy of
-- the old shared lists, now its own); a new character starts fresh and seeds from
-- its own bars. The shared copy stays for characters not logged in since.
function VB:MigrateSmartLists()
    local char, acct = VoidBarsCharDB, VoidBarsDB
    if char.smartPerChar then return end
    if acct.travelList then   -- 0.3 data
        acct.lists = acct.lists or {}
        acct.lists.travel = acct.lists.travel or acct.travelList
        acct.travelList = nil
    end
    if acct.hiddenTravel then   -- 0.3 data
        acct.hiddenBy = acct.hiddenBy or {}
        acct.hiddenBy.travel = acct.hiddenTravel
        acct.hiddenTravel = nil
    end
    if char.imported or char.bars then   -- used VoidBars before this version
        for _, k in ipairs(MOVED) do
            if char[k] == nil then char[k] = DeepCopy(acct[k]) end
        end
    end
    char.smartPerChar = true
end

-- The player's own list for a bar (travel, professions, random), per character.
local function CuratedList(barKey)
    VoidBarsCharDB.lists = VoidBarsCharDB.lists or {}
    VoidBarsCharDB.lists[barKey] = VoidBarsCharDB.lists[barKey] or {}
    return VoidBarsCharDB.lists[barKey]
end
VB.CuratedList = CuratedList

-- Automatic entries the player right-clicked away, per bar.
local function HiddenSet(barKey)
    VoidBarsCharDB.hiddenBy = VoidBarsCharDB.hiddenBy or {}
    VoidBarsCharDB.hiddenBy[barKey] = VoidBarsCharDB.hiddenBy[barKey] or {}
    return VoidBarsCharDB.hiddenBy[barKey]
end
VB.HiddenSet = HiddenSet

-- Is a saved entry still usable by this character?
local function Owned(e)
    if e.kind == "mount" then
        local name, _, _, _, _, _, _, _, _, _, collected = C_MountJournal.GetMountInfoByID(e.id)
        return name and collected
    elseif e.kind == "toy" then
        return PlayerHasToy(e.id)
    elseif e.kind == "spell" then
        return Known(e.id)
    elseif e.kind == "item" then
        return (C_Item.GetItemCount(e.id) or 0) > 0 or C_Item.IsEquippedItem(e.id)
    elseif e.kind == "macro" then
        return (GetMacroIndexByName(e.id) or 0) > 0   -- deleted or renamed -> drops off
    end
    return true
end

-- Builder shared by curated bars: auto entries (hideable) + the player's list.
local function NewCollector(barKey)
    local hidden = HiddenSet(barKey)
    local list, seen = {}, {}
    local function add(e, curated)
        local k = EntryKey(e)
        -- hidden applies to your own copies too (dragging an item back clears it)
        if seen[k] or hidden[k] then return end
        seen[k] = true
        e.curated = curated
        list[#list + 1] = e
    end
    local function addCurated()
        for _, e in ipairs(CuratedList(barKey)) do
            if Owned(e) then
                local entry = { kind = e.kind, id = e.id }
                -- a worn profession item (fishing rod) shows its swap-back piece
                if barKey == "professions" and e.kind == "item" and C_Item.IsEquippedItem(e.id) then
                    entry = VB.ProfessionSwap(e.id)
                elseif barKey == "pvp" and e.kind == "item" and VB.PvPEntry then
                    entry = VB.PvPEntry(e.id)
                end
                add(entry, entry.swapFor == nil)
            end
        end
    end
    return list, add, addCurated
end

local function HiddenInInstance(barKey)
    local inInst, instType = IsInInstance()
    -- shown by default (2026-10-25, the user: "i dont want them hidden"); only an
    -- explicit false from the option hides the bar in dungeons / raids
    return inInst and (instType == "party" or instType == "raid") and VB:BarConfig(barKey).inInstances == false
end

-- Profile slots in action-bar order (for seeding lists).
local function ProfileEntries()
    local p = VB.Profiles and VB:Profiles().Default
    if not p then return nil end
    local slots = {}
    for slot in pairs(p.actions) do slots[#slots + 1] = slot end
    table.sort(slots)
    local out = {}
    for _, slot in ipairs(slots) do out[#out + 1] = p.actions[slot] end
    return out
end

-- `pick(a)` returns an entry, or nil, true when the item's data isn't loaded
-- yet -- then the seed stays open and runs again on the next rebuild.
local function SeedList(barKey, flag, pick)
    if VoidBarsCharDB[flag] then return end
    local entries = ProfileEntries()
    if not entries then return end
    local list, have, waiting = CuratedList(barKey), {}, false
    for _, e in ipairs(list) do have[EntryKey(e)] = true end
    for _, a in ipairs(entries) do
        local e, notReady = pick(a)
        if notReady then waiting = true end
        if e and not have[EntryKey(e)] then
            have[EntryKey(e)] = true
            list[#list + 1] = e
        end
    end
    if not waiting then VoidBarsCharDB[flag] = true end
    return waiting
end

----------------------------------------------------------------------
-- Travel
----------------------------------------------------------------------
-- First run: start the list with the mounts and teleport toys already on the
-- player's bars (their "Default" profile), so the bar isn't empty.
function VB:SeedTravelList()
    return SeedList("travel", "travelSeeded", function(a)
        if a.t == "summonmount" and a.id and a.id ~= 268435455 then
            return { kind = "mount", id = a.id }
        elseif a.t == "item" and a.toy then
            local txt, ready = UseText(a.id)
            if not ready then return nil, true end
            if txt:find("teleport") or txt:find("return") then return { kind = "toy", id = a.id } end
        end
    end)
end

function VB:CollectTravel()
    if HiddenInInstance("travel") then return {}, false end
    local list, add, addCurated = NewCollector("travel")
    if (C_Item.GetItemCount(HEARTHSTONE) or 0) > 0 then add({ kind = "item", id = HEARTHSTONE }) end
    for _, sid in ipairs(CLASS_TRAVEL) do
        if Known(sid) then add({ kind = "spell", id = sid }) end
    end
    if self.house then add({ kind = "house", id = "home" }) end
    if Known(SWITCH_FLIGHT_STYLE) then add({ kind = "spell", id = SWITCH_FLIGHT_STYLE }) end
    add({ kind = "spell", id = RANDOM_FAVORITE_MOUNT })
    addCurated()
    return list, false
end

----------------------------------------------------------------------
-- Professions: every active ability of each profession you have (craft
-- window, Disenchant, Cooking Fire, Fishing, ...), your profession gear in
-- your bags (rods, hats, tools), then your own list.
----------------------------------------------------------------------
local PROFESSION_WORDS = {
    "alchemy", "blacksmithing", "enchanting", "engineering", "herbalism", "inscription",
    "jewelcrafting", "leatherworking", "mining", "skinning", "tailoring",
    "cooking", "fishing", "archaeology",
}
local CLASS_PROFESSION = Enum.ItemClass and Enum.ItemClass.Profession or 19

-- Profession-related by its tooltip: "Requires Fishing", or gear that boosts a
-- profession ("Equip: +11 Midnight Fishing Skill" -- the fishing hat is plain
-- armor, class 4). Returns true/false, plus "not loaded yet" so callers can wait.
local profCache = {}
local function RequiresProfession(itemID)
    if profCache[itemID] ~= nil then return profCache[itemID] end
    local txt, ready = UseText(itemID)
    if not ready then return false, true end
    local hit = false
    for _, w in ipairs(PROFESSION_WORDS) do
        if txt:find("requires " .. w) or txt:find(w .. " skill") then hit = true break end
    end
    profCache[itemID] = hit
    return hit
end

-- First run: the profession items already on the player's bars (rod, hat,
-- repair hammer, engineering gear, ...). Profession SPELLS are automatic.
function VB:SeedProfessionList()
    return SeedList("professions", "professionsSeeded", function(a)
        if a.t == "item" and not a.toy and a.id then
            local name, _, _, _, _, _, _, _, _, _, _, classID = C_Item.GetItemInfo(a.id)
            if not name then C_Item.RequestLoadItemDataByID(a.id) return nil, true end
            if classID == CLASS_PROFESSION then return { kind = "item", id = a.id } end
            local needs, notReady = RequiresProfession(a.id)
            if notReady then return nil, true end
            if needs then return { kind = "item", id = a.id } end
        end
    end)
end

----------------------------------------------------------------------
-- Profession gear swap (fishing hat, fishing rod, ...): while you WEAR the
-- profession piece, its button shows and equips the normal item you had in
-- that slot, so one button switches back and forth. The normal piece per
-- slot is remembered whenever non-profession gear is equipped there.
----------------------------------------------------------------------
function VB.IsProfessionGear(id)
    local name, _, _, _, _, _, _, _, _, _, _, classID = C_Item.GetItemInfo(id)
    if not name then C_Item.RequestLoadItemDataByID(id) return false, true end
    if classID == CLASS_PROFESSION then return true end
    if classID == Enum.ItemClass.Armor or classID == Enum.ItemClass.Weapon then
        return RequiresProfession(id)
    end
    return false
end

local function SlotOfEquipped(id)
    for slot = 1, 19 do
        if GetInventoryItemID("player", slot) == id then return slot end
    end
end

-- Entry for a profession item: itself, or -- while it's worn -- the remembered
-- normal piece for that slot (if it's in your bags).
-- Nothing remembered yet (e.g. already wearing the hat when this was added):
-- the highest item-level non-profession piece in the bags with the same
-- equip type (head for a hat, two-hander for a fishing pole).
local function BestBagPieceLike(id)
    local invType = C_Item.GetItemInventoryTypeByID(id)
    if not invType then return nil end
    local best, bestLvl
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local cand = info and info.itemID
            if cand and cand ~= id and C_Item.GetItemInventoryTypeByID(cand) == invType then
                local isGear, notReady = VB.IsProfessionGear(cand)
                if not isGear and not notReady then
                    local lvl = C_Item.GetDetailedItemLevelInfo(info.hyperlink or cand) or 0
                    if not bestLvl or lvl > bestLvl then best, bestLvl = cand, lvl end
                end
            end
        end
    end
    return best
end

function VB.ProfessionSwap(id)
    local slot = SlotOfEquipped(id)
    local main = slot and VoidBarsCharDB.mainGear and VoidBarsCharDB.mainGear[slot]
    if not (main and (C_Item.GetItemCount(main) or 0) > 0) then main = BestBagPieceLike(id) end
    if main and main ~= id and (C_Item.GetItemCount(main) or 0) > 0 then
        return { kind = "item", id = main, swapFor = id }
    end
    return { kind = "item", id = id }
end

local function RememberMainGear(slot, tries)
    local id = GetInventoryItemID("player", slot)
    if not id then return end
    -- riding gear we put on for a ride (MountGear.lua) is not your main piece
    if VB.MountGear and VB.MountGear:Holds(slot) then return end
    local isGear, notReady = VB.IsProfessionGear(id)
    if notReady then
        -- item data not loaded yet: check again shortly if it's still the same item
        if (tries or 0) < 5 then
            C_Timer.After(1, function()
                if GetInventoryItemID("player", slot) == id then RememberMainGear(slot, (tries or 0) + 1) end
            end)
        end
    elseif not isGear then
        VoidBarsCharDB.mainGear = VoidBarsCharDB.mainGear or {}
        VoidBarsCharDB.mainGear[slot] = id
    end
end

----------------------------------------------------------------------
-- PvP gear swap (the user, 2026-11-19: "a pvp bar that can hold anything and allows switching of any items that
-- that pvp item went to"; picked: one click puts the PvP piece on, the button then puts back what it replaced).
-- Whenever a piece on the PvP bar goes on in a slot, the piece it pushed off is remembered for it:
-- VoidBarsCharDB.pvpBack[pvpItemID] = { id = replaced itemID, slot = slot }. Riding gear we put on for a ride
-- doesn't count as "replaced": the piece under it does (MountGear's saved one).
----------------------------------------------------------------------
local worn = {}   -- slot -> item LINK worn there (to know what a change pushed off, down to its suffix / enchant)

-- "item:12345:0:..." from a link: the exact copy ("of the Owl", an enchant), and no brackets for a macro to parse
-- (Astra: by item ID alone the wrong copy could go back on)
local function ItemString(link)
    if type(link) ~= "string" or IsSecret(link) then return nil end
    return link:match("|H(item:[^|]+)|h")
end
local function LinkID(link)
    return type(link) == "string" and not IsSecret(link) and C_Item.GetItemInfoInstant(link) or nil
end

local function PvPList()
    local out = {}
    for _, e in ipairs(CuratedList("pvp")) do
        if e.kind == "item" then out[e.id] = true end
    end
    return out
end
function VB.IsPvPItem(id) return id and PvPList()[id] or false end

local function PvPBack()
    VoidBarsCharDB.pvpBack = VoidBarsCharDB.pvpBack or {}
    return VoidBarsCharDB.pvpBack
end

local MAIN, OFF = 16, 17
local offGone, offGoneAt, lastMainAt   -- the off-hand that just came off (a two-hander going on), whichever event comes first

-- takes both hands: two-handers, and on retail bows / guns / crossbows too (they sit in the main hand; Astra)
local function isTwoHander(id)
    local loc = id and select(4, C_Item.GetItemInfoInstant(id))
    return loc == "INVTYPE_2HWEAPON"
        or (not IS_FOREVER and (loc == "INVTYPE_RANGED" or loc == "INVTYPE_RANGEDRIGHT")) or false
end

-- a copy of this item in the bags (C_Item.IsEquippedItem is true for ANY worn copy: with two of the same sword in
-- both hands, the one you took off looked "worn", Astra)
local function InBags(id)
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for s = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, s)
            if info and info.itemID == id then return true end
        end
    end
    return false
end

local function RememberPvPSwap(slot)
    local newLink, prevLink = GetInventoryItemLink("player", slot), worn[slot]
    local prevOffLink = worn[OFF]
    worn[slot] = newLink
    local new, prev = LinkID(newLink), LinkID(prevLink)
    local pvp = PvPList()
    local back = PvPBack()
    -- A two-hander pushed the off-hand off: it goes back with the one-hander (Sol). One swap fires two events in
    -- either order. Main-hand first: it still sees the off-hand in worn[OFF]. Off-hand first: it's kept in offGone
    -- for the main-hand event of the SAME swap only (Sol: a shield from an earlier swap got pinned on a later one).
    -- "The same swap" = the same frame: both events of one swap carry the same GetTime(), two swaps never do.
    if slot == OFF and not new and prevLink then
        if lastMainAt ~= GetTime() then offGone, offGoneAt = prevLink, GetTime() end
        return
    end
    local gone = nil
    if slot == MAIN then
        lastMainAt = GetTime()
        gone = offGoneAt == GetTime() and offGone or nil
        offGone, offGoneAt = nil, nil   -- used by this swap or by none
    end
    if not new or newLink == prevLink or not pvp[new] then return end
    local rec = back[new] or {}
    back[new] = rec
    rec.slot = slot   -- where it went: equipping it again goes there (trinkets, rings)
    -- the off-hand a two-hander pushed off just now (either event order)
    local offNow = slot == MAIN and isTwoHander(new) and (prevOffLink or gone) or nil
    -- a partner you picked (Shift+right-click menu) stays, whatever this swap pushed off; a shield a picked
    -- two-hander pushed off still goes back with your pick (Codex)
    if rec.picked then
        rec.off, rec.offStr = offNow and LinkID(offNow) or nil, offNow and ItemString(offNow) or nil
        -- the pick itself came off the off-hand (dual wield): it goes back to the main hand only (Codex)
        if rec.offStr and rec.offStr == rec.str then rec.off, rec.offStr = nil, nil end
        return
    end
    if not prev then
        -- nothing was in that hand: only a shield it pushed off goes back (Sol: it was lost)
        if offNow then rec.id, rec.str, rec.off, rec.offStr = nil, nil, LinkID(offNow), ItemString(offNow) end
        return
    end
    local mg = VB.MountGear
    local saved = mg and VoidBarsCharDB.mountSaved and VoidBarsCharDB.mountSaved[slot]
    if saved and saved.put == prev then
        local under = saved.back and LinkID(saved.back)
        -- getting down: the riding swap put THIS piece back, so what it replaced before stands (Sol)
        if under == new then return end
        -- it went on over riding gear: the piece under the riding gear is the one to go back to
        mg:Forget(slot)
        if under then rec.id, rec.str = under, ItemString(saved.back) end
    elseif mg and mg.WasRiding and mg.WasRiding(prev) then
        return   -- riding gear coming off isn't what this piece replaced
    elseif pvp[prev] then
        -- one PvP piece over another: this one goes back to the other's normal piece (each PvP button switches
        -- between itself and your normal piece; Sol: it was left with nothing to go back to). A shield this swap
        -- pushed off (PvP one-hander -> PvP two-hander) goes back too (Astra).
        local pr = back[prev]
        if pr and (pr.id or pr.off) and pr.id ~= new then   -- (a shield-only record counts too, Sol)
            rec.id, rec.str = pr.id, pr.str
            -- the off-hand you actually wore wins over one inherited from an older swap (Sol)
            if offNow then rec.off, rec.offStr = LinkID(offNow), ItemString(offNow)
            else rec.off, rec.offStr = pr.off, pr.offStr end
        end
    else
        rec.id, rec.str = prev, ItemString(prevLink)
        rec.off, rec.offStr = nil, nil
        if offNow then rec.off, rec.offStr = LinkID(offNow), ItemString(offNow) end
    end
end

-- Weapons switch in combat too (the game allows it), but a button can't change what it does mid-fight. A button
-- that flipped itself after each click went out of step with two PvP weapons or a refused swap (Astra), so a
-- weapon's button does two FIXED things, right whatever you wear: click = put this weapon on, right-click = your
-- own weapon (and off-hand) back. Ranged: slot 18 on WoW Forever, the main hand on retail (Astra).
local RANGED = IS_FOREVER and 18 or MAIN
local WEAPON_SLOT = { INVTYPE_WEAPON = MAIN, INVTYPE_2HWEAPON = MAIN, INVTYPE_WEAPONMAINHAND = MAIN,
    INVTYPE_WEAPONOFFHAND = OFF, INVTYPE_SHIELD = OFF, INVTYPE_HOLDABLE = OFF,
    INVTYPE_RANGED = RANGED, INVTYPE_RANGEDRIGHT = RANGED, INVTYPE_THROWN = RANGED }
local function EquipText(slot, str, offStr)
    return ("/equipslot %d %s"):format(slot, str) .. (offStr and ("\n/equipslot 17 " .. offStr) or "")
end

-- where your picked partner is worn: that exact copy first (two rings of one name, different suffixes; Codex),
-- else any copy
local function SlotOfPick(rec)
    if rec.str then
        for s = 1, 19 do
            if ItemString(GetInventoryItemLink("player", s)) == rec.str then return s end
        end
    end
    return SlotOfEquipped(rec.id)
end

-- can an item of this equip type go in that slot?
local FIT = { INVTYPE_TRINKET = { [13] = true, [14] = true }, INVTYPE_FINGER = { [11] = true, [12] = true },
    INVTYPE_WEAPON = { [MAIN] = true, [OFF] = true } }
local function FitsSlot(loc, s)
    if FIT[loc] then return FIT[loc][s] or false end
    if WEAPON_SLOT[loc] then return WEAPON_SLOT[loc] == s end
    return true   -- armor: one slot, the game puts it there anyway
end

-- the PvP bar's entry for an item on your list
local function TwoSlot(id)
    local _, _, _, loc = C_Item.GetItemInfoInstant(id)
    return loc == "INVTYPE_TRINKET" or loc == "INVTYPE_FINGER" or loc == "INVTYPE_WEAPON", loc
end
function VB.PvPEntry(id)
    local _, loc = TwoSlot(id)
    if not C_Item.IsEquippableItem(id) or loc == "INVTYPE_BAG" then
        return { kind = "item", id = id }   -- a potion, a scroll...: just used
    end
    local rec = PvPBack()[id]
    local slot = SlotOfEquipped(id)
    local wslot = WEAPON_SLOT[loc]
    local back = rec and rec.id
    local have = back and back ~= id and InBags(back)
    local backStr = have and (rec.str or ("item:" .. back)) or nil
    local off = rec and rec.off and InBags(rec.off) and (rec.offStr or ("item:" .. rec.off)) or nil
    -- the partner you picked, where you wear it now: the PvP piece goes in exactly that slot (Smotts' Compass in
    -- place of the Golden Banana, not whichever trinket the game picks; the user, 2026-11-20)
    local pickedSlot = rec and rec.picked and rec.id and not slot and SlotOfPick(rec) or nil
    -- only a slot this piece can go in (a picked one-hander in the off-hand is no spot for a two-hander; Codex)
    if pickedSlot and not FitsSlot(loc, pickedSlot) then pickedSlot = nil end
    if wslot then
        -- a weapon: click = this weapon on, right-click = your own weapon back (fixed, so right in combat too)
        local eq = slot or pickedSlot or (rec and rec.slot) or wslot
        local normStr, normOff, normID = backStr, off, have and back or nil
        if not slot then
            -- not worn: your own weapon is what's in that slot now, or, when that's another PvP weapon, ITS own
            local curLink = GetInventoryItemLink("player", eq)
            local curID = LinkID(curLink)
            local pr = curID and PvPList()[curID] and PvPBack()[curID]
            if rec and rec.picked and rec.id then
                -- your pick, whatever you wear now: the right-click is fixed for the fight (Codex)
                normID, normStr = rec.id, rec.str or ("item:" .. rec.id)
                normOff = isTwoHander(id) and ItemString(GetInventoryItemLink("player", OFF)) or nil
                if normOff == normStr then normOff = nil end   -- the pick itself sat in the off-hand
            elseif pr then
                normID, normStr = pr.id, pr.id and (pr.str or ("item:" .. pr.id))
                -- (a PvP one-hander kept your shield on: the shield you wear now goes back with it, Astra)
                normOff = (isTwoHander(id) and ItemString(GetInventoryItemLink("player", OFF))) or pr.offStr   -- worn now wins (Sol)
            elseif curID then
                normID, normStr = curID, ItemString(curLink)
                normOff = isTwoHander(id) and ItemString(GetInventoryItemLink("player", OFF)) or nil
            end
        end
        -- your weapon goes back where it fits: a two-hander picked for a one-hander worn in the off-hand goes in the
        -- main hand, with nothing for the off-hand (Codex)
        local putSlot = eq
        local normLoc = normID and select(4, C_Item.GetItemInfoInstant(normID))
        if normLoc and not FitsSlot(normLoc, eq) then putSlot = WEAPON_SLOT[normLoc] or eq end
        -- a two-hander takes both hands: no off-hand line after it (it would knock the two-hander off again)
        if normID and isTwoHander(normID) then normOff = nil end
        -- (the hand was empty before: the shield alone goes back)
        local backText = (normStr and EquipText(putSlot, normStr, normOff)) or (normOff and ("/equipslot 17 " .. normOff)) or nil
        -- right-click: worn = your own weapon back; not worn = this one on
        -- (a worn weapon with an on-use: left-click uses it, like a trinket; Codex)
        -- In combat the right-click keeps the direction it had when the fight began (a button can't change in
        -- combat): one swap per fight, it flips once the fight ends.
        return { kind = "item", id = id, pvp = true, weapon = true, worn = slot ~= nil, equipSlot = eq,
            use = slot ~= nil and C_Item.GetItemSpell(id) ~= nil,
            backID = normID, backText = backText,
            swapText = slot and backText or ("/equipslot %d item:%d"):format(eq, id) }
    end
    -- The PvP bar's clicks (the user, 2026-11-20: "right click swaps the item with what slot it goes in, left click
    -- uses the item if its usable"): the button always shows the PvP piece itself.
    --   left-click: use it (worn, with an on-use: a PvP trinket breaks free); otherwise nothing
    --   right-click: worn = the piece it replaced (or your pick) back on; not worn = it on, in your pick's slot /
    --   the slot it went to last time / where the game puts it
    local use = slot ~= nil and C_Item.GetItemSpell(id) ~= nil
    if slot then
        return { kind = "item", id = id, pvp = true, worn = true, use = use, backID = have and back or nil,
            backSlot = slot, swapText = have and EquipText(slot, backStr) or nil }
    end
    local twoSlot = TwoSlot(id)
    local es = pickedSlot or (twoSlot and rec and rec.slot) or nil
    return { kind = "item", id = id, pvp = true, worn = false, equipSlot = es,
        swapText = es and ("/equipslot %d item:%d"):format(es, id) or ("/equip item:%d"):format(id) }
end

-- Choosing what a PvP piece trades places with (the user, 2026-11-20: "i have no way to swap out that spot ...
-- Smotts compass which i would swap out with the golden banana, the mark of the chosen gets swapped out with
-- carrot ... in some bgs i would not use a mount so i would use something other than carrot").
-- Shift+right-click a PvP gear button: every piece in your bags or worn that fits the same slot, plus
-- "whatever it pushes off" (the automatic way), plus removing it from the bar.
-- VoidBarsCharDB.pvpBack[id].picked = true keeps the pick: swaps never overwrite it.
local function SlotGroup(id)
    local loc = id and select(4, C_Item.GetItemInfoInstant(id))
    if not loc or loc == "" then return nil end
    if WEAPON_SLOT[loc] then return "w" .. WEAPON_SLOT[loc] end
    if loc == "INVTYPE_ROBE" then return "INVTYPE_CHEST" end
    return loc
end

-- pieces that could trade places with item id: { id, link, str }, bags first, then worn; one per exact copy
function VB.PvPPartners(id)
    local group, out, seen = SlotGroup(id), {}, {}
    if not group then return out end
    local function add(link)
        local pid, str = LinkID(link), ItemString(link)
        if pid and pid ~= id and str and not seen[str] and SlotGroup(pid) == group then
            seen[str] = true
            out[#out + 1] = { id = pid, link = link, str = str }
        end
    end
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for s = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, s)
            if info and info.hyperlink then add(info.hyperlink) end
        end
    end
    for slot = 1, 19 do add(GetInventoryItemLink("player", slot)) end
    return out
end

-- the pick: a partner (from VB.PvPPartners) or nil = back to the automatic way
function VB.SetPvPPartner(id, p)
    local back = PvPBack()
    local rec = back[id] or {}
    back[id] = rec
    if p then
        rec.id, rec.str, rec.picked = p.id, p.str, true
        -- worn right now: the off-hand this piece pushed off stays recorded (no equip event would bring it back);
        -- not worn: the next swap records it (Codex)
        if not SlotOfEquipped(id) then rec.off, rec.offStr = nil, nil end
        -- the pick was that off-hand (dual wield): it goes back to the main hand only (Codex)
        if rec.offStr and rec.offStr == rec.str then rec.off, rec.offStr = nil, nil end
        -- the pick's slot only when this piece fits there (a one-hander in the off-hand: not a two-hander's; Codex)
        local ps = SlotOfEquipped(p.id)
        if ps and FitsSlot(select(4, C_Item.GetItemInfoInstant(id)), ps) then rec.slot = ps end
    else
        rec.picked = nil
    end
    VB:RunOutOfCombat("smartrebuild", function() VB:RebuildSmartBars() end)
end

function VB.PvPPartnerOf(id)
    local rec = PvPBack()[id]
    return rec and rec.picked and rec.id or nil
end

local gearEv = CreateFrame("Frame")
gearEv:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
gearEv:RegisterEvent("PLAYER_ENTERING_WORLD")
gearEv:SetScript("OnEvent", function(self, event, slot)
    if VB.partRunning and VB.partRunning.bars == false then self:UnregisterAllEvents() return end   -- (voidbars#1)
    if not VoidBarsCharDB then return end
    if event == "PLAYER_EQUIPMENT_CHANGED" and slot then
        RememberPvPSwap(slot)
        RememberMainGear(slot)
        if VB.RebuildSmartBars then
            VB:RunOutOfCombat("smartrebuild", function() VB:RebuildSmartBars() end)
        end
    else
        for s = 1, 19 do
            worn[s] = GetInventoryItemLink("player", s)
            RememberMainGear(s)
        end
    end
end)

function VB:CollectProfessions()
    if HiddenInInstance("professions") then return {}, false end
    local list, add, addCurated = NewCollector("professions")
    local bank = Enum.SpellBookSpellBank.Player
    -- GetProfessions() returns prof1, prof2, archaeology, fishing, cooking with
    -- nils for the ones you don't have: ipairs over that stopped at the first
    -- gap (no archaeology -> Fishing and Cooking were skipped). Walk all five.
    local p = { GetProfessions() }
    for n = 1, 5 do
        local idx = p[n]
        if idx then
            local _, _, _, _, numSpells, offset = GetProfessionInfo(idx)
            for i = 1, (numSpells or 0) do
                local info = C_SpellBook.GetSpellBookItemInfo(offset + i, bank)
                if info and info.spellID and not info.isPassive then
                    add({ kind = "spell", id = info.spellID })
                end
            end
        end
    end
    -- profession gear you're WEARING: offer the swap back to your normal piece
    local pending = false
    for slot = 1, 19 do
        local id = GetInventoryItemID("player", slot)
        if id then
            local isGear, notReady = VB.IsProfessionGear(id)
            if notReady then pending = true
            elseif isGear then add(VB.ProfessionSwap(id)) end
        end
    end
    -- profession gear sitting in the bags
    local seen = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            local id = info and info.itemID
            if id and not seen[id] then
                seen[id] = true
                local isGear, notReady = VB.IsProfessionGear(id)   -- e.g. fishing hat
                if notReady then
                    pending = true   -- not loaded yet: the rebuild retries shortly
                elseif isGear then
                    add({ kind = "item", id = id })
                end
            end
        end
    end
    addCurated()
    return list, pending
end

-- Add whatever is on the cursor to a curated bar's list.
function VB:AddCursorTo(barKey, label)
    local cType, i1, i2, i3 = GetCursorInfo()
    local e
    if cType == "mount" then
        for _, cand in ipairs({ i1, i2 }) do
            if type(cand) == "number" and C_MountJournal.GetMountInfoByID(cand) then e = { kind = "mount", id = cand } break end
        end
    elseif cType == "item" then
        e = { kind = (PlayerHasToy(i1) and "toy" or "item"), id = i1 }
    elseif cType == "spell" then
        e = { kind = "spell", id = i3 }
    elseif cType == "macro" then
        -- saved by name: macro indexes shift when you add or delete macros
        local name = GetMacroInfo(i1)
        if name and GetMacroIndexByName(name) ~= i1 then
            -- two macros with this name: the name would run the other one
            ClearCursor()
            self:Print(("two of your macros are named \"%s\". Rename one, then drag it on again."):format(name))
            return
        end
        e = { kind = "macro", id = name }
    end
    ClearCursor()
    if not e or not e.id then
        self:Print(("the %s bar takes mounts, toys, items, spells and macros."):format(label or barKey))
        return
    end
    if barKey == "reminder" and e.kind ~= "item" and e.kind ~= "spell" then
        self:Print("the reminder bar takes items and spells: what you need to keep up.")
        return
    end
    local key = EntryKey(e)
    -- An automatic entry (e.g. the Hearthstone) is never copied into your list:
    -- if it was hidden, dragging it back just un-hides it; if it's showing, nothing to do.
    local hidden = HiddenSet(barKey)
    if hidden[key] then
        hidden[key] = nil
        self:RebuildSmartBars()
        return
    end
    local bar = self.bars[barKey]
    for _, b in ipairs(bar and bar.buttons or {}) do
        if b.entry and EntryKey(b.entry) == key then return end   -- already on the bar
    end
    local list = CuratedList(barKey)
    for _, x in ipairs(list) do
        if EntryKey(x) == key then return end
    end
    list[#list + 1] = e
    if InCombatLockdown() then
        self:Print(("got it. It shows on the %s bar when the fight ends (the game's rule)."):format(label or barKey))
    end
    self:RebuildSmartBars()
end


-- Random: nothing automatic, only what you drag onto it (the user, 2026-10-30: "a bar
-- called random for people to put whatever in").
function VB:CollectRandom()
    local list, _, addCurated = NewCollector("random")
    addCurated()
    return list, false
end

-- PvP: like Random (anything you drag on), and gear on it swaps (VB.PvPEntry).
function VB:CollectPvP()
    local list, _, addCurated = NewCollector("pvp")
    addCurated()
    return list, false
end

local houseEv = CreateFrame("Frame")
houseEv:RegisterEvent("PLAYER_HOUSE_LIST_UPDATED")
houseEv:RegisterEvent("PLAYER_ENTERING_WORLD")
houseEv:SetScript("OnEvent", function(self, event, houses)
    if VB.partRunning and VB.partRunning.bars == false then self:UnregisterAllEvents() return end   -- (voidbars#1)
    if event == "PLAYER_ENTERING_WORLD" then
        if C_Housing and C_Housing.GetPlayerOwnedHouses then pcall(C_Housing.GetPlayerOwnedHouses) end
        return
    end
    local h = houses and houses[1]
    VB.house = (h and h.neighborhoodGUID and h.houseGUID and h.plotID) and h or nil
    -- always rebuild: a moved/replaced house changes the secure destination even
    -- when "has a house" stays true (RebuildSmartBars waits for combat to end)
    if VB.RebuildSmartBars then VB:RebuildSmartBars() end
end)

----------------------------------------------------------------------
-- Buttons (one engine for every kind of entry)
----------------------------------------------------------------------
local Smart = {}
local HOUSE_ICON = "Interface\\Icons\\INV_Misc_Rune_01"

local function SetCD(cd, start, duration, enable)
    if IsSecret(start) or IsSecret(duration) then
        pcall(cd.SetCooldown, cd, start, duration)
    elseif enable and enable ~= 0 and enable ~= false and duration and duration > 0 then
        cd:SetCooldown(start, duration)
    else
        cd:Clear()
    end
end

local function Tint(self, usable, noMana)
    if not IsSecret(usable) and usable == false then
        self.icon:SetVertexColor((noMana and VB.COLOR.noResource or VB.COLOR.unusable):GetRGB())
    else
        self.icon:SetVertexColor(1, 1, 1)
    end
end

function Smart:UpdateVisual()
    local e = self.entry
    if not e then return end
    self.Count:SetText("")
    self.vbPlus:SetShown(e.kind == "drop")
    -- PvP gear you're wearing: a small green corner, so you see which way a right-click goes
    if e.pvp and e.worn and not self.vbWorn then
        self.vbWorn = self:CreateTexture(nil, "OVERLAY")
        self.vbWorn:SetColorTexture(0.2, 1, 0.3, 0.9)
        self.vbWorn:SetSize(6, 6)
        self.vbWorn:SetPoint("TOPRIGHT", -2, -2)
    end
    if self.vbWorn then self.vbWorn:SetShown(e.pvp and e.worn or false) end
    if e.kind == "drop" then
        self.icon:SetTexture(nil)
        self.cooldown:Clear()
    elseif e.kind == "item" then
        self.icon:SetTexture(C_Item.GetItemIconByID(e.id))
        local count = C_Item.GetItemCount(e.id, false, true) or 0
        self.Count:SetText(count > 1 and count or "")
        -- a worn piece (PvP trinket) isn't in the bags but is there to use
        if count == 0 and not C_Item.IsEquippedItem(e.id) then self.icon:SetVertexColor(VB.COLOR.unusable:GetRGB())
        else Tint(self, C_Item.IsUsableItem(e.id)) end
        SetCD(self.cooldown, C_Container.GetItemCooldown(e.id))
    elseif e.kind == "toy" then
        local _, _, icon = C_ToyBox.GetToyInfo(e.id)
        self.icon:SetTexture(icon or C_Item.GetItemIconByID(e.id))
        self.icon:SetVertexColor(1, 1, 1)
        SetCD(self.cooldown, C_Container.GetItemCooldown(e.id))
    elseif e.kind == "spell" or e.kind == "mount" then
        local sid = e.kind == "mount" and select(2, C_MountJournal.GetMountInfoByID(e.id)) or e.id
        if e.kind == "mount" then
            local _, _, icon, _, usable = C_MountJournal.GetMountInfoByID(e.id)
            self.icon:SetTexture(icon)
            Tint(self, usable)
        else
            self.icon:SetTexture(C_Spell.GetSpellTexture(sid))
            Tint(self, C_Spell.IsSpellUsable(sid))
        end
        local ok, d = pcall(C_Spell.GetSpellCooldownDuration, sid)
        if ok and d then self.cooldown:SetCooldownFromDurationObject(d) else self.cooldown:Clear() end
    elseif e.kind == "macro" then
        local idx = GetMacroIndexByName(e.id) or 0
        local _, icon = GetMacroInfo(e.id)
        self.icon:SetTexture(icon)
        -- #showtooltip macros: cooldown and usable tint of the spell / item they'd cast now
        local sid = idx > 0 and GetMacroSpell(idx)
        local link = idx > 0 and select(2, GetMacroItem(idx))
        local itemID = link and not IsSecret(link) and C_Item.GetItemInfoInstant(link)
        if sid and not IsSecret(sid) then
            Tint(self, C_Spell.IsSpellUsable(sid))
            local ok, d = pcall(C_Spell.GetSpellCooldownDuration, sid)
            if ok and d then self.cooldown:SetCooldownFromDurationObject(d) else self.cooldown:Clear() end
        elseif itemID then
            Tint(self, C_Item.IsUsableItem(itemID))
            SetCD(self.cooldown, C_Container.GetItemCooldown(itemID))
        else
            self.icon:SetVertexColor(1, 1, 1)
            self.cooldown:Clear()
        end
    elseif e.kind == "buff" then
        self.icon:SetTexture(e.icon or (e.spell and C_Spell.GetSpellTexture(e.spell)))
        self.icon:SetVertexColor(1, 1, 1)
        self.cooldown:Clear()
    elseif e.kind == "house" then
        self.icon:SetTexture(HOUSE_ICON)
        self.icon:SetVertexColor(1, 1, 1)
        self.cooldown:Clear()
    end
    if self.vbReminder then VB:PaintReminder(self) end
end

-- Secure attributes for an entry (out of combat only).
function Smart:Assign(e)
    self.entry = e
    for _, a in ipairs({ "item", "toy", "spell", "macro", "macrotext", "house-neighborhood-guid", "house-guid", "house-plot-id",
        "type2", "macrotext2", "target-slot1", "target-slot2" }) do
        self:SetAttribute(a, nil)
    end
    -- the "+" square and a food you don't carry (Forever's plain-food spot) use nothing: the click routes
    -- to a vendor instead (PostClick)
    if not e or e.kind == "drop" or e.missing or (e.kind == "buff" and not e.use) then
        self:SetAttribute("type", nil)
        if e then self:UpdateVisual() end
        return
    end
    -- Mounts are summoned through the Mount Journal by mount ID (as Blizzard's
    -- journal does). Casting the mount's spell ID did nothing: mounts aren't
    -- spellbook spells. 0 = random favorite.
    local mountID = (e.kind == "mount" and e.id) or (e.kind == "spell" and e.id == RANDOM_FAVORITE_MOUNT and 0)
    if mountID then
        self:SetAttribute("type", "macro")
        self:SetAttribute("macrotext", ("/run C_MountJournal.SummonByID(%d)"):format(mountID))
    elseif e.kind == "item" and e.pvp then
        -- PvP gear (VB.PvPEntry): left = use it (worn, with an on-use), right = swap it in / out. A missing action
        -- is "vbnoop": with no type2 the right button would fall back to the left one (secure template rule)
        self:SetAttribute("type", e.use and "item" or "vbnoop")
        self:SetAttribute("item", e.use and ("item:" .. e.id) or nil)
        self:SetAttribute("type2", e.swapText and "macro" or "vbnoop")
        self:SetAttribute("macrotext2", e.swapText)
    elseif e.kind == "item" and e.equipSlot then
        -- gear into one exact slot (the profession bar's swaps)
        -- (equipStr: the exact copy, suffix and enchant included)
        self:SetAttribute("type", "macro")
        self:SetAttribute("macrotext", EquipText(e.equipSlot, e.equipStr or ("item:" .. e.id)))
        if e.weapon and e.backText then
            -- a weapon: right-click = your own weapon (and off-hand) back, in combat too (Shift+right-click
            -- still removes it from the bar)
            self:SetAttribute("type2", "macro")
            self:SetAttribute("macrotext2", e.backText)
        end
    elseif e.kind == "item" then
        self:SetAttribute("type", "item")
        self:SetAttribute("item", "item:" .. e.id)
        if e.weaponItem then   -- Reminder: a poison / stone goes on the main hand, right-click on the off hand
            self:SetAttribute("target-slot1", 16)
            self:SetAttribute("target-slot2", 17)
        end
        if e.back and e.backSlot then
            -- a worn on-use piece: right-click puts the old one back (Shift+right-click still removes)
            self:SetAttribute("type2", "macro")
            self:SetAttribute("macrotext2", EquipText(e.backSlot, e.backStr or ("item:" .. e.back)))
        end
    elseif e.kind == "buff" then   -- Reminder: Well Fed eats your best food
        self:SetAttribute("type", "item")
        self:SetAttribute("item", "item:" .. e.use)
    elseif e.kind == "toy" then
        self:SetAttribute("type", "toy")
        self:SetAttribute("toy", e.id)
    elseif e.kind == "spell" then
        self:SetAttribute("type", "spell")
        self:SetAttribute("spell", e.id)
    elseif e.kind == "macro" then
        self:SetAttribute("type", "macro")
        self:SetAttribute("macro", e.id)   -- RunMacro takes the name
    elseif e.kind == "house" and VB.house then
        self:SetAttribute("type", "teleporthome")
        self:SetAttribute("house-neighborhood-guid", VB.house.neighborhoodGUID)
        self:SetAttribute("house-guid", VB.house.houseGUID)
        self:SetAttribute("house-plot-id", VB.house.plotID)
    end
    self:UpdateVisual()
end

-- the PvP item a PvP bar button stands for (a worn piece without an on-use shows its partner: e.swapFor)
local function PvPItemOf(e)
    local id = e and e.kind == "item" and (e.swapFor or e.id)
    return id and C_Item.IsEquippableItem(id) and VB.IsPvPItem(id) and id or nil
end

local function ShowTooltip(self)
    local e = self.entry
    if not e then return end
    GameTooltip_SetDefaultAnchor(GameTooltip, self)
    if e.kind == "drop" then
        GameTooltip:SetText(("Add to the %s bar"):format(self:GetParent().def.label:lower()))
        if self.vbReminder then
            GameTooltip:AddLine("Drop a flask, elixir, food, poison, stone or buff spell here", 0.6, 0.6, 0.6)
            GameTooltip:AddLine("Right-click: add Well Fed or another buff, or take something off", 0.6, 0.6, 0.6)
            GameTooltip:AddLine("Drag this square to move the bar", 0.6, 0.6, 0.6)
        else
            GameTooltip:AddLine("Drag a mount, toy, item, spell or macro here", 0.6, 0.6, 0.6)
        end
        GameTooltip:Show()
        return
    end
    if e.kind == "macro" then
        local idx = GetMacroIndexByName(e.id) or 0
        local sid = idx > 0 and GetMacroSpell(idx)
        local link = idx > 0 and select(2, GetMacroItem(idx))
        if sid and not IsSecret(sid) then GameTooltip:SetSpellByID(sid)
        elseif link and not IsSecret(link) then GameTooltip:SetHyperlink(link)
        else GameTooltip:SetText(e.id) end
        GameTooltip:AddLine("Macro: " .. e.id, 0.6, 0.6, 0.6)
    elseif e.kind == "item" then
        GameTooltip:SetItemByID(e.id)
        if e.missing then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("None in your bags", 1, 0.35, 0.35)
            GameTooltip:AddLine(e.job == "drink" and "Plain water restores mana between pulls."
                or "Plain food heals between pulls, so your well-fed food is kept for when the buff counts.", 0.8, 0.8, 0.8, true)
            if e.vendor then
                GameTooltip:AddLine("Click: the way to the nearest vendor that sells it", 0.4, 1, 0.4, true)
            else
                GameTooltip:AddLine("Sold by innkeepers and food vendors.", 0.8, 0.8, 0.8, true)
            end
        end
    elseif e.kind == "toy" then GameTooltip:SetToyByItemID(e.id)
    elseif e.kind == "spell" then GameTooltip:SetSpellByID(e.id)
    elseif e.kind == "mount" then
        local _, sid = C_MountJournal.GetMountInfoByID(e.id)   -- one value: the extra returns would land in checkIndoors
        if sid then GameTooltip:SetMountBySpellID(sid) end
    elseif e.kind == "buff" then
        if e.spell then GameTooltip:SetSpellByID(e.spell) else GameTooltip:SetText(e.id) end
    elseif e.kind == "house" then GameTooltip:SetText("Teleport Home")
    end
    local bar = self:GetParent()
    if e.swapFor then
        GameTooltip:AddLine(("Click: put this back on (you're wearing %s)"):format(
            C_Item.GetItemNameByID(e.swapFor) or "the other piece"), 0.4, 1, 0.4, true)
    elseif e.pvp then
        if e.use then GameTooltip:AddLine("Left-click: use it", 0.4, 1, 0.4) end
        local backName = e.backID and C_Item.GetItemNameByID(e.backID)
        if e.worn and e.swapText then
            GameTooltip:AddLine(("Right-click: put %s back on"):format(backName or "your own piece"), 0.4, 1, 0.4, true)
        elseif e.worn then
            GameTooltip:AddLine("Wearing it. Nothing to swap back yet: Shift+Right-click to pick what it swaps with",
                0.8, 0.8, 0.8, true)
        else
            GameTooltip:AddLine("Right-click: put it on", 0.4, 1, 0.4)
        end
        if not e.weapon then
            GameTooltip:AddLine("Gear swaps only out of combat (the game's rule); weapons swap in combat too",
                0.6, 0.6, 0.6, true)
        end
    end
    local pvpID = bar.def.key == "pvp" and PvPItemOf(e)
    if pvpID then
        local partner = VB.PvPPartnerOf(pvpID)
        if partner then
            GameTooltip:AddLine(("Swaps with %s (your pick)"):format(C_Item.GetItemNameByID(partner) or "your pick"),
                0.4, 0.8, 1, true)
        end
        GameTooltip:AddLine("Shift+Right-click: choose what it swaps with, or remove it", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("Drag a mount, toy, item, spell or macro here to add it", 0.6, 0.6, 0.6)
    elseif self.vbReminder then
        VB.Reminder:Tooltip(e)
    elseif bar.def.curated then
        GameTooltip:AddLine(e.curated and ("Shift+Right-click: remove from the " .. bar.def.label:lower() .. " bar")
            or "Shift+Right-click: hide", 0.6, 0.6, 0.6)
        GameTooltip:AddLine("Drag a mount, toy, item, spell or macro here to add it", 0.6, 0.6, 0.6)
    else
        GameTooltip:AddLine("Shift+Right-click: hide this item from the bar", 0.6, 0.6, 0.6)
    end
    GameTooltip:Show()
end

-- Shift+right-click: consumables -> hide the item; curated bars (travel, professions)
-- -> remove it from your list, or hide an automatic entry.
local function RightClick(self, bar)
    local e = self.entry
    if bar.def.reminder and e.temp then
        VB.Reminder:Keep(e.id)   -- (a used item shown for now: keep it on the bar for good)
    elseif bar.def.curated then
        local key = EntryKey(e)
        if e.curated then
            local list = CuratedList(bar.def.key)
            for i, x in ipairs(list) do
                if EntryKey(x) == key then table.remove(list, i) break end
            end
            if bar.def.reminder then VB.Reminder.recs()[key] = nil end
        else
            HiddenSet(bar.def.key)[key] = true
        end
    else
        VoidBarsCharDB.hiddenItems = VoidBarsCharDB.hiddenItems or {}
        -- recovery spells use an "s<id>" key so a spell and an item with the same ID can't collide
        local spell = e.kind == "spell"
        VoidBarsCharDB.hiddenItems[spell and ("s" .. e.id) or e.id] = true
        VB:Print(("hid %s from the %s bar (Options -> VoidBars to bring hidden items back)."):format(
            (spell and C_Spell.GetSpellName(e.id)) or C_Item.GetItemNameByID(e.id) or "that item", bar.def.label))
    end
    VB:RebuildSmartBars()
end

-- Shift+right-click on PvP gear: pick what it trades places with, or remove it (VB.PvPPartners / SetPvPPartner)
local function PvPPartnerMenu(self, bar, id)
    if not (MenuUtil and MenuUtil.CreateContextMenu) then RightClick(self, bar) return end
    MenuUtil.CreateContextMenu(self, function(_, root)
        root:CreateTitle((C_Item.GetItemNameByID(id) or "This piece") .. " swaps with:")
        local cur = VB.PvPPartnerOf(id)
        local curStr = cur and PvPBack()[id].str
        local list = VB.PvPPartners(id)
        local function pick(p) VB.SetPvPPartner(id, p) end
        for _, p in ipairs(list) do
            -- the exact copy (two of one name with different suffixes: only yours is marked; Codex)
            local isIt = function() return cur == p.id and (curStr == nil or curStr == p.str) end
            if root.CreateRadio then
                root:CreateRadio(p.link, isIt, function() pick(p) end)
            else
                root:CreateButton((isIt() and "> " or "") .. p.link, function() pick(p) end)
            end
        end
        if #list == 0 then
            root:CreateTitle("|cff999999Nothing in your bags fits that slot|r")
        end
        local auto = "Whatever it pushes off (automatic)"
        if root.CreateRadio then
            root:CreateRadio(auto, function() return cur == nil end, function() pick(nil) end)
        else
            root:CreateButton((cur == nil and "> " or "") .. auto, function() pick(nil) end)
        end
        root:CreateDivider()
        root:CreateButton("|cffff6060Remove from the PvP bar|r", function()
            -- by the PvP item itself: a worn piece's button shows its partner, so the button's own entry
            -- would only hide that
            local pvp = CuratedList("pvp")
            for i = #pvp, 1, -1 do
                if pvp[i].kind == "item" and pvp[i].id == id then table.remove(pvp, i) end
            end
            VB:RunOutOfCombat("smartrebuild", function() VB:RebuildSmartBars() end)
        end)
    end)
end

local function CreateSmartButton(bar, i)
    local b = CreateFrame("CheckButton", "VoidBars" .. bar.def.key .. "Button" .. i, bar,
        "ActionButtonTemplate, SecureActionButtonTemplate")
    VB.Button.Style(b)
    b.ApplySize = VB.Button.ApplySize
    Mixin(b, Smart)
    b.vbReminder = bar.def.reminder or false
    b:RegisterForClicks("AnyDown", "AnyUp")
    -- Right-click USES the item like left-click (as in your bags: players right-clicked
    -- food to eat it and it vanished from the bar, 2026-10-25). Shift+right-click is the
    -- remove/hide, and never uses or casts.
    b:SetAttribute("shift-type2", "vbnoop")
    b.HotKey:SetText("")
    -- was it a "buy this" spot when the click STARTED? Eating your last plain food can turn the button into
    -- one between press and release, and that click must not also start a route (Sol review).
    b:HookScript("PreClick", function(self, button, down)
        if down then self.vbMissingClick = self.entry and self.entry.missing or nil end
        -- an elixir or scroll used from another bar, in a fight too: the Reminder bar shows it for now. Noted when the click
        -- STARTS: what's on you before the item works (Sol 12-24)
        if down and self.entry and self.entry.kind == "item" and not self.entry.missing and not self.vbReminder
            and not (button == "RightButton" and IsShiftKeyDown()) and VB.Reminder and VB.Reminder.Noted then
            VB.Reminder:Noted(self.entry.id)
        end
    end)
    b:HookScript("PostClick", function(self, button, down)
        self:SetChecked(false)
        -- release only: the button fires on press AND release, and the bar
        -- rebuilds in between -- reacting to both would act twice
        if down or not self.entry then return end
        if InCombatLockdown() and not (self.entry.kind == "drop" and GetCursorInfo()) then return end
        if self.entry.kind == "drop" then
            -- clicking the "+" while holding something adds it, like dropping it
            if GetCursorInfo() then VB:AddCursorTo(bar.def.key, bar.def.label:lower())
            elseif self.vbReminder and button == "RightButton" then VB.Reminder:Menu(self) end
        elseif button == "RightButton" and IsShiftKeyDown() then
            local pvpID = bar.def.key == "pvp" and PvPItemOf(self.entry)
            if pvpID then PvPPartnerMenu(self, bar, pvpID) else RightClick(self, bar) end
        elseif self.vbReminder then
            VB.Reminder:Used(self.entry)
        elseif self.entry.missing and self.vbMissingClick then
            -- a plain food / water you don't carry: the way to the nearest vendor that sells it (VoidGPS)
            -- (looked up now: the nearest one from where you stand, not where the bar was last built)
            local e, goods = self.entry, _G.VoidGPS and _G.VoidGPS.Goods
            local name = C_Item.GetItemNameByID(e.id) or "food"
            local ok, went = pcall(goods and goods.Go or function() end, goods, e.id)
            if not (ok and went) then
                VB:Print(("No %s in your bags: innkeepers and food vendors sell it."):format(name))
            end
        end
    end)
    b:HookScript("OnEnter", ShowTooltip)
    b:HookScript("OnLeave", function() GameTooltip:Hide() end)
    if bar.def.curated then
        b:SetScript("OnReceiveDrag", function()
            VB:AddCursorTo(bar.def.key, bar.def.label:lower())   -- in a fight too: it shows when the fight ends
        end)
    end
    if b.vbReminder then VB.Reminder:HookButton(b, bar) end
    return b
end

----------------------------------------------------------------------
-- Reminder bar (the user, 2026-12-18, in a raid: "a consumable reminder bar ... some are 2 hours, some are 1 hour, some
-- are 30 minutes ... it needs to be a bar where it's placeable for consumables, food, drinks, whatever that needs to be
-- refreshed"; "we don't need to suggest"). Only what you drop on it; always visible, moves by dragging its "+" square
-- (or in move mode) and stays where you put it. Each button shows how long its buff still lasts and how many you carry,
-- and glows softly from 5 minutes left ("just a light glow, not annoying").
-- How an item finds its buff:
--   * an elixir / flask / spell: the buff has the item's own spell;
--   * a weapon stone / poison is an enchant on the weapon, and food gives another spell: the game's own data says which
--     (ENCH / FED below), so what's already on you is seen at once;
--   * one the data doesn't have is LEARNED the first time you use it: what appeared on you (cast by you, 5 min or
--     longer) or on the weapon right after. Until then the button shows no time.
-- In a fight the game may hide buffs from addons (C_Secrets): then the last time read keeps counting down.
----------------------------------------------------------------------
do
    local R = { weapon = {}, tries = {}, foodTries = 0 }
    VB.Reminder = R
    local MIN_OWN, MIN_LEARN = 60, 300   -- shorter than a minute is the eating itself / a burst potion, not a buff to keep
    local OFF = time() - GetTime()       -- saved times are wall clock: GetTime starts over with the computer
    local function Now() return GetTime() + OFF end
    R.Now = Now

    -- GENERATED by tools/cmd/vbars-remind-data from the game's data: do not edit
    local ENCH = "758:1803 2823:7 2824:8 2826:10 2827:11 2828:40 2829:13 2830:14 3112:19 3113:20 3114:21 3408:22 3594:25 3595:26 5761:35 6650:42 7407:1 7434:31 7439:28 7448:63 7451:64 7769:244 7853:252 7855:253 7865:257 8017:29 8018:6 8019:1 8024:5 8027:4 8030:3 8033:2 8038:12 8087:263 8088:264 8089:266 8090:265 8232:283 8235:284 8532:264 8679:323 8686:324 8688:325 8693:23 9092:265 9900:483 9903:484 10399:503 10456:524 10486:525 11202:603 11338:623 11339:624 11340:625 11355:626 11356:627 11399:643 13219:703 13225:704 13226:705 13227:706 16138:1643 16314:1663 16315:683 16316:1664 16339:523 16341:1665 16342:1666 16355:1667 16356:1668 16362:1669 16622:1703 17945:1823 17947:1824 17949:1825 22756:2506 25117:2623 25118:2624 25119:2626 25120:2625 25121:2627 25122:2628 25123:2629 25351:2630 28891:2684 28898:2685 398608:22 399699:2506 400080:6708 400081:6709 400082:6710 400093:6714 400094:6715 400095:6716 400096:6717 400099:6718 400101:6719 400102:6787 400104:6785 400105:6720 401722:6723 401749:7560 401752:6725 401754:6726 401757:6728 401759:6729 401760:6730 401761:7561 401762:6732 401763:6733 401764:6734 401765:6735 401767:6736 401768:6737 402848:6740 402849:6741 402850:6742 402852:6744 402853:6745 402854:6746 402855:6747 402857:6749 402859:6750 402861:6751 402862:6752 402864:6754 403446:6788 403467:6789 403470:6790 403472:6792 403474:6799 403475:6800 403476:6801 403480:6793 403489:7588 403919:6803 403920:7590 403925:6805 403932:6811 403936:6814 403937:6815 403938:6816 409163:6834 409999:6843 410001:6844 410002:6845 410005:6853 410008:6854 410010:6856 410011:6857 410013:6849 410014:6850 410015:7562 410021:6858 410023:6863 410025:6868 410027:6859 410028:6860 410029:7106 410033:6865 410059:6870 410060:6871 410061:6872 410093:6873 410094:6878 410095:6883 410096:6874 410097:6875 410098:6876 410099:6877 410100:6879 410101:6880 410103:6882 410104:6884 410105:6885 410107:6886 410109:6888 410110:7636 410111:6898 410113:6889 410114:6890 410115:7637 410116:6892 410118:6895 410121:6899 410122:6901 410123:6900 415918:6911 415922:6919 415926:6914 415934:6921 415936:6923 415939:6927 415942:6922 415948:6930 415991:6933 415995:6932 415996:6934 415997:6936 416002:6946 416003:6948 416004:6941 416005:6943 416008:6950 416009:6952 416014:6953 416015:7591 416017:6957 416028:6960 416031:6966 416035:6963 416037:6965 416042:6972 416044:6976 416046:7491 416049:7492 416050:6975 416051:6977 416054:6980 416055:6982 416057:6984 416062:7000 416066:6987 416083:6990 416084:6992 416085:6994 416086:6998 416087:6996 416089:6991 416090:6993 416091:6995 416093:6999 424718:7011 424760:7012 424765:7013 424984:7014 424988:7015 424990:7016 424992:7017 425102:7018 425103:7019 425170:7020 425171:7021 425189:7022 425213:7589 425215:7024 425216:7541 425309:7026 425310:7027 425312:7028 425314:7029 425343:7030 425344:7031 425443:7033 425444:7034 425445:7035 425446:7036 425447:7037 425476:7038 425477:7039 425618:7040 425619:7041 425621:7042 425758:7043 425759:7044 425760:7045 425762:7046 425882:7047 425883:7048 426175:7049 426178:7050 426180:7051 426443:7053 426445:7054 426452:7056 426467:7057 426470:7058 426491:7059 427076:7065 427078:7066 427080:7067 427081:7068 427082:7069 427084:7070 429242:7499 429247:7092 429249:7089 429251:7088 429255:7090 429261:7091 429304:7093 429306:7094 429308:7095 429309:7096 429311:7097 430392:7098 430585:7099 431447:7102 431449:7103 431451:7104 431461:6861 431468:7105 431601:7107 431611:7108 431650:7109 431663:7110 431669:7111 431673:7112 431705:7113 431743:7114 431745:7115 431747:7116 431756:7117 431758:7118 432234:7125 432236:7126 432238:7127 432241:7128 432291:7129 432293:7130 432295:7131 432297:7132 432299:7133 432301:7134 436368:7224 436609:7242 439462:7254 439464:7255 439465:7256 439765:7257 439767:7258 439770:7259 440492:7261 440494:7262 440496:7263 440557:7264 440560:7265 440563:7266 440630:7267 440634:7268 440788:7269 440790:7270 440792:7271 440858:7272 440922:7643 440924:7642 440926:7275 446637:7327 453635:7507 453688:7508 453689:7509 453690:7510 453691:7511 453692:7512 453694:7513 453695:7514 453696:7515 453697:7516 453698:7517 453700:7518 453702:7519 453703:7520 458821:7542 459313:7555 461633:7566 461634:7567 461635:7568 461636:7569 463868:7602 468761:7638 468763:7639 471401:7644 1214004:7650 1214171:7651 1219740:7668 1219742:7669 1219743:7670 1219745:7671 1219747:7672 1219748:7673 1219749:7674 1219751:7675 1219752:7676 1219753:7677 1219754:7678 1219755:7679 1219756:7680 1219757:7681 1219758:7682 1219760:7683 1219762:7685 1219763:7686 1219764:7687 1219766:7688 1219767:7689 1219768:7690 1219769:7691 1219770:7692 1219771:7693 1219772:7694 1219773:7695 1219774:7696 1219775:7697 1219776:7698 1219777:7699 1219778:7700 1219779:7701 1219780:7702 1219781:7703 1219782:7704 1219783:7705 1219784:7706 1219785:7707 1219786:7708 1219787:7709 1219788:7710 1219789:7711 1219790:7712 1219791:7713 1219792:7714 1219793:7715 1219794:7716 1219795:7717 1219796:7718 1219797:7719 1219798:7720 1219799:7721 1219800:7722 1219801:7723 1219802:7724 1219803:7725 1219804:7726 1219805:7727 1219806:7728 1219807:7729 1219808:7730 1219809:7731 1219810:7732 1219811:7733 1219812:7734 1219813:7735 1219815:7736 1219816:7737 1219818:7739 1219819:7740 1219820:7741 1219821:7742 1219822:7743 1219823:7744 1219824:7745 1219825:7746 1219826:7747 1219827:7748 1219828:7749 1219829:7750 1219830:7751 1219831:7752 1219832:7753 1219833:7754 1219834:7755 1219835:7756 1219836:7757 1219837:7758 1219838:7759 1219839:7760 1219840:7761 1219841:7762 1219842:7763 1219843:7764 1219844:7765 1219845:7766 1219846:7767 1219847:7768 1219848:7769 1219849:7770 1219850:7771 1219851:7772 1219852:7773 1219853:7774 1219854:7775 1219855:7776 1219856:7777 1219857:7778 1219858:7779 1219859:7780 1219860:7781 1219861:7782 1219862:7783 1219863:7784 1219864:7785 1219865:7786 1219866:7787 1219867:7788 1219868:7789 1219869:7790 1219870:7791 1219871:7792 1219872:7793 1219873:7794 1219874:7795 1219875:7796 1219876:7797 1219877:7798 1219878:7799 1219879:7800 1219880:7801 1219881:7802 1219882:7803 1219883:7804 1219884:7805 1219885:7806 1219886:7807 1219887:7808 1219888:7809 1219889:7810 1219890:7811 1219891:7812 1219892:7813 1219893:7814 1219894:7815 1219895:7816 1219896:7817 1219897:7818 1219898:7819 1219899:7820 1219900:7821 1219901:7822 1219902:7823 1219903:7824 1219904:7825 1219905:7826 1219906:7827 1219907:7828 1219908:7829 1219909:7830 1219910:7831 1219911:7832 1219912:7833 1219913:7834 1219914:7835 1219915:7836 1219916:7837 1219917:7838 1219918:7839 1219919:7840 1219920:7841 1219921:7842 1219922:7843 1219923:7844 1219924:7845 1219925:7846 1219926:7847 1219927:7848 1219928:7849 1219929:7850 1219930:7851 1219931:7852 1219932:7853 1219933:7854 1219934:7855 1219935:7856 1219936:7857 1219937:7858 1219938:7859 1219939:7860 1219940:7861 1219941:7862 1219942:7863 1219943:7864 1219944:7865 1219945:7866 1219946:7867 1219947:7868 1219948:7869 1219949:7870 1219950:7871 1219951:7872 1219952:7873 1219953:7874 1219954:7875 1223689:7896 1224410:2685 1224422:2684 1237152:8059 1237156:8060 1237159:8061 1265220:263 1295197:8696 1295720:8700 1296225:8698 1302217:8708 1302219:8706 1302227:8707 1302283:8709 1302284:8710 1302304:8713 1302305:8714 1302306:8711 1302307:8712 1302308:8715 1302310:8718 1302311:8716 1302312:8717 1331725:8773"
    local FED = "5004:19705 5005:19706 5006:19708 5007:19709 6410:6411 10256:19710 10257:19711 18229:18191 18230:18192 18231:18193 18232:18222 18233:18194 18234:18191 22731:22730 24800:24799 25660:25661 470362:470361 470369:470367 1225769:1225778 1225771:1225779 1225772:1225780 1225774:1225782"
    -- END GENERATED
    local function unpackPairs(txt)
        local o = {}
        for a, b in txt:gmatch("(%d+):(%d+)") do o[tonumber(a)] = tonumber(b) end
        return o
    end
    ENCH, FED = unpackPairs(ENCH), unpackPairs(FED)

    local function recs()
        VoidBarsCharDB.remind = VoidBarsCharDB.remind or {}
        return VoidBarsCharDB.remind
    end
    local function rec(key)
        local d = recs()
        d[key] = d[key] or {}
        return d[key]
    end
    R.recs = recs
    local function inGroupInstance()
        local inInst, kind = IsInInstance()
        return inInst and (kind == "party" or kind == "raid") or false
    end

    -- the spell an entry casts: name, id
    local function ownSpell(e)
        if e.kind == "buff" then return e.id, e.spell end
        if e.kind == "spell" then return C_Spell.GetSpellName(e.id), e.id end
        -- (only an item id: a missing or odd id threw "Usage: C_Item.GetItemSpell(itemInfo)" live 12-24)
        if type(e.id) ~= "number" then return nil end
        local name, sid = C_Item.GetItemSpell(e.id)
        return name, sid
    end

    -- Food: whichever you eat, the buff to keep up is Well Fed (one at a time; in game 12-18 his Poached Sunscale Salmon
    -- gave it, though the game's data lists another buff for that food).
    local WELL_FED, WELL_FED_ICON = "Well Fed", 136000
    local isFood = {}
    -- food found once is kept (account-wide): right after a /reload the game often hasn't loaded the item yet, and the
    -- fish fell out of the Food circle on every other reload (the user 12-25)
    local function foodDB()
        VoidBarsDB = VoidBarsDB or {}
        VoidBarsDB.foodIds = type(VoidBarsDB.foodIds) == "table" and VoidBarsDB.foodIds or {}
        return VoidBarsDB.foodIds
    end
    local function IsFood(id)
        if isFood[id] ~= nil then return isFood[id] end
        if type(id) ~= "number" then return false end
        if foodDB()[id] then isFood[id] = true return true end
        local name, sid = C_Item.GetItemSpell(id)
        if name and (name:find("^Food") or name:find("^Refreshment")) or (sid and FED[sid] and name ~= "Drink") then
            isFood[id] = true
            foodDB()[id] = true
            return true
        end
        local txt, ready = UseText(id)
        if not ready then return false end
        isFood[id] = txt:find("well fed") and true or false
        if isFood[id] then foodDB()[id] = true end
        return isFood[id]
    end

    -- a poison, sharpening stone, oil: goes on a weapon. Second value: the tooltip isn't loaded yet.
    function R.IsWeapon(id)
        if R.weapon[id] ~= nil then return R.weapon[id], false end
        if type(id) ~= "number" then return false, false end
        local _, sid = C_Item.GetItemSpell(id)
        if sid and ENCH[sid] then R.weapon[id] = true return true, false end
        local txt, ready = UseText(id)
        if not ready then
            -- five tries, then it's no weapon item: an item that never loads must not rebuild the bars for good
            R.tries[id] = (R.tries[id] or 0) + 1
            if R.tries[id] > 5 then return false, false end
            C_Item.RequestLoadItemDataByID(id)
            return false, true
        end
        local w = (txt:find("a weapon") or txt:find("your weapon") or txt:find("sharp weapon") or txt:find("blunt weapon")
            or txt:find("melee weapon")) and (txt:find("for %d+ min") or txt:find("lasts? for") or txt:find("for %d+ hour")) and true or false
        R.weapon[id] = w
        return w, false
    end

    -- Your buffs, or nil when the game hides them now.
    local function ReadAuras()
        local S = C_Secrets
        if S and S.ShouldAurasBeSecret then
            local ok, hidden = pcall(S.ShouldAurasBeSecret)
            if not ok or IsSecret(hidden) or hidden then return nil end
        end
        local out = {}
        for i = 1, 255 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
            if not ok then return nil end
            if not a then break end
            if IsSecret(a) or IsSecret(a.spellId) or IsSecret(a.expirationTime) or IsSecret(a.duration) or IsSecret(a.name)
                or IsSecret(a.sourceUnit) then return nil end
            out[#out + 1] = { id = a.spellId, name = a.name, dur = a.duration or 0, exp = a.expirationTime or 0,
                mine = a.sourceUnit == "player",
                -- who gave it (a blessing from your paladin: who to ask for the next one, 12-24)
                from = (a.sourceUnit and a.sourceUnit ~= "player" and GetUnitName and UnitExists and UnitExists(a.sourceUnit))
                    and (function(n) return not IsSecret(n) and n or nil end)(GetUnitName(a.sourceUnit, true)) or nil,
                pts = (not IsSecret(a.points) and type(a.points) == "table" and not IsSecret(a.points[1])) and tonumber(a.points[1]) or nil,
                icon = not IsSecret(a.icon) and a.icon or nil }
        end
        return out
    end

    -- Temporary weapon enchants: { [16] = { [enchantID] = seconds left }, [17] = ... }, or nil when unreadable.
    -- Charges (poisons that have them) go to R.chg[slot] (12-24 smart bar: shown in the button's corner).
    local function ReadEnchants()
        local out = { [16] = {}, [17] = {} }
        local chg = {}
        local kinds = { [16] = {}, [17] = {} }   -- each coating's kind (enchantType), as the poison alarm reads it
        local slots = Enum.WeaponSlot
        if C_Item.GetWeaponEnchantInfo and slots then
            for inv, ws in pairs({ [16] = slots.MainHand, [17] = slots.OffHand }) do
                local ok, list = pcall(C_Item.GetWeaponEnchantInfo, ws)
                if not ok or IsSecret(list) or type(list) ~= "table" then return nil end
                for _, en in pairs(list) do
                    if IsSecret(en.timeLeft) or IsSecret(en.enchantID) or IsSecret(en.hasEnchant) then return nil end
                    if en.hasEnchant and en.enchantID and (en.timeLeft or 0) > 0 then
                        out[inv][en.enchantID] = en.timeLeft / 1000
                        if not IsSecret(en.enchantType) and type(en.enchantType) == "number" then kinds[inv][en.enchantID] = en.enchantType end
                        local c = not IsSecret(en.charges) and tonumber(en.charges) or nil
                        if c and c > 0 then chg[inv] = { id = en.enchantID, n = c } end   -- (which coating: a swap mustn't show the old one's)
                    end
                end
            end
            R.chg, R.enchKind = chg, kinds
        elseif GetWeaponEnchantInfo then
            local mh, mhLeft, mhC, mhID, oh, ohLeft, ohC, ohID = GetWeaponEnchantInfo()
            if IsSecret(mh) or IsSecret(mhLeft) or IsSecret(mhID) or IsSecret(oh) or IsSecret(ohLeft) or IsSecret(ohID) then return nil end
            if mh and mhID and (mhLeft or 0) > 0 then out[16][mhID] = mhLeft / 1000 end
            if oh and ohID and (ohLeft or 0) > 0 then out[17][ohID] = ohLeft / 1000 end
            if not IsSecret(mhC) and (tonumber(mhC) or 0) > 0 then chg[16] = { id = mhID, n = tonumber(mhC) } end
            if not IsSecret(ohC) and (tonumber(ohC) or 0) > 0 then chg[17] = { id = ohID, n = tonumber(ohC) } end
            R.chg, R.enchKind = chg, nil
        end
        return out
    end

    local function shown()
        local bar = VB.bars and VB.bars.reminder
        local out = {}
        for i = 1, (bar and bar.shownCount or 0) do
            local e = bar.buttons[i].entry
            if e and e.kind ~= "drop" then out[#out + 1] = bar.buttons[i] end
        end
        return out, bar
    end
    -- every entry on your list, also past the bar's 12 buttons (the sigil has no such limit: the user 12-24 added his
    -- poisons as items 13-17 and the sigil never saw them). Made by CollectReminder; wrapped like buttons ({ entry = e }).
    -- (the sigil holds up to 30; the bar look shows 12 buttons)
    function R.ListMax() return (R.SigilOn and R.SigilOn()) and 30 or MAX_BUTTONS end
    local function allEntries()
        local list = R.collected
        if not list then return (shown()) end
        local out = {}
        for _, e in ipairs(list) do if e.kind ~= "drop" then out[#out + 1] = { entry = e } end end
        return out
    end
    R.AllEntries = allEntries

    -- An item on the bar was used: what shows up next is its buff / weapon enchant.
    function R:Used(e, cached)
        if not e or e.kind ~= "item" then return end
        local before = {}
        for _, a in ipairs((cached and self.auras) or ReadAuras() or self.auras or {}) do before[a.id] = a.exp end
        self.pending = { e = e, key = EntryKey(e), t = GetTime(), auras = before,
            ench = (cached and self.ench) or ReadEnchants() or self.ench }
    end

    local function ownBuff(e, auras, r)
        local name, sid = ownSpell(e)
        local byName
        for _, a in ipairs(auras) do
            local long = a.dur == 0 or a.dur >= MIN_OWN
            if long and (a.id == sid or (sid and FED[sid] == a.id) or (r and r.aura == a.id)) then return a end
            if long and name and a.name == name then byName = byName or a end
        end
        if not byName and e.kind == "item" and IsFood(e.id) then
            for _, a in ipairs(auras) do
                if a.name == WELL_FED and (a.dur == 0 or a.dur >= MIN_OWN) then return a end
            end
        end
        return byName
    end

    -- This stone / poison is on that weapon now. New there = you moved it: the other hand doesn't wait for it any more
    -- (two poisons swapped between your hands both kept glowing, Astra 2026-12-20). On both hands at once: both count.
    function R.Worn(r, slot, id, ench)
        r.slots = r.slots or {}
        if not r.slots[slot] then
            for other in pairs(r.slots) do
                if not (ench and ench[other] and ench[other][r.slots[other]]) then r.slots[other] = nil end
            end
        end
        r.slots[slot] = id
    end

    function R:Learn(auras, ench)
        local p = self.pending
        if not p then return end
        local age = GetTime() - p.t
        if age > 45 then self.pending = nil return end
        local r = rec(p.key)
        if p.e.weaponItem then
            for slot, list in pairs(ench or {}) do
                for id, left in pairs(list) do
                    local old = p.ench and p.ench[slot] and p.ench[slot][id]
                    if p.ench and (not old or left > old + 5) then
                        R.Worn(r, slot, id, ench)
                        self.pending = nil
                    end
                end
            end
            return
        end
        if not auras then return end
        if ownBuff(p.e, auras) then r.aura = nil; self.pending = nil return end
        local myName, mySid = ownSpell(p.e)
        for _, a in ipairs(auras) do if a.id == mySid or a.name == myName then p.ate = GetTime() end end
        if age < 3 then return end
        -- the food's buff comes while you still eat: stop early, and a buff you cast later isn't the food's (Codex Sol)
        if p.ate and GetTime() - p.ate > 2 or not p.ate and age > 8 then self.pending = nil return end
        local taken = {}   -- another button's own buff is never this food's
        for _, b in ipairs((shown())) do
            local _, sid = ownSpell(b.entry)
            if sid then taken[sid] = true end
            if sid and FED[sid] then taken[FED[sid]] = true end
        end
        for _, a in ipairs(auras) do
            local old = p.auras[a.id]
            if a.mine and a.dur >= MIN_LEARN and a.id ~= mySid and not taken[a.id] and (not old or a.exp > old + 1) then
                r.aura = a.id
                self.pending = nil
                return
            end
        end
    end

    -- is there a weapon in this hand (a shield or an empty hand takes no coating; Sol 12-24)
    local function hasWeapon(slot)
        local id = GetInventoryItemID("player", slot)
        if not id then return false end
        if not (C_Item.GetItemInfoInstant) then return true end
        local cls = select(6, C_Item.GetItemInfoInstant(id))
        return cls == 2
    end
    R.HasWeapon = hasWeapon
    function R:Update(e, auras, ench)
        local key = EntryKey(e)
        local r = recs()[key]
        local now = Now()
        -- a stone / poison whose enchant the game's data names: on a weapon now = that's where you keep it
        if ench and (e.weaponItem or e.weaponSpell) then
            local _, sid = ownSpell(e)
            local known = sid and ENCH[sid]
            for slot, list in pairs(ench) do
                if known and list[known] then
                    r = rec(key)
                    R.Worn(r, slot, known, ench)
                end
            end
        end
        if r and r.slots then
            if ench then
                local low, gone
                local most   -- (a coating put on fresh: its time jumps up, that's one use here)
                for slot, id in pairs(r.slots) do
                    local left = ench[slot] and ench[slot][id]
                    if left then low = math.min(low or left, left); most = math.max(most or left, left) elseif R.HasWeapon(slot) then gone = true end
                end
                if most and r.endsMax and most > (r.endsMax - now) + 30 then self:NoteUse(key) end
                if most and not r.endsMax and r.dur then self:NoteUse(key) end
                r.endsMax = most and (now + most) or nil
                r.ends = low and (now + low) or nil
                r.lost = gone or nil
                -- (a coating's full length isn't told: the most it was seen with; a new one starts over)
                if low then r.dur = (r.dur and low <= r.dur + 5) and r.dur or low else r.dur = nil end
            end
        elseif auras then
            local a = ownBuff(e, auras, r)
            if a then
                r = rec(key)
                -- (new on you, or renewed with more time: one use, noted with where you are)
                local newEnds = a.exp > 0 and (a.exp + OFF) or nil
                if newEnds and (not r.ends or newEnds > r.ends + 30) then self:NoteUse(key) end
                r.ends = a.exp > 0 and (a.exp + OFF) or nil
                r.perm = a.exp == 0 or nil
                r.lost = nil
                r.dur = (a.dur or 0) > 0 and a.dur or nil   -- (the clock on the button)
            elseif r and (r.ends or r.perm) then
                r.ends, r.perm, r.lost = nil, nil, true
            end
        end
        if r and r.ends and r.ends <= now then r.ends, r.lost = nil, true end
        -- (r.lost stays: it only glows in a dungeon or raid, also for what ran out before you went in)
    end

    function R:Refresh()
        local list, bar = shown()
        local auras, ench = ReadAuras(), ReadEnchants()
        -- (also with an empty bar: a used scroll can put its first button here)
        if auras then self:WatchReplace(self.auras, auras); self:CheckTemp(auras) end
        if auras then self.aurasAt = GetTime() end
        if #list == 0 and #allEntries() == 0 then
            if auras then self.auras = auras end
            if self.chip then self.chip:Hide() end
            return
        end
        self:Learn(auras, ench)
        if auras then self.auras = auras end
        if ench then self.ench = ench end
        local onBar = {}
        for _, b in ipairs(list) do
            onBar[EntryKey(b.entry)] = true
            self:Update(b.entry, auras, ench)
            VB:PaintReminder(b)
        end
        for _, w in ipairs(allEntries()) do
            if not onBar[EntryKey(w.entry)] then self:Update(w.entry, auras, ench) end
        end
        self:Chip(bar, list)
    end

    -- "1h52", "52m", "4:12"
    function R.TimeText(s)
        if s >= 3600 then return ("%dh%02d"):format(math.floor(s / 3600), math.floor(s % 3600 / 60)) end
        if s > 300 then return math.floor(s / 60) .. "m" end
        return ("%d:%02d"):format(math.floor(s / 60), math.floor(s % 60))
    end

    -- seconds left (nil = no time), is it on you, should it glow (the gold glow = running out; missing in a dungeon is the
    -- smart bar's green "use" edge since 12-24)
    function R:State(e)
        local r = recs()[EntryKey(e)]
        if not r then return nil, false, false end
        local left = r.ends and (r.ends - Now())
        if left and left <= 0 then left = nil end
        local on = (r.perm or left) and true or false
        local warn = (tonumber(VB:BarConfig("reminder").glowMin) or 5) * 60
        return left, on, (left and left <= warn) and true or false
    end

    ----------------------------------------------------------------------
    -- The smart bar (12-24, the user picked the "smart bar" mockup: "if I go into BRD then this elixir and this scroll is
    -- better ... If you have a group dynamic and there's already a buff, then it'll tell you like no need to use this
    -- scroll"). Each button gets one state on top of its time: covered (a buff that replaces it is on you), clash (it
    -- would replace one you have), group (someone in your group can give what replaces it), use (missing in a dungeon).
    -- Only pairs with a source are written here (research 12-24, reports/All roles buff and consumable addons.md); the bar
    -- also LEARNS pairs live: a buff of yours with time left vanishing the moment another buff lands, seen twice.
    ----------------------------------------------------------------------
    local COVER = {   -- a consumable's buff -> class buffs that replace it (the stronger buff of one stat wins; community-tested)
        ["Stamina"] = { "Power Word: Fortitude", "Prayer of Fortitude" },
        ["Intellect"] = { "Arcane Intellect", "Arcane Brilliance" },
        ["Spirit"] = { "Divine Spirit", "Prayer of Spirit" },
    }
    local COVER_CLASS = { ["Stamina"] = "PRIEST", ["Intellect"] = "MAGE", ["Spirit"] = "PRIEST" }
    local CLASH = {   -- consumable buffs that don't stack with each other
        { "Winterfall Firewater", "Juju Might" },      -- the same attack power buff kind (community-tested)
        { "Elixir of the Mongoose", "Agility" },       -- Agility = the scroll's buff (tested by one player on Era)
        { "Elixir of the Mongoose", "Greater Agility" },
    }
    R.COVER, R.CLASH = COVER, CLASH
    local LEARN_SURE = 2          -- a learned pair counts once seen this often
    local function learned()
        VoidBarsDB = VoidBarsDB or {}
        VoidBarsDB.replaced = type(VoidBarsDB.replaced) == "table" and VoidBarsDB.replaced or {}
        return VoidBarsDB.replaced   -- [newBuffName] = { [replacedBuffName] = times seen } (buff names only, never players)
    end
    R.Learned = learned

    -- buffs that were on you with time left and went away in the same moment another buff came: "new replaced old"
    function R:WatchReplace(before, after)
        if not (before and after) then return end
        -- (two readings close together only: across a fight with hidden buffs a dispel and a later buff aren't one swap)
        if not self.aurasAt or GetTime() - self.aurasAt > 3 then return end
        local now = Now()
        local was, is = {}, {}
        for _, a in ipairs(before) do if a.name then was[a.name] = a end end
        for _, a in ipairs(after) do if a.name then is[a.name] = a end end
        local gone, came = {}, {}
        for name, a in pairs(was) do
            -- (it still had over 30 s: not just running out)
            if not is[name] and a.dur >= MIN_LEARN and a.exp > 0 and (a.exp + OFF) - now > 30 then gone[#gone + 1] = name end
        end
        for name in pairs(is) do if not was[name] then came[#came + 1] = name end end
        if #gone ~= 1 or #came ~= 1 then return end   -- (one for one only: two at once is no proof which replaced which)
        local d = learned()
        d[came[1]] = d[came[1]] or {}
        d[came[1]][gone[1]] = (d[came[1]][gone[1]] or 0) + 1
    end

    -- is a player of this class in your group (not you)?
    local function groupHas(class)
        local raid = IsInRaid and IsInRaid()
        local n = raid and 40 or 4
        for i = 1, n do
            local u = (raid and "raid" or "party") .. i
            if UnitExists and UnitExists(u) and not (UnitIsUnit and UnitIsUnit(u, "player")) then
                local _, c = UnitClass(u)
                if c == class then return true end
            end
        end
        return false
    end
    R.GroupHas = groupHas

    -- the smart state of a button that isn't on you: "covered" / "clash" / "group" / "use" / nil, and why
    function R:Smart(e, on)
        if e.temp then return nil end
        -- poisons, stones, spells and buff entries: nothing replaces them, but one that ran out still says "use" in a
        -- dungeon (it glowed gold before 12-24; Sol 12-24)
        if e.kind ~= "item" or e.weaponItem then
            local r0 = recs()[EntryKey(e)]
            -- (a coating gone from one hand while the other still has one: "use" too, Sol 12-24)
            if r0 and r0.lost and inGroupInstance() then return "use", on and "One hand has none: use it." or "Not on you: use it." end
            return nil
        end
        if on then return nil end
        local name = ownSpell(e)
        if IsFood(e.id) then name = WELL_FED end
        if not name then return nil end
        local have = {}
        local t = GetTime()
        -- (only ones still running: in a fight the list is the last one read, Sol 12-24)
        for _, a in ipairs(self.auras or {}) do if a.name and (a.exp == 0 or a.exp > t) then have[a.name] = a end end
        for _, c in ipairs(COVER[name] or {}) do
            local a = have[c]
            if a then
                -- the stronger of the two stays: compare the buff's value with the scroll's ("by 12"); a low rank of the
                -- class buff doesn't make a stronger scroll pointless (Sol 12-24)
                local txt = UseText(e.id)
                local mine = txt and tonumber(txt:match("by (%d+)"))
                if a.pts and mine then
                    if a.pts >= mine then return "covered", ("%s (+%d) is on you, and it replaces this one (+%d)."):format(c, a.pts, mine), c end
                else
                    return "group", ("%s is on you: the stronger of the two stays (this one may be replaced)."):format(c), "aura:" .. c
                end
            end
        end
        local d = learned()
        for other, n in pairs(d) do
            local a = have[other]
            local txt = a and UseText(e.id)
            local mine = txt and tonumber(txt:match("by (%d+)"))
            -- (the same strength check as above: a learned pair stores names only, Sol 12-24)
            local weaker = a and a.pts and mine and a.pts < mine
            if a and not weaker and type(n) == "table" and (n[name] or 0) >= LEARN_SURE then
                return "covered", ("%s is on you: it replaced this %d times before."):format(other, n[name]), other
            end
        end
        for _, p in ipairs(CLASH) do
            local o = (p[1] == name and p[2]) or (p[2] == name and p[1]) or nil
            if o and have[o] then return "clash", ("%s is on you: they don't stack, this one would replace it."):format(o) end
        end
        for old, n in pairs(type(d[name]) == "table" and d[name] or {}) do
            if have[old] and n >= LEARN_SURE then return "clash", ("%s is on you: this replaced it %d times before."):format(old, n) end
        end
        local cls = COVER_CLASS[name]
        if cls and groupHas(cls) then
            local cname = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]) or cls:lower()
            return "group", ("A %s in your group can give %s, which replaces this."):format(cname, COVER[name][1]), cls
        end
        local r = recs()[EntryKey(e)]
        if inGroupInstance() and (C_Item.GetItemCount(e.id, false, true) or 0) > 0 and not (r and r.ends) then
            return "use", "Not on you: use it."
        end
        return nil
    end

    -- Used, not on the bar (12-24: the user's Scroll of Agility "wasn't in my buff bar"; its buff is just called
    -- "Agility"): a consumable you use from your bags or another VoidBars bar gets a button here until its buff ends.
    R.temp = {}          -- [itemID] = { name = buff name, aura = spell id, t } (this session only)
    R.TEMP_MAX = 3
    function R:Noted(id)
        if type(id) ~= "number" or IsSecret(id) then return end
        -- (a second click while the first is still awaited doesn't start over from a list that already has it, Sol 12-24)
        if self.tempWait and self.tempWait.id == id and GetTime() - self.tempWait.t < 10 then return end
        for _, x in ipairs(CuratedList("reminder")) do if x.kind == "item" and x.id == id then return end end
        if R.IsWeapon(id) or not C_Item.GetItemSpell(id) then return end
        if not ScrollOK(C_Item.GetItemNameByID(id)) then return end   -- (a Comprehension scroll, 12-26)
        local names = {}
        for _, a in ipairs(ReadAuras() or self.auras or {}) do if a.name then names[a.name] = a.exp or 0 end end
        self.tempWait = { id = id, t = GetTime(), before = names, spell = select(2, C_Item.GetItemSpell(id)), sname = (C_Item.GetItemSpell(id)), food = IsFood(id) }
    end
    function R:CheckTemp(auras)
        if not auras then return end
        local changed = false
        local w = self.tempWait
        if w then
            for _, a in ipairs(auras) do
                -- (only the buff that item gives: its own spell, Well Fed for food, or what it was seen giving before;
                -- a potion and then a long buff you cast aren't one, Sol 12-24)
                local r0 = recs()["item:" .. w.id]
                local itsOwn = a.id == w.spell or a.name == w.sname or (w.food and a.name == WELL_FED) or (r0 and r0.aura == a.id)
                -- (new, or the same buff renewed: its end moved on, Sol 12-24)
                local renewed = w.before[a.name] == nil or (a.exp or 0) > w.before[a.name] + 5
                if itsOwn and a.mine and a.name and renewed and (a.dur == 0 or a.dur >= MIN_LEARN) then
                    local n = 0
                    for _ in pairs(self.temp) do n = n + 1 end
                    if n < self.TEMP_MAX and not self.temp[w.id] then
                        self.temp[w.id] = { name = a.name, aura = a.id, t = GetTime() }
                        rec("item:" .. w.id).aura = a.id   -- (its timer follows that buff)
                        changed = true
                    end
                    self.tempWait = nil
                    break
                end
            end
        end
        -- not seen in time: forget it (checked after the list, so a fight that hid buffs a while still finds it, Sol 12-24)
        w = self.tempWait
        if w and GetTime() - w.t > (w.food and 45 or 10) then self.tempWait = nil end   -- (Well Fed comes after eating)
        for id, x in pairs(self.temp) do
            local still = false
            for _, a in ipairs(auras) do if a.name == x.name then still = true end end
            if not still and GetTime() - x.t > 5 then self.temp[id] = nil; changed = true end
        end
        if changed then VB:RunOutOfCombat("smartrebuild", function() VB:RebuildSmartBars() end) end
    end
    -- keep a used item on the bar for good (Shift+Right-click on its button)
    function R:Keep(id)
        self.temp[id] = nil
        local list = CuratedList("reminder")
        if #list >= R.ListMax() then VB:Print(("the reminder list is full (%d)."):format(R.ListMax())) return end
        list[#list + 1] = { kind = "item", id = id }
    end
    -- items used from your bags count too (the hook only reads which item it was)
    if C_Container and C_Container.UseContainerItem and C_Container.GetContainerItemID and hooksecurefunc then
        hooksecurefunc(C_Container, "UseContainerItem", function(bag, slot)
            local ok, id = pcall(C_Container.GetContainerItemID, bag, slot)
            if ok and id then R:Noted(id) end
        end)
    end

    function R:Shine(bar)
        if not self.shine then
            local s = CreateFrame("Frame", nil, bar)
            s:SetAllPoints(bar)
            s:SetFrameLevel(bar:GetFrameLevel() + 20)
            local t = s:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(1, 0.88, 0.5, 0.6)
            t:SetPoint("LEFT", s, "LEFT", -24, 0)
            local ag = t:CreateAnimationGroup()
            local tr = ag:CreateAnimation("Translation")
            tr:SetDuration(0.9); tr:SetSmoothing("IN_OUT")
            ag:SetScript("OnFinished", function() s:Hide() end)
            s.t, s.ag, s.tr = t, ag, tr
            s:Hide()
            self.shine = s
        end
        local s = self.shine
        s.t:SetSize(16, math.max(10, bar:GetHeight()))
        s.tr:SetOffset(bar:GetWidth() + 40, 0)
        s:Show()
        s.ag:Stop(); s.ag:Play()
    end

    -- the chip left of the bar: where you are and how many are ready (12-24; the Prep card behind it comes next)
    function R:Chip(bar, list)
        if not bar then return end
        if self.SigilOn() then if self.chip then self.chip:Hide() end return end   -- (the sigil has its own line)
        if not self.chip then
            local c = CreateFrame("Frame", nil, bar)
            c:SetSize(200, 16)
            -- one slim line above the bar, at its left edge (left of it sat over the next bar, the user 12-24)
            c:SetPoint("BOTTOMLEFT", bar, "TOPLEFT", 0, 3)
            c:EnableMouse(true)
            local bg = c:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(); bg:SetColorTexture(0.08, 0.07, 0.04, 0.85)
            c.place = c:CreateFontString(nil, "OVERLAY")
            c.place:SetFont(VB.FONT or STANDARD_TEXT_FONT, 11, "OUTLINE")
            c.place:SetPoint("LEFT", 4, 0)
            c.place:SetJustifyH("LEFT"); c.place:SetTextColor(0.9, 0.75, 0.35)
            c.count = c:CreateFontString(nil, "OVERLAY")
            c.count:SetFont(VB.FONT or STANDARD_TEXT_FONT, 10, "OUTLINE")
            c.count:SetPoint("LEFT", c.place, "RIGHT", 8, 0)
            c:SetScript("OnEnter", function(f)
                GameTooltip:SetOwner(f, "ANCHOR_TOP")
                GameTooltip:AddLine(f.place:GetText() or "Ready")
                for _, line in ipairs(f.lines or {}) do GameTooltip:AddLine(line[1], line[2], line[3], line[4], true) end
                GameTooltip:Show()
            end)
            c:SetScript("OnLeave", function() GameTooltip:Hide() end)
            self.chip = c
        end
        local c = self.chip
        if #list == 0 then c:Hide() return end
        local place
        if IsInInstance() and GetInstanceInfo then place = (GetInstanceInfo()) end
        if not place or place == "" then place = GetZoneText and GetZoneText() or "" end
        local ready, lines = 0, {}
        for _, b in ipairs(list) do
            local e = b.entry
            local left, on = self:State(e)
            local st, why = self:Smart(e, on)
            local name = e.kind == "item" and C_Item.GetItemNameByID(e.id) or e.kind == "spell" and C_Spell.GetSpellName(e.id) or tostring(e.id)
            if (on and st ~= "use") or st == "covered" then ready = ready + 1 end
            if st == "covered" then lines[#lines + 1] = { tostring(name) .. ": skip. " .. why, 0.6, 0.6, 0.6 }
            elseif st == "clash" then lines[#lines + 1] = { tostring(name) .. ": " .. why, 1, 0.45, 0.4 }
            elseif not on and not e.temp then lines[#lines + 1] = { tostring(name) .. ": not on you", 1, 0.82, 0.3 } end
        end
        c.place:SetText(place)
        c.count:SetText(("%d of %d ready"):format(ready, #list))
        c.count:SetTextColor(ready == #list and 0.45 or 1, ready == #list and 0.9 or 0.82, ready == #list and 0.45 or 0.3)
        c:SetWidth(math.max(80, (c.place:GetStringWidth() or 60) + (c.count:GetStringWidth() or 60) + 18))
        c.lines = lines
        c:Show()
        -- everything up: one gold shine sweeps the bar (once each time you get there, never in a fight)
        local all = ready == #list
        if all and not self.wasAllReady and not InCombatLockdown() then self:Shine(bar) end
        self.wasAllReady = all
    end

    -- a soft gold edge breathing slowly, far calmer than the proc glow
    local function SoftGlow(b)
        local g = CreateFrame("Frame", nil, b)
        g:SetAllPoints()
        g:SetFrameLevel(b:GetFrameLevel() + 5)
        for _, e in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true } }) do
            local t = g:CreateTexture(nil, "OVERLAY")
            t:SetColorTexture(1, 0.82, 0.3)
            t:SetPoint(e[1])
            t:SetPoint(e[2])
            if e[3] then t:SetWidth(2) else t:SetHeight(2) end
        end
        local ag = g:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local a = ag:CreateAnimation("Alpha")
        a:SetFromAlpha(0.2)
        a:SetToAlpha(0.75)
        a:SetDuration(1.3)
        a:SetSmoothing("IN_OUT")
        g.anim = ag
        g:Hide()
        return g
    end

    -- the bar's name over it while it holds nothing: a lone "+" was too easy to miss (the user, 12-18)
    function R:NameTag()
        local bar = VB.bars and VB.bars.reminder
        if not bar then return end
        if not self.tag then
            self.tag = bar:CreateFontString(nil, "OVERLAY")
            self.tag:SetFont(VB.FONT or STANDARD_TEXT_FONT, 11, "OUTLINE")
            self.tag:SetPoint("BOTTOM", bar, "TOP", 0, 3)
            self.tag:SetTextColor(0.4, 0.85, 1)
        end
        self.tag:SetText(#VB.CuratedList("reminder") == 0 and "Reminder" or "")
    end

    function VB:PaintReminder(b)
        local e = b.entry
        local item = e and e.kind ~= "drop"
        if not b.vbTime then
            if not item then R:NameTag() return end
            b.vbSoft = SoftGlow(b)
            local over = CreateFrame("Frame", nil, b)   -- above the cooldown swipe
            over:SetAllPoints()
            over:SetFrameLevel(b:GetFrameLevel() + 6)
            b.vbTime = over:CreateFontString(nil, "OVERLAY")
            b.vbTime:SetPoint("TOP", 0, -2)
        end
        if not item then
            b.vbTime:SetText("")
            R:NameTag()
            if b.vbEdge then
                b.vbEdge:Hide(); b.vbWord:SetText(""); b.vbChg:SetText(""); b.icon:SetVertexColor(1, 1, 1)
                b.vbGlow.anim:Stop(); b.vbGlow:Hide()
                for _, t in ipairs(b.vbX) do t:Hide() end
                b.vbBadge:Hide(); b.vbBadgeRing:Hide()
                b.vbDrainKey = nil; b.vbDrain:SetCooldown(0, 0); b.vbDrain:Hide()
            end
            b.vbSoft.anim:Stop()
            b.vbSoft:Hide()
            b.icon:SetDesaturated(false)
            return
        end
        local px = math.max(9, math.floor((VB:BarConfig("reminder").size or 36) * 0.31 + 0.5))
        if b.vbTimePx ~= px then
            b.vbTimePx = px
            b.vbTime:SetFont(VB.FONT or STANDARD_TEXT_FONT, px, "OUTLINE")
        end
        local left, on, glow = R:State(e)
        -- grey only where missing matters (a dungeon or raid); out in the world it keeps its colour, dimmed (the user
        -- 12-24: nine grey icons were "not really cool")
        b.icon:SetDesaturated(not on and inGroupInstance())
        if left then
            b.vbTime:SetText(R.TimeText(left))
            if glow then b.vbTime:SetTextColor(1, 0.82, 0.3) else b.vbTime:SetTextColor(1, 1, 1) end
        else
            b.vbTime:SetText("")
        end
        -- the smart state (12-24, the user's picked mockup, made lively after "its not really cool and exciting"): a
        -- 3 px rim in the state's colour with a glow outside it (green breathes for "use"), a red X for a clash, the
        -- covering buff's own icon on a covered one, the buff's time draining like a clock, the word under it.
        if not b.vbEdge then
            local SIDES = { { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT", true }, { "TOPRIGHT", "BOTTOMRIGHT", true } }
            local g = CreateFrame("Frame", nil, b)
            g:SetAllPoints()
            g:SetFrameLevel(b:GetFrameLevel() + 7)
            g.t = {}
            for _, p in ipairs(SIDES) do
                local t = g:CreateTexture(nil, "OVERLAY")
                t:SetPoint(p[1]); t:SetPoint(p[2])
                if p[3] then t:SetWidth(3) else t:SetHeight(3) end
                g.t[#g.t + 1] = t
            end
            b.vbEdge = g
            local o = CreateFrame("Frame", nil, b)   -- the glow, just outside the rim
            o:SetPoint("TOPLEFT", -5, 5); o:SetPoint("BOTTOMRIGHT", 5, -5)
            o:SetFrameLevel(math.max(0, b:GetFrameLevel() - 1))
            o.t = {}
            for _, p in ipairs(SIDES) do
                local t = o:CreateTexture(nil, "BACKGROUND")
                t:SetPoint(p[1]); t:SetPoint(p[2])
                if p[3] then t:SetWidth(5) else t:SetHeight(5) end
                o.t[#o.t + 1] = t
            end
            local ag = o:CreateAnimationGroup()
            ag:SetLooping("BOUNCE")
            local an = ag:CreateAnimation("Alpha")
            an:SetFromAlpha(0.15); an:SetToAlpha(0.9); an:SetDuration(0.9); an:SetSmoothing("IN_OUT")
            o.anim = ag
            o:Hide()
            b.vbGlow = o
            b.vbX = {}
            for i, rot in ipairs({ math.pi / 4, -math.pi / 4 }) do
                local t = g:CreateTexture(nil, "OVERLAY")
                t:SetColorTexture(1, 0.25, 0.2, 0.95)
                t:SetPoint("CENTER")
                if t.SetRotation then t:SetRotation(rot) end
                t:Hide()
                b.vbX[i] = t
            end
            b.vbBadgeRing = g:CreateTexture(nil, "OVERLAY", nil, 1)
            b.vbBadgeRing:SetColorTexture(0, 0, 0, 1)
            b.vbBadge = g:CreateTexture(nil, "OVERLAY", nil, 2)
            b.vbBadge:SetPoint("CENTER", b, "BOTTOM", 0, 0)
            b.vbBadge:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            b.vbBadgeRing:SetPoint("TOPLEFT", b.vbBadge, "TOPLEFT", -1, 1); b.vbBadgeRing:SetPoint("BOTTOMRIGHT", b.vbBadge, "BOTTOMRIGHT", 1, -1)
            b.vbBadge:Hide(); b.vbBadgeRing:Hide()
            b.vbWord = g:CreateFontString(nil, "OVERLAY")
            b.vbWord:SetPoint("BOTTOM", 0, 2)
            b.vbChg = b.vbTime:GetParent():CreateFontString(nil, "OVERLAY")   -- (always shown: weapon buttons have no edge, Sol 12-24)
            b.vbChg:SetPoint("TOPRIGHT", -1, -1)
            local d = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")   -- the time left, draining like a clock
            d:SetAllPoints(b.icon)
            d:SetFrameLevel(b:GetFrameLevel() + 1)
            if d.SetDrawEdge then d:SetDrawEdge(false) end
            if d.SetDrawBling then d:SetDrawBling(false) end
            if d.SetHideCountdownNumbers then d:SetHideCountdownNumbers(true) end
            if d.SetReverse then d:SetReverse(true) end
            if d.SetSwipeColor then d:SetSwipeColor(0, 0, 0, 0.55) end
            b.vbDrain = d
        end
        local sz = tonumber(VB:BarConfig("reminder").size) or 36
        local wpx = math.max(8, px - 1)
        if b.vbWordPx ~= wpx then
            b.vbWordPx = wpx
            b.vbWord:SetFont(VB.FONT or STANDARD_TEXT_FONT, wpx, "OUTLINE")
            b.vbChg:SetFont(VB.FONT or STANDARD_TEXT_FONT, wpx, "OUTLINE")
        end
        local st, _, cover = R:Smart(e, on)
        local COL = { covered = { 0.5, 0.5, 0.5 }, group = { 0.6, 0.68, 0.8 }, clash = { 1, 0.3, 0.25 }, use = { 0.3, 0.95, 0.4 } }
        local WORD = { covered = "skip", use = "USE" }
        local col = COL[st] or (e.temp and { 0.55, 0.75, 1 })
        if col then
            for _, t in ipairs(b.vbEdge.t) do t:SetColorTexture(col[1], col[2], col[3]) end
            b.vbEdge:Show()
        else
            b.vbEdge:Hide()
        end
        -- the glow: breathing for "use" and a used item, steady for a clash
        local glowOn = st == "use" or st == "clash" or (e.temp and true)
        if glowOn then
            for _, t in ipairs(b.vbGlow.t) do t:SetColorTexture(col[1], col[2], col[3], 0.8) end
            if not b.vbGlow:IsShown() then b.vbGlow:Show() end
            if st == "clash" then b.vbGlow.anim:Stop(); b.vbGlow:SetAlpha(0.7) elseif not b.vbGlow.anim:IsPlaying() then b.vbGlow.anim:Play() end
        elseif b.vbGlow:IsShown() then
            b.vbGlow.anim:Stop(); b.vbGlow:Hide()
        end
        for _, t in ipairs(b.vbX) do
            if st == "clash" then t:SetSize(sz * 1.15, 3); t:Show() else t:Hide() end
        end
        -- who covers it: that buff's own icon (a class icon when it's a buff your group can give)
        local badge
        if st == "covered" and cover then
            for _, a in ipairs(R.auras or {}) do if a.name == cover and a.icon then badge = a.icon end end
            badge = badge or (C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(cover))
        elseif st == "group" and cover and cover:find("^aura:") then
            local an = cover:sub(6)
            for _, a in ipairs(R.auras or {}) do if a.name == an and a.icon then badge = a.icon end end
        elseif st == "group" and cover then
            badge = "Interface\\Icons\\ClassIcon_" .. cover:sub(1, 1) .. cover:sub(2):lower()
        end
        if badge then
            local bs = math.floor(sz * 0.42 + 0.5)
            b.vbBadge:SetSize(bs, bs)
            b.vbBadge:SetTexture(badge)
            b.vbBadge:SetDesaturated(st == "group")
            b.vbBadge:SetAlpha(st == "group" and 0.75 or 1)
            b.vbBadge:Show(); b.vbBadgeRing:Show()
        else
            b.vbBadge:Hide(); b.vbBadgeRing:Hide()
        end
        b.vbWord:SetText((not badge and WORD[st]) or (e.temp and "new") or "")
        if col then b.vbWord:SetTextColor(col[1], col[2], col[3]) end
        b.icon:SetVertexColor(1, 1, 1)
        if st == "covered" then b.icon:SetVertexColor(0.55, 0.55, 0.55)
        elseif not on and not inGroupInstance() then b.icon:SetVertexColor(0.62, 0.62, 0.62) end
        local r = recs()[EntryKey(e)]
        -- the clock: from when it went on to when it ends (only for a buff whose full length is known)
        if left and r and r.dur and r.dur >= left and r.ends then
            local start = (r.ends - OFF) - r.dur
            local key = math.floor(start) .. ":" .. math.floor(r.dur)
            if b.vbDrainKey ~= key then
                b.vbDrainKey = key
                b.vbDrain:SetCooldown(start, r.dur)
                b.vbDrain:Show()
            end
        elseif b.vbDrainKey then
            b.vbDrainKey = nil
            b.vbDrain:SetCooldown(0, 0)
            b.vbDrain:Hide()
        end
        local chg
        if e.weaponItem and r and r.slots and R.chg then
            for slot, id in pairs(r.slots) do
                local c = R.chg[slot]
                if c and c.id == id then chg = math.min(chg or 9999, c.n) end
            end
        end
        b.vbChg:SetText(chg and tostring(chg) or "")
        b.vbChg:SetTextColor(0.45, 0.75, 1)
        if e.kind == "item" then
            local n = C_Item.GetItemCount(e.id, false, true) or 0
            b.Count:SetText(n == 0 and "|cffff50500|r" or n)
        elseif e.kind == "buff" then
            b.Count:SetText(e.use and (C_Item.GetItemCount(e.use, false, true) or 0) or "")
        end
        if glow ~= b.vbSoft:IsShown() then
            if glow then b.vbSoft:Show(); b.vbSoft.anim:Play() else b.vbSoft.anim:Stop(); b.vbSoft:Hide() end
        end
    end

    -- tooltip lines for a button on this bar
    function R:Tooltip(e)
        local left, on = self:State(e)
        local r = recs()[EntryKey(e)]
        -- the buff's own name when the game calls it something else (12-24: Scroll of Agility III shows as "Agility")
        if e.kind == "item" and not e.weaponItem then
            local buff = IsFood(e.id) and WELL_FED or ownSpell(e)
            local item = C_Item.GetItemNameByID(e.id)
            if buff and item and buff ~= item then GameTooltip:AddLine(("In your buff row as: \"%s\""):format(buff), 0.7, 0.85, 1) end
        end
        local st, why = self:Smart(e, on)
        if why then
            local c = (st == "clash" and { 1, 0.45, 0.4 }) or (st == "use" and { 0.45, 0.9, 0.45 }) or { 0.75, 0.75, 0.75 }
            GameTooltip:AddLine((st == "covered" and "No need: " or "") .. why, c[1], c[2], c[3], true)
        end
        if e.temp then
            GameTooltip:AddLine("Used from your bags, not on this bar: it stays until it runs out.", 0.7, 0.75, 0.85, true)
            GameTooltip:AddLine("Shift+Right-click: keep it on the bar", 0.6, 0.6, 0.6)
        end
        if left then
            GameTooltip:AddLine("On you: " .. (left >= 60 and (math.floor(left / 60) .. " min left") or (math.floor(left) .. " sec left")), 0.4, 1, 0.4)
        elseif on then
            GameTooltip:AddLine("On you", 0.4, 1, 0.4)
        elseif e.kind == "item" and not (r and (r.aura or r.slots)) and not (r and r.lost) then
            GameTooltip:AddLine("Not on you. If it is, use it once more and the bar learns what it does.", 0.8, 0.8, 0.8, true)
        else
            GameTooltip:AddLine("Not on you", 1, 0.5, 0.4)
        end
        if e.weaponItem then GameTooltip:AddLine("Left-click: main hand. Right-click: off hand.", 0.4, 1, 0.4) end
        if e.use then GameTooltip:AddLine("Click: eat " .. (C_Item.GetItemNameByID(e.use) or "your food"), 0.4, 1, 0.4) end
        GameTooltip:AddLine("Shift+Right-click: take it off the bar (doesn't use it)", 0.6, 0.6, 0.6)
    end

    -- A buff with no item of its own: Well Fed, or any buff that's on you (the user, 12-18: "how do we add well fed in the
    -- bar without me dropping? because i can't drop well fed"). Right-click the "+" square.
    function VB:AddReminderBuff(name, icon, spell)
        local list = CuratedList("reminder")
        for _, x in ipairs(list) do if x.kind == "buff" and x.id == name then return end end
        if #list >= R.ListMax() then self:Print(("the reminder list is full (%d)."):format(R.ListMax())) return end
        list[#list + 1] = { kind = "buff", id = name, icon = icon, spell = spell }
        self:RebuildSmartBars()
    end
    function VB:RemoveReminder(key)
        local tm = tostring(key):match("^item:(%d+)$")
        local tid = tm and tonumber(tm)
        if tid then R.temp[tid] = nil end
        local list = CuratedList("reminder")
        local found = false
        for i, x in ipairs(list) do
            if EntryKey(x) == key then table.remove(list, i); found = true break end
        end
        -- (one the sigil added by itself from your bags: hidden, so it doesn't come straight back)
        local auto = false
        for _, e in ipairs(R.collected or {}) do if e.auto and EntryKey(e) == key then auto = true end end
        if not found and auto then HiddenSet("reminder")[key] = true end
        recs()[key] = nil
        self:RebuildSmartBars()
    end
    -- what the menu offers: your buffs of 5 minutes or longer that aren't on the bar yet
    function R:Offers()
        local have, out = { [WELL_FED] = true }, {}
        for _, b in ipairs((shown())) do
            local name = ownSpell(b.entry)
            if name then have[name] = true end
        end
        for _, a in ipairs(ReadAuras() or {}) do
            if a.name and not have[a.name] and (a.dur == 0 or a.dur >= MIN_LEARN) then
                have[a.name] = true
                out[#out + 1] = a
            end
        end
        return out
    end
    -- right-click the middle: your picks per hand and your scroll (radio: Automatic or one you carry or can make)
    function R:ChoiceMenu(owner)
        if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
        GameTooltip:Hide()
        local entries = self:Entries()
        local function itemsOf(k)
            local o = {}
            for _, e in ipairs(entries) do
                if e.kind == "item" and not e.temp and R.KindOf(e) == k
                    and ((C_Item.GetItemCount(e.id, false, true) or 0) > 0 or (e.weaponItem and R.CanMake(e.id) > 0)) then o[#o + 1] = e end
            end
            return o
        end
        local P = R.PrefDB()
        MenuUtil.CreateContextMenu(owner, function(_, root)
            -- the middle's thing: skip it for this run; and what you skipped, to bring back
            local mid = R.SGB and R.SGB.vbNext
            if mid and not mid.temp then
                root:CreateButton("Skip " .. R.NameOf(mid) .. " this round (Shift + click)", function() R:Skip(mid, true) end)
            end
            local sk = R.SkipDB()
            local anySkip = false
            for key, k in pairs(sk.keys) do
                if type(k) == "table" and k.round == (sk.round or 0) then
                    anySkip = true
                    root:CreateButton("Bring back " .. k.name, function() sk.keys[key] = nil; R.dirty = true; R:SigilRender() end)
                end
            end
            if mid or anySkip then root:CreateDivider() end
            root:CreateTitle("Your picks")
            local any = false
            local function section(title, k, pkey)
                local list = itemsOf(k)
                if #list == 0 then return end
                any = true
                local sub = root:CreateButton(title)
                sub:CreateRadio("Automatic", function() return P[pkey] == nil end, function() P[pkey] = nil; R.dirty = true; R:SigilRender() end)
                for _, e in ipairs(list) do
                    local nm = R.NameOf(e) .. (((C_Item.GetItemCount(e.id, false, true) or 0) == 0) and " (make)" or "")
                    sub:CreateRadio(nm, function() return P[pkey] == e.id end, function() P[pkey] = e.id; R.dirty = true; R:SigilRender() end)
                end
            end
            section("Main hand poison", "poison", "poison:16")
            if R.HasWeapon(17) then section("Off hand poison", "poison", "poison:17") end
            section("Main hand stone or oil", "stone", "stone:16")
            if R.HasWeapon(17) then section("Off hand stone or oil", "stone", "stone:17") end
            section("Scroll", "scroll", "scroll")
            if not any then root:CreateTitle("Nothing to pick: carry two of a kind") end
            root:CreateDivider()
            root:CreateButton("More options...", function() R:Menu(owner) end)
        end)
    end
    function R:Menu(owner)
        if not (MenuUtil and MenuUtil.CreateContextMenu) then return end
        GameTooltip:Hide()
        MenuUtil.CreateContextMenu(owner, function(_, root)
            root:CreateTitle("Reminder bar")
            if R.SigilOn() then
                root:CreateButton("Show as a bar instead of the sigil", function() VoidBarsCharDB.reminderLook = "bar"; VB:RebuildSmartBars(); R:SigilRender() end)
            else
                root:CreateButton("Show as the sigil instead of a bar", function() VoidBarsCharDB.reminderLook = nil; VB:RebuildSmartBars(); R:SigilRender() end)
            end
            root:CreateButton("Where each counts, buffs to ask for...", function() if VB.OpenWindow then VB:OpenWindow("consumables") end end)
            for _, o in ipairs(self:WhereOffers()) do
                root:CreateButton("Learned: " .. o.short, function() R:AcceptWhere(o); R:SigilRender() end)
            end
            local inst = R.InstName()
            if inst and #allEntries() > 0 then
                local sub = root:CreateButton("Only in " .. inst)
                for _, b in ipairs(allEntries()) do
                    local e = b.entry
                    if not e.temp then
                        local w = R:Where(e)
                        sub:CreateCheckbox(R.NameOf(e), function() return w.only == inst end, function()
                            R:SetWhere(e, "only", R:Where(e).only ~= inst and inst or nil); R:SigilRender()
                        end)
                    end
                end
            end
            root:CreateButton("Add Well Fed (any food)", function() VB:AddReminderBuff(WELL_FED, WELL_FED_ICON) end)
            local offers = self:Offers()
            if #offers > 0 then
                local sub = root:CreateButton("Add a buff that's on you")
                for _, a in ipairs(offers) do
                    sub:CreateButton(a.name, function() VB:AddReminderBuff(a.name, a.icon, a.id) end)
                end
            end
            local list = allEntries()
            if #list > 0 then
                local sub = root:CreateButton("Take off the list")
                for _, b in ipairs(list) do
                    local e = b.entry
                    local name = e.kind == "item" and C_Item.GetItemNameByID(e.id) or e.kind == "spell" and C_Spell.GetSpellName(e.id) or e.id
                    sub:CreateButton(tostring(name), function() VB:RemoveReminder(EntryKey(e)) end)
                end
            end
        end)
    end

    -- Poisons, stones and scrolls you carry join the sigil by themselves (the user 12-24 picked "auto from bags"): the best rank
    -- of each ("Instant Poison VI" over "Instant Poison III"), not ones whose kind is on your list already. A row's x on the
    -- Consumables page hides one (hiddenBy.reminder); dropping it on the sigil brings it back.
    local ROMAN = { I = 1, II = 2, III = 3, IV = 4, V = 5, VI = 6, VII = 7, VIII = 8, IX = 9, X = 10 }
    local function baseRank(name)
        local base, r = name:match("^(.-) ([IVX]+)$")
        if base and ROMAN[r] then return base, ROMAN[r] end
        return name, 1
    end
    R.BaseRank = baseRank
    function R:BagCoatings(skip)
        local C = C_Container
        if not (C and C.GetContainerNumSlots and C.GetContainerItemID) then return {}, false end
        local best, wait = {}, false
        for bag = 0, 4 do
            for slot = 1, C.GetContainerNumSlots(bag) or 0 do
                local id = C.GetContainerItemID(bag, slot)
                if id and not IsSecret(id) then
                    local cls = C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
                    if cls == nil or cls == 0 then   -- (consumables only)
                        local w, pend = R.IsWeapon(id)
                        wait = wait or pend
                        local nm = C_Item.GetItemNameByID(id)
                        -- (scrolls too, the user 12-24: "i have not applied my agility scrolls", they weren't on his list;
                        -- the basic stat scrolls only, 12-26: not a mage's dozens of Comprehension scrolls and imbues)
                        local scroll = nm and nm:find("^Scroll of ") ~= nil
                        local name = (w or scroll) and ScrollOK(nm) and nm
                        if name then
                            local b, rk = baseRank(name)
                            if not (skip and skip[b]) and (not best[b] or rk > best[b].r) then best[b] = { id = id, r = rk, w = w and true or nil } end
                        end
                    end
                end
            end
        end
        local out = {}
        for b, x in pairs(best) do out[#out + 1] = { id = x.id, base = b, weapon = x.w } end
        table.sort(out, function(a, b) return a.base < b.base end)
        return out, wait
    end

    ----------------------------------------------------------------------
    -- Making poisons when you're out (12-24, the user: "if i need to apply a poison and my poisons are out, how can it
    -- make it and apply it"). Click 1 opens your Poisons window, click 2 makes them (the craft goes through your own
    -- click), click 3 coats the hand. What you can make is learned when the Poisons window opens (poisonMake).
    ----------------------------------------------------------------------
    R.MAKE_N = 5
    function R.PoisonsOpen()
        local T = C_TradeSkillUI
        if not (R.tradeOpen and T and T.GetBaseProfessionInfo) then return false end
        local ok, info = pcall(T.GetBaseProfessionInfo)
        if not ok or type(info) ~= "table" or IsSecret(info.professionName) or type(info.professionName) ~= "string" then return false end
        return info.professionName:find("Poison") ~= nil
    end
    function R:LearnRecipes()
        if not R.PoisonsOpen() then return end
        local T = C_TradeSkillUI
        local ok, ids = pcall(T.GetFilteredRecipeIDs)
        if not ok or type(ids) ~= "table" then return end
        VoidBarsCharDB.poisonMake = type(VoidBarsCharDB.poisonMake) == "table" and VoidBarsCharDB.poisonMake or {}
        local d = VoidBarsCharDB.poisonMake
        for _, rid in ipairs(ids) do
            local okI, info = pcall(T.GetRecipeInfo, rid)
            local okS, sch = pcall(T.GetRecipeSchematic, rid, false)
            if okI and okS and type(info) == "table" and info.learned and type(sch) == "table" and sch.outputItemID
                and not IsSecret(sch.outputItemID) then
                local reag = {}
                for _, slot in ipairs(sch.reagentSlotSchematics or {}) do
                    local r1 = slot.reagents and slot.reagents[1]
                    if r1 and r1.itemID and (slot.quantityRequired or 0) > 0 then reag[#reag + 1] = { r1.itemID, slot.quantityRequired } end
                end
                -- (the game's own count of how many you can make includes perks: the user's Legacy points make poisons
                -- with no reagents, 12-24. More than your reagents allow = this one needs none)
                local avail = not IsSecret(info.numAvailable) and tonumber(info.numAvailable) or nil
                local byReag = math.huge
                for _, r in ipairs(reag) do byReag = math.min(byReag, math.floor((C_Item.GetItemCount(r[1], false, true) or 0) / r[2])) end
                local free = (#reag == 0) or (avail and avail > 0 and avail > byReag) or nil
                local was = d[sch.outputItemID]
                d[sch.outputItemID] = { recipe = rid, n = sch.quantityMin or 1, reag = reag, free = free or (was and was.free) or nil }
            end
        end
        if not self.learnedOnce then
            self.learnedOnce = true
            VB:RunOutOfCombat("smartrebuild", function() VB:RebuildSmartBars() end)   -- (what you can make joins the sigil)
        end
    end
    -- how many casts you can make now (at most MAKE_N), and the recipe
    function R.CanMake(id)
        local d = VoidBarsCharDB and type(VoidBarsCharDB.poisonMake) == "table" and VoidBarsCharDB.poisonMake
        local m = d and d[id]
        if not m then return 0 end
        if m.free then return R.MAKE_N, m end   -- (no reagents needed: a Legacy perk)
        if #(m.reag or {}) == 0 then return 0 end
        local can = R.MAKE_N
        for _, r in ipairs(m.reag) do can = math.min(can, math.floor((C_Item.GetItemCount(r[1], false, true) or 0) / r[2])) end
        return math.max(0, can), m
    end
    function R:Make(id)
        if InCombatLockdown() or not R.PoisonsOpen() then return end
        local n, m = R.CanMake(id)
        local name = C_Item.GetItemNameByID(id) or "that poison"
        if n < 1 then VB:Print("not enough reagents for " .. name .. ".") return end
        local ok, err = pcall(C_TradeSkillUI.CraftRecipe, m.recipe, n)
        if ok then VB:Print(("making %d %s."):format(n * (m.n or 1), name)) else VB:Print("couldn't make " .. name .. ": " .. tostring(err)) end
    end

    function VB:CollectReminder()
        local list, add = NewCollector("reminder")
        local pending = false
        for _, e in ipairs(CuratedList("reminder")) do
            -- an item you ran out of stays, with a red 0: that's the reminder to get more
            if e.kind == "item" or (e.kind == "spell" and Known(e.id)) then
                local entry = { kind = e.kind, id = e.id }
                if e.kind == "item" then
                    local w, wait = R.IsWeapon(e.id)
                    entry.weaponItem = w
                    pending = pending or wait
                end
                if e.kind == "spell" then entry.weaponSpell = ENCH[e.id] and true or nil end   -- Windfury Weapon and the like
                add(entry, true)
            elseif e.kind == "buff" then
                local entry = { kind = "buff", id = e.id, icon = e.icon, spell = e.spell }
                if e.id == WELL_FED then   -- a click eats the best buff food you carry (the Consumables bar's pick)
                    local foods, wait = self:CollectConsumables()
                    for _, c in ipairs(foods) do if c.job == "food" and not c.missing then entry.use = c.id end end
                    pending = pending or (wait and not entry.use and R.foodTries < 5)
                    if wait then R.foodTries = R.foodTries + 1 end
                end
                add(entry, true)
            end
        end
        -- buff food you carry: Well Fed comes by itself, like scrolls and stones (the user, 2026-12-28, on his mage:
        -- "the food I have in my bags is not showing up ... in the buff stuff at all", water and food that give Well
        -- Fed; only a Well Fed he added himself from the + menu ever showed). Not when your list already has a food or
        -- Well Fed; the menu's "take off" hides it like any bag pick.
        local hasFood = false
        for _, e in ipairs(CuratedList("reminder")) do
            if (e.kind == "buff" and e.id == WELL_FED) or (e.kind == "item" and IsFood(e.id)) then hasFood = true end
        end
        if not hasFood then
            local foods, wait = self:CollectConsumables()
            local use
            for _, c in ipairs(foods) do if c.job == "food" and not c.missing then use = c.id end end
            if use then
                add({ kind = "buff", id = WELL_FED, icon = WELL_FED_ICON, use = use, auto = true }, false)
            elseif wait and R.foodTries < 5 then
                pending = true
                R.foodTries = R.foodTries + 1
            end
        end
        -- used from your bags, not on the bar: until its buff ends (R.temp)
        -- poisons and stones you carry (auto, best rank of each)
        local have = {}
        for _, e in ipairs(CuratedList("reminder")) do
            local nm = e.kind == "item" and C_Item.GetItemNameByID(e.id)
            if nm then have[(baseRank(nm))] = true end
        end
        local auto, wait = R:BagCoatings(have)
        pending = pending or wait
        for _, x in ipairs(auto) do add({ kind = "item", id = x.id, weaponItem = x.weapon, auto = true }, false) end
        -- out of one you can make: it stays, so the sigil can make it (best rank of each, reagents in your bags)
        local inAuto, bestMake = {}, {}
        for _, x in ipairs(auto) do inAuto[x.base] = true end
        for id in pairs(type(VoidBarsCharDB.poisonMake) == "table" and VoidBarsCharDB.poisonMake or {}) do
            local nm = C_Item.GetItemNameByID(id)
            if nm and R.CanMake(id) > 0 then
                local b, rk = baseRank(nm)
                if not have[b] and not inAuto[b] and (not bestMake[b] or rk > bestMake[b].r) then bestMake[b] = { id = id, r = rk } end
            end
        end
        for _, x in pairs(bestMake) do add({ kind = "item", id = x.id, weaponItem = true, auto = true }, false) end
        for id in pairs(R.temp) do add({ kind = "item", id = id, temp = true }, false) end
        R.collected = list
        self.Reminder.dirty = true
        return list, pending
    end

    -- Moving: drag the "+" square. Same end as a move-mode drag (Bars.lua), without the snapping.
    local function FinishMove()
        local bar = VB.bars and VB.bars.reminder
        if not (bar and bar.vbMoving) then return end
        bar.vbMoving = nil
        bar:StopMovingOrSizing()
        bar:SetUserPlaced(false)
        local cfg = VB:BarConfig("reminder")
        cfg.x, cfg.y, cfg.free = bar:GetLeft(), bar:GetTop(), true
        cfg.side = (cfg.x + bar:GetWidth() / 2) < UIParent:GetWidth() / 2 and "left" or "right"
        VB:RebuildSmartBars()   -- the "+" goes to the outer end of the side it's on now
    end
    ----------------------------------------------------------------------
    -- The sigil (12-24, the user: "mock it up for in game and lets get rid of our current buff bar"). One small round
    -- piece instead of the bar: in the middle the next thing you need (a click uses it), around it one small icon per
    -- kind (weapons, flask, elixirs, scrolls, attack power, food, buffs), lit / fading / missing / covered / clashing,
    -- and one line under it. The bar's list and logic stay the same (drop items on the sigil, right-click for the menu);
    -- the bar itself is only hidden, and the menu switches back.
    ----------------------------------------------------------------------
    function R.SigilOn() return not (VoidBarsCharDB and VoidBarsCharDB.reminderLook == "bar") end
    -- (poisons and stones each their own little circle, the user 12-24: "none of the little circles show poisons")
    local KINDS = { "poison", "stone", "flask", "elixir", "scroll", "power", "food", "buff", "given", "other" }
    local KIND_NAME = { poison = "Poisons", stone = "Stones & oils", flask = "Flask", elixir = "Elixirs", scroll = "Scrolls", power = "Attack power",
        food = "Food", buff = "Buffs", given = "From your group", other = "Other" }
    R.KIND_NAME = KIND_NAME
    local function kindOf(e)
        if e.kind == "given" then return "given" end
        if e.weaponItem or e.weaponSpell then
            local nm = e.kind == "item" and C_Item.GetItemNameByID(e.id) or ""
            return nm:find("Poison") and "poison" or "stone"
        end
        if e.kind == "buff" then return e.id == WELL_FED and "food" or "buff" end
        if e.kind == "spell" then return "buff" end
        local name = e.kind == "item" and C_Item.GetItemNameByID(e.id) or ""
        if IsFood(e.id) then return "food" end
        if name:find("^Flask") then return "flask" end
        if name:find("^Scroll of") then return "scroll" end
        if name:find("Juju") or name:find("Firewater") or name:find("R%.O%.I%.D%.S") then return "power" end
        if name:find("Elixir") then return "elixir" end
        return "other"
    end
    R.KindOf = kindOf
    local GIVEN_BY   -- (below)
    local function iconOf(e)
        if e.kind == "given" then local g = GIVEN_BY[e.id]; return g and (R.givenIcon[e.id] or g.icon) end
        if e.kind == "item" then return C_Item.GetItemIconByID(e.id) end
        if e.kind == "spell" then return C_Spell.GetSpellTexture(e.id) end
        if e.kind == "buff" then return e.use and C_Item.GetItemIconByID(e.use) or e.icon end
    end
    local function nameOf(e)
        if e.kind == "given" then local g = GIVEN_BY[e.id]; return g and g.names[1] or tostring(e.id) end
        return (e.kind == "item" and C_Item.GetItemNameByID(e.id)) or (e.kind == "spell" and C_Spell.GetSpellName(e.id)) or tostring(e.id)
    end
    R.NameOf, R.IconOf = nameOf, iconOf

    ----------------------------------------------------------------------
    -- Where you use each one (12-24, the user: "some stuff i wont use out and about, farming, reg dungeons vs raids, how
    -- can we determine that"). Each has open world / dungeons / raids / PvP (and can be set to one instance only); the
    -- sigil only shows and counts what fits where you are now. Starting choices by kind; it notes where you really use
    -- each one (its buff or coating coming new) and offers to set it after a few uses. Per character.
    ----------------------------------------------------------------------
    local PLACES = { "world", "dungeon", "raid", "pvp" }
    R.PLACES = PLACES
    R.PLACE_NAME = { world = "Open world", dungeon = "Dungeons", raid = "Raids", pvp = "PvP" }
    local ALL4 = { world = true, dungeon = true, raid = true, pvp = true }
    local DEFAULT_WHERE = {
        poison = ALL4, stone = ALL4, food = ALL4, buff = ALL4, given = ALL4,
        -- (Thistle Tea, protection and Free Action potions: for bosses and fights, not out farming; the user 12-24)
        other = { dungeon = true, raid = true, pvp = true },
        -- (scrolls everywhere: "scrolls are cheap enough i will use in open world", the user 12-24)
        elixir = { dungeon = true, raid = true }, scroll = ALL4,
        power = { dungeon = true, raid = true }, flask = { raid = true },
    }
    function R.Place()
        local inInst, kind = IsInInstance()
        if inInst and kind == "party" then return "dungeon" end
        if inInst and kind == "raid" then return "raid" end
        if inInst and (kind == "pvp" or kind == "arena") then return "pvp" end
        return "world"
    end
    function R.InstName()
        if not (IsInInstance() and GetInstanceInfo) then return nil end
        local n = GetInstanceInfo()
        if IsSecret(n) or n == "" then return nil end
        return n
    end
    local function whereDB()
        VoidBarsCharDB.remindWhere = type(VoidBarsCharDB.remindWhere) == "table" and VoidBarsCharDB.remindWhere or {}
        return VoidBarsCharDB.remindWhere
    end
    -- where it counts: { world, dungeon, raid, pvp, only = instance name }, and whether that's your own choice
    function R:Where(e)
        local w = whereDB()[EntryKey(e)]
        if type(w) == "table" then return w, true end
        return DEFAULT_WHERE[kindOf(e)] or ALL4, false
    end
    -- place = "world" / "dungeon" / "raid" / "pvp" (on = true/false), or "only" (on = an instance name or nil)
    function R:SetWhere(e, place, on)
        local cur = self:Where(e)
        local w = {}
        for _, p in ipairs(PLACES) do w[p] = cur[p] and true or nil end
        w.only = cur.only
        if place == "only" then w.only = on or nil else w[place] = on and true or nil end
        whereDB()[EntryKey(e)] = w
        self.dirty = true
    end
    function R:Fits(e, place)
        local w = self:Where(e)
        if w.only then return (place == nil or place == R.Place()) and R.InstName() == w.only end
        return w[place or R.Place()] and true or false
    end
    local function usesDB()
        VoidBarsCharDB.remindUses = type(VoidBarsCharDB.remindUses) == "table" and VoidBarsCharDB.remindUses or {}
        return VoidBarsCharDB.remindUses
    end
    function R:NoteUse(key)
        if not VoidBarsCharDB then return end
        local d = usesDB()
        d[key] = type(d[key]) == "table" and d[key] or {}
        local p = R.Place()
        d[key][p] = (d[key][p] or 0) + 1
    end
    R.LEARN_USES = 4
    local function joinAnd(list)
        if #list <= 1 then return list[1] or "" end
        return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
    end
    -- every entry on your list (the hidden bar's buttons: the same list the sigil shows)
    function R:Entries()
        local out = {}
        for _, b in ipairs(allEntries()) do out[#out + 1] = b.entry end
        return out
    end
    -- "you've used it 6 times, all in raids": only for ones still on the starting choice, and not refused
    function R:WhereOffers()
        local out = {}
        local no = type(VoidBarsCharDB.remindWhereNo) == "table" and VoidBarsCharDB.remindWhereNo or {}
        for _, e in ipairs(self:Entries()) do
            local key = EntryKey(e)
            local u = usesDB()[key]
            local w, own = self:Where(e)
            if type(u) == "table" and not own and not no[key] and not e.temp then
                local n, places, list, differs = 0, {}, {}, false
                for _, p in ipairs(PLACES) do
                    if (u[p] or 0) > 0 then n = n + u[p]; places[p] = true; list[#list + 1] = R.PLACE_NAME[p]:lower() end
                end
                for _, p in ipairs(PLACES) do if (places[p] or false) ~= (w[p] or false) then differs = true end end
                if n >= R.LEARN_USES and differs then
                    out[#out + 1] = { e = e, places = places, n = n,
                        text = ("You've used %s %d times, all in %s."):format(nameOf(e), n, joinAnd(list)),
                        short = ("Set %s to %s only"):format(nameOf(e), joinAnd(list)) }
                end
            end
        end
        return out
    end
    -- the page picks what's on your list too (the user 12-24: "we need users to be able to select what they want and
    -- where"): consumables in your bags that aren't on it yet, and adding one
    function R:BagChoices()
        local have, out = {}, {}
        for _, x in ipairs(CuratedList("reminder")) do if x.kind == "item" then have[x.id] = true end end
        local C = C_Container
        if not (C and C.GetContainerNumSlots and C.GetContainerItemID) then return out end
        for bag = 0, 4 do
            for slot = 1, C.GetContainerNumSlots(bag) or 0 do
                local id = C.GetContainerItemID(bag, slot)
                if id and not IsSecret(id) and not have[id] then
                    have[id] = true
                    local cls = C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
                    local w = R.IsWeapon(id)
                    if (cls == 0 or w) and C_Item.GetItemSpell(id) and ScrollOK(C_Item.GetItemNameByID(id)) then
                        out[#out + 1] = { id = id, name = C_Item.GetItemNameByID(id) or ("item " .. id) }
                    end
                end
            end
        end
        table.sort(out, function(a, b) return a.name < b.name end)
        return out
    end
    function R:AddItem(id)
        local list = CuratedList("reminder")
        for _, x in ipairs(list) do if x.kind == "item" and x.id == id then return end end
        if #list >= R.ListMax() then VB:Print(("the reminder list is full (%d)."):format(R.ListMax())) return end
        self.temp[id] = nil
        HiddenSet("reminder")["item:" .. id] = nil
        list[#list + 1] = { kind = "item", id = id }
        VB:RunOutOfCombat("smartrebuild", function() VB:RebuildSmartBars() end)
    end
    function R:AcceptWhere(o)
        local w = {}
        for p in pairs(o.places) do w[p] = true end
        whereDB()[EntryKey(o.e)] = w
        self.dirty = true
    end
    function R:RefuseWhere(o)
        VoidBarsCharDB.remindWhereNo = type(VoidBarsCharDB.remindWhereNo) == "table" and VoidBarsCharDB.remindWhereNo or {}
        VoidBarsCharDB.remindWhereNo[EntryKey(o.e)] = true
    end

    ----------------------------------------------------------------------
    -- Buffs other players give you (12-24, the user: "how do we handle if i have kings and i need to request a new
    -- kings"). You pick which you want (and which never, like Salvation); they get a rune of their own. A click asks: the
    -- player whose buff it is, else one in your group who can give it. Never sent without your click; 30 s between asks.
    -- Your own class's buffs are cast instead. With "share asks" on (both sides, opt-in) the ask goes to a VoidBars user
    -- as an addon message and shows on their sigil; a buffer also sees who in the group lacks their buffs.
    ----------------------------------------------------------------------
    local GIVEN = {
        { key = "kings", short = "Kings", class = "PALADIN", names = { "Blessing of Kings", "Greater Blessing of Kings" }, icon = "Interface\\Icons\\Spell_Magic_MageArmor" },
        { key = "might", short = "Might", class = "PALADIN", names = { "Blessing of Might", "Greater Blessing of Might" }, icon = "Interface\\Icons\\Spell_Holy_FistOfJustice" },
        { key = "wisdom", short = "Wisdom", class = "PALADIN", names = { "Blessing of Wisdom", "Greater Blessing of Wisdom" }, icon = "Interface\\Icons\\Spell_Holy_SealOfWisdom" },
        { key = "salvation", short = "Salvation", class = "PALADIN", names = { "Blessing of Salvation", "Greater Blessing of Salvation" }, icon = "Interface\\Icons\\Spell_Holy_SealOfSalvation" },
        { key = "light", short = "Light", class = "PALADIN", names = { "Blessing of Light", "Greater Blessing of Light" }, icon = "Interface\\Icons\\Spell_Holy_PrayerOfHealing02" },
        { key = "sanctuary", short = "Sanctuary", class = "PALADIN", names = { "Blessing of Sanctuary", "Greater Blessing of Sanctuary" }, icon = "Interface\\Icons\\Spell_Nature_LightningShield" },
        { key = "fort", short = "Fortitude", class = "PRIEST", names = { "Power Word: Fortitude", "Prayer of Fortitude" }, icon = "Interface\\Icons\\Spell_Holy_WordFortitude" },
        { key = "spirit", short = "Divine Spirit", class = "PRIEST", names = { "Divine Spirit", "Prayer of Spirit" }, icon = "Interface\\Icons\\Spell_Holy_DivineSpirit" },
        { key = "shadowprot", short = "Shadow Protection", class = "PRIEST", names = { "Shadow Protection", "Prayer of Shadow Protection" }, icon = "Interface\\Icons\\Spell_Shadow_AntiShadow" },
        { key = "motw", short = "Mark of the Wild", class = "DRUID", names = { "Mark of the Wild", "Gift of the Wild" }, icon = "Interface\\Icons\\Spell_Nature_Regeneration" },
        { key = "thorns", short = "Thorns", class = "DRUID", names = { "Thorns" }, icon = "Interface\\Icons\\Spell_Nature_Thorns" },
        { key = "int", short = "Arcane Intellect", class = "MAGE", names = { "Arcane Intellect", "Arcane Brilliance" }, icon = "Interface\\Icons\\Spell_Holy_MagicalSentry" },
    }
    GIVEN_BY = {}
    for _, g in ipairs(GIVEN) do GIVEN_BY[g.key] = g end
    R.GIVEN, R.GIVEN_BY = GIVEN, GIVEN_BY
    R.givenIcon = {}
    R.ASK_WAIT = 30
    local function wantDB()
        local fresh = type(VoidBarsCharDB.wantBuffs) ~= "table"
        VoidBarsCharDB.wantBuffs = fresh and {} or VoidBarsCharDB.wantBuffs
        -- (only a character that never had buff choices gets the picks: one you switched off stays off, Sol 12-24)
        if not VoidBarsCharDB.wantSeeded and not fresh then VoidBarsCharDB.wantSeeded = true end
        if not VoidBarsCharDB.wantSeeded then
            -- (the user 12-24: they started empty. Picks everyone wants, plus attack power or mana by class; never set
            -- for you: a "never" is only ever your own choice)
            VoidBarsCharDB.wantSeeded = true
            local w = VoidBarsCharDB.wantBuffs
            local _, c = UnitClass("player")
            local phys = c == "ROGUE" or c == "WARRIOR" or c == "HUNTER"
            for _, k in ipairs({ "kings", "motw", "fort" }) do if w[k] == nil then w[k] = "want" end end
            if phys and w.might == nil then w.might = "want" end
            if not phys or c == "HUNTER" then
                for _, k in ipairs({ "wisdom", "int" }) do if w[k] == nil then w[k] = "want" end end
            end
        end
        return VoidBarsCharDB.wantBuffs
    end
    function R:Want(key) return VoidBarsCharDB and wantDB()[key] or nil end          -- "want" / "never" / nil (false = off)
    function R:SetWant(key, v) wantDB()[key] = (v == "want" or v == "never") and v or false; self.dirty = true end   -- (off is saved)
    local function myClass() local _, c = UnitClass("player"); return c end
    local function groupUnits()
        local out = {}
        if not (IsInGroup and IsInGroup()) then return out end
        local raid = IsInRaid and IsInRaid()
        for i = 1, raid and 40 or 4 do
            local u = (raid and "raid" or "party") .. i
            if UnitExists(u) and not (UnitIsUnit and UnitIsUnit(u, "player")) then out[#out + 1] = u end
        end
        return out
    end
    local function unitName(u)
        local n = GetUnitName and GetUnitName(u, true)
        if IsSecret(n) then return nil end
        return n
    end
    R.UnitName = unitName
    -- who to ask: the one whose buff is on you if they're still with you, else one in your group of that class (in range first)
    function R:AskTarget(g, from)
        local pick, far
        for _, u in ipairs(groupUnits()) do
            local n = unitName(u)
            local _, c = UnitClass(u)
            local on = not UnitIsConnected or UnitIsConnected(u)
            if n and on then
                if from and n == from then return n end
                if c == g.class then
                    local near = UnitInRange and UnitInRange(u)
                    if IsSecret(near) then near = nil end
                    if near and not pick then pick = n elseif not far then far = n end
                end
            end
        end
        return pick or far
    end
    local function onYou(g)
        local t = GetTime()
        for _, a in ipairs(R.auras or {}) do
            for _, nm in ipairs(g.names) do
                if a.name == nm and (a.exp == 0 or a.exp > t) then return a end
            end
        end
    end
    -- rows for the sigil: the buffs you want (counted when someone here can give it, or it's on you) and never-buffs on you
    function R:GivenRows()
        local out = {}
        if not VoidBarsCharDB then return out end
        local me = myClass()
        local warn = (tonumber(VB:BarConfig("reminder").glowMin) or 5) * 60
        for _, g in ipairs(GIVEN) do
            local want = wantDB()[g.key]
            local a = (want == "want" or want == "never") and onYou(g) or nil
            if a and a.icon then R.givenIcon[g.key] = a.icon end
            local e = { kind = "given", id = g.key, castSelf = (me == g.class and R.Knows and R.Knows(g.names[1])) or nil }
            if want == "never" and a then
                out[#out + 1] = { e = e, g = g, kind = "given", on = false, st = "clash", from = a.from,
                    why = ("%s is on you, and you set it to never. Right-click it off in your buff row."):format(g.names[1]) }
            elseif want == "want" then
                local to = (not e.castSelf) and self:AskTarget(g, a and a.from) or nil
                e.askable = (e.castSelf or to) and true or nil
                if a or e.castSelf or to then
                    local left = a and a.exp > 0 and (a.exp - GetTime()) or nil
                    -- (a 5 min blessing would always be "running out" with the usual 5 min: a quarter of its time, at most that)
                    local lim = left and math.max(30, math.min(warn, (a.dur or 0) / 4)) or 0
                    out[#out + 1] = { e = e, g = g, kind = "given", on = a and true or false, left = left,
                        soon = (left and left <= lim) and true or false, from = a and a.from, to = to }
                end
            end
        end
        return out
    end

    -- the one to ask for (the "from your group" rune): missing first, else what runs out first (your own class's buffs
    -- are cast by the middle button: a plain rune can't cast)
    function R:GivenPick(rows)
        local best
        for _, x in ipairs(rows or {}) do
            if x.e and x.e.askable and not x.e.castSelf and x.st ~= "clash" and not x.on then return x end
        end
        for _, x in ipairs(rows or {}) do
            if x.e and x.e.askable and not x.e.castSelf and x.soon and x.left and (not best or x.left < best.left) then best = x end
        end
        return best
    end

    -- asks over the addon channel (opt-in, both sides): HI = "I run VoidBars with asks shared", ASK:<key>:<seconds left>
    local ASK_PREFIX = "VoidBarsAsk"
    R.peers, R.asks, R.askedAt = {}, {}, {}
    if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then pcall(C_ChatInfo.RegisterAddonMessagePrefix, ASK_PREFIX) end
    local function sendAddon(msg, chan, to)
        if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then return false end
        local ok, res = pcall(C_ChatInfo.SendAddonMessage, ASK_PREFIX, msg, chan, to)
        return ok and res ~= false and (res == nil or res == true or res == 0 or (Enum and Enum.SendAddonMessageResult and res == Enum.SendAddonMessageResult.Success))
    end
    local function sharing() return VoidBarsCharDB and VoidBarsCharDB.shareAsks and true or false end
    function R:Hello()
        if not sharing() or InCombatLockdown() or not (IsInGroup and IsInGroup()) then return end
        if self.helloAt and GetTime() - self.helloAt < 10 then return end
        self.helloAt = GetTime()
        sendAddon("HI", (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
    end
    function R:OnAddonMsg(prefix, msg, sender)
        if prefix ~= ASK_PREFIX or not sharing() or IsSecret(msg) or IsSecret(sender) or type(msg) ~= "string" or type(sender) ~= "string" then return end
        if sender == unitName("player") then return end
        if msg == "HI" or msg == "HI2" then
            local known = self.peers[sender]
            self.peers[sender] = GetTime()
            if msg == "HI" and not known then sendAddon("HI2", "WHISPER", sender) end
            return
        end
        local key, left = msg:match("^ASK:(%w+):(%d+)$")
        local g = key and GIVEN_BY[key]
        if not g then return end
        self.peers[sender] = GetTime()
        self.asks[sender] = { key = key, t = GetTime(), left = tonumber(left) }
        VB:Print(("%s asks you for %s%s."):format(sender, g.short, (tonumber(left) or 0) > 0 and (" (" .. R.TimeText(tonumber(left)) .. " left)") or ""))
    end
    -- asks you got in the last minute: { { who, g, t } }
    function R:AsksNow()
        local out = {}
        for who, x in pairs(self.asks) do
            if GetTime() - x.t <= 60 and GIVEN_BY[x.key] then out[#out + 1] = { who = who, g = GIVEN_BY[x.key], t = x.t }
            else self.asks[who] = nil end
        end
        table.sort(out, function(a, b) return a.t > b.t end)
        return out
    end
    local function first(n) return n and (n:match("^(%S+)") or n) or "?" end
    R.FirstName = first
    function R:Ask(e)
        local g = e and GIVEN_BY[e.id]
        if not g then return end
        local now = GetTime()
        local was = self.askedAt[g.key]
        if was and now - was < self.ASK_WAIT then
            VB:Print(("you asked for %s %d s ago: give them a moment."):format(g.short, math.floor(now - was)))
            return
        end
        local a = onYou(g)
        local to = self:AskTarget(g, a and a.from)
        if not to then VB:Print(("nobody in your group can give %s."):format(g.short)) return end
        local left = a and a.exp > 0 and (a.exp - now) or nil
        self.askedAt[g.key] = now
        if sharing() and self.peers[to] and sendAddon(("ASK:%s:%d"):format(g.key, math.floor(left or 0)), "WHISPER", to) then
            VB:Print(("asked %s for %s (on their VoidBars)."):format(to, g.short))
            return
        end
        local msg = g.short .. " please" .. (left and (" (" .. R.TimeText(left) .. " left)") or "")
        local sendChat = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
        if (VoidBarsCharDB.askVia or "whisper") == "party" then
            pcall(sendChat, first(to) .. ", " .. msg, (IsInRaid and IsInRaid()) and "RAID" or "PARTY")
        else
            pcall(sendChat, msg, "WHISPER", nil, to)
        end
    end
    -- for a buffer: who in your group lacks a buff you can give (out of a fight, at most every 5 s): { { g, who = {names} } }
    local function knows(name)
        if not (C_Spell and C_Spell.GetSpellInfo) then return false end
        local ok, i = pcall(C_Spell.GetSpellInfo, name)
        if not ok or IsSecret(i) or type(i) ~= "table" or IsSecret(i.spellID) then return false end
        return i.spellID and IsPlayerSpell and IsPlayerSpell(i.spellID) or false
    end
    local function unitHas(u, names)
        for i = 1, 40 do
            local ok, a = pcall(C_UnitAuras.GetAuraDataByIndex, u, i, "HELPFUL")
            if not ok or IsSecret(a) then return true end   -- (can't read: don't call it missing)
            if not a then return false end
            if IsSecret(a.name) then return true end
            for _, nm in ipairs(names) do if a.name == nm then return true end end
        end
        return false
    end
    R.Knows = knows
    function R:MissingMine()
        if InCombatLockdown() or not (IsInGroup and IsInGroup()) then self.missing = nil return nil end
        if self.missingAt and GetTime() - self.missingAt < 5 then return self.missing end
        self.missingAt = GetTime()
        local me, out = myClass(), {}
        for _, g in ipairs(GIVEN) do
            if g.class == me and knows(g.names[1]) then
                local who = {}
                for _, u in ipairs(groupUnits()) do
                    local alive = not (UnitIsDeadOrGhost and UnitIsDeadOrGhost(u))
                    local on = not UnitIsConnected or UnitIsConnected(u)
                    if alive and on and not unitHas(u, g.names) then who[#who + 1] = first(unitName(u)) end
                end
                if #who > 0 then out[#out + 1] = { g = g, who = who } end
            end
        end
        self.missing = out
        return out
    end

    -- every entry with its state: { e, kind, left, on, soon, st, why }
    -- (only what fits where you are: a raid flask isn't asked for out in the world, the user 12-24. Not counted here:
    -- R.notHere, names for the tooltip. A temp one from your bags shows wherever you used it)
    -- A hand holding a weapon with no coating at all, that none of your coatings has been on: a coating claims it (the
    -- one on your other hand first, else the first on your list). The user 12-24: "why did it only suggest applying 1
    -- stone when i have 2 weapons": a coating only watched the hands it had been seen on. { [entry key] = slot }
    local HAND = { [16] = "Main hand", [17] = "Off hand" }
    -- (12-24, auto from bags: you carry several poisons but have two hands. On Forever a weapon holds a poison AND a stone
    -- at once (live 12-24: Instant Poison and Dense Sharpening Stone both on his main hand), so each hand has a poison spot
    -- and a stone spot. Each empty spot gets ONE coating of that kind: the one last there, else the one on your other hand,
    -- else the first you carry. The rest are spares.)
    -- your picks (right-click the middle, the user 12-24: "i may want a different poison, or a different scroll"):
    -- { ["poison:16"] = itemID, ["poison:17"], ["stone:16"], ["stone:17"], scroll = itemID }; none = automatic
    local function prefDB()
        VoidBarsCharDB.prefer = type(VoidBarsCharDB.prefer) == "table" and VoidBarsCharDB.prefer or {}
        return VoidBarsCharDB.prefer
    end
    R.PrefDB = prefDB
    function R:BareHands(list)
        local out, ench = {}, self.ench
        self.kindOn = nil
        self.switch = {}
        if not ench then return out end
        -- which kind each coating on a hand is: from your coatings (their known enchant, where each was seen); one we
        -- don't know: with charges a poison, else a stone
        local cat = {}
        for _, e in ipairs(list) do
            if e.weaponItem then
                local k = kindOf(e)
                local _, sid = ownSpell(e)
                if sid and ENCH[sid] then cat[ENCH[sid]] = k end
                local r = recs()[EntryKey(e)]
                for _, id in pairs(r and r.slots or {}) do cat[id] = k end
            end
        end
        local function kindOn(slot, k)
            for id in pairs(ench[slot] or {}) do
                local c = cat[id]
                -- 12-26 (Astra): a coating we don't know and that has no charges (Crippling runs out by time) was
                -- called a stone, so with the poison no longer in your bags the sigil asked to coat a poisoned hand while
                -- the poison alarm (which goes by the coating's kind) stayed quiet. Same rule as the alarm: the kind
                -- the game gives, against this character's poison kind; else charges as before.
                local pk = VoidBarsCharDB and VoidBarsCharDB.poisonType
                local ek = R.enchKind and R.enchKind[slot] and R.enchKind[slot][id]
                if not c and pk ~= nil and ek ~= nil then c = (ek == pk) and "poison" or "stone" end
                if not c then
                    local ch = R.chg and R.chg[slot]
                    c = (ch and ch.id == id and (ch.n or 0) > 0) and "poison" or "stone"
                end
                if c == k then return true end
            end
            return false
        end
        self.kindOn = kindOn
        for _, k in ipairs({ "poison", "stone" }) do
            local coat = {}
            for i, e in ipairs(list) do
                if e.weaponItem and not e.temp and kindOf(e) == k and ((C_Item.GetItemCount(e.id, false, true) or 0) > 0 or R.CanMake(e.id) > 0) then
                    coat[#coat + 1] = { e = e, k = EntryKey(e), o = i }
                end
            end
            local claimed = {}
            local function onSlot(e, slot)
                local r = recs()[EntryKey(e)]
                if r and r.slots and r.slots[slot] and ench[slot] and ench[slot][r.slots[slot]] then return true end
                local _, sid = ownSpell(e)
                return sid and ENCH[sid] and ench[slot] and ench[slot][ENCH[sid]] and true or false
            end
            -- your picks first, for both hands: fills a hand, or switches what's there; an automatic fill never takes the
            -- other hand's pick (Sol 12-24)
            local filled, reserved = {}, {}
            for _, slot in ipairs({ 16, 17 }) do
                local pid, pc = prefDB()[k .. ":" .. slot], nil
                for _, c in ipairs(coat) do if c.e.id == pid then pc = c end end
                if pc and R.HasWeapon(slot) and not onSlot(pc.e, slot) then
                    reserved[pc.k] = true
                    if not claimed[pc.k] then
                        claimed[pc.k] = true; out[pc.k] = slot; filled[slot] = true
                        if kindOn(slot, k) then self.switch[pc.k] = true end
                    end
                end
            end
            for _, slot in ipairs({ 16, 17 }) do
                if not filled[slot] and R.HasWeapon(slot) and not kindOn(slot, k) then
                    local other, pick = slot == 16 and 17 or 16, nil
                    for _, c in ipairs(coat) do
                        local r = recs()[c.k]
                        if not pick and not claimed[c.k] and not reserved[c.k] and r and r.slots and r.slots[slot] then pick = c end
                    end
                    for _, c in ipairs(coat) do
                        local r = recs()[c.k]
                        local onOther = r and r.slots and r.slots[other] and ench[other] and ench[other][r.slots[other]]
                        if not pick and not claimed[c.k] and not reserved[c.k] and onOther then pick = c end
                    end
                    for _, c in ipairs(coat) do if not pick and not claimed[c.k] and not reserved[c.k] then pick = c end end
                    if pick then claimed[pick.k] = true; out[pick.k] = slot end
                end
            end
        end
        return out
    end
    -- skipped for this run (the user 12-25: an elixir "sometimes I may want to use it, sometimes I don't"): kept over a
    -- /reload, gone once you leave or enter an instance (out in the world: after an hour)
    local function runId()
        if IsInInstance and IsInInstance() then
            local name, _, _, _, _, _, _, id = GetInstanceInfo()
            return "i:" .. tostring(id or name)
        end
        return "world"
    end
    function R.SkipDB()
        VoidBarsCharDB = VoidBarsCharDB or {}
        local s = VoidBarsCharDB.skipRun
        local now = time()
        if type(s) ~= "table" or s.run ~= runId() or (s.run == "world" and now - (s.t or 0) > 3600) then
            s = { run = runId(), t = now, keys = {}, round = 0 }
            VoidBarsCharDB.skipRun = s
        end
        return s
    end
    -- a skip lasts this round: once everything is set and something comes due again, it's back with it (the user 12-25:
    -- "shift click, and then I skip it for this run ... the next 30 minutes I might want to use it")
    function R:Skipped(e)
        local s = R.SkipDB()
        local k = s.keys[EntryKey(e)]
        return type(k) == "table" and k.round == (s.round or 0)
    end
    function R:Skip(e, on)
        local s = R.SkipDB()
        s.keys[EntryKey(e)] = on and { name = R.NameOf(e), round = s.round or 0 } or nil
        R.dirty = true
        R:SigilRender()
    end
    function R:SigilRows()
        local out, skip = {}, {}
        local skipped = {}
        local spares = {}
        local empty = {}
        local place = R.Place()
        local list = allEntries()
        local entries = {}   -- (only what counts here may claim a bare hand, Sol 12-24)
        for _, b in ipairs(list) do if b.entry.temp or (self:Fits(b.entry, place) and not self:Skipped(b.entry)) then entries[#entries + 1] = b.entry end end
        self.bare = self:BareHands(entries)
        for _, b in ipairs(list) do
            local e = b.entry
            if not e.temp and self:Skipped(e) then
                skipped[#skipped + 1] = nameOf(e)
            elseif e.temp or self:Fits(e, place) then
                local left, on, soon = self:State(e)
                local st, why = self:Smart(e, on)
                -- coatings: a bare weapon hand's one pick says "use" (everywhere: coatings fit every place); one not on any
                -- hand with no bare hand to fill is a spare (not counted, not asked for)
                local spare = false
                -- (out of it and can't make it: not counted, "out of" in the tooltip; the user 12-24, "3 of 9 ready")
                local out0 = e.kind == "item" and not e.temp and (C_Item.GetItemCount(e.id, false, true) or 0) == 0
                    and not (e.weaponItem and R.CanMake(e.id) > 0) and not on
                if out0 then empty[#empty + 1] = nameOf(e) end
                if out0 then
                    -- (skipped below)
                elseif e.weaponItem then
                    local slot = self.bare[EntryKey(e)]
                    if slot then st, why = "use", self.switch[EntryKey(e)] and (HAND[slot] .. ": switch to your pick.") or (HAND[slot] .. " has none: use it.")
                    elseif not on then spare = true
                    else st, why = nil, nil end
                end
                if out0 then
                    -- nothing: listed as "out of"
                elseif spare then
                    local k = kindOf(e)
                    spares[k] = spares[k] or {}
                    table.insert(spares[k], nameOf(e))
                else
                    out[#out + 1] = { e = e, kind = kindOf(e), left = left, on = on, soon = soon, st = st, why = why }
                end
            else
                skip[#skip + 1] = nameOf(e)
            end
        end
        for _, x in ipairs(self:GivenRows()) do
            if x.st == "clash" or self:Fits(x.e, place) then out[#out + 1] = x end
        end
        -- scrolls don't stack (the user 12-24): one on = done, the rest spare; none on = only your pick (else the first)
        local sc = {}
        for _, x in ipairs(out) do if x.kind == "scroll" then sc[#sc + 1] = x end end
        if #sc > 1 then
            local keep
            for _, x in ipairs(sc) do if x.on and not keep then keep = x end end
            if not keep then
                local pid = prefDB().scroll
                for _, x in ipairs(sc) do if x.e.id == pid and x.st ~= "covered" and x.st ~= "clash" then keep = x end end
                for _, x in ipairs(sc) do if not keep and x.st ~= "covered" and x.st ~= "clash" then keep = x end end
                keep = keep or sc[1]
            end
            local kept = {}
            for _, x in ipairs(out) do
                if x.kind == "scroll" and x ~= keep then
                    spares.scroll = spares.scroll or {}
                    table.insert(spares.scroll, nameOf(x.e))
                else
                    kept[#kept + 1] = x
                end
            end
            out = kept
        end
        self.notHere, self.spares, self.empty, self.skippedNow = skip, spares, empty, skipped
        return out
    end
    -- the next thing to do: something missing you carry (weapons first, buffs from others last), else what runs out first
    -- (cheapest first, the user 12-24: "my poisons first, then stones, then food, the elixers then flasks, buffs can go at
    -- the very beg or very end")
    local NEXT_ORDER = { poison = 1, stone = 2, food = 3, scroll = 4, elixir = 5, power = 6, other = 7, flask = 8, buff = 9, given = 10 }
    local function nextRank(x)
        return NEXT_ORDER[x.kind] or 7
    end
    function R:SigilNext(rows, any)
        local best
        local function can(e)
            if e.kind == "given" then return e.askable end   -- (someone here can give it, or it's your own spell)
            local carry = e.kind ~= "item" or (C_Item.GetItemCount(e.id, false, true) or 0) > 0 or (e.weaponItem and R.CanMake(e.id) > 0)
            local usable = e.kind == "item" or (e.kind == "buff" and e.use) or e.kind == "spell"
            return usable and carry and not e.temp
        end
        -- missing and running low together, cheapest first: a poison running low comes before a missing elixir (the user
        -- 12-25: an elixir he left out sat in the middle and would have kept his poisons and stones from coming up).
        -- The same kind: missing first, then the one with the least time left.
        local bestR, bestWhy
        for _, x in ipairs(rows) do
            -- (one bare hand while the other has a coating counts as missing too, Sol 12-24)
            if can(x.e) and x.st ~= "covered" and x.st ~= "clash" then
                local miss = not x.on or x.st == "use"
                if miss or (x.soon and x.left) then
                    local r = nextRank(x) * 2 + (miss and 0 or 1)
                    if not best or r < bestR or (r == bestR and not miss and x.left < (best.left or 1e9)) then
                        best, bestR, bestWhy = x, r, miss and "missing" or "soon"
                    end
                end
            end
        end
        if best then return best, bestWhy end
        -- (a little circle's own click: with nothing missing or running out, the one that runs out first)
        if any then
            for _, x in ipairs(rows) do
                if can(x.e) and x.st ~= "clash" and (not best or (x.left or 1e9) < (best.left or 1e9)) then best = x end
            end
            if best then return best, "refresh" end
        end
    end
    -- one kind's state: all covered / a clash / none up / some up / one running out / all up
    local function kindState(list)
        local on, covered, clash, soon = 0, 0, false, false
        for _, x in ipairs(list) do
            if x.on and x.st ~= "use" then on = on + 1 end   -- (a bare hand isn't ready)
            if x.st == "covered" then covered = covered + 1 end
            if x.st == "clash" then clash = true end
            if x.soon then soon = true end
        end
        if covered == #list then return "covered", on + covered end
        if clash then return "clash", on + covered end
        if on + covered == 0 then return "missing", 0 end
        if on + covered < #list then return "part", on + covered end
        if soon then return "soon", on + covered end
        return "up", on + covered
    end

    local SG, SGB   -- the sigil, its secure middle button (made at load: only then may a click use an item)
    -- the Void look (the user 12-25 picked icy blue for every everyday Void piece): icy blue = all good / the Void rim; the
    -- meaning colours stay: green = do this now (the pulse), gold = running low, orange = part, red = clash; covered = quiet
    local ICE = { 0.56, 0.84, 1 }
    -- (12-25: the "click me" ring and the rings around each kind are VoidCraft's gold now, not green; it still pulses)
    local GOLD = { 0.94, 0.69, 0.25 }
    local SCOL = { up = ICE, soon = { 1, 0.82, 0.3 }, missing = GOLD, part = { 1, 0.65, 0.3 },
        covered = { 0.5, 0.6, 0.72 }, clash = { 1, 0.3, 0.25 } }
    -- round: the game's mask textures (Texture:SetMask isn't on this client; the first build showed a square, 12-24)
    local function round(t)
        local p = t.GetParent and t:GetParent()
        if not (p and p.CreateMaskTexture and t.AddMaskTexture) then return end
        local m = p:CreateMaskTexture()
        if not m then return end
        m:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIONAL", "CLAMPTOBLACKADDITIONAL")
        m:SetAllPoints(t)
        t:AddMaskTexture(m)
    end
    local function buildSigil()
        SG = CreateFrame("Frame", "VoidBarsSigil", UIParent)
        SG:SetScale(1.7)   -- (bigger, the user 12-24: 1.35 then "bigger"; set before its secure button exists)
        SG:SetSize(96, 110)
        SG:SetPoint("BOTTOM", UIParent, "BOTTOM", 330, 150)
        SG:SetFrameStrata("MEDIUM")
        SG:EnableMouse(true)
        SG.halo = SG:CreateTexture(nil, "BACKGROUND")
        SG.halo:SetSize(78, 78); SG.halo:SetPoint("TOP", 0, -2)
        -- deep void navy, round, with the icy rim and its glow fading inward (VoidCraft's frame, in a circle)
        SG.halo:SetColorTexture(0.035, 0.05, 0.09, 0.82); round(SG.halo)
        SG.rim = SG:CreateTexture(nil, "BACKGROUND", nil, 1)
        SG.rim:SetTexture("Interface\\AddOns\\VoidBars\\Media\\sigilrim.tga")
        SG.rim:SetAllPoints(SG.halo)
        SG.rim:SetVertexColor(ICE[1], ICE[2], ICE[3], 0.6)   -- (toned to match VoidCraft's frame rim, 12-25)
        SG.ring = SG:CreateTexture(nil, "BORDER")
        SG.ring:SetSize(48, 48); SG.ring:SetPoint("CENTER", SG.halo)
        round(SG.ring)
        local ag = SG:CreateAnimationGroup()
        ag:SetLooping("BOUNCE")
        local a = ag:CreateAnimation("Alpha"); a:SetFromAlpha(0.45); a:SetToAlpha(1); a:SetDuration(0.9); a:SetSmoothing("IN_OUT")
        a:SetTarget(SG.ring)
        SG.pulse = ag
        SG.sats = {}
        for i = 1, #KINDS do
            local s = CreateFrame("Frame", nil, SG)
            s:SetSize(17, 17)
            s.ring = s:CreateTexture(nil, "BORDER"); s.ring:SetAllPoints(); round(s.ring)
            s.icon = s:CreateTexture(nil, "ARTWORK"); s.icon:SetPoint("TOPLEFT", 2, -2); s.icon:SetPoint("BOTTOMRIGHT", -2, 2); round(s.icon)
            s.n = s:CreateFontString(nil, "OVERLAY"); s.n:SetFont(VB.FONT or STANDARD_TEXT_FONT, 8, "OUTLINE"); s.n:SetPoint("CENTER", 0, 0)   -- (on the icon itself: at the corner "0/2" crowded the rim, 12-25)
            s:EnableMouse(true)
            s:SetScript("OnEnter", function(f)
                if not f.kind then return end
                GameTooltip:SetOwner(f, "ANCHOR_TOP")
                GameTooltip:AddLine(KIND_NAME[f.kind])
                for _, x in ipairs(f.rows or {}) do
                    local t = x.on and (x.left and R.TimeText(x.left) or "on") or (x.st == "covered" and "covered") or (x.st == "clash" and "clashes") or "missing"
                    local c = x.st == "clash" and { 1, 0.45, 0.4 } or x.st == "covered" and { 0.6, 0.75, 1 } or (not x.on) and { 1, 0.5, 0.4 } or x.soon and { 1, 0.82, 0.3 } or { 1, 1, 1 }
                    GameTooltip:AddDoubleLine(nameOf(x.e), t, 1, 1, 1, c[1], c[2], c[3])
                    if x.why and x.st == "clash" then GameTooltip:AddLine("   " .. x.why, c[1], c[2], c[3], true) end
                end
                if R.spares and R.spares[f.kind] then
                    GameTooltip:AddLine("Spare: " .. table.concat(R.spares[f.kind], ", "), 0.55, 0.55, 0.6, true)
                end
                local x = f.kind == "given" and R:GivenPick(f.rows)
                if x then
                    GameTooltip:AddLine(x.e.castSelf and ("Click: cast " .. x.g.names[1]) or ("Click: ask " .. R.FirstName(x.to) .. " for " .. x.g.short), 0.4, 1, 0.4)
                end
                GameTooltip:Show()
            end)
            s:SetScript("OnLeave", function() GameTooltip:Hide() end)
            -- a click on the "from your group" rune asks for the one that's missing or runs out first (never after a drag)
            s:SetScript("OnMouseDown", function(f) f.vbDragged = nil end)
            s:HookScript("OnDragStart", function(f) f.vbDragged = true end)
            s:SetScript("OnMouseUp", function(f, btn)
                if f.vbDragged or btn ~= "LeftButton" or f.kind ~= "given" then return end
                local x = R:GivenPick(f.rows)
                if x and not x.e.castSelf then R:Ask(x.e) end
            end)
            s:Hide()
            SG.sats[i] = s
        end
        SGB = CreateFrame("Button", "VoidBarsSigilButton", SG, "SecureActionButtonTemplate")
        -- (a secure button may only be anchored to a frame, never to a texture: "Cannot anchor protected frames to
        -- regions", live 12-24. The halo is 78 high at TOP -2, so its middle is 41 under the top)
        SGB:SetSize(40, 40); SGB:SetPoint("CENTER", SG, "TOP", 0, -41)
        -- (on release only: pressing to drag it must not use the item; a release after a drag is no click)
        SGB:RegisterForClicks("AnyUp")
        -- (and act on that release: with "cast on key down" on, the game waits for a press that never comes, so a click on
        -- the sigil did nothing, live 12-24)
        SGB:SetAttribute("useOnKeyDown", false)
        SGB:SetAttribute("shift-type2", "vbnoop")
        SGB:SetAttribute("type2", "vbnoop")   -- (right-click picks, never uses)
        SGB:SetAttribute("shift-type1", "vbnoop")   -- (Shift + click skips the thing this round, never uses it)
        -- every other modified left click never uses either: with no rule for the exact keys held, the secure button falls
        -- back to the plain click's action, so Alt + click and Alt + Shift + click used the item (the user 12-25; the Lua
        -- side saw Shift and skipped it too). Prefix order is Blizzard's: alt-ctrl-shift-
        for _, m in ipairs({ "alt-", "ctrl-", "alt-ctrl-", "alt-shift-", "ctrl-shift-", "alt-ctrl-shift-" }) do
            SGB:SetAttribute(m .. "type1", "vbnoop")
            SGB:SetAttribute(m .. "type2", "vbnoop")   -- (right clicks only open menus, whatever is held)
        end
        SGB.icon = SGB:CreateTexture(nil, "ARTWORK"); SGB.icon:SetAllPoints(); round(SGB.icon)
        local hl = SGB:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(); hl:SetColorTexture(1, 1, 1, 0.15); round(hl)
        SGB.tm = SGB:CreateFontString(nil, "OVERLAY"); SGB.tm:SetFont(VB.FONT or STANDARD_TEXT_FONT, 11, "OUTLINE"); SGB.tm:SetPoint("CENTER", 0, -1)
        SG.line = SG:CreateFontString(nil, "OVERLAY"); SG.line:SetFont(VB.FONT or STANDARD_TEXT_FONT, 10, "OUTLINE")
        SG.line:SetPoint("TOP", SG.halo, "BOTTOM", 0, -1); SG.line:SetWidth(150); SG.line:SetWordWrap(true)
        SG.count = SG:CreateFontString(nil, "OVERLAY"); SG.count:SetFont(VB.FONT or STANDARD_TEXT_FONT, 9, "OUTLINE")
        SG.count:SetPoint("TOP", SG.line, "BOTTOM", 0, -1)
        SGB:SetScript("PostClick", function(self, button, down)
            if down then return end
            -- click log (the user 12-25: "I did shift click to skip things and it still used them"): every click on the
            -- middle, with the keys held, what it showed and what the secure button was set to do; last 60 kept
            do
                VoidBarsCharDB = VoidBarsCharDB or {}
                local L = VoidBarsCharDB.sigilLog
                if type(L) ~= "table" then L = {}; VoidBarsCharDB.sigilLog = L end
                local e = self.vbNext
                L[#L + 1] = ("%s %s%s%s%s show=%s type=%s item=%s shift1=%s inst=%s"):format(date("%m-%d %H:%M:%S"),
                    IsShiftKeyDown() and "shift-" or "", IsControlKeyDown() and "ctrl-" or "", IsAltKeyDown() and "alt-" or "",
                    tostring(button), e and tostring(R.NameOf(e)) or "-", tostring(self:GetAttribute("type")),
                    tostring(self:GetAttribute("item") or self:GetAttribute("spell")), tostring(self:GetAttribute("shift-type1")),
                    tostring((IsInInstance and IsInInstance()) and (GetInstanceInfo()) or "world"))
                while #L > 60 do table.remove(L, 1) end
            end
            if self.vbFight and InCombatLockdown() and not IsModifierKeyDown() and (button == "LeftButton" or button == "RightButton") then
                local hand = button == "LeftButton" and 16 or 17
                local e = self.vbFight[hand]
                if e then
                    if not self.vbFight.used[hand] then
                        self.vbFight.used[hand] = true
                        R.lastCoat = { id = e.id, t = GetTime() }
                        R:Used(e)
                        R.dirty = true
                        R:SigilRender()
                    end
                    return
                end
            end
            if button == "RightButton" and IsShiftKeyDown() then R:Menu(self) return end
            if button == "RightButton" then R:ChoiceMenu(self) return end
            if button ~= "LeftButton" then return end
            -- (in a fight the middle may show another hand's coating than it was armed with: skip what it shows; Astra 12-25)
            local e = (InCombatLockdown() and self.vbFight and self.vbFightHand and self.vbFight[self.vbFightHand]) or self.vbNext
            if IsShiftKeyDown() then if e and not e.temp then R:Skip(e, true) end return end   -- (Shift with any other key too)
            if IsAltKeyDown() or IsControlKeyDown() then return end   -- (did nothing: never counted as used)
            if self.vbMake then R:Make(self.vbMake) return end   -- (the Poisons window is open: make them)
            -- a buff someone else gives: the click asks them (your own class's is cast by the button itself)
            if e and e.kind == "given" then
                if not e.castSelf then R:Ask(e) end
            elseif e then
                R:Used(e)
            end
        end)
        -- in a fight (the user 12-25: coatings CAN go on mid-fight on Forever): left click = main hand, right click = off
        -- hand, each ONCE per fight. A secure snippet (allowed in combat) turns a hand off after its click, so a second
        -- click can never coat the same hand again; the attributes themselves are set out of combat (PLAYER_REGEN_DISABLED)
        local SH = CreateFrame("Frame", nil, UIParent, "SecureHandlerBaseTemplate")
        SH:WrapScript(SGB, "PostClick", [[
            if not self:GetAttribute("vb-fight") or IsModifierKeyDown() then return end
            if button == "LeftButton" then self:SetAttribute("type1", "vbnoop")
            elseif button == "RightButton" then self:SetAttribute("type2", "vbnoop") end
        ]])
        R.SH = SH
        SGB:SetScript("OnReceiveDrag", function() VB:AddCursorTo("reminder", "reminder") end)
        local function tip(owner)
            GameTooltip:SetOwner(owner, "ANCHOR_TOP")
            GameTooltip:AddLine("Your consumables  |cff8c8c9e(" .. R.PLACE_NAME[R.Place()]:lower() .. ")|r")
            for _, a in ipairs(R:AsksNow()) do
                GameTooltip:AddLine(("%s asks you for %s (%d s ago)"):format(a.who, a.g.short, math.floor(GetTime() - a.t)), 0.4, 0.85, 1)
            end
            for _, m in ipairs(R.missing or {}) do
                GameTooltip:AddLine(("No %s: %s"):format(m.g.short, table.concat(m.who, ", ")), 0.4, 0.85, 1, true)
            end
            for _, x in ipairs(R:SigilRows()) do
                local t = x.on and (x.left and R.TimeText(x.left) or "on") or (x.st == "covered" and "no need") or (x.st == "clash" and "clashes") or "missing"
                local c = x.st == "clash" and { 1, 0.45, 0.4 } or x.st == "covered" and { 0.6, 0.75, 1 } or (not x.on) and { 1, 0.5, 0.4 } or x.soon and { 1, 0.82, 0.3 } or { 1, 1, 1 }
                GameTooltip:AddDoubleLine(nameOf(x.e), t, 1, 1, 1, c[1], c[2], c[3])
                if x.why and (x.st == "covered" or x.st == "clash") then GameTooltip:AddLine("   " .. x.why, c[1], c[2], c[3], true) end
            end
            for k, names in pairs(R.spares or {}) do
                GameTooltip:AddLine("Spare " .. KIND_NAME[k]:lower() .. " (both hands coated): " .. table.concat(names, ", "), 0.55, 0.55, 0.6, true)
            end
            if R.empty and #R.empty > 0 then
                GameTooltip:AddLine("Out of (buy or make more): " .. table.concat(R.empty, ", "), 1, 0.6, 0.4, true)
            end
            if R.notHere and #R.notHere > 0 then
                GameTooltip:AddLine("Not counted here: " .. table.concat(R.notHere, ", "), 0.55, 0.55, 0.6, true)
            end
            if R.skippedNow and #R.skippedNow > 0 then
                GameTooltip:AddLine("Skipped this run: " .. table.concat(R.skippedNow, ", ") .. " (back next round, or right-click: bring back)", 0.55, 0.55, 0.6, true)
            end
            local offer = R:WhereOffers()[1]
            if offer then GameTooltip:AddLine("Learned: " .. offer.text .. " (menu or VoidBars window to set it)", 1, 0.82, 0.3, true) end
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Click: use what it shows. Shift+click: skip it this round (it comes back next round). Right-click: pick your poison, stone or scroll. Shift+Right-click: more. Drop an item here to add it.", 0.6, 0.6, 0.6, true)
            GameTooltip:Show()
        end
        SGB:SetScript("OnEnter", tip)
        SGB:SetScript("OnLeave", function() GameTooltip:Hide() end)
        SG:Hide()
    end
    -- (never let the sigil cost you your bars: a failure here is reported, the rest of the file still loads. The first
    -- build called VB.Move at file load, before your saved settings exist, and the error took every smart bar with it)
    local okSigil, errSigil = pcall(buildSigil)
    if not okSigil then
        SG = nil
        local eh = geterrorhandler and geterrorhandler()
        if eh then eh(errSigil) end
    end
    R.SG, R.SGB = SG, SGB

    function R:SigilRender()
        if not SG then return end
        -- shown by a state driver (it holds a secure button): on with the sigil look and the Reminder bar switched on,
        -- hidden in pet battles and vehicles like the bar was (Sol 12-24)
        local want = self.SigilOn() and VB:BarConfig("reminder").enabled ~= false
            and not (VB.partRunning and VB.partRunning.bars == false)   -- (voidbars#1)
        if not InCombatLockdown() and SG.vbWant ~= want then
            SG.vbWant = want
            RegisterStateDriver(SG, "visibility", want and "[petbattle][vehicleui][overridebar] hide; show" or "hide")
        end
        if not want then return end
        -- your size (VoidBars window, Consumables > Look); only out of a fight: it holds a secure button
        local sc = VoidBarsCharDB and tonumber(VoidBarsCharDB.sigilScale) or 1.7
        if not InCombatLockdown() and SG.GetScale and math.abs((SG:GetScale() or 1) - sc) > 0.01 then SG:SetScale(sc) end
        if not SG.vbPlaced then
            if InCombatLockdown() then return end
            SG.vbPlaced = true
            -- first time: where the Reminder bar sat (then wherever you drag it, kept in positions.sigil)
            local pos = VoidBarsCharDB and type(VoidBarsCharDB.positions) == "table" and VoidBarsCharDB.positions.sigil
            local bar = VB.bars and VB.bars.reminder
            if not pos and bar and bar.GetCenter and bar:GetCenter() then
                SG:ClearAllPoints()
                SG:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, -36)
            end
            -- drag to move, kept (set up here: your saved settings exist by now, they didn't at file load)
            if not SG.vbMoveSet and VB.Move and VoidBarsCharDB then
                SG.vbMoveSet = true
                -- Ctrl + Alt + wheel over it sizes it: the same "Sigil size" the Look slider sets (one size, the user 12-27)
                VB.Move(SG, { db = function() return VoidBarsCharDB end, key = "sigil", scale = {
                    get = function() return tonumber(VoidBarsCharDB.sigilScale) or 1.7 end,
                    set = function(s) VoidBarsCharDB.sigilScale = s end, min = 0.6, max = 2.5 } })
                -- (grab it anywhere: the middle and the small icons too; a click still uses the item, the user 12-24)
                if VB.MoveHandle then
                    VB.MoveHandle(SG, SGB)
                    for _, s in ipairs(SG.sats) do VB.MoveHandle(SG, s) end
                end
            end
        end
        local rows = self:SigilRows()
        local by = {}
        for _, x in ipairs(rows) do by[x.kind] = by[x.kind] or {}; table.insert(by[x.kind], x) end
        local kinds = {}
        for _, k in ipairs(KINDS) do if by[k] then kinds[#kinds + 1] = k end end
        -- the ring: one small icon per kind, on an arc around the middle
        local total, ready, worst = #rows, 0, "up"
        local RANK = { clash = 6, missing = 5, part = 4, soon = 3, covered = 2, up = 1 }
        for i, s in ipairs(SG.sats) do
            local k = kinds[i]
            if k then
                local st, n = kindState(by[k])
                ready = ready + n
                if RANK[st] > RANK[worst] then worst = st end
                local c = SCOL[st]
                local ang = (i - 1) / #kinds * math.pi * 2 + math.pi / 2
                s:ClearAllPoints()
                local rad = #kinds > 6 and 37 or 33   -- (more room when there are many)
                s:SetPoint("CENTER", SG.halo, "CENTER", math.cos(ang) * rad, math.sin(ang) * rad)
                s.ring:SetColorTexture(c[1], c[2], c[3], (st == "missing" or st == "covered") and 0.55 or 0.95)
                s.icon:SetTexture(iconOf(by[k][1].e))
                s.icon:SetDesaturated(st == "missing" or st == "covered")
                s.icon:SetVertexColor(st == "covered" and 0.6 or 1, st == "covered" and 0.7 or 1, 1)
                s.n:SetText((#by[k] > 1 and n < #by[k]) and (n .. "/" .. #by[k]) or "")
                s.n:SetTextColor(c[1], c[2], c[3])
                s.kind, s.rows = k, by[k]
                s:Show()
            else
                s.kind, s.rows = nil, nil
                s:Hide()
            end
        end
        -- the middle: the next thing to do (in a fight: what a click will really use, it can't change until the fight ends)
        local nx, why = self:SigilNext(rows)
        -- a new round: everything was set and now something is due; skips from the last round come back with it
        if not InCombatLockdown() then
            local sk = R.SkipDB()
            if not nx then sk.wasSet = true
            elseif sk.wasSet then
                sk.wasSet = false
                sk.round = (sk.round or 0) + 1
                if next(sk.keys) then wipe(sk.keys); R.dirty = true; return self:SigilRender() end
            end
        end
        local coatOff = InCombatLockdown() and SGB.vbCoatOff
        if not InCombatLockdown() then SGB.vbCoatOff = nil end
        if InCombatLockdown() and SGB.vbFight then
            -- (the hand that needs one now; a hand already done this fight is skipped; "missing" = the pulse, the flash the
            -- user asked for 12-25)
            nx, SGB.vbFightHand = nil, nil
            for _, hand in ipairs({ 16, 17 }) do
                local e = SGB.vbFight[hand]
                if e and not nx and not SGB.vbFight.used[hand] and self.kindOn and not self.kindOn(hand, kindOf(e)) then
                    for _, x in ipairs(rows) do if EntryKey(x.e) == EntryKey(e) then nx = x end end
                    nx = nx or { e = e }
                    SGB.vbFightHand = hand
                end
            end
            if nx then why = "missing" end
        elseif InCombatLockdown() and SGB.vbKey then
            local armed = SGB.vbNext
            nx = nil
            for _, x in ipairs(rows) do if armed and EntryKey(x.e) == SGB.vbNextKey then nx = x end end
            if nx then why = (nx.on and not (nx.st == "use")) and "soon" or "missing" end
        end
        local c = SCOL[worst]
        SG.ring:SetColorTexture(c[1], c[2], c[3], 1)
        if nx and why == "missing" and not SG.pulse:IsPlaying() then SG.pulse:Play() elseif not (nx and why == "missing") and SG.pulse:IsPlaying() then SG.pulse:Stop(); SG.ring:SetAlpha(1) end
        local skip
        for _, x in ipairs(rows) do if x.st == "covered" and not skip then skip = nameOf(x.e) end end
        local line, lc
        if total == 0 then
            line, lc = "Drop elixirs, food or poisons here", { 0.8, 0.8, 0.8 }
        elseif nx and nx.kind == "given" then
            -- a buff from someone: who a click asks (your own class's: you cast it)
            local who = nx.e.castSelf and "click to cast" or ("click to ask " .. R.FirstName(nx.to))
            if why == "missing" then line, lc = nx.g.short .. ": " .. who, GOLD
            else line, lc = nx.g.short .. ": " .. R.TimeText(nx.left or 0) .. " left, " .. who, { 1, 0.82, 0.3 } end
        elseif nx and nx.e.weaponItem and (C_Item.GetItemCount(nx.e.id, false, true) or 0) == 0 and R.CanMake(nx.e.id) > 0 then
            -- out of it, but you can make it: open Poisons, then make, then coat
            local m = R.CanMake(nx.e.id)
            if R.PoisonsOpen() then line, lc = ("Click: make %d %s"):format(m, nameOf(nx.e)), GOLD
            else line, lc = "Out of " .. nameOf(nx.e) .. ": click to open Poisons", { 1, 0.82, 0.3 } end
        elseif nx and why == "missing" then
            local n = nameOf(nx.e)
            local fh = InCombatLockdown() and SGB.vbFight and SGB.vbFightHand
            local hand = nx.e.weaponItem and HAND[fh or self:SigilHand(nx.e)]
            line, lc = ((nx.e.weaponItem or nx.e.weaponSpell) and "Coat: " or "Use: ") .. n .. (hand and (" (" .. hand:lower() .. ")") or ""), GOLD
            if fh then line = line .. (fh == 16 and " - left-click" or " - right-click") end
        elseif nx then
            line, lc = nameOf(nx.e) .. ": " .. R.TimeText(nx.left) .. " left", { 1, 0.82, 0.3 }
        else
            line, lc = "All set", { 0.55, 0.9, 0.55 }
        end
        if skip then line = line .. "\n|cff9fb8ffSkip: " .. skip .. "|r" end
        if coatOff and not nx then line, lc = "Coatings: after the fight", { 0.7, 0.7, 0.75 } end
        -- asks you got (share asks on) and, for a buffer, who lacks your buffs
        local ask = self:AsksNow()[1]
        if ask then line = "|cff66ddff" .. R.FirstName(ask.who) .. " needs " .. ask.g.short .. "|r\n" .. line end
        local miss = self:MissingMine()
        if miss and miss[1] then
            local m = miss[1]
            line = line .. "\n|cff66ddffNo " .. m.g.short .. ": " .. m.who[1] .. (#m.who > 1 and (" +" .. (#m.who - 1)) or "") .. "|r"
        end
        SG.line:SetText(line); SG.line:SetTextColor(lc[1], lc[2], lc[3])
        SG.count:SetText(total > 0 and (ready .. " of " .. total .. " ready") or "")
        SG.count:SetTextColor(0.62, 0.72, 0.82)   -- (the Void details grey-blue, not purple)
        if nx then
            SGB.icon:SetTexture(iconOf(nx.e)); SGB.icon:SetDesaturated(false)
            SGB.tm:SetText(why == "soon" and nx.left and R.TimeText(nx.left) or "")
            SGB.tm:SetTextColor(1, 0.82, 0.3)
        else
            SGB.icon:SetTexture(total > 0 and "Interface\\RaidFrame\\ReadyCheck-Ready" or "Interface\\PaperDollInfoFrame\\UI-GearManager-ItemIntoBag")
            SGB.tm:SetText("")
        end
        -- what a click does (only out of a fight: the game forbids changing it in one)
        if not InCombatLockdown() then
            local e = nx and nx.e
            -- (out of a poison you can make: the click opens Poisons, then makes it; Make runs in PostClick, inside your click)
            local makeId = e and e.weaponItem and (C_Item.GetItemCount(e.id, false, true) or 0) == 0 and R.CanMake(e.id) > 0 and e.id or nil
            local open = makeId and R.PoisonsOpen()
            local key = e and (EntryKey(e) .. ":" .. tostring(e.use or "") .. ":" .. (e.weaponItem and (self:SigilHand(e) or 16) or "") .. (e.castSelf and ":self" or "")
                .. (makeId and (open and ":make" or ":open") or "")) or "none"
            if SGB.vbKey ~= key then
                SGB.vbKey = key
                for _, at in ipairs({ "type", "item", "spell", "target-slot", "unit" }) do SGB:SetAttribute(at, nil) end
                SGB.vbMake = open and makeId or nil
                if makeId then
                    if not open then SGB:SetAttribute("type", "spell"); SGB:SetAttribute("spell", "Poisons") end
                elseif e and e.kind == "item" then
                    SGB:SetAttribute("type", "item"); SGB:SetAttribute("item", "item:" .. e.id)
                    if e.weaponItem then SGB:SetAttribute("target-slot", self:SigilHand(e) or 16) end
                elseif e and e.kind == "buff" and e.use then
                    SGB:SetAttribute("type", "item"); SGB:SetAttribute("item", "item:" .. e.use)
                elseif e and e.kind == "spell" then
                    SGB:SetAttribute("type", "spell"); SGB:SetAttribute("spell", e.id)
                elseif e and e.kind == "given" and e.castSelf then   -- (your own class's buff: cast it)
                    SGB:SetAttribute("type", "spell"); SGB:SetAttribute("spell", GIVEN_BY[e.id].names[1])
                    SGB:SetAttribute("unit", "player")   -- (on you, not on a friend you target, Sol 12-24)
                end
                SGB.vbNext = e
                SGB.vbNextKey = e and EntryKey(e) or nil   -- (entries are made anew: a fight matches by key, Sol 12-24)
            end
        end
    end
    -- which hand a coating goes on: the one it was last on and isn't now, else the main hand
    -- a fight's coatings, one per hand ([16] main, [17] off): a bare hand's coating first (a poison before a stone);
    -- a coated hand gets its poison, ready for a mid-fight runout; else your pick. Not: an item you're out of, or one
    -- the game said "not in combat" for (VoidBarsDB.coatNoCombat, learned)
    function R:FightCoats()
        local plan, list = {}, {}
        -- (only what counts here and isn't skipped this round, like the sigil's own list: a raid-only poison stays out of a
        -- dungeon fight)
        local place = R.Place()
        for _, b in ipairs(allEntries()) do
            local e = b.entry
            if e.weaponItem and not e.temp and self:Fits(e, place) and not self:Skipped(e) then list[#list + 1] = e end
        end
        local noC = VoidBarsDB and VoidBarsDB.coatNoCombat or {}
        local function usable(e) return (C_Item.GetItemCount(e.id, false, true) or 0) > 0 and not noC[e.id] end
        local bare = self:BareHands(list)
        local ench = self.ench or {}
        for _, slot in ipairs({ 16, 17 }) do
            if R.HasWeapon(slot) then
                local best
                for _, e in ipairs(list) do
                    if bare[EntryKey(e)] == slot and usable(e) and (not best or (kindOf(e) == "poison" and kindOf(best) ~= "poison")) then best = e end
                end
                if not best then
                    for _, e in ipairs(list) do
                        local r = recs()[EntryKey(e)]
                        if not best and kindOf(e) == "poison" and usable(e) and r and r.slots and r.slots[slot] and ench[slot] and ench[slot][r.slots[slot]] then best = e end
                    end
                end
                if not best then
                    local pid = prefDB()["poison:" .. slot]
                    for _, e in ipairs(list) do if not best and e.id == pid and usable(e) then best = e end end
                end
                -- (both hands bare, one poison carried: the same one for this hand too; Astra 12-25)
                if not best and self.kindOn and not self.kindOn(slot, "poison") then
                    for _, e in ipairs(list) do if not best and kindOf(e) == "poison" and usable(e) then best = e end end
                end
                plan[slot] = best
            end
        end
        return plan
    end
    function R:SigilHand(e)
        -- (the bare hand this coating claims first, the user 12-24: two weapons, two stones; never a hand another
        -- coating is on)
        local bare = self.bare and self.bare[EntryKey(e)]
        if bare then return bare end
        local r = recs()[EntryKey(e)]
        local ench = self.ench or {}
        if r and r.slots then
            -- (on both: the hand whose coating runs out first, Sol 12-24)
            local low, lowSlot
            for slot, id in pairs(r.slots) do
                local left = ench[slot] and ench[slot][id]
                if left and (not low or left < low) then low, lowSlot = left, slot end
            end
            if lowSlot then return lowSlot end
        end
        -- (a hand without this kind of coating: a stone and a poison share a weapon)
        local k = kindOf(e)
        if self.kindOn then
            if not self.kindOn(16, k) then return 16 end
            if R.HasWeapon(17) and not self.kindOn(17, k) then return 17 end
            return 16
        end
        if not (ench[16] and next(ench[16])) then return 16 end
        if not (ench[17] and next(ench[17])) and R.HasWeapon(17) then return 17 end
        return 16
    end

    function R:HookButton(b, bar)
        b:RegisterForDrag("LeftButton")
        b:SetScript("OnDragStart", function(self)
            if InCombatLockdown() or GetCursorInfo() or not (self.entry and self.entry.kind == "drop") then return end
            GameTooltip:Hide()
            bar.vbMoving = true
            bar:StartMoving()
        end)
        b:SetScript("OnDragStop", function() VB:RunOutOfCombat("drag-reminder", FinishMove) end)
    end

    local rev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "WEAPON_ENCHANT_CHANGED", "PLAYER_ALIVE", "UI_ERROR_MESSAGE",
        "PLAYER_UNGHOST", "GROUP_ROSTER_UPDATE", "GROUP_LEFT", "CHAT_MSG_ADDON", "ZONE_CHANGED_NEW_AREA", "TRADE_SKILL_SHOW",
        "TRADE_SKILL_LIST_UPDATE", "TRADE_SKILL_CLOSE" }) do
        pcall(rev.RegisterEvent, rev, e)
    end
    if rev.RegisterUnitEvent then
        rev:RegisterUnitEvent("UNIT_AURA", "player")
        rev:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
        rev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
    end
    rev:SetScript("OnEvent", function(self, event, a1, a2, spellID, a4)
        if VB.partRunning and VB.partRunning.bars == false then self:UnregisterAllEvents() return end   -- (voidbars#1)
        if event == "CHAT_MSG_ADDON" then R:OnAddonMsg(a1, a2, a4) return end
        if event == "TRADE_SKILL_SHOW" then R.tradeOpen = true end
        if event == "TRADE_SKILL_CLOSE" then R.tradeOpen = false end
        if event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE" then R:LearnRecipes() end
        if event == "GROUP_LEFT" then R.peers, R.asks = {}, {} end
        if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then R.missingAt = nil; R:Hello() end
        if event == "PLAYER_REGEN_ENABLED" then
            -- the fight is over: the fight's coatings come off the button, everything as before
            local sb = R.SGB
            if sb and sb.vbFight then
                for _, at in ipairs({ "type1", "item1", "target-slot1", "item2", "target-slot2", "vb-fight" }) do sb:SetAttribute(at, nil) end
                sb:SetAttribute("type2", "vbnoop")
                sb.vbFight, sb.vbFightHand, sb.vbKey = nil, nil, nil
                R.dirty = true
            end
        end
        if event == "UI_ERROR_MESSAGE" then
            -- learned: the game said no to a coating mid-fight -> that item waits for the fight's end from now on
            local msg = a2
            -- (only an error right at the click, and only after it happened twice: a mount or a bite tried in the same
            -- moment could say "in combat" too; Astra 12-25)
            if InCombatLockdown() and R.lastCoat and GetTime() - R.lastCoat.t < 0.5 and type(msg) == "string" and not IsSecret(msg)
                and ((ERR_NOT_IN_COMBAT and msg == ERR_NOT_IN_COMBAT) or msg:lower():find("in combat", 1, true)) then
                VoidBarsDB = VoidBarsDB or {}
                VoidBarsDB.coatNoCombatSeen = VoidBarsDB.coatNoCombatSeen or {}
                local id = R.lastCoat.id
                VoidBarsDB.coatNoCombatSeen[id] = (VoidBarsDB.coatNoCombatSeen[id] or 0) + 1
                if VoidBarsDB.coatNoCombatSeen[id] >= 2 then
                    VoidBarsDB.coatNoCombat = VoidBarsDB.coatNoCombat or {}
                    VoidBarsDB.coatNoCombat[id] = true
                end
                R.lastCoat = nil
            end
            return
        end
        if event == "PLAYER_REGEN_DISABLED" then
            -- coatings CAN go on mid-fight on Forever (the user 12-25; it was "nobody coats mid-pull" before). A coating can't
            -- follow its hand once the fight locks the button, so: left click = main hand, right click = off hand, once
            -- each (the secure snippet above). Nothing to arm (or only "not in combat" items): the old way, off till the end
            local sb = R.SGB
            if sb and not InCombatLockdown() then
                local plan = R:FightCoats()
                if plan[16] or plan[17] then
                    sb.vbFight = { [16] = plan[16], [17] = plan[17], used = {} }
                    sb:SetAttribute("vb-fight", true)
                    if plan[16] then sb:SetAttribute("type1", "item"); sb:SetAttribute("item1", "item:" .. plan[16].id); sb:SetAttribute("target-slot1", 16) end
                    if plan[17] then sb:SetAttribute("type2", "item"); sb:SetAttribute("item2", "item:" .. plan[17].id); sb:SetAttribute("target-slot2", 17) end
                    -- (the armed coating itself comes off: every other button and modifier would fall back to it and could coat a
                    -- hand twice; the two hand clicks above are the only coatings in a fight. Astra 12-25, two passes)
                    if sb.vbNext and sb.vbNext.weaponItem then
                        for _, at in ipairs({ "type", "item", "target-slot" }) do sb:SetAttribute(at, nil) end
                        sb.vbKey, sb.vbNext, sb.vbNextKey = "fight", nil, nil
                    end
                elseif sb.vbNext and sb.vbNext.weaponItem then
                    for _, at in ipairs({ "type", "item", "target-slot" }) do sb:SetAttribute(at, nil) end
                    sb.vbKey, sb.vbNext, sb.vbNextKey, sb.vbCoatOff = "fight", nil, nil, true
                end
            end
            -- the lockdown normally starts right after this event; if it's already on, the drop waits for the fight's end
            VB:RunOutOfCombat("drag-reminder", FinishMove)
            return
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            -- used from a bag or another bar: the one button here that casts this spell
            if not spellID or IsSecret(spellID) then return end
            local hit, n = nil, 0
            for _, b in ipairs(allEntries()) do
                local _, sid = ownSpell(b.entry)
                if sid == spellID then hit, n = b.entry, n + 1 end
            end
            local p = R.pending
            if n == 1 and not (p and p.key == EntryKey(hit) and GetTime() - p.t < 12) then R:Used(hit, true) end
            if n == 0 then return end
        end
        R.dirty = true
    end)
    -- once a second: count down; buffs are read again only when something changed (and every 10 s, to be safe)
    local n = 0
    local tick
    tick = C_Timer.NewTicker(1, function()
        -- the Action bars part off: no sigil, no reminder, nothing ticking (GitHub voidbars#1, 12-29: a player running only
        -- the rotation key got the sigil on screen; this file builds it at load, before the parts are known)
        if VB.partRunning and VB.partRunning.bars == false then
            if tick then tick:Cancel() end
            return
        end
        local list, bar = shown()
        -- an empty bar still watches for a used scroll or elixir (its button comes here, 12-24)
        if #list == 0 then
            if R.dirty then R.dirty = false; R:Refresh() end   -- (keeps the buff list fresh for the next used item, Sol 12-24)
            R:SigilRender()
            return
        end
        -- (the sigil shows the bar's list while the bar itself is hidden)
        if not bar:IsVisible() and not R.SigilOn() then R:SigilRender() return end
        n = n + 1
        if R.dirty or R.pending or n % 10 == 0 then
            R.dirty = false
            R:Refresh()
        else
            local onBar = {}
            for _, b in ipairs(list) do
                onBar[EntryKey(b.entry)] = true
                R:Update(b.entry, nil, nil)   -- time running out
                VB:PaintReminder(b)
            end
            for _, w in ipairs(allEntries()) do   -- (past the bar's 12: the sigil's)
                if not onBar[EntryKey(w.entry)] then R:Update(w.entry, nil, nil) end
            end
            R:Chip(bar, list)
        end
        R:SigilRender()
    end)
end

----------------------------------------------------------------------
-- Bars
----------------------------------------------------------------------
local SMART_DEFS = {
    -- side: which side of the combat block the bar lives on (the Naga preset's spots);
    -- cfg.side overrides it once the bar is dragged in move mode
    { key = "consumables", label = "Consumables", kind = "smart", collect = "CollectConsumables", y = 305, side = "left" },
    { key = "travel",      label = "Travel",      kind = "smart", collect = "CollectTravel",      y = 350, curated = true, side = "right" },
    { key = "professions", label = "Professions", kind = "smart", collect = "CollectProfessions", y = 395, curated = true, side = "left" },
    -- near: a bar's first spot, when it arrives after the layout was set, is next to that bar
    { key = "pets",        label = "Pets",        kind = "smart", collect = "CollectPets",        y = 305, side = "right",
      near = { key = "travel", above = true } },
    { key = "random",      label = "Random",      kind = "smart", collect = "CollectRandom",      y = 305, curated = true, side = "right",
      near = { key = "travel" } },
    -- the user, 2026-11-19: "a pvp bar that can hold anything"; gear on it swaps (VB.PvPEntry); then "as big as my
    -- 1-7 and under the aoe mode button": one row of 7 at the 1-7 keys' size, under VoidSequencer's switch
    { key = "pvp",         label = "PvP",         kind = "smart", collect = "CollectPvP",         y = 305, curated = true, side = "right",
      near = { key = "random" }, underToggle = true, max = 7 },
    -- what you must keep up, with its time left (VB.Reminder); freePlace: stays exactly where you drop it
    { key = "reminder",    label = "Reminder",    kind = "smart", collect = "CollectReminder",    y = 350, curated = true, side = "right",
      near = { key = "travel", above = true }, reminder = true, freePlace = true },
}

function VB:CreateSmartBars()
    for _, def in ipairs(SMART_DEFS) do
        local bar = CreateFrame("Frame", "VoidBars_" .. def.key, UIParent, "SecureHandlerStateTemplate")
        bar.def = def
        bar.buttons = {}
        bar:SetSize(1, 1)
        bar:SetMovable(true)
        bar:SetClampedToScreen(true)
        bar:Hide()
        for i = 1, MAX_BUTTONS do
            bar.buttons[i] = CreateSmartButton(bar, i)
            bar.buttons[i]:Hide()
        end
        local cfg = self:BarConfig(def.key)
        if cfg.enabled == nil then cfg.enabled = true end
        self.bars[#self.bars + 1] = bar
        self.bars[def.key] = bar
        self.smartBars[#self.smartBars + 1] = bar
    end
end

-- Is this smart bar on the left half of the screen? Such a bar keeps its RIGHT edge
-- fixed and grows leftward (toward the screen edge, away from the center bars).
-- The side is stored, not read off the position: a layout pass that ran before the
-- combat block had its size once snapped Travel onto the block, after which its
-- position said "left" and it jumped sides (2026-10-25).
function VB:SmartBarOnLeft(bar)
    local cfg = self:BarConfig(bar.def.key)
    local side = cfg.side or bar.def.side
    if side then return side == "left" end
    local w = bar:GetWidth() or 1
    return cfg.x ~= nil and (cfg.x + w / 2) < UIParent:GetWidth() / 2
end

-- Lay out the visible buttons in a grid; size/columns/spacing per bar.
-- Everything lines up on the middle and stretches outward (the user, 2026-10-25): a
-- smart bar in the lower part of the screen puts its INNER edge GROUP_GAP from the
-- combat block (bar1 + bar2) -- right edge for a bar left of center, left edge for a
-- bar right of center -- so side bars stay even however many buttons they hold.
function VB:SnapToBlock(bar, cfg, onLeft)
    if not (cfg.x and cfg.y) or cfg.y > UIParent:GetHeight() * 0.45 then return end
    local x0, x1
    for _, key in ipairs({ "bar1", "bar2" }) do
        local b, c = self.bars[key], self:BarConfig(key)
        -- width 1 = not laid out yet: no block to line up on this pass
        if b and c.enabled and c.x and (b:GetWidth() or 0) > 1 then
            x0 = math.min(x0 or c.x, c.x)
            x1 = math.max(x1 or 0, c.x + (b:GetWidth() or 0))
        end
    end
    if not x0 then return end
    local gap = self.GROUP_GAP or 14
    cfg.x = onLeft and (x0 - gap - bar:GetWidth()) or (x1 + gap)
end

-- A smart bar never sits on top of one of the 8 action bars in the same rows: push it
-- outward (left-half bars to the left, others to the right), i.e. middle out.
function VB:NudgeOffBars(bar, cfg, onLeft)
    if not (cfg.x and cfg.y) then return end
    local w, h = bar:GetWidth(), bar:GetHeight()
    local gap = VB.GROUP_GAP or 14   -- same space the Naga preset leaves between groups
    for _, other in ipairs(self.bars) do
        -- regular action bars only: pet / stance / marker bars come and go (pet out,
        -- stealth), which would make this bar jump
        if other ~= bar and not other.def.kind then
            local oc = self:BarConfig(other.def.key)
            local ow, oh = other:GetWidth() or 0, other:GetHeight() or 0
            if oc.enabled and oc.x and oc.y and ow > 1 then   -- 1 = not laid out yet
                -- y is each bar's TOP edge (TOPLEFT anchors)
                local rowsOverlap = cfg.y - h < oc.y and oc.y - oh < cfg.y
                -- closer than the gap counts as overlapping
                local colsOverlap = cfg.x < oc.x + ow + gap and oc.x - gap < cfg.x + w
                if rowsOverlap and colsOverlap then
                    cfg.x = onLeft and (oc.x - gap - w) or (oc.x + ow + gap)
                end
            end
        end
    end
end

-- The PvP bar's own spot: the 1-7 keys' (bar1) button size and spacing, one row, centered under VoidSequencer's
-- ST/AoE switch in the space between it and bar1 (the user's layout: 57 px there, a 45 px row fits). No switch
-- shown (no VoidSequencer, a healer spec): right above bar1. Dragged in move mode -> cfg.free: yours from then on.
function VB:PlaceUnderToggle(bar, cfg)
    local b1, c1 = self.bars.bar1, self:BarConfig("bar1")
    if not (b1 and c1 and c1.enabled and c1.x and c1.y and (b1:GetWidth() or 0) > 1) then return false end
    local gap = c1.spacing or 4
    local h, w = bar:GetHeight(), bar:GetWidth()
    local bottom = c1.y + gap
    local cx = c1.x + b1:GetWidth() / 2
    local tog = _G.VoidSeqToggle
    -- cfg.noFollow (set the first time you move the switch, 12-18): the row stays right above bar1 wherever the
    -- switch goes; it still slides past the switch if the switch sits in its way
    local follow = tog and not cfg.noFollow
    -- on its own it keeps the gap the other groups have (the user, 12-18: "move up just a hair for space")
    if cfg.noFollow then bottom = c1.y + (self.GROUP_GAP or 14) end
    local tb, tl, tr = follow and tog:IsShown() and tog:GetBottom(), follow and tog:GetLeft(), follow and tog:GetRight()
    if tb and tl and tr and tb > c1.y then
        local room = tb - c1.y
        if room >= h then bottom = c1.y + (room - h) / 2 end   -- centered between bar1 and the switch
        cx = (tl + tr) / 2
    end
    local x, top = cx - w / 2, bottom + h
    -- another bar already sits there (a rogue's stance bar, a pet bar: seen on the user's rogue 2026-11-20, the
    -- "+" lay on the Stealth bar's end): slide right past it, never on top of it
    -- (the switch itself too: with too little room under it the row would reach up into it; Sol)
    local sgap = self.GROUP_GAP or 14
    local others = {}
    for _, o in ipairs(self.bars) do others[#others + 1] = o end
    if tog then others[#others + 1] = tog end
    for _ = 1, #others + 1 do   -- each pass moves past at least one frame, so this always ends clear (Sol)
        local moved = false
        for _, o in ipairs(others) do
            if o ~= bar and o ~= b1 and o:IsVisible() then
                local l, r, t, bo = o:GetLeft(), o:GetRight(), o:GetTop(), o:GetBottom()
                if type(l) == "number" and type(r) == "number" and type(t) == "number" and type(bo) == "number"
                    and (r - l) > 1
                    and top > bo and top - h < t                        -- rows overlap
                    and x < r + gap and l - gap < x + w then             -- columns overlap (or touch)
                    x, moved = r + sgap, true
                end
            end
        end
        if not moved then break end
    end
    cfg.x, cfg.y = x, top
    return true
end

-- The Reminder bar's spot until you drag it: right of the 1-7 keys, one row above the Travel bar, so it's level with the
-- Consumables bar on the left (the user, 2026-12-18: "over on the right hand side, equal to where the food and pot bar
-- is"). Something already there (the Pets bar): the row above that.
function VB:PlaceReminderHome(bar, cfg)
    local gap, h = self.GROUP_GAP or 14, bar:GetHeight()
    local below
    for _, key in ipairs({ "travel", "bar1" }) do
        local b, c = self.bars[key], self:BarConfig(key)
        if not below and b and c.enabled ~= false and c.x and c.y and (b:GetWidth() or 0) > 1 then below = c end
    end
    if not below then return end
    cfg.y = below.y + gap + h
    self:SnapToBlock(bar, cfg, false)
    for _ = 1, #self.bars do
        local up
        for _, o in ipairs(self.bars) do
            if o ~= bar and o:IsVisible() and (o:GetWidth() or 0) > 1 then
                local l, r, t, b = o:GetLeft(), o:GetRight(), o:GetTop(), o:GetBottom()
                if type(l) == "number" and type(r) == "number" and type(t) == "number" and type(b) == "number"
                    and cfg.x < r and l < cfg.x + bar:GetWidth() and cfg.y - h < t and b < cfg.y then
                    up = math.max(up or 0, t + gap + h)
                end
            end
        end
        if not up or up <= cfg.y then break end
        cfg.y = up
    end
end

function VB:LayoutSmartBar(bar)
    local cfg = self:BarConfig(bar.def.key)
    -- the PvP bar takes the 1-7 keys' size once (the sliders still change it after)
    if bar.def.underToggle and not cfg.likeBar1 then
        local c1 = self:BarConfig("bar1")
        if c1 and c1.size then
            cfg.likeBar1 = true
            cfg.size, cfg.spacing, cfg.cols = c1.size, c1.spacing or 4, bar.def.max or 7
        end
    end
    -- once: the Reminder bar's first build sat on the left; its home is on the right now (12-18)
    if bar.def.freePlace and not cfg.homeRight then cfg.homeRight, cfg.free, cfg.side = true, nil, nil end
    local size = cfg.size or 36
    local cols = math.max(1, cfg.cols or 12)
    local spacing = cfg.spacing or 3
    local shown = bar.shownCount or 0
    for i, b in ipairs(bar.buttons) do
        b:ApplySize(size)
        b:ClearAllPoints()
        if i <= shown then
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            b:SetPoint("TOPLEFT", bar, "TOPLEFT", col * (size + spacing), -row * (size + spacing))
            b:Show()
        else
            b:Hide()
        end
    end
    local usedCols = math.min(cols, math.max(shown, 1))
    local rows = math.max(1, math.ceil(shown / cols))
    local onLeft = self:SmartBarOnLeft(bar)
    -- Width at the last layout is SAVED: after a reload every bar starts 1 wide, so the
    -- frame can't tell where a left-half bar's right edge was (seen 2026-10-25: the
    -- dungeon's one-square bar came back full width growing into the combat block).
    local oldW = cfg.w or bar:GetWidth() or 1
    bar:SetSize(usedCols * (size + spacing) - spacing, rows * (size + spacing) - spacing)
    -- left-half bar: keep its right edge where it was (1 = never laid out yet)
    if onLeft and cfg.x and oldW > 1 then cfg.x = cfg.x + oldW - bar:GetWidth() end
    cfg.w = bar:GetWidth()
    -- once: a left-half bar laid out before the "+" moved to its left end had grown one
    -- square to the RIGHT (into the combat block) -- shift it back by that square
    -- (only for a bar that already had a position: the side is now known before the
    -- first layout, so a brand-new bar reached here with no x -- 2026-10-25 error)
    if onLeft and bar.def.curated and not cfg.dropShift then
        cfg.dropShift = true
        if cfg.x then cfg.x = cfg.x - (size + spacing) end
    end
    if self.Outline then self:Outline(bar) end
    -- once: a Pets bar placed before it had a neighbour landed at the fixed y, far above
    -- Travel (the user's hunter, 2026-10-30); one never moved goes next to Travel
    if bar.def.key == "pets" and not cfg.nearV2 then
        cfg.nearV2 = true
        if cfg.y == bar.def.y then cfg.x = nil end
    end
    if not cfg.x then
        local near = bar.def.near
        local nc, nb = near and self:BarConfig(near.key), near and self.bars[near.key]
        if nc and nc.x and nc.y and nb and (nb:GetWidth() or 0) > 1 then
            local gap = self.GROUP_GAP or 14
            cfg.x = nc.x
            cfg.y = near.above and (nc.y + gap + bar:GetHeight()) or (nc.y - nb:GetHeight() - gap)
        else
            cfg.x = (UIParent:GetWidth() - bar:GetWidth()) / 2
            cfg.y = bar.def.y or 305   -- above the usual bottom-center bars; move it in move mode
        end
    end
    local placed = bar.def.underToggle and not cfg.free and self:PlaceUnderToggle(bar, cfg)
    if bar.def.underToggle then bar.vbUnderToggle = placed or nil end
    if bar.def.freePlace then
        if not cfg.free then self:PlaceReminderHome(bar, cfg) end
    elseif not placed then
        self:SnapToBlock(bar, cfg, onLeft)
        self:NudgeOffBars(bar, cfg, onLeft)
    end
    bar:ClearAllPoints()
    bar:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cfg.x, cfg.y)
    -- the get-off button moves beside the PvP bar while it fills the row above the 1-7 keys (Bars.lua)
    if bar.def.underToggle and self.PlaceVehicleExit then self:PlaceVehicleExit() end
    -- hidden in pet battles and vehicles (Bars.lua VEHICLES)
    -- (the Reminder bar hides while the sigil shows its list, 12-24)
    local sigil = bar.def.reminder and VB.Reminder and VB.Reminder.SigilOn and VB.Reminder.SigilOn()
    RegisterStateDriver(bar, "visibility", (cfg.enabled and not sigil and (shown > 0 or VB.unlocked))
        and ("[petbattle][vehicleui][overridebar] hide; " .. VB:ShowRule(cfg)) or "hide")
end

local pendingRetry = false
function VB:RebuildSmartBars()
    if InCombatLockdown() then
        self:RunOutOfCombat("smartrebuild", function() self:RebuildSmartBars() end)
        return
    end
    local seedWaiting = (self.SeedTravelList and self:SeedTravelList()) or false
    seedWaiting = (self.SeedProfessionList and self:SeedProfessionList()) or seedWaiting
    for _, bar in ipairs(self.smartBars) do
        local list, pending = self[bar.def.collect](self)
        -- bars you add to (Travel, Professions) get a "+" square to drop things on: at the
        -- outer end -- the LEFT for a bar on the left half of the screen, so it never
        -- grows into the combat block beside it (Professions, 2026-10-25)
        -- No "+" while the bar is hidden in a dungeon / raid (its list is empty there;
        -- a lone "+" kept the bar on screen, seen 2026-10-25 in Den of Nalorakk).
        local max = bar.def.max or MAX_BUTTONS   -- the PvP bar: one row of 7, like the 1-7 keys
        if bar.def.curated and #list < max and not HiddenInInstance(bar.def.key) then
            table.insert(list, self:SmartBarOnLeft(bar) and 1 or #list + 1, { kind = "drop" })
        end
        bar.shownCount = math.min(#list, max)
        for i, b in ipairs(bar.buttons) do
            b:Assign(list[i])
        end
        self:LayoutSmartBar(bar)
        if (pending or seedWaiting) and not pendingRetry then
            -- some items weren't loaded yet; try again shortly
            pendingRetry = true
            C_Timer.After(2, function() pendingRetry = false; self:RebuildSmartBars() end)
        end
    end
    self:UnstackPvpBar()
end

-- A placed (cfg.free) PvP bar lying on top of another bar goes back to its own spot above the 1-7 keys, no longer
-- following the switch. (12-18: an early version of the "switch moves alone" change marked it free when you moved the
-- switch, and the side-bar snapping then dropped it onto the consumables row.) Frame rects, after every bar is laid out.
function VB:UnstackPvpBar()
    local bar = self.bars and self.bars.pvp
    local cfg = bar and self:BarConfig("pvp")
    if not (cfg and cfg.free and bar:IsVisible() and (bar.shownCount or 0) > 0) then return end
    local l, r, t, b = bar:GetLeft(), bar:GetRight(), bar:GetTop(), bar:GetBottom()
    if type(l) ~= "number" or type(t) ~= "number" or type(r) ~= "number" or type(b) ~= "number" then return end
    for _, o in ipairs(self.bars) do
        if o ~= bar and o:IsVisible() then
            local ol, or_, ot, ob = o:GetLeft(), o:GetRight(), o:GetTop(), o:GetBottom()
            if type(ol) == "number" and type(or_) == "number" and type(ot) == "number" and type(ob) == "number"
                and (or_ - ol) > 1 and l < or_ - 2 and ol + 2 < r and b < ot - 2 and ob + 2 < t then
                cfg.free, cfg.noFollow, cfg.side = nil, true, nil
                self:LayoutSmartBar(bar)
                return
            end
        end
    end
end

-- What the shown smart bars hold right now: { [id] = true } for one kind ("spell" / "item").
-- The suggested layout keeps these off the 14 keys (one press, one place).
function VB:SmartBarIDs(kind)
    local out = {}
    for _, bar in ipairs(self.smartBars or {}) do
        local cfg = self:BarConfig(bar.def.key)
        if cfg and cfg.enabled ~= false then
            for i = 1, (bar.shownCount or 0) do
                local e = bar.buttons[i] and bar.buttons[i].entry
                if e and e.kind == kind and e.id and not e.missing then out[e.id] = true end
            end
        end
    end
    return out
end

function VB:UpdateSmartVisuals()
    for _, bar in ipairs(self.smartBars) do
        for i = 1, (bar.shownCount or 0) do bar.buttons[i]:UpdateVisual() end
    end
end

local queued = false
-- the item ids in your bags, sorted: same set = same smart bars (counts are UpdateSmartVisuals' job)
local lastBagSig
local function BagIDsSig()
    local seen, ids = {}, {}
    local C = C_Container
    for bag = 0, (NUM_TOTAL_EQUIPPED_BAG_SLOTS or NUM_BAG_SLOTS or 4) do
        for slot = 1, (C and C.GetContainerNumSlots(bag) or 0) do
            local id = C.GetContainerItemID(bag, slot)
            if id and not seen[id] then seen[id] = true; ids[#ids + 1] = id end
        end
    end
    table.sort(ids)
    return table.concat(ids, ",")
end

-- the professions you have and their ranks (weapon skills left out): same = same profession bar
local lastProfSig
local function ProfSig()
    local parts = {}
    for _, idx in pairs({ GetProfessions() }) do
        local name, _, rank, max = GetProfessionInfo(idx)
        parts[#parts + 1] = tostring(name) .. rank .. "/" .. max
    end
    table.sort(parts)
    return table.concat(parts, ",")
end

local function QueueRebuild()
    lastBagSig = nil   -- any rebuild for another reason: the next bag change compares afresh
    if queued then return end
    queued = true
    C_Timer.After(0.3, function() queued = false; VB:RebuildSmartBars() end)
end

-- The PvP bar follows VoidSequencer's ST/AoE switch: it's placed at login (maybe after our first layout) and can be
-- dragged (right-click), shown or hidden by spec.
local toggleHooked = false
local function HookToggle()
    local tog = _G.VoidSeqToggle
    if toggleHooked or not tog then return end
    toggleHooked = true
    local function relayout()
        local bar = VB.bars and VB.bars.pvp
        if bar and bar.shownCount then
            VB:RunOutOfCombat("pvpplace", function() VB:LayoutSmartBar(bar) end)
        end
    end
    hooksecurefunc(tog, "SetPoint", relayout)
    -- moving the switch never takes the PvP bar along (the user, 12-18: "i tried to move it and the pvp bar moved"):
    -- the first drag sets cfg.noFollow, and the row keeps its own spot right above the 1-7 keys (PlaceUnderToggle).
    -- (Marking it cfg.free instead let the side-bar snapping push it out onto the consumables row: seen 12-18.)
    tog:HookScript("OnDragStart", function()
        local cfg = VB.bars and VB.bars.pvp and VB:BarConfig("pvp")
        if cfg and not cfg.free then cfg.noFollow = true end
    end)
    tog:HookScript("OnDragStop", relayout)
    tog:HookScript("OnShow", relayout)
    tog:HookScript("OnHide", relayout)
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
    "PLAYER_REGEN_ENABLED", "BAG_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN", "PLAYER_LEVEL_UP",
    "SPELLS_CHANGED", "NEW_MOUNT_ADDED", "TOYS_UPDATED", "MOUNT_JOURNAL_USABILITY_CHANGED",
    "SKILL_LINES_CHANGED", "PET_STABLE_UPDATE", "UPDATE_MACROS" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event)
    if not VB.smartBars[1] then return end
    if event == "PLAYER_ENTERING_WORLD" then HookToggle() end
    if event == "BAG_UPDATE_COOLDOWN" or event == "SPELL_UPDATE_COOLDOWN"
        or event == "MOUNT_JOURNAL_USABILITY_CHANGED" then
        VB:UpdateSmartVisuals()
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- perf pass round 2 (2026-11-25, measured: every fight's end rebuilt every smart bar, ~9 ms): a rebuild asked for
        -- in combat already waits for its end (RunOutOfCombat); the end of a fight itself changes nothing on the bars
        return
    elseif event == "SKILL_LINES_CHANGED" then
        -- weapon skill-ups ("Your skill in Bows has increased") fire this mid-fight: only a profession rank matters here
        local sig = ProfSig()
        if sig ~= lastProfSig then lastProfSig = sig; QueueRebuild() end
    elseif event == "BAG_UPDATE_DELAYED" then
        VB:UpdateSmartVisuals()   -- counts now
        -- membership (out of combat), only when WHICH items you carry changed (perf pass 2026-11-24, measured: every
        -- loot rebuilt every smart bar, 9 ms each; a bigger stack never changes what the bars hold)
        local sig = BagIDsSig()
        if sig ~= lastBagSig then QueueRebuild(); lastBagSig = sig end   -- after: QueueRebuild clears it (Codex Sol)
    else
        QueueRebuild()
    end
end)

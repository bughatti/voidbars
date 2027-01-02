-- Moved in from VoidGear (VoidBars merge stage 5, 2026-12-20): stands down while the old full VoidGear runs or the gear
-- part is off (decided at VoidBars file load, Parts.lua). The global VoidGear table keeps its name (VoidAH, VoidAsk, VoidBags read it).
local _, VB = ...
if VB and VB.partRunning and (VB.oldGear or not VB.partRunning.gear) then return end   -- (no VB table: a test loading this file alone)
----------------------------------------------------------------------
-- VoidGear StatWeights (logic)
-- Per-spec stat priority lookup + user customization.
-- Used by ItemScorer to evaluate gear.
--
-- The preset DATA (per-spec weights) lives in StatWeightsData.lua, which is
-- GENERATED from Blizzard's API (the stats the top Mythic+ players of each spec
-- wear) by voidscout-data/tools/cmd/stat-pull — regenerate after a patch/rework, not on a
-- schedule. Users can still override with /vgear custom or by editing
-- VoidBarsGearCharDB.statWeights.custom.
----------------------------------------------------------------------
VoidGear = VoidGear or {}
local VG = VoidGear

-- `or {}` so load order vs StatWeightsData.lua doesn't matter (whichever
-- loads first creates the table; the other fills in presets / logic).
VG.StatWeights = VG.StatWeights or {}
local SW = VG.StatWeights
SW.presets = SW.presets or {}

----------------------------------------------------------------------
-- Normalize a class+spec into a preset key.
-- Class comes from UnitClass (uppercase, no spaces).
-- Spec comes from GetSpecializationInfo (e.g. "Beast Mastery") — we
-- uppercase + replace spaces with underscores so "Beast Mastery" matches
-- "BEAST_MASTERY".
----------------------------------------------------------------------
local function MakePresetKey(class, specName)
    if not class or class == "" then return nil end
    if not specName or specName == "" then return nil end
    return class .. "_" .. specName:upper():gsub(" ", "_")
end

----------------------------------------------------------------------
-- Get the user's currently active weights (saved per character)
----------------------------------------------------------------------
function SW:GetCurrent()
    VoidBarsGearCharDB = VoidBarsGearCharDB or {}
    VoidBarsGearCharDB.statWeights = VoidBarsGearCharDB.statWeights or {}

    -- WoW Forever: no specs -- per-class leveling weights, before any saved retail preset or
    -- custom set (a Blood DK preset picked in the panel put Haste/Mastery weights on Classic
    -- gear for VoidBags and VoidQuest; Forever audit, 2026-11-09).
    local _, class = UnitClass("player")
    if VG.IS_FOREVER then
        local maxLvl = (GetMaxPlayerLevel and GetMaxPlayerLevel()) or 60
        if (UnitLevel("player") or 0) >= maxLvl then
            -- level 60: the talent tree with the most points picks the class + spec table (SW:ForeverMaxPreset)
            local p = self:ForeverMaxPreset(class)
            if p then return self:HitAdjusted(p) end
        end
        return self.forever[class] or self.forever.WARRIOR
    end

    if VoidBarsGearCharDB.statWeights.custom then
        return VoidBarsGearCharDB.statWeights.custom
    end

    local presetKey = VoidBarsGearCharDB.statWeights.preset
    if presetKey and self.presets[presetKey] then
        return self.presets[presetKey]
    end

    -- Auto-detect by class + spec
    local specIndex = GetSpecialization and GetSpecialization() or 0
    local specName
    if specIndex and specIndex > 0 then
        specName = select(2, GetSpecializationInfo(specIndex))  -- 2nd return = name
    end
    local key = MakePresetKey(class, specName)
    if key and self.presets[key] then
        return self.presets[key]
    end

    -- Role-aware fallback
    local role = specIndex > 0 and (GetSpecializationRole and GetSpecializationRole(specIndex)) or nil
    if role == "TANK" then return self.presets["DEFAULT_TANK"] end
    if role == "HEALER" then return self.presets["DEFAULT_HEALER"] end
    return self.presets["DEFAULT_DPS"]
end

----------------------------------------------------------------------
-- WoW Forever leveling weights (classic stats, no specs). Primary = 1.0.
-- Leveling-oriented: weapon DPS is huge for melee (white hits are most of
-- your damage), Stamina keeps you alive solo, Spirit = less downtime for
-- casters. Armor is per point (a piece has ~50-100), so it's a tiebreaker.
-- Approximate by design -- the goal is "is this drop better", not a sim.
----------------------------------------------------------------------
-- Attack power: Classic-style, 1 strength (or a rogue's agility) is worth about 2 attack
-- power to these classes, so AP weighs about half the primary. Plain "+attack power" raises
-- melee AND ranged attack power, so hunters weigh it like ranged AP (Codex review).
-- Classic "Equip:" stats (EffectValuer:ClassicStat, 2026-11-09), per 1 unit: 1% crit / hit is
-- worth about a dozen points of the main stat to a melee class while leveling; weapon skill a
-- little; defense / avoidance only to the classes that tank; spell crit / hit / mp5 to casters;
-- one school's spell damage (SchoolPower) about half of all-school spell power. WandDPS = a
-- caster's wand (their ranged attack; a staff's melee DPS stays worth nothing to them).
SW.forever = {
    WARRIOR = { label = "Warrior (leveling)", primary = "Strength",
        weights = { Agility = 0.5, Stamina = 0.35, AttackPower = 0.5, DPS = 3.0, Armor = 0.02,
                    CritPct = 12, HastePct = 10, HitPct = 12, WeaponSkill = 1.5, HP5 = 0.5,
                    Defense = 0.5, DodgePct = 6, ParryPct = 5, BlockPct = 3, BlockValue = 0.1 } },
    PALADIN = { label = "Paladin (leveling)", primary = "Strength",
        weights = { Intellect = 0.35, Stamina = 0.35, Agility = 0.25, Spirit = 0.15, SpellPower = 0.3, AttackPower = 0.5, DPS = 3.0, Armor = 0.02,
                    CritPct = 12, HastePct = 10, HitPct = 12, WeaponSkill = 1.5, HP5 = 0.5, SpellCritPct = 4, MP5 = 1.0, Healing = 0.2, SchoolPower = 0.15,
                    Defense = 0.5, DodgePct = 6, ParryPct = 5, BlockPct = 3, BlockValue = 0.1 } },
    HUNTER  = { label = "Hunter (leveling)", primary = "Agility",
        weights = { Intellect = 0.3, Stamina = 0.35, Spirit = 0.1, RangedAttackPower = 0.5, AttackPower = 0.5, DPS = 2.0, Armor = 0.02,
                    CritPct = 12, HastePct = 10, RangedHastePct = 10, HitPct = 10, WeaponSkill = 1.0, HP5 = 0.5, MP5 = 0.6 } },
    ROGUE   = { label = "Rogue (leveling)", primary = "Agility",
        weights = { Strength = 0.5, Stamina = 0.35, AttackPower = 0.5, DPS = 3.0, Armor = 0.02,
                    CritPct = 12, HastePct = 10, HitPct = 12, WeaponSkill = 1.5, HP5 = 0.5, DodgePct = 4 } },
    SHAMAN  = { label = "Shaman (leveling)", primary = "Strength",
        weights = { Agility = 0.4, Intellect = 0.5, Stamina = 0.35, Spirit = 0.2, SpellPower = 0.4, AttackPower = 0.4, DPS = 3.0, Armor = 0.02,
                    CritPct = 10, HastePct = 8, SpellHastePct = 4, HitPct = 10, WeaponSkill = 1.0, HP5 = 0.5, SpellCritPct = 5, SpellHitPct = 4, MP5 = 1.2, Healing = 0.2, SchoolPower = 0.2,
                    BlockPct = 1, BlockValue = 0.05 } },
    DRUID   = { label = "Druid (leveling)", primary = "Agility",
        weights = { Strength = 0.8, Intellect = 0.5, Stamina = 0.35, Spirit = 0.3, SpellPower = 0.4, AttackPower = 0.5, Armor = 0.02,
                    CritPct = 10, HastePct = 8, SpellHastePct = 4, HitPct = 10, HP5 = 0.5, SpellCritPct = 4, SpellHitPct = 3, MP5 = 1.2, Healing = 0.25, SchoolPower = 0.2,
                    FeralAttackPower = 0.125,   -- form-only attack power: a quarter of attack power while leveling (only druids have forms)
                    Defense = 0.3, DodgePct = 5 } },
    MAGE    = { label = "Mage (leveling)", primary = "Intellect",
        weights = { SpellHastePct = 8, Spirit = 0.5, Stamina = 0.4, SpellPower = 0.9, Armor = 0.01,
                    SpellCritPct = 10, SpellHitPct = 8, MP5 = 0.8, SchoolPower = 0.45, HP5 = 0.4, WandDPS = 1.5 } },
    PRIEST  = { label = "Priest (leveling)", primary = "Intellect",
        weights = { SpellHastePct = 8, Spirit = 0.7, Stamina = 0.4, SpellPower = 0.9, Armor = 0.01,
                    SpellCritPct = 7, SpellHitPct = 6, MP5 = 1.5, Healing = 0.35, SchoolPower = 0.45, HP5 = 0.4, WandDPS = 1.5 } },
    WARLOCK = { label = "Warlock (leveling)", primary = "Intellect",
        weights = { SpellHastePct = 8, Stamina = 0.6, Spirit = 0.3, SpellPower = 0.9, Armor = 0.01,
                    SpellCritPct = 8, SpellHitPct = 8, MP5 = 0.8, SchoolPower = 0.45, HP5 = 0.4, WandDPS = 1.5 } },
}

-- At max level: dungeon and raid weights, where the class only ever deals damage (the user, 2026-12-06, a level-60
-- rogue gearing for raids: "i am seeing upgrade gear that is not really for me, things like stam/int"). The leveling
-- table's Stamina (0.35) is for staying alive solo; in a group it's a tiebreaker. Still above 0, so a clearly bigger
-- piece with off stats isn't hidden ([[feedback-forever-dont-assume-stats]]). Classic rules, not measured on Forever.
SW.foreverMax = {
    ROGUE   = { label = "Rogue (level 60: dungeons and raids)", primary = "Agility",
        weights = { Strength = 0.5, Stamina = 0.1, AttackPower = 0.5, DPS = 3.0, Armor = 0.005,
                    CritPct = 12, HastePct = 10, HitPct = 12, WeaponSkill = 1.5, DodgePct = 1 } },
}

----------------------------------------------------------------------
-- Level-60 tables per class AND talent tree (2027-01-01; before, every class but the rogue got its Stamina-heavy
-- leveling table at 60). Key = CLASS_<tree>, tree = the talent tab's place (Forever db2 TalentTab OrderIndex + 1):
--   WARRIOR Arms 1, Fury 2, Protection 3      PALADIN Holy 1, Protection 2, Retribution 3
--   HUNTER Beast Mastery 1, Marksmanship 2, Survival 3   ROGUE Assassination 1, Combat 2, Subtlety 3
--   PRIEST Discipline 1, Holy 2, Shadow 3      SHAMAN Elemental 1, Enhancement 2, Restoration 3
--   MAGE Arcane 1, Fire 2, Frost 3             WARLOCK Affliction 1, Demonology 2, Destruction 3
--   DRUID Balance 1, Feral Combat 2, Restoration 3   (+ DRUID_2_CAT: cat DPS; Feral defaults to bear, most raid ferals tank)
-- BASIS: classic-era 1.12 rules (Forever = the 1.15 client) + our measurements where we have them; NOT simmed. Each table
-- says its numbers in `note` (shown by /vgear weights). Rules used, level 60, against a level-63 raid boss:
--   * 14 attack power = 1 DPS on each hit (Forever's sheet: ATTACK_POWER_MAGIC_NUMBER = 14).
--   * Strength = 2 AP for warriors, paladins, shamans, druids (cat: +20% Strength, Heart of the Wild); 1 AP for rogues,
--     hunters. Agility = 1 AP for rogues, hunters (melee), cat druids (Forever's sheet: catFormAgility); 2 ranged AP
--     for hunters. Agility crit: 1% per 20 (warrior, paladin, shaman, druid), 29 (rogue), 53 (hunter).
--   * Hit caps: abilities 8% (our measurement, see HitAdjusted), auto attacks 27% dual wielding; spells 16% (83% base).
--   * "1% damage" is taken as about 20-25 AP for a raid-geared attacker (AP + 14 x weapon DPS ~ 2000-2500) and as
--     about 11-13 spell damage for a nuker (spell base / coefficient + ~600 spell damage).
--   * Tanks: effective health. 1 Sta = 10 HP; armor cuts damage by A / (A + 5755); 1 defense = 0.04% each of miss,
--     dodge, parry, block and 0.04% less crit (440 = crit immune, so it's first until then).
--   * Healers: Healing = 1.0. SpellPower (damage AND healing) = Healing + SpellDamage; Int = 15 mana + spell crit
--     (about 1% per 60 Int); MP5 counts in full, Spirit only outside the 5-second rule unless a talent keeps it.
-- Off stats stay above 0 where the class can use them ([[feedback-forever-dont-assume-stats]]); FeralAttackPower is 0
-- for classes without forms (they can't use it at all).
----------------------------------------------------------------------
local function preset(label, primary, note, weights)
    return { label = label .. " (level 60: dungeons and raids)", primary = primary, note = note, weights = weights }
end
local function merge(a, b)
    local w = {}
    for k, v in pairs(a) do w[k] = v end
    for k, v in pairs(b or {}) do w[k] = v end
    return w
end
-- the small tail every physical DPS table carries (group content: Stamina and armor are tiebreakers)
local MELEE_TAIL = { Stamina = 0.1, Armor = 0.005, Defense = 0.1, DodgePct = 1, ParryPct = 1, BlockPct = 0.2,
    BlockValue = 0.02, HP5 = 0.2, Spirit = 0.02, FeralAttackPower = 0 }
local HEALER_TAIL = { Stamina = 0.1, Armor = 0.005, SpellDamage = 0.05, SpellPower = 1.05, SpellHitPct = 0.3,
    SpellHastePct = 6, HP5 = 0.1, CritPct = 0.1, HitPct = 0.05, Strength = 0.01, Agility = 0.01, AttackPower = 0.01,
    SchoolPower = 0.01, FeralAttackPower = 0 }
local CASTER_TAIL = { Stamina = 0.1, Armor = 0.003, SpellHastePct = 8, HP5 = 0.1, WandDPS = 0.5, CritPct = 0.1,
    HitPct = 0.05, SchoolPower = 0.02, FeralAttackPower = 0 }
local M = SW.foreverMax

-- WARRIOR -------------------------------------------------------------
local fury = merge(MELEE_TAIL, { Strength = 1, AttackPower = 0.5, Agility = 0.7, CritPct = 14, HitPct = 14, HastePct = 10,
    WeaponSkill = 6, DPS = 3.5, RangedDPS = 0.1, RangedAttackPower = 0.02 })
M.WARRIOR_2 = preset("Warrior Fury", "Strength",
    "1 Str = 2 AP; 1% crit ~ 28 AP (2x damage, Flurry, rage) = 14 Str, so Agi 14/20 = 0.7; 1% hit ~ 28 AP = 14 Str "
    .. "(half past 8%, none past 27% dual wield); 1% speed ~ 20 AP; weapon DPS = 14 AP on that hand's hits, about half "
    .. "the damage -> 3.5 Str (an off hand is worth about half that); weapon skill: the first 5 points past 300 cut the "
    .. "glancing loss 35% -> 15% (~10 Str each), later points only miss -> 6 average. Classic rules, not simmed.", fury)
M.WARRIOR_1 = preset("Warrior Arms", "Strength",
    "As Fury, but one two-hander carries every hit (white, Mortal Strike, Slam, Whirlwind): 1 weapon DPS ~ 14 x 0.9 = "
    .. "12.6 AP -> 6 Str; hit cap 8% (one weapon). Classic rules, not simmed.", merge(fury, { DPS = 6 }))
M.WARRIOR_3 = preset("Warrior Protection", "Stamina",
    "Effective health vs a level-63 boss: 1 Sta = 10 HP; at ~10k armor / 7k HP 1 armor ~ 0.04 Sta; at ~40% avoidance "
    .. "1% dodge ~ 12 Sta, parry 11; 1 defense = 0.16% avoidance + 0.04% block + less crit (440 = crit immune) -> 2.5; "
    .. "block only takes a shield's block value off a hit -> 4 per 1%; threat: 1 Str = 2 AP + block value / 20 -> 0.5, "
    .. "Agi = 2 armor + 1/20% dodge + crit -> 0.7. Classic rules, not simmed.",
    { Stamina = 1, Armor = 0.04, Defense = 2.5, DodgePct = 12, ParryPct = 11, BlockPct = 4, BlockValue = 0.3,
      Agility = 0.7, Strength = 0.5, AttackPower = 0.25, HitPct = 5, CritPct = 3, HastePct = 3, WeaponSkill = 1.5,
      DPS = 1.5, RangedDPS = 0.05, RangedAttackPower = 0.01, HP5 = 0.5, Spirit = 0.02, FeralAttackPower = 0 })

-- PALADIN -------------------------------------------------------------
M.PALADIN_1 = preset("Paladin Holy", "Healing",
    "Healing = 1; Int = 15 mana + spell crit, and a crit heals 50% more and refunds mana (Illumination) -> 0.6; "
    .. "1% spell crit -> 10; MP5 -> 1.2; Spirit only regenerates outside casting for a paladin -> 0.1; SpellPower = "
    .. "healing + damage = 1.05. Classic rules, not simmed.",
    merge(HEALER_TAIL, { Healing = 1, Intellect = 0.6, MP5 = 1.2, Spirit = 0.1, SpellCritPct = 10, HolyPower = 0.05,
      DPS = 0.05, Defense = 0.05, BlockValue = 0.01 }))
M.PALADIN_2 = preset("Paladin Protection", "Stamina",
    "Effective health as a warrior tank (1 Sta = 10 HP, armor 0.04, dodge 12, parry 11, defense 2.5) but threat is "
    .. "holy spell damage (Holy Shield, Consecration, Seal of Righteousness) -> spell damage 0.35, holy 0.35; block 5 "
    .. "(Holy Shield stacks it); Int 0.3 + MP5 0.5 for mana. Classic rules, not simmed.",
    { Stamina = 1, Armor = 0.04, Defense = 2.5, DodgePct = 12, ParryPct = 11, BlockPct = 5, BlockValue = 0.4,
      Agility = 0.6, Strength = 0.4, AttackPower = 0.2, Intellect = 0.3, MP5 = 0.5, Spirit = 0.05,
      SpellDamage = 0.35, SpellPower = 0.37, Healing = 0.02, HolyPower = 0.35, SchoolPower = 0.02,
      SpellHitPct = 3, SpellCritPct = 2, HitPct = 3, CritPct = 2, HastePct = 2, SpellHastePct = 1, WeaponSkill = 1,
      DPS = 1, HP5 = 0.5, FeralAttackPower = 0 })
M.PALADIN_3 = preset("Paladin Retribution", "Strength",
    "1 Str = 2 AP; 1% crit ~ 24 AP = 12 Str, so Agi 12/20 = 0.6; 1% hit 12; two-hander: 1 weapon DPS ~ 14 x 0.8 AP "
    .. "-> 5.5 Str; seals, judgement, Consecration are holy spell damage -> 0.3; Int 0.3 + MP5 1.0 (mana runs out). "
    .. "Classic rules, not simmed.",
    merge(MELEE_TAIL, { Strength = 1, AttackPower = 0.5, Agility = 0.6, CritPct = 12, HitPct = 12, HastePct = 9,
      WeaponSkill = 5, DPS = 5.5, SpellDamage = 0.3, SpellPower = 0.32, Healing = 0.02, HolyPower = 0.3,
      SchoolPower = 0.02, Intellect = 0.3, MP5 = 1.0, Spirit = 0.05, SpellCritPct = 3, SpellHitPct = 2,
      SpellHastePct = 2 }))

-- HUNTER (every tree: ranged damage) -------------------------------------
M.HUNTER = preset("Hunter", "Agility",
    "1 Agi = 2 ranged AP + 1% crit per 53; 1% crit ~ 30 RAP (Mortal Shots) -> Agi = 2.57 RAP, so RAP 0.39, crit "
    .. "30/2.57 = 12; 1% hit ~ 23 RAP = 9 (cap 8%, one ranged cap); bow DPS = 14 RAP on auto shots + Aimed / Multi-Shot "
    .. "~ 12.6 RAP = 5; ranged speed ~ half the damage -> 5; a melee weapon is a stat stick (0.3). Classic rules, not simmed.",
    { Agility = 1, RangedAttackPower = 0.39, AttackPower = 0.4, Strength = 0.05, CritPct = 12, HitPct = 9,
      RangedDPS = 5, DPS = 0.3, RangedHastePct = 5, HastePct = 5, WeaponSkill = 1, Intellect = 0.15, MP5 = 0.5,
      Spirit = 0.02, Stamina = 0.1, Armor = 0.005, DodgePct = 1, ParryPct = 0.5, Defense = 0.1, HP5 = 0.2,
      FeralAttackPower = 0 })
M.HUNTER_1, M.HUNTER_2, M.HUNTER_3 = M.HUNTER, M.HUNTER, M.HUNTER
M.ROGUE_1, M.ROGUE_2, M.ROGUE_3 = M.ROGUE, M.ROGUE, M.ROGUE

-- PRIEST --------------------------------------------------------------
local disc = merge(HEALER_TAIL, { Healing = 1, Intellect = 0.6, Spirit = 0.3, MP5 = 1.5, SpellCritPct = 7,
    WandDPS = 0.3, HolyPower = 0.05, ShadowPower = 0.02 })
M.PRIEST_1 = preset("Priest Discipline", "Healing",
    "Healing = 1; Int = 15 mana + crit (+10% Int, Mental Strength) -> 0.6; Spirit regenerates while casting with "
    .. "Meditation -> 0.3; MP5 1.5; 1% spell crit (heal x1.5) -> 7; SpellPower = 1.05. Classic rules, not simmed.", disc)
M.PRIEST_2 = preset("Priest Holy", "Healing",
    "As Discipline, plus Spiritual Guidance (+25% of Spirit as healing) -> Spirit 0.45, Int 0.55; Holy Specialization "
    .. "+ Inspiration -> 1% spell crit 8. Classic rules, not simmed.",
    merge(disc, { Intellect = 0.55, Spirit = 0.45, SpellCritPct = 8 }))
M.PRIEST_3 = preset("Priest Shadow", "SpellPower",
    "All its damage is Shadow: Shadow damage = spell damage 0.98; 1% hit ~ 1% damage ~ 17 spell damage at ~600 "
    .. "(Mind Blast base / coefficient + 600) -> 12 (cap 16%, Shadow Focus cuts it); damage over time and Mind Flay "
    .. "can't crit -> crit 3; Int 0.25, Spirit 0.2, MP5 0.8. Classic rules, not simmed.",
    merge(CASTER_TAIL, { SpellPower = 1, SpellDamage = 0.98, Healing = 0.02, ShadowPower = 0.98, HolyPower = 0.02,
      SpellHitPct = 12, SpellCritPct = 3, SpellHastePct = 6, Intellect = 0.25, Spirit = 0.2, MP5 = 0.8 }))

-- SHAMAN --------------------------------------------------------------
M.SHAMAN_1 = preset("Shaman Elemental", "SpellPower",
    "Lightning Bolt / Chain Lightning are ~90% of the damage -> Nature 0.9; crits do 200% (Elemental Fury) -> 1% crit "
    .. "~ 1% damage ~ 11 spell damage; 1% hit 11 (cap 16%); Int 0.35 + MP5 1.0 (mana runs out). Classic rules, not simmed.",
    merge(CASTER_TAIL, { SpellPower = 1, SpellDamage = 0.98, Healing = 0.02, NaturePower = 0.9, FirePower = 0.1,
      FrostPower = 0.05, SpellCritPct = 11, SpellHitPct = 11, Intellect = 0.35, MP5 = 1.0, Spirit = 0.05,
      Strength = 0.02, Agility = 0.02, AttackPower = 0.01, BlockValue = 0.01 }))
M.SHAMAN_1.weights.WandDPS = nil   -- (shamans have no wand)
M.SHAMAN_2 = preset("Shaman Enhancement", "Strength",
    "1 Str = 2 AP; 1% crit ~ 26 AP (Windfury extra attacks crit too) = 13 Str, so Agi 13/20 = 0.65; 1% hit 13 "
    .. "(half past 8%, none past the white cap); weapon DPS ~ 14 x 0.65 AP (Windfury, Stormstrike) -> 4.5 Str; shocks / "
    .. "weapon spells -> spell damage 0.25; Int 0.2 + MP5 0.6. Classic rules, not simmed.",
    merge(MELEE_TAIL, { Strength = 1, AttackPower = 0.5, Agility = 0.65, CritPct = 13, HitPct = 13, HastePct = 10,
      SpellHastePct = 2, WeaponSkill = 5, DPS = 4.5, Intellect = 0.2, MP5 = 0.6, Spirit = 0.05, SpellDamage = 0.25,
      SpellPower = 0.27, Healing = 0.02, NaturePower = 0.15, FirePower = 0.15, FrostPower = 0.15, SchoolPower = 0.02,
      SpellCritPct = 2, SpellHitPct = 2 }))
M.SHAMAN_3 = preset("Shaman Restoration", "Healing",
    "Healing = 1; Int = 15 mana + crit -> 0.55; MP5 counts in full (Chain Heal spends fast) -> 1.5; Spirit only "
    .. "outside casting -> 0.15; 1% spell crit -> 8; SpellPower = 1.05. Classic rules, not simmed.",
    merge(HEALER_TAIL, { Healing = 1, Intellect = 0.55, MP5 = 1.5, Spirit = 0.15, SpellCritPct = 8,
      NaturePower = 0.02, BlockValue = 0.01 }))

-- MAGE ----------------------------------------------------------------
local mage = merge(CASTER_TAIL, { SpellPower = 1, SpellDamage = 1, SpellCritPct = 10, SpellHitPct = 11.5,
    Intellect = 0.35, Spirit = 0.15, MP5 = 0.8 })
M.MAGE = preset("Mage", "SpellPower",
    "Tree unknown: one school = half of all-school damage. 1% hit ~ 1% damage ~ 11.5 spell damage (cap 16%); 1% crit "
    .. "-> 10; Int = 15 mana + 1% crit per 59.5 -> 0.35. Classic rules, not simmed.", merge(mage, { SchoolPower = 0.5 }))
M.MAGE_1 = preset("Mage Arcane", "SpellPower",
    "Arcane spells most of the damage -> Arcane 0.8, Fire / Frost 0.2; crit 150% -> 8; 1% hit 11; Int 0.4, Spirit "
    .. "0.25 (Arcane Meditation keeps 15% of regen while casting), MP5 0.9. Classic rules, not simmed.",
    merge(mage, { ArcanePower = 0.8, FirePower = 0.2, FrostPower = 0.2, SpellCritPct = 8, SpellHitPct = 11,
      Intellect = 0.4, Spirit = 0.25, MP5 = 0.9 }))
M.MAGE_2 = preset("Mage Fire", "SpellPower",
    "Fire is all of it -> Fire 1.0; crit 150% + Ignite 40% -> 1% crit ~ 1.1% damage ~ 13 spell damage (Fireball base "
    .. "/ coefficient + 600 = ~1280); 1% hit ~ 12 (cap 16%). Classic rules, not simmed.",
    merge(mage, { FirePower = 1, ArcanePower = 0.05, FrostPower = 0.05, SpellCritPct = 13, SpellHitPct = 12 }))
M.MAGE_3 = preset("Mage Frost", "SpellPower",
    "Frost is all of it -> Frost 1.0; crit 200% (Ice Shards) -> 1% crit ~ 1% damage ~ 11.5 spell damage (Frostbolt "
    .. "base / 0.814 + 600); 1% hit 11.5 (cap 16%). Classic rules, not simmed.",
    merge(mage, { FrostPower = 1, ArcanePower = 0.05, FirePower = 0.05, SpellCritPct = 11, SpellHitPct = 11.5 }))

-- WARLOCK -------------------------------------------------------------
local lock = merge(CASTER_TAIL, { SpellPower = 1, SpellDamage = 1, SpellHitPct = 11, SpellHastePct = 7,
    Stamina = 0.3, Intellect = 0.3, Spirit = 0.1, MP5 = 0.6 })
M.WARLOCK_1 = preset("Warlock Affliction", "SpellPower",
    "Shadow ~90% of the damage (Corruption, Curse of Agony, Shadow Bolt on Nightfall) -> Shadow 0.9, Fire 0.1; damage "
    .. "over time can't crit -> crit 5; 1% hit 11 (cap 16%); Stamina 0.3 (Life Tap turns health into mana). Classic rules, not simmed.",
    merge(lock, { ShadowPower = 0.9, FirePower = 0.1, SpellCritPct = 5 }))
M.WARLOCK_2 = preset("Warlock Demonology", "SpellPower",
    "Shadow Bolt most of the damage -> Shadow 0.85, Fire 0.15; crit 150% -> 8; 1% hit 11; Stamina 0.3 (Life Tap). "
    .. "Classic rules, not simmed.", merge(lock, { ShadowPower = 0.85, FirePower = 0.15, SpellCritPct = 8 }))
M.WARLOCK_3 = preset("Warlock Destruction", "SpellPower",
    "Shadow Bolt with Ruin (crits 200%) -> 1% crit ~ 1% damage ~ 11 spell damage; Shadow 0.75, Fire 0.25 (Immolate, "
    .. "Searing Pain); 1% hit 11; Stamina 0.3 (Life Tap). Classic rules, not simmed.",
    merge(lock, { ShadowPower = 0.75, FirePower = 0.25, SpellCritPct = 11 }))
M.WARLOCK = M.WARLOCK_2   -- tree unknown: every warlock tree is mostly Shadow Bolt

-- DRUID ---------------------------------------------------------------
M.DRUID_1 = preset("Druid Balance", "SpellPower",
    "Starfire / Moonfire (Arcane) ~65%, Wrath / Insect Swarm (Nature) ~35%; crits 200% (Vengeance) -> 1% crit ~ 12 "
    .. "spell damage; 1% hit 12 (cap 16%); Int 0.35, Spirit 0.15 (Reflection), MP5 1.0. Classic rules, not simmed.",
    merge(CASTER_TAIL, { SpellPower = 1, SpellDamage = 0.97, Healing = 0.03, ArcanePower = 0.65, NaturePower = 0.35,
      SpellCritPct = 12, SpellHitPct = 12, Intellect = 0.35, Spirit = 0.15, MP5 = 1.0, Armor = 0.005,
      Strength = 0.02, Agility = 0.02, FeralAttackPower = 0.01 }))
M.DRUID_1.weights.WandDPS = nil    -- (druids have no wand)
M.DRUID_2 = preset("Druid Feral (bear tank)", "Stamina",
    "Effective health in Dire Bear Form: item armor x4.6 (+360%), so at ~18k armor / 8k HP 1 item armor ~ 0.13 Sta; "
    .. "1 Sta = 12 HP (Heart of the Wild); 1% dodge ~ 10 Sta (no parry or block); 1 defense -> 2 (its parry / block "
    .. "part is lost); Agi = 2 armor + 1/20% dodge -> 0.6; threat: Str = 2 AP -> 0.3; form attack power counts in "
    .. "full; weapon DPS does nothing in a form. Classic rules, not simmed.",
    { Stamina = 1, Armor = 0.13, Agility = 0.6, Strength = 0.3, AttackPower = 0.15, FeralAttackPower = 0.15,
      Defense = 2, DodgePct = 10, HitPct = 4, CritPct = 3, HastePct = 2, DPS = 0.02, WeaponSkill = 0.02,
      ParryPct = 0, BlockPct = 0, BlockValue = 0, Intellect = 0.05, Spirit = 0.02, MP5 = 0.1, HP5 = 0.5,   -- (druids cannot parry or block: Codex Astra 01-01)
      Healing = 0.02, SpellPower = 0.02 })
M.DRUID_2_CAT = preset("Druid Feral (cat DPS)", "Agility",
    "Cat Form: 1 Agi = 1 AP (Forever's sheet) + 1% crit per 20; 1 Str = 2 AP x1.2 (Heart of the Wild) = 2.4 AP; 1% crit "
    .. "~ 26 AP (Primal Fury) -> Agi 2.3 AP, so AP 0.43, Str 1.0, crit 11; 1% hit ~ 20 AP = 9 (cap 8%); attack speed "
    .. "~ 8 AP = 3.5; weapon DPS does nothing in a form. Classic rules, not simmed.",
    { Agility = 1, Strength = 1.0, AttackPower = 0.43, FeralAttackPower = 0.43, CritPct = 11, HitPct = 9,
      HastePct = 3.5, DPS = 0.02, WeaponSkill = 0.02, Stamina = 0.1, Armor = 0.005, DodgePct = 1, Defense = 0.1,
      Intellect = 0.05, MP5 = 0.1, Spirit = 0.02, Healing = 0.02, SpellPower = 0.02, HP5 = 0.2 })
M.DRUID_3 = preset("Druid Restoration", "Healing",
    "Healing = 1; Int = 15 mana -> 0.5; Spirit regenerates while casting (Reflection) and fills Innervate -> 0.4; "
    .. "MP5 1.4; 1% spell crit (Regrowth / Healing Touch) -> 6; SpellPower = 1.05. Classic rules, not simmed.",
    merge(HEALER_TAIL, { Healing = 1, Intellect = 0.5, Spirit = 0.4, MP5 = 1.4, SpellCritPct = 6,
      NaturePower = 0.02, ArcanePower = 0.02, FeralAttackPower = 0.01 }))

----------------------------------------------------------------------
-- The level-60 table for a class and talent tree (1-3, the tab's place), without the game: offline tools (the raid
-- engine) pick a spec with it. treeIndex may also be a variant key ("2_CAT"). A class with one table for every tree
-- (rogue, hunter) or a tree-unknown default (mage, warlock) returns that; otherwise nil (unknown tree: the caller
-- keeps the leveling table). Same table objects as SW.foreverMax.
----------------------------------------------------------------------
function SW:ForClassTree(class, treeIndex)
    if type(class) ~= "string" then return nil end
    class = class:upper()
    local t = tonumber(treeIndex)
    if t and self.foreverMax[class .. "_" .. t] then return self.foreverMax[class .. "_" .. t] end
    if type(treeIndex) == "string" and self.foreverMax[class .. "_" .. treeIndex:upper()] then
        return self.foreverMax[class .. "_" .. treeIndex:upper()]
    end
    return self.foreverMax[class]
end

----------------------------------------------------------------------
-- Which talent tree has the most points (WoW Forever, level 60).
-- Forever's own talent frame (wow-ui-source-forever, Blizzard_PlayerSpells/Camelot/ClassTalents) reads it through the
-- trait API: config = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(active group), tree = C_Traits.GetConfigInfo
-- (config).treeIDs[1], the three tabs = C_Traits.GetGroupDisplayInfoByTreeID(tree) (displayName, orderIndex), points =
-- C_Traits.GetGroupCurrencyInfo(config, groupIDs)[i].currencyInfos[1].spent. Tabs go by name (the Blizzard API names
-- them "Elemental Combat", "Shadow Magic", "Feral Combat"), else by orderIndex. Fallback: GetTalentTabInfo, whose
-- points are the 3rd return on a classic client (name, icon, points) but the 5th in Forever's deprecated shim
-- (specID, name, description, icon, points: Deprecated_Specialization_Vanilla.lua). Not yet checked in game.
----------------------------------------------------------------------
SW.TREE_NAMES = {
    WARRIOR = { "Arms", "Fury", "Protection" },        PALADIN = { "Holy", "Protection", "Retribution" },
    HUNTER  = { "Beast Mastery", "Marksmanship", "Survival" }, ROGUE = { "Assassination", "Combat", "Subtlety" },
    PRIEST  = { "Discipline", "Holy", "Shadow" },      SHAMAN  = { "Elemental", "Enhancement", "Restoration" },
    MAGE    = { "Arcane", "Fire", "Frost" },           WARLOCK = { "Affliction", "Demonology", "Destruction" },
    DRUID   = { "Balance", "Feral", "Restoration" },
}
local function treeByName(class, name)
    local names = SW.TREE_NAMES[class]
    if not (names and type(name) == "string") then return nil end
    name = name:lower()
    for i, n in ipairs(names) do
        if name:sub(1, #n) == n:lower() then return i end
    end
    return nil
end
local function num(v)
    if v == nil or (issecretvalue and issecretvalue(v)) then return nil end
    return tonumber(v)
end

-- points per tree { [1] = n, [2] = n, [3] = n } from the trait API, or nil
function SW:TraitTreePoints(class)
    if not (C_Traits and C_Traits.GetConfigInfo and C_Traits.GetGroupDisplayInfoByTreeID and C_Traits.GetGroupCurrencyInfo) then
        return nil
    end
    local configID
    local si = C_SpecializationInfo
    if si and si.GetCombatConfigIDForSpecGroup and si.GetActiveSpecGroup then
        local ok, g = pcall(si.GetActiveSpecGroup)
        if ok and g then
            local ok2, c = pcall(si.GetCombatConfigIDForSpecGroup, g)
            if ok2 then configID = c end
        end
    end
    if not configID and C_ClassTalents and C_ClassTalents.GetActiveConfigID then
        local ok, c = pcall(C_ClassTalents.GetActiveConfigID)
        if ok then configID = c end
    end
    if not configID then return nil end
    local ok, info = pcall(C_Traits.GetConfigInfo, configID)
    local treeID = ok and type(info) == "table" and info.treeIDs and info.treeIDs[1]
    if not treeID then return nil end
    local ok2, displays = pcall(C_Traits.GetGroupDisplayInfoByTreeID, treeID)
    if not (ok2 and type(displays) == "table" and #displays > 0) then return nil end
    local ids, sorted = {}, {}
    for i, d in ipairs(displays) do ids[i] = d.groupID; sorted[i] = d end
    table.sort(sorted, function(a, b) return (tonumber(a.orderIndex) or 0) < (tonumber(b.orderIndex) or 0) end)
    local ok3, groups = pcall(C_Traits.GetGroupCurrencyInfo, configID, ids)
    if not (ok3 and type(groups) == "table") then return nil end
    local spent = {}
    for _, g in ipairs(groups) do
        local c = g.currencyInfos and g.currencyInfos[1]
        local n = c and num(c.spent)
        if c and not n then return nil end   -- a secret number (combat): unknown, read again later
        spent[g.traitNodeGroupID] = n or 0
    end
    local points = {}
    for pos, d in ipairs(sorted) do
        local idx = treeByName(class, d.displayName) or pos
        points[idx] = (points[idx] or 0) + (spent[d.groupID] or 0)
    end
    return points
end

-- points per tree from GetTalentTabInfo (either return order), or nil
function SW:TabTreePoints()
    if not GetTalentTabInfo then return nil end
    local n = (GetNumTalentTabs and tonumber((GetNumTalentTabs()))) or 3
    local points, any = {}, false
    for i = 1, math.min(n, 3) do
        local r = { pcall(GetTalentTabInfo, i) }
        if r[1] then
            local pts
            if type(r[2]) == "string" then pts = num(r[4])                          -- name, icon, points (classic)
            elseif type(r[3]) == "string" then pts = num(r[6]) end                  -- specID, name, desc, icon, points (shim)
            if pts then points[i] = pts; any = true end
        end
    end
    return any and points or nil
end

-- the tree with the most points (first on a tie), or nil with no points anywhere
function SW.TreeFromPoints(points)
    local best, bestN = nil, 0
    for i = 1, 3 do
        local n = points and tonumber(points[i]) or 0
        if n > bestN then best, bestN = i, n end
    end
    return best
end

-- the current character's tree, remembered until the talents change (no C_Traits calls per item scored)
local treeCache, treeAt
function SW:CurrentTree(class)
    if treeCache ~= nil and (treeCache ~= false or (GetTime and treeAt and GetTime() - treeAt < 5)) then
        return treeCache or nil
    end
    local pts = self:TraitTreePoints(class) or self:TabTreePoints()
    local tree = self.TreeFromPoints(pts)
    treeCache, treeAt = tree or false, GetTime and GetTime() or 0   -- not found: tried again after 5 s at most
    return tree
end
function SW:ForgetTree() treeCache = nil end
if CreateFrame then
    local f = CreateFrame("Frame")
    for _, ev in ipairs({ "TRAIT_CONFIG_UPDATED", "TRAIT_CONFIG_LIST_UPDATED", "PLAYER_TALENT_UPDATE",
                          "CHARACTER_POINTS_CHANGED", "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_LEVEL_UP",
                          "PLAYER_ENTERING_WORLD" }) do
        pcall(f.RegisterEvent, f, ev)   -- (an event this client doesn't have is skipped, not an error)
    end
    f:SetScript("OnEvent", function() SW:ForgetTree() end)
end

-- The level-60 table for this character: a saved pick (VoidBarsGearCharDB.statWeights.foreverPreset, e.g.
-- "DRUID_2_CAT", only its own class), else the tree with the most points, else the class's one table (rogue, hunter,
-- mage, warlock), else nil (the leveling table stays).
function SW:ForeverMaxPreset(class)
    if not class then return nil end
    local sw = VoidBarsGearCharDB and VoidBarsGearCharDB.statWeights
    local pick = sw and sw.foreverPreset
    if type(pick) == "string" and pick:sub(1, #class + 1) == class .. "_" and self.foreverMax[pick] then
        return self.foreverMax[pick]
    end
    return self:ForClassTree(class, self:CurrentTree(class))
end

----------------------------------------------------------------------
-- Hit past the caps (the user, 2026-12-21: "fix the hit weight"). Against a raid boss (3 levels up, 300 weapon skill)
-- classic rules give two caps: ~8% for abilities (yellow) and ~27% for auto attacks while dual wielding (white; with one
-- weapon the 8% is the only one). Measured on Vede's own logs 12-18..12-21 at 13.8% hit: abilities missed 0.0% on raid
-- bosses, white swings 12.9% (27 - 13.8 = 13.2). So past 8% a point of hit only helps the white swings: half its worth;
-- past the white cap it's worth nothing. Hit = GetCombatRatingBonus(CR_HIT_MELEE) + GetHitModifier() (Forever's sheet). A copy
-- per state, cached.
----------------------------------------------------------------------
SW.YELLOW_CAP, SW.WHITE_CAP_DW = 8, 27
local function dualWielding()
    local has = (C_PaperDollInfo and C_PaperDollInfo.OffhandHasWeapon) or OffhandHasWeapon
    if has then
        local ok, v = pcall(has)
        if ok then return v and true or false end
    end
    local id = GetInventoryItemID and GetInventoryItemID("player", 17)
    if not id then return false end
    local classID = C_Item and C_Item.GetItemInfoInstant and select(6, C_Item.GetItemInfoInstant(id))
    return classID == 2   -- a weapon in the off hand (Enum.ItemClass.Weapon)
end
function SW:HitState()
    -- melee hit as Forever's own character sheet adds it up (Camelot/PaperDollFrameStats.lua): rating + modifier.
    -- A hunter's damage is ranged: its hit is ranged rating + GetRangedHitModifier (the same sheet), with one cap (the
    -- 8%): auto shots have no dual-wield penalty, and a dual-wielded melee pair mustn't lift it to 27% (2027-01-01).
    local class = UnitClass and select(2, UnitClass("player"))
    local ranged = class == "HUNTER" and GetRangedHitModifier and CR_HIT_RANGED
    local ok, mod = pcall((ranged and GetRangedHitModifier) or GetHitModifier or function() return nil end)
    -- in combat the game can hand these back as secret numbers (live 12-22 15:18, error in HitState): unknown then.
    -- Checked on the raw value, before tonumber / and-or touch it (a boolean test on a secret errors; Codex 01-02)
    if not ok or (issecretvalue and issecretvalue(mod)) then mod = nil else mod = tonumber(mod) end
    local rating = 0
    local cr = ranged and CR_HIT_RANGED or CR_HIT_MELEE
    if GetCombatRatingBonus and cr then
        local ok2, r = pcall(GetCombatRatingBonus, cr)
        if ok2 and issecretvalue and issecretvalue(r) then
            mod = nil   -- rating unknown: so is the total
        elseif ok2 then
            rating = tonumber(r) or 0
        end
    end
    local hit = mod and (mod + rating) or nil
    if not hit then return "full", nil end
    local white = (not ranged and dualWielding()) and self.WHITE_CAP_DW or self.YELLOW_CAP
    if hit >= white then return "none", hit end
    if hit >= self.YELLOW_CAP then return "half", hit end
    return "full", hit
end
local hitCopies = setmetatable({}, { __mode = "k" })
function SW:HitAdjusted(preset)
    local state = self:HitState()
    if state == "full" or not (preset.weights and preset.weights.HitPct) then return preset end
    hitCopies[preset] = hitCopies[preset] or {}
    local c = hitCopies[preset][state]
    if not c then
        local w = {}
        for k, v in pairs(preset.weights) do w[k] = v end
        w.HitPct = state == "half" and preset.weights.HitPct / 2 or 0
        c = {}
        for k, v in pairs(preset) do c[k] = v end
        c.weights = w
        c.label = preset.label .. (state == "half" and " · past the ability hit cap" or " · past the hit cap")
        hitCopies[preset][state] = c
    end
    return c
end

----------------------------------------------------------------------
-- Set the active preset by key
----------------------------------------------------------------------
function SW:SetPreset(key)
    VoidBarsGearCharDB = VoidBarsGearCharDB or {}
    VoidBarsGearCharDB.statWeights = VoidBarsGearCharDB.statWeights or {}
    VoidBarsGearCharDB.statWeights.preset = key
    VoidBarsGearCharDB.statWeights.custom = nil
    -- the trinket budget and cached effect values were worked out with the old
    -- weights: redo them, or scores mix the two
    if VoidGear.Scorer and VoidGear.Scorer.RecalcTrinketBudget then VoidGear.Scorer:RecalcTrinketBudget() end
    if VoidGear.EffectValuer then VoidGear.EffectValuer:Invalidate() end
end

----------------------------------------------------------------------
-- List all available presets (sorted by label) — flat list
----------------------------------------------------------------------
function SW:ListPresets()
    local result = {}
    for key, p in pairs(self.presets) do
        table.insert(result, { key = key, label = p.label, note = p.note })
    end
    table.sort(result, function(a, b) return a.label < b.label end)
    return result
end

----------------------------------------------------------------------
-- Class display names (uppercase classFile → user-facing)
----------------------------------------------------------------------
SW.CLASS_DISPLAY = {
    WARRIOR     = "Warrior",
    PALADIN     = "Paladin",
    HUNTER      = "Hunter",
    ROGUE       = "Rogue",
    PRIEST      = "Priest",
    DEATHKNIGHT = "Death Knight",
    SHAMAN      = "Shaman",
    MAGE        = "Mage",
    WARLOCK     = "Warlock",
    MONK        = "Monk",
    DRUID       = "Druid",
    DEMONHUNTER = "Demon Hunter",
    EVOKER      = "Evoker",
}

-- Sort order so the menu lists classes alphabetically by display name
local CLASS_ORDER = {
    "DEATHKNIGHT", "DEMONHUNTER", "DRUID", "EVOKER", "HUNTER",
    "MAGE", "MONK", "PALADIN", "PRIEST", "ROGUE", "SHAMAN",
    "WARLOCK", "WARRIOR",
}

----------------------------------------------------------------------
-- Strip the class name out of a preset label to make a short submenu
-- entry. "Blood DK (Tank)" → "Blood (Tank)". Falls back to raw label.
----------------------------------------------------------------------
local CLASS_LABEL_FRAGMENTS = {
    "DK", "DH", "Druid", "Evoker", "Hunter", "Mage", "Monk",
    "Paladin", "Priest", "Rogue", "Shaman", "Warlock", "Warrior",
}

local function ShortenLabel(label)
    if not label then return "?" end
    local short = label
    for _, frag in ipairs(CLASS_LABEL_FRAGMENTS) do
        -- Remove " <frag> " or " <frag>$" with surrounding spaces
        short = short:gsub("%s+" .. frag .. "%s+", " ")
        short = short:gsub("%s+" .. frag .. "$", "")
    end
    -- Collapse repeated spaces
    short = short:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
    return short
end

----------------------------------------------------------------------
-- List presets grouped by class. Returns:
--   {
--     { class = "DEATHKNIGHT", display = "Death Knight",
--       presets = { {key, label, specLabel, note}, ... } },
--     ...
--     { class = "_DEFAULTS", display = "Defaults",
--       presets = { ... } },
--   }
----------------------------------------------------------------------
function SW:ListPresetsByClass()
    local byClass = {}
    local defaults = {}

    for key, p in pairs(self.presets) do
        local class = key:match("^([^_]+)_")
        if class == "DEFAULT" then
            table.insert(defaults, {
                key = key, label = p.label, specLabel = p.label, note = p.note,
            })
        elseif self.CLASS_DISPLAY[class] then
            byClass[class] = byClass[class] or {}
            table.insert(byClass[class], {
                key       = key,
                label     = p.label,
                specLabel = ShortenLabel(p.label),
                note      = p.note,
            })
        end
    end

    -- Sort presets within each class by their short label
    for _, list in pairs(byClass) do
        table.sort(list, function(a, b) return a.specLabel < b.specLabel end)
    end
    table.sort(defaults, function(a, b) return a.label < b.label end)

    local result = {}
    for _, class in ipairs(CLASS_ORDER) do
        if byClass[class] then
            table.insert(result, {
                class   = class,
                display = self.CLASS_DISPLAY[class],
                presets = byClass[class],
            })
        end
    end
    if #defaults > 0 then
        table.insert(result, {
            class   = "_DEFAULTS",
            display = "Defaults",
            presets = defaults,
        })
    end
    return result
end

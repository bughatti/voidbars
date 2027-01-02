# Changelog

## [2.3.1] — 2027-01-02

- **More accurate gear scores (WoW Forever).** Lines the gear window used to skip or miscount now count:
  - "Increases healing done by up to 42 and damage done by up to 14": healers get the healing, casters the damage (it used to count no healing at all);
  - spell damage for one school ("Shadow spells and effects"): it counts for the classes that cast that school, and nothing for the others;
  - "Attack Power in Cat, Bear and Dire Bear forms": counts fully for druids and nothing for other classes;
  - attack speed and casting speed lines, and Forever's plain "chance to hit / critical strike" lines (ratings that count for attacks and spells);
  - "spell damage and healing, plus more against Demons": both parts count now.
- **Tier 0 and 0.5 pieces with a "Classes:" line** (say "Classes: Warrior") are no longer suggested to a class that can't equip them, like a paladin for warrior plate.
- A hunter's bow is scored by its own damage; for a warrior it only pulls.

## [2.3.0] — 2027-01-01

- **One look everywhere:** the gear window, the rotation key options and its test window, each bar's settings, the keybind banner and the consumables menu have the same rounded navy Void look now.
- **Esc > Options > AddOns > VoidBars** (and its Party & raid frames, Nameplates and Rotation key pages) is drawn in the Void look too, not with Blizzard's tick boxes and sliders.

## [2.2.3] — 2026-12-31

- **Ground spells land at your mouse again after a relog.** When the game reloaded your macros at login, VoidBars no longer recognized its own "@Blizzard" / "@Flamestrike" macros, so a level-up layout change or a relog left the plain spell (with the green circle) on the button. They are recognized again, and the buttons switch back by themselves.

## [2.2.2] — 2026-12-30

- Void minimap button: each addon is listed once, named by what's inside it, and the list of Void addons says which addon each merged one lives in now.

## [2.2.1] — 2026-12-30

- **A part you switch off now runs nothing at all.** With Action bars off (Home), none of its pieces keep working in the background any more: the pet, stance and world-marker bars, the button updates, the suggested-layout and per-spec layout watchers, the damage recorder and the riding-gear check (it still puts back any riding gear it swapped on before, then stops). Less work for your PC when you only use, say, the rotation key.
- **The poison alarm belongs to Action bars now** (it's about your consumables, like the sigil): with that part off it stays quiet. With Action bars on, nothing changes.

## [2.2.0] — 2026-12-30

- **A clear switch for the consumables sigil:** "Show the consumables sigil" (Esc > Options > AddOns > VoidBars, was "Show the Reminder bar") and the same checkbox on the Consumables tab, under Look. Untick it to hide the sigil; your action bars stay.
- **Fixed: with Action bars turned off (Home), the consumables sigil still showed up on screen.** Now Action bars off means no sigil, no consumable bars and nothing of theirs running; the Consumables tab hides with them, like the Bars tab. (Thanks to the player who reported it on GitHub.)
- **Ground spells land at your mouse (new option, off by default):** Blizzard, Flamestrike, Rain of Fire, Hurricane, Efflorescence, Volley, Flare, Healing Rain and Power Word: Barrier drop right where your mouse is in one press, with no green circle and no second click. Their buttons become small macros named @Blizzard and so on; new ranks are used at once. Turn it off and the plain spells go back on your buttons. Esc > Options > AddOns > VoidBars: "Ground spells land at your mouse".
- **Buff food joins the sigil by itself:** with buff food in your bags, a Well Fed entry shows up (click eats it), like scrolls, stones and poisons already did.
- Thinner tooltips: our lines on the game's tooltips sit one under the other and wrap, instead of stretching the tooltip wide.
- Rounded boxes and buttons no longer lose an edge (missing button tops) at some screen sizes.
- Nameplates: "Friendly players: names only" shows the game's own hidden setting.

## [2.1.1] — 2026-12-28

- **Resize any Void box: hold Ctrl + Alt and roll the mouse wheel over it.** It grows or shrinks around its middle, keeps its size and its spot after a reload, and comes back to the same place when you shrink it again next to the edge of the screen. The plain mouse wheel stays the camera's.
- Thin borders and rounded edges no longer get cut off or vanish at some screen sizes (the sigil, the Consumables page).
- Run report: the rotation key's own failed tries are no longer counted as your failed presses.
- **The VoidHub window and its add-on list resize the same way.**

## [2.1.0] — 2026-12-26
- **The Void addons panel (minimap button) is tidier:** VoidMap is one entry, Map & quests, with World map, Quest guide and GPS listed under it, the way VoidBars' parts are.
- Sigil in the Void look: deep navy with an icy-blue rim and a soft inner glow (not the purple haze); "all good" rings icy blue, "covered by someone" a quiet grey-blue; the "click me" ring and the rings of what still needs doing are gold and still pulse; counts sit on their circle.
- Sigil: Shift + click skips what the middle shows for this round (an elixir you don't want on a short run); once everything is set and something comes due again, it's back with it. Right-click also lists what you skipped, to bring it back.
- Sigil: running low and missing are weighed together, cheapest first: a poison or stone running low comes up before a missing elixir.
- Sigil: food found once stays in the Food circle over a /reload (it used to drop out while the game was still loading the item).

- **The sigil replaces the Reminder bar.** One round piece: the middle shows the next thing to do and a click uses it, and around it sits one small rune per kind (poisons, stones & oils, flask, elixirs, scrolls, attack power, food, buffs, from your group). Each rune is lit when up, gold when running out, green when missing, blue when your group covers it, and red on a clash. Under it, one line ("Coat: Instant Poison VI (off hand)", "Kings: click to ask Pala", "All set") and "7 of 9 ready". Drag it anywhere. Its size is in the VoidBars window, and "Show as a bar" brings the old bar back.
- **Your whole list.** The sigil holds up to 30 items (the old bar showed 12, so items past the 12th never reached the sigil).
- **Scrolls: one is enough.** Once a scroll is on, the other scrolls are spares and you get the check. With none on, only your pick (or the first) is suggested.
- **Right-click the middle to pick.** Main and off hand poison, main and off hand stone or oil, and your scroll: "Automatic" or one you carry (or can make). A different poison picked for a hand that has one offers to switch it. Left-click still uses what it shows; Shift+Right-click is the full menu.
- **Cheapest first.** The sigil suggests poisons, then stones, food, scrolls, elixirs, attack power, then flasks, with buffs from others last.
- **Poisons, stones and scrolls from your bags, by themselves.** The best rank of each poison, stone and scroll you carry joins the sigil without adding it (Instant Poison VI, not III; Scroll of Agility III, not II). A weapon holds a poison and a stone at once, so each hand has a poison spot and a stone spot. Each empty spot gets one suggestion: what was last there, else what's on your other hand, else the first you carry. With every spot filled the rest are spares: listed when you hover, never asked for. An x on the Consumables page keeps one off.
- **Out of a poison? It makes it.** When a hand needs a poison you're out of, the middle says "Out of Instant Poison VI: click to open Poisons"; the next click makes 5 (your own click does the craft); the next coats the hand. What you can make is learned the first time the Poisons window opens, and the game's own count is used, so a Legacy perk that needs no reagents works too.
- **Only what you carry counts.** An item you're out of drops out of "N of M ready" and shows as "Out of (buy or make more)" when you hover.
- **Buffs from others start with picks for your class**: everyone wants Kings, Mark of the Wild and Fortitude; physical classes also Might, casters Wisdom and Intellect. Nothing is set to Never for you.
- **Two weapons, two coatings.** A hand with a weapon and no coating counts as missing, so after the main hand it offers a coating for the off hand and puts it there.
- **Where each item counts.** Each item has open world, dungeons, raids and PvP, or one instance only. Out farming, it no longer asks for your raid flask. Flasks start as raids only; elixirs and attack power as dungeons and raids; scrolls and food everywhere; the rest (Thistle Tea, protection potions, Free Action) as dungeons, raids and PvP. It notes where you really use each one and, after a few uses, offers "You've used Flask of the Titans 6 times, all in raids. Set it?"
- **Buffs from other players.** Pick the buffs you want (Kings, Fortitude, Mark of the Wild...) and the ones you never want (Salvation). A wanted buff gets a rune, and a click whispers the player who gave it, or one in your group who can: "Kings please (1:00 left)". It sends only when you click, at most once every 30 seconds per buff, by whisper or party chat. Your own class's buffs are cast instead.
- **Share asks (opt-in, off by default).** When both players turn it on, your ask shows on their sigil ("Vede needs Kings") instead of a whisper. A paladin, priest, druid or mage also sees who in the group lacks their buffs.
- **Consumables page in the VoidBars window.** A side menu with Items & where (what's on your list: "+ Add from your bags" lists the consumables you carry, an x on a row takes it off; a checkbox per place for each item, a "try a place" preview, what it learned), Buffs from others (Want / Never), Asking, and Look (sigil or bar, size, put it back).

- **Prefer the bar? Right-click the middle of the sigil, then More options..., then "Show as a bar instead of the sigil".** The bar is now a smart bar too: Each button still shows its time and how many you carry. A running buff now drains around its icon like a clock, out in the world unused items keep their colour (grey only means "missing" inside a dungeon or raid), a gold shine sweeps the bar when everything is up, and each button tells you what to do:
  - **grey, with that buff's icon on it**: a buff that replaces it is already on you, such as your priest's Fortitude over a weaker Scroll of Stamina. It compares the two values, so a low rank never tells you to skip a stronger scroll.
  - **a grey class icon on it**: someone in your group can give a buff that replaces it.
  - **a red X and glow**: it won't stack with one you have (Winterfall Firewater while Juju Might is up), so using it would replace that one.
  - **USE with a breathing green glow**: it's missing in a dungeon or raid, including a poison gone from one hand. The gold glow now only means "running out".
  - The bar also learns which buffs replace which, from what happens on you (seen twice before it counts).
- **A scroll, elixir or food you use from your bags gets its own button** (marked "new") until it runs out, even when it isn't on the bar. Shift+Right-click keeps it there.
- **Tooltips name the buff the way your buff row shows it**, for items whose buff has another name (Scroll of Agility III shows up as just "Agility").
- **Poison charges** show in the button's corner when the game reports any.
- **A line above the bar** shows where you are and how many are ready. Hover it for what's missing or not needed.

- **WoW Forever, fixed: raid frames showed only a couple of buffs.** The row above each player now shows every rank of the group buffs: Fortitude, Mark / Gift of the Wild, Arcane Intellect / Brilliance, every Blessing (also the Greater ones), Divine Spirit and Shadow Protection first, as many as fit, then up to 2 of Battle Shout, Trueshot Aura, Thorns and the totems on a second line. The frames leave room for both lines.
- **Fixed: "missing your buff" showed on players who had the group version** (Prayer of Fortitude, Gift of the Wild, Arcane Brilliance).
- **WoW Forever rogue: three talent builds instead of eight, one per job.** Combat (leveling); Combat (dungeons + PvP), 21/30/0, the best rogue build in level-60 dungeons; Subtlety (raids + farming), 12/8/31, the best in raids. The battleground Subtlety sets, Farming, Mutilate and Combat 16/35/0 are gone from the list: none of them came out best anywhere. Key 1 still plays those talents if you choose them yourself.
- **WoW Forever rogue: poison alarm.** A raid warning and a sound when a weapon has no poison: entering a dungeon, right after a fight ends (then every 2 minutes while one is missing), and when a poison is down to its last quarter of its charges (at least 15) or 1 minute. A sharpening stone on the same weapon doesn't count as a poison. Turn it off in the settings.
- **New: Run report** (VoidBars window, Runs tab). After each dungeon or raid: your damage and place in the group, each boss with your DPS (kills and wipes), how long a weapon had no poison, time with no press of yours, presses that failed (not behind, out of range, facing the wrong way, no line of sight), and enemy casts that finished or were interrupted, with yours counted. Your last 10 runs are kept. It only shows when you open it; leaving the dungeon prints one line saying it's ready.
- **WoW Forever Combat rogue, key 1:** a second Ambush try from Stealth before Sinister Strike. Talent sets with both Hemorrhage and Blade Flurry get a Hemorrhage rotation.

## [2.0.2] — 2026-12-21

- **WoW Forever, fixed: nameplates show a player's whole name.** Forever names have a first name and a surname; the nameplates showed only the first. They now show both, the way Blizzard's own nameplates do. Mobs and retail are unchanged. (Thanks for the report on CurseForge.)
- **Gear, level 60 rogues: hit is worth what it does for you.** Past about 8% hit your abilities stop missing, but auto attacks keep missing until much higher when you use two weapons (about 27%). Gear scores now count hit at full value under 8%, half from there up to that cap, and nothing past it (with one weapon, nothing past 8%). This changes the upgrade arrows, auction deals and the gear plan.

## [2.0.1] — 2026-12-21

- **A tidier Void addons panel** (the minimap button). VoidBars is one entry, **Bars & combat**, with its parts listed under it: Action bars, Party & raid frames, Nameplates, Rotation key and Gear. Click one to open its tab. The separate Gear and Rotation key lines are gone; every ON/OFF switch is as it was.
- **VoidHub window:** the VoidBars entry is called Bars & combat and says what is in it. VoidFrames, VoidPlates, VoidSequencer and VoidGear no longer show up as addons to get once you have removed them.
- **The panel's right-click menu** for VoidBars only offers Move bars, Keybind mode, Bar settings and Suggested spells while the Action bars part is on.

## [2.0.0] — 2026-12-21

**VoidBars, VoidFrames, VoidPlates, VoidSequencer and VoidGear are one addon now.** They were always built to work together; as five addons that meant five windows, five looks and five updates to keep in step. VoidBars 2.0 is one real addon with five parts: action bars, party & raid frames, nameplates, the rotation key and gear.

- **One window: `/vbars`.** A tab for each part down its right edge, one look everywhere. Every slider has a number box you can type into.
- **Use only what you want.** The Home tab has a checkbox for every part, action bars included. A part you turn off runs nothing, and Blizzard's own version stays. A character that only used one of the old addons starts with just that part on and keeps Blizzard's action bars.
- **Your settings come with you.** VoidFrames, VoidPlates, VoidSequencer and VoidGear 2.0 hand each character's settings to VoidBars the first time it logs in (click bindings, colors and profiles, your rotations and key, your gear plans). Keep them installed until every character that used them has logged in once, then remove them. Your commands still work: `/vframes`, `/vplates`, `/vseq`, `/vgear`.
- **Setups switch everything together.** Dungeon, Raid, PvP and Farming now also keep your party & raid frame and nameplate settings, next to your keys 2-7 and Shift 1-7, gear and talents. Switch them from the Home tab or the rotation key's switch. Each tab's title says what the setup keeps from it.
- **A way back from everything.** The gear panel and the rotation test open where the VoidBars window was, with a "< VoidBars" button back to your tab. Moving bars and binding keys reopen the window when you finish.
- **WoW Forever: the gear plan looks like your character window.** Your own character wearing the plan (with its weapons), a square for every slot, the score, stats and set bonuses beside it. Start from what you wear or the best you can get from the build picker; a Plan / Worn switch shows you as you are.

**Party & raid frames** (were VoidFrames):
- **WoW Forever paladins: new clicks.** Left-click = your cleanse (Purify, then Cleanse once you learn it; target until level 8), right-click = Lay on Hands (the menu until you learn it), middle-click = target. Clicks you set yourself in the editor are never changed.

**Nameplates** (were VoidPlates):
- **Hunter's Mark you can find.** When anyone marks a mob, a big Hunter's Mark with a red arrow sits above that mob's plate, so in a pack of five you see at once which one it is.
- **Mobs that see stealth.** An eye above the plate of a mob with a stealth detection buff: it can spot you in stealth from further away. Only mobs the game itself reports a detection buff on: some mobs (the Blackrock Depths hounds) see stealth without one, and get no eye.
- Both can be turned off in the Nameplates tab (`/vplates`). Where the game keeps a mob's auras hidden from addons, no marker shows rather than a guess.

**Rotation key** (was VoidSequencer):
- **WoW Forever Combat rogue, solo: no stuns on bosses that are immune to them.** Target Grol the Destroyer, Lady Sevine, Archmage Allistarj or Razelikh before the pull and key 1 skips Kidney Shot, which only used up your combo points there.
- **WoW Forever Combat rogue: the solo opener (Cheap Shot, then Kidney Shot) also runs when you're in a group with nobody else in it.** A layer hop can leave you "in a group" of one, and key 1 took that for a real group.
- **WoW Forever Subtlety rogue: an Eviscerate side on the switch.** In Raid (and in Dungeon on Subtlety talents), left-click the switch, or press your mode key, and key 1 uses Eviscerate instead of Death Mark, Rupture and Garrote. It's for targets that are immune to those, like Elder Tangleclaw's totems. It works mid-fight, and goes back to Single Target by itself after the fight.
- **WoW Forever Subtlety rogue (Raid, and Dungeon on Subtlety talents): Rupture stays up, and more Garrotes.** Key 1 now puts Rupture up early and renews it about when it runs out, saves its bigger finishers for Death Mark, and no longer casts Slice and Dice. It also waits for Ghostly Strike, which lets you Garrote without Stealth: before, Hemorrhage spent the energy first and it hardly ever went off.
- **The Dungeon / PvP / Farming / Raid switch is a big square icon now,** easier to click wherever you move it. The icon shows what key 1 runs: a crosshair for Single Target, Blizzard for AoE, your faction's honor badge for PvP, the raid emblem for Raid, a pile of gold for Farming. The activity (Dungeon, Raid, PvP or Farming) sits small just above it, and ST or AoE small just below it. It works the same as before: left-click switches ST / AoE, right-click picks the activity, right-click + drag moves it. Size: Small, Medium, Large (the default) or Huge, under "Look..." in /vseq.
- **The key press light is a border on the switch now,** not a separate square: it lights in your colour while you press key 1 and for a second after.
- **VoidBars:** moving the switch no longer drags the PvP bar along. The bar stays where it was.

**Gear** (was VoidGear): everything in VoidGear 1.4.0, including the WoW Forever gear planner, now laid out like your character window (see above).

## [1.5.0] — 2026-12-20

- **New: the Reminder bar.** Drop on it whatever you need to keep up: flasks, elixirs, food, poisons, sharpening stones, buff spells. Each button shows how long it still lasts and how many you carry, and glows softly from 5 minutes left (you set the minutes in the options). In a dungeon or raid, one you lost by dying glows too. Click to use it again; a poison or stone goes on your main hand, right-click puts it on the off hand. Nothing is suggested: it holds only what you drop on it. Any food on it shows your Well Fed time; right-click the + to add Well Fed by itself (a click eats your best food), another buff that's on you, or to take something off. Poisons and stones are recognized when they're already on your weapons; the odd one the game's data doesn't list shows its time after you've used it once. It starts on the right, level with your Consumables bar; drag its + square to move it, and it stays exactly where you put it. Something you drop on it in a fight shows when the fight ends.
- **Moving VoidSequencer's switch no longer drags the PvP bar along.** Once you move the switch, the PvP bar keeps its own spot right above the 1-7 keys, wherever the switch goes. A PvP bar lying on top of another bar goes back to that spot by itself.

## [1.4.9] — 2026-12-17

- **Raid setup.** A fourth setup beside Dungeon, PvP and Farming, picked from VoidSequencer's menu: its own keys, gear and talents. The first time you pick it with dual spec, it switches to the talent spec none of your other setups use; then you put your raid keys and gear on, and switching away saves them.
- **WoW Forever druid: suggested keys.** Shred, Prowl, the self heals, Barkskin, Bash, Frenzied Regeneration, Dash, Feral Charge, Ravage and Tiger's Fury, then roots, Innervate, Growl and Rebirth. With the Restoration talents (Swiftmend or Wild Growth), the heals and healer cooldowns come first.
- **WoW Forever shaman: suggested keys.** Lightning Bolt (for Maelstrom Weapon procs), the heals, Magma Totem, the party totems, Totemic Call and Call of the Elements, then Frost Shock, Purge and the utility totems, in the order the shamans in our WoW Forever logs press them. With the Restoration talents (Riptide), the heals and healer cooldowns come first.
- **WoW Forever mage: suggested keys.** Frost Nova, Blink, Cone of Cold, Arcane Explosion, Blizzard, Ice Lance and the wand first, then the defensives and cooldowns. Buffs, conjures and portals stay off the combat keys.
- **Riding gear no longer swaps in battlegrounds and arenas.** Mounting there keeps your PvP pieces on. Anywhere else it works as before, and the "Riding gear when mounted" switch in Options still turns it off everywhere.

## [1.4.8] — 2026-12-14

- **WoW Forever rogue on Combat: suggested keys for Dungeon and PvP.** Dungeon gets the cooldowns and utility level-60 Combat rogues press most (Adrenaline Rush, Cold Blood, Evasion, Sprint, Kidney Shot, Vanish, Blood Fury, Stealth, Gouge, Feint, Blind, Expose Armor) and the Mutilate set's stealth openers. PvP keeps the Subtlety PvP keys in the same places, then Adrenaline Rush, Cold Blood and Blade Flurry. Blade Flurry stays off your bars while key 1 casts it (VoidSequencer's AoE, in Dungeon and PvP).
- **The suggested-layout preview now matches what Apply does** for a spell key 1 already casts. It said "keeps Blade Flurry" on a key that Apply then emptied; it now says the spell comes off because key 1 casts it.

## [1.4.7] — 2026-12-07

- **WoW Forever warriors: Demoralizing Shout in the suggested keys.** Every top level-60 warrior tank keeps it up on packs and bosses; Suggest now puts it on one of your keys (VoidSequencer's new warrior rotations leave it off key 1).

## [1.4.6] — 2026-12-07

- **Dungeon, PvP and Farming setups switch your talents too (dual spec).** Each setup now also keeps which talent spec was on when you left it, and switching to it activates that spec first (the game's 5-second cast: stand still), then puts its keys and gear on. Two setups can share one spec: a stealth spec for both PvP and Farming, with your best PvE gear in Farming. If the cast doesn't happen (you moved, a fight started), the keys and gear still go on and chat tells you to activate the talents yourself. Setups saved before this keep the talents you have on when you next leave them.
- **Your keys stay right after a talent switch.** Each talent spec keeps its own action bars, and the game loads them a moment after the switch, over the keys VoidBars had just put on (a Dungeon setup could then be saved with your Primary spec's old bars). The keys now go on once those bars are in, and are checked again a few seconds later; anything the late bars changed is put back, and chat says so. Only the keys are checked again: gear you change in those seconds stays on, and switching away before the check saves the setup's own keys, not the late bars. The same happens when the cast didn't go through and you activate the talents yourself, as chat tells you to.
- **Fixed: gear in your bank no longer drops out of a setup.** A piece that isn't in your bags when you switch (banked to make room while farming, say) can't go on, and leaving the setup then saved whatever you wore in its place. Now it stays part of the setup, and the switch says so ("not in your bags (they stay in the setup)"). If you change that slot yourself, your change is kept.

## [1.4.5] — 2026-12-06

- **WoW Forever rogue: Dungeon, PvP and Farming setups.** With VoidSequencer, its switch now picks Dungeon, PvP or Farming, and each keeps its own keys 2-7, Shift 1-7 and gear: picking one saves the one you leave and puts the other on (out of combat). **What changed:** there's a third setup, Farming, next to Dungeon and PvP. Your Dungeon and PvP setups carry over as they are. Single Target / AoE still never swaps anything.
- **WoW Forever rogue: suggested keys for Farming.** Stealth, Kick, Kidney Shot, Vanish, Evasion, Sprint on 2-7; Gouge, Blind, Preparation on Shift (keys you already have stay where they are); in Stealth Pick Pocket (your own Pick Pocket macro if you have one), Kick, Sap, Distract and Cheap Shot. Evasion's key takes your own macro that casts Evasion and Blood Fury together, if you have one (Blood Fury then goes out with Evasion, saved for the fight you choose).
- **WoW Forever rogue: suggested keys for Mutilate daggers in Dungeon.** Feint, Kick, Kidney Shot, Evasion, Vanish and Blood Fury on 2-7; Sprint, Stealth, Gouge, Blind, Expose Armor and Rupture on Shift. In Stealth, Sap, Kick, Garrote and Distract go on keys 2-5. Keys the layout doesn't fill keep what you put there, such as a bandage.

## [1.4.4] — 2026-12-03

- **VoidHub window:** VoidDungeon is listed as part of VoidMap now (it moved into VoidMap 0.4.0).
- **VoidHub window:** the PvP rank page marks your next rank on its bar; with VoidHonor installed, its voidscout.io sharing switches show there too; a new VoidLayer picture.

## [1.4.3] — 2026-12-01

- **PvP / dungeon setups never save riding gear.** If you switched modes while still wearing riding gear (spurred boots, riding gloves, Carrot on a Stick), the setup could save those pieces and put them back on every time you switched to that mode. Riding pieces are now left out, so a switch keeps what you're wearing in those slots.

## [1.4.2] — 2026-11-30

- **VoidHub window (WoW Forever): no more redrawing over and over.** Its pages redraw only when something they're waiting for arrives. The Quest Book page used to redraw whenever any item loaded anywhere in the game (tooltips, the Auction House), and the gear upgrade pages could redraw every second with a short pause.

## [1.4.1] — 2026-11-29

- **VoidHub window, Start page:** the weather where you are, next to your zone, with an animated sky behind your name: rain, snow, a sandstorm, the sun by day, or the moon and stars on a clear night.
- **VoidHub window:** new pictures for VoidHonor (the battleground box with its capture timers) and VoidChat (the Trade board) on the pages of Void addons you don't have yet.

## [1.4.0] — 2026-11-28

- **PvP setup swap.** With VoidSequencer, switching its key 1 mode to PvP swaps what's on keys 2-7 (your Stealth and form bars too), Shift 1-7 and your gear to your PvP setup; switching back to ST or AoE puts your dungeon setup back. The first time into a mode nothing moves: set it up, and the next switch saves it. Out of combat only: a switch mid-fight swaps when the fight ends.
- **WoW Forever rogue in PvP:** Suggested spells on the Subtlety set keeps it short (Stealth, Kidney Shot, Vanish, Sprint, Evasion, Gouge, Blind, Kick on 3, Sap on your Stealth bar) and leaves the rest of the 14 keys empty, because key 1 does the rest. Group and dungeon tools (Feint, Expose Armor, traps) stay off that set.
- **WoW Forever paladin:** Rebuke is your interrupt on key 3 (Hammer of Justice until you learn it), and long buffs (blessings, auras, Righteous Fury) stay off your 14 combat keys.
- **The suggested-layout popup** only asks on a level-up while leveling, once per plan; never at max level or on talent changes.

## [1.3.7] — 2026-11-25

- **VoidHub window (WoW Forever):** right-click the VoidHub minimap button (or type /vhub) for every Void addon in one window: quests, layers, gear, gold, professions, combat, dungeons and more, each drawn from its own addon, with a Start page for what to do right now. Addons you don't have show a screenshot and how to get them. Shift + right-click opens Copy settings from another character. It comes inside every Void addon: nothing extra to install.

## [1.3.6] — 2026-11-25

- **Suggest cleans up better** (WoW Forever Hunter, and any class with a pet):
  - Key 3 is only kept for your interrupt when your class has one. A Hunter's key 3 now gets a spell like any other key.
  - Your pet's spells (Call, Revive, Mend, Dismiss Pet) stay on the Pets bar instead of also taking a combat key.
  - Leftover copies on your keys come off: a spell that now sits on another key, or a button a VoidBars bar already shows (food on the Consumables bar, Call Pet on the Pets bar), or Tracking (on WoW Forever the minimap button has it).
  - The plan now shows what each key keeps ("keeps Hornwood Recurve Bow") and what comes off, instead of "(empty)".

## [1.3.5] — 2026-11-25

- **Lighter on your computer.** The smart bars (consumables, travel, professions) are rebuilt only when the items in your bags change, not after every fight, every loot or every weapon skill-up.

## [1.3.4] — 2026-11-22

- **Riding gear of any kind swaps.** Gloves with the riding enchant and boots with Mithril Spurs were skipped when they weren't bound (white gear never binds). Now any piece that gives mount speed goes on when you mount and comes off when you get down, whatever its color. Still never on a flight path.

## [1.3.3] — 2026-11-21

- **Fixed on WoW Forever: per-character settings.** The game stopped telling addons your realm's name, so your character's own settings were no longer loaded or saved. They are again, from where they were saved before.

## [1.3.2] — 2026-11-21

- **PvP bar: simpler clicks.** Left-click uses the item (a PvP trinket you wear breaks free); right-click swaps it: on if it isn't, and the piece it replaced back if it is. The button always shows the PvP item, with a small green corner while you wear it.
- **PvP bar: choose what each piece swaps with.** Shift+right-click a PvP item to pick the piece it trades places with (Smotts' Compass for your Golden Banana...), change it any time, or remove it from the bar. It goes in that piece's exact slot. "Whatever it pushes off" stays as the automatic way.

## [1.3.1] — 2026-11-20

- **Fixed: riding gear went on for flight paths.** Carrot on a Stick and the other riding gear now go on only for your own ground mount, never on a flight path or while flying.

## [1.3.0] — 2026-11-19

- **Riding gear goes on when you mount.** Carrot on a Stick, gloves with Riding Skill, boots with Mithril Spurs, or anything that says mount speed: VoidBars puts it on as you mount and your own pieces back when you get down. The riding trinket never takes the place of a trinket you can use. Knocked off into a fight? Your pieces go back the moment combat ends. Turn it off, or add your own riding gear, in Options -> VoidBars.
- **New PvP bar.** Drag anything onto it, like the Random bar. It sits under VoidSequencer's ST/AoE switch, one row of 7 at the size of your 1-7 keys (drag it in move mode to put it elsewhere). If a stance or pet bar already sits there, it goes just to the right of it. Gear on it swaps: click puts the piece on, click again puts back what it replaced. A PvP trinket you're wearing still breaks free on left-click; right-click puts your old trinket back. Weapons switch mid-fight too: click puts the PvP weapon on, right-click puts your own weapon back (with your shield or off-hand). Armor can't change in combat (the game's rule).

## [1.2.0] — 2026-11-16

- **Fixed: spells and shots didn't turn red out of range.** Hiding Blizzard's bars also switched off the game's range check for the same buttons, so VoidBars never heard you were out of range. It now turns it back on for its own buttons and checks again the moment you change target.
- **Mounts grey out where you can't ride** (indoors, no-mount zones), like a spell you can't cast. While you're mounted the button stays normal, since it's also how you get off.
- **The clean layout never empties your bars.** On a class VoidSequencer has no rotation for, the suggestion used to find nothing and clear every key. Now:
  - keys with no suggestion keep what's on them;
  - if nothing at all is found, your bars stay as they are;
  - key 1 only stays free for VoidSequencer when it really has a rotation for your character.
- **WoW Forever: better suggestions for Classic spells.** Raptor Strike, Heroic Strike and Auto Shot now count as damage, and utility from your spellbook (Aspect of the Monkey...) gets a Shift key.
- **New characters:** the world-marker bar shows only in a group (markers can't be placed solo), at the top of the screen instead of mid-screen. The "clean layout" question waits until other first-run boxes are closed.
- **Windows open in front** of the Void windows already open, and come forward when you click them.

## [1.1.0] — 2026-11-13

- **WoW Forever: plain food keeps its own spot on the consumables bar.** On Forever most cooked food makes you well fed (Mithril Head Trout: +20 attack power), and that's the food you eat once for the buff, not between pulls. The bar now keeps a separate spot for plain food:
  - **Raw fish that heal count as plain food** (Raw Sunscale Salmon, Raw Rockscale Cod...). The game files them as cooking materials, so the bar used to skip them.
  - **Carrying none?** The spot shows the vendor food for your level, greyed out (at 35: Cured Ham Steak, Soft Banana Bread or Fine Aged Cheddar, 1,338 health). Click it for the way to the nearest vendor that sells it (with VoidGPS). Casters get the same for water.

## [1.0.13] — 2026-11-12

- **Fixed: a side of a box could be missing**, e.g. the right line of the recipes box and its buttons when the game window is an odd number of pixels wide. Every Void box now always shows all four border lines.

## [1.0.12] — 2026-11-12

- **Bandages on the consumables bar.** The best bandage you can use (your First Aid skill is high enough for it) gets a button right after the health potion.
- **The bar settings window can be dragged and stays where you put it**, even after a restart.
- **Void hub button:** left-click opens one panel with all your Void addons by name, grouped, each with its own on/off switches (it replaces the ring of icons), with a background slider. The hub's info window now stays where you put it.

## [1.0.11] — 2026-11-10

### Fixed (WoW Forever)
- **Key 3 interrupt** with Classic spells (Earth Shock, Pummel / Shield Bash, Kick, Counterspell ...), and tank / healer suggestions follow your group role or stance.

## [1.0.10] — 2026-11-09

- **Fixed: box borders missing a side.** Depending on where a window sat on screen, its left, right or bottom line could vanish. Borders are now exactly one screen pixel and can't round away.

## [1.0.9] — 2026-11-07

- **Fixed: your bars vanished after a /reload in the middle of a fight** (Blizzard's bar showed until the fight ended). The game allows setting up bars while the UI loads, even mid-fight, and only locks that down right after the loading screen. VoidBars waited one extra second before taking over and landed in that lock. It now takes over at once (the wait is only needed the first time, when it copies Blizzard's layout). Tested with two reloads in a fight: the bars stayed.
- **Fixed: the key-routing setup is safe when the UI loads under combat lockdown.**

## [1.0.8] — 2026-11-07

### Fixed
- **WoW Forever: the food button picked the fishing fish again.** Forever's spec data is a placeholder that reports every character as an intellect caster, so attack power food stopped counting as your main stat. On Forever, VoidBars now goes by your class. On retail, a spec answer your class can't have is ignored.

## [1.0.7] — 2026-11-06

### Fixed
- **The food button picks the useful buff food.** It went by item level and stack size, so a fishing-skill fish could take the button over an attack power one. Buff food is now ranked by what the buff does for your character: your main stat (strength, agility or intellect, from your spec or class) first, then other combat stats, then stamina or spirit, and fishing or swim-speed buffs last.

### Added
- **WoW Forever** support.

## [1.0.6] — 2026-11-03

### Added
- **Macros on the Random, Travel and Professions bars.** Drag a macro from the macro window onto the bar. It shows the macro's icon, and for a `#showtooltip` macro the cooldown and tooltip of the spell or item it would cast. Macros are kept by name, so a renamed or deleted macro drops off the bar.

## [1.0.5] — 2026-11-02

### Changed
- **Settings are per character.** Each character keeps its own VoidBars settings, and a new character starts with the settings of the one you played last, so nothing resets when you update. Right-click the Void hub icon by your minimap and pick **Copy settings from...** to take another character's settings for one Void addon or all of them. That now includes the look (keybinds shown, colors, glow, fade opacity).

## [1.0.4] — 2026-11-02

### Changed
- **Each character keeps its own smart bars.** Mounts, toys and items you drag onto the Travel, Professions or Random bar, and buttons you Shift+right-click away, now stay with that character instead of showing on all of them. Nothing disappears when you update: each character starts with what it showed before, so remove anything that belonged to another character once and it stays gone.

## [1.0.3] — 2026-11-02

### Changed
- **Void hub icon:** your Void addons now pop out in rings around the hub icon, fanning away from the minimap, instead of one long column. The pop-up also works while another addon moves or fades the minimap.

## [1.0.2] — 2026-11-01

### Changed
- **Void hub icon:** the list of Void addons is up to date (adds VoidGather and VoidSweep, refreshed descriptions).

## [1.0.1] — 2026-10-30
- The Consumables bar keeps plain food and water at max level, not only while leveling, so you can top off between pulls without spending buff food. Mage food (Conjured Mana Bun) counts as well. They sit at the end of the bar.

## [1.0.0] — 2026-10-30

First public release.

### Action bars
- Takes over Blizzard's 8 action bars and copies your current layout (Edit Mode included) on first login.
- Cooldown swipes and numbers, charges, item counts, keybinds and macro names that work with Midnight's combat rules.
- Red when out of range, blue when out of resource, proc glow.
- The main bar pages for forms, stances and stealth (rogues: real Stealth and Vanish only, never Shadow Dance), vehicles and skyriding. Steps aside while the game shows its own vehicle or quest bar. Has its own leave-vehicle button.
- Pet bar, stance bar and a world-marker bar (`/vm`).

### Layout
- Move mode, per-bar settings (buttons, per row, size, spacing, when it shows) and fade out of combat with your own opacity.
- Optional separate layout for each specialization.
- Copy another character's layout.

### Smart bars
- Consumables, Travel and Professions bars that fill themselves from your bags and spellbook. Shift + right-click hides a button.
- Pets bar for pet classes: hunter Call Pet per stable slot, Revive / Mend / Dismiss Pet; warlock demon summons; Frost mage Water Elemental. It starts above the Travel bar.
- Random bar: an empty bar for anything you drag onto it (mounts, toys, items, spells). It starts under the Travel bar.

### Keys and setup
- Keybind mode: hover a button, press a key.
- One-click 1-7 + Shift 1-7 combat layout, offered on first login.
- Suggested spells for those 14 keys, ranked by your own damage from Blizzard's damage meter.
- Profiles: save and restore every button, the layout and your keys.

### Combat
- Loaded mid-fight, VoidBars says it's waiting for combat to end (including a pet still fighting) instead of silently showing Blizzard's bars.
- After every fight it checks its bars are in charge and puts them back if something knocked them loose.
- The options window opens when combat ends if you click for it mid-fight.

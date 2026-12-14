# Engenhoca

## 1.0.6

- Items — **Disenchant on tooltip**: new option under *Items → Auction* (**Don't show** by default, **Enchanters only**, or **Always**) showing Classic / WoW Forever disenchant drops, `%` chances, unit AH prices, expected total value, and whether disenchanting beats auctioning or vendoring — with a live interactive tooltip preview right in the settings card.
- Combat — **Per-spec profiles**: *Cooldowns*, *Procs & DoTs*, *Interrupt*, *Highlight bar*, and *Screen art* are now saved separately per active talent tree / Dual Spec in WoW Forever.
- Combat — **Procs, DoTs & Highlight bar**:
  - Fixed *Missing on target* DoTs (e.g., Flame Shock) and *Yours, active* target debuffs (e.g., Stormstrike) not triggering in combat on WoW Forever.
  - Proc and DoT highlights now stay hidden while the ability is on cooldown and light up as soon as it is ready to press (also fixed lingering cooldown numbers on hidden *Only when lit* buttons).
  - Click any skill square in *Procs & DoTs → Your rules* to enable/disable individual abilities inside a combo rule without deleting it.
  - Fixed real drag-and-drop icon reordering in *Highlight bar* with a floating icon following the cursor.
  - Updated Druid *Omen of Clarity* to support all specs and added *Mangle* to Druid target debuffs for WoW Forever.
- Combat Text: fixed other players' damage and enemy heals showing when *Others' numbers on your target* is unchecked (both in groups and when solo targeting mobs fought by other players in the open world).
- Automation: fixed *Sell junk (grey items)* aborting on vendor open, and added **Skip repeatable quests** (on by default) so repeatable/daily turn-ins are never auto-accepted or auto-turned-in.
- Chat & Translations: fixed shortened channel tags dropping General/Trade/LocalDefense messages, added `NL`/`S` channel tags, and improved PT/EN/ES plurals and common verbs.
- Travel ("Take me to"): auto-connected inter-zone road exits and town bridges so multi-zone routes follow real roads instead of cutting straight across mountains.
- Community: added official Engenhoca Discord (`https://discord.gg/w2Qma9xNk4`) and automated release announcements.

## 1.0.5

- Combat — Highlight bar: the interactive icon preview now reflects your exact live layout (**Right / Left / Below / Above**, **Together / By group**, and **Same size / Smaller**) and clearly indicates click/drag reordering, with cleaner button alignment.
- World Map: **On top of the zone** level labels now show only a compact, discreet level range (e.g. `53-60`) so they no longer clutter the continent map (hovering still shows full zone info).
- World Map — **WoW Forever** zones: added level & fishing ranges for **Mount Hyjal** (55–60), **Zephras Isle** (1–12), **Riverglades** (35–45), and **Shen'dralas** (35–45).

## 1.0.4

- Frames — **Your bar** (new sub-tab): optional personal health & resource bar (mana, rage, focus, energy) near the center of the screen, with 3 styles (Blizzard, Flat, Stylized), custom colors/sizes, and an option to hide Blizzard's default player portrait in combat (or always).
- Party frames: fixed duplicated buff icons (switched to native `AddAuraGroup`), added duration filter & numeric countdown so healing HoTs/shields like Riptide show cleanly without passive self-buffs, added option to keep Blizzard's party frames visible alongside Engenhoca's, plus customizable mana bar thickness, 3 visual styles (Blizzard, Flat, Stylized), Horizontal/Vertical layout, and cleaner mini-preview.
- Cooldowns & Highlight bar: full **WoW Forever** 9-class audit — added Shaman totem tracking (`GetTotemInfo`), Forever custom talents/buffs (e.g., Warrior *Reckless Swings*, Paladin *Seal of Fury / Templar's Bulwark / Oath of Light / Light's Vigil*), maintenance debuffs in Procs & DoTs, separate cap for reminders (up to 10), categorized reminder picker (*Buffs & weapon*, *Combat*, *Totems*), custom drag/click button ordering per spec, **Together / By group** row splitting, and optional **Smaller** reminder icons.
- Combat text: expanded HoT and DoT/channeled tick detection for all 9 classes in WoW Forever.
- Macros: live editable macro command box with Reset button, plus Shift+click on created macros to load and edit them.
- Meter: collapsed sword icon tooltip now shows a compact mini-summary with top 5 players, abbreviated totals, DPS/HPS, `%`, and group total.
- Move pieces on screen: translucent Blizzard-style frames, live `(X, Y)` coordinates, arrow-key fine nudging (`1 px` / `Shift = 10 px`), **ESC to cancel** and revert accidental moves, and a one-click **Game Edit Mode** shortcut button.

## 1.0.3

- Upgrades: Dual Wield support evaluates one-handed weapons for both **Main hand** and **Off hand** (Warrior, Rogue, Hunter, Death Knight, Enhancement Shaman) across the Upgrades list, Auction House, and quest rewards.
- Upgrades: new armor-type filter button in the panel header (defaults to your class's best armor; click to include lighter armors like Leather or Cloth).
- Upgrades: global item tooltips now show where equippable items come from (dungeon boss/quest via Forever Dungeon Journal, world quest/drop/vendor via Questie, and Auction House availability) plus `%` upgrade vs. your equipped gear — including both Main hand and Off hand `%` for one-handed weapons.
- Party frames: new option to show your active buffs (up to 3 icons with cooldown sweep, e.g., Riptide, Renew, shields) directly on party bars.
- Combat text: animated numbers now properly display healing-over-time (HoT) and damage-over-time (DoT) ticks in groups.
- Chat translation: customizable preview bar font size, padding, and highlight color (White, Gold, Green, Cyan).
- Cooldowns: "Remind buffs" now lists known buffs for all classes (including Warrior buffs) immediately, even before casting them out of combat.
- Settings UI: fixed button and label overlaps in Map, Take me to, Automation, and Nameplates pages.

## 1.0.2

- Clean package rename: the addon folder, manifest (`Engenhoca.toc`), SavedVariables (`EngenhocaDB`), internal frames, and slash commands (`/engenhoca`, `/eng`) are now fully unified under **Engenhoca**.

## 1.0.1

- Combat text: the animated numbers are livelier (they pop in, hop, bounce or burst; crits burst huge, shake and flash; big hits come out bigger), a new "Bounce" motion, and four new fun fonts that also work for the game's own numbers.
- The text over you (middle of the screen) can be Animated too: damage and healing you take, dodges and misses, entering and leaving combat, with the same fonts and motion.
- Animated numbers now show your heals on group members, popping out of their frame (or nameplate).
- Animated numbers in a group show only your hits (matched to your weapon swings and abilities when the game hides the combat log); a new option shows your friends' hits too, smaller and gray.
- Chat: much more natural EN/ES/PT translations — context-aware word disambiguation, multi-word noun-phrase chunking, proper subject conjugation for modals (`we gonna`, `they wanna`, `we should`), question auxiliaries (`did someone...`), quantifier agreement (`some dps`), emoticon immunity (`:D` no longer gets tagged), hundreds of cleaned dictionary entries, and common PT-BR MMO slang.
- History & Records: fixed Warlock/class talent grids stretching out of the window when nodes had slight coordinate offsets, and inspecting any player outside dungeons now also learns their class talent grid layout.
- Move pieces on screen: added **Loot rolls** (`GroupLootContainer`) so you can place group Need/Greed/Pass popups wherever you want (and made the `/loot` history window draggable).
- Bags: opening them for the first time in combat no longer shows empty sections (the item buttons are made before the fight).
- "Take me to": walking legs are measured along the roads, so the route no longer walks you through mountains when a flight is faster (e.g. Ironforge to Menethil Harbor), and the boarding step says where the boat is and where it goes.

## 1.0.0

First public release.

- A fresh install changes nothing in the game. A short guide on the first login shows each part and lets you switch on what you want (/engenhoca guide), with a drawing of each option next to it.
- English, Português and Español, chosen next to the version number (default: the game's language). Playing in English or Spanish, chat messages in Portuguese get a [PT] tag with the meaning in your language.
- In the box: click-casting, character outline, frames and nameplates, cooldowns and procs, combat text, damage meter and history, world map icons and travel arrow, "take me to the nearest", quests, bags, worth, auction house, upgrades, professions and automation.

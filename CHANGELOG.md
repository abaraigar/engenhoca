# Engenhoca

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

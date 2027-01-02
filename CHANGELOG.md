# Engenhoca

## 1.0.74
- Make gold: pick what you want to craft with the new + on each row. The Shopping tab then lists the materials for your picks (minus what you already have), how much you will spend and the expected profit. Crafting takes it off the list. At max skill the Shopping tab uses this list instead of staying empty.
- Make gold: new Listed column with how many units are on the auction house, and an orange warning when there is not enough material for sale. Update the prices once to fill it in.
- Make gold: new "Less competition" order: good profit with few units listed. It uses the usual price when today's is far above it, and your own history (returned goes down, sold goes up).
- Make gold and My profit: hovering a row now also shows the item itself (stats, level, effects) next to the numbers.
- Smoother walking with the quest arrow: the route is now worked out a little per frame instead of all at once, which caused a short hitch (up to 90 ms) every few seconds.
- Boats: walking on deck no longer splits one trip into several. Made-up boats learned this way in the past are ignored, so routes no longer send you to board in the middle of the sea.
- Fixed a rare map error right after logging in.

## 1.0.73
- Auctions that come back: the addon now remembers the price of each auction you post and how many times it returned unsold. When you post that item again, a line shows it under the price, in the addon's Auction view and in the game's own sell window ("At 95g: returned 2 of 3, sold at 88g"), in orange after 2 returns. "My profit" has a new Returned column and now subtracts the lost deposits. Counts from now on, when you take the letters from the mail.
- Performance watch: the addon now keeps an eye on its own weight, using the game's addon profiler. Hover the FPS counter to see it (light, medium, heavy). If it ever gets heavy, it times its own functions for 3 minutes, saves the slowest ones and tells you once. Details: /engenhoca desempenho.

## 1.0.72
- Raid frames: new "Raid" tab under Frames. Raid and battleground frames (up to 40 players) with Engenhoca's look: heal clicks, removable debuffs, range, target and aggro. Groups in columns or rows, size, spacing and position of your choice ("Move pieces on screen"). Off by default; the game's raid frames stay until you pick Engenhoca's.

## 1.0.71
- Battlegrounds: fixed the error that repeated non-stop about 30 seconds after entering. The addon's chat features were interfering with the game's own "players joined the battle" message.
- Chat: the "Friend online / offline" option now covers Battle.net friends only. Hiding the notice for in-game friends and guild members was one of the causes of that error.
- Diagnostics: when a Lua error involves Engenhoca, the addon now saves where it came from (once per error), to track down an error seen in battlegrounds that the game reports without a file or line.

## 1.0.70
- Gathering professions at max skill: the small guide no longer shows what to level, but what makes the most gold. Skinning lists the zones where each mob is worth the most (everything it gives, at your auction house prices), with the mobs on the map and the arrow to the best spot; herbalism and mining list what sells for the most. Same in the "Where to get" map panel.
- Profession guide: fixed the "+10: see all on the map" text that stayed floating below the window.

## 1.0.69
- Professions: Darkmoon Faire vendors (Lhara and others) no longer count as regular vendors. Prices and profit use the auction house, the arrow no longer leads to an empty spot, and the tooltip shows when and where the faire opens.
- Professions: vendors now follow what was really seen in WoW Forever. A vendor that was opened and did not have the item is no longer suggested (Edna Mullby does not sell Rune Thread, for example), the arrow prefers confirmed vendors when the list had mistakes, and the tooltip marks who is not confirmed or may be sold out. The addon now ships with 105 vendors checked in the game.
- "Make gold": recipes that need a camp station (Sewing Machine, Tanning Rack, Spinning Wheel, Loom, Master Forge) now include its price in the cost and tell you to buy it at the auction house.
- New "My profit" view in the auction house Professions tab, next to "Make gold": what you really crafted and sold, with average profit, the profit expected when you crafted it, the trend and what is still unsold. It records by itself, from now on, when you craft and when you take the auction money from the mail.

## 1.0.68
- Chat translator: fixed wrong translations found in real dungeon chats, both ways ("vamos voltar", "estou por vocês", "tem problema pra você?", "desculpa atrapalhar"; "3 bosses left", "after the boss kill", "we gonna pull", "can i join mate?", "full clear?").
- A group member's name is kept as a name even in lowercase ("esperar o metal" = "Wait for Metal").
- The translator now warms up right after login, so the first chat message and the first typed letter no longer cause a small hitch.
- "Make gold": opening a recipe you don't have now shows the total needed to start (materials + recipe) and what is left after the first sale.

## 1.0.67

- Chat translator, English to Portuguese: rewritten. It now reads the whole sentence with English grammar (who does it, tense, negatives, questions, conditions) and writes it in natural chat Portuguese, instead of swapping word by word. Example: "if he isnt back in two minutes we replace him" becomes "se ele não voltar em dois minutos, a gente troca ele". It also knows many more dungeon expressions.
- Chat translator, Portuguese to English: a few more everyday sentences fixed.

## 1.0.66

- Chat translator, Portuguese to English: rewritten. It now follows English grammar (questions, tenses, negatives, word order) instead of swapping word by word, knows more than 2,500 extra words and expressions, understands chat slang, typos and swear words, and the "Use" preview now shows up whenever you type Portuguese.
- New: the auction house Professions tab now has "Make gold" next to "Shopping" (it opens by itself for a profession at max skill). For each profitable craft it shows material cost, sale price, sellers and profit, how much the sale price and the materials went up or down against their usual price, and the last 10 days as small bars. Sort by best profit, sale rising or materials falling. Prices are kept per day for up to 30 days, now also for the materials your professions use.
- New: "Make gold". At max skill the profession guide now shows what is most profitable to craft, comparing the materials you would buy now with the auction house sale price (minus the 5% cut), both for recipes you know and for the ones worth learning, with how to get each recipe. Made-up prices are kept out: it counts how many people sell each item (run "Update prices" once), uses the market price instead of a lone listing, and falls back to the usual price when today's is spiking.
- Cooking: the route no longer sends you to a trainer for ranks trainers don't teach. Expert is the Expert Cookbook (Shandrina in Ashenvale / Wulan in Desolace) and Artisan is the Clamlette Surprise quest (Dirge Quikcleave in Gadgetzan), now with the items it asks for.
- Comic frames: your name and the target's name no longer stay blank until a /reload (they were written before the game had finished loading the comic font).

## 1.0.65

- Bags: fixed "Engenhoca tried to perform an action that was blocked" when right-clicking a recipe or another usable item after visiting the bank.
- Profession route: recipes whose pattern needs a specialization you don't have (118 of them, e.g. the Tribal Leatherworking Frostsaber set) or a reputation you haven't reached are no longer suggested.
- Profession data rebuilt from the current WoW Forever build (1.60.1.71619): materials of 217 recipes updated and 6 new recipes added.

## 1.0.64

- The minimized damage meter icon now sits at the bottom edge, just left of the menu and bag buttons, instead of floating above them.
- "Take me to the vendor" now works when the only vendor is on another continent (e.g. Frostsaber Boots pattern in Winterspring): the travel guide plans the trip there.

## 1.0.63

- Screens with a different shape (a 16:10 laptop and a 16:9 monitor): the quest arrow (normal and small), the travel arrow, the quest item button and the meter now keep their distance to the nearest screen edge, so what sits next to the minimap stays there on both screens. Positions saved before keep working.
- Meter: the minimized icon no longer lands on top of the game menu and bag buttons in the bottom-right corner. A position saved on a bigger screen used to fall off the screen and the game pushed the icon into that corner; the window now always stays on screen and above those buttons. Dragging the icon now also saves the place for the current HUD layout.
- `/engenhoca mouse` now also saves what is under the mouse (including art that does not take clicks), so it can be read later.

## 1.0.62

- Diagnostics: when the game blocks an Engenhoca action, the blocked function, time, frame under the mouse and open game dialog are now also saved (last 15), so the cause can be found without the chat line.
- Profession routes, First Aid: past 225 the guide now shows the Triage quest (Doctor Gustaf VanHowzen in Theramore for the Alliance, Doctor Gregory Victor in Hammerfall for the Horde; skill 225 and level 35), with the arrow to the quest giver, and the Expert book at 150 (Deneb Walker / Balai Lok'Wein) instead of sending you to a trainer. When your skill hits the game's cap (like 225/225), the small guide next to the profession window now shows what unlocks the next rank instead of a recipe that no longer gives points.

## 1.0.61

- Chat translation, English to Portuguese: better grammar in the word-by-word fallback. "I'm not / already / still" now read "não sou / já estou / ainda estou", "so confused" reads "muito confuso", "have to" reads "tenho que", past verbs agree with who did it ("eles vieram", "eu morri e corri de volta", "vocês foram"), "-ing" without "are" ("we coming back" = "estamos vindo"), "i've seen" = "já vi", "sair da instância", and "see you" is only a goodbye at the start. New words: ping, coffer, summons, smoke break, lead, how many and more; Spanish: regalos, sastrería, defensas, buzones.
- Chat translation, what you write: the name Engenhoca and the names of your group and guild are never translated, and common expressions now read naturally ("mexendo no addon", "vai no finder e vai fazendo", "final de semana", "acabou a bateria do fone", "temos que se equipar"...).
- Profession routes (all professions): master trainers (the ones that teach Artisan: Brikk, Buzzek, Rogvar, Kylanna, Annora, Daryl Stack, Timothy Worthington, Drakk, Hahrana) are only suggested from skill 200, when they start training you; specialization trainers (Armorsmith, Weaponsmith, Gnomish, Goblin, Dragonscale, Elemental, Tribal) are only suggested if you have that specialization, and their own recipes only enter the route for those who have it. The "Take me to the trainer" arrow now picks a trainer that will train you.
- Travel arrow: fixed two causes of blinking. Walking almost straight at the target no longer flips its color between green and yellow, and when the game loses your position for a moment (zone borders, indoors) or Shortest Path is recalculating, the arrow stays as it was for up to 1.5 s instead of vanishing and coming back.
- Windows no longer mix their pieces when they overlap: the profession guide (next to the profession window) now sits under the bags and bank, the travel arrow sits under every window, and clicking the bags, bank or full route window brings it to the front.
- Bank: fixed "Engenhoca tried to call a protected function" when buying a bank slot with the Buy button or depositing an item with right-click. The Buy button now uses the button the game provides for addons, and closing the bags or the bank through Engenhoca no longer leaves the game's bank state tainted for the next visit.

## 1.0.60

- Bags, "Store materials" at the bank: your own class reagents (the shaman Ankh, mage runes, priest candles...) now stay in your bags.

## 1.0.59

- Upgrades here (the dungeon window): changing your specialization (or the role button) inside the dungeon now redoes the list for the new role, and it opens if the new role has upgrades there.
- Settings: the "Show item levels" option (character sheet) moved to Items & Gold > Upgrades, close to the bag item-level option; the page that kept only the outline and camera is now called "Character" in the menu.
- Professions: a master trainer that turns you away ("not here to teach babies", no list) is noted, and the route stops sending you there: it plans other recipes and only sends you back at the next step (200, then 225). Once he opens his list, the note goes away.

## 1.0.58

- Comic frame style: new "Your name" option (Hide / On the frame), like the Orbs one. It now shows your level next to your name, just like the target.

## 1.0.57

- Chat translation from English rewritten: about 1,800 real chat phrases are now translated by hand into natural Brazilian Portuguese ("BUFF PLSSS" = "buff, por favor", "LF healer for SFK" = "procurando healer para SFK"); new sentences use sentence patterns ("can someone...", "where is...", "WTS/WTB/LF...") before falling back to word by word, and items in brackets stay in the translation. The tooltip says "tradução aproximada" only when part of it was word by word.
- Chat translation: typos in English messages are now understood (thge, shoudl, becaus, inivte...); "ur" before a thing means "your"; better meanings for whisper, mats, left (remaining), too (very), looks like, u mean; dungeon names in Portuguese (Blackfathom Deeps and others).
- Chat translation from Spanish: rogue/picaro = rogue, "me gusta", "listo" = ready, "lo maximo", "espanol" and other fixes.
- Translation of what you write (Portuguese to English): "ja estou", "eu te passo", "nao vai dar", "o meu" (mine), "vou no banheiro", "precisa do", "ta, segue", "tem um boss" and others now read naturally.
- Fixed the Portuguese names of Razorfen Kraul, Razorfen Downs and Shadowfang Keep in the game terms.

## 1.0.56

- Buff reminders: no longer ask for a buff that a scroll or the group version already covers with an equal or stronger effect (e.g. Scroll of Intellect over Arcane Intellect).

## 1.0.55

- Bags: fixed "Engenhoca tried to perform an action blocked..." when using an item from the bags after having closed the bank through the Engenhoca bank window.

## 1.0.54

- Fishing: when you put the pole away, the session summary now shows in a small card (fish, minutes, value, value per hour and what you caught) instead of the chat.
- Fishing: the panel can be dragged to move it (out of combat).
- Fishing: the catch counter shows from the first cast, and counting no longer depends on the spell name matching.

## 1.0.53

- Fishing: the panel counts what you catch (and its value) and, when you put the pole away, prints a summary in chat with the total, time spent and value per hour.
- Fishing: fixed the "Back to your weapon" and "put lure on the pole" buttons doing nothing when the game acts on key down.
- Bags: "Free space" now counts only regular bags. Free slots in special bags (quiver, ammo pouch, reagent or profession bags) are shown apart, with a tooltip, since the game says the inventory is full even with room left in them.

## 1.0.52

- Clicks: new "+ New shortcut" row records any click on the example frame, including the side mouse buttons (4 and 5) and combinations like Ctrl + Shift. Works for Allies and Enemies; recorded rows have an X to remove them.
- Clicks: a warning icon shows when the same button is also used in the game's Key Bindings.
- Clicks: importing the game's click bindings now also brings buttons 4/5 and key combinations.

## 1.0.51

- Fixed a script error popup on every cast (e.g. Frostbolt) when the dispel button was shown: its cooldown check tested a secret value.

## 1.0.50

- Dungeon history and records now show only the character you are logged in with (the dungeons of your alts no longer mix in). "New record" alerts also compare only with that character's records at the same level. The texts now say the account keeps the last 40 dungeons (they said 100).
- Buff reminders cast the highest rank you know, even when an old rank is on your action bars (Arcane Intellect rank 1 gave only +2 Intellect). Ranks are linked by spell number, because in Portuguese WoW Forever some ranks have different names ("Inteligência Arcana" for rank 1, "Intelecto Arcano" from rank 2), and a buff of any rank now counts as having it.

## 1.0.49

- Chat translation, reviewed with 3,000 real messages from the chat notebook. What you type (Portuguese to English): questions now come out in English order ("você quer?" = "do you want?", "consegue fazer?" = "can you make?", "você é tank?" = "are you a tank?"), verbs agree with "you/we/they" ("you want", not "you wants"), "him/me" after a verb ("vamos invocar ele" = "let's summon him"), "an item", and about 120 everyday group expressions ("falta só 1 tank" = "we just need 1 tank", "já volta" = "will be right back", "pois é" = "yeah"). If you already wrote in English or Spanish, there is no preview translating it again (it used to turn "to share" into "I'm share").
- Chat translation, what you read: short English and Spanish messages are recognized more often ("he gives another quest", "algun mago me hace portal"), and Portuguese ones like "vamos matar ele" no longer get a Spanish tag. Enchanting ads read better ("+16spellpower" = "+16 poder mágico", "mats" = "materiais"), "we'll" typed as "well" ("well pull" = "vamos puxar"), Spanish city names (Ventormenta = Ventobravo, Forjaz = Altaforja) and words like "susurra", "invi", "hacemos".

## 1.0.48

- Professions: Engenhoca now takes notes on every vendor you open: what it sells, the price and the stock (unlimited or how many are left). The game data from Questie is incomplete in Forever (Coarse Blasting Powder listed only far-away vendors, while Stormwind has 4). Vendors you visited now show up in "Sold by", with the stock next to the zone, and the arrow can take you to them. When every vendor of an item has limited stock, the route counts on the auction price for it. The notes are kept for the whole account and will be bundled into future versions for everyone.
- Professions: a recipe scroll you still need now comes first in the list (small guide and route window), with its price and the same click as the materials: with the auction house open it searches for the scroll; without it, the arrow takes you to who sells it.
- Professions (Alchemy): the Discolored Healing Potions are taught by a special trainer in Forever, not the alchemy trainer: Odd Child in Moonbrook, Westfall (Alliance) or Apothecary Renferrel in the Sepulcher, Silverpine Forest (Horde). The route now says so, with the right skill to learn them (85, 135, 175, 230, 250), and "Take me to the trainer" goes to them. Opening that trainer no longer confuses what Engenhoca notes about the regular alchemy trainer.
- New fishing helper: a small panel shows up when you equip a fishing pole. It suggests the best lure in your bags (click puts it on the pole) or, with none, the best one to buy and the nearest vendor. Standing still with the pole, Space casts and, with the bobber in the water, reels in; moving or in combat, Space jumps again. From the first cast until you move or take the pole off, ambient sound and music are muted so you hear the bobber, then they come back as they were. A button equips again the weapon you had before the pole, and it flashes if you enter combat holding the pole. Options on the panel gear; turn it off in Professions. You can move it with "Move pieces on screen". On a fresh install it starts off, like everything else that changes the game: the first-login guide now asks about it (Money step, "Fishing helper").

## 1.0.47

- Action bars: fixed an invisible spot over the bottom-left buttons that blocked their tooltip. Since 1.0.46 the pet and stance buttons sit in the middle column, but the empty box of those bars stayed in the game corner catching the mouse; now it lets the mouse through.
- Professions (small guide by the craft window): materials kept in your bank no longer show as "you already have". They now show in yellow as "N in the bank: take it out", and the bottom line says the materials are in the bank instead of "missing materials" (crafting only uses what is in your bags).
- Professions route: it now uses what you already have first. While a recipe you know is still orange or yellow and your materials (bags or bank) cover it, it comes before the rest of the route, marked "you already have". Before, passing a goal (like 75) made the route switch to other recipes and ask you to buy new things while the materials it had told you to buy were still in your bags.
- Professions route: a recipe scroll kept in your bank now says "it is in your bank" instead of "you have it".
- Professions route window: the scroll bar on the right now works. Drag it, or click anywhere on it to jump there (before it only showed the position).

## 1.0.46

- Pet bar: it now sits in the middle column, where the shaman totems and the warrior stances go, and it moves there again when you call or dismiss the pet (before, it stayed in the bottom-left corner). It also stays there in combat: when a fight starts or ends the game moves these bars back to its own corner, so now each pet and stance button is pinned to the screen on its own (the game only moves the bar box, never the buttons), in one centered row with only the buttons in use. With more than one of these bars, they stack.
- Your frames (Orbs, Split orb, Comic): new "Aggro" warning. When a monster comes after you, the edge of your piece flashes red. "Flash and keep" leaves it faintly red while the monster is on you (it goes away when your pet takes it back).
- Your frames (Orbs, Split orb, Comic): your pet health shows next to you. A small green orb under the left side of your orb (a green bar under the Comic frame), with the pet portrait, above your cast bar. Left click targets the pet, right click opens its menu, and your Click casting works on it (Mend Pet). It hides by itself when you have no pet, even in combat.

## 1.0.45

- Macros: no more "One ability" / "Sequence" switch. Just click the abilities: one makes the usual macro, two or more make a sequence (one per press) and the "back to step 1" options show up.

## 1.0.44

- Macros: new "Sequence" mode (/castsequence). Click the abilities in order (the same one can repeat), reorder or remove them, pick on whom, when it goes back to step 1 (idle for 3-30 s, changing target, leaving combat, holding Shift) and extras (auto attack, stop casting, trinkets). The example explains each press. Ready-made sequences for your class (warrior stance dance for Overpower, shaman totems one per press, rogue combo, DoTs...) only show when you know the abilities.

## 1.0.43

- Rotation: "Missing on you" (Battle Shout, seals...) no longer shows all fight long. In combat WoW Forever hides some of your buffs, so the Engenhoca now keeps its own timer: when the buff ends (read out of combat) or, if you cast it mid-fight, its duration (learned out of combat; 2 min until then).
- Rotation: no more empty square with just the glow. In combat, when the game hides whether a high-priority ability is ready, the next abilities in your priority now sit underneath it in the same spot: whichever the game shows first (in your order) is what you see. The glow also hides with the icon.

## 1.0.42

- Dungeon upgrades window: shorter subtitle ("3 items · role: Damage", singular for one item), the Shift+click hint moved into the item tooltip, and the footer only shows when there are more items than fit, so the window is shorter.

## 1.0.41

- Dungeon upgrades window: when you enter a dungeon, a small window lists the items there (bosses and quests) that upgrade your character for your current spec, with the %. Only opens if there is an upgrade; minimize, close (back next dungeon) or turn it off in Upgrades options.
- Party frames (shaman): your totems on each member, one icon per element with a buff. Lit = getting the buff, dim = too far; nothing when that totem is not down. Works in combat. Option in Party frames.
- Bags: items needed by a quest in your log always go to Quest (even if a profession route also uses them), so you don't sell them by accident.
- Highlight bar: with the orb layout it always docks in the center stack, above the stance/totem row, instead of overlapping the stance buttons (warrior).
- Chat translation: "wat up", "how we doin" and similar slang.

## 1.0.40

- Combat numbers: damage and healing from your totems and guardians now show (e.g. Magma, Searing and Fire Nova Totem, Healing Stream pulses). Before, only you and your pet counted.
- Highlight bar: with party frames on, it stays in the center (below your character, above the totem row) instead of moving above the portrait; the cast bar stacks above it.
- Healer-only party frames: no longer guess "not a healer" when the talent tree is not loaded yet right after login; retries and rechecks on spec change.
- Damage meter panel: "You" is matched by the game's own flag (or your full name), so a party member with the same first name is no longer marked as you.
- Bags: sections renamed to "To level your profession" and "Other trade goods", with a tooltip on each title explaining what goes there.
- Chat translation: many new words and expressions (English and Spanish) from real chat; Portuguese messages are no longer detected as Spanish; fixed "do not" losing its subject, "using" and "não" before feminine words.

## 1.0.39

- Profession route: fixed the cost math that favored a recipe using lots of a material you already had (e.g. Barbaric Harness for 33 crafts). The route is now planned in one pass and what you own counts at its auction value, so it picks the truly cheaper recipes (e.g. Thick Armor Kit, then Nightscape pieces).
- Profession route: the header shows real money: "cost ≈" (or "profit ≈") plus a line with what to buy, what you already have, recipes and what comes back selling the crafted items to a vendor. Steps that pay for themselves show in green with "+".
- Item names: windows no longer show "item 4234"; they redraw once the game loads the name.
- Mini guide (next to the profession window): materials title shows how much is still to buy for the current step, and each material shows its price and where it comes from.
- Vendor items: when a vendor sells the item, its price is used unless the auction is clearly cheaper (under 80%). The tooltip shows both prices.
- Auction house, Professions tab: choose "This step only" or "Up to target"; new "Search next" button walks the shopping list, with a small bar above the auction window while you shop; vendor items go to the end and the footer splits auction and vendor totals.
- Travel: next to a flight master with a known flight toward the destination, the guide now prefers the flight instead of Astral Recall or Hearthstone plus a long walk and boat (time spent flying weighs less when choosing; the time shown is still the real one).

## 1.0.38

- Remind buffs: Water Shield now shows up for shamans. In WoW Forever it is a Restoration talent with a different spell number than in other versions, so the Engenhoca never found it.
- Remind buffs (all classes): any buff of yours that the Engenhoca has seen on you, from a spell you know, is now offered even when it is not on your bars, so buffs with WoW Forever spell numbers are no longer missed. Buffs from other players or your pet, forms and stances, mounts, tracking and passives are left out; your buffs shorter than 2 minutes go to the Combat group. A buff shows up after you have had it once out of combat.
- Class bars: new *Action bars* card with "Don't add new spells to the bars automatically". Checked, the game no longer places spells on your bars by itself, also when you switch specialization (the game's own option, kept by the game).
- Shaman: the totem list is no longer rebuilt every 30 seconds (two TBC totems don't exist in WoW Forever, so it never finished).

## 1.0.37

- Center column: with the Highlight bar in the middle of the screen, the Engenhoca cast bar, the swing timer and the Rotation now stack right above it (bar -> cast -> swing -> rotation) instead of overlapping. Dragging the cast bar or the Rotation to another place keeps your spot.
- Interrupt alert: new "Range" option. "Only in range" (default) shows the alert and plays the sound only when your interrupt (or stun) reaches the caster; if you get in range mid-cast it shows then. "Always" keeps the old behavior, handy to call an interrupt from a teammate.

## 1.0.36

- Rotation: fixed squares that sometimes turned invisible or black. In combat, an ability whose cooldown the game hides is now shown or hidden by asking the game how much cooldown is left (more than the global cooldown = hidden), instead of freezing the last state during the global cooldown, which could keep a ready ability invisible while you kept casting. Each square now hides as a whole layer, so the black background never stays without the icon.
- Highlight bar: rule buttons (like Earth Shock lit by Stormstrike) now light up on the bar also when it is set to show only in combat. The game frame that lights them could only be built while the bar was visible, so it was never built. New `/engenhoca totens` shows what the game reports for each totem slot.
- Quest icons on nameplates: a monster whose quest objectives are all done (like 12/12) no longer shows the quest icon. Questie still lists it, so the Engenhoca now checks that every objective is complete.
- Totems (shaman): a totem you are out of range of now shows dimmed, and lit while you are in range (the game's own buff frame shows it, so it works in combat). Fire totems give no buff and always show lit. The Engenhoca learns which buff comes from which totem out of combat, while you stand near them. Totem timers in combat now use the same small font as the buffs. Empty totem slots no longer show as a green box in combat.

## 1.0.35

- Highlight bar: in combat, reminders of buffs the game hides (like Lightning Shield) no longer stay dimmed after the global cooldown; they recheck resource and cooldown every 0.25 s. Active totems now come first in the totem row, with empty slots at the end.
- Highlight bar: new *Remove debuffs* section (Bar tab, under Remind buffs). Pick an ability you know (Stoneform, Cure Poison, Remove Curse, Cleanse...) and, when you have a debuff it removes (poison, disease, curse or magic), its button shows next to the bar, lit in the debuff color, clickable like the bar. Dimmed when on cooldown or without resource; it hides when the debuff leaves. Works in combat (the game's own debuff frame shows it). Bleeds are not a debuff type in the game, so they cannot be tracked this way.
- Your frames (shaman): your totems now show next to your weapon enchants, with the time left on each (the totem buffs themselves come without a timer in WoW Forever, since they last while you stay close). Right-click a totem to destroy it. Totem buffs no longer show twice (the buff row hides them, since the totem with its timer is right there), and empty totem slots no longer show an empty box. The weapon enchant and totems now sit in a row right above your buffs, starting from the same side.

## 1.0.34

- Highlight bar: buff reminders now remember the real buff (the rank you actually have) and keep their buffs in the recent-buffs list, so the in-combat game frame never loses track of buffs like Lightning Shield.
- Weapon enchant icon: fixed the wrong icon. The Engenhoca learns which spell gives each weapon enchant by watching your casts, and it was also recording unrelated spells cast while the enchant refreshed. Now it only learns weapon imbue spells, cleans the wrong entries at login and picks the right one (highest rank).
- Quests: fixed a stutter when arriving at busy camps and towns. New nameplates are now checked for quest icons a few per frame instead of all at once, and friendly NPCs skip the Questie lookup (it only helps with kill and loot targets).
- Quest arrow: fixed a stutter every ~12 seconds introduced in 1.0.33. The route memory limit was so low that it was cleared in the middle of every recalculation, so all road distances were recomputed each time. The arrow also no longer recalculates its route every 12 seconds while you are standing still.
- New `/engenhoca desempenho`: shows which addons are causing hitches (the game's own addon profiler). `/engenhoca desempenho medir` times the Engenhoca's functions for a few minutes and lists the slowest.

## 1.0.33

- Performance and stability pass (no feature changes):
  - Travel/quest arrow: fixed a memory leak. Each replan kept a big road-distance table for your current position, adding about 12-30 MB per hour with the quest arrow on.
  - Chat translation: the big dictionary is now built a little per frame instead of 77k words at once on the first chat line.
  - Characters without talent points: the spec lookup no longer rescans the whole talent tree dozens of times per second.
  - Action bar and cooldown events are merged into one update instead of one per event (dozens in a row when entering the world or changing forms).
  - Auction house: the end of a full scan is processed in chunks instead of one long frame; item data requests are capped; each browse page no longer parses every saved gear key.
  - HUD: repositioning skips frames already in place, and a guard stops the HUD and the game from fighting over positions.
  - Party frames: threat updates are merged and each event redraws only what changed. Quest icons on nameplates are rechecked only when quest objectives change. Profession plans are rebuilt only when a profession rank changes (not on every weapon skill-up).
  - Combat numbers listen to every unit only when needed; the damage meter reuses its rows (it leaked frames when moving its sliders); custom nameplates are not built while turned off; bag window refreshes less often on cooldown and item-data bursts.
  - Saved data: auction prices not seen in 90 days and price history older than 30 days are pruned; fight history keeps the last 40 dungeons.
- Highlight bar: buff reminders are now always clickable (with click on buffs enabled). Before, a reminder hidden because you had the buff had its click turned off, so if the buff ran out mid-fight (like a shaman weapon imbue) the button showed up but could not be clicked until the fight ended.
- Your frames: right-clicking the weapon enchant icon (shaman imbues, poisons, oils) now removes it. The game's ready-made way to cancel a weapon enchant is broken in WoW Forever, so the icon now presses the game's own buff-frame button for that enchant.
- Highlight bar: in combat, reminders of buffs the game hides (like Lightning Shield) now also show dimmed and without the glow when you lack the resource to cast them or they are on cooldown. Out of combat they keep following your settings.

## 1.0.32

- Highlight bar: buff reminders in combat. WoW Forever hides buffs like Lightning Shield from addons during a fight, does not say when they leave and does not even let addons ask its own buff frame. So in combat the game itself now draws the state over the reminder: dimmed gray while you have the buff, bright with the usual orange glow (a bit smaller, inside the button) when it is gone. Out of combat nothing changes (the reminder only shows when the buff is missing). New `/engenhoca lembretes` shows how each reminder is being shown.

## 1.0.31

- Highlight bar: a buff reminder now lights up again as soon as the buff leaves in combat, even when the game hides it (for example Lightning Shield running out of charges). Before, it waited for the time the buff would last.

## 1.0.30

- HUD: the row of effects above your sphere now starts on the side nearest the middle of the screen and grows outward: yours to the left, your target's to the right. Weapon enchants stay next to where your buffs start.
- Chat: weapon and defense skill-ups, which rise during fights, now pop up when the fight ends (the last one of each skill), instead of never showing with the chat closed.
- Numbers (Animated): new option *When you miss*. Your misses on the target (Miss, Dodge, Parry, Resist...) now show up from the target, in purple; before they never showed in WoW Forever. In a group, only the ones that match your own swings and abilities.
- HUD: the effects beside your sphere and your target's now keep a small gap from the ring instead of touching it.
- Rotation: fixed icons that sometimes turned black, or invisible with only the glow around them, in combat. The global cooldown after each cast no longer counts as a cooldown even when the game hides it, and an icon on cooldown now hides whole (frame and glow together).

## 1.0.29

- Rotation: "Only with ≥X%" now works in combat. The game hides your resource number there, so the icon keeps its place and the game itself only shows it once you reach the minimum (before, it acted like "Only with resource").
- Rotation: "Your abilities" also lists the spells from your spellbook that are not on your action bars (after the bar ones, at the highest rank), so you can pick them, like Heroic Strike. Your macros come last, with their own icon: a macro goes into the rotation as the spell it casts (from #showtooltip or the first /cast, /castsequence or /use).
- Rotation (Warrior): when your target dodges and you are not in Battle Stance, the queue shows Battle Stance in place of Overpower for a few seconds. Switch, and Overpower shows up by itself (the game only allows it in Battle Stance). If you use a macro for it (for example /castsequence with Battle Stance, Overpower and Berserker Stance), the queue shows the macro key. Spells used only through a macro now show the macro key too.
- HUD: the stance bar no longer stays out of place after you change stance. The Engenhoca puts it back above the center right away, or as soon as combat ends if the game moved it during a fight.
- Rotation: in combat, when the game hides a cooldown and the Engenhoca could not count it from your casts, the game itself now hides that icon while it is on cooldown (before, it showed up as if ready). The global cooldown does not count.

## 1.0.28

- Highlight bar: "Remind buffs" now lists your class buffs and your racial even when they are not on your action bars, at the highest rank you know. In the reminder row, spells on your bars keep their bar order, the others go to the right, and the racial is always last. Find Treasure (Dwarf) is a racial too: it counts as on while it is your minimap tracking.
- Upgrades: rings and trinkets now pick **two**, one per finger / slot. "Ring" compares with the weaker ring you wear and the new "Second ring" with the stronger one, so you see if it pays to replace both (same for trinkets). The same item can go in both unless it is Unique.
- Upgrades: new **lock** (the padlock at the right of each item, where the map pin used to be). A locked piece counts for its slot in **every role**, so you can mix, e.g. tank armor with the damage weapon: lock the weapon in Enhancement, switch to Tank, and the "Stats" view shows both together. Locked pieces get a LOCKED tag and a padlock on the icon; click the padlock again to unlock, use "Unlock all (N)", or just equip the piece (it unlocks by itself). Closing the auction house keeps them.
- Upgrades: the way to a dungeon or quest giver is now on the BOSS / QUEST tag and the place name (hover explains, click marks it on the arrow), instead of the map pin.
- Upgrades: the same item in two auction variants (different appearance or bonus, same name, almost the same stats) shows once, at the lowest price.
- Upgrades: weapon DPS now counts like the game does for melee (14 attack power = 1 DPS); before, a weapon with much more DPS could lose to one with a bit more attack power. Feral druids ignore weapon DPS.
- Upgrades, "1-hand + shield" (or held item / dual wield) with a two-hand weapon equipped: each weapon and shield now shows what the whole swap does (this piece + the best for the other hand, in place of your two-hand weapon), in red when you would get weaker, instead of "+33% vs 0". The same for the off hand when the mode swaps its type (e.g. a shield equipped in the dual-wield mode: the shield comes off).
- Upgrades, the "Stats" view: the weapon line is now "Weapon DPS" and shows your current weapon's DPS with one decimal ("43.5 › 35.8 (-7.7)"); only the main hand counts; long names no longer overlap the numbers; the total can show a loss in red.
- Upgrades, the "Stats" view: new **Melee DPS** line for melee characters: weapon DPS + attack power together (e.g. "90.1 › 94.5 (+4.9%)"), so you see at once if more attack power makes up for a weaker weapon. It uses Forever's rule (14 attack power = 1 DPS) times the damage bonus your character already has (talents, weapon enchant), measured from the damage the game shows on the character sheet; the tooltip shows the bonus.
- Upgrades, the "Stats" view: stats the game doesn't report directly (Defense, ratings, mana per 5 s) now show what your equipped pieces give instead of "—".
- Upgrades, advanced filter: new TOTALS (total health, mana, attack power, spell damage, healing) that add up what is worth the same for your class, a "Sum" mode (e.g. Stamina + Intellect at least 20, from either or both), and a live count of how many pieces match and how many are upgrades.
- Upgrades, advanced filter: new "No raid items (dungeons only)" option, for when you only run 5-player dungeons. The Upgrades window is a bit wider (580) so the filter card fits inside it with two roomy columns, and the card can go down to the bottom of the screen, so it no longer gets squeezed and cut in a short window. The stats drawer opens on the left if there is no room on the right.
- Upgrades: "All" now also includes pieces that only exist in the auction house (world drops, crafted gear) from your last scan; dungeon pieces that are also for sale stay as dungeon pieces, with boss and place. The subtitle says so when it happens.
- Bags: using an item from the Engenhoca bags no longer triggers "Engenhoca tried to perform an action that was blocked". The item buttons now find their bag through a holder frame instead of a value written by the addon, which made the game treat the use as coming from the addon.
- Upgrades: healing gear is no longer overrated. In Forever, healing pieces also give spell damage (a third of the healing) and the game lists both; the spell damage already counts for healing, so a "+15 healing / +5 damage" piece was counted as 20 healing. "Healing" now matches the tooltip.
- Upgrades: the Stats view is now a drawer beside the window. "stats ›" next to the summary opens or closes it, so you see the list and how your character would look at the same time, with the same math as the auction house panel (the old "stats ›" box added up raw numbers and showed different values). The Stats tab is gone.
- Upgrades, checklist ("List" view): "stats ›" shows the stats panel there too (the drawer in the Upgrades window; in the auction house tab the list makes room and the panel opens on the right, inside the window), with the pieces you still need and the same math as the Items view. The one-line "With the whole list" summary, which got cut off and added up raw numbers, only shows when the panel is closed.

## 1.0.27

- Split orb layout "Panel below": the buttons now sit like "More buttons" (1 to 6 on the left and 7 to = on the right of the orb, with bar 2 or the F-key bar right above), with the info panel below.
- Rotation: abilities like Charge no longer show as "(not learned)" when you know them (the game's lookup by name found another spell with the same name; now your spellbook and your bars are checked too). "Out of range" now asks the bar button that holds the ability, the same check as the red keybind, so it also respects minimum ranges like Charge's.

## 1.0.26

- Orbs: the swirl inside every orb (yours, target, focus and the HUD layouts) now turns by the clock instead of the game's animation, so all of them turn at the same speed and angle; the target's orb no longer looks like it spins faster than yours.
- Your frames: the names above the orbs (yours, target and focus) show the full name ("Tio Ed"), not only the first part.

## 1.0.25

- HUD Layouts page: removed "Portrait" and "Target portrait" (they no longer did anything); the Split orb "Layout" and the Souls position now sit right under the layout choice; "Hide the bar's gryphons" sits under "Replace the classic bar", which it depends on.
- Your frames: a target with no real resource (mobs whose rage or energy is always empty) no longer shows an empty resource: on Orbs the small orb hides, and on Split orb the whole orb becomes health (same ring, without the middle bar).
- Orbs: the incoming heal layer no longer pulses on enemy targets (the game hides their heals, so it kept pulsing); on you and allies it breathes slower. New /eng esferas lists what is animating on your orb and the target's.
- Interrupts: two clear rows, "Interrupt with" (casts that can be interrupted) and "Stun with" (casts that cannot), each with the ability you pick among the ones you know (for example Pummel or Shield Bash, and Intercept or Intimidating Shout for Warriors), or "Don't alert".
- Rotation: each ability's resource button now has "Only with resource" (it only shows when you can use it); "Only with X%" also hides it below that, instead of dimming.
- Rotation: "Game's single button" only shows when the game allows its rotation assistant (Forever's server can keep it off); it now says on screen what happened and, if the game does not let it pick up the button, tells you where to find it in the spellbook.
- Your frames (Orbs, Split orb): the effects at the side of the orb hug its round edge instead of floating at the corner.
- Your frames (Orbs, Split orb): new option "Your name" shows your level and name above your orb, like the target's; your buffs move up to make room.
- Orbs and HUD layouts: the combo point dots only show for Rogues and Druids in Cat Form (Warriors and other classes had empty dots above the orb).
- Your frames (Orbs, Split orb): for Rogues and Druids your buffs sit a bit higher, so they never cover the combo point dots.
- Your frames: the golden damage trail of the target and focus (and any frame whose health the game hides) now behaves like yours: it holds while hits keep coming and only drains 0.35 s after the last one, instead of dropping right away.
- Rotation: new "Next:" option for the queue: Lit (as before), Dimmed (the next abilities in gray, so the current one stands out) or Hide (only the current ability, no queue).
- Rotation and Highlight bar: Horizontal and Vertical sliders in their options. The rotation queue and the highlight bar never sit on top of each other: when you drag one (or make it bigger) over the other, the other steps aside and goes back to its place when you move away.
- Rotation: new condition "Priority (as soon as ready)": the ability jumps ahead of all others when ready, and with 2 s left it already shows as the next one with its cooldown running.
- Split orb layout: new "Layout" option. Panel beside (as before); Panel below (buttons on both sides of the orb: 1-12 on the left and bar 2 on the right, info panel at the bottom); or More buttons (no panel: 1-6 on the left and 7-= on the right with the F-key bar right above). In both new layouts bar 3 goes to the left end and bar 4 to the right end, and the trays line up with the buttons.
- Your frames: new "Aura size" option (80% to 150%) for the buff and debuff icons on your, target and focus frames.
- New /eng assist: checks whether the game's own rotation assistant (single button) works for your class and, if it does, puts it on your cursor to drop on a bar.
- Your frames: new "Above you" and "Above target" options: choose whether buffs or debuffs sit above each orb; the other goes to the outer side (left for you, right for the target and focus).
- New "Profile" page: copy all your options as a text (to another computer, account or a friend), paste one to import it, or reset everything to default. What Engenhoca learned (auction prices, history, word notebook, recipes) is kept.
- Rotation: new condition "Only with the ones above on cooldown" for fillers.
- Rotation: new "Out of range" option, like "No resource": show the ability in red (as before) or skip to the next one while the target is out of its range.

## 1.0.24

- Max level: the XP globe and the HUD layouts' XP bars now show the reputation you track ("Show as Experience Bar" in the game's Reputation panel), in its standing color. The globe shows the standing (e.g. Honored) and the % to the next one; its tooltip has the faction, the points and how many are left. With no tracked reputation the bars hide and, in Split Orb, your orb comes back in the globe's place (no empty hole). Below max level nothing changes.

## 1.0.23

- Bank: the **Buy** button for a new bank tab no longer triggers the "action blocked" error. Only the Blizzard interface may buy tabs, so the button now presses the game's own purchase button (the price confirmation is the game's). If the game does not show its confirmation, the game's bank window comes back on screen so you can buy the tab there.
- Auction list: tabards (including the guild tabard) are no longer listed to auction; they are kept.

## 1.0.22

- Your frames: the focus frame now shows its buffs and debuffs, like the target (buffs above, debuffs on the outer side), smaller and fewer (up to 8 buffs and 6 debuffs). Its default spot moved a bit up so it does not sit on the target's debuffs.

## 1.0.21

- Orbs: the incoming heal is now a translucent, glowing light green that breathes slowly while the heal is on its way, under the orb's glass (it looked like an opaque green lid before).

## 1.0.20

- Your frames (Orbs): the focus frame now has its small resource orb too, like the target.

## 1.0.19

- Your frames (Orbs, Split orb): the small resource orb (yours and the target's) no longer fills up in beige when the resource is low. The golden damage trail now starts empty and only follows health.

## 1.0.18

- Your frames and HUD layouts: incoming heals now show on your health orb and bars (and on the target's) as a light green liquid right above your health, like on the party frames. Your own heal is brighter, heals from others are softer.
- Your frames: the **focus** now follows the chosen style (Orbs, Split orb, Comic). It looks like the target frame, a bit smaller (70%), with its cast bar below it, and it hides when you have no focus. Move or resize it in "Move pieces on screen" (Focus frame). The game's focus frame steps aside while a style is on.

## 1.0.17

- HUD layouts: the empty box of the game's main action bar no longer blocks clicks on the bottom action bar buttons.
- HUD layouts: the chat goes back to the bottom-left corner. It only remembers a new spot when you drag it yourself (resizing or the game rearranging the chat no longer saves a position).
- New `/eng mouse` command: lists what is catching the click under the mouse (helps find invisible frames covering buttons).

## 1.0.16

- Upgrades: new **Filter** button (start of the summary line, in the character panel and in the Auction House tab). It opens an advanced filter: require stats (all of them or any of them, each with min and max), weapon minimum DPS and average damage, set pieces only, price per piece (min/max, gold), show also what isn't an upgrade, and sort by upgrade, price or the chosen stats. With it on, each slot lists up to 10 options, so it works as a stat search over the auction scan.
- Upgrades: the item that counts in each slot is now always marked in green (Best value and Biggest upgrade too, not only Spend up to). Only items with a known price that are a real upgrade are picked there.
- Upgrades: ranged weapons weigh by class: the Hunter's bow/gun counts a lot (melee weapon less, Intellect a little), Warriors/Rogues barely (it only pulls), casters value the wand.
- Upgrades: the Filter card now fits inside the window (two columns when there is room, scrolls with the mouse wheel when it does not); sorting follows only the chosen order (items above your level keep their LV tag instead of going to the end); the "stats" box lists every stat that changes, including the ones you filtered for; the mouse wheel scrolls the item list again in the character panel.
- Your frames: new **Frame style** card. Besides the game's frames you can pick **Orbs** (Diablo-like health and resource orbs, each placed where you want, target in an orb of the same size), **Split orb** (one for you, one for the target) or **Comic** (dark comic-book panels with ink outline, a tilted health tag and your name: damage trail, low-health pulse, combat glow, execute mark and threat on the target). All with animated cast bars under the frames (yours replaces the other one), the target's buffs on top and debuffs to the right, and yours either up top (the game's) or on your frame. Works on top of an interface layout (HUD): you choose whether the layout's own you/target bars hide, stay, or give their space to buffs and debuffs. Move them with "Move pieces on screen".
- Combat: new **Rotation** tab. Build your priority list from the abilities on your bars (or let it suggest one for your class and tree), with conditions like "missing on target", "proc" or "5 combo points"; the next abilities show up on screen in a queue that slides right to left. Independent from Cooldowns and Procs. New file: restart the game once.
- Upgrades: the Filter has the damage of your class's schools (Shaman: Nature, Warlock: Shadow and Fire...) and "Items of any level" to plan ahead.
- Bank: the bag slot bar now follows this client's tab-based bank: it no longer shows your reagent bag or the bank itself, and "Buy" buys the next slot.
- Worth: bound gear you can't use, or that is worse than what you wear in every role of your class, is now suggested as Sell; the profession tag shows "have/need"; the column is called "What to do".
- Professions: items the vendor sells cheaper show a vendor icon and clicking them points the arrow to the vendor; the footer no longer overlaps.
- Meter: bars slide smoothly to the new value and numbers refresh 4 times per second in combat.
- Your frames: your **Clicks & Macros** bindings (heal etc.) now work on the Orbs, Split orb and Comic frames: the inside of the orb / the bar takes your clicks, the orb's rim and the portrait keep left = target, right = the game's menu.
- Your frames: on the Split Orb layout, your orb becomes an **XP globe** the same size as the original (purple; blue with the rested bonus, with a dark blue stretch showing how far the bonus goes; details on hover). "Keep" in "Layout bars" brings the original orb back; the other layouts already have an XP bar.
- Your frames: with the XP globe on, the Split Orb panel drops its XP bar (same information).
- Split Orb panel: with your frames style on, the target space becomes a **live fight meter**: the #1 and you (or the #2 when you are #1), with your position on the left; out of combat it keeps the last fight. A small button switches Damage / Healing / Damage taken (right-click: automatic by role).
- Your effects "On the frame" (and next to the game frame): weapon enchants (oils, stones, imbues) now show left of your buffs, with the spell's icon (e.g. Windfury), the time left and a tooltip (right-click removes them); right-click removes a buff; and a new **Buffs shown** choice (8, 12, 20 or all), like the game's buff bar.
- Layouts: the leave-flight / vehicle button now has a fixed spot: left of the totem / stance row, or, for classes without one, left of where the cast bar shows. "Move pieces" still wins.
- Your frames: the "Low health warning" box became a **Low health** choice: No warning, 20%, 35% (default) or 50%. The pulse also stops when you or the target are dead or a ghost.
- Your frames: the **Game** style now has options too: bar numbers (the game's own status text), where your auras go ("On the frame": buffs above the game's frame, debuffs to its left) and a shortcut to Edit Mode.
- Your frames: the red low-health glow no longer lights up at full health when the game hides the health value.
- Orbs: every orb (Diablo layout, gamepad RPG layout, your Orbs frames and the XP globe) now uses the same gold ring as the Split orb. With "Your border and portrait ring" (Class color) on, the ring takes your class color; the target's, with its option, when it is a player.
- Orbs: health is always red (yours and the target's); the target is never colored by class anymore. Rage is now orange so it doesn't look like health.
- Layouts: the XP bar works like the game's: purple, blue while you have rested bonus, with the bonus stretch shown lighter after the filled part.
- Orbs style: your resource is now a small orb attached to your health orb (like the target's), with combo points on the health orb's arc; the pair moves as one piece.
- Your frames: new **Cast bar** choice (replaces the "Cast bars on the frames" box): Below (under each frame), Center (yours is the big bar in the middle of the screen; the target's sits right above it, bigger, to interrupt in time) or, on Orbs and Split orb, Half ring (half a ring that fills bottom to top, with a bright tip, name and time underneath; outside the orb on Orbs, inside facing the other orb on Split orb; gray on the target = can't interrupt).
- Cast bars (bar and half ring): your server latency shows as a red piece at the end of your cast, with the ms.
- Party: "Show a fake one" now appears where the real frames go (above the layout's deck, with room for a full group of 5, the rest of the screen making way like in a real group). Your frames in their default spot move up so a 5-player row never covers them.
- Move pieces: a piece that can be resized shows a small size panel under it when selected (your frames: Health and Resource orbs separately, target the same); the mouse wheel over the piece also resizes it. Right-click puts both position and size back.
- Removed the **Your bar** tab (personal health/resource bar): your frames already show it. The game's own bar under your character stays in the game options (Personal Resource Display).
- Fixes: target cast bar of the gamepad layouts and the cast time/latency on your cast bar no longer test values the game may hide.

## 1.0.15

- Upgrades: new **Weapons** button with only the choices your class can use: Auto, Two-handed, 1-hand + shield, 1-hand + off-hand (held items like orbs and tomes, for casters and healers) and Dual wield. Each hand compares with what you already have of that kind (worn or in your bags), even while you hold a two-handed weapon, and the summary takes out the two-hander or the off-hand piece you'd swap. Classes with a single way to hold weapons don't see the button. Works in the Auction House tab, the character window and the item tooltip.
- Upgrades: a Shaman only gets one-handed weapons suggested for the off-hand when they actually know Dual Wield (or already hold a weapon there); picking Enhancement/Strength no longer assumes it.
- Upgrades: school damage on items ("+64 Nature damage") now counts for casters, weighted by how much your class uses that school (Shaman: Nature, Warlock: Shadow/Fire, Mage: by talent tree...). The stats panel shows each school on its own line.
- Upgrades: items restricted to another class ("Classes: Mage") are no longer suggested or shown as an upgrade.

## 1.0.14

- Tactical (MMO) layout: the deck (you / target) now sits right above your action bars and the Party frames go above it.

## 1.0.13

- Loot rolls (Need/Greed): in every HUD layout (controller ones too) the roll window now sits right above the Target frame.
- Move pieces on screen: with a HUD layout on, the frames now show where the pieces really are (the layout box sits on the HUD, not in the middle of the screen; Highlight bar, Party frames, Cast bar, Tooltip box and Loot rolls show their docked spot). Dragging a docked piece takes it out of the layout's spot for that layout only and keeps it where you dropped it; right-click its frame to send it back to the layout's spot. Cancel (Esc) also puts docked pieces back.

## 1.0.12

- Fixed the keyboard/controller detection from 1.0.11: the game keeps the controller "enabled" even when you play with keyboard and mouse, so the addon thought you were on the controller (controller layouts in the list, FPS box at the top-center). It now looks at what the game actually shows: the classic action bar on screen = keyboard, the controller crosses = controller (vehicles, pet battles and Alt+Z don't count). The same check is used by the HUD layouts, the FPS/ms box and the controller chat.

## 1.0.11

- HUD layouts follow the game's interface style: with the controller interface off you only see the keyboard layouts, and with it on only the controller layouts. Switching between them is automatic and brings back the last layout you used in that mode (or the game default the first time). It only switches after the mode stays the same for about a second, so a quick touch on the mouse or the controller doesn't flip the whole screen.
- FPS/ms box: back to the top-left corner when you play with keyboard and mouse (it only moves to the top-center with the controller interface).
- MMO Cross layout (controller): the Highlight bar (procs/DoTs) moved to the left, right above your portrait, so it no longer sits in front of your character or on top of the cast bar. It follows the portraits up when the chat is in the way.

## 1.0.10

- Controller chat: the typing box stays in its normal place under the messages, and in the controller layouts the chat sits a little higher, so the game's **[A] Send / [X] Channels / [Y] Tab settings / [B] Back** panel fits right under the box instead of covering it (1.0.9 moved the box above the tabs, which made the panel cover the tabs).

## 1.0.9

- **New: HUD layouts** (*Interface (HUD) → Layouts*): reshape your whole interface with ready-made presets that fit around your action bar without covering buttons.
  - Keyboard & Mouse: **Diablo** (two gothic orbs with absorb arc), **Split Orb**, **Elden / Souls** (rune crest + slim bars with a golden damage trail) and **Tactical (MMO)** deck.
  - Controller: **MMO Cross** (FFXIV-style), **Action RPG** and **Cinematic**, built around WoW Forever's native controller hotbar.
  - Health color, numbers, animated liquid, combo points, layout/orb scale, and the option to replace the classic bottom bar (bags and menus parked in the bottom-right corner).
  - Chat, meter, cast bar, party frames, highlight bar, tooltip and loot box find their own spot in each layout, and each layout remembers where you moved them.
- **Controller support in Engenhoca's window**: navigate every page with the D-pad/left stick, A to select, B to go back, LB/RB for sub-tabs, LT/RT for categories, Y to toggle, right stick to scroll (released automatically in combat).
- Controller chat: the input box no longer covers the game's **[X] Channels / [Y] Settings / [B] Back** buttons.
- MMO Cross layout: the highlight bar (procs/DoTs) no longer sits under the cast bar; it moves just above the cast bar and swing timer.
- Settings reorganized into clearer groups: *Screen & Chat*, *Interface (HUD)*, *Clicks & Macros*, *Map & Quests*, *Items & Gold*.
- Chat: profession and skill-up messages can pop up with the chat closed (*What shows up by itself*).
- Bank: new bank bag slots button to equip, swap or buy bag space.
- Party frames: style choice (Classic, Flat, Blizzard, Stylized, or matching your HUD layout).
- Highlight bar: abilities you bound in the *Clicks* tab (e.g. talent heals without an action button) can be tracked too; new *Combat + buffs* visibility.
- Travel ("Take me to"): Thousand Needles and Un'Goro Crater are treated as walled in by cliffs (entered only through their passes), with new road links Thousand Needles ↔ Tanaris ↔ Un'Goro.

## 1.0.8

- **Critical hotfix (combat Lua errors in WoW Forever)**:
  - Quests arrow: fixed `GetUnitSpeed("player")` returning a secret number value in combat and triggering repeated Lua errors (`attempt to compare a secret number value`).
  - Added defensive `issecretvalue` guards across Nameplates, Party Frames, Personal Bar, Combat Text, Blizzard Party coloring, and Cooldowns event handlers.
- Combat — Buff reminders: fixed secret buffs in combat (e.g., *Water Shield*) popping up darkened on the Highlight bar even while already active; buff expiration/refresh timers are now tracked cleanly across combat.

## 1.0.7

- **Major Performance & Memory Optimization** (especially in crowded cities and high-refresh-rate monitors):
  - Travel & Quest Arrow: fixed off-path city quest routing recalculating full continent paths 20x/sec, split lightweight arrow rotation from position/path updates, and skipped player units before querying Questie.
  - Cooldowns & Highlight bar: capped glow pulse animations to ~30 FPS (skipping hidden/native glows), switched full action-bar scans to event-driven updates instead of 4x/sec polling, and cached per-spec config/totem tables.
  - Chat & Translations: deduplicated `TermsFilter` and language detection per `lineID` across chat tabs, deferred full word-by-word translation to hover instead of translating every incoming Trade/General line, optimized UTF-8 lowercase/normalization and dictionary parsing, and switched chat notebook trimming to batched slices.
  - Nameplates, Frames & Combat Log: added O(1) unit lookup and dynamic event registration for nameplates, skipped hidden Blizzard nameplate aura hooks when Engenhoca nameplates are active, restricted Personal Bar and Blizzard Party frame events to unit-filtered events, eliminated per-event closure allocations in `COMBAT_LOG_EVENT_UNFILTERED`, and throttled idle meter/window tickers.
- Frames: added **Game party frames** class-color option (colors health bars and portrait borders on Blizzard's default party frames, with live preview).
- Combat — Procs, DoTs & Buff reminders: proc/DoT highlights, *Only when lit* buttons, and buff reminders now only light up when you have enough mana, rage, or energy to cast them.
- History & Records — **Tank**: added **Aggro %** (default), **DPS**, and **DTPS** ranking criteria, deaths/DPS/DTPS/aggro details in subtitles and tooltips, and widened the value column so unit labels never truncate.
- Bags & Bank: added **Bank total value** (`Auction` and `Vendor`) in the footer of both Engenhoca's Bank window and Baganator's bank view, with a hover breakdown including the Top 5 most valuable items in your bank.
- Items & Auction: permanent dungeon keys/attunements (e.g., *Scepter of Celebras*) are never marked as *Discard*, and class-restricted consumables for other classes (e.g., Mage Comprehension Scrolls) are now classified as *Auction* / *Sell* instead of *Keep*.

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

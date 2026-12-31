# Changelog
## 0.15.0

### Added
- **Export Recorded Data:** a button under Options, Recorded Data (or `/pf export`) shows the trainers, vendors, bankers and disenchant results you recorded as one string to copy and send in for the next version's data. It holds no character names or inventory.
- **Linked Accounts:** link two of your WoW accounts under Options, General, Linked Accounts (or `/pf link <name>`), with a character of each online. Each account then lists the other's characters with their professions, known recipes and cooldowns, kept up to date while both are online. The page shows when each character was last updated, and Unlink removes them.
- **Dedicated Study in Cooldowns:** the Cooldowns window tracks Dedicated Study on every character that knows it. Click its row to cast it when it is ready.

### Changed
- The Cooldowns window closes when combat starts and can't be opened during combat.
- **Game data:** recipe source data updated to the latest forever-db, QuestieDB and ForeverDB.net, with more trainers and vendors seen in game.

### Fixed
- Recipe Scout did not mark a vendor that is a rare spawn. Its row now says "Rare Spawn", and a waypoint asked for again there or in the Sources list moves to the next place the vendor can appear, with the row's arrow and distance following.
- The Disenchanting Mode quick button showed the Enchanting recipes when the window had been minimized in Disenchanting Mode. It now brings the window back in the mode, and puts the window away when it already shows the mode.

## 0.14.2

### Added
- **Rare spawn vendors:** a vendor that is a rare spawn is marked "Rare Spawn", and asking for a waypoint again moves to the next place it can appear. The Skill Up Route does not count on one.

### Changed
- **Not in Forever Yet:** recipes whose only vendor has not been added to the game say so and list no source. For example, Rin'wosho the Trader and the Zandalar Tribe rep recipes he sells.
- **Game data:** recipe source data updated to the latest forever-db, QuestieDB, ForeverDB.net and Drop Tables.
- **Transfer Planner covers the Shopping List:** an item you add to the Shopping List by hand is now planned like a queue material. Your other characters holding it are asked to mail it to the character that added it.

### Fixed
- Transfer Planner rows had no highlight, tooltip or click when the list was long enough to scroll.
- The Mail button now says in chat which items it could not attach because they are not in your bags. It only said so when none of them were.
- Drop chances counted in Forever by the Drop Tables project said "(Classic Rate)". They now show how many were looted in Forever, and a Classic rate that Forever's kills make unlikely is no longer shown.
- A recipe item's tooltip showed the auction price of the item it makes at the auction house and in the mailbox.

## 0.14.1

### Changed
- **Game data:** recipe source data updated to the latest forever-db, with more trainers and vendors seen in game.

### Fixed
- Fixed issue with the addon's character professions table being emptied on logout.

## 0.14.0

### Added
- **Vendor prices with your discounts:** a vendor price is now what your character pays, with the Bartering talent and the Honored reputation discount taken off, at vendors you have not visited too. The Vendor Price line says how much is off. When another character of yours has more points in Bartering, the Shopping List and the vendor's Buy List confirmation say who and what buying there would save.
- **Advanced Market Tool 2.9:** Shopping List costs use what its saved listings would really cost for the quantity, and its merchant prices fill in vendor prices the addon doesn't have.

### Changed
- **Major tooltip overhaul:** every tooltip the addon writes was rebuilt on shared pieces, so the same fact reads the same way everywhere and nothing is said twice.
  - A new Layout page under Options, Tooltips builds each kind of tooltip line by line, with a tab for items, recipes, crates and writs, Shopping List rows and the addon's other windows: drag parts to reorder them, add or remove them, place blank lines, or leave a part to the detail key. It replaces Block Order and the options that only switched a line on or off: a line you had switched off shows again until you remove it there.
  - The addon's lines sit in a box labeled ProfessionsForever. Group the Addon's Lines under Options, Tooltips, General changes its look or turns it off.
  - An item that teaches a recipe says where the recipe comes from and which of your characters know it or could learn it.
  - Sources are listed one to a line under a heading, nearest first. The first few show; the detail key shows the rest.
  - A new key binding, Open Hovered Recipe's Sources, shows the Sources list of the recipe under the mouse in a popup, on any character.
  - The addon no longer repeats an auction price that Auctionator or Blackwater Forever already shows.
  - Vendor Price shows on any item a vendor sells.
  - Held counts, Known By and item counts ("33x Name") are worded the same on every tooltip.
  - Click hints follow the Click Hints setting everywhere, quick buttons and footer cells included, and are blue.
  - Quick button and footer cell tooltips are tidier, with icons and costs in a column.
  - The Transfer Planner says where the sender has an item.
  - The previewer beside Options, Tooltips has crate and writ samples, and its samples are the same on every character.
- **Crafting Queue buys a reagent when that is cheaper:** a reagent you are short of and know how to make is now queued as a craft only when its materials cost less than buying it; otherwise it goes on the Shopping List, and chat says so. The queue checks again on its own as your stock, the Transfer Planner or the prices change. Materials you already hold count as free unless Count Held Materials as Free is unticked. Both options are under Options, General, Crafting Queue, where Buy Reagents When Cheaper turns the price check off.
- **Icons in Recipe Scout:** each recipe's row now starts with the icon of what the recipe makes.
- **Recipe search matches words in any order:** the recipe list's search now finds a recipe that has every word typed, whatever comes between them, so "enchant bracer minor" finds Enchant Bracer - Minor Deflect. A search that finds nothing as typed allows for typos. The suggestions under a search box show the names in full and scroll. The search is cleared when another profession is opened.
- **Vendor materials stay off the auction house:** a material a vendor sells for less than its auction price is no longer put on Auctionator's shopping list or in the recipe panel's Search. A click on its Shopping List row sets a waypoint to the vendor; the auction search is in the row's right-click menu. With Open at the Auction House set to When Something Needs Buying, such materials no longer open the list there.
- **Skill Up Route queue buttons stop at the rank's cap:** Queue Next Step and Queue to Skill no longer queue steps past the cap of the rank you are leveling; queue those after you train. Queue to Skill is now the first of the two buttons.
- **Buy List confirmation shows a proper list:** each item has its icon, its name in its quality color, its cost and its tooltip, with the total under a line. A check box on each item picks what is bought, and an item for another character names who to send it to. The confirmation closes with the vendor's window.
- **Dragged windows follow what they are dropped against:** a Crafting Queue, Transfer Planner or Shopping List dragged and dropped against the auction house, the main window, the mailbox or the bank now moves with that window when it is moved.
- **Shopping List stays at the auction house:** closing the main window at the auction house no longer closes the Shopping List. It stays beside the auction house and closes with it.
- **Minimizing leaves nothing on screen:** the minimized window no longer leaves a bar behind; the Professions key, `/pf` or the minimap button brings it back as it was. Options, General, Main Window has three new settings: Show a Bar While Minimized, Close Instead of Minimizing for Escape and the Professions key, and Reopen After Combat.
- **Game data:** recipe drops updated to the newest forever-db.

### Fixed
- **Vendors that don't sell a recipe:** Kithas no longer lists Formula: Enchant Chest - Lesser Intellect, and Borya no longer lists the Invoker's Mantle and Invoker's Cord patterns. Vendors known only from 1.12 data are no longer marked as seen in Forever.
- **Another player's profession counted as yours:** reloading with a profession from a chat link open could add it to your character until the next login.
- **Recipe Scout over other windows:** Recipe Scout now sits under the game's windows and the bags instead of covering them.
- **Item numbers in the login reminder:** the chat line that says what this character should send could show item:1234 in place of a name.
- **Error in the Sources list:** a recipe sold by a vendor that only Questie lists raised an error when its sources were shown.
- **Error in combat with Disenchanting Mode on:** with the mode left on and the window minimized, picking up loot or using an item in a fight raised a blocked action error. The mode's list now waits for the fight to end.
- **Crude Wax Effigy and Hexed Pendant can be disenchanted:** Disenchanting Mode and the disenchant tooltip left them out. They are now listed like gear, with Luminous Residue as the result.
- **Sources list left open:** the Sources list stayed open with no way to close it after switching to a profession whose list was empty. It now closes with the profession and on a click outside it.
- **Enchant Bracer - Minor Deflect names its quest:** the recipe now lists the Northshire quest Milly Osworth, seen teaching it in Forever, as a source.
- **Crates and Writs in combat:** opening the window in combat could fail with a "script ran too long" error.
- **Skill Up Route queued materials after their recipe:** queuing steps of one recipe from the Skill Up Route could put the crafts of its materials after it on the Crafting Queue. They now go ahead of it.
- **Side windows beside other auction addons:** with Advanced Market Tool replacing the auction house, the side windows opened at the left edge of the screen; they now open beside its window. They also no longer open on top of Polestar's shopping list or Advanced Market Tool's window at the auction house, and dock to the right of them instead.

## 0.13.0

### Added
- **Cost or profit in the recipe list:** each recipe can show what one craft costs or its profit at the auction house in place of the number craftable. Pick it under Show in List in the new View menu above the list, which also holds Row Spacing.
- **Every source of a recipe:** a new Sources button on the recipe panel, at the start of the line that says where a recipe comes from, drops down a list of every trainer, vendor, quest and drop for it. Each one shows its zone, how far away it is, and notes such as a limited supply or its drop chance, and a click on it sets a waypoint to that exact one. A green check marks the sources seen in Forever; a gray ? marks the ones that come from older data and are not confirmed yet. The list follows the recipe you select, and the source line now also counts the other kinds of source a recipe has. A quest shows its level and whether you have done it or have it in your log, and its tooltip lists the profession skill it requires, the quests to finish first and the items to bring. When the recipe's item can be traded and an auction price is known for it, an Auction House row with that price stays at the top of the list, the source line says "Auction:" with it, and a click on the row searches the auction house for the item. A list too long to show whole gets a tab for each kind of source, and shows one kind at a time.
- **Cost and profit in the Crafting Queue:** a queued recipe's tooltip shows what its crafts cost in materials and the profit from selling them at the auction house. The bottom of the window shows what the whole queue's materials cost and the profit from selling what it makes, and its tooltip how much of the materials you already hold and how much is still to buy.
- **Choose the profession quick buttons:** a new list beside Show Profession Buttons under Options, Quick Buttons picks which of the character's professions get a button. Each character keeps its own choice.
- **Recipe Search quick button:** the quick buttons have a Recipe Search button, with a key binding. Show Recipe Search Button under Options, Quick Buttons turns it off.

### Changed
- **Drop chances say where they come from:** a recipe's drop chance now tells whether it was counted in Forever or carried over from Classic. One counted in Forever shows how many were looted for it, such as "Drop Chance: ~1.1% (183 Looted in Forever)"; with fewer than 20 looted it shows the count and no rate; the rest read "(Classic Rate)". A drop counted in Forever has the green check, and boss drops of recipes seen in Forever's dungeons and raids are listed with their measured rates. This shows in the Sources list, Recipe Scout and creature tooltips.
- **Queue tooltip lists are easier to tell apart:** in a queued recipe's tooltip, the headings Missing Materials, Needs From the Bank, Waiting in Your Mailbox and From Your Other Characters each have their own color, and the items under each are set in a little.
- **Quick button order:** Crafting Queue, Transfer Planner and Shopping List now come in the same order as the buttons in those windows, and stay together on one row. With Fixed Rows the buttons now run across each row, not down each column.
- **More recipes say where they come from:** three kinds of source are new. Recipes a quest teaches directly now name the quest and its giver (Restorative Potion, the three Ornate Mithril pieces, Mooncloth Boots, Onyxia Scale Cloak, Smoked Desert Dumplings, Tranquil Mechanical Yeti). Recipes whose pattern comes out of another item say Contained In, with the chance (the Darkrune plans and Runed Stygian patterns, among 65 recipes). Recipe items another profession crafts say Crafted With (Recipe: Goblin Rocket Fuel and Plans: Inlaid Mithril Cylinder, which engineers make), and a click on that line in the Sources list opens the crafting recipe. Lockboxes, junkboxes and other general loot are left out.
- **Game data:** vendors, drops and quests updated to the newest forever-db.
- **Quests that give recipes are recorded:** handing in a quest that rewards a recipe's item, or teaches the recipe itself, is now noted the way opening a trainer or vendor is, so the quest can be confirmed as seen in Forever.
- **Skill up chance beside the icon:** in the recipe list, the skill up chance now has its own column between the icon and the name.
- **Unlearned recipes stand out:** in the recipe list and the Crafting Queue, the icon of a recipe you haven't learned is now gray and dimmed.

### Fixed
- **Reagents no longer jump when a recipe opens:** the reagent cards on the recipe panel used to move down a moment after a recipe was shown, when its description arrived. Room is now kept for the description from the start.
- **Smelt Dark Iron had no source:** the recipe is now listed as a reward of the quest The Spectral Chalice in Blackrock Depths.
- **The two engineering teleporters had no source:** Jhordy Lapforge in Gadgetzan teaches Ultrasafe Transporter - Gadgetzan for free to Gnomish Engineers with 260 skill, and Zap Farflinger in Everlook teaches Dimensional Ripper - Everlook to Goblin Engineers the same way.
- **Heavy Runecloth Bandage priced:** it was given the old trainer price. Doctor Gustaf VanHowzen in Theramore teaches it for free.
- **Reagent Bot listed as a vendor:** a Reagent Bot a player put down is no longer offered as a place to buy anything.
- **Vendors that no longer sell a reagent:** with Questie, a vendor seen in Forever without a reagent was still offered for it, such as Helenia Olden for Rune Thread.

## 0.12.0

### Added
- **Minimize the main window:** a new button beside the gear shrinks the window to a small bar, which can be dragged anywhere and stays where you put it. The side windows that were open hide with it, and the open profession stays open. The + on the bar, a double-click on it or anything that opens the window brings it all back where it was: the window in its own place, and docked, pinned and dragged side windows each return to where they were. The bar and what it remembers are kept through a reload or logout, and Escape leaves the bar alone. Only the window's X closes it now: Escape, the Professions keybind, `/pf`, the minimap and micro-menu buttons, the game closing the profession and entering combat all minimize it instead, so the + brings everything back. A profession the game closed can't be reopened for you, so the window then comes back on the Overview.
- **Side windows snap into place:** a side window you drag now snaps beside, above or below the other side windows, the main window, the mailbox, the bank and the auction house, with its edges in line with theirs, and flush to the edges of the screen. Hold Shift to move it freely.
- **Add a craft to the Skill Up Route:** manually add crafts of a recipe to the route, for something you were going to make anyway, and the route is calculated again around them. Use the Add Craft button in the Skill Up Route window, the new Add to Route button in the recipe panel (it takes the number in Qty, for your own professions below 300), or Alt-click on a recipe in the list. The crafts go first, as early as they can be made, with their materials and tools counted like any other step's. Any recipe that still gives skill ups can be added, also one with a cooldown or one you have yet to find. Each one you craft lowers the number, and Alt-click on the step removes it.
- **Disenchant banner:** after each disenchant, a banner shows the item with its icon, each result with its amount and the auction price of one, and what they are worth in total. It fades after a few seconds, or its X closes it. With Disenchanting Mode open it comes up, a little smaller, in the top right of the item's panel, otherwise near the top of the screen, where you can drag it to move it. Show Disenchant Banner under Options, Disenchanting turns it off.
- **Salt Shaker in Cooldowns:** the Salt Shaker's cooldown is now tracked like a recipe's, on every leatherworker with the skill to use one (250), whether they have a shaker yet or not. Below that skill it is listed in gray.
- **Required skill on cooldowns you can't use yet:** the gray rows in Cooldowns now show the skill the recipe or item takes, in red while your character is below it.

### Changed
- **More trainers and vendors seen in game:** Timothy Worthington in Theramore and several more vendors were visited, so what they teach and sell is current. Red Mageweave Bag is taught at skill 195, not 235.
- **Game data:** recipes, reagents, items and vendor prices updated to Forever build 1.60.1.71542, with its lower reagent counts for several alchemy recipes and its new cooking recipes.

### Fixed
- **Shopping List headers out of line:** under the Forever skin, the Need, Own, Alts, Buy and Cost headers sat to the right of their columns.
- **Fishing gear set left items off:** an item taken off by a slot the Fishing gear set keeps empty wasn't put back on with your normal gear.
- **Bandages from the Theramore doctor priced:** Heavy Mageweave Bandage and Runecloth Bandage were given the old trainer prices. Doctor Gustaf VanHowzen teaches them for free, and the Skill Up Route no longer counts a cost for them.
- **Field Repair Bot 74A had no source:** the recipe is now listed as found at the Schematic: Field Repair Bot 74A in Blackrock Depths, on the ground by Golem Lord Argelmach, which teaches it when used.

## 0.11.4

### Added
- **Shortest Path Forever for waypoints:** waypoints can now go to Shortest Path Forever, which plans the journey there. Automatic picks it after Polestar and before WaypointUI and TomTom, and Navigator under Options, Integrations, Waypoints picks it by name. It marks the nameplate of the vendor, trainer or banker you are sent to.
- **Search in the options:** a Search Options box above the page list finds settings by name, page or tooltip text. Click a result to open its page at that setting.
- **Built-in vendor prices:** what vendors charge for reagents and recipe items is now built in, so vendor prices no longer need Auctionator to have seen the item at a vendor. Opening a vendor notes the prices your character pays there, which then take their place. The Vendor Price tooltip line and the Skill Up Route's recipe prices now work without an auction addon.
- **Advanced Market Tool for prices:** auction prices can now come from Advanced Market Tool. Price Source under Options, Integrations, Auction Prices picks it; Automatic uses Auctionator when it is installed. The Auctionator options page is now the Auction Prices page.
- **More trainers and vendors seen in game:** more of Zephras Isle's trainers and vendors were visited, so what each teaches and sells is current.

### Changed
- **Writs by delivery zone:** in Crates and Writs, the writs under Held and Buy Writs are now listed under the zone they are delivered in. The Zones dropdown at the top sets the order of the zones or turns the grouping off, and Collapse All on the Writs header closes or opens them all.
- **Vendor waypoint button in the Shopping List:** a row whose item a vendor sells now has a waypoint button beside its x. The right-click menu keeps Waypoint to Vendor.
- **Cost breakdown in the Skill Up Route:** hovering a total under the list (To 300) now shows its materials, recipes and rank training, and with Most Profit what the crafts sell for.
- **Bags and bank on a reagent card's tooltip:** hovering a reagent card in the recipe panel now shows Current Bags and Current Bank counts, in the card's colors. The card's count is the two together, and the split was only on the alts badge, which shows badges only when another character holds some.
- **Game data:** recipe source data updated to the latest forever-db and ForeverDB.net.

### Fixed
- **"Waypoint set" for a refused waypoint:** chat said Waypoint set even when the navigator addon didn't take the waypoint. It now says the addon didn't take it.
- **Repair Bot listed as a vendor:** a Repair Bot a player had put down was listed as a vendor for reagents and recipes. It is no longer listed or recorded.

## 0.11.3

### Added
- **Translations:** non-blizzard strings in the addon are now translated for the German, French, Spanish, Italian, Brazilian Portuguese, Russian, Korean, Simplified Chinese and Traditional Chinese clients. It follows the game's language. The translations are machine-made: report wrong lines on Discord or GitHub.
- **More trainers and bankers built in:** 20 more trainers, among them the Junior Mining, Herbalism and Skinning trainers of the starting areas, and 4 bankers were known only with Questie installed. They are now built in, from QuestieDB's data.
- **More trainers and vendors seen in game:** 15 more trainers, among them the ten on Zephras Isle, the Blacksmithing and Herbalism trainers in Dalaran (Alard Schmied and Edward Egan), two Tailoring trainers in Ironforge and the Artisan Enchanter Kitta Firewind, and 37 more vendors. Dalaran's other trainers were visited again, so what each teaches is current.

### Changed
- **Shopping List rows reworked:** a row's clicks are now the same at all times. A click searches the auction house for the item, in Auctionator's Shopping tab when Auctionator is loaded, with how many are still to buy. A click on the Need number turns it into a box: type the new quantity and press Enter (zero removes the item, Escape cancels). Right-click opens a menu with Search the Auction House, Waypoint to Vendor, Change Quantity, Find Recipes and Remove. These replace Ctrl-click, Alt-click, the right-click waypoint and loading a row into the add box, which now only adds. In Crates and Writs, a click on a crate or writ searches the auction house the same way, in place of Ctrl-click.
- **Skill Up Route follows the profession you open:** opening one of your professions now switches the Skill Up Route to it, where it stayed on the profession last picked (so Train Artisan under Tailoring could send you to an Enchanting trainer). The picker at the top still shows any other.
- **Waypoints from the Crafting Queue:** right-click a queued recipe you haven't learned yet for a waypoint to where it is learned, as in the recipe list.
- **Trainer waypoints in any language:** the trainers built in and the ones you recorded are now found by profession on a client in any language.
- **Questie is used for vendors only:** trainers and bankers now come from the built-in data and the ones you have visited, so asking for one no longer searches Questie's database.
- **Game data:** recipe, item and source data updated to the latest Forever build, forever-db, classic-db and QuestieDB.

### Fixed
- **Crafting Queue added thousands of leather crafts:** short of leather, the queue added every leather conversion below it, down to Light Leather. It now adds one, and Leather Conversion Depth under Options, General, Crafting Queue sets how many.
- **Side windows ignored the window scale:** the Crafting Queue, Shopping List, Transfer Planner and the other side windows stayed at full size whatever Scale was set to. They now have the main window's scale. A pinned one keeps its top left corner where you put it.
- **Developer leftovers in item suggestions:** the item box still offered 18 items leftover from development, such as Voidstone (Deprecated) and Hidden Belt (DNT). They are gone.
- **Train Artisan waypoint from the Skill Up Route too early:** clicking a rank you can't train yet (Train Artisan at 150 Tailoring) left out the trainers who ask for more skill than you have, so it went to a trainer who may not teach the rank. It now goes to the nearest trainer who teaches it.
- **Fishing trainer updates:** Warg Deepwater in Loch Modan and Donald Rabonne in Hillsbrad Foothills were never picked for a Fishing trainer waypoint. Fixed.

## 0.11.2

### Fixed
- **Wrong route in chat while flying:** a waypoint set on a flight path or in combat printed Polestar's route to the waypoint before it. The route is now printed once Polestar has planned the new one.
- **Skill bar at 0/0:** clicking a recipe in the Crafting Queue with the profession window closed opened its recipe with the skill bar at 0/0 and a wrong Expected Skill Ups bar. The profession is now opened with it.
- **Recipe Scout stuck on an earlier zone:** an open window that was not pinned kept the zone it opened for when you entered a zone it had already looked at this session, or one with nothing new to learn. An open window now always follows the zone you are in.
- **Trainers inside dungeons:** a trainer waypoint could send you to Annora, inside Uldaman, while another trainer teaches the same rank. A trainer inside a dungeon is now picked only when no other teaches the rank, and comes after the others for a recipe.

### Changed
- **Crafting Queue buttons:** Craft Queue is now at the left, Stop Queue and Stop Craft follow it while a run is going, and Clear Queue stands alone at the right.
- **Recipe Scout source rows:** a left-click on a vendor, trainer, quest giver or creature row now sets the waypoint too, as the right-click does.
- **Game data:** recipe sources, vendors and writs regenerated from the latest forever-db, classic-db and QuestieDB data.

## 0.11.1

### Added
- **Skip a recipe in the Skill Up Route:** Alt-click a step to leave its recipe out, and the route is calculated again without it. Each character has its own skipped recipes. **Show Skipped**, at the bottom of the window, lists them at the end of the route; Alt-click one there to put it back.
- **Training costs in the Skill Up Route:** the route's costs now include training each rank. A Train step shows its price, and it counts in its rank's total and the route's. The prices are built in: Forever's where they have been seen, else 1.12's, marked (Classic Value) in the tooltip. Opening a profession trainer notes what it asks, which then takes their place. Cooking and First Aid's Expert counts the skill book at its vendor price; Artisan is a quest, so it costs nothing.
- **Seen Results and Log in Disenchanting Mode:** two new views beside the item list, picked under Back to Recipes. **Seen Results** lists what your recorded disenchants gave, by kind of item, next to the addon's chances and amounts, in red where they disagree. **Log** lists each disenchant from this version on: when, which character, the item and what it gave.
- **WaypointUI:** waypoints can now go to WaypointUI as well as Polestar and TomTom. Options, Integrations, Waypoints has a Navigator choice: Automatic (Polestar, then WaypointUI, then TomTom) or one of the three.

### Fixed
- **Cooldowns after a computer restart:** a cooldown started before you restarted your computer is read 49.7 days too long by the game. 0.11.0 stopped showing those times but reset them to ready; now the real time left is calculated, so a transmute still running shows its true time. Times saved that way are put right at login on all your characters, so your alts show right before you log into them. The Camp window does the same.
- **Have Main Materials Filter and limited-supply reagents:** in every profession, the filter treated any reagent a vendor sells, or that Auctionator has a vendor price for, as one you can always buy. So it listed recipes whose main materials you don't have when a vendor sells only a few, such as herbs or raw fish. Now only reagents sold without a limit (spices, thread, flux) are left out of the check. Opening a vendor now also notes which reagents it sells in a limited supply.
- **Fishing gear set and the off hand:** a Fishing gear set with a pole in the main hand took your shield or off-hand item off but didn't put it back when you swapped back to your normal gear. It now goes back with the main hand weapon.
- **Fishing gear set Lua error:** putting on a Fishing gear set could raise a Lua error when the game hadn't loaded the pole's details yet, and that same press cast Fishing as well. Fixed.
- **Recipe vendors nearest first:** a recipe sold by many vendors listed only three under Sold by, often not the nearest, and its waypoint went to the first vendor Questie names, even one in another zone. Sold by now shows the nearest three and how many more, and the waypoint goes to the nearest vendor.
- **Skill Up Route changed after you bought its materials:** the route was calculated again at every new auction price and whenever you reopened its window after a skill up, often with different recipes than the ones you had bought materials for. Its steps are now kept once you act on it (see Changed). A route calculated again also stays on the recipe you are partway through, no longer asks you to make parts you already hold, and changes its later steps far less often.
- **Skill Up Route waypoint to a far vendor:** right-clicking a step to learn a vendor recipe sent you to the first vendor in the data that always sells it, not the nearest. It now goes to the nearest, and works for a profession whose window is not open.
- **Skill Up Route and trainer recipes:** the route could tell you to learn a recipe before a trainer would teach it. It should no longer do that.

### Changed
- **Writs are delivered once:** since Forever's hotfix a character can deliver each writ only once, so the writs each character has delivered are now remembered for good. Crates and Writs hides a delivered writ you hold (tick **Show Delivered Writs** in Held to list them, marked Delivered), leaves it out of Buy Writs, the footer and the quick button, and a sealed writ's cost counts the chance of opening one you have already delivered. Writs now show their new reputation, the coin they pay, and the level Expert and Artisan writs need.
- **Skill Up Route totals for every rank:** under the list, the window now shows what it costs from where you are to each rank's cap still ahead (To 75, To 150, To 225, To 300), in two rows, where it showed only the rank you are in and 300. Hovering them says what they assume: the lowest auction prices Auctionator last saw, however many you buy, and an average number of crafts, so the real cost usually runs higher. They are also marked when some of those prices are old (Options, Integrations, Auctionator: Show How Old Auction Prices Are and Prices Are Old After), as they already were when a price is missing.
- **Skill Up Route keeps its steps:** once you queue a step or get a skill up, the route's steps are kept, across reloads and logins, and only its costs follow new prices. Recipes you learn and ranks you train are ticked off without changing the rest. A line above the totals says so, and turns green when a route calculated again would save money (counting what you would still have to buy, so materials you hold weigh against switching). **Recalculate** calculates it again at the prices now. Skipping a recipe also does, and a different Goal gets its own route. Hovering the totals says when the kept route was calculated. The list shows 17 rows to make room.
- **Auction price of vendor recipes in the Skill Up Route:** a step whose recipe a vendor sells now also shows, in its tooltip, what the recipe sells for at auction (Recipe at Auction) beside the vendor's price, when the recipe can be traded and Auctionator has a price for it. Buying it there is often quicker than the trip to the vendor. The route's totals still count the vendor's price.
- **Waypoint to the trainer when you queue a Skill Up Route step:** queuing a step (Queue Next Step, Queue to Skill or Shift-click) whose recipe you still have to learn from a trainer now sets the waypoint to the nearest trainer who teaches it, when your skill is high enough to learn it, and says so in chat. With several such steps it goes to the first. Options, Integrations, Waypoints has a check box to turn it off. Recipes from a vendor go on the shopping list instead; right-click a step for its waypoint, as before.
- **Skill Up Route queue buttons open the Crafting Queue:** Queue Next Step, Queue to Skill and Shift-click on a step now open the Crafting Queue window, showing the character the route is for, and the Transfer Planner when your other characters hold materials it needs, as the recipe panel's Queue button does.
- **Crafting Queue rows:** every row now has a tooltip: the item it makes, as the game shows it, with its icon beside it, then what the queue says about the row and that a click opens the recipe. A row with nothing to report had no tooltip. Clicking a row while the queue is running now opens the recipe when its profession is the one open; for another profession, chat says to stop the queue first, where the click did nothing.
- **Skill Up Route queue buttons near a rank's cap:** a rank to train splits a recipe into two steps, so a skill or two below the cap neither button queued more than the last craft or two. **Queue Next Step** now also takes the steps right after it of the same recipe, past the training. **Queue to Skill** reaches the next rank's cap once you are within 5 skill of this one's. The queue still stops crafting at the cap until you train.
- **Skill Up Route recipes on the shopping list:** queuing a step (Queue Next Step, the rank button or Shift-click) whose recipe you haven't learned and a vendor sells now adds that recipe to the shopping list, and says so in chat, unless you hold it or it is listed already. It comes off the list when you learn the recipe. A recipe that binds when picked up is added too, as a reminder: chat and its tooltip on the list say to buy it from its vendor.
- **Skill Up Route makes parts sooner:** a part a later step needs (bolts, blasting powder, bars) is now planned as made, not bought, from the skill a trainer teaches its recipe at, when making it costs less. The step is marked Learn First. Before, this was counted only once you knew the recipe, so the route's cost dropped and its steps moved after you learned it.
- **Chat notice when a Skill Up Route step needs more crafts:** when a step's planned crafts run out before its skill is reached, the queue adds more, as before, and now says so in chat with your skill and how many it added.
- **Waypoints cycle through the places:** a waypoint to where a recipe is learned, to a profession trainer or to a vendor of an item now says in chat who it leads to and how far that is, and how many places there are. Click again while it stands for the next nearest, and after the last the first again, for when the nearest is somewhere you can't get to.
- **Waypoints clear closer:** a waypoint clears when you reach the distance set in TomTom (Clear Waypoint Distance) or Polestar, and within 5 yards in WaypointUI, instead of at 20 yards.
- **Skill Up filter at 300:** a profession at 300 can't skill up, so the Filters menu's Skill Up choice no longer hides any of its recipes. Its heading reads Skill Up (No Effect at 300) and its choices are dimmed; your choice is kept for professions below 300.
- **Game data:** recipes and items updated to Forever's newest build (1.60.1.71346), recipe sources to the latest ForeverDB.net, forever-db and QuestieDB data, and trainers and vendors to what players recorded in game.

## 0.11.0

### Added
- **Leveling guides:** the Skill Up Route window now shows ProfessionsForever's own leveling route, calculated for your character, and no longer needs SkillUp Forever (its integration is gone). Pick a profession at the top: one of yours, one you have not learned yet (the route and its cost from 1 to 300), or another of your characters'. The route uses the recipes you know, the ones trainers teach and the ones a vendor always sells, counts the skill ups from parts you make on the way (bolts, bars, powders), and shows where each rank is trained. It knows the tools recipes need: a tool you lack is a step of its own before the first recipe that needs it, to buy where a vendor sells it (a Blacksmith Hammer) or to make where your profession makes it (an Enchanting rod, an Arclight Spanner), placed where the craft also gives a skill up. **Goal** picks the cheapest route at your Auctionator prices, the one that leaves the most after selling what you make (Most Profit), or the one with the fewest crafts. The rank you are leveling comes first, with each step's cost, everything the rank takes in total with what you hold, and the recipes to learn. **Queue Next Step** and **Queue to Skill N** put steps on the Crafting Queue, so the Shopping List and Transfer Planner cover a whole rank in one trip; the queue stops such a step at the skill it ends at and keeps it going until then. A step's tooltip shows what its crafts are worth sold to a vendor, at auction or disenchanted (when one of your characters has Enchanting), with the best marked and the step's profit or loss; hover a rank's header for what the whole rank takes and gives back. Click a step to open its recipe, Shift-click to queue it, Ctrl-click for a waypoint to where it is learned, and click a Train step for its trainer. The footer cell and quick button show your next step (Options, General, Main Window and Quick Buttons). The window opens on the profession you last picked, and its footer cell shows that route's next step.
- **Materials You Hold Cost Nothing** (Options, General, Costs; off by default): with it on, Cost to Craft, Profit, the profit sort, Crates and Writs and the Skill Up Route count only the materials you are missing. Off, every cost counts all the materials at their price, since what you hold could be sold instead.
- **Neutral auction house prices:** with Auctionator, a search at the neutral auction house no longer changes costs and profits, which keep your faction's auction house price. The neutral price shows as its own line, with the home price beside it while Auctionator's line shows the neutral one, on Shopping List row tooltips and on the item tooltips of listed or queued items (Options, Tooltips, Prices and Hints, Show Neutral Auction Price). Items only, not gear with a random enchantment. With the Blackwater Forever addon (Options, Integrations), which keeps the neutral prices out of Auctionator and shows both on Auctionator's own tooltip lines, the neutral price comes from it.
- **Recipe drops on creature tooltips:** a creature's tooltip names the recipes you have not learned that it drops, each with its drop chance, following Recipe Scout's Drops setting. Options, General, Recipe Scout, Drops on Creature Tooltips turns it off.
- **Animated Skill Bars** (Options, Appearance, Theme; on for new installs): the skill bar at the top of the main window and the bars on the Overview's profession cards are filled with the game's animated profession art.
- **Skill up strip:** under a recipe's name, the recipe panel shows a bar of its skill up colors by skill: where it is orange, yellow, green and gray, each stretch starting with its skill, a mark at your skill, and a lighter band, with Expected Skill Ups beside the bar, for what the quantity typed should give. Hover it for the ranges.
- **Forever skin** (Options, Appearance, Theme): a new skin drawn with the game's own art: the metal window frame, inset boxes and red buttons. A new install starts on it, with Animated Skill Bars on; an existing install keeps its skin and plain bars.
- **Disenchanting Mode lists the mailbox:** gear waiting in your mailbox is listed under In Your Mailbox, with what it may give and what it is worth. At a mailbox, **Collect from Mailbox** takes the selected piece into your bags, ready to disenchant, and **Collect All** takes every piece listed. With Show Other Characters, your other characters' mailbox gear is listed too. The mailbox is read at each visit, or from Syndicator, which also knows what your characters have mailed since. Filters, Show Mailbox Items hides it.
- **Shopping List at the auction house** (Options, General, Shopping List, Open at the Auction House): the list opens docked beside the auction house and closes with it, Always (whenever anything is on it, even items you already have, the default), When Something Needs Buying, or Never. While the auction house is open, the side windows dock beside it instead of the main window, so they never cover it. A list you opened yourself or pinned stays open.
- **Hide Skill Ups at 300** (Options, General, Main Window; off by default): a profession at 300 shows no skill up colors, chances or counts in the recipe list, the recipe panel and the Crafting Queue.
- **Shopping List, This Character Only:** with the Account-Wide list, a check box beside Reset to Queue lists only what this character's crafting queue needs and what it added by hand, leaving out your other characters' needs. The tracker, the vendor's Buy List button, Export, the Auctionator list and the footer follow, and the choice is kept per character. For this the list now remembers who added an item by hand, and a row's tooltip says so (Added by). What was on the list before this version has no owner and shows for every character. A quantity changed or removed with the box ticked changes this character's part only.

- **Not Discovered Yet:** Forever hides an item until a player has found it. A recipe that makes such an item is now marked Not Discovered Yet in its tooltip and in the recipe panel, where the game shows an item that never loads, and offers no sources or waypoint. The Skill Up Route and Recipe Scout leave these recipes out until the item is found.
- **The other faction's recipes are hidden:** a recipe only the other faction can learn, such as its Faction Banner, no longer shows in the recipe list, Recipe Search, the Skill Up Route or Recipe Scout.
### Changed
- **Crafting Queue, expected skill:** hover the skill text beside the status line ("Tailoring: 141 to 150") for what it means: the skill the queue should take each profession to, with a note when the rank's cap ends it and when queued recipes are not learned yet and so not counted.
- **Crafting Queue and enchants:** when only enchants are left to apply, Craft Queue opens Enchanting on the first one queued, ready for the Enchant button.
- **Crafting Queue and full bags:** when a craft fails because your bags have no room for what it makes, the queue says so ("Your bags are full: no room for Red Woolen Bag.") where it said only "Crafting interrupted." It also checks before each recipe, and stops with the same message before starting one that has no room.
- **Drop chances:** Recipe Scout shows a dropped recipe's chance on a line under its name, and a recipe tooltip's "Dropped by" and "Found in" lines show it after each name. The figures are 1.12's, so they are marked with a ~, and Unknown where no source has one.
- **Waypoints are right-click everywhere:** right-click an unlearned recipe in the recipe list, Recipe Search, the Skill Up Route or the recipe panel's source line for a waypoint to where it is learned. Ctrl-click only previews now, so recipes that make gear get a waypoint too (Ctrl-click always previewed them).
- **Crafting Queue marks:** a purple "!" marks a recipe whose materials one of your other characters has to send (its tooltip lists them), and a row shows a "!" in each color that applies (missing, bank, mailbox, other characters) instead of only the first. While the queue waits for a click, the line under the prompt says which recipes it skipped for want of materials, instead of repeating the prompt.
- **Recipe panel:** the reagent boxes start right under the recipe's description, with no empty band above them, and a long description shows up to six lines where it was cut at two.
- **Requires skill:** a recipe taught by a trainer shows the skill it asks, as recipes learned from an item do, in the recipe panel, Recipe Search and Camp.
- **Game data:** recipes, reagents and items updated to Forever's newest build (1.60.1.71309), and recipe sources, quest givers and writ customers to the latest ForeverDB.net, forever-db and QuestieDB data, with the trainers and vendors recorded in game.
- **EllesmereUI skin:** matches EllesmereUI 10's window skins more closely. Buttons and check boxes are drawn by EllesmereUI, windows round with its Window Skins Corner Radius and take its border style, and the skill bars use its bar texture.
- **Search boxes:** the clear button is the game's small round X, and shows only while the box has text or is being typed in.
- **Track Recipe:** now a check box at the lower right of the recipe panel, ticked while the recipe is tracked. For a recipe you have not learned it reads Track Location and is ticked while the waypoint to where it is learned is set; unticking clears the waypoint.
- **Options window:** a group's page lists its pages one line each, and a page too tall for the window scrolls.
- **Blackout skin:** search and quantity boxes are square, matching the rest of the skin.
- **Professions while dead:** a profession opened while you are dead or a ghost shows its recipes as last saved, to browse and queue from, and once you are back to life, clicking its tab opens the live profession again.
- **Shopping List costs:** with Auctionator, the Cost column, the total and the footer's Estimated Cost use a vendor's price for an item when it is lower than the auction price. The vendor price also shows on a row's tooltip and on the item tooltips of items on the list or needed by your queues (Options, Tooltips, Prices and Hints, Show Vendor Price).
- **Recipe Search sources:** a recipe's tooltip in the Recipe Search window now shows where it comes from: its trainers, vendors, the quest that rewards it, or what drops it. Ctrl-click a recipe you have not learned for a waypoint there.
- **Recipes taught by an item:** a recipe taught by an item with no known source now says which item teaches it and that where it comes from is not known yet, and no longer suggests visiting a trainer.
- **Crafting Queue:** a craft's skill up chance has its own column beside the skill ups its crafts should give, lined up down the rows as in the recipe list.
- **Recipe list filters:** the Filters menu is now in groups, one choice in each. **Materials:** Ready to Craft lists the recipes you have every material for; Have Main Materials also lists the ones only short of reagents a vendor sells (spices, thread, flux); Have Some Materials is what Has Materials did, any one material held. All three count your bags and bank, and your other characters' materials when those are turned on. **Recipes:** Learned, Learned and Unlearned, or Unlearned Only. **Skill Up:** Any, Can Skill Up (no gray recipes) or Orange and Yellow Only. Your earlier choices in these go back to the defaults once. The category headers' switch moved to the top of the Category menu as Show Category Headers, and Reset All Filters no longer changes it. The Category menu's Favorites entry is gone: it listed each favorite twice, and Filters, Favorites Only does the same and works together with a category.
- **Craftable Amount sort:** among recipes you can't make yet, those only short of reagents a vendor sells come first.
- **Recipe Scout distances:** within a profession, recipes are grouped under whoever offers them (vendor, trainer, quest giver or drop), nearest first. Each of those shows how far it is, in yards, and an arrow that points the way as you turn, green when you are heading toward it. Both follow you while the window is open. Right-click one for a waypoint.
- **Recipe Scout key:** Recipe Scout has a key binding and a quick button that open and close it. Options, Quick Buttons.
- **Vendors that want a quest done:** a vendor that sells a recipe only after a quest is named with it, such as "After Zapped Giants", in recipe tooltips and Recipe Scout.
- **Vendors:** Xizzer Fizzbolt is no longer listed for the two limited supply schematics Forever took from him.
- **Not Seen in Stock:** a vendor's stock seen through the vendor window's class filter no longer marks the recipes it hides as Not Seen in Stock.
- **Trainer Asks:** opening a profession trainer records the skill and price it asks for each recipe it lists. The recipe tooltip and Recipe Scout use what you saw over the built-in value, so fewer recipes carry "(Classic Value)". With a reputation discount at the trainer, the trainer's own price is recorded, not the lower one you are charged. A trainer the built-in data names for a recipe is no longer listed for it once you have seen that trainer's full list (no filter hiding anything) without the recipe.
- **Lighter while you play:** the shopping list, queue needs and transfer plan are calculated once per change instead of once per window that shows them, item tooltips no longer sort their blocks on every hover, and Recipe Scout's zone check and the vendor lookups behind the Skill Up Route do far less work.

### Fixed
- **Test realm vendor:** Happy Camper, a vendor that only exists on the test realm, is no longer named as selling 13 camping recipes, and no waypoint sends you to Durotar for it.
- **Cooldowns jumping to 49 days:** a recipe cooldown no longer resets to about 49 days, or to ready, when the game won't give its real time left (it hands addons hidden values in some states). The tracker keeps the time it had and reads it again at the next scan or craft. A cooldown already saved at 49 days is put right at the next login. The Camp window's cooldowns get the same care.
- **Trainer recipes with a shared name:** a trainer is no longer noted as teaching a second recipe that only shares its name with one in the trainer's list.
- **Memory:** the main window no longer redraws every second while it is open, which made the addon's memory use climb quickly.
- **Trainers that don't teach your next rank:** the Skill Up Route and trainer waypoints no longer send you to a trainer titled for the rank you want, such as a Journeyman Enchanter for Journeyman. A trainer teaches the ranks below its title, unless its window was seen to offer otherwise.
- **Crafting Queue prompt:** the gold-edged prompt over the list ("Click the game world to craft...", "Profession window changed...") has a solid background on every skin. The rows behind it showed through and made it hard to read.
- **Buy List button with EllesmereUI:** EllesmereUI's vendor window now has a search box where the button sat, so the button covered it. With EllesmereUI's vendor window the button sits under the window, level with the Merchant and Buyback tabs, and is drawn as EllesmereUI's own buttons are.
- **Trainer waypoints:** a trainer who won't train you yet is skipped. Some trainers only train you from a set skill: Expert trainers from 50, Artisan trainers from 125 (Georgio Bolero, Artisan Tailor in Stormwind), Master trainers from 200, and the blacksmithing specialization trainers from 225. A recipe's waypoint goes to the nearest trainer who teaches it and will train you at your skill, and "Trained by" lists those first. Find a Trainer skips them too. It could send a Journeyman to a nearer trainer who turned them away.
- **Crafting Queue, a reagent queued after the recipe using it:** the recipe no longer shows a red "!" when your bags hold enough; the queue counted only what the shopping plan still had to buy.
- **Vendors, trainers and bankers inside a dungeon:** opening one no longer gives a Lua error about a secret string value; the game hides the NPC's identity there, so it isn't recorded.
- **Crafting Queue, a part queued for itself too:** a recipe queued both for itself and as a part of a later one (ten Unstable Triggers and two Hi-Explosive Bombs) is crafted in full, and no longer stops after the later recipe's share and asks for a click only to hold the rest back.
- **Recipe Scout on flight paths:** the window now follows every zone you fly over; it could stay on an earlier zone.
- **Starter recipes:** a recipe every character gets with its profession, such as Runed Copper Rod, says "Comes With the Profession" where it said "Location not currently known".
- **Opening the window in combat:** the main window no longer opens for the first time during combat, where it stayed open and its profession buttons then failed with an error after the fight.
- **Recipe list:** a category header no longer shows a "new or changed in Forever" mark left over from the recipe that row showed before.
- **Search suggestions:** the list of suggestions under a search box has a solid background, so it stays readable under the Minimal skin.
- **Replace Default Professions Window:** turning it off with a profession open closes the profession; the game's window no longer appears at once with its art stretched across the screen.
- **Options, About:** a credit line too long for the page wraps onto the next line, where it ran off the page's edge.
- **Profession cards at 300:** a profession at 300 skill no longer shows "Visit a Trainer" on its card in the main window; there is no rank left to train.

## 0.10.9

### Changed
- **Game data:** recipe, item and vendor data updated to the latest Forever build, with more recipe sources seen in Forever.
- **Trainer prices:** built-in prices that had a reputation discount in them are corrected.
- **Recipe Search, By Reagent:** also finds reagents that bind on pickup.

## 0.10.8

### Fixed
- **Quick buttons with EllesmereUI:** no longer fail to load, with an error at login, after EllesmereUI's 9.9.5 update.

## 0.10.7

### Added
- **Sale Price sort:** with Auctionator, the recipe list can sort by what a craft's items sell for at the auction house, whatever the reagents cost. The sort menu is now in alphabetical order.
- **Skill ups in the crafting queue:** each row shows its skill up color and chance, and "+3" for the skill ups its crafts should give, calculated top to bottom as your skill rises. The status line shows the skill the queue should take each profession to, and a row's tooltip says when the recipe turns its next color. The chance follows Options, General, Show Skill Up Chance in the Recipe List and Queue.
- **Buy List asks first:** the Buy List button on a vendor's window lists what it will buy and the total, and buys on OK. Options, General, Shopping List, Confirm Before Buy List Buys turns it off.

### Changed
- **Drop-down menus:** have a thin shadow around them, so their edges stand out over the window behind.
- **Text colors:** gray secondary text is a darker slate and light text a little brighter, so the two are easier to tell apart from white.
- **What's New:** after skipping updates, it shows the notes of each version you missed, oldest first, with a Next button stepping to the newest.
- **Holiday sources:** recipe tooltips name the holiday a vendor or quest is only there for, such as "Fariel Starsong (Moonglade, Lunar Festival)" or the Feast of Winter Veil's Smokywood Pastures vendors.

### Fixed
- **Find a Trainer:** no longer sends you to a trainer for a rank it doesn't teach, such as Trixie Quikswitch for Artisan Engineering. Opening a trainer corrects what was recorded about its ranks.
- **Skill up chance on your other characters:** viewing another character's profession no longer records that character's Overtime talent bonus as yours.
- **Shift-click with TradeSkillMaster:** at the auction house, Shift-clicking an item in the addon's windows (a reagent, the recipe panel's item card, a shopping list row and the others) searches it in TradeSkillMaster's open auction tab, as Blizzard's professions window does. As there, it searches only when no chat box is open; with one open, the link goes in chat.

## 0.10.6

### Added
- **Recipe Scout:** entering a zone opens a window listing the recipes you have not learned that you can get there: sold by a vendor (marked Limited Supply), taught by a trainer, rewarded by a quest, or dropped by a creature or held by a chest or other object, with the skill each needs. Inside a dungeon or raid it lists what its creatures and chests drop. It opens once per zone each session, and `/pf scout` opens it again. Click a recipe to open it, right-click for a waypoint to its vendor, trainer, quest giver or drop, Shift-click to ignore it in that zone for this character (Show Ignored lists them again). A recipe you already bought says whether it is in your bags, bank or mailbox. Recipes of a specialization you do not have, creatures friendly to your side, Darkmoon Faire merchants while the faire is elsewhere and Winter Veil vendors outside the Feast of Winter Veil are left out. The Drops dropdown lists all drops, only the recipes that drop nowhere but in the zone, or none. The window reopens where you dragged it, and its pin keeps it open and lists each zone you enter. Opening a vendor records which recipes it sells in a limited supply, and the window follows that. Options, General, Recipe Scout turns off opening on its own, pins the window and chooses what it lists.
- **Quest and drop sources:** the recipe tooltip and the recipe panel name the quest and quest giver for 103 quest recipes, and the creatures, objects and dungeons a recipe drops in. Ctrl-click sets a waypoint to the giver, the drop or the dungeon's entrance when no trainer or vendor is known.
- **Auctionator Search button:** while the auction house is open, a Search button in the recipe panel searches Auctionator's Shopping tab for what the recipe makes and each of its reagents, as Auctionator's own button does on Blizzard's window. Options, Integrations, Auctionator turns it off.
- **One-Click Fishing, lure key:** under Options, One-Click Fishing, hold Shift, Ctrl or Alt with the Fishing Key to do the opposite of Automatically Apply Your Best Lure: Skip the Lure While Holding casts without putting a lure on, or, with Automatically Apply Your Best Lure off, Add a Lure While Holding puts your best lure on first.

### Changed
- **Font:** the default font is now Game Default, the game's own font for your client's language, so Korean, Chinese and Russian text shows. Options, Theme, Font.
- **Vendors:** 52 more vendors, 7 trainers and 3 bankers recorded in Forever are built in, and the vendors' limited supplies follow what Forever's vendors really sell.
- General fixes and performance refactors.

### Fixed
- **Crates and Writs, Held:** a crate's fill has a box around it, showing it opens a list of fills. With the number box set to more than one, Fill counts it down by one.
- **Shift-click:** in the addon's windows, Shift-click only links the item or recipe (or searches it in Auctionator's Shopping tab), and no longer also adds a reagent to the shopping list, opens a recipe or a shopping list item, fills the Transfer Planner's request row, or tracks a recipe while the auction house is open.
- **Shift-click a recipe:** with no chat box open, it tracks the recipe in the objective tracker, as Blizzard's window does, an unlearned one too, instead of setting a waypoint. Ctrl-click still sets the waypoint.
- **Auctionator search with a box selected:** Shift-clicking an item searches it in Auctionator's Shopping tab even while the cursor is in the recipe panel's Qty box, the shopping list's boxes, Recipe Search or the Transfer form.
- **Supply Officers:** Tamelyn Aldridge and the other Supply Officers are no longer named as selling recipes on recipe tooltips, the recipe panel and its waypoint.
- **Tooltip preview:** the Disenchantable Gear sample in Options, Tooltips no longer shows the Linen Cloth sample's Crafts Into lines.

## 0.10.5

### Added
- **Crates and Writs:** a new window (footer cell, quick button or `/pf crates`) lists the Waylaid Crates and Craftsman's Writs your characters hold, with what each pays, the cheapest way to fill it and the cost per Merchant's Favor or per reputation. Queue, Shop, Fill and Waypoint buttons act on a row, and a crate you hold several of has a box for how many to fill. Buy Crates and Buy Writs show what one bought at the auction house would cost once filled; Shop adds it to the shopping list and Ctrl-click searches the auction house. Crate and writ tooltips show the same pay and fill costs (Options, Tooltips, Crates and Writs).
- **Trainers:** built in for 465 trainer-taught recipes, up from 32, on recipe tooltips, the recipe panel and its waypoint, with the skill and cost the trainer asks. New are Forever's own trainers and recipes (Zephras Isle, William Pickman, Camp Tent and the other camp recipes), the specialization trainers, Slagg, and the dungeon trainers Annora and Henry Stern, whose waypoint goes to the dungeon's entrance.
- **Vendors:** built in for 725 recipes, Forever's own included, on the Sold By line and its waypoint, without Questie.
- **Recorded in Forever:** 56 trainers, 201 vendors and 8 bankers recorded in game are built in, with the recipes those trainers teach.
- **New and Changed in Forever:** a glowing infinity marks recipes new in Forever (gold) or changed in Forever (blue), in the recipe list and beside the name in the recipe panel. The recipe's tooltip says which, and what changed: reagents, result, trainer skill or trainer cost. Mark Recipes New or Changed in Forever is under Options, General, Main Window.
- **Auction price age,** with Auctionator: "Auction Scan: 2h Ago" in the shopping list, Crates and Writs, Disenchanting Mode and the recipe panel's cost and profit tooltips, red once it is old. A single price not seen for a while is marked "(3 Days Old)". Show How Old Auction Prices Are and Prices Are Old After (24 hours by default) are under Options, Integrations, Auctionator.
- **Recipe tooltip beside the window:** the recipe list's tooltip can dock left or right of the main window, level with the recipe or with the top of the list, with worn gear's comparison tooltips on the same side. It can also show only while the detail key is held. Options, Tooltips, Recipes.
- **Overview:** a Blacksmithing, Leatherworking or Engineering card shows your specialization, with its icon and name.
- **Footer:** Show Camp in the Footer and Show Crates and Writs in the Footer, under Options, General, Main Window, hide those cells.
- **What's New:** Older and Newer buttons step through the notes of earlier versions.
- **About:** credits for ForeverTDB, forever-db and QuestieDB.

### Changed
- **Crafting queue:** clicking a recipe opens it in the main window, switching profession when needed. Stop Queue is its own button next to Craft Queue while the queue runs, and Stop Craft has a tooltip.
- **Mail:** the Transfer Planner's Mail button puts short stacks together in your bags first and attaches the fewest stacks it can. It and Disenchanting Mode's Send Mail fill in an empty subject: Crafting Materials, Gear to Disenchant or Manual Transfer.
- **Auctionator shopping list:** kept in sync with the shopping list automatically, so the Send to Auctionator button is gone. Keep Auctionator's Shopping List in Sync is under Options, Integrations, Auctionator.
- **Trainers and vendors in any game language:** built-in and visited ones are matched to recipes by ID, not by English name. Earlier recordings are converted on login, and class and weapon trainers recorded by older versions are forgotten.

### Fixed
- **Crafting queue:** changing a row's count or removing a row updates the crafts queued to make its reagents, such as Smelt Bronze for bronze recipes, leaving crafts you queued yourself alone. A recipe you queued yourself, such as smelting bars, is no longer held back because a later recipe uses what it makes, only when one needs the same materials, and the chat message names that recipe.
- **Transfer Planner:** Withdraw from Bank and Collect from Mailbox also fetch what this character has to send. Collect from Mailbox offers everything the bags are short, also when the bank holds it, with the row marked (or). Has on the rows to send, and Character Owns in Manual Transfers, count the mailbox.
- **Vendors for both factions:** Darkmoon Faire vendors are offered at both faire sites, Mulgore and Elwynn Forest, and named as Darkmoon Faire. Neutral vendors, bankers and trainers you recorded on one faction are offered to the other too.

## 0.10.4

### Fixed
- Queuing a recipe queued crafts of a reagent your other characters already hold, such as smelting bars your bank alt has. With alts counting toward planning, those are used first. Queue Needed and Crafts Into on item tooltips also leave out what is already held.

## 0.10.3

### Added
- A recipe's tooltip lists every trainer of your faction known to teach it, nearest first (up to 5, then "+N more"). The recipe panel names the nearest one, with how many others, and the waypoint goes to the nearest.
- Item tooltips show "On Shopping List" with how many for every item on the shopping list, including ones you added yourself, and "Still to Buy" under it. Show Shopping List on Item Tooltips is under Options, Tooltips, Queues & Shopping (renamed from Crafting Queues).
- Enchants can be queued with a quantity, to plan and shop for their materials. Each one applied with the Enchant button comes off the queue; the queue runner skips them.
- Item tooltips and shopping list rows show "Made by Queues": how many your other characters' queued crafts make of an item the queues need, and who makes them. Shown even when nothing is left to buy.
- "Crafts Into" on item tooltips: on a raw material such as Copper Ore, what a recipe your characters know turns it into that the queues need, and how many that takes.
- Queue Needed button in the recipe panel: queues the crafts that make what the queues still need, with who needs it in its tooltip.
- The crafting queue's missing marker names the other character making a missing reagent, and turns yellow when they make all of it.
- Show Made by Queues and Show Crafts Into are under Options, Tooltips, Queues & Shopping.

### Changed
- The What's New window's header has the options banner's accent glow and a welcome with your character's name. Its background is solid in the Classic and Minimal skins, as the options window's is.

### Fixed
- Switching the skin to EllesmereUI with a window open hid the art drawn on the window itself, such as the What's New icons, until a reload.
- The options' welcome showed only your first name. It now shows your full name.
- With the shared shopping list, an item another character had queued to craft stayed on the list as well as that craft's materials. It now comes off the list, chains included (bars for ore).
- Recipes a trainer lists by what they make, such as Smelt Steel ("Steel Bar"), said "Location not currently known" even after visiting the trainer. Trainers are now matched by the item a recipe makes too.
- The recipe icon in the detail pane now shows how many items one craft makes ("2", or "2-4" for a range), as Blizzard's window does.
- Profession tabs, quick buttons and keys could cast a class spell, such as a shaman's totem, after learning a new spell.
- The disenchant verdict (item tooltips and Disenchanting Mode) picked Sell It at Auction when it only just beat the vendor or disenchant value. Auction now has to win by more than a listing's deposit, 24 hours by default (Auction Deposit, under Options, Disenchanting).
- With EllesmereUI, the What's New window's dark title strip stopped partway down its title. It now ends at the line under the title.
- The Overview's Bait and Tackle button closed Fishing when it was already open. It now works like the Fishing card, right-click included.

## 0.10.2

### Added
- A Camp window (Camp footer cell, quick button or `/pf camp`) for Forever's camp features: the tent, chair, campfire kits and every profession's camp feature. Essentials holds the Cozy Sleeping Bag and the Pouch of Violet Dust, with a Use button. Then Camp Features (In Bags) with a Place button, (Craftable) with Craft, (On Alts) and (Not Learned) with the skill each needs. The camp feature and campfire cooldowns show at the top, on the Place buttons, on the footer cell and on the quick button.
- Key bindings for the quick buttons: a key for each window, Disenchanting Mode, and Profession 1 to 5, under Options, Quick Buttons, Key Bindings or the game's Key Bindings, AddOns, ProfessionsForever. They work with the quick buttons hidden. Mouseover Keybinding (`/pf bind`): hover a quick button and press a key; right-click to unbind, Escape to finish. Each quick button shows its key (Show Keys on Buttons).
- Two more quick buttons: Overview (on by default) and Settings (off by default), under Options, Quick Buttons, Buttons. Overview's key is the game's professions key (K).
- Show Camp Button and Show Disenchanting Mode Button, under Options, Quick Buttons, Buttons.
- One-Click Fishing: bind a key under Options, One-Click Fishing or Key Bindings. Press it to cast, and again to catch when the fish bites. It only catches the bobber, never a nearby NPC.
- One-Click Fishing gets you ready first: a press puts on your fishing gear set (picked per character), your best pole and your best lure, then casts. Each step can be turned off. Chat says what was equipped.
- One-Click Fishing swaps your normal gear back when you mount, when you stop fishing for a while (2 minutes by default) or when combat ends, each an option. Or use the Swap Back key or `/pf swapback`.
- Louder Fishing Sounds: sound effects turned up while your line is out, and your settings put back after. It can also mute music and ambience, and keep sound on in the background.
- The version is now shown at login, with a note when a newer version is out. Turn either off under Options, General, Notifications.
- Manual Transfers: send items or gold between your characters, apart from any queue. Click the letter button in the Transfer Planner's title bar, pick a character, an item (type it, or drop a stack on the window) and an amount, and/or gold, then Send or Ask. It shows on the sender's list, login reminder and mailbox prompt, and their Mail button attaches it. Click a manual transfer to change it; click its X or right-click it to remove it. Soulbound items are refused.
- Disenchanting Mode: Add to Transfer Plan asks another character to send you their piece of gear.
- Crafted reagents are priced at what they cost to craft when that's cheaper (a Bolt of Silk Cloth or four Silk Cloth). Used by Cost to Craft, Profit and the Profit sort; the Cost to Craft tooltip lists what each is made from. Include Recipes Your Other Characters Know is under Options, Integrations, Auctionator.
- `/pf track shop` turns the shopping list's Track on Screen on and off.
- Item tooltips show "Needed by Crafting Queues" and "Still to Buy" for items your queues need. Hold Shift for who needs it and for which recipes. Shopping list rows show the recipes with Shift too.
- A Tooltips category in the options, with a page for each part of what the addon adds to tooltips: General (detail key, hint, spacing, indent, block order), Crafting Queues, Alts and Transfers, Prices and Hints, Disenchant Results and Recipes. A live preview sits beside them.
- Show Where Learned Recipes Came From, under Options, Tooltips, Recipes (off by default): keeps showing a recipe's source after you learn it.

### Changed
- Recipe and item data updated to the latest Forever build.
- The options are sorted into categories: General, Appearance, Quick Buttons, Disenchanting, Tooltips, One-Click Fishing, Integrations and About. Each category page links to its pages and has a Reset This Category button. Alt Inventory moved to General.
- Quick button layout: Fixed Columns or Fixed Rows with a slider, and Grow From any corner, under Options, Quick Buttons, Buttons.
- The quick buttons and footer cells are in a new order: Overview and Settings, Crafting Queue, Shopping List, Transfer Planner, Cooldowns, Skill Up Route, Camp, Disenchanting Mode, then your professions.
- With six or more footer cells, the footer takes two rows.
- Disenchanting Mode has a footer cell, replacing the icon next to the Overview's character picker.
- A reagent sold by a vendor and on the auction house is priced at whichever is cheaper.
- Shorter tooltips on shopping list rows, Transfer Planner rows and reagent cards.
- The click hints are one line, and the auction price line is left off when Auctionator shows its own. Both can go back under Options, Tooltips, Prices and Hints.
- New addon icon.

### Fixed
- The Transfer Planner's Mail button attached the whole stack instead of splitting it.
- Disenchanting Mode: clicking Disenchant during another cast or the global cooldown put the gear on instead.
- The profession quick buttons opened the profession and closed it again at once.
- On a character without Enchanting, a second click on Disenchanting Mode opened your enchanter's recipes. It now takes you back to where you were.
- Windows opened before the main window opened in the middle of the screen, on top of each other. They now dock where the main window will be.
- A queued recipe the character hadn't learned kept its item and materials on the shopping list.
- Items the game hadn't loaded yet showed as "item:2840" until the window was reopened.
- Turning Use Auctionator's Prices on or off scrolled the recipe list to the top.

## 0.10.1

### Fixed
- Enchanting gear in the trade window, for another player, wasn't possible: the Enchant button stayed gray until you chose an item, and the item in the trade window's "Will not be traded" slot can't be chosen. As in Blizzard's window, Enchant now works with no item chosen: click it, then click the item in the trade window (or any item) with the glowing cursor.
- Updating past a version (say from 0.9.4 straight to 0.10.1) skipped the What's New window, since only the newest version's notes were looked for. It now shows the newest notes you haven't seen, so 0.10.0's notes still show after updating to 0.10.1, and `/pf whatsnew` still opens them.

## 0.10.0

### Added
- A What's New window: after updating, the first login shows a short list of the main changes. Open it again any time with `/pf whatsnew` or the What's New button under Options, About.
- First Aid, Cooking and Fishing at their Journeyman cap: the profession card and tab now say the Expert rank needs a skill book bought from a vendor (Expert First Aid, Expert Cookbook, Expert Fishing), and the right-click waypoint goes to the nearest vendor that sells it instead of a trainer.
- Artisan First Aid, Cooking and Fishing at Expert cap and 225 skill: the card says it is a quest, and the right-click waypoint goes to the NPC that finishes it (Doctor Gustaf VanHowzen or Doctor Gregory Victor, Dirge Quikcleave, Nat Pagle).
- Trainer, banker and vendor locations now ship with the addon (from the cmangos classic-db project), so waypoints to profession trainers, bankers and reagent or recipe vendors work without Questie. NPCs you open in game still take priority.
- Skill Up chance on each learned recipe in the list (such as 75%), in the recipe's difficulty color and gone once it turns gray. It is calculated from the same skill thresholds the game uses for the colors. Turn it off under Options, General. The recipe panel also shows it under the recipe name, and the list can be sorted by it (Sort: Skill Up Chance, highest first).
- New Blackout skin: the EllesmereUI look (black windows, thin gray borders) without needing EllesmereUI.
- New scrollbars in every skin.
- Another player's profession, opened from a chat link, now opens in this window. It is read-only: crafting, queueing, tracking and favorites are off, and your own materials are still counted.
- Skill Up Route: with SkillUp Forever installed, a footer window (and `/pf route`) shows its leveling route for each profession: the next train, buy, gather and craft steps and the reagents they need. Click a step to set a waypoint to its trainer or vendor, or to open the recipe to craft.
- Quick buttons: a small bar of icons that opens the cooldowns, transfer planner, shopping list and crafting queue without the main window, each with a count of what is waiting (ready cooldowns, alts to visit, items to buy, queued recipes). It also has a button for each profession with a crafting window, which opens it like its tab, including Forever's camp crafting in Herbalism and Fishing; turn those off under Options, Quick Buttons. With SkillUp Forever installed it also has a Skill Up Route button, whose tooltip shows the next step; it can be turned off under Integrations. On a character that knows Disenchant, a Disenchanting Mode button opens Enchanting straight into Disenchanting Mode, or turns the mode on and off while Enchanting is open (not in combat). On a character without Enchanting it lists the gear you could send your best enchanter (same faction first, then highest skill) instead; right-click it to pick another enchanter. If you have more than one enchanter, pick your main one under Options, General, Disenchanting, or at the bottom of that right-click menu, and it comes first everywhere. `/pf de` does the same; on an enchanter it can't open Enchanting itself, so a macro of `/cast Enchanting` then `/pf de` opens it straight into the mode. On a character without Enchanting, the Overview also has a Disenchanting Mode icon next to the character picker that does the same. Under Options, Quick Buttons, set how many buttons go in a row and which way they grow (left or right, up or down); while unlocked, a handle marks the corner they grow from and drags the bar.
- Recipe Search: find any recipe in the game, in any profession, learned or not, even on a character without that profession. Search by name, or by reagent to see every recipe that uses an item. Open it with the magnifier button (title bar, under the recipe list, or next to Add in the shopping list), `/pf recipe` or `/pf reagent`, or Alt-click a reagent in the recipe panel or an item in the shopping list. Hover a recipe to see what it makes, its reagents with how many you have, and which of your characters know it (each character is counted from its first login with this version). Click a recipe of one of your professions to open it.
- Disenchanting Mode: on the Enchanting tab (the dust icon next to the Disenchant button, or the same icon on the Overview's Enchanting card) swaps the recipes for the gear in your bags and bank that can be disenchanted (the bank as it was on your last visit). Pick an item to see what it may give, with chances, and whether it is worth more sold to a vendor, disenchanted or sold at auction (with Auctionator, after the auction house cut). The Disenchant button casts Disenchant on it. Items in an equipment set are marked with a warning, and disenchanting one asks you to confirm first. "Back to Recipes" at the top of the list leaves the mode. The search, sort, category, row spacing and filter controls work as in the recipe list: search suggests item names as you type; sort by name, item level, quality or best value, either way round; pick a group (your bags, your bank or one of your other characters) or collapse and expand them; and a Filters menu shows or hides other characters' gear, bank items, each quality (uncommon, rare, epic) and equipment set pieces, or only the items worth more disenchanted (needs Auctionator). Your other characters' unbound gear is listed too, grouped by character, with which of their bags or bank it is in, so you can see what they could mail you to disenchant; each character's gear is saved when it logs in and visits its bank (with Syndicator, characters not logged in since this version show what Syndicator recorded). Characters turned off on the Alt Inventory page and of the other faction are left out.
- Disenchant results on item tooltips: weapons and armor that can be disenchanted say what to do with them, the same verdict as Disenchanting Mode: a "Disenchant / Vendor / Auction" line with the best choice lit in its color and the others gray, and what it earns after the 5% auction house cut (needs Auctionator; without prices the line shows the likeliest disenchant result, such as Strange Dust x1-2). Hold Shift to see each choice's value, and every disenchant result with its chance, amount and value. A new Tooltips options page turns it off and picks when it shows (always or only with Shift), how much it shows (one line, every result, or one line with every result on Shift), whether it leads with the best choice or just the disenchant value, and whether a character needs Enchanting: any of yours (the default), this one, or none, so a main without Enchanting can see what to vendor and what to send to an enchanter. Soulbound gear only shows it on a character that knows Enchanting, since it can't be mailed to one (can be turned off). While Auctionator's own disenchant tooltips are on, ProfessionsForever leaves its lines out; that can be turned off under Integrations.
- Disenchant results are now recorded: each time one of your characters disenchants an item, what it gave is saved account-wide, by item quality, type and level, along with the WoW build. This is the groundwork for checking the disenchant chances against what Forever really drops. Turn it off under Options, General. How often you've really seen each result, and how many of it you got on average, show under its chance and amount in Disenchanting Mode ("seen 75%", "seen 1.7") and on item tooltips with every result shown, added up across your characters for each kind of item, with how many disenchants that is and any results the table doesn't list. Under the Disenchant value, "seen" shows what your disenchants of that kind were really worth on average, at today's auction prices (it doesn't change which choice is best). It is grayed and marked unreliable until 100 disenchants of that kind are recorded. Turn it off under Options, General, Show Seen Rates.
- Browse your other characters' professions: a character dropdown on the Overview swaps the cards for another character's professions, and clicking one opens its recipes in this window, read-only: what that character knows, in the game's categories, with skill-up colors and chances at their skill. Materials, craftable counts and required tools are counted from that character's bags and bank, and what your other characters could add includes the one you're on. A learned recipe can be queued for that character with "Queue for \<name>": it goes straight into their queue (they're told at their next login), and the materials they're short of go on the transfer list, so the characters holding them (you first) are told what to mail. In Recipe Search, clicking a recipe that only another of your characters knows opens it on that character. On another character's Enchanting, Disenchanting Mode lists the unbound gear in your bags and bank that you could mail them to disenchant, with what each may give and whether it's worth more sold or disenchanted. At an open mailbox, "Mail to \<name>" attaches the item to a mail to them and fills in their name. Each character's professions are saved at login, and a profession's categories the first time any of your characters opens it. The Overview title now names whose professions it shows, in class color.
- Another player's or character's profession no longer shows craft, queue and track buttons that can't be used; a line says why instead.
- Transfer Planner: each "Send to" character has a Mail button. At an open mailbox it switches to Send Mail, fills in their name and attaches exactly what to send them from your bags, splitting stacks where needed. If it doesn't all fit in one mail, send it and click Mail again for the rest.
- Other characters' queues: a character picker in the title bar of the crafting queue and the Transfer Planner shows another of your characters' queue and plan, in both windows at once. Its queue can be edited (quantities, removing, reordering, clearing) but only crafted on that character, and the Transfer Planner shows who should send it what, so you know which characters to log into. Your own row there has the Mail button for your share, and the amounts you set per character are saved with that character's queue. Both windows go back to you when you open them again. Queueing for another character now also prints the whole plan in chat: what each character should send it and what no one has. With nothing queued on the character you're on, the Crafting Queue footer cell says how many other characters have crafts queued.
- Integrations options: an overview of the addons ProfessionsForever works with (whether each is installed and what it adds), and a page of its own for each, listed under Integrations: Auctionator, Polestar & TomTom, Questie, Syndicator, SkillUp Forever and EllesmereUI. A setting is grayed out when its addon isn't installed.
  - Waypoints: says whether waypoints go to Polestar or TomTom, and which Polestar setting decides it.
  - Polestar: when a waypoint's route has more than one step (a flight, a boat, the Hearthstone), the steps are printed to chat. Can be turned off.
  - Switches to stop using Auctionator's prices, Questie's NPC database or Syndicator's inventory data (needs a UI reload) while keeping those addons installed, and to hide the Skill Up Route cell from the footer.
- Mail now counts as a third place your items can be, beside bags and bank. What waits in a character's mailbox is counted as that character's: it is read whenever you open a mailbox, and anything you mail to another of your characters is added to theirs straight away. Items in the mail are not asked for again in the Transfer Planner and do not go on the shopping list, including auction house purchases you have not collected yet. They can't be crafted with until collected, so the crafting queue marks recipes waiting on them (pink "!"), reagent cards show "N in mail", the recipe panel says when the missing materials are waiting in the mailbox, and the Transfer Planner has a "Collect from Your Mailbox" section, opens at a mailbox when there is something to collect, and has a Collect from Mailbox button that takes what the queue needs from the open mailbox (whole stacks, never cash-on-delivery mail). Viewing another character's plan, it shows what waits in their mailbox, so you can see why nothing more needs sending. With Syndicator, every character's mailbox comes from its data, and so does the bank of the character you are on, so both are known before this addon has seen them. Cash-on-delivery mail is not counted.

### Changed
- The transfer planner, when it opened by itself at a mailbox or bank, now closes again when you close the mailbox or bank. If you had it open already, or pin it while it's open, it stays.
- With the main window closed, the transfer planner (and any other docked window) now docks beside the open mailbox or bank (EllesmereUI's bank window too) instead of sitting where the main window would be. Opening the main window there moves them back beside it.
- The shopping list is now shared by all your characters of the same faction by default (the Account-Wide option; your Horde and Alliance characters each have their own list, since items can't be mailed across). Existing lists move over by themselves: each character's own list is added into the shared one the next time you log in to that character (items you lowered below what a queue needs aren't carried over). You can still switch back to one list per character under Options, General, Shopping List Scope, and that choice is kept.
- The crafting queue, transfer planner and shopping list each have the same row of three buttons, Crafting Queue, Transfer Planner and Shopping List, in place of the single "Open ..." button. A button is lit while its window is open, and clicking it opens or closes that window. In the shopping list the row sits between the item search and Reset to Queue, and the list shows one row fewer to make room. The crafting queue, transfer planner, shopping list, cooldowns, Skill Up Route and Recipe Search windows are now all the same width (the shopping list is a little narrower, its queue and planner neighbors a little wider).
- Unlearned recipes in the crafting queue are now marked: gray with a star and a grayed icon, a "Not Learned" tooltip, and a status line saying how many are not learned yet. Crafting the queue skips them at once and says so, instead of waiting and stopping with "Crafting did not start". They can still be queued to plan and shop for their materials, and the Queue button says so on an unlearned recipe.
- New option under General: Open the Transfer Planner at a Mailbox (on by default, as before). Turn it off to stop the planner opening by itself when you have something to send.
- Only profession trainers are remembered now; other trainer windows are ignored.
- The nearest-trainer waypoint no longer guesses a trainer's ranks from its title (a "Superior Cook" is a title, not a rank, and some trainers have none). It now uses which ranks each trainer actually teaches: the list that ships with the addon, corrected by what trainers offer you in game. Each time you open a profession trainer, the addon notes whether it offers your next rank, and a trainer seen not to offer it is no longer suggested for it. Trainers nothing is known about are only suggested when no known one teaches the rank.
- The Overview's rank names are limited to Forever's four ranks: Apprentice, Journeyman, Expert and Artisan.
- The remove-character tooltip under Options now says everything it removes (inventory, queue, cooldowns and professions), and the waypoint hint on unlearned recipes no longer names TomTom when Polestar is the navigator.
- Shorter, more consistent wording in several tooltips and messages: "other characters" instead of "alts" in sentences, one way of saying "log in on", "withdraw from bank" throughout, "recipes skipped" instead of "entries skipped" when the queue skips crafts, and tighter Mail, Queue All and price tooltips.
- The footer cells and quick buttons now show everything in their window when you hover them: the crafting queue's recipes with their icons (red when short, blue when in the bank), what it is missing, and each other character's queued crafts; every character's cooldowns with ready or time left; who sends you what, what you send, what is in the mail to you and what no one has; each item to buy with its cost and the total; and the next step of each profession on the Skill Up Route.
- The Transfer Planner's buttons now follow the crafting queue's layout: a status line, the window buttons across the width, and Refresh and Withdraw from Bank below them. The crafting queue's Plan Materials button is gone; its Transfer Planner window button does the same.
- The shopping list now follows the crafting queues by itself: what a queue is short of is added, and shrinks or goes away as the queue changes or other characters cover it. With the Account-Wide list it covers the queues of all your characters of the same faction, so another character's shortage shows wherever you are. Quantities you change are kept as your own change on top (a row's tooltip shows both), and an item you remove or lower stays that way until a queue needs more of it. The Add Missing to Shopping List buttons are gone (crafting queue, Transfer Planner and recipe panel): queue a recipe to shop for it, and the red missing-materials banner now opens the shopping list; Recalculate in the shopping list is now Reset to Queue, which undoes your changes to the queues' items. Items you added yourself are never touched.
- The profession spell buttons (Disenchant, Find Minerals, Find Herbs, Find Fish, Bait and Tackle) now have the same skinned border as the other icon buttons.
- Waypoints to trainers, vendors, bankers and Artisan quest givers now say which zone the NPC is in, in the chat message and the waypoint title ("Betty Quin in Stormwind City"). NPCs you open are saved with the zone the game shows where they stand, so Vanessa Sellers reads "City of Dalaran" instead of Questie's "Alterac Mountains" once you've opened her.
- Trainers, vendors and bankers you've opened, and the ones shipped with the addon, now take priority over Questie's position for the same NPC, so each NPC is offered once.
- Recorded trainers, vendors and bankers now note the addon version and WoW build that recorded them.
- Trainers, vendors and bankers you open are now saved where you stand, and updated on every visit, so an NPC that moved or that Questie places wrong is corrected. A vendor's saved stock keeps items seen on earlier visits, so limited-supply items that were sold out are not forgotten.
- The Alt Inventory options moved to the new Integrations page.
- ProfessionsForever is now licensed under the GNU General Public License, version 3. Credits for the data it uses are in the options About page and README.
- Unlearned recipes now show the profession skill you need to learn them ("Requires skill 150", green once you have it, red until then) in the recipe panel and the recipe list tooltip. This includes recipes taught by a pattern, plan or schematic, such as Green Firework (Engineering 150).
- The craftable counter tiles now show their text in their color, so they work as a legend.
- The Font option also lists the fonts that other addons have registered with LibSharedMedia.
- Scroll bars are now thin and smooth with or without EllesmereUI.
- Removed leftover Retail-only code.
- The crafting queue goes on to the next recipe of the open profession when you click the game world, instead of needing the Craft Queue button. A banner in the Queue panel (or a chat message if the panel is closed) says when it is waiting. Switching to another profession still needs a click on Craft Queue.
- Crafting queue rows now highlight under the mouse, like the rows in the other windows.
- The Clear Waypoint button in the title bar now has a tooltip saying what it does.
- What each character should mail the others now always follows the crafting queues: change or clear a queue and the "Send to" lists on your other characters follow straight away, so a cleared queue no longer leaves old requests behind. The Publish button in the Transfer Planner is gone, as there is nothing to publish any more. Items you mail are counted as on their way, so they aren't asked for again, until the recipient visits its mailbox. Old saved requests are cleared once and calculated again from the queues.
- The amounts you choose per character in the Transfer Planner are now saved with that character's queue, so planning its queue from another character uses the same choices.

### Fixed
- An Enchanting recipe that needs a Runed Copper Rod said the rod was missing, and its Enchant button stayed off, when you carry a better rod such as the Runed Silver Rod, which the game accepts instead. Requirements the game says are met now count as met, whichever item meets them.
- With only part of the materials, running the crafting queue could spend a shared material on the early steps and leave the final recipe short (all your Copper Bars made into bolts, none left for the Copper Modulators that also need a bar). The queue now makes only the intermediate crafts the later recipes can use with what you have, and says when it holds one back.
- The recipe you last clicked in a profession wasn't always selected again: after logging in or reloading, the first recipe in the list could be selected instead. The remembered recipe now comes back once the profession has finished loading.
- Stopping the crafting queue mid-craft (Stop Queue or Stop Craft) could say "Crafting interrupted.", then start the queue again, and the craft that finished afterwards wasn't counted off the queue, so it looked like one more was needed. Stop Queue now stops, Stop Craft moves on to the next recipe, and a craft that still completes is counted.
- Docked windows (crafting queue, transfer planner, shopping list, cooldowns, Skill Up Route, Recipe Search) could run off the bottom or right of the screen at a larger UI scale or on a smaller screen. They now always stay on screen: when two stacked windows don't fit below the main window, both get shorter and their lists show fewer rows, and when there is no room left beside the main window, a window docks over its right side instead, and stays on top of the main window. Moving or resizing the main window, or changing the UI scale, rearranges them. A window you drag away or pin keeps its full height.
- Prices didn't update after an Auctionator scan until something else redrew the window. Recipe profit, the queue, the shopping list and Disenchanting Mode's values, best choice, Best Value sort and Worth Disenchanting Only filter now update as soon as a scan or search finishes.
- With the EllesmereUI skin, the recipe list's search box started a few pixels right of the boxes under it. It now lines up in every skin.
- The blinking cursor in an empty search box sat on top of the first letter of the gray hint text ("Search...", Reagent Search, and the shopping list's "Item ID / link / name"). The hint now starts just after the cursor.
- The recipe list's Filters button lost its highlight (shown while a filter is on) as soon as the mouse moved over it and away. It now stays lit, with a faint fill, until the filters are back to their defaults.
- A recipe from a profession you dropped and learned again could still be offered as a way to craft a missing reagent. Only recipes you know now are used.
- Removing a character under Options while the main window showed that character's professions or Overview caused an error on every refresh. The window now goes back to your own Overview.
- A character you removed and later logged in on again stayed empty with Syndicator installed. Logging in on it now brings it back.
- The shopping list window did not update as you bought or looted items while the main window was closed (opened from the quick buttons, `/pf shop` or pinned). It now follows your bags and bank on its own.
- With Syndicator: a character whose inventory you hid in Syndicator was still counted, from an old snapshot taken before Syndicator was in use. Hidden characters now count as holding nothing.
- A queued recipe was marked as missing a material you had in your bags when a recipe further down the queue makes that same material.
- Opening a profession for the first time in a session while in combat (from an action bar) no longer gives an "action blocked" message.
- Opening a profession could raise a Lua error ("attempt to compare a secret number value") while reading recipe cooldowns.
- Fixed the trainer waypoint for a profession you haven't learned yet going to a far-off trainer (such as Vanessa Sellers in Hillsbrad Foothills from Stormwind) instead of the nearest one. It now looks for an Apprentice trainer, so you get the nearest Journeyman trainer (such as Betty Quin) or "\<Profession> Trainer". Trainers are now only picked when they can teach the rank you need: Journeyman trainers also teach Apprentice, "\<Profession> Trainer" titles teach up to Expert, and Artisan needs an Artisan trainer. When none is known it says so instead of sending you to one who can't teach you.
- Fixed every character appearing twice in the alt lists on WoW: Forever when Syndicator is installed, once with its surname and once without. ProfessionsForever now names characters the way Syndicator does (first name, surname and ruleset), so the two records are one. Each character's old record is merged into it the next time that character logs in. This also fixes alts never seeing the "Send to" list the crafter published for them.
- Fixed crafting queue rows showing no warning when a tool or other requirement (such as Flint and Tinder) is missing. The row now gets the red "!" and its tooltip lists what is missing. The game only gives the requirements of the open profession, so rows for other professions show it once that profession is opened.
- Fixed profession links in chat opening the default professions window.
- Fixed dragging the Fishing card to an action bar picking up nothing, again. Cards now pick up spells the way Blizzard's profession book does.
- Fixed dropdown lists being see-through in the Minimal skin, which made them hard to read. They now have a solid background in every skin.
- Fixed the Transfer Planner footer cell and quick button saying "No transfers needed" when this character has items to mail to another one, such as after queueing a recipe for an alt that needs your materials. They now show "Send N item types to N character(s)", and update as soon as you queue or mail.

## 0.9.4

### Added
- Recipe chaining. When a recipe is short only of reagents you can craft, the recipe panel says it is craftable after crafting them, and Add to Queue queues those crafts first, in order, in whichever profession makes them. Needs each profession to have been opened once so its recipes are known.
- Queue materials that earlier queue entries make no longer count as missing.
- Queue rows with materials that are only in the bank are marked, and their tooltip lists what to fetch.
- The Transfer Planner has a "Withdraw from Your Bank" section for what the queue needs from your own bank, and a Withdraw from Bank button that moves it into your bags while the bank is open. An option (on by default) opens the planner when you open your bank and the queue needs something from it.

### Changed
- The X in the search box now clears only the search. A new X beside the Filters dropdown resets the category and filters.
- The shopping list's item box has an X to clear the text.
- Profession tabs in the recipe window show a tooltip sooner, with your skill level.
- The crafting queue skips a recipe whose tool or station (an anvil, a forge) is missing and moves on to the next one.
- Switching away from the EllesmereUI skin now asks if you want to reload the UI.
- The shopping list's item search now covers every tradeable item in the game, not just recipe reagents.

### Fixed
- Opening a profession for the first time in a session while in combat (from an action bar) no longer gives an "action blocked" message.
- Fixed an "action blocked" error when pressing Escape in combat. The main window, Queue panel and unpinned side panels now close when combat starts.

## 0.9.3

### Added
- Fishing card buttons for Bait and Tackle and Find Fish.

### Fixed
- Opening a profession for the first time in a session while in combat (from an action bar) no longer gives an "action blocked" message.
- Fixed an issue where the Fishing card cast the pole instead of opening the Fishing crafting window.
- Dragging the Fishing card to an action bar picks up the Fishing spell.

## 0.9.2

### Added
- Queue All button: queues as many crafts of the selected recipe as your bags allow.

### Changed
- The Qty box counts down while crafting and resets when the batch ends, the window closes, or you switch tab or profession.
- First Aid skill bar is now red.
- Overview profession icons highlight on hover.

### Fixed
- Opening a profession for the first time in a session while in combat (from an action bar) no longer gives an "action blocked" message.
- Fixed an issue where the incorrect profession was opening.
- Dragging spell buttons and profession cards to an action bar no longer casts the spell.

### Notes
- The window can't be opened, closed or switched between overview and recipes in combat.

## 0.9.1

### Added
- Tracking spell buttons for Mining (Find Minerals), Herbalism (Find Herbs) and Fishing (Find Fish), like the Disenchant button. They appear on the profession's card in the overview and in the recipe window header, and can be dragged to an action bar.

### Changed
- Questie-based vendor lookups no longer build an index of every NPC; they search for the one vendor needed. Recipe and trainer indexes keep only the names they can match, which uses far less memory.
- New addon icon.

### Fixed
- Opening a profession for the first time in a session while in combat (from an action bar) no longer gives an "action blocked" message.
- Overview cards with a spell button caused an "action blocked" error when the overview refreshed during combat.

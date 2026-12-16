# Changelog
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

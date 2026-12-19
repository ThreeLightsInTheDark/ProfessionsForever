# Changelog
## 0.12.0

### Added
- **Minimize the main window:** a new button beside the gear shrinks the window to a small bar, which can be dragged anywhere and stays where you put it. The side windows that were open hide with it, and the open profession stays open. The + on the bar, a double-click on it or anything that opens the window brings it all back where it was: the window in its own place, and docked, pinned and dragged side windows each return to where they were. The bar and what it remembers are kept through a reload or logout, and Escape leaves the bar alone. Only the window's X closes it now: Escape, the Professions keybind, `/pf`, the minimap and micro-menu buttons, the game closing the profession and entering combat all minimize it instead, so the + brings everything back. A profession the game closed can't be reopened for you, so the window then comes back on the Overview.
- **Side windows snap into place:** a side window you drag now snaps beside, above or below the other side windows, the main window, the mailbox, the bank and the auction house, with its edges in line with theirs, and flush to the edges of the screen. Hold Shift to move it freely.
- **Add a craft to the Skill Up Route:** manually add crafts of a recipe to the route, for something you were going to make anyway, and the route is worked out again around them. Use the Add Craft button in the Skill Up Route window, the new Add to Route button in the recipe panel (it takes the number in Qty, for your own professions below 300), or Alt-click on a recipe in the list. The crafts go first, as early as they can be made, with their materials and tools counted like any other step's. Any recipe that still gives skill ups can be added, also one with a cooldown or one you have yet to find. Each one you craft lowers the number, and Alt-click on the step removes it.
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

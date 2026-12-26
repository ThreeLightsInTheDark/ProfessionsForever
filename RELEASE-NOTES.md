# Changelog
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

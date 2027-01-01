<p align="center">
  <img src="Media/icon.png" alt="ProfessionsForever" width="128" />
</p>

<h1 align="center">ProfessionsForever</h1>

<p align="center">
  A replacement professions window for <b>WoW: Forever</b> that knows your bags, bank, mail and alts,<br>
  with a crafting queue, a shopping list that follows it, Disenchanting Mode,<br>
  and optional navigation to vendors, trainers and bankers.
</p>

---

## Contents

- [Features](#features)
- [Installation](#installation)
- [Usage](#usage)
- [Optional integrations](#optional-integrations)
- [Slash commands](#slash-commands)
- [Settings](#settings)
- [Notes and limits](#notes-and-limits)
- [Development](#development)

## Features

### Overview page (the starting tab)
- A card for every profession you know, including cooking, first aid and fishing, with tier, skill bar and `rank / max`.
- Click a card to open that profession. Right-click to navigate to the nearest trainer of the tier you need.
- Drag a card onto an action bar for direct access to the profession.
- A Blacksmithing, Leatherworking or Engineering card shows your specialization under the profession, with its icon and name.
- The `x` on a primary profession's card unlearns it, through the game's own confirmation.
- The Fishing card has **Bait and Tackle** and **Find Fish** buttons; right-click Bait and Tackle for a waypoint to the nearest Fishing trainer, as on the card.
- The **Character** drop-down shows another of your characters' professions. Click a card to browse its recipes read-only, with materials counted from that character's bags and bank, and queue crafts for it: the characters holding the materials are told what to mail.

### Summary footer (every tab)
- Cells along the bottom of the window show your **crafting queue**, **cooldowns**, **transfer plan**, **shopping list** (with estimated cost when Auctionator is installed), **camp** items and **crates and writs** at a glance (each of those two can be switched off under Options, General, Main Window), plus the next step of your **Skill Up Route** and **Disenchanting Mode** where you have an enchanter. Click one to open or close its window. Hover a cell whose text is cut off to read all of it.
- Each cell has its quick button's icon. With six or more cells the footer takes two rows, and the window grows by a row so nothing above it gets smaller.

### Recipe browser
- **Search** by recipe name or by reagent name. A recipe is found when it has every word typed, in any order ("enchant bracer minor" finds Enchant Bracer - Minor Deflect), and a search that finds nothing as typed allows for typos. The suggestions under a search box scroll. The search is cleared when another profession is opened.
- **Sort** by name, skill up difficulty, skill up chance, craftable amount, profit or sale price (with Auctionator; what the craft's items sell for, whatever the reagents cost). The arrow next to Sort reverses the order.
- **Filters** drop-down, one choice in each group: **Materials** (any, ready to craft, have main materials, have some materials), **Recipes** (learned, learned and unlearned, unlearned only) and **Skill Up** (any, can skill up, orange and yellow only), plus favorites only. Ready to Craft lists what you can make now. Have Main Materials also lists recipes that are only short of reagents a vendor sells, such as spices, thread or flux. Both count your bags and bank, and your other characters' materials when those are turned on.
- **Category** drop-down: one category or all of them, and whether the list shows its category headers.
- **Expand** and **collapse** every category with the `+` and `-` buttons.
- **View** menu: **Show in List** picks what each recipe shows on the right (the number craftable, what one craft costs, or its profit at the auction house), and **Row Spacing** sets compact, normal, roomy or spacious rows.
- Recipes are colored by skill up difficulty, with a status stripe for materials: bags, bank, partial or none. Learned recipes show their skill up chance (such as 75%) in a column between the icon and the name. The icon of a recipe you haven't learned is gray and dimmed. A glowing infinity marks recipes that are new in Forever (gold) or changed in Forever (blue).
- The recipe you last clicked in each profession is selected again when you come back to it.
- Hover a recipe to see where it comes from: every trainer of your faction known to teach it, nearest first, the ones that will teach you at your rank ahead (up to 5, then "+N more"), the vendors that sell it, the quest that rewards it and who gives it, or the creatures, chests and dungeons it drops in. The recipe panel names the nearest trainer, with how many others. Trainers are matched by the recipe's name or by the item it makes (Smelt Steel is listed as "Steel Bar"). A vendor or quest that is only there for a holiday names it ("Fariel Starsong (Moonglade, Lunar Festival)"). A vendor seen in Forever without the recipe in stock is listed last, grayed, as **Not Seen in Stock**, and waypoints go to another vendor first.
- Unlearned recipes show the skill they need ("Requires skill 150"). The recipe icon in the panel shows how many items one craft makes ("2", or "2-4").
- Under a recipe's name, a **skill up strip** shows where it is orange, yellow, green and gray, with a mark at your skill and the skill ups the typed quantity should give. **Hide Skill Ups at 300** (Options, General, Main Window) hides skill up colors and chances for a profession at 300.
- A recipe whose item no player has found yet in Forever is marked **Not Discovered Yet**. Recipes only the other faction can learn are hidden.
- **Sources** button, at the start of the line that says where a recipe comes from: drops down a list of every trainer, vendor, quest and drop for the recipe, the items its pattern comes out of and the recipes that craft it. Each one shows its zone, how far away it is, and notes such as a limited supply or its drop chance; a click sets a waypoint to that exact one. A green check marks the sources seen in Forever, a gray ? the ones from older data that are not confirmed yet, and the tooltip's Data line says which kind of data it is. A quest shows its level and whether you have done it, and its tooltip what it requires. When the recipe's item can be traded and an auction price is known, an **Auction House** row with that price stays at the top, and a click on it searches the auction house. A list too long to show whole gets a tab for each kind of source.
- A vendor that is a rare spawn is marked "Rare Spawn". Asking for a waypoint to it again moves to the next place it can appear, and the Skill Up Route does not count on it.
- A recipe whose only vendor has not been added to Forever says "Not in Forever Yet" and lists no source.
- Dropped recipes show their drop chance. One counted in Forever says how many were looted for it ("~1.1% (183 Looted in Forever)"), or shows only the count below 20 looted; the rest are 1.12's figures and say "(Classic Rate)". A 1.12 figure that Forever's kills make unlikely is left out, and the line says how many were looted without a drop.
- Handing in a quest that rewards a recipe's item, or teaches the recipe itself, is recorded the way opening a trainer or vendor is.
- **Ctrl-click** a recipe, or its icon in the detail panel, to preview what it makes in the dressing room when it can be worn. **Right-click** an unlearned recipe for a waypoint to where it is learned.
- While you are dead, a profession opens with its recipes as last saved, to browse and queue from; once you are alive, its tab opens the live one again.
- **Shift-click** a recipe to link it in chat, or with no chat box open to track it in the objective tracker, learned or not, as Blizzard's window does. At the auction house it searches Auctionator's Shopping tab. Everywhere in the addon's windows, Shift-click only links or searches.

### Reagent cards
- Every reagent shows `have / need`, plus how much sits in your bank.
- Badges show what the **crafting queue** and **shopping list** already want of that reagent, with a breakdown on hover.
- A vendor badge appears when a vendor sells the reagent. Click it, or right-click the card, to navigate to the nearest vendor.
- **From bags** and **From bank** tiles show how many crafts you can make now and how many more the bank adds. Right-click the bank tile to navigate to the nearest banker.
- A **Requires** line lists tools and stations, colored by whether you have them: in bags, in the bank, or missing.
- With Auctionator, **Cost to Craft** and **Profit** lines (with **Materials You Hold Cost Nothing** under Options, General, Costs, only what you are missing is counted). Each reagent is priced at the cheapest of the vendor, the auction house or crafting it from its own reagents (a Bolt of Silk Cloth against four Silk Cloth), counting your alts' recipes too if you like. Hover for the breakdown.

### Crafting queue
- Queue recipes across any number of professions, each with its own quantity (`-` / `+` buttons, Shift for steps of 10).
- **Craft Queue** works through the list and opens each profession as needed; between recipes, a click on the game world crafts the next one. **Stop Craft** cancels the current craft and moves on. **Stop Queue** ends the run.
- Click a recipe in the queue to open it in the main window; the profession switches when needed.
- Queueing a recipe whose reagents you can craft yourself queues those first, sized to what you're short of. Leather conversions are added one deep, since each takes several of the leather below it (Options, General, Crafting Queue, Leather Conversion Depth). With only part of the materials, the queue holds back the early steps so the final crafts aren't left short.
- **Buy when cheaper:** a reagent you are short of and know how to make is queued as a craft only when its materials cost less than buying it; otherwise it goes on the Shopping List, and chat says so. The queue checks again on its own as your stock, the Transfer Planner or the prices change. Materials you already hold count as free unless **Count Held Materials as Free** is unticked, and **Buy Reagents When Cheaper** turns the price check off (both under Options, General, Crafting Queue).
- Rows are marked when something is missing: red when no one has it, blue when it's in the bank, pink when it's waiting in the mailbox. A missing reagent another character has queued to craft is named in the tooltip, and the mark turns yellow when their crafts cover all of it.
- **Queue Needed (N)** in the recipe panel queues exactly the crafts your queues still need of what that recipe makes (441 Bronze Bar needs 221 Smelt Bronze). Its tooltip says who needs it. On another character's profession it queues for that character.
- A row's tooltip shows what its crafts cost in materials and the profit from selling them at the auction house. The bottom of the window shows the same for the whole queue, and its tooltip how much of the materials you already hold and how much is still to buy. The tooltip's lists (missing materials, from the bank, in the mailbox, from other characters) each have a heading in their own color.
- Each row shows its skill up color and chance, and "+3" for the skill ups its crafts should give, calculated top to bottom as your skill rises. The status line shows the skill the queue should take each profession to, and a row's tooltip says when the recipe turns its next color.
- **Enchants** can be queued with a quantity to plan and shop for their materials. The queue runner skips them; each one you apply with the Enchant button comes off the queue.
- What the queue is short of goes on the shopping list by itself and follows the queue as it changes (with the shared list, the queues of all your characters of the same faction). Shared materials are counted once. With the shared list, an item one character has queued to craft comes off the list, and its materials go on instead. Quantities you change or add yourself are kept; **Reset to Queue** in the shopping list undoes your changes to the queue's items.
- The **character picker** in the title bar shows and edits another of your characters' queue (it crafts only on that character); the Transfer Planner follows it and shows who should send that character what.

### Shopping list
- Shared by all your characters of the same faction (the default), or one list per character, with needed, owned, alts and to-buy columns.
- Click an item to search for it at the auction house, with how many are still to buy. Click its Need number to type a new quantity. Right-click for a menu: Search the Auction House, Waypoint to Vendor, Change Quantity, Find Recipes and Remove. A row whose item a known vendor sells also has a waypoint button beside its x.
- With Auctionator: a unit price per item, a cost column, an estimated total, and an Auctionator shopping list named ProfessionsForever that always holds what is still to buy.
- Export as plain text.
- **This Character Only:** with the shared list, list only what this character's queue needs and what it added by hand.
- With Auctionator, a vendor's price is used where it beats the auction price, and a search at the neutral auction house doesn't change your costs (its price shows as its own line).
- A vendor price is what your character pays, with the Bartering talent and the Honored reputation discount taken off, and the Vendor Price line says how much is off. When another character of yours has more points in Bartering, the list and the vendor's Buy List confirmation say who and what buying there would save.
- A material a vendor sells for less than its auction price stays off Auctionator's shopping list. A click on its row sets a waypoint to the vendor; the auction search is in the row's right-click menu.
- At the auction house the list opens docked beside it and closes with it, also when the main window is closed there: always while anything is on it, only when something needs buying, or never (Options, General, Shopping List, Open at the Auction House).
- At a vendor, the **Buy List** button buys what the list still needs from that vendor. It first lists each item with its icon and cost, and the total, for you to confirm; a check box on each item picks what is bought, and an item for another character names who to send it to (Options, General, Shopping List, Confirm Before Buy List Buys).
- Items on your shopping list say so on their tooltip in your bags, bank and loot window: **On Shopping List**, **Needed by Crafting Queues** when your queues need them, and **Still to Buy**. Hold Shift for each character's queued recipes that use it. **Made by Queues** says how many another character's queued crafts cover, and **Crafts Into** on a raw material such as ore says what it is smelted or crafted into that your queues need.

### Alt inventory and transfer planner
- With Syndicator active, it does the tracking: other characters' bags and bank are read from its data, and this addon scans and saves no inventory of its own. Characters hidden in Syndicator are skipped.
- Without Syndicator, every character's bags and bank are cached account-wide as you play. The cache is a snapshot, so it can be out of date.
- A third **From alts** tile shows how many extra crafts the enabled alts could add on top of bags and bank. It never counts as materials you have now.
- Tooltips on the tile, on a reagent's alt badge and on shopping list rows show which character holds what and how much to transfer.
- Settings choose the mode: **Never** (alts ignored), **Show only** (shown, but shopping is unchanged) or **Include in planning** (default: enabled alts supply materials, so only the remainder is bought). Each character can be enabled or disabled, or removed from the cache. In the Transfer Planner, every character holding a needed material is listed under its name: tick or untick it to take the material from that character or not, or type an amount to take exactly that many (right-click a row to let the planner decide again). Once you change any character for a material, the planner no longer fills the rest from the others; what is left shows as unavailable.
- The **Transfer Planner** window lists, per character, what to retrieve for the whole crafting queue and for what you added to the Shopping List by hand, and what nothing can supply. Nothing is mailed for you. Once items move, the plan shrinks on its own.
- **Sending between characters** follows the queues on its own: when you log into an alt it prints what to send to each character whose queue needs its materials, and opening a mailbox shows the same list in the Transfer Planner, with a **Mail** button that attaches it. Change or clear a queue and the list follows. Items a character added to the Shopping List by hand are sent to that character the same way.
- **Mail** puts short stacks together in your bags first, attaches the fewest stacks it can and fills in an empty subject (Crafting Materials, Gear to Disenchant or Manual Transfer).
- **Mail counts as a third place your items can be.** What waits in a character's mailbox is that character's, so it isn't asked for again or bought, including auction purchases you haven't collected. At the mailbox, **Collect from Mailbox** takes what your queue needs (never cash-on-delivery mail). Viewing another character's plan shows what waits in its mailbox.
- The Transfer Planner opens by itself at a mailbox or bank when there is something to send, collect or withdraw, and closes again with it.
- **Manual Transfers** (the letter button in the Transfer Planner's title bar) send items or gold between your characters, apart from any queue: pick a character, an item (type it, or drop a stack from your bags on the window) and an amount, and/or gold, then **Send** or **Ask**. They show on the sender's list, login reminder and mailbox prompt, and the Mail button attaches them. Click one to change it; click its X or right-click it to remove it. Soulbound items are refused.

### Linked accounts
- Two of your WoW accounts can share what their characters know. Log in a character on each at the same time, then name each one on the other: Options, General, Linked Accounts, or `/pf link <name>` with the full name. Nothing is shown to a character that was only named by someone else. A name you entered that has not answered is listed as "Waiting for"; click its x to stop waiting. If that character is not online, chat says so. Linking may not work on a trial account.
- Once linked, each account has the other's characters with their professions, known recipes and cooldowns: in the Overview's Character menu, in the Cooldowns window, and wherever a tooltip or list names your characters that know a recipe.
- The data is sent by whispered addon messages while a character of each account is online: everything at login, and a character again a few seconds after its skills, recipes or cooldowns change. Bags, bank and mail are not sent; Syndicator's own account sharing covers those.
- The Linked Accounts page lists each linked account with the characters it sent and how long ago each was updated. **Unlink** forgets the account and removes those characters here; unlink on the other account too. A character you remove under Options, General, Alt Inventory is not added again.

### Disenchanting Mode
- On the Enchanting tab, the dust icon swaps the recipes for the gear in your bags and bank that can be disenchanted, plus the unbound gear on your other characters (to mail over). The list has the recipe list's search, sort, groups, row spacing and filters (quality, bank items, other characters, equipment set pieces, only what's worth disenchanting).
- Pick an item to see what it may give, with chances and amounts, and whether it's worth more sold to a vendor, disenchanted or sold at auction (with Auctionator, after the auction house cut). The best choice is highlighted, and the Disenchant button casts Disenchant on it. Items in an equipment set are marked and ask for confirmation first.
- Auction is only the best choice when it wins by more than a listing's deposit: 24 hours by default, or 2 or 8 hours, or not counted (Options, Disenchanting, Auction Deposit).
- Gear waiting in your mailbox is listed under **In Your Mailbox**; at a mailbox, **Collect from Mailbox** and **Collect All** take it into your bags, ready to disenchant.
- Gear on another character has **Add to Transfer Plan**, which asks that character to mail it to you.
- The Disenchanting Mode footer cell (with a count of what you could disenchant) and quick button open Enchanting straight into the mode. On a character without Enchanting, they and `/pf de` list the gear you could send your enchanter. Pick your main enchanter under Options, Disenchanting, or at the bottom of the right-click enchanter menu.

### Tooltips
- Everything the addon adds to tooltips can be set under **Options, Tooltips**. The **Layout** page builds each kind of tooltip line by line, with a tab for items, recipes, crates and writs, Shopping List rows and the addon's other windows: drag parts to reorder them, add or remove them, place blank lines, or leave a part to the detail key. The other pages set the detail key (Shift, Ctrl or Alt), the "Hold Shift for details" hint, spacing and indent. A preview beside the options shows the result as you change it.
- The addon's lines sit in a box labeled ProfessionsForever. **Group the Addon's Lines** (Options, Tooltips, General) picks an outlined box, a label and line or a shaded panel, or turns it off.
- An item that teaches a recipe (a pattern, plans, a formula) says where the recipe comes from and which of your characters know it or could learn it. Sources are listed one to a line, nearest first; the first few show, and the detail key shows the rest.
- The **Open Hovered Recipe's Sources** key binding shows the Sources list of the recipe under the mouse in a popup, on any character.
- Vendor Price shows on any item a vendor sells. The addon leaves out an auction price that Auctionator or Blackwater Forever already shows.
- The recipe list's tooltip normally opens over the recipe panel. **Options, Tooltips, Recipes** can dock it beside the main window instead (on its left or right; level with the recipe you point at, or always with the top of the list), so the reagents stay readable, or show it only while the detail key is held.

### Disenchant advice and your own results
- Weapons and armor that can be disenchanted say what to do with them on their tooltip: Disenchant, Vendor or Auction, with the best lit and what it earns. Hold Shift for every result with its chance and value. Options, Tooltips, Disenchant Results sets when and how much it shows.
- Every disenchant your characters do is recorded, by item level. Under each expected chance, Disenchanting Mode and the tooltip show how often you've really seen that result, your average amount, and what your disenchants were really worth, grayed until 100 disenchants of that kind are recorded.
- Disenchanting Mode's **Seen Results** view lists everything recorded, by kind of item and item level, next to the addon's chances and amounts, in red where they disagree: a result the data doesn't list, an amount outside its range, or a rate too far from its chance to be luck. Its **Log** view lists each disenchant, newest first: when, which character, the item and what it gave.
- After each disenchant, a banner shows the item with its icon, each result with its amount and the auction price of one, and what they are worth in total. It fades after a few seconds, or its X closes it. With Disenchanting Mode open it comes up in the top right of the item's panel, otherwise near the top of the screen, where you can drag it to move it. Options, Disenchanting, **Show Disenchant Banner** turns it off.

### Recipe Search
- Find any recipe in the game, in any profession, learned or not, by name or by reagent. Hover a recipe for what it makes, its reagents, which of your characters know it and where it comes from (trainer, vendor, quest or drop); Ctrl-click one you have not learned for a waypoint there; click one of your recipes to open it.

### Quick buttons and Skill Up Route
- A movable bar of icons opens the Overview, settings, crafting queue, shopping list, transfer planner, cooldowns, Skill Up Route, Recipe Scout (hidden until switched on), Camp, Crates and Writs, Recipe Search and Disenchanting Mode without the main window, each with a count of what is waiting. It can also have a button for each profession with a crafting window, which opens it like its tab; a list beside Show Profession Buttons picks which professions get one, per character. Lay it out in fixed columns or rows, growing from any corner (Options, Quick Buttons, Buttons).
- Every quick button can have a key, even with the bar hidden: under Options, Quick Buttons, Key Bindings, or the game's Key Bindings, AddOns, ProfessionsForever. Profession 1 to 5 are your professions with a crafting window, in tab order. Or type `/pf bind` (or click Mouseover Keybinding on that page), hover a quick button and press a key; right-click a button to unbind it, Escape to finish. Each button shows its key in its top left corner.
- The Skill Up Route window shows a leveling route calculated for your character: for one of your professions, one you have not learned yet, or another of your characters'. It uses the recipes you know, the ones trainers teach and the ones a vendor always sells, counts the skill ups from parts made on the way, and picks the cheapest route at your Auctionator prices, the one that leaves the most after selling what you make, or the one with the fewest crafts. The rank you are leveling comes first, with each step's cost and everything the rank takes in total. Queue to Skill N and Queue Next Step hand steps to the Crafting Queue, so the Shopping List and Transfer Planner cover a whole rank in one trip; the queue stops a step at the skill it ends at, and neither button queues past the cap of the rank you are leveling. Click a step to open its recipe, Shift-click to queue it, Ctrl-click for a waypoint to where it is learned. Under the list are the estimated totals to each rank's cap; hover one for what makes it up: materials, recipes to learn and rank training, and with Most Profit what the crafts sell for.
- **Add a craft to the route:** for something you were going to make anyway (bags to sell, a piece of gear), add a number of crafts of a recipe and the route is calculated again around them. Use **Add Craft** in the Skill Up Route window, **Add to Route** in the recipe panel (it takes the number in Qty, for your own professions below 300) or Alt-click on a recipe in the list. The crafts go first, as early as they can be made. Any recipe that still gives skill ups can be added, also one with a cooldown or one you have yet to find. Each one you craft lowers the number, and Alt-click on the step removes it.

### Side windows
- The crafting queue, transfer planner and shopping list share a row of buttons to open and close each other.
- Side windows dock beside the open auction house, beside the main window, or beside the open mailbox or bank while the main window is closed, and always stay on screen: at a large UI scale they get shorter, and with no room beside the main window one docks over it. Pin a window to keep it in place.
- A side window you drag snaps beside, above or below the other side windows, the main window, the mailbox, the bank and the auction house, in line with their edges, and flush to the edges of the screen. Hold Shift to move it freely. A side window dropped against the auction house, the main window, the mailbox or the bank moves with that window afterwards.
- **Minimize:** the button beside the gear hides the main window and the side windows that were open, and the open profession stays open. The Professions keybind, `/pf` or the minimap button brings it all back where it was. Only the window's X closes it: Escape, the Professions keybind, `/pf`, the minimap and micro-menu buttons, the game closing the profession and entering combat all minimize it. Options, General, Main Window has three settings for it: **Show a Bar While Minimized** leaves a small bar that can be dragged anywhere, with a + to bring the window back; **Close Instead of Minimizing** makes Escape and the Professions key close the window; **Reopen After Combat** brings it back when a fight ends.

### What's New
- After an update, the first login shows a short list of what's new. `/pf whatsnew` or the What's New button under Options, About shows it again. After skipping updates, it shows each missed version's notes in turn, oldest first. Older and Newer step through the notes of earlier versions.
- The version is shown at login, with a note when another player has a newer version (Options, General, Notifications).

### Camp
- The **Camp** window (footer cell, quick button or `/pf camp`) lists Forever's camp features: the tent, chair, campfire kits and every profession's camp feature (anvil, loom, mana well, fishing hut and the rest), each used up when placed. Below **Essentials** they are grouped as **Camp Features (In Bags)** (with a Place button; in the bank, the count), **(Craftable)** (Craft opens the recipe), **(On Alts)** (who holds it or can craft it) and **(Unlearned)** (the skill it needs; collapsed at first). Click a group's header to fold it.
- Placing an item needs its profession (not the recipe): a character holding one without the profession sees "Needs Leatherworking" instead of Place. Camp features share one cooldown and campfire kits another; both show at the top, and Place waits while its cooldown runs. Hover an item for who has it, who can craft it and the skill it needs. The Camp quick button shows the camp features' cooldown while it runs; the footer cell shows both cooldowns.
- The Cozy Sleeping Bag and the Pouch of Violet Dust toy, which are never used up, are in their own **Essentials** group at the top on a character that has them, with a Use button that shows their cooldown while it runs.
- The camp items come from `Data/Camp.lua`, generated from the game's data by `tools/gen_camp.py`.

### Crates and Writs
- The **Crates and Writs** window (footer cell, quick button or `/pf crates`) helps you pick which Waylaid Crates and Craftsman's Writs to do. Crates pay Merchant's Favor and writs pay reputation with your faction's camp. Your standing, Favor and Performance Bonus are along the top.
- **Held** lists the crates and writs your characters hold. Each crate shows its cheapest fill and how you would come by it: from what you have in hand, then what your alts can send, then crafting it or buying it. The right column is the cost per Favor (per reputation for a writ). What you already hold counts at its full price, since you could sell it instead, and so does the crate or writ itself, at its auction price less the cut; the cost is green when it is all in hand. The column before it is what the hand-in pays. Holding several of one crate, pick how many to fill in the number box beside the row's button: the fill, the Favor and the button follow it. A writ this character has delivered reads **Delivered**.
- The row's button does the next step: **Queue** queues the crafts (with the crafts of their reagents first), **Shop** puts what is missing on the shopping list, **Fill** fills a crate once its fill is in your bags, and **Waypoint** points to the customer or the camp. Right-click a row for the waypoint; hover it for every fill and its cost.
- **Buy Crates** ranks every crate by what buying it at the auction house and filling it costs per Favor. **Buy Writs** rates writs with an auction price per reputation, and sealed writs as an average over the orders they can open into. **Shop** on a row puts that crate or writ on the shopping list; click any row to search the auction house for it.
- Writs are listed under the zone they are delivered in, in Held and in Buy Writs, so one trip covers a zone. The **Zones** dropdown sets the order of the zones (Most Writs First, Cheapest Writ First, Most Reputation First, Alphabetical) or turns the grouping off with Don't Group. **Collapse All** on the Writs heading closes every zone, or opens them all.
- A character can deliver each writ only once. The writs each of your characters has delivered are remembered for good: a delivered writ you still hold is hidden from Held until you tick **Show Delivered Writs** (it is then grayed and marked Delivered), it is left out of Buy Writs, the footer and the quick button, and a sealed writ's cost counts the chance of opening one you have already done. A delivery also pays coin (up to 1g, 2g 50s or 6g by tier), and Expert and Artisan writs need level 20 and 35, shown on the row when your character is below it. Under On Other Characters, a green check mark after the holder's name means that character has delivered the writ and can't use it.
- A crate has a Forged Delivery Receipt's icon before its name when a receipt is the cheaper reputation: only between Friendly and Exalted, and only when it beats your cheapest writ. Its tooltip shows the numbers.
- What Artisan, Elite and blue crates pay isn't known yet: hand one in and the addon remembers it. A Performance Bonus double is not mistaken for the base pay.
- Crate and writ tooltips in your bags show the same pay and fills (Options, Tooltips, Layout, the Crates & Writs tab).
- The crates and writs come from `Data/Orders.lua`, generated from the game's data and forever-db by `tools/gen_orders.py`. 1 writ has no customer on record; yours is remembered when you hand one in.

### Recipe Scout
- Entering a zone opens the **Recipe Scout** window, once per zone each session, listing the recipes you have not learned that you can get there: sold by a vendor (marked Limited Supply when the vendor's stock runs out), taught by a trainer once your skill is high enough, rewarded by a quest you can take, or dropped by a creature or held by a chest or other object. Inside a dungeon or raid it lists what its creatures and chests drop. Within a profession, recipes are grouped under whoever offers them, nearest first; each of those shows how far it is, in yards, with an arrow that points the way and turns green when you are heading toward it. `/pf scout` opens it again.
- Each recipe shows the icon of what it makes and the skill it needs. Click one to open it; right-click it, or click the line of whoever offers it, for a waypoint to that vendor, trainer, quest giver or drop. While the window is open it follows the zone you are in. Shift-click ignores a recipe in that zone for this character; **Show Ignored** lists them again.
- A recipe you already bought and have not learned says whether it is in your bags, bank or mailbox, and does not open the window on its own. Recipes of a specialization you do not have (Goblin Engineer, Weaponsmith and the like) and creatures friendly to your side are left out. Darkmoon Faire merchants are listed only while the faire is in that zone, Winter Veil vendors only during the Feast of Winter Veil, and Fariel Starsong's firework recipe quests only during the Lunar Festival.
- The **Drops** dropdown lists all drops, only the recipes that drop nowhere but in this zone, or none. The window reopens where you dragged it, and its pin keeps it open and lists each zone you enter.
- Opening a vendor records which recipes it sells in a limited supply, and the window follows that over the built-in data.
- A creature's tooltip names the recipes you have not learned that it drops, as the **Drops** setting lists them (not inside dungeons, where the game hides which creature it is).
- Options, General, Recipe Scout turns off opening on its own and chooses what it lists: vendors, limited supply, trainers, quests, drops, and recipes you already have.

### One-Click Fishing
- Bind a key under Options, One-Click Fishing (or the game's Key Bindings). Press it to cast, and again to catch when the fish bites. It only catches your bobber, never a nearby NPC.
- A press gets you ready first: it puts on your fishing gear set (picked per character), your best pole and your best lure, then casts. Each step can be turned off, and chat says what was equipped.
- **Skip the Lure While Holding** (Shift, Ctrl or Alt): that key held with the Fishing Key casts without putting a lure on. With Automatically Apply Your Best Lure off it becomes **Add a Lure While Holding**, putting your best lure on just for that press. It works when the Fishing Key with that modifier is bound to nothing else.
- Your normal gear goes back on when you mount, after a while without fishing (2 minutes by default) or when combat ends, each an option; or press the Swap Back key or type `/pf swapback`.
- **Louder Fishing Sounds** turns sound effects up while your line is out and puts your settings back after. It can also mute music and ambience, and keep sound on in the background.

### Recipe cooldowns
- A recipe with a cooldown (transmutes, Mooncloth and the like) shows the cooldown's length above the description in the recipe panel, then either "ready" or the time left. A recipe on cooldown also shows its time next to its name in the list, and its craft buttons are off until it is ready.
- Which recipes have a cooldown, and how long it is, comes from `Data/Cooldowns.lua`, generated from the game's data by `tools/gen_cooldowns.py`. A character's cooldown recipes are tracked once they are known, so the **Cooldowns** window lists every character's, ready ones first, with recipes that share a cooldown counted once as ready. Click a row of the current character to open that recipe, switching profession if needed. Right-click a row to ignore that cooldown for that character for good; tick **Show ignored** to list the ignored ones and right-click again to turn one back on. The Salt Shaker is tracked the same way on every leatherworker with the skill to use one (250), and Dedicated Study on every character that knows it; a click on its row casts it when it is ready. The window closes when combat starts and can't be opened during combat. A cooldown a character can't use yet is listed in gray with the skill it takes, in red while the character is below it.
- At login, one chat line per character names its ready cooldowns (recipes sharing a cooldown are grouped, like "Transmute (9)"); an option turns it off. The minimap tooltip shows how many are ready.
- The crafting queue crafts a tracked recipe once at a time and skips it while it is on cooldown.

### Bank awareness
- The bank is scanned whenever you open it and remembered per character.
- With Syndicator installed, live bank counts are used instead.

### Navigation (optional)
- Waypoints go through **Polestar** (when its integration setting is on), **Shortest Path Forever**, **WaypointUI** or **TomTom**; Options, Integrations, Waypoints picks one.
- Targets: vendors for a recipe or reagent, the nearest trainer for a profession tier, the nearest banker.
- Darkmoon Faire vendors are offered at both faire sites, Mulgore and Elwynn Forest, to either faction.
- **Track Location** (the check box in the recipe panel) on an unlearned recipe sets a waypoint to the nearest trainer or vendor that teaches it, from the shipped NPC data, the trainers and vendors you have visited and, for vendors, Questie. Where no location is known, the recipe panel says so. Right-clicking an unlearned recipe in the recipe list, Recipe Search or the Skill Up Route, or the recipe panel's source line, sets the same waypoint.
- Trainers, bankers and vendors you open are remembered (with the recipes and items a vendor sells), so the lookup improves as you play. They are saved account-wide and only used for characters of a faction that has opened them, or that the built-in data lists them for (a neutral vendor opened on one faction serves the other too).
- `Data/ClassicNpcs.lua` ships the profession trainers, bankers and vendors of reagents and recipes from [cmangos/classic-db](https://github.com/cmangos/classic-db), so navigation works without Questie, with the trainers Forever added from ForeverTDB, the recipe vendors it added from forever-db, and the trainers and bankers only QuestieDB has. `Data/RecipeSources.lua` ships who or what each recipe is learned from: trainers, vendors, drops, objects and quest rewards, from QuestieDB, forever-db, ForeverTDB and classic-db, each under the best source that has it. `tools/gen_npcs.py` generates both (task **Update NPC data**; run `tools/gen_recipes.py` first), with `tools/recipe_sources.py` gathering the recipe sources. Recorded NPCs win over them.
- `Data/Npcs.lua` ships NPCs players recorded in game, including ones classic-db lacks. `tools/merge_npcs.lua` merges players' `SavedVariables/ProfessionsForever.lua` files into it: `luajit tools/merge_npcs.lua <file>...`. The files are run in an empty environment and validated, but still only merge ones you trust.
- **Export Recorded Data** (Options, Recorded Data, or `/pf export`) puts everything you recorded into one string to copy and send to the addon's author: the trainers, vendors and bankers you met and your disenchant results. It holds no character names or inventory. `tools/decode_export.py <file>` turns a file holding such a string into a Lua file `tools/merge_npcs.lua` takes.
- Right-click Polestar's arrow, or use the **Clear waypoint** button, to remove it. Waypoints also clear on arrival.

### Look and feel
- Five skins: **Forever** (the game's own art, the default for new installs), **Modern Dark**, **Blackout**, **Classic** and **Minimal**, plus an **EllesmereUI** skin when EllesmereUI is installed. Pick them from the Skin drop-down on the Appearance page.
- **Animated Skill Bars** fill the skill bars with the game's animated profession art (on for new installs).
- Adjustable font (by default Game Default, the game's own font for your client's language, so Korean, Chinese and Russian text shows), font size, scale, background opacity and accent color.
- Translated for the German, French, Spanish, Italian, Brazilian Portuguese, Russian, Korean, Simplified Chinese and Traditional Chinese clients; it follows the game's language. The translations are machine-made.
- Blizzard's own sounds for opening and closing the window, the crafting queue, the shopping list and the settings, and for switching tabs.
- The default professions keybind and the micro-menu Professions button open this window.

## Installation

1. Copy the `ProfessionsForever` folder to your AddOns directory:
   `World of Warcraft/<client>/Interface/AddOns/`
   This addon targets WoW: Forever only.
2. Start the game, or run `/reload` if it is already running.

The addon declares only **optional** dependencies, so it loads fine without any of them.

## Usage

| Action | How |
| --- | --- |
| Open or minimize the window | Professions keybind, `/pf`, the minimap button, or the micro-menu Professions button |
| Open a profession | Click its tab or Overview card |
| Add a recipe to the queue | **Add to Queue** in the recipe panel |
| Put missing reagents on the shopping list | Queue the recipe; the list follows the queue (click the red banner to open it) |
| Navigate to a vendor, trainer or banker | Right-click a reagent card, profession tab or the **From bank** tile |
| Scale the window | Ctrl + mouse wheel on the title bar |

## Optional integrations

| Addon | What it adds |
| --- | --- |
| **Auctionator** | Prices, crafting costs and profit, cost totals, an Auctionator shopping list kept in sync, disenchant values; prices update as soon as a scan or search finishes. "Auction Scan: 2h Ago" in the shopping list, Crates and Writs, Disenchanting Mode and the cost and profit tooltips, red once older than Prices Are Old After (24 hours by default), and "(3 Days Old)" on a single price last seen too long ago. While the auction house is open, a **Search** button in the recipe panel searches the Shopping tab for what the recipe makes and its reagents |
| **Advanced Market Tool** | Auction prices for crafting costs, profit, cost totals and disenchant values, in place of Auctionator's: Options, Integrations, Auction Prices picks the source. It has one price for every random enchantment of an item, and no scan time or neutral auction house prices. With version 2.9, Shopping List costs use what its saved listings would cost for the quantity, and its merchant prices fill in vendor prices the addon doesn't have. It files a scan at the neutral auction house under your faction and shares it, so after one, by you or by a player it shares prices with, its prices may be the neutral ones |
| **[Blackwater Forever](https://www.curseforge.com/wow/addons/blackwater-forever)** | With Auctionator (it doesn't work with Advanced Market Tool): keeps the neutral auction house's prices out of Auctionator's, so costs and profits always use your faction's price, and shows both on Auctionator's tooltip lines. The Neutral Auction Price comes from it |
| **Syndicator** | Live bank counts, and the inventory of your other characters for the alt features |
| **Questie** | More vendor locations. Current Questie releases keep their database in the separate **QuestieDB** addon, which is read directly, so QuestieDB alone is enough; older Questie releases that bundle the database work too |
| **TomTom**, **WaypointUI**, **Shortest Path Forever** or **Polestar** | Waypoints and the navigation arrow; with Polestar, multi-step routes are printed to chat |
| **TradeSkillMaster** | At the auction house, Shift-clicking an item in the addon's windows searches it in TSM's open auction tab, when no chat box is open |
| **EllesmereUI** | An EllesmereUI skin for the windows; side windows dock beside its bank window |

Features that need a missing addon are hidden rather than shown disabled. Each has its own page under **Integrations** in the options.

## Slash commands

| Command | Action |
| --- | --- |
| `/pf`, `/professions`, `/professionsforever` | Toggle the window |
| `/pf queue` | Toggle the crafting queue |
| `/pf shop` | Toggle the shopping list |
| `/pf transfer` | Toggle the transfer planner |
| `/pf cooldowns`, `/pf cd` | Toggle the cooldowns window |
| `/pf camp` | Toggle the Camp window |
| `/pf crates`, `/pf writs` | Toggle the Crates and Writs window |
| `/pf scout` | Show the Recipe Scout window for this zone |
| `/pf recipe` | Toggle Recipe Search, searching by recipe name |
| `/pf reagent` | Toggle Recipe Search, searching by reagent |
| `/pf de`, `/pf disenchant` | Toggle Disenchanting Mode: on your own Enchanting, or without Enchanting, the gear you could send your main enchanter. It can't open Enchanting itself; use a macro with `/cast Enchanting` and then `/pf de` |
| `/pf track shop` | Turn the shopping list's Track on Screen on or off |
| `/pf bind` | Mouseover Keybinding: hover a quick button and press a key to bind it; Escape to finish |
| `/pf swapback` | Put your normal gear back on after One-Click Fishing |
| `/pf route` | Toggle the Skill Up Route window |
| `/pf whatsnew` | Show what's new in this version |
| `/pf export` | Show your recorded data as a string to copy and send in |
| `/pf link <name>` | Link the account of that character, another WoW account of yours; without a name, open Linked Accounts |
| `/pf options` | Open the settings |
| `/pf reset` | Reset window position and size |
| `/pf clearway` | Remove the active waypoint |
| `/pf help` | List the commands |

Diagnostics for bug reports: `/pf debug tools`, `/pf debug cooldowns`.

## Settings

Open them with `/pf options` or the Options button in the title bar. Each category page links to its pages. The **Search Options** box above the page list finds a setting by its name, its page or the text of its tooltip; click a result to open its page at that setting.

- **General:** **Main Window** (replace the default professions window, skill up chance in the recipe list and queue, hiding skill up colors and chances for a profession at 300, the mark on recipes new or changed in Forever, minimap button, and the three minimize settings), **Shopping List** (shared by your characters of the same faction, or per character, confirming Buy List buys, and opening at the auction house), **Crafting Queue** (Leather Conversion Depth, Buy Reagents When Cheaper, Count Held Materials as Free), **Costs** (Materials You Hold Cost Nothing), **Alt Inventory** (Never, Show only, Include in planning, and which characters may supply materials) and **Notifications** (the version at login, the newer-version note, ready cooldowns at login, opening the Transfer Planner at your bank or a mailbox) and **Recipe Scout** (open when you enter a zone, pin the window, and which kinds of recipes it lists)
- **Appearance:** **Theme** (skin, font, accent color) and **Size and Window** (scale, font size, background opacity, locking and resetting the window's position and size)
- **Quick Buttons:** **Buttons** (show, lock, which buttons and which professions get one, fixed columns or fixed rows and how many, the corner they grow from, keys shown on the buttons) and **Key Bindings** (a key for each quick button and profession, Open Hovered Recipe's Sources, and Mouseover Keybinding)
- **Disenchanting:** record your results, show seen rates, Show Disenchant Banner, main enchanter, Auction Deposit
- **Tooltips:** a page for each part of what the addon adds to tooltips (**Layout**, **General**, **Prices and Hints**, **Lines**, **Recipes**, **Disenchant Results**), with a live preview beside them
- **One-Click Fishing:** the Fishing key, getting ready (best pole, best lure, a key to skip or add the lure, a gear set for this character), swapping back (Swap Back key, when you mount, when you stop fishing, after combat) and Louder Fishing Sounds
- **Integrations:** an overview of the supported addons; under it, a page for each: Auction Prices (Auctionator and Advanced Market Tool), Blackwater Forever, Waypoints (Polestar, Shortest Path Forever, WaypointUI and TomTom), Questie, Syndicator and EllesmereUI
- **About:** version, What's New, links and credits
- Each page and category has its own reset, and Reset all options resets everything (click twice to confirm)

## Notes and limits

- **Recipe data** comes from the client, so the recipe list only exists for a profession while it is open. Queued recipes keep their own copy of their reagents.
- **Crafting automation:** the game only lets an addon start a craft from a click. Between recipes the queue waits, then crafts the next one when you click the game world; switching to another profession needs a click on Craft Queue. Stop Craft uses a secure button to cancel the current cast.
- **Source information** for unlearned recipes is limited: Blizzard supplies none on this client, so it comes from the shipped recipe sources (trainers, vendors, quests, drops and objects), Questie and the trainers and vendors you have visited.
- Navigation features depend on third-party data and have not been verified against every vendor or trainer.

## Development

Edit the files in this folder and run `./deploy.sh` to replace the installed copy. The AddOns path is read from the first argument, the `WOW_ADDONS_DIR` variable, or a `.addons-path` file next to the script. In VS Code, the default build task (Ctrl+Shift+B) runs it. Use `/reload` in game afterwards.

Before deploying, `tools/check.py` (the "Check addon code" task) checks the code without the game: syntax, globals that don't resolve or are set by accident (against `tools/known-globals.txt`), unused locals, and the `.toc` against the files on disk. Edit `README.md`, not `README.txt`: `tools/gen_readmes.py` (the "Build readmes" task) builds the packaged `README.txt` from it. Before the release commit, `tools/release_notes.py` writes `RELEASE-NOTES.md`, just that version's changelog section, which `.pkgmeta` gives CurseForge as the file's notes (the whole `CHANGELOG.md` still ships in the addon). After tagging a release, `tools/package.py` (the "Package release" task) builds `dist/ProfessionsForever-<tag>.zip` from the tag the way CurseForge packages it, to attach to the GitHub release. The "Update all data" task regenerates every generated `Data/` file from the newest Forever build; the generators share their wago.tools download helpers in `tools/wago.py`.

| File | Purpose |
| --- | --- |
| **Core/** | **Logic and data; no windows** |
| `Core/Core.lua` | Saved settings, event dispatch and startup |
| `Core/Professions.lua` | Replacing Blizzard's window, the player's professions, opening a profession, keybind |
| `Core/Commands.lua` | Slash commands and the addon compartment entry |
| `Core/Recipes.lua` | Recipe data, categories, filtering, sorting, material evaluation |
| `Core/Chain.lua`, `Core/ReagentUses.lua` | Crafting a short reagent first; which recipes use a reagent |
| `Core/KnownRecipes.lua` | Which of your characters know each recipe |
| `Core/Disenchant.lua`, `Core/DisenchantRecord.lua` | Disenchant loot tables, values, the gear that can be disenchanted and your enchanters; recording your disenchants, the log of them, your seen rates and how they compare with the data |
| `Core/RecordExport.lua` | Your recorded data as one string to send in |
| `Core/Inventory.lua` | Bag and bank counts, withdrawing from the bank |
| `Core/Prices.lua` | Auction prices (Auctionator or Advanced Market Tool), craft cost and profit |
| `Core/Tools.lua` | Tool and station requirements |
| `Core/Cooldowns.lua` | Recipe cooldowns on every character |
| `Core/Camp.lua` | Camp items: what you hold, can craft or an alt has; the shared camp cooldowns |
| `Core/Queue.lua`, `Core/QueueRunner.lua` | The crafting queue and what it needs; the runner that crafts it |
| `Core/Shopping.lua` | The shopping list and what is still to buy |
| `Core/Fishing.lua` | One-Click Fishing: the cast and catch key, getting ready, swapping back, louder sounds |
| `Core/VersionCheck.lua` | The version line at login and the newer-version note |
| `Core/Debug.lua` | `/pf debug` diagnostics; never packaged |
| **Alts/** | **Other characters** |
| `Alts/AltInventory.lua` | Account-wide cache of every character's bags, bank, mail and unbound gear |
| `Alts/AltProfessions.lua` | Every character's professions, and browsing another character's profession |
| `Alts/AccountLink.lua` | Linking two of the player's WoW accounts, and the whispered addon messages between them |
| `Alts/TransferPlanner.lua` | Allocates enabled alts' stock against requirements; the one source of transfer and shortage results; what to fetch from your own bank and mailbox |
| `Alts/Outgoing.lua` | What each character should mail the others, calculated from their queues |
| `Alts/Mailbox.lua` | Writing and attaching a mail, reading the inbox, collecting from it |
| **Waypoints/** | **Trainer, vendor and banker locations** |
| `Waypoints/Waypoint.lua` | Navigator (Polestar / Shortest Path Forever / WaypointUI / TomTom) and the Questie lookups the Waypoint files share |
| `Waypoints/WaypointRecord.lua` | Recording the trainers, bankers and vendors you open; reading them together with the shipped NPC data |
| `Waypoints/WaypointVendors.lua`, `WaypointTrainers.lua`, `WaypointBankers.lua` | Vendor, trainer and banker navigation |
| `Waypoints/WaypointSources.lua` | The quests that reward a recipe, where its item drops and how likely, and the calendar's holidays |
| `Waypoints/WaypointSourceList.lua` | Every source of a recipe as rows for the Sources list, with what data each comes from |
| **Libs/** (others) | AceComm-3.0, AceSerializer-3.0, LibDeflate and what they need, copied from Castellan and loaded by `embeds.xml` |
| **Libs/ThreeLightsLib/** | **The shared UI library (a copy from the ThreeLightsLib repository; change it there and sync)** |
| `UI/Host.lua` | What the library needs to know about this addon: its name, the saved options, the main window's scale and lock |
| `Skin.lua`, `Controls.lua`, `Menu.lua` | Skins, EllesmereUI integration, fonts; buttons, steppers, placeholders, tooltips; dropdown menus |
| `Scrollbar.lua`, `Completion.lua`, `ItemSuggest.lua` | The thin scroll bar every list uses; type-ahead completion for edit boxes; item name suggestions (`Data/Items.lua`) |
| `KeyBinding.lua`, `Options.lua` | Binding and unbinding keys; the options window, its controls (key rows included) and the Appearance pages |
| **UI/Common/** | **This addon's own building blocks** |
| `UI/Common/ListHeader.lua` | The search, sort, category, row spacing and filter rows above the recipe list and Disenchanting Mode's list |
| `UI/Common/SidePanel.lua`, `UI/Common/CombatClose.lua` | Building, docking and pinning the side windows, their window buttons; closing windows as combat starts |
| `UI/Common/CopyWindow.lua` | The window with text to copy out of the game |
| **UI/** | **The main window** |
| `UI/UI.lua`, `UI/Shared.lua`, `UI/Redraw.lua` | The window frame, refresh and title bar; shared constants; redrawing windows once when data changes |
| `UI/SkillBarArt.lua` | The game's animated fill inside a skill bar (Animated Skill Bars) |
| `UI/ProfessionBar.lua`, `UI/ProfessionOpener.lua`, `UI/ExtraSpell.lua` | The skill bar and profession tabs; opening a profession; Disenchant and tracking spell buttons |
| `UI/RecipeList.lua`, `UI/RecipePanel.lua` | The recipe rows; the search box, filter bar and list frame |
| `UI/RecipeInfo.lua` | Where a recipe comes from, and its preview, track and link actions (shared by the list and the recipe panel) |
| `UI/Detail.lua`, `UI/DetailPanel.lua`, `UI/ReagentCards.lua` | Showing the selected recipe; building the detail panel; the reagent cards |
| `UI/Profit.lua`, `UI/Craft.lua` | Cost and profit lines; craft actions and the enchant / salvage target picker |
| `UI/Overview.lua`, `UI/Footer.lua` | Overview page and profession cards; summary cells along the bottom |
| `UI/DisenchantMode.lua`, `UI/DisenchantList.lua`, `UI/DisenchantDetail.lua` | Disenchanting Mode: switching it on and what its files share; its list; its detail panel |
| `UI/DisenchantHistory.lua` | Disenchanting Mode's Seen Results and Log views |
| `UI/DisenchantBanner.lua` | The banner shown after each disenchant |
| `UI/Minimize.lua` | The main window minimized, with or without its bar |
| `UI/WhatsNew.lua` | The What's New window |
| `UI/Minimap.lua`, `UI/Launcher.lua` | Minimap button and quick buttons |
| `UI/LauncherBind.lua` | Bind mode: hover a quick button and press a key |
| `UI/Options/` | The options pages and the page list (the window itself is the library's) |
| **Tooltips/** | **Lines added to item tooltips** |
| `Tooltips/Tooltips.lua` | The tooltip engine: parts that features register, a layout per kind of tooltip, the detail key, spacing, indent, the box and the hints |
| `Tooltips/Builder.lua` | The Layout page's builder: a tab per kind of tooltip, parts dragged into order |
| `Tooltips/Lines.lua` | Lines several tooltips share: Known By, held counts, click hints |
| `Tooltips/Prices.lua` | Auction, neutral auction and vendor price lines |
| `Tooltips/Alts.lua` | Who holds a planned item on your other characters |
| `Tooltips/RecipeItems.lua` | On an item that teaches a recipe: its sources and which characters know it; the Sources key |
| `Tooltips/QueueNeeds.lua` | On Shopping List, Needed by Crafting Queues, Still to Buy, Made by Queues and Crafts Into, the shopping list's numbers |
| `Tooltips/Disenchant.lua` | Disenchant results and the best choice (disenchant, vendor or auction) |
| `Tooltips/Preview.lua` | The tooltip preview docked beside the options while a Tooltips page is open |
| **Panels/** | **Side windows** |
| `Panels/Queue.lua`, `Panels/QueueDrag.lua` | Crafting queue window; drag to reorder |
| `Panels/Sources.lua` | The Sources list that drops down from the recipe panel |
| `Panels/Shopping/` | Shopping list window, export, on-screen tracker, item search, merchant Buy List button |
| `Panels/TransferPanel.lua`, `Panels/TransferRows.lua`, `Panels/TransferForm.lua` | Transfer planner window; its row lists; the Manual Transfers form |
| `Panels/Cooldowns.lua`, `Panels/Guide.lua`, `Panels/ReagentSearch.lua` | Cooldowns window; Skill Up Route window (the route itself is `Core/Guide.lua`); Recipe Search (by name or reagent) |
| `Panels/Camp.lua` | Camp window |
| **Data/**, **Locales/** | |
| `Data/ClassicNpcs.lua` | Shipped trainers, bankers and vendors from classic-db, ForeverTDB and forever-db, generated by `tools/gen_npcs.py` |
| `Data/RecipeSources.lua` | Where each recipe is learned (trainer, vendor, drop, object, quest reward) and each drop's chance, from QuestieDB, forever-db, ForeverDB.net, Drop Tables, ForeverTDB and classic-db, generated by `tools/gen_npcs.py` with `tools/recipe_sources.py` |
| `Data/Npcs.lua` | Trainers, bankers and vendors recorded by players, generated by `tools/merge_npcs.lua` |
| `Data/Recipes.lua`, `Data/Items.lua`, `Data/Cooldowns.lua`, `Data/Camp.lua` | Recipe, item, cooldown and camp item data generated from wago.tools |
| `Data/VendorPrices.lua` | What vendors charge for the reagents and recipe items they sell, generated from wago.tools by `tools/gen_vendor_prices.py`, with the prices seen in game that differ (`tools/vendor_prices.tsv`) |
| `Data/VendorFactions.lua` | The reputation each vendor belongs to, for the Honored discount, generated by `tools/gen_vendor_factions.py` |
| `Data/Orders.lua` | Waylaid Crates and Craftsman's Writs, generated from wago.tools and forever-db by `tools/gen_orders.py` |
| `Data/Disenchant.lua` | Disenchant results with odds, level brackets and items that can't be disenchanted, generated by `tools/gen_disenchant.py` from classic-db and wago.tools |
| `Locales/enUS.lua` | Strings |

## License and credits

ProfessionsForever is free software under the GNU General Public License, version 3 (see `LICENSE`). `NOTICE.txt` lists every data source with its terms and notices.

- `Data/ClassicNpcs.lua` and `Data/RecipeSources.lua` are derived from [cmangos/classic-db](https://github.com/cmangos/classic-db) (GPL-3.0): NPC spawns, trainer spell lists, vendor stock and limited supplies. World of Warcraft content and materials are trademarks and copyrights of Blizzard Entertainment; classic-db is not affiliated with Blizzard.
- The trainers added in Forever, and the skill and cost to learn a recipe seen on a Forever build, come from ForeverTDB ([advocaite/TrinityCore](https://github.com/advocaite/TrinityCore), GPL-2.0 or later), which itself builds on VMaNGOS, cmangos classic-db and Questie data.
- Recipe vendors, drops, objects and quest rewards come from [foreverfraddons/forever-db](https://github.com/foreverfraddons/forever-db) (GPL-3.0) and [QuestieDB](https://github.com/Questie/QuestieDB), whose team allows copying under the GPLv3 terms. QuestieDB's data will be removed on request.
- Vendors seen selling a recipe in Forever, their limited supplies, and some recipes' drops and quests: Data from [ForeverDB.net](https://foreverdb.net), used under the GPL-3.0 with its attribution term (`Data/RecipeSources.lua`, from the ForeverDB addon's data by `tools/recipe_sources.py`). ForeverDB.net is another project than forever-db.
- How often a creature's drop was counted in Forever comes from the Forever Drop Tables contributors, [valcheffnet/DropTables](https://github.com/valcheffnet/DropTables), under CC BY-SA 4.0 (`Data/RecipeSources.lua` keeps only the recipe items' counts, added up over group sizes). It includes counts from Blackthornes Farmer (MIT), EG Link output by Efficient Games (CC BY 4.0) and Everloot's public corpus (CC BY-SA 4.0); their notices are in its `LICENSE-DATA`.
- `Data/Recipes.lua`, `Data/Items.lua`, `Data/Cooldowns.lua` and `Data/Camp.lua` are generated from the wago.tools DB2 tables for WoW: Forever.
- `Data/Disenchant.lua` takes its loot tables and odds from cmangos/classic-db (GPL-3.0) and its level brackets from the wago.tools tables for WoW: Forever.

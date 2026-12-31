local _, FP = ...
local UI = FP.UI

-- What's New: the library's window (Libs/ThreeLightsLib/WhatsNew.lua) with this addon's notes. A fresh install only
-- notes the version (FP.freshInstall, Core/Core.lua). /pf whatsnew and the About page's button show the newest notes
-- again. FP.db.whatsNewSeen is the version last logged in with.

-- [version] = { { icon (in Interface\\Icons), heading, text }, ... }. A version without an entry shows nothing.
local NOTES = {
    ["0.15.0"] = {
        { "INV_Misc_Book_09", "Linked Accounts", "Play on two WoW accounts? Link them, and each sees the other's characters with their professions, known recipes and cooldowns, kept up to date while both are online. Options, General, Linked Accounts, or /pf link with a character's full name." },
        { "INV_Misc_Note_01", "Export Recorded Data", "The trainers, vendors, bankers and disenchant results you recorded fit in one string to copy and send in for the next version's data. It holds no character names or inventory. Options, Recorded Data, or /pf export." },
        { "INV_Scroll_03", "Dedicated Study in Cooldowns", "The Cooldowns window tracks Dedicated Study on every character that knows it. Click its row to cast it when it is ready." },
        { "INV_Misc_Gift_02", "And More", "Rare spawn vendors marked in Recipe Scout, the Cooldowns window closing when combat starts, and more trainers and vendors seen in game." },
    },
    ["0.14.0"] = {
        { "INV_Misc_Note_01", "Build Your Own Tooltips", "Every tooltip the addon writes was rebuilt. The new Layout page under Options, Tooltips shows each kind of tooltip line by line: drag parts to reorder them, add or remove them, or leave one to the detail key." },
        { "INV_Scroll_03", "Recipe Items Say More", "A pattern, plans or formula now says on its tooltip where the recipe comes from and which of your characters know it or could learn it. Bind Open Hovered Recipe's Sources to see a recipe's full Sources list from anywhere." },
        { "INV_Misc_Coin_02", "Vendor Prices With Your Discounts", "A vendor price is now what your character pays, with Bartering and the Honored discount taken off. When another character of yours would pay less, the Shopping List and the Buy List confirmation say who." },
        { "INV_Crate_01", "The Queue Buys When It's Cheaper", "A reagent you could craft is queued only when its materials cost less than buying it. Otherwise it goes on the Shopping List. Options, General, Crafting Queue." },
        { "INV_Misc_Map_01", "Search by Words", "The recipe search finds a recipe with every word you type, in any order, and allows for typos." },
        { "INV_Misc_Gift_02", "And More", "Advanced Market Tool 2.9 prices, a Buy List confirmation with icons and check boxes, icons in Recipe Scout, a minimized window that leaves nothing on screen, and vendor materials kept off the auction house." },
    },
    ["0.13.0"] = {
        { "INV_Scroll_03", "Every Source of a Recipe", "A new Sources button on the recipe panel lists every trainer, vendor, quest and drop for a recipe, with its zone and distance. Click one for a waypoint to it. A green check marks what was seen in Forever, a gray ? what comes from older data." },
        { "INV_Misc_Coin_02", "Cost or Profit in the Recipe List", "The new View menu above the recipe list can show what one craft costs, or its profit at the auction house, in place of the number craftable. A recipe item you can buy at auction shows its price in the Sources list." },
        { "INV_Misc_Note_01", "What Your Queue Costs", "A queued recipe's tooltip shows what its crafts cost and the profit from selling them. The bottom of the Crafting Queue shows the same for the whole queue." },
        { "INV_Misc_Map_01", "Drop Chances Counted in Forever", "A drop chance now says whether players counted it in Forever, and over how many looted, or whether it is carried over from Classic. Boss drops seen in Forever's dungeons are listed too." },
        { "INV_Misc_Wrench_01", "Pick Your Quick Buttons", "Choose which professions get a quick button, and add a Recipe Search button with its own key. Options, Quick Buttons." },
        { "INV_Misc_Gift_02", "And More", "Quests that give a recipe are noted when you hand them in, the two engineering teleporters name who teaches them, unlearned recipes are dimmed in the list, and data for the newest forever-db." },
    },
    ["0.12.0"] = {
        { "INV_Misc_Book_09", "Minimize the Window", "A new button beside the gear shrinks the window to a small bar you can drag anywhere. Escape, the Professions key and combat now minimize it too, and the + brings the window and its side windows back where they were. Only the X closes it." },
        { "INV_Misc_Note_01", "Add a Craft to Your Route", "Making bags to sell anyway? Add Craft in the Skill Up Route window, Add to Route in the recipe panel or Alt-click on a recipe adds a number of crafts, and the route is calculated again around them." },
        { "INV_Enchant_DustStrange", "Disenchant Banner", "After each disenchant, a banner shows the item, what it gave and what that is worth. Drag it to move it. Options, Disenchanting turns it off." },
        { "INV_Misc_Wrench_01", "Side Windows Snap Into Place", "A side window you drag snaps beside the other windows, in line with their edges, and flush to the edges of the screen. Hold Shift to move it freely." },
        { "INV_Misc_Gift_02", "And More", "The Salt Shaker in Cooldowns, the skill a cooldown takes shown on the ones you can't use yet, more trainers and vendors seen in game, and data for the newest Forever build." },
    },
    ["0.11.4"] = {
        { "INV_Misc_Map_01", "Shortest Path Forever", "Waypoints can now go to Shortest Path Forever, which plans the journey there and marks the nameplate of who you are sent to. Options, Integrations, Waypoints." },
        { "INV_Misc_Coin_02", "Prices Without Auctionator", "What vendors charge for reagents and recipes is now built in, and auction prices can come from Advanced Market Tool. Options, Integrations, Auction Prices picks the source." },
        { "INV_Misc_Wrench_01", "Search the Options", "A Search Options box above the page list finds a setting by its name, its page or its tooltip. Click a result to open its page at that setting." },
        { "INV_Crate_01", "Writs by Delivery Zone", "Crates and Writs lists your writs under the zone they are delivered in, so one trip covers a zone. The Zones dropdown sets the order or turns the grouping off." },
        { "INV_Misc_Gift_02", "And More", "A waypoint button on Shopping List rows a vendor sells, a cost breakdown when you hover a Skill Up Route total, bags and bank counts on reagent cards, and more trainers seen on Zephras Isle." },
    },
    ["0.11.0"] = {
        { "INV_Misc_Map_01", "Leveling Guides", "The Skill Up Route window now calculates a leveling route for your own character, no other addon needed: the recipes you know, the ones trainers teach and vendors sell, the parts worth making on the way, and the tools you need first. Pick the cheapest route at your prices, the most profit after selling what you make, or the fewest crafts. It works for a profession you haven't learned yet, or one of your other characters', too." },
        { "INV_Crate_01", "A Whole Rank in One Trip", "The rank you are leveling comes first, with everything it takes in total. Queue to Skill N puts all of it on the Crafting Queue, so the Shopping List and Transfer Planner cover it at once, and each step stops at the skill it ends at. Hover a step for what its crafts sell for and its profit or loss." },
        { "INV_Misc_Wrench_01", "The Forever Skin", "A new skin drawn with the game's own art: the metal window frame, inset boxes and red buttons. The EllesmereUI skin now matches EllesmereUI 10's window skins, and Animated Skill Bars fill the skill bars with the game's profession art. Options, Appearance, Theme." },
        { "INV_Enchant_DustStrange", "Disenchant From the Mailbox", "Disenchanting Mode lists the gear waiting in your mailbox, and your other characters' too, with what it may give and what it is worth. At a mailbox, Collect from Mailbox takes a piece into your bags, ready to disenchant, and Collect All takes them all." },
        { "INV_Misc_Bag_10", "Just This Character's Shopping", "With the account-wide Shopping List, tick This Character Only to list only what this character's queue needs and what it added by hand. The tracker, the vendor's Buy List and Export follow. At the auction house, the list opens beside it by itself, and costs use a vendor's price when it beats the auction house." },
        { "INV_Misc_Coin_02", "Costs You Can Trust", "A search at the neutral auction house no longer changes your costs and profits; the neutral price shows as its own line. Options, General, Costs: Materials You Hold Cost Nothing makes every cost count only what you are missing." },
        { "INV_Misc_Note_01", "Find the Right Recipe", "The Filters menu is in groups: Ready to Craft, Have Main Materials (only short of thread, flux and the like) and Have Some Materials, learned or not, and how much skill up you want. Under a recipe's name, a bar shows where it turns orange, yellow, green and gray, and your skill on it." },
        { "INV_Scroll_03", "Recipe Scout Points the Way", "Recipe Scout groups a zone's recipes under who offers them, nearest first, with the distance and an arrow that turns as you do. Creature tooltips name the recipes they drop, with drop chances, and right-click any unlearned recipe for a waypoint to where it is learned." },
        { "INV_Misc_Gift_02", "And More", "Trainers checked as you visit them, recipes for items nobody has found yet marked Not Discovered Yet, the other faction's recipes hidden, the queue telling you when your bags are full, cooldowns that no longer jump to 49 days, far less memory use, and a pile of fixes. The changelog has every detail." },
    },
    ["0.10.6"] = {
        { "INV_Misc_Map_01", "Recipe Scout", "Enter a zone and a window lists the recipes there you haven't learned: from vendors, trainers, quests, and the creatures and chests that drop them, dungeons included, with the skill each needs. Click one to open it, right-click for a waypoint. Shift-click ignores one, the pin keeps the window open, and /pf scout opens it again. Options, General, Recipe Scout chooses what it lists." },
        { "INV_Scroll_03", "Where Recipes Come From", "Recipe tooltips and the recipe panel now name the quest and quest giver for 103 quest recipes, and where a recipe drops. Ctrl-click sets a waypoint to the giver, the drop or the dungeon's entrance when no trainer or vendor is known. Limited supply follows what vendors really sell in Forever." },
        { "INV_Misc_Coin_02", "Search the Auction House", "With the auction house open, a Search button in the recipe panel searches Auctionator's Shopping tab for what the recipe makes and all its reagents." },
        { "Trade_Fishing", "Lure or No Lure", "One-Click Fishing has a lure key: hold Shift, Ctrl or Alt with the Fishing Key to cast without a lure, or, with Automatically Apply Your Best Lure off, to put one on just this once. Options, One-Click Fishing." },
        { "INV_Misc_Note_01", "Your Language, Your Font", "The default font is now the game's own for your client's language, so Korean, Chinese and Russian text shows. Options, Theme, Font." },
        { "INV_Misc_Gift_02", "And More", "Shift-click in the addon's windows only links or searches, as it does everywhere else; Shift-click a recipe to track it. Crates and Writs' Fill counts down, and a pile of fixes. The changelog has every detail." },
    },
    ["0.10.5"] = {
        { "INV_Crate_01", "Crates and Writs", "A new window (footer, quick button or /pf crates) lists the Waylaid Crates and Craftsman's Writs your characters hold, the cheapest way to fill each, and what that costs per Merchant's Favor or per reputation. Queue, Shop and Waypoint buttons do the rest, and Buy Crates and Buy Writs show which ones are worth buying at the auction house. Crate and writ tooltips show the same." },
        { "INV_Misc_Book_09", "Who Teaches It, Who Sells It", "Trainers are now built in for 465 recipes, up from 32, and vendors for 725, no Questie needed. That includes Forever's own trainers and recipes, the dungeon trainers and the specialization trainers. Recipe tooltips show the skill and cost a trainer asks." },
        { "INV_Misc_Gem_Variety_01", "New and Changed in Forever", "A glowing infinity marks recipes that are new in Forever (gold) or changed in Forever (blue). The recipe's tooltip says what changed: reagents, result, trainer skill or trainer cost." },
        { "INV_Misc_PocketWatch_01", "How Old Are Those Prices?", "With Auctionator, the shopping list, Crates and Writs, Disenchanting Mode and the cost and profit tooltips say when the auction house was last scanned, in red once it's old. The shopping list now keeps Auctionator's list in sync on its own, so the Send to Auctionator button is gone." },
        { "INV_Letter_15", "A Sharper Transfer Planner", "Mail puts short stacks together and attaches the fewest it can, and fills in the subject. Withdraw from Bank and Collect from Mailbox also fetch what this character has to send." },
        { "INV_Misc_Gift_02", "And More", "Stop Queue as its own button, a click on a queued recipe opens it, your specialization on the Overview, Darkmoon Faire and neutral vendors for both factions, Older and Newer buttons right here, and a pile of fixes. The changelog has every detail." },
    },
    ["0.10.3"] = {
        { "INV_Fabric_Linen_02", "Your Alts' Queues Work Together", "Hover an item to see how many your crafting queues need, how many you still have to buy, and which of your characters' queues are making it. Queue bolts on your tailor and your engineer's shopping list drops them and lists the cloth instead. Ore says what it smelts into, and Queue Needed queues exactly what's missing in one click." },
        { "INV_Enchant_EssenceMagicLarge", "Queue Your Enchants", "Queue an enchant with a quantity to plan and shop for its materials. Each one you apply with the Enchant button comes off the queue." },
        { "INV_Misc_Gift_02", "And More", "\"On Shopping List\" on item tooltips, how many a craft makes on the recipe icon, a smarter auction verdict when disenchanting, crafted reagents priced at their crafting cost, options in categories with a live tooltip preview, and a pile of fixes. The changelog has every detail." },
    },
    ["0.10.2"] = {
        { "Spell_Fire_Fire", "Set Up Camp", "A new Camp window (footer, quick button or /pf camp) lists every camp feature you hold, can craft, have on an alt or haven't learned yet. Place them with one click, and the shared cooldowns sit right at the top." },
        { "Trade_Fishing", "One-Click Fishing", "Bind one key: it puts on your fishing gear, best pole and lure, casts, and catches when the fish bites. Your normal gear goes back on when you mount or stop fishing, and bites are louder so you don't miss the splash." },
        { "INV_Misc_Coin_02", "Send Stuff by Hand", "The Transfer Planner's letter button opens Manual Transfers: send an alt an item or some gold, or ask one to send you something. Drop a stack from your bags straight on the window. At the mailbox, Mail attaches exactly the right amount, splitting stacks for you. You can ask for gear from Disenchanting Mode too." },
        { "INV_Misc_Key_03", "Keys for Your Quick Buttons", "Bind a key to any window, to Disenchanting Mode or to each of your professions. Hover a button and press a key to bind it (/pf bind). New Overview and Settings buttons, plus rows or columns, growing from any corner." },
        { "INV_Misc_Note_01", "Your Queue on Item Tooltips", "Hover an item and see how many your crafting queues need and how many you still have to buy. Hold Shift for who needs it and for which recipes." },
        { "INV_Fabric_Silk_02", "Smarter Reagent Prices", "A crafted reagent costs whichever is cheaper, buying it or making it. A Bolt of Silk Cloth is priced at four Silk Cloth when that's less, and Cost to Craft shows what it's made from." },
        { "INV_Misc_Wrench_01", "Options, Sorted", "The options are now in categories, and a new Tooltips section lets you switch every line on or off and drag the blocks into any order, with a live preview beside it." },
        { "INV_Misc_Gift_02", "And More", "A two-row footer when it fills up, a Disenchanting footer cell, a note when a newer version is out, and a pile of fixes. The changelog has every detail." },
    },
    ["0.10.0"] = {
        { "INV_Enchant_DustStrange", "Disenchanting Mode", "Hit the dust icon on the Enchanting tab and your recipes turn into a list of everything you could disenchant. See what each piece might give, whether it's worth more vendored, disenchanted or on the auction house, and zap it right there. Your alts' gear shows up too." },
        { "INV_Enchant_EssenceMagicLarge", "Disenchant advice on tooltips", "Hover a weapon or armor piece and it'll tell you whether to disenchant, vendor or auction it. Every disenchant you do gets recorded, so over time you'll see how the real drops stack up against the odds." },
        { "INV_Scroll_03", "Check in on your alts", "Pick any of your characters on the Overview to browse their recipes, and queue crafts for them. Whoever's holding the materials gets told what to mail over." },
        { "INV_Misc_Bag_10", "A shopping list that keeps itself", "Whatever your queues are short of lands on the list on its own, shared across all your characters on the same faction. Your old lists came along for the ride." },
        { "INV_Letter_01", "Mail counts now", "Stuff sitting in a mailbox counts as yours. At the mailbox, the Transfer Planner mails your alts what they need and grabs what your queue needs in one click." },
        { "INV_Misc_Gear_01", "A smarter crafting queue", "Queue something and the bits it needs get queued first. Short on materials? It won't burn them all on the first step and leave the final craft hanging." },
        { "INV_Misc_PocketWatch_01", "Quick buttons", "A little bar that opens your cooldowns, Transfer Planner, shopping list, queue and Disenchanting Mode without the main window, each with a count of what's waiting. It can have a button for each of your professions too. Drag it wherever you like." },
        { "INV_Misc_Map_01", "Tidier windows", "The queue, Transfer Planner and shopping list share one row of buttons, the side windows all match in width, and docked windows never fall off the screen. With the main window closed, they cozy up to the mailbox or bank instead." },
        { "INV_Misc_Gift_02", "And a whole lot more", "Recipe Search, the Skill Up Route (with SkillUp Forever), trainer and vendor locations without needing Questie, an Integrations page, and a pile of fixes. The changelog has every last detail." },
    },
}

UI:SetupWhatsNew({
    notes = NOTES,
    icon = FP.ICON,
    getSeen = function() return FP.db.whatsNewSeen end,
    setSeen = function(v) FP.db.whatsNewSeen = v end,
    fresh = function() return FP.freshInstall end,
})

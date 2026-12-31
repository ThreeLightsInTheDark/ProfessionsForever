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

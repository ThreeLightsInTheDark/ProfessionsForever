# Changelog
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

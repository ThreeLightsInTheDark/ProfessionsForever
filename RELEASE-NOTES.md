# Changelog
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

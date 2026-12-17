# Changelog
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

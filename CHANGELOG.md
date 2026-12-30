# Changelog

## v1.0.2

- Fixed a `SetPoint` anchor-family Lua error on `FishTabLureButton1` during repeated UI refreshes when bag lure icons are shown in the lure warning bar.

## v1.0.1

- Added a **Fishing Skill-Up Progress** bar tracking successful catches since your last skill-up against expected Classic catches per tier (`Next Skill: X / ~Y catches`), with a trainer-cap warning at `75/150/225` and automatic hiding at `300/300`.
- Added CurseForge Project ID (`1899239`) to `FishTab.toc` for automated GitHub Actions CurseForge releases.

## v1.0.0

- Initial release of **FishTab** for World of Warcraft Forever (`Interface: 16001`).
- Automatic movable fishing ledger HUD that appears when equipping any fishing pole and hides when unequipping or entering combat.
- Dynamic `Zone → SubZone` catch history with drop-rate bars, item tooltips, `Shift+Click` linking, **Spot / Zone** scope toggles, and automatic **All / Open / Pool** filtering.
- Automatic **Coastal** vs. **Inland** water classification (by geography and confirmed saltwater/freshwater catches), plus coordinate-assisted splitting for unnamed wilderness spots.
- Color-coded **Your Skill** vs. **Min Level** and **No-Miss** skill strip with Classic subzone overrides (*Bay of Storms*, *Jademir Lake*, etc.) and live observation for custom WoW Forever zones.
- Live lure timer and clickable bag-lure bar recommending the cheapest usable lure to reach No-Miss—plus WoW Forever **Luremaster** Legacy Talent detection.
- Automatic exclusion of quest fish and quest items from the ledger, plus `/ft remove <name>` for manual pruning.
- Conflict-safe double right-click fishing cast (automatically yields to `EllesmereUI`, `BetterFishing`, `FishingBuddy`, and `Angleur`).
- Inline **Settings** panel for **Character vs. Account-Wide** ledger scope, **Blizzard Classic / Modern Dark** themes, grey junk filtering, lure reminders, double-click cast, and window scale.

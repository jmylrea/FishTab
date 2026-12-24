# FishTab

A lightweight, focused fishing catch ledger and zone skill HUD built specifically for **World of Warcraft Forever** (`Interface: 16001`) with zero required dependencies.

Unlike full-suite fishing addons, **FishTab** stays completely out of your way until you equip a fishing pole—giving you a clean, movable card showing what you've actually caught in your current location, your skill vs. the zone's thresholds, and one-click lures when you need them.

## Features

- **Auto-Show HUD on Fishing Pole:** Appears automatically whenever any fishing pole (standard or custom WoW Forever) is equipped in your main hand, and hides the moment you swap back to your weapons (or enter combat).
- **Zero-Database Catch Ledger:** Records catches dynamically per `Zone → SubZone` purely from your gameplay—no bulky static loot databases.
  - Displays item icon, quality-colored name, catch count, percentage bar, full hover tooltip, and `Shift+Click` chat linking.
  - Toggle between **Spot** (current subzone) and **Zone** (aggregated across all fished spots in the zone), plus automatic **All / Open / Pool** filters whenever fishing schools or wreckage are logged.
  - Automatically excludes quest fish and quest items (including tradeable quest turn-ins like *Spotted Sunfish*) so they never distort your drop rates.
- **Automatic Coastal vs. Inland Water Tagging:** Classifies spots as **COASTAL** (saltwater) or **INLAND** (freshwater) using subzone/landlocked geography before your first cast, permanently confirmed once a signature saltwater or freshwater species is caught—and even splits unnamed wilderness beaches vs. rivers by coordinates.
- **Zone Min & No-Miss Skill Strip:** Color-codes your effective Fishing skill (`Base + Gear + Lure`) against the location's **Min Level** and **No-Miss** (`100% catch rate`) thresholds, including subzone overrides (*Bay of Storms*, *Jademir Lake*, etc.) and live self-learning bounds for custom WoW Forever zones.
- **Smart Lure Bar & Luremaster Support:**
  - Displays a live **`Lure Active: M:SS`** countdown while a lure is applied.
  - When no lure is active and your skill is below **No-Miss**—or when your character has points in WoW Forever's **Luremaster** Legacy Talent—scans your bags and displays clickable lure icons sorted with the **cheapest usable lure** that meets your goal first (supporting standard and custom Forever lures).
- **Conflict-Safe Double Right-Click Casting:** Enabled by default while holding a fishing pole; uses a release-phase `OnMouseDown` hook so single right-clicks, camera turns, quest objects, and signboards stay untouched, and automatically yields if `EllesmereUI` Double-Click Fishing, `BetterFishing`, `FishingBuddy`, or `Angleur` is active.
- **Character or Account-Wide Scope & Dual Themes:** Click the header **Settings gear** to switch between **Character** and **Account-Wide** ledgers (non-destructively), toggle **Blizzard Classic** vs. **Modern Dark** themes, filter grey junk items, adjust **Window Scale** (`90%–110%`), or disable double-click cast / lure reminders.

## Controls & Slash Commands

- **Header Buttons:** `Spots` (browse recorded locations), **Gear** (inline Settings panel), `-` / `+` (collapse catch list to compact skill bar), `X` (hide until rod re-equipped or `/ft`).
- **Native Keybinding:** Bind **Toggle FishTab Ledger** under **Options → Keybindings → AddOns → FishTab**.
- **Slash Commands:**
  - `/fishtab` or `/ft` — Toggle the FishTab ledger window (works with or without a pole equipped)
  - `/ft settings` — Open the inline Settings screen
  - `/ft scope` — Switch between Character and Account-Wide ledger
  - `/ft theme` — Toggle between Blizzard Classic and Modern Dark theme
  - `/ft cast` — Toggle double right-click casting
  - `/ft remove <item name>` — Remove a specific item from your ledger
  - `/ft clear` — Clear recorded catches for the currently viewed location
  - `/ft resetpos` — Reset window position to default

## Installation

1. Place the `FishTab` folder inside `World of Warcraft\_forever_\Interface\AddOns\`.
2. Enable **FishTab** in the AddOns menu and equip any fishing pole to display the HUD.

## License

MIT — see [LICENSE](LICENSE).

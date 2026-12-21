# Lazy Shift: Buzz-Market

A goods-sort match-3 puzzle game made with Godot 4.5. You play a bored supermarket clerk who wants to clock out early: sort the shelves, match three of a kind, and cut a few corners along the way.

## Features

- 20 hand-crafted levels across four store zones, each checked by a built-in solver
- Sneaky tricks: paint green apples red, flip mismatched ball tubes, fake designer bags
- Locked shelves: rolling shutters and fridges with frozen goods
- Four boosters: Barcode Scanner, Broom, Freeze and Turtle (slow motion)
- Rare items, lives, coins and a Shift Clock with rewards
- Plays with mouse or touch, on desktop and in the browser

In-game purchases and ads are simulated placeholders. No real payments or ads are included.

## Run the game

You can play the game in your browser here: https://zorbeycaliskan3-droid.itch.io/lazy-shift

To run it from the source code:

1. Install [Godot 4.5](https://godotengine.org/download) (standard version, not .NET).
2. Clone this repository:
   ```bash
   git clone https://github.com/zorbeycaliskan3-droid/lazy-shift-buzz-market.git
   ```
3. In Godot, import `project.godot` and press **F5**.

## Controls

| Action | Mouse | Touch |
|---|---|---|
| Move an item | Drag it, or click the item and then a shelf | Drag, or tap and tap |
| Use a trick | Drag the paint or juice onto its target | Same |
| Flip a ball tube | Double-click or right-click | Double-tap |
| Pause | `II` button or `Esc` | `II` button |

## Export for the web

1. In Godot, install the export templates from **Editor > Manage Export Templates**.
2. Open **Project > Export**, select **Web** and export to `build/web/index.html`.
3. Upload the contents of `build/web` to a host such as itch.io.

## Project structure

| Folder | Contents |
|---|---|
| `scenes/` | Main scene, shelf and item scenes |
| `scripts/` | Game logic, menus, audio and visual effects |
| `data/` | Item catalog and level definitions |
| `assets/`, `audio/` | Artwork and music |
| `tests/` | Automated tests |
| `tools/` | Level generator and screenshot helper |

## Tests

```bash
godot --headless --path . --import
godot --headless --path . res://tests/test_runner.tscn
```

The tests validate every level, play all 20 to a win, and check the main game mechanics.

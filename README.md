# LAZY SHIFT at the Buzz-Market (Godot 4 goods-sort match-3)

You play a bored supermarket clerk who hates restocking. To clock out early, you sort the shelves and cut every corner you can.
- 20 hand-crafted levels, each proven solvable by the built-in solver.
- Cheats: the Paint Cheat and the Flip.
- Locked shelves: rolling **Shutters** and glass-door **Fridges** with frozen goods.
- **Limited Edition** orange bags on every Hard / Super Hard level.
- 4 boosters: **Barcode Scanner, Broom, Freeze, Turtle (Slow-Mo)**.
- Hand-painted PNG art for the goods, the gondola, the fridge, the booster icons and the store background. Sounds are synthesized in code.

## Run it
1. Install **Godot 4.5** (standard build, not .NET). 4.3 / 4.4 should also work.
2. Open `project.godot` and press **F5**.

## Export for the web (itch.io / GitHub Pages)
1. Install the export templates from **Editor > Manage Export Templates**.
2. Go to **Project > Export > Web** and click **Export Project**. The preset is single-threaded (Thread Support and Extensions Support OFF) and uses the Compatibility renderer.
3. Upload the `build/web` folder. It needs no COOP/COEP headers. To test locally, run `python3 -m http.server` inside `build/web`.

## Assets
| File | What it is |
|---|---|
| `assets/items/<id>.png` | Item sprites, shown in a `TextureRect` (`EXPAND_IGNORE_SIZE`, `STRETCH_KEEP_ASPECT_CENTERED`). Present: `apple_red`, `apple_green`, `paint_jar_red`, `jar_empty`, `ball_tube`, `milk`, `cheese`, `donut`, `carrot`, plus `soda_can.png` (id `soda`) and `orange_juice.png` (id `juice`). The id-to-file exceptions live in `ItemCatalog.SPRITE_FILES`. `fish`, `grape`, `cupcake`, `lime`, `teapot` and `book` have no PNG yet and are drawn in code. Drop `fish.png` etc. into the folder and they are picked up automatically. |
| `assets/items/orange_bag_transparent.png` | The original bag upload, kept for reference. The game uses `limited_orange_bag.png`. |
| `assets/ui/shelf_bay_single.png` | One shelf bay (v10). `BoardController` draws it once per cell (see v10). |
| `assets/ui/fridge_interior.png`, `fridge_door.png` | Fridge cabinet (drawn under the goods) and sliding glass door (drawn over them; its glass is see-through, its frame opaque, mirrored when the handle is on the right). |
| `assets/ui/icon_scanner.png`, `icon_broom.png`, `icon_freeze.png`, `icon_turtle.png` | Booster button icons. |
| `assets/ui/bg_store.jpg` | Store background (the supplied Gemini image, renamed). Its "Buzz-Market" sign is lined up with the banner area, so the code-drawn sign is hidden. A `bg_store.png` would be used first. |
| `assets/items/limited_orange_bag.png` | The Limited Edition bag sprite. It was cropped from the supplied `orange_bag_transparent.png`, cleaned of dark fringe pixels and scaled to 300x320 with a real alpha channel. If the file is missing, the game draws a fallback bag in code. |
| `assets/audio/*.ogg` (optional) | Drop-in sound files. Each name replaces the matching procedural sound: `shutter_open`, `fridge_open`, `barcode_beep`, `broom_sweep`, `freeze`, `turtle`, `match`, `limited_match`, `win`, `fail`, `ice_shatter`, plus `pick`, `place`, `slide`, `unlock`, `invalid`, `undo`, `shuffle`, `paint`, `flip`, `tick` and `music`. `.wav` works too. A missing file is never an error. |

## Rendering, buttons and sound (v5 polish)
- **Smooth art:** `rendering/textures/canvas_textures/default_texture_filter=2` (Linear Mipmap). Every PNG/JPG in `assets/items/` and `assets/ui/` is imported with `mipmaps/generate=true` and `process/fix_alpha_border=true` (lossless, no size limit). The item `TextureRect`s, the board (gondola + fridge), the fridge door, booster icons and background also set `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS` explicitly. Stretch: `canvas_items`, aspect `keep`.
- **Popup buttons** use the Buzz-Market stripe colours: top action yellow `#F2B830` (border `#C28C1A`, text `#3A2808`), Retry always red `#D9544D` (`#A63630`), Menu always green `#4E9A51` (`#356E37`). They have a hover and press bounce. On the pause popup, "Restart" is now called "Retry".
- **Shutter sound:** `AudioManager._make_shutter()` builds a 1.35 s heavy rolling shutter: band-pass slat clatter that speeds up, track rumble, metal clink rings, and a thud plus latch clack at 0.76 s, right when the shutter reaches the top. It is normalised with soft saturation and ducks the music by 6 dB while it plays.

## v11: final polish
- **Win popup:** "Next Level" is gone. "Back to Menu" (green) returns to the Main Menu, where the new Level N, coins and the Shift Clock bar show; Retry stays. A win still saves the stars, coins and unlock, and adds 1 shift minute per second left.
- **Rare item intros:** the first level with a rare item opens a one-time popup on the modal layer. That is level 6 for `rare_egg` and level 16 for `limited_orange_bag`.
  - It shows the item's PNG on golden rays, the text "Match the rare items, get your bonus gold! (+50 Gold)" and a Got It! button.
  - The level is paused while it is open, and the clock still waits for the first tap on the board after it closes.
  - The flags `seen_rare_egg` and `seen_rare_bag` are saved in `user://save.cfg` (section `intro`). Reset Progress clears them.
- **Music:** `res://audio/supermarket_bgm.mp3` replaces the procedural music. It is imported with `loop=true`, and `AudioStreamMP3.loop` is also set in code. It plays on the Music bus, so the Music slider and toggle control it.
  - Browsers only allow audio after the first click or touch, so `AudioManager._input` (re)starts the music on the first input.
- **Cheats:** level 17 now stocks 3 `paint_jar_red` + 3 `no_color_bag` (the red-paint trick). Level 18 now stocks 3 `orange_juice` + 3 `no_color_bag` (the juice trick), next to its rare eggs. Level 19 keeps its juice trick.
  - Drop on target works with mouse and touch: Web export has `emulate_mouse_from_touch` on, and a test runs the real press, drag and drop path.
- **Fridges:** levels 10, 12, 14 and 15 each have a locked fridge, and 15 also keeps its 2 shutters. Level 17 keeps its fridge. Levels 12 and 15 were rebuilt with `tools/level_forge.tscn`, so every layout is solver-checked.

## v10: new menu background and a bay-by-bay rack
- **Menu:** `assets/ui/main_menu_bg.png` is your new art. You sent it as `main_menu_bg.jpeg`, so it was re-saved as a PNG; it imports with mipmaps and fix_alpha_border, and uses the Linear Mipmap filter.
  - The logo and stripes are part of the picture now, so the logo overlay and `sign_patch.png` from v9 were removed (no duplicate header).
  - The live top bar, the Level button and the nav still sit on their painted spots.
  - The picture's baked "Full" under the hearts is covered by `assets/ui/menu/lives_note_patch.png`, so the live "Full" / "+1 in mm:ss" never doubles up.
- **Rack:** `shelf_gondola.png` is gone. `BoardController` builds the rack cell by cell from `assets/ui/shelf_bay_single.png`. The PNG is trimmed to 1200 x 741 and drawn in 3 slices: the top cap, a back panel that stretches to the row height, and the floor + lip.
  - Open and shutter cells draw their own bay; the shutter rolls over it.
  - Fridge cells draw ONLY the fridge (no bay behind it).
  - Rows are drawn bottom to top. A bay directly above a fridge has its front lip redrawn on a top layer (`LipLayer`, z 6, above the fridge door at z 5), and the fridge reaches up under that lip.
  - The slots line up with the bay's 3 price tags.

## v9: zone goods, rare items, juice and paint tricks, lives
- **Exact file names:** every item id in `data/item_catalog.gd` equals its PNG in `assets/items/`, so there are 27 ids for the 27 files (`soda` became `soda_can`, `juice` became `orange_juice`). Grape, cupcake, lime and book had no PNG and are gone. The new art was trimmed and scaled to 512 px max.
- **Logo:** (v9) shown on the Home sign. From v10 the logo is part of `main_menu_bg.png` itself.
- **Zones** (`ItemCatalog.ZONE_POOLS`):
  - Produce & Dairy (1-5): milk, egg, cheese, carrot, apples.
  - Snacks & Drinks (6-10): donut, lays, ruffles, choco, soda_can, orange_juice, paint jars.
  - Cold Storage (11-15): beer, red_soda_can, fish, soda_can, orange_juice. No cheese here.
  - Backroom / VIP (16-20): phone, watch, teapot, no_color_bag, plus the fake bags. No VIP goods before 16.
  - Mechanic items stay where their tricks are taught: ball tubes, and the paint jar + apples in 2, 4, 7 and 9.
  - The levels kept their shelves, locks and fridges; only the goods were swapped. All 20 are solver-checked and played to a win by the tests.
- **Teapot:** it was in the catalog, but no level ever used it. It is now in levels 16-20.
- **Rare items** (`ItemCatalog.RARE_LEVELS`): `rare_egg` x3 in levels 6, 12 and 18, and the `limited_orange_bag` x3 in level 16. Matching all 3 gives +50 gold. The validator rejects them anywhere else.
- **Cheats** (`ItemCatalog.RECIPES`): drop a tool on its target, or hold it there.
  - Red paint on a green apple gives a red apple.
  - Red paint on `no_color_bag` gives `jar_empty` + `fake_red_bag`.
  - `orange_juice` on `no_color_bag` gives `empty_juice` + `fake_yellow_bag`.
  - `empty_juice` matches like any item. 3 fake bags of one colour show "Nice Trick!" and give +20 gold.
  - Level 17 and 20 use the paint trick and level 19 the juice trick. The solver models every recipe.
- **No more "?" boxes:** back rows always show the real sprite, darkened (`BACK_ROW_TINT`) and offset behind the front row.
- **Timer:** the countdown waits at full time until the first tap on the board (`BoardController.first_touch`).
- **Fridge:** (v9) the rack behind it was painted over; v10 replaces this with the bay-by-bay rack.
- **Lives:** 5 max, +1 every 15 minutes based on Unix time, so offline time counts. Saved in `user://save.cfg`; an older `save.json` is migrated once.
  - The Home top bar shows "+1 in 12:05" under the hearts. With 0 lives, a level won't start.
- **Time up:** -1 life and the Shift bar resets to 0.
  - The Fail popup's "+30s Extra Time — 900 Gold" button costs 900 gold, adds 30 s, and gives the life and Shift minutes back.

## v8: VIP phone, 8-hour Shift meter, Journey map
- **Phone (VIP item):** `assets/items/phone.png`, registered in `data/item_catalog.gd` as `phone` ("Flagship Phone"). It joins the Backroom / VIP levels 16-20 (it takes over the carrot in 16-17 and the grape in 18-20, so every level stays solver-checked).
- **Shift meter** (`GameManager.shift_minutes`, saved in `user://save.json` with the rest of the player state):
  - every win adds the whole seconds left as shift minutes (30 s left = +30m) and shows a "+30m Shift!" chip on the Win popup;
  - 480 minutes = one 8-hour shift; up to 3 shifts can be banked.
  - `add_shift_minutes()`, `shift_ratio()`, `shift_ready()`, `format_minutes()` and `claim_shift_reward()` (50%: +100-250 coins, 50%: +1-2 of a random booster; 480 minutes are subtracted and the rest carries over). The `shift_changed` signal updates the top bar live.
- **Top bar:** the gear is replaced by `MenuScreen.ShiftClockButton`: `icon_shift_clock.png`, a mini vertical green-to-yellow progress bar and a pulsing gold sparkle when a reward is ready. Settings stays on the bottom-right tab.
- **My Shift popup** (`main.gd` `show_shift_popup()`, on `ModalLayer`):
  - title "My Shift (N / 8h)" and "2h 30m / 8h 00m";
  - `ShiftBar`: the glossy fill is drawn under `shift_bar_frame.png`, with 0h-8h labels and `icon_shift_reward.png` at the 8h end (it wobbles when full);
  - the rule text and a pulsing "Claim Reward!" button; the reward you won pops in.
- **Journey map:** `scripts/journey_map.gd` (`JourneyMap`) replaces `floorplan_map.gd`:
  - a navy `#0F286E`-`#17368A` backdrop with a faint star pattern and a fixed "Journey" header (yellow-to-orange, dark-blue outline);
  - a centred glossy pipe, green `#2EE81A` up to the current level and `#2C3F78` beyond;
  - `zone_*.png` medallions with outlined white titles; locked zones are desaturated and get a padlock;
  - blue `#1C6EFF`-`#0D4FD6` level pills with silver rims (check + stars, a pulsing gold play arrow on the current level, or a padlock). Tap an unlocked pill to play;
  - switching to Map glides the scroll to the current level.
- `phone.png`, `icon_shift_clock.png`, `shift_bar_frame.png`, `icon_shift_reward.png` and the 4 `zone_*.png` are imported with `mipmaps/generate=true` and `process/fix_alpha_border=true`. The project copies were trimmed and scaled down from your originals. In `shift_bar_frame.png` the dark inside of the bar was made see-through, so the fill shows.

## v7: Main Menu, Map and Settings tabs
- `scripts/menu_screen.gd` (**new**, `MenuScreen`): one menu scene with 3 tabs and a persistent purple nav bar (Map / Home / Settings). Only the active tab lifts; tabs slide and fade.
  - **Home** draws `assets/ui/main_menu_bg.png` (`EXPAND_IGNORE_SIZE`, `STRETCH_KEEP_ASPECT_COVERED`, mipmaps). Live controls sit exactly on the painted spots (`R_*` rects in source pixels, mapped through the cover fit): avatar, coin balance, green "+" (shop toast), lives (`GameManager.lives`, default 5), gear (v8: now the Shift clock) and a glossy green "Level N" button for the current unlocked level.
  - **Map** (v7 floorplan, replaced by the Journey map in v8).
  - **Settings**: Music and Sound sliders + ON/OFF switches (real `Music` and `SFX` audio buses), Haptics switch (`Input.vibrate_handheld`, a no-op where unsupported), Reset Progress with a confirmation popup. Saved in `user://settings.cfg` (ConfigFile). The Pause popup's Settings uses the same rows.
- `assets/ui/menu/nav_map.png`, `nav_home.png`, `nav_settings.png` (**new**): the nav icons cut out of the menu illustration.
- All popups stay on `ModalLayer` (CanvasLayer 10).

## v6: refreshed art and Freeze HUD
- New item sprites from the Buzz-Market folder (2048 px originals) are trimmed to their visible pixels, scaled to at most 512 px (premultiplied, so no fringe) and saved into `assets/items/`. `fish.png` and `teapot.png` replace the code-drawn fish and teapot. The new `limited_orange_bag.png` replaces the old one.
- `project.godot` has `[importer_defaults]` with `mipmaps/generate` and `process/fix_alpha_border` on, so any PNG dropped in later imports smoothly too.
- Freeze booster: `HudIceOverlay` fades an ice sheet over the whole HUD card. It shows `assets/ui/hud_ice_overlay.png` if present, otherwise a code-drawn frosted rim, cool tint, shimmer and icicles. The countdown shows `icon_freeze.png` and "13s" in their own zone to the right of the timer bar.

## Controls
| Action | Mouse (desktop / WebGL) | Touch |
|---|---|---|
| Move an item | Drag it onto an empty slot, or click it and then click a shelf | Drag, or tap then tap |
| Paint Cheat | Drag the red paint jar over a green apple and hold until the ring fills (1.25 s) | Same |
| Flip a ball tube | Click it twice, double-click, or right-click | Tap twice or double-tap |
| Pause / Settings | `II` button or `Esc` | `II` button |

## New mechanics
**Locked shelves.** A lock overlay is a child of the Board with a small relative `z_index`. Every popup is on `ModalLayer`, a `CanvasLayer` (layer 10), so nothing on the board can ever cover Pause, Settings, Win, Fail or the Turtle popups.
- **Shutter** (`"lock_type": "shutter"`): ribbed grey slats with "N match(es) to unlock" and no padlock. When enough matches are cleared anywhere, `AudioManager.play_shutter_open()` plays and the shutter rolls up into a drum. The drum stays visible at the top of the bay. The items become interactive immediately.
- **Fridge** (`"lock_type": "fridge"`, a 2-row `group`): a glass-door cooler with the handle on `handle_side` (default `left`) and the unlock text on the frosted glass. On unlock, `play_fridge_open()` plays and the door slides away from the handle. It stays parked at the side while cold mist drifts out.
- **Frozen goods:** items that start inside a fridge sit in ice. They cannot be dragged, flipped or swept. You can drop matching goods into the empty fridge slots, and a 3-of-a-kind in a fridge row shatters the ice (`play_ice_shatter()`) and clears.

**Limited Edition bag** (`limited_orange_bag`, Hard and Super Hard levels): there are exactly 3 per level. At the start, 1 bag stands on an open front slot. The board picks that slot at random, keeps it only when the solver proves the level is still winnable, and gives up after 250 ms. The other 2 bags sit in the last back layer of 2 different shelves. Matching all 3 fires a golden burst with "Limited Edition!" and gives +1000 score and +25 coins (`play_limited_match()`). `validate_level()` checks that there are exactly 3: 1 on a front row and 2 in last back layers on different shelves.

**Boosters.** The inventory is saved in `user://save.json` and starts at Scanner 3, Broom 1, Freeze 1, Turtle 1. When a booster runs out, Scanner, Broom and Freeze can be bought for 30 coins each.
1. **Barcode Scanner:** picks 3 matching items, preferring a trio you can move right now. Red scanner brackets and a sweeping laser stay on those items until you touch one of them. Plays a beep.
2. **Broom:** enters target mode, where items it can take glow teal. Tap an item and it falls to the floor, then a broom sweeps it off-screen with a swoosh. Tap the broom again to cancel at no cost. *Solvability guard:* if the remaining copies of that item can no longer form a full trio, they are tidied away at once. Win and deadlock checks therefore stay valid. The broom refuses frozen goods, the Limited bag, and paint supplies while a paint is still possible.
3. **Freeze:** pauses the countdown for 15 s. The bar turns icy blue with frost specks and a pulsing snowflake.
4. **Turtle:** the countdown runs at 0.5x for the rest of the level, and a turtle shows on the bar. With 0 charges it opens an offer. **Unlock (IAP placeholder)** fakes a purchase. **Watch 2 ads** runs 2 simulated 3-second rewarded ads with a progress bar. Either one grants 1 charge. The store or ad SDK goes into `_fake_purchase()` / `start_ads()` in `main.gd`.

## Quick test guide
| Mechanic | Where | What to do |
|---|---|---|
| Shutter | Level 6 | Make 1 match. The shutter rolls up and stays tucked at the top. |
| Fridge + frozen goods | Level 10 "Cold Drinks" (left handle), 14 (right handle), 17 | Try dragging a frozen soda: it says "Frozen solid!". Shutter opens after 1 match, fridge after 2. Then bring a soda to the top fridge row. |
| Limited bag | Levels 8, 10, 12, 14, 15, 17, 18, 19, 20 | 1 bag sparkles on the front. Dig out the other 2 and match all 3. |
| Barcode Scanner | Any level | Tap the orange button. Lasers stay until you touch a scanned item. |
| Broom | Level 1 | Tap broom, then a milk. The milk drops and gets swept, and the 2 leftover milks are tidied. |
| Freeze / Turtle | Any level | Freeze: the timer stops for 15 s. Turtle: the timer runs at half speed. Use the Turtle again on the next level with 0 charges to see the ad/IAP popup. |
| Fresh inventory | Settings > Reset Progress | Restores 60 coins and the starting boosters. |

Automated: `godot --headless --path . res://tests/test_runner.tscn`. It validates every level, plays all 20 to a win, and checks every mechanic above (193 checks, including the exact file list, zone pools, rare items, cheats, timer, lives and Continue).

## Files
| File | Status | What it does |
|---|---|---|
| `project.godot` | changed | Adds the `AudioManager` autoload and renames the game to "Lazy Shift: Buzz-Market". v5: Linear Mipmap default filter, stretch aspect `keep` |
| `assets/items/*.png.import`, `assets/ui/*.import` | changed (v5) | mipmaps on, fix_alpha_border on |
| `export_presets.cfg` | changed | Excludes `tools/*` from export |
| `assets/items/limited_orange_bag.png` | **new** | Limited Edition sprite (transparent PNG) |
| `assets/items/*.png`, `assets/ui/*` | **new (v4)** | The supplied art (see Assets) |
| `data/item_catalog.gd` | changed | Adds `juice` and `limited_orange_bag`, `LIMITED`, and `PAINT_FAMILY`. v4: `SPRITE_FILES`, `sprite_path()`, `sprite_texture()`, `has_sprite()` |
| `data/levels.gd` | changed | New level 10 "Cold Drinks", fridges in levels 10, 14 and 17, Limited bags in every Hard and Super Hard level, explicit shutter locks. `validate_level()` checks locks, fridges, frozen rows, Limited rules and the row count. |
| `scripts/audio_manager.gd` | **new** | v5: heavy metallic shutter (`_make_shutter`), `duck_music()`. All SFX and music. It loads `res://assets/audio/<name>.ogg` and falls back to procedural sounds. Has `play_shutter_open/fridge_open/barcode_beep/broom_sweep/freeze/turtle/match/limited_match/win/fail/ice_shatter`. |
| `scripts/game_manager.gd` | changed | Audio moved out. Adds the saved booster inventory, starting coins and a v2 save format. |
| `scripts/board_controller.gd` | changed | v10: rack built bay by bay from `shelf_bay_single.png` (v4 used `shelf_gondola.png`, now deleted), fridge cabinets from `fridge_interior.png`, fridge goods placed on the fridge shelves. 2-column gondola layout, lock groups, frozen goods, Limited placement and celebration, Barcode Scanner, Broom, orphan tidy-up. The solver now models frozen goods. |
| `scripts/shelf_unit.gd` | changed | v4: slot geometry from the art (`slot_area`), bay drawing only as a fallback. Grey metal bay, shelf deck and lip, price-tag stickers, red `+N` badge, darker back row that slides forward and brightens, laser marks, frozen slots |
| `scripts/item_node.gd` | changed | v4: PNG `TextureRect` child plus an `Fx` child for ice / laser / hint / paint ring / sparkles, ball tube flip as a 180 degree `Tween` on the sprite, back-layer tint `Color(0.62, 0.62, 0.68)`. Tile-free item art with contact shadows, bag sprite with gold sparkles, ice block, scanner laser, broom glow |
| `scripts/shutter_overlay.gd` | **new** | Rolling shutter overlay |
| `scripts/fridge_overlay.gd` | **new** | Glass-door fridge overlay with mist. v4: `fridge_door.png` slides right (away from a left handle), see-through glass, `draw_interior()` / `row_area()` helpers |
| `scripts/aisle_backdrop.gd` | changed | v4: draws `bg_store.png/.jpg` cover-fitted with the sign lined up. Fallback: cream store interior, blurred shelves, accent stripes, cream and sage checkerboard floor |
| `scripts/main.gd` | changed | v5: `make_stripe_button()` + `STRIPE_BUTTONS` for Win / Fail / Pause / Out of Space popups. v4: booster buttons draw the icon PNGs, code-drawn sign hidden when the background picture has one. Reference HUD card, timer bar, "Buzz-Market" sign, icon-only booster bar, Turtle offer and ad stub, Limited celebration, tips shown in the sign area |
| `scenes/main.tscn` | changed | `Banner` node, tip toast, `ModalLayer` as a `CanvasLayer` (layer 10) |
| `tests/test_runner.gd` | changed | Tests for every new mechanic, plus PNG wiring checks |
| `tools/level_forge.gd/.tscn` | **new** | Offline generator that placed the bags and fridge goods and solver-checked them |
| `tools/screenshot.gd/.tscn` | **new** | Dev helper that renders scenario screenshots (v8: `shift`, `shift_full`, `shift_claimed`) |
| `scripts/journey_map.gd` | **new (v8)** | Journey map for the Map tab |
| `scripts/menu_screen.gd` | changed (v8) | Shift clock button, Journey header, smooth auto-scroll |

## Editing levels
A shelf looks like `{"front": [3 ids], "queue": [[3 ids], ...], "unlock_matches": N}`. Optional keys are `"lock_type"` (`"shutter"` / `"fridge"`), `"group"` and `"handle_side"`.
- Use `""` for an empty slot and `"?id"` for a mystery item in a back layer.
- `"ball_tube:1"` is a flipped tube.
- A fridge is 2 consecutive shelves with the same `group`, `lock_type: "fridge"`, the same `unlock_matches`, and no back layers. Each row's frozen goods must be one plain kind.
- The gondola has 2 columns and at most 5 rows. A 2-row group fills one column.
After editing, run the test scene.

## v11.1 — Web audio fix (2026-12-20)

**Symptom:** on itch.io the Web build booted with no audio errors, but no music or SFX played, even after clicking.

**Root cause:** the Music and SFX buses were created at runtime with `AudioServer.add_bus()` in `AudioManager._ensure_buses()`. Godot 4.5.1 Web builds use "Sample" playback, which mirrors every bus into a Web Audio graph in JavaScript. For `add_bus()` with the default position (-1), the JS side runs `Bus.addAt(-1)`, which moves the new bus with `splice(-2, …)`. That puts it in front of Master, so the engine's bus indices and the browser's no longer match. The following `set_bus_send(…, "Master")` then wired Master and the new bus into each other. Web Audio silences a cycle like that with no error, so every sound reached the speakers at 0.

**Fix:**
- `res://default_bus_layout.tres` now defines Master, Music and SFX. Godot loads it at startup through `set_bus_layout`, which builds the Web Audio buses in the right order. The runtime `add_bus()` is now only a fallback that prints a warning.
- On the first click, touch or key press, `AudioManager._input()` explicitly calls `play()` on the BGM player (on web, always). It then prints `BGM playing: true stream: <AudioStreamMP3#…> bus: Music buses: …` to the browser console.
- The export filters were fine. `supermarket_bgm.mp3` is in `index.pck` and plays as an `AudioStreamMP3` on web, so there was no need to convert it to OGG.

**Verified:** headless Chrome with an analyser on the AudioContext output. The peak level went from 0.0000 (old build) to 0.22–0.28 (new build). The tests still pass (193/193).

## v12: New menu art and the Out of Boosters popup (2026-12-20)

**Main menu**
- `assets/ui/main_menu_bg.png` is the new art: a smaller Buzz-Market logo and stripes, with "LAZY SHIFT" painted underneath. The original is 576x1024. It was upscaled to 1512x2688 so the `R_*` hotspot rects in `menu_screen.gd` stay valid.
- The purple patch behind the Shift clock button was re-sampled from the new art so it blends in.
- `assets/ui/lazy_shift_logo.png` is imported (trimmed, 1024x250, mipmaps + fix_alpha_border) for splash or loading use. It is **not** drawn on the Home screen, because the background already shows the title.

**Out of Boosters popup** (`scripts/main.gd`)
- Tapping Scanner, Broom, Freeze or Turtle at 0 charges opens "Out of Boosters!" on the ModalLayer and pauses the level timer. The popup shows the booster's icon, name and what it does.
- **Buy +1 — 1,000 Gold:**
  - With enough gold, it spends 1,000 gold, adds +1, saves to `user://save.cfg`, bounces the HUD badge and closes.
  - With under 1,000 gold, the button is dimmed. Tapping it shows "Not enough gold (N / 1,000)" and keeps the popup open.
- **Watch Ad — +1 Free:** plays a 3-second simulated ad (dark card, 3-2-1 countdown, progress bar). When it ends it shows "+1 Booster!", grants and saves the booster, then closes.
- The old fallback that spent 30 coins and the 2-ad Turtle offer were removed. Every booster now uses this popup.
- Tests: 205/205 pass.

## v13: Feedback polish and difficulty update (2026-12-20)

1. **Intro popups:** Paint Cheat (`seen_paint_intro`, first level with red paint + a green apple, which is Level 2) and Tube Flip (`seen_tube_intro`, first level with a ball tube, which is Level 3). They use the same white card as the Rare Item intro: a picture formula, a caption and "Got It!". The level pauses while one is open, and the clock still waits for the first tap. The flags are saved in `save.cfg [intro]` and cleared by Reset Progress.
2. **Boosters in Levels 1–5:** Scanner and Broom are dimmed there and show a "Lv6" badge. Tapping one shows "Unlocks at Level 6" and uses no charge. From Level 6, the Broom can take any item except frozen ones, rare ones, and items that are part of a cheat that can still happen (the tool, its target or the result). Every eligible item gets a clear teal ring.
3. **Win popup:** "Next" plays the next level (after Level 20 it goes to the Main Menu). Retry and the +Shift chip are still there.
4. **Timers halved**, rounded to 5 s: L1 45, L2 45, L3 50, L4 50, L5 55, L6 55, L7 60, L8 60, L9 60, L10 75, L11 60, L12 70, L13 65, L14 70, L15 75, L16 65, L17 75, L18 75, L19 80, L20 85.
5. **Restart costs 1 life:**
   - The HUD Restart and the Pause menu Retry open "Restart Level?" with "Restart (-1 Life)" and "Cancel". With 0 lives it shows "No lives left!".
   - The Time's Up Retry is free, because that fail already took the life.
   - The Out of Space Retry costs 1 life.
6. **Sound and Haptics** are separate keys in `settings.cfg`: `[audio] sound_enabled` and `[device] haptics_enabled`. Older `sfx_on` / `haptics_on` keys are migrated. `GameManager.vibrate()` checks only Haptics.
7. **Difficulty labels:** Hard = 8 and 15, Super Hard = 11 and 20, Normal = all other levels. They show on the HUD badge and as tags on the Journey Map.
8. **Hard boards:**
   - Levels 8, 11, 15 and 20 were rebuilt by `tools/level_forge.tscn`. They have more goods, full back layers, only 1–2 free front slots and no pair in any front row. Goods stay inside each zone's pool.
   - Each board passes the solver. It was picked as the one a casual player wins least often within the timer, while a careful player still needs no more than 1 move per 1.25 s.
   - Casual wins within the halved timer, old board → new board: L8 8% → 2%, L11 88% → 0%, L15 49% → 17%, L20 47% → 2%.

Tests: 252/252 pass (`tests/test_runner.tscn`).

## v14: Zone theming (2026-12-20)

- `LevelData.get_zone_for_level(level)` (also `MenuScreen.get_zone_for_level`) maps levels 1–5 to `produce_dairy`, 6–10 to `snacks_drinks`, 11–15 to `cold_storage` and 16–20 to `backroom_vip`.
- **Home screen:** `res://assets/ui/menu/<zone>.jpg` (1512x2688; `cold_storage` was upscaled from 576x1024) is picked from the unlocked level, which is the same Level N the green button shows.
  - The avatar crop, the lives-note patch (`menu/lives_note_patch_<zone>.png`) and the Shift clock's purple backing switch with it.
  - The images import with mipmaps, fix_alpha_border and lossy WebP at 0.9. Without lossy compression they added about 17 MB to `index.pck`.
  - The theme only swaps while the menu is on screen, so a level never stalls to load one. `main_menu_bg.png` is the fallback.
- **In-game backdrop (`aisle_backdrop.gd`):** `set_zone()` runs on every level start.
  - A dedicated `res://assets/ui/bg_<zone>.png/.jpg` is used first when present.
  - Otherwise `bg_store.jpg` gets a zone overlay: a multiply colour grade plus light, trims, frost and haze, a runner and a vignette.
  - Produce gets cream daylight, a sage floor and a green trim. Snacks keeps the classic look. Cold Storage gets an icy blue grade, wall tiles, a cyan checkerboard, frost and drifting haze. VIP gets a gold grade, spotlights, gold trims, a burgundy runner and a vignette.
  - The shelves, items and FX are drawn above the backdrop, so they stay at full contrast.
- Fix: the bottom nav kills its previous lift tweens on a tab change, so a quick second tap can't leave the wrong tab raised.
- Tests: 264/264.

## v15: menu title fix + dedicated in-game zone backgrounds
- **Home Level button** (`scripts/menu_screen.gd`): `R_LEVEL_BUTTON` moved from `Rect2(396, 2004, 720, 292)` to `Rect2(406, 2080, 700, 272)`. It is still centred, it sits fully below the painted zone title on all 4 themes, and it leaves 50 px above the nav bar. The painted button under it was retouched out of `assets/ui/menu/<zone>.jpg`, so no ghost button peeks out above the live one.
- **In-game backgrounds** (`scripts/aisle_backdrop.gd`): each zone uses its own store-only picture, `res://assets/ui/<zone>_level.png/.jpg/.jpeg` (L1-5 produce_dairy, L6-10 snacks_drinks, L11-15 cold_storage, L16-20 backroom_vip).
  - It is drawn by a `TextureRect` named `ZonePicture` (`EXPAND_IGNORE_SIZE`, `STRETCH_KEEP_ASPECT_COVERED`, `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS`; import has mipmaps and fix_alpha_border, lossy WebP 0.9).
  - It is cover-fitted, and its stripe band (19.6 % of the height) is lined up with the HUD banner.
  - The old tint, ZoneFx overlays and colour grade are removed. `bg_store.jpg` is only the fallback when a zone picture is missing.
- **Sign**: the zone pictures have no "Buzz-Market" text, so the banner draws a cream name plate over the picture's stripes (`StoreBanner.plate_only`, `main._sync_store_banner()`). Over `bg_store` the painted sign is used as before.
- Tests: 280/280. They check that the 4 files load and map to the right zones, the TextureRect settings, cover-fit, the banner alignment, the fallback and the Level button rect. The screenshot tool has a new `sign` scenario (no tip).

## v16: Zone title logos on Home
- The Level button is back at its original spot, `R_LEVEL_BUTTON = Rect2(396, 2004, 720, 292)`. The v15 move is reverted, and the 4 `assets/ui/menu/<zone>.jpg` are the original v14 pictures again, with no retouching.
- Each zone's title is a transparent PNG, `res://assets/ui/<zone>_logo.png`. They were trimmed and scaled to 1200 px wide, and the import uses mipmaps + fix_alpha_border.
  - The menu shows it in the `ZoneLogo` TextureRect (`EXPAND_IGNORE_SIZE`, `STRETCH_KEEP_ASPECT_CENTERED`, `TEXTURE_FILTER_LINEAR_WITH_MIPMAPS`).
  - It is chosen from the level on the Home button (`unlocked_level`), the same level that picks the background.
- Layer order in MenuScreen: `_bg` (background TextureRect) < `_home` [ `LevelButton` < `ZoneLogo` ] < top bar / nav / popups.
- Placement: `ZONE_LOGO_SPOT` holds each logo's centre and width. They were found by matching the logo against the title painted in that zone's background, then made 6% wider (`ZONE_LOGO_COVER`), so the painted title is fully covered.
  - Each logo sits on the button's top rim.
  - It is centred within ±3 px of the button.
- Tests: 291/291.

## v17: Intro popups
- **L16 Limited Edition Bag** uses the same "Rare Item!" card as the Rare Egg (`main._show_rare_intro`, meta `intro_layout = "rare_card"`). The card has `limited_orange_bag.png` over the rotating golden rays, the amber name "Limited Edition Bag", the caption "Match the rare items, get your bonus gold! (+50 Gold)" and the yellow Got It! button. The flag is `seen_rare_bag`.
- **Sneaky Trick! intros** (`MECHANIC_INTROS` in main.gd, same card as Paint Cheat / Tube Flip):
  - `bag_paint`: paint_jar_red + no_color_bag = fake_red_bag, with a small jar_empty note. It shows on the first level that has both paint_jar_red and no_color_bag, which is **Level 17**. The flag is `seen_bag_paint_intro`.
  - `bag_juice`: orange_juice + no_color_bag = fake_yellow_bag, with a small empty_juice note. It shows on the first level that has both orange_juice and no_color_bag, which is **Level 18**. The flag is `seen_bag_juice_intro`.
- All intro flags live in `user://save.cfg [intro]`, and Reset Progress clears them.
- When a level has several unseen intros, they are queued in this order: Paint Cheat, Tube Flip, bag paint, bag juice, rare item. Closing one opens the next.
  - The level stays paused until the last one is closed, and the clock still waits for the first tap.
  - On a fresh run, L18 shows the juice trick, then the Rare Egg card if it hasn't been seen yet. On a normal run, the egg was already seen on L6.
- Screenshot scenario `trick` shows only the Sneaky Trick intros. Tests: 308/308.

## v18: Win popup "Next" goes Home
- The Win popup still has **Next** (green), **Retry** and the "+Nm Shift!" chip.
- **Next** (`main.go_next_level`) saves the win (stars, coins, Shift minutes, unlocked level) to `user://save.cfg` and opens the Main Menu **Home** tab. It no longer starts the next level directly.
- Home then shows the new `Level N` button, coin balance and Shift clock, plus the new zone background and logo when you enter a new zone. Tap `Level N` to play on. Tests: 309/309.

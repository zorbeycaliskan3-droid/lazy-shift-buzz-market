## Headless test: godot --headless --path . res://tests/test_runner.tscn
## 1) validates every level (incl. solvability with paint + flip),
## 2) plays every level to a win through the real board: the solver supplies moves and
##    paints, and the test flips any odd-one-out tube exactly like a player would,
## 3) checks the Paint Cheat, Flip, undo, shuffle, deadlock, rescue and settings,
## 4) checks the Limited Edition bag, Shutter + Fridge locks, the 4 boosters (Barcode
##    Scanner, Broom, Freeze, Turtle + its ad stub), AudioManager hooks and modal layering.
extends Node

var failures := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		print("  PASS ", msg)
	else:
		failures += 1
		print("  FAIL ", msg)


func wait_idle(board: BoardController) -> void:
	await get_tree().process_frame
	var guard := 0
	while board.busy and guard < 3000:
		await get_tree().process_frame
		guard += 1


## Flips odd-one-out tubes until no shelf has a mismatched trio.
func flip_mismatches(board: BoardController) -> void:
	var again := true
	while again:
		again = false
		for s in board.shelves:
			var odd := s.mismatched_tube_slot()
			if not s.locked and odd >= 0 and board.can_interact():
				board.flip_at(s, odd)
				await wait_idle(board)
				again = true


func _ready() -> void:
	Engine.time_scale = 6.0
	GameManager.reset_progress()
	GameManager.seen_rare_egg = true   # the one-time intros are tested on their own
	GameManager.seen_rare_bag = true
	GameManager.seen_paint_intro = true
	GameManager.seen_tube_intro = true
	GameManager.seen_bag_paint_intro = true
	GameManager.seen_bag_juice_intro = true
	GameManager.sfx_on = false
	GameManager.music_on = false
	print("== validate_all_levels(check_solvable=true)")
	var t0 := Time.get_ticks_msec()
	var errs := LevelData.validate_all_levels(true)
	for e in errs:
		print("    ", e)
	check(errs.is_empty(), "all levels valid and solvable (%d ms)" % (Time.get_ticks_msec() - t0))

	await get_tree().process_frame
	var main: Control = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	await get_tree().process_frame
	var board: BoardController = main.board

	for n in range(1, LevelData.count() + 1):
		main.start_level(n)
		await get_tree().process_frame
		await get_tree().process_frame
		# the solver's line is not the shortest one, so give the test unlimited time
		main.time_limit = 1000000.0
		main.time_left = 1000000.0
		var won := [false]
		var stuck := [false]
		var c1 := func() -> void: won[0] = true
		var c2 := func() -> void: stuck[0] = true
		board.board_cleared.connect(c1)
		board.board_stuck.connect(c2)
		var has_limited := LevelData.limited_count(main.level_def) > 0
		var has_rare := false
		var has_fakes := false
		for sh9: Dictionary in main.level_def["shelves"]:
			var all_ids: Array = (sh9["front"] as Array).duplicate()
			for l9: Array in sh9["queue"]:
				all_ids.append_array(l9)
			for id9 in all_ids:
				if ItemCatalog.is_rare(String(id9)):
					has_rare = true
				if ItemCatalog.FAKE_BAGS.has(String(id9)):
					has_fakes = true
		var ok := true
		var steps := 0
		var paints := 0
		var flips_before := board.flips_done
		await flip_mismatches(board)
		var res := BoardController.solve_state(board.get_state(), board.matches_total, 60000)
		ok = bool(res["ok"])
		for mv: Array in res["moves"]:
			if won[0] or stuck[0]:
				break
			var src: ShelfUnit = board.shelves[int(mv[2])]
			var dst: ShelfUnit = board.shelves[int(mv[4])]
			var done := false
			if int(mv[1]) == 1:
				done = board.paint_at(src, int(mv[3]), dst, int(mv[5]))
				paints += 1
			else:
				done = board.try_move(src, int(mv[3]), dst, dst.front.find(""))
			if not done:
				ok = false
				break
			steps += 1
			await wait_idle(board)
			await flip_mismatches(board)
		await wait_idle(board)
		check(ok and won[0] and not stuck[0] and main.state == main.State.WON,
			"level %d won: %d steps, %d paints, %d flips" % [n, steps, paints, board.flips_done - flips_before])
		if has_limited:
			check(board.limited_cleared_count == 1, "level %d: the 3 Limited bags were matched (golden celebration)" % n)
		if has_rare:
			check(board.rare_cleared_count == 1, "level %d: the 3 rare items were matched (+50 gold)" % n)
		if has_fakes:
			check(board.tricks_cleared >= 1, "level %d: a fake-bag trio was matched (Nice Trick!)" % n)
		board.board_cleared.disconnect(c1)
		board.board_stuck.disconnect(c2)

	print("== paint cheat (level 2)")
	main.start_level(2)
	await get_tree().process_frame
	await wait_idle(board)
	var s0 := board.shelves[0]
	var s2 := board.shelves[2]
	check(not board.is_deadlocked(), "paint available -> not stuck")
	check(board.paint_at(s2, 1, s0, 1), "paint jar over green apple converts both")
	await wait_idle(board)
	check(s2.front[1] == "jar_empty", "jar became jar_empty")
	check(s0.is_front_empty(), "painted apple completed the red-apple match")

	print("== flip (level 3)")
	main.start_level(3)
	await get_tree().process_frame
	await wait_idle(board)
	var t := board.shelves[0]
	check(t.front_match_id() == "", "mixed tubes do NOT match")
	check(t.mismatched_tube_slot() == 1, "odd tube detected in slot 1")
	board.flip_at(t, 1)
	await wait_idle(board)
	check(t.is_front_empty(), "flipping the odd tube completes the match")

	print("== tap-selected tube flips / undo flip")
	main.start_level(5)
	await get_tree().process_frame
	await wait_idle(board)
	var tube_node: ItemNode = null
	for s in board.shelves:
		for it in s.item_nodes:
			if it and ItemCatalog.is_flippable((it as ItemNode).item_id) and not s.locked:
				tube_node = it
	if tube_node:
		var before_id := tube_node.item_id
		var sh: ShelfUnit = tube_node.shelf
		var slot := tube_node.slot_index
		board._tap_item(tube_node)
		check(board._selected == tube_node, "first tap selects the tube")
		board._tap_item(tube_node)
		await wait_idle(board)
		check(sh.front[slot] == ItemCatalog.flipped(before_id), "second tap flips it")
		check(board.can_undo(), "flip can be undone")
		board.undo()
		await get_tree().create_timer(0.4).timeout
		check(sh.front[slot] == before_id, "undo restores orientation")
	else:
		check(false, "level 5 has a tube on an open front row")

	print("== undo move")
	main.start_level(4)
	await get_tree().process_frame
	await wait_idle(board)
	var before := board.get_state()
	var snapshot := []
	for s in board.shelves:
		snapshot.append(s.front.duplicate())
	var picked: Array = []
	for mv2: Array in board.legal_moves():
		var id: String = board.shelves[int(mv2[0])].front[int(mv2[1])]
		if board.shelves[int(mv2[2])].front.count(id) < 2:
			picked = mv2
			break
	board.try_move(board.shelves[int(picked[0])], int(picked[1]), board.shelves[int(picked[2])], int(picked[3]))
	await wait_idle(board)
	check(board.can_undo(), "undo available after a plain move")
	board.undo()
	var after := []
	for s in board.shelves:
		after.append(s.front.duplicate())
	check(str(after) == str(snapshot), "undo restores the exact board")

	print("== hint")
	check(board.show_hint(3.0) != "", "hint finds an action")
	board.clear_hint()

	print("== shuffle keeps item counts")
	main.start_level(15)
	await get_tree().process_frame
	var count_before := _counts(board)
	board.shuffle_items(false)
	await wait_idle(board)
	check(_counts(board) == count_before, "shuffle never adds/removes items")

	print("== deadlock detection")
	main.start_level(1)
	await get_tree().process_frame
	await wait_idle(board)
	var s := board.shelves
	s[0].front = ["milk", "apple_red", "cheese"]
	s[1].front = ["apple_red", "cheese", "milk"]
	s[2].front = ["cheese", "milk", ""]
	for sh in s:
		sh.refresh()
	check(not board.is_deadlocked(), "board with an empty slot is not stuck")
	s[2].front = ["cheese", "milk", "apple_red"]
	check(board.is_deadlocked(), "full board with no match is stuck")
	s[2].front = ["ball_tube", "ball_tube:1", "ball_tube"]
	check(not board.is_deadlocked(), "full board with a flippable trio is not stuck")

	print("== clear a set rescue")
	main.start_level(10)
	await get_tree().process_frame
	var total_before := 0
	for sh in board.shelves:
		total_before += sh.item_count()
	board.clear_one_set()
	await wait_idle(board)
	var total_after := 0
	for sh in board.shelves:
		total_after += sh.item_count()
	check(total_before - total_after == 3, "clear a set removes exactly 3 items")

	await _new_feature_tests(main, board)
	await _v9_tests(main, board)
	await _v11_tests(main, board)
	await _v13_tests(main, board)
	await _v14_tests(main, board)
	await _v17_tests(main, board)

	print("== settings + save file")
	GameManager.set_setting("haptics", false)
	GameManager.set_volume("music", 0.35)
	GameManager.haptics_on = true
	GameManager.music_volume = 1.0
	GameManager.load_settings()
	check(GameManager.haptics_on == false and is_equal_approx(GameManager.music_volume, 0.35) and FileAccess.file_exists("user://settings.cfg"), "settings persist in user://settings.cfg")
	var mbus := AudioServer.get_bus_index("Music")
	check(mbus >= 0 and AudioServer.get_bus_index("SFX") >= 0 and is_equal_approx(db_to_linear(AudioServer.get_bus_volume_db(mbus)), 0.35), "Music slider drives the Music bus")
	GameManager.set_volume("music", 0.8)
	GameManager.set_setting("haptics", true)
	GameManager.sfx_on = true
	GameManager.music_on = true
	GameManager.reset_progress()
	check(GameManager.unlocked_level == 1 and GameManager.coins == GameManager.STARTING_COINS, "reset progress restores a fresh save")
	check(GameManager.booster_count("barcode_scanner") == 3 and GameManager.booster_count("turtle") == 1, "reset progress restores the booster inventory")

	print("RESULT: %s (%d failures)" % ["OK" if failures == 0 else "FAILED", failures])
	get_tree().quit(1 if failures > 0 else 0)


func _new_feature_tests(main: Control, board: BoardController) -> void:
	print("== Rare items, zone pools and exact file names")
	var rare_at := {}
	var vip_early := []
	var cheese_cold := false
	var teapot_levels := []
	for lv: Dictionary in LevelData.LEVELS:
		var lid := int(lv["id"])
		var cnt := {}
		for sh: Dictionary in lv["shelves"]:
			var all: Array = (sh["front"] as Array).duplicate()
			for layer: Array in sh["queue"]:
				all.append_array(layer)
			for raw in all:
				var b := ItemCatalog.base_id(String(raw))
				if b != "":
					cnt[b] = int(cnt.get(b, 0)) + 1
		for r: String in ItemCatalog.RARE:
			if cnt.has(r):
				rare_at["%s@%d" % [r, lid]] = int(cnt[r])
		for id: String in cnt.keys():
			if lid < 16 and ItemCatalog.VIP_ONLY.has(id):
				vip_early.append("%s@%d" % [id, lid])
		if lid >= 11 and lid <= 15 and cnt.has("cheese"):
			cheese_cold = true
		if cnt.has("teapot"):
			teapot_levels.append(lid)
	check(rare_at == {"rare_egg@6": 3, "rare_egg@12": 3, "rare_egg@18": 3, "limited_orange_bag@16": 3}, "rare_egg x3 in levels 6, 12, 18 and the Limited bag x3 in level 16 only (%s)" % str(rare_at))
	check(vip_early.is_empty(), "no VIP goods before level 16 %s" % str(vip_early))
	check(not cheese_cold, "cheese moved out of Cold Storage")
	check(teapot_levels == [16, 17, 18, 19, 20], "the teapot is stocked in the VIP levels %s" % str(teapot_levels))
	var expected_files := ["apple_green.png", "apple_red.png", "ball_tube.png", "beer.png", "carrot.png", "cheese.png", "choco.png", "donut.png", "egg.png", "empty_juice.png", "fake_red_bag.png", "fake_yellow_bag.png", "fish.png", "jar_empty.png", "lays.png", "limited_orange_bag.png", "milk.png", "no_color_bag.png", "orange_juice.png", "paint_jar_red.png", "phone.png", "rare_egg.png", "red_soda_can.png", "ruffles.png", "soda_can.png", "teapot.png", "watch.png"]
	var found_files := []
	for f: String in DirAccess.get_files_at("res://assets/items/"):
		if f.ends_with(".png"):
			found_files.append(f)
	found_files.sort()
	check(found_files == expected_files, "assets/items holds exactly the 27 PNGs (%d)" % found_files.size())
	var cat_ids := []
	var bad_tex := []
	for item: Dictionary in ItemCatalog.ITEMS:
		cat_ids.append(String(item["id"]) + ".png")
		var tx := ItemCatalog.sprite_texture(String(item["id"]))
		if tx == null or not tx.get_image().has_mipmaps():
			bad_tex.append(item["id"])
	cat_ids.sort()
	check(cat_ids == expected_files, "item_catalog ids match the file names one-to-one")
	check(bad_tex.is_empty(), "every catalog sprite loads with mipmaps %s" % str(bad_tex))
	var bad: Dictionary = LevelData.get_level(6)
	for sh: Dictionary in bad["shelves"]:
		for k in 3:
			if sh["front"][k] == ItemCatalog.RARE_EGG:
				sh["front"][k] = "donut"
	check(not LevelData.validate_level(bad).is_empty(), "validator rejects a rare-egg level without exactly 3 eggs")
	var bad2: Dictionary = LevelData.get_level(9)
	(bad2["shelves"][0]["queue"] as Array).append(["watch", "watch", "watch"])
	check(not LevelData.validate_level(bad2).is_empty(), "validator rejects VIP goods before level 16")
	var ok_random := true
	for k in 4:
		var lv2: Dictionary = LevelData.get_level(16)
		BoardController.place_limited_randomly(lv2)
		if not LevelData.validate_level(lv2, true).is_empty():
			ok_random = false
	check(ok_random, "random placement of the visible bag keeps the level valid and solvable")

	print("== Shutter shelf (level 6)")
	board.randomize_limited = false
	main.start_level(6)
	await wait_idle(board)
	var g: Dictionary = board.lock_groups[0]
	var shutter: ShutterOverlay = g["overlay"]
	check(String(g["type"]) == "shutter" and shutter != null, "level 6 has a shutter overlay")
	check(shutter.z_as_relative and shutter.get_parent() == board, "shutter is drawn inside the board (relative z)")
	await _play_until(board, func() -> bool: return bool(g["open"]))
	await get_tree().create_timer(1.0).timeout
	check(bool(g["open"]) and is_instance_valid(shutter) and shutter.is_inside_tree() and shutter.visible, "shutter stays in the tree after unlocking")
	check(is_equal_approx(shutter.open_amount, 1.0), "shutter rolled all the way up")
	var member: ShelfUnit = (g["members"] as Array)[0]
	var interactive := true
	for it in member.item_nodes:
		if it and (it as ItemNode).mouse_filter != Control.MOUSE_FILTER_STOP:
			interactive = false
	check(not member.locked and interactive, "items behind the shutter are interactive")

	print("== Fridge (level 10)")
	main.start_level(10)
	await wait_idle(board)
	var fg: Dictionary = {}
	for g2: Dictionary in board.lock_groups:
		if String(g2["type"]) == "fridge":
			fg = g2
	check(not fg.is_empty() and (fg["members"] as Array).size() == 2, "level 10 has a 2-row fridge")
	var top: ShelfUnit = (fg["members"] as Array)[0]
	check(top.has_frozen() and top.item_nodes[0] != null and (top.item_nodes[0] as ItemNode).frozen, "fridge goods start frozen")
	await _play_until(board, func() -> bool: return bool(fg["open"]))
	await get_tree().create_timer(2.5).timeout
	var fo: FridgeOverlay = fg["overlay"]
	check(bool(fg["open"]) and is_equal_approx(fo.door_open, 1.0) and fo.is_inside_tree(), "fridge door slid open and stays visible")
	check(fo.door_rect().position.x > fo.inner_rect().position.x, "door slid away from the left handle (to the right)")
	check(fo.mist_count() > 0, "cold mist drifts out of the open fridge")
	# frozen goods can't leave, but matching goods can come in
	var frozen_slot := top.frozen.find(true)
	var open_dst: ShelfUnit = null
	for s in board.shelves:
		if not s.locked and not s.is_fridge() and s.has_empty_slot():
			open_dst = s
	check(frozen_slot >= 0 and open_dst != null and not board.try_move(top, frozen_slot, open_dst, open_dst.front.find("")), "a frozen item can't be moved out")
	var kind := String(top.front[frozen_slot])
	var src_shelf: ShelfUnit = null
	for s2 in board.shelves:
		if not s2.locked and not s2.is_fridge() and s2.front.has(""):
			src_shelf = s2
			break
	if src_shelf:
		src_shelf.front[src_shelf.front.find("")] = kind
		src_shelf.refresh()
		var need := top.front.count("")
		var moved := 0
		while top.front.count(kind) < 3 and moved < need:
			var si := src_shelf.front.find(kind)
			if si < 0:
				break
			if board.try_move(src_shelf, si, top, top.front.find("")):
				moved += 1
			await wait_idle(board)
		check(top.is_front_empty() and not top.has_frozen(), "a 3-of-a-kind in a fridge row shatters the ice and clears")
	else:
		check(false, "found a shelf to bring matching goods from")

	print("== Barcode Scanner")
	main.force_unlock_boosters = true   # the level 1-5 lock is tested in _v13_tests
	main.start_level(1)
	await wait_idle(board)
	var before_scan := GameManager.booster_count("barcode_scanner")
	main._on_booster("barcode_scanner")
	var scanned := board.scanned_slots()
	var keys := {}
	for e: Array in scanned:
		var sh2: ShelfUnit = board.shelves[int(e[0])]
		keys[ItemCatalog.solver_key(String(sh2.front[int(e[2])]))] = true
	check(scanned.size() == 3 and keys.size() == 1, "scanner marks 3 matching items")
	check(GameManager.booster_count("barcode_scanner") == before_scan - 1, "scanner used one charge")
	await get_tree().create_timer(3.0).timeout
	check(board.scanned_slots().size() == 3, "laser persists until an item is touched")
	var e0: Array = scanned[0]
	var node: ItemNode = board.shelves[int(e0[0])].item_nodes[int(e0[2])]
	board._on_item_pressed(node)
	board._press_item = null
	check(board.scanned_slots().is_empty() and not board.has_scan(), "touching a scanned item clears every laser")

	print("== Broom")
	main.start_level(1)
	await wait_idle(board)
	var total0 := _total(board)
	main._on_booster("broom")
	check(board.broom_mode, "broom enters target mode")
	var target: ItemNode = null
	for s3 in board.shelves:
		for it2 in s3.item_nodes:
			if it2 and (it2 as ItemNode).item_id == "milk":
				target = it2
	var broom_before := GameManager.booster_count("broom")
	board._on_item_pressed(target)
	await wait_idle(board)
	await get_tree().create_timer(0.5).timeout
	check(GameManager.booster_count("broom") == broom_before - 1, "a sweep spends the broom charge")
	var milk_left := 0
	for s4 in board.shelves:
		milk_left += s4.front.count("milk")
	check(milk_left == 0 and _total(board) == total0 - 3, "the swept milk's 2 leftovers were tidied (no unmatched trio left)")
	var res2 := BoardController.solve_state(board.get_state(), board.matches_total, 5000)
	check(bool(res2["ok"]), "board is still winnable after the sweep")
	main.force_unlock_boosters = false
	board.randomize_limited = true

	print("== Freeze + Turtle")
	main.start_level(2)
	await wait_idle(board)
	main.timer_running = true
	main.time_left = 50.0
	main._on_booster("freeze")
	check(main.freeze_left > 14.0, "freeze sets a 15 s pause")
	await get_tree().create_timer(1.0).timeout
	check(is_equal_approx(main.time_left, 50.0), "countdown paused while frozen")
	main.freeze_left = 0.0
	GameManager.boosters["turtle"] = 1
	main._on_booster("turtle")
	check(main.turtle_active and GameManager.booster_count("turtle") == 0, "turtle activates with a charge")
	var t_before: float = main.time_left
	await get_tree().create_timer(1.0).timeout
	var spent: float = t_before - main.time_left
	check(spent > 0.35 and spent < 0.65, "turtle runs the clock at 0.5x (%.2f s in 1 s)" % spent)
	main.start_level(2)
	await wait_idle(board)
	main._on_booster("turtle")
	check(main.modal_layer.visible and main.state == main.State.PAUSED and not main.turtle_active, "0 turtles opens the Out of Boosters popup and pauses")
	main.timer_running = true
	var t_paused: float = main.time_left
	await get_tree().create_timer(0.5).timeout
	check(is_equal_approx(main.time_left, t_paused), "the level timer is paused while the popup is open")
	main.start_booster_ad()
	await get_tree().create_timer(main.AD_SECONDS + 1.6).timeout
	check(GameManager.booster_count("turtle") == 1 and main.state == main.State.PLAYING and not main.modal_layer.visible, "a 3 s simulated ad grants +1 turtle and resumes")
	var cfg_ad := ConfigFile.new()
	cfg_ad.load(GameManager.SAVE_PATH)
	check(int((cfg_ad.get_value("wallet", "boosters", {}) as Dictionary).get("turtle", 0)) == 1, "the ad reward is saved to save.cfg right away")
	main._on_booster("turtle")
	check(main.turtle_active, "the granted turtle works")

	print("== Out of Boosters: buy for 1,000 gold")
	_mark_intros_seen()
	main.start_level(7)
	await wait_idle(board)
	for bk: String in ["barcode_scanner", "broom", "freeze", "turtle"]:
		GameManager.boosters[bk] = 0
		main._on_booster(bk)
		check(main.modal_layer.visible and main.offer_key == bk and main.state == main.State.PAUSED, "0 %s opens the popup" % bk)
		main._close_offer()
	var gold_keep := GameManager.coins
	GameManager.coins = 999
	main._on_booster("broom")
	check(not main.buy_offer_booster() and GameManager.coins == 999 and GameManager.booster_count("broom") == 0 and main.modal_layer.visible, "999 gold: Buy is refused and the popup stays open")
	check(main._offer_hint.text.begins_with("Not enough gold"), "a Not enough gold hint shows")
	main._close_offer()
	GameManager.coins = 1500
	main._on_booster("broom")
	check(main.buy_offer_booster() and GameManager.coins == 500 and GameManager.booster_count("broom") == 1, "Buy spends 1,000 gold for +1 broom")
	check(not main.modal_layer.visible and main.state == main.State.PLAYING, "buying closes the popup and resumes")
	var badge_b: Label = main.booster_buttons["broom"].get_meta("badge")
	check(badge_b.text == "1", "the HUD badge updates live")
	var cfg_b := ConfigFile.new()
	cfg_b.load(GameManager.SAVE_PATH)
	check(int(cfg_b.get_value("wallet", "coins", 0)) == 500 and int((cfg_b.get_value("wallet", "boosters", {}) as Dictionary).get("broom", 0)) == 1, "gold and booster are saved to save.cfg right away")
	GameManager.coins = gold_keep
	GameManager.boosters = GameManager.BOOSTER_DEFAULTS.duplicate()
	GameManager.save_game()

	print("== AudioManager + modal layering")
	var names := ["shutter_open", "fridge_open", "barcode_beep", "broom_sweep", "freeze", "turtle", "match", "limited_match", "win", "fail", "ice_shatter"]
	var all_sounds := true
	for nm: String in names:
		if not AudioManager.has_sound(nm):
			all_sounds = false
	check(all_sounds, "every AudioManager hook has a sound (file or procedural fallback)")
	GameManager.sfx_on = true
	AudioManager.play_shutter_open()
	AudioManager.play_fridge_open()
	AudioManager.play_barcode_beep()
	AudioManager.play_broom_sweep()
	AudioManager.play_freeze()
	AudioManager.play_turtle()
	AudioManager.play_match(2)
	AudioManager.play_limited_match()
	AudioManager.play_win()
	AudioManager.play_fail()
	AudioManager.play_ice_shatter()
	GameManager.sfx_on = false
	check(true, "all AudioManager play_* hooks run without errors")
	var ml: CanvasLayer = main.modal_layer
	check(ml.layer >= 10, "popups live on a top CanvasLayer (layer %d)" % ml.layer)
	main.pause_game()
	check(ml.visible and ml.get_child_count() > 0, "pause popup is on the modal layer")
	main.resume_game()

	print("== PNG art wiring")
	var sprite_ids := ["apple_red", "apple_green", "paint_jar_red", "jar_empty", "ball_tube", "milk", "cheese", "soda_can", "donut", "carrot", "orange_juice", "limited_orange_bag"]
	var missing: Array = []
	for sid: String in sprite_ids:
		if not ItemCatalog.has_sprite(sid):
			missing.append(ItemCatalog.sprite_path(sid))
	check(missing.is_empty(), "every item PNG loads (missing: %s)" % str(missing))
	for ui_path: String in ["res://assets/ui/shelf_bay_single.png", "res://assets/ui/fridge_interior.png", "res://assets/ui/fridge_door.png",
			"res://assets/ui/icon_scanner.png", "res://assets/ui/icon_broom.png", "res://assets/ui/icon_freeze.png", "res://assets/ui/icon_turtle.png"]:
		check(ResourceLoader.exists(ui_path) and load(ui_path) is Texture2D, "UI PNG loads: " + ui_path.get_file())
	main.start_level(3)
	await wait_idle(board)
	var shown: ItemNode = null
	for s3 in board.shelves:
		for it3 in s3.item_nodes:
			if it3 and ItemCatalog.has_sprite((it3 as ItemNode).item_id):
				shown = it3
	check(shown != null and shown.sprite is TextureRect and shown.has_sprite()
		and shown.sprite.expand_mode == TextureRect.EXPAND_IGNORE_SIZE
		and shown.sprite.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED, "items show their PNG in a TextureRect (ignore size, keep aspect centered)")
	var tube := ItemNode.new()
	tube.setup("ball_tube:1", false, false)
	check(tube.has_sprite() and is_equal_approx(tube.sprite.rotation, PI), "a flipped ball tube is ball_tube.png turned 180 degrees")
	add_child(tube)
	tube.size = Vector2(100, 100)
	tube.play_flip("ball_tube")
	await get_tree().create_timer(0.6).timeout
	check(tube.item_id == "ball_tube" and is_zero_approx(fposmod(tube.sprite.rotation, TAU)), "the flip tween turns the tube upright")
	tube.queue_free()
	check(ItemNode.BACK_ROW_TINT.is_equal_approx(Color(0.62, 0.62, 0.68, 1.0)), "back-layer tint is (0.62, 0.62, 0.68)")
	var tinted := false
	for s4 in board.shelves:
		for pv in s4.preview_nodes:
			tinted = tinted or ((pv as ItemNode).modulate.is_equal_approx(ItemNode.BACK_ROW_TINT) and (pv as ItemNode).size.x < s4.slot_size())
	check(tinted, "back-layer items are darker and smaller behind the front row")
	check(BoardController.bay_texture() != null and not board.shelves[0].draw_bay, "bays are drawn from shelf_bay_single.png")
	check(FridgeOverlay.has_art(), "fridge uses fridge_interior.png + fridge_door.png")
	var icons_ok := true
	for bk: String in ["barcode_scanner", "broom", "freeze", "turtle"]:
		var b2: Button = main.booster_buttons[bk]
		icons_ok = icons_ok and b2.text == "" and main.BoosterIcon.icon_texture(bk) != null
	check(icons_ok, "the 4 booster buttons use the icon PNGs, no text labels")

	print("== Polish: smooth textures, stripe buttons, shutter sound")
	check(int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter")) == 2, "project default canvas filter is Linear Mipmap")
	check(String(ProjectSettings.get_setting("display/window/stretch/mode")) == "canvas_items" and String(ProjectSettings.get_setting("display/window/stretch/aspect")) == "keep", "stretch mode canvas_items, aspect keep")
	var all_mips := true
	for tp: String in ["res://assets/items/apple_red.png", "res://assets/items/ball_tube.png", "res://assets/ui/shelf_bay_single.png", "res://assets/ui/main_menu_bg.png", "res://assets/ui/fridge_door.png", "res://assets/ui/icon_turtle.png"]:
		var img := (load(tp) as Texture2D).get_image()
		all_mips = all_mips and img.has_mipmaps()
	check(all_mips, "item and UI PNGs are imported with mipmaps")
	check(shown == null or shown.sprite.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "item sprites use Linear Mipmap filtering")
	check(board.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "gondola / fridge art uses Linear Mipmap filtering")
	main.pause_game()
	var stripes := {}
	for btn in main.modal_layer.find_children("*", "Button", true, false):
		stripes[(btn as Button).text] = String((btn as Button).get_meta("stripe", ""))
	check(stripes.get("Resume", "") == "yellow" and stripes.get("Retry", "") == "red" and stripes.get("Menu", "") == "green", "pause buttons: Resume yellow, Retry red, Menu green")
	main.resume_game()
	check(ItemCatalog.has_sprite("fish") and ItemCatalog.has_sprite("teapot"), "fish.png and teapot.png replace the code-drawn fish and teapot")
	var bad_map: Array = []
	for item: Dictionary in ItemCatalog.ITEMS:
		var path := ItemCatalog.sprite_path(String(item["id"]))
		if ResourceLoader.exists(path) and ItemCatalog.sprite_texture(String(item["id"])) == null:
			bad_map.append(path)
	check(bad_map.is_empty(), "every catalog sprite path that exists loads as a texture")
	main.start_level(3)
	await wait_idle(board)
	for f in 4:   # let the new level (and its zone backdrop) settle before timing a fade
		await get_tree().process_frame
	main._on_booster("freeze")
	main._update_timer_ui()
	await get_tree().create_timer(0.5).timeout
	check(main.hud_ice.visible and main.hud_ice.modulate.a > 0.9 and main.hud_ice.get_rect().encloses(main.hud.get_rect()), "Freeze fades an ice sheet over the whole HUD card")
	check(main.timer_bar.frozen and main.BoosterIcon.icon_texture("freeze") != null, "frozen countdown shows icon_freeze.png")
	main.freeze_left = 0.0
	main._update_timer_ui()
	await get_tree().create_timer(0.5).timeout
	check(not main.hud_ice.visible, "the ice sheet fades away when Freeze ends")
	print("== Main menu: Home / Map / Settings")
	main.show_main_menu()
	await get_tree().process_frame
	var menu: MenuScreen = main.menu
	check(main.main_menu.visible and menu.current_tab == "home" and menu.bg_tex != null and menu.bg_tex.get_image().has_mipmaps(), "Home tab shows its zone background (with mipmaps)")
	check(menu._level_btn.text == "Level %d" % GameManager.unlocked_level and menu._coins_pill.text == str(GameManager.coins) and menu._lives_pill.text == "5", "top bar and Level button show live coins, lives and the unlocked level")
	GameManager.add_coins(5)
	check(menu._coins_pill.text == str(GameManager.coins), "coin balance updates live")
	GameManager.add_coins(-5)
	print("== 8-hour shift")
	var phone_tex := ItemCatalog.sprite_texture("phone")
	var phone_lv := []
	for n in range(1, LevelData.count() + 1):
		if var_to_str(LevelData.get_level(n)).contains("\"phone\""):
			phone_lv.append(n)
	check(phone_tex != null and phone_tex.get_image().has_mipmaps() and ItemCatalog.get_item("phone")["name"] == "Flagship Phone", "phone.png is registered (Flagship Phone) and has mipmaps")
	check(phone_lv == [16, 17, 18, 19, 20], "the phone shows up only in the Backroom / VIP levels 16-20 (%s)" % [phone_lv])
	check(menu._shift_btn != null and menu._shift_btn._clock != null, "top bar shows icon_shift_clock.png where the gear was")
	var saved_shift := GameManager.shift_minutes
	var saved_coins := GameManager.coins
	GameManager.shift_minutes = 0
	menu._shift_btn.pressed.emit()
	await get_tree().process_frame
	check(main.modal_layer.visible and main.modal_layer.layer >= 10 and _find_meta(main.modal_layer, "shift_popup"), "Clock opens the My Shift popup on the modal CanvasLayer")
	check(_find_text(main.modal_layer, "My Shift (0 / 8h)") and _find_text(main.modal_layer, "0h 00m / 8h 00m") and _find_text(main.modal_layer, main.SHIFT_INFO), "popup shows the title, exact progress and the rule text")
	check(not _find_text(main.modal_layer, "Claim Reward!"), "no Claim button before 8h")
	main._clear_modal()
	check(GameManager.add_shift_minutes(150) == 150 and GameManager.format_minutes(GameManager.shift_minutes) == "2h 30m", "minutes format as 2h 30m")
	GameManager.load_game()
	check(GameManager.shift_minutes == 150, "shift minutes persist in the save file")
	GameManager.shift_minutes = 470
	main.start_level(1)
	await wait_idle(board)
	main.time_left = 30.4
	main._on_board_cleared()
	await get_tree().create_timer(0.9).timeout
	check(GameManager.shift_minutes == 500 and _find_text(main.modal_layer, "+30m Shift!  Reward ready!"), "a win with 30s left adds 30 shift minutes and shows +30m Shift!")
	main.show_main_menu()
	await get_tree().process_frame
	check(GameManager.shift_ready() and menu._shift_btn.visible, "a full shift puts a sparkle badge on the clock")
	main.show_shift_popup()
	check(_find_text(main.modal_layer, "Claim Reward!") and _find_text(main.modal_layer, "8h 00m / 8h 00m"), "a full shift shows Claim Reward!")
	var boosters_before := 0
	for k: String in GameManager.SHIFT_BOOSTERS:
		boosters_before += GameManager.booster_count(k)
	var coins_before := GameManager.coins
	var r := GameManager.claim_shift_reward()
	var boosters_after := 0
	for k: String in GameManager.SHIFT_BOOSTERS:
		boosters_after += GameManager.booster_count(k)
	var ok := false
	if String(r.get("type", "")) == "coins":
		ok = int(r["amount"]) >= 100 and int(r["amount"]) <= 250 and GameManager.coins == coins_before + int(r["amount"])
	elif String(r.get("type", "")) == "booster":
		ok = int(r["amount"]) in [1, 2] and boosters_after == boosters_before + int(r["amount"])
	check(ok and GameManager.shift_minutes == 20 and not GameManager.shift_ready(), "claiming grants coins (100-250) or 1-2 boosters and carries the 20 leftover minutes")
	main.show_shift_popup(r)
	check(_find_text(main.modal_layer, "You won +", true), "the won reward is shown in the popup")
	var seen := {}
	for i in 60:
		GameManager.shift_minutes = 480
		var rr := GameManager.claim_shift_reward()
		seen[String(rr["type"])] = true
	check(seen.has("coins") and seen.has("booster"), "both reward kinds come up")
	main._clear_modal()
	GameManager.shift_minutes = saved_shift
	GameManager.coins = saved_coins
	GameManager.save_game()
	menu._nav.tab_pressed.emit("settings")
	await get_tree().create_timer(0.35).timeout
	check(menu.current_tab == "settings" and menu._settings_view.visible, "Settings stays reachable from the bottom-right tab")
	print("== Journey map")
	var saved_unlock := GameManager.unlocked_level
	GameManager.unlocked_level = 8
	menu.apply_zone_theme()   # load the zone picture first, so the tab tween is timed alone
	await get_tree().process_frame
	menu._nav.tab_pressed.emit("map")
	await get_tree().process_frame   # the map's first draw loads its art; time the tween after it
	await get_tree().process_frame
	await get_tree().create_timer(0.4).timeout
	check(menu.current_tab == "map" and menu._map_view.visible and not menu._settings_view.visible and is_equal_approx(menu._nav.lift_of("map"), 1.0) and menu._nav.lift_of("home") < 0.01, "Map tab: only the active nav tab is lifted")
	var jmap: JourneyMap = menu._map
	check(menu._journey_header.visible and menu._map_scroll.offset_top > 40.0, "Journey header banner sits above the scrolling track")
	jmap._relayout()
	check(jmap.zone_of(1) == 0 and jmap.zone_of(20) == 3 and not jmap.is_zone_open(3) and jmap.is_zone_open(1), "20 levels in 4 zones; unreached zones are locked")
	var medals_ok := true
	for z in 4:
		var tr: TextureRect = jmap._medals[z]
		medals_ok = medals_ok and tr.texture != null and tr.texture.get_image().has_mipmaps() and tr.expand_mode == TextureRect.EXPAND_IGNORE_SIZE and tr.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED and tr.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	check(medals_ok, "4 zone medallions load with mipmaps, keep-aspect and the mipmap filter")
	check(jmap.node_pos(1).y > jmap.node_pos(5).y and jmap.node_pos(5).y > jmap.medal_center(1).y and jmap.medal_center(1).y > jmap.node_pos(6).y, "journey reads bottom to top: pills above their zone medallion")
	check(is_equal_approx(jmap.node_pos(3).x, jmap.size.x * 0.5) and jmap.level_at(jmap.node_pos(7)) == 7, "pills are centred on the track and hit-test correctly")
	await get_tree().create_timer(0.7).timeout
	var vis_y := jmap.node_pos(8).y - float(menu._map_scroll.scroll_vertical)
	check(vis_y > 0.0 and vis_y < menu._map_scroll.size.y, "Map auto-scrolls to the current level (%.0f in %.0f)" % [vis_y, menu._map_scroll.size.y])
	var started := [-1]
	var hook := func(n: int) -> void: started[0] = n
	jmap.level_pressed.connect(hook)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.position = jmap.node_pos(1)
	ev.pressed = true
	jmap._gui_input(ev)
	ev = ev.duplicate()
	ev.pressed = false
	jmap._gui_input(ev)
	check(started[0] == 1, "tapping an unlocked level pill picks that level")
	ev = ev.duplicate()
	ev.position = jmap.node_pos(20)
	ev.pressed = true
	jmap._gui_input(ev)
	ev = ev.duplicate()
	ev.pressed = false
	started[0] = -1
	jmap._gui_input(ev)
	check(started[0] == -1, "locked level pills can't be started")
	jmap.level_pressed.disconnect(hook)
	GameManager.unlocked_level = saved_unlock
	menu.play_requested.emit(1)
	await wait_idle(board)
	check(main.state == main.State.PLAYING and main.level_num == 1 and not main.main_menu.visible, "a map node / Level button starts the level")
	var sh_snd: AudioStreamWAV = AudioManager._sounds["shutter_open"]
	check(sh_snd.get_length() > 1.2, "shutter sound has a roll plus the slam at the top (%.2f s)" % sh_snd.get_length())


func _find_button_exact(n: Node, t: String) -> bool:
	for b in n.find_children("*", "Button", true, false):
		if (b as Button).text == t:
			return true
	return false


func _v13_tests(main: Control, board: BoardController) -> void:
	board.randomize_limited = false
	_mark_intros_seen()
	print("== v13: halved timers + difficulty labels")
	var want_time := {1: 45, 2: 45, 3: 50, 4: 50, 5: 55, 6: 55, 7: 60, 8: 60, 9: 60, 10: 75, 11: 60, 12: 70, 13: 65, 14: 70, 15: 75, 16: 65, 17: 75, 18: 75, 19: 80, 20: 85}
	var times_ok := true
	var diff_ok := true
	for lv: Dictionary in LevelData.LEVELS:
		var n := int(lv["id"])
		if int(lv["time_limit"]) != int(want_time[n]):
			times_ok = false
		var want_diff := "Hard" if n in [8, 15] else ("Super Hard" if n in [11, 20] else "Normal")
		if String(lv["difficulty"]) != want_diff:
			diff_ok = false
	check(times_ok, "every time limit is half of v12 (rounded to 5 s)")
	check(diff_ok, "Hard = 8, 15; Super Hard = 11, 20; Normal everywhere else")
	main.start_level(11)
	await wait_idle(board)
	check(main.lbl_diff.text.strip_edges() == "Super Hard", "the HUD badge shows Super Hard on level 11")
	check(is_equal_approx(main.time_left, 60.0) and not main.timer_running, "the halved clock (60 s) still waits for the first tap")
	print("== v13: tight Hard / Super Hard boards")
	for n2: int in [8, 11, 15, 20]:
		var lv2: Dictionary = LevelData.get_level(n2)
		var free := 0
		var pairs := 0
		var items := 0
		var depth := 0
		for sh: Dictionary in lv2["shelves"]:
			var open: bool = int(sh.get("unlock_matches", 0)) == 0 and String(sh.get("lock_type", "")) != "fridge"
			var seen := {}
			for id: String in sh["front"]:
				if id == "":
					if open:
						free += 1
					continue
				items += 1
				var k := ItemCatalog.solver_key(id)
				if seen.has(k) and String(sh.get("lock_type", "")) != "fridge":
					pairs += 1
				seen[k] = true
			for layer: Array in sh["queue"]:
				depth += 1
				for id2: String in layer:
					if id2 != "":
						items += 1
		var res := BoardController.solve_state(BoardController.state_from_level(lv2), 0, 60000)
		check(free <= 2 and pairs == 0 and items >= 42 and bool(res["ok"]), "level %d: %d goods, %d free front slots, no front pairs, solver wins" % [n2, items, free])

	print("== v13: Paint Cheat + Tube Flip intros")
	GameManager.seen_paint_intro = false
	GameManager.seen_tube_intro = false
	GameManager.save_game()
	main.start_level(2)
	await get_tree().process_frame
	check(main.modal_layer.visible and _find_text(main.modal_layer, "Paint Cheat!") and _find_text(main.modal_layer, main.PAINT_INTRO_TEXT) and _find_text(main.modal_layer, "Got It!"), "level 2: Paint Cheat intro with caption and Got It!")
	var pics: Array = []
	for t in main.modal_layer.find_children("*", "TextureRect", true, false):
		if (t as TextureRect).has_meta("item"):
			pics.append(String(t.get_meta("item")))
	check(pics == ["paint_jar_red", "apple_green", "apple_red"] and _find_text(main.modal_layer, "+") and _find_text(main.modal_layer, "="), "formula: paint_jar_red + apple_green = apple_red")
	var tl: float = main.time_left
	await get_tree().create_timer(0.4).timeout
	check(main.state == main.State.PAUSED and not board.input_enabled and is_equal_approx(main.time_left, tl), "the level waits while the intro is open")
	main._find_button(main.modal_layer, "Got It!").pressed.emit()
	await get_tree().create_timer(0.3).timeout
	check(main.state == main.State.PLAYING and not main.timer_running and is_equal_approx(main.time_left, main.time_limit), "after Got It! the clock waits for the first tap")
	main.start_level(3)
	await get_tree().process_frame
	check(_find_text(main.modal_layer, "Tube Flip!") and _find_text(main.modal_layer, main.TUBE_INTRO_TEXT) and _find_text(main.modal_layer, "→\nDouble Tap\n/ Click\n→"), "level 3: Tube Flip intro")
	var flips: Array = []
	for t2 in main.modal_layer.find_children("*", "TextureRect", true, false):
		if (t2 as TextureRect).has_meta("item"):
			flips.append([String(t2.get_meta("item")), (t2 as TextureRect).flip_h and (t2 as TextureRect).flip_v])
	check(flips == [["ball_tube", false], ["ball_tube", true]], "tube -> flipped 180 degrees tube")
	main._close_rare_intro()
	var cfg := ConfigFile.new()
	cfg.load("user://save.cfg")
	check(bool(cfg.get_value("intro", "seen_paint_intro", false)) and bool(cfg.get_value("intro", "seen_tube_intro", false)), "seen_paint_intro + seen_tube_intro saved in save.cfg [intro]")
	main.start_level(4)
	await get_tree().process_frame
	main.start_level(5)
	await get_tree().process_frame
	check(not _find_meta(main.modal_layer, "mechanic_intro"), "each intro shows only once")
	check(main.level_intros({"shelves": [{"front": ["paint_jar_red", "apple_green", "ball_tube"], "queue": []}]}).is_empty(), "no intro is queued once both are seen")

	_mark_intros_seen()
	print("== v13: boosters in levels 1-5")
	main.start_level(2)
	await wait_idle(board)
	var sc0 := GameManager.booster_count("barcode_scanner")
	var br0 := GameManager.booster_count("broom")
	main._on_booster("barcode_scanner")
	main._on_booster("broom")
	check(GameManager.booster_count("barcode_scanner") == sc0 and GameManager.booster_count("broom") == br0 and not board.broom_mode and not board.has_scan() and not main.modal_layer.visible, "Scanner + Broom do nothing on level 2 (no charge, no popup)")
	check(main.tip_label.text == "Unlocks at Level 6", "tapping a locked booster shows 'Unlocks at Level 6'")
	var bs: Button = main.booster_buttons["broom"]
	check(bool(bs.get_meta("locked")) and (bs.get_meta("badge") as Label).text == "Lv6" and bs.modulate.a < 1.0, "locked boosters are dimmed with a Lv6 badge")
	GameManager.boosters["barcode_scanner"] = 0
	main._on_booster("barcode_scanner")
	check(not main.modal_layer.visible, "a locked booster at 0 doesn't open Out of Boosters")
	GameManager.boosters["barcode_scanner"] = sc0
	var fz0 := GameManager.booster_count("freeze")
	main._on_booster("freeze")
	check(GameManager.booster_count("freeze") == fz0 - 1 and main.freeze_left > 0.0, "Freeze works on level 2")
	main.start_level(6)
	await wait_idle(board)
	check(not bool(main.booster_buttons["broom"].get_meta("locked")) and main.booster_buttons["broom"].modulate.a == 1.0, "Broom is unlocked from level 6")
	main._on_booster("broom")
	var eligible := 0
	var movable := 0
	for s5 in board.shelves:
		for i in 3:
			if String(s5.front[i]) != "" and not s5.locked and not s5.is_frozen(i):
				movable += 1
				if board.can_sweep(s5, i):
					eligible += 1
	check(board.broom_mode and eligible == movable - _count_rare_front(board), "level 6: the Broom can take every unfrozen item except the rare egg (%d/%d)" % [eligible, movable])
	board.cancel_broom()
	main.start_level(9)
	await wait_idle(board)
	var juice_ok := true
	for s6 in board.shelves:
		for i2 in 3:
			var id6 := String(s6.front[i2])
			if not s6.locked and (id6 == "soda_can" or id6 == "lays") and not board.can_sweep(s6, i2):
				juice_ok = false
	check(juice_ok, "plain goods stay sweepable while a paint cheat is pending")

	print("== v13: Restart costs a life")
	GameManager.lives = 5
	GameManager.save_game()
	main.start_level(7)
	await wait_idle(board)
	main.request_restart()
	check(main.modal_layer.visible and _find_text(main.modal_layer, "Restart Level?") and _find_text(main.modal_layer, "Restarting this level will cost 1 life.") and _find_button_exact(main.modal_layer, "Restart (-1 Life)") and _find_button_exact(main.modal_layer, "Cancel"), "Restart opens the confirmation popup")
	check(main.state == main.State.PAUSED, "the level is paused behind the confirmation")
	main._find_button(main.modal_layer, "Cancel").pressed.emit()
	await get_tree().process_frame
	check(main.state == main.State.PLAYING and GameManager.lives == 5, "Cancel resumes and costs nothing")
	main.request_restart()
	main._find_button(main.modal_layer, "Restart (-1 Life)").pressed.emit()
	await get_tree().process_frame
	var cfg_l := ConfigFile.new()
	cfg_l.load("user://save.cfg")
	check(GameManager.lives == 4 and int(cfg_l.get_value("lives", "lives", cfg_l.get_value("progress", "lives", -1))) == 4 and main.state == main.State.PLAYING and main.level_num == 7, "confirm: -1 life, saved, level reloaded")
	main.pause_game()
	main._find_button(main.modal_layer, "Retry").pressed.emit()
	await get_tree().process_frame
	check(_find_text(main.modal_layer, "Restart Level?"), "Pause menu Retry asks too")
	main._find_button(main.modal_layer, "Cancel").pressed.emit()
	await get_tree().process_frame
	check(_find_text(main.modal_layer, "On Break") and GameManager.lives == 4, "Cancel from the Pause menu goes back to it")
	main.resume_game()
	GameManager.lives = 0
	main.request_restart()
	check(not main.confirm_restart() and GameManager.lives == 0 and _find_text(main.modal_layer, "No lives left!"), "0 lives: the restart is blocked with 'No lives left!'")
	main._clear_modal()
	main.state = main.State.PLAYING
	GameManager.lives = 1
	main.request_restart()
	check(main.confirm_restart() and GameManager.lives == 0 and main.state == main.State.PLAYING, "the last life can still pay for a restart")
	GameManager.lives = 3
	main.timer_running = true
	main.time_left = 0.01
	await get_tree().create_timer(0.3).timeout
	check(_find_text(main.modal_layer, "Time's Up!") and GameManager.lives == 2, "Time's Up takes 1 life")
	main._find_button(main.modal_layer, "Retry").pressed.emit()
	await get_tree().process_frame
	check(GameManager.lives == 2 and main.state == main.State.PLAYING, "Time's Up Retry doesn't take a second life")
	GameManager.lives = GameManager.MAX_LIVES
	GameManager.save_game()

	print("== v13: Sound and Haptics are separate")
	GameManager.set_setting("sfx", false)
	GameManager.set_setting("haptics", true)
	var vc := GameManager.vibrate_count
	GameManager.vibrate(20)
	check(GameManager.vibrate_count == vc + 1, "Sound off: haptics still fire")
	GameManager.set_setting("sfx", true)
	GameManager.set_setting("haptics", false)
	vc = GameManager.vibrate_count
	GameManager.vibrate(20)
	check(GameManager.vibrate_count == vc and GameManager.sfx_on, "Haptics off: no vibration, Sound stays on")
	var cfg_s := ConfigFile.new()
	cfg_s.load("user://settings.cfg")
	check(cfg_s.get_value("audio", "sound_enabled", null) == true and cfg_s.get_value("device", "haptics_enabled", null) == false, "settings.cfg stores sound_enabled and haptics_enabled separately")
	GameManager.set_setting("sfx", false)
	GameManager.sfx_on = true
	GameManager.haptics_on = true
	GameManager.load_settings()
	check(GameManager.sfx_on == false and GameManager.haptics_on == false and GameManager.sound_enabled == false and GameManager.haptics_enabled == false, "both load back on their own")
	GameManager.set_setting("haptics", true)
	check(GameManager.haptics_enabled and not GameManager.sound_enabled, "turning Haptics on leaves Sound off")
	var box := VBoxContainer.new()
	add_child(box)
	var w: Dictionary = MenuScreen.build_settings_rows(box)
	check(w.has("sfx") and w.has("haptics") and w["sfx"]["toggle"] != w["haptics"]["toggle"], "Settings has separate Sound and Haptics toggles")
	(w["sfx"]["toggle"] as MenuScreen.ToggleSwitch).toggled_to.emit(true)
	check(GameManager.sfx_on and GameManager.haptics_on, "the Sound toggle changes Sound only")
	(w["haptics"]["toggle"] as MenuScreen.ToggleSwitch).toggled_to.emit(false)
	check(GameManager.sfx_on and not GameManager.haptics_on, "the Haptics toggle changes Haptics only")
	box.queue_free()
	GameManager.set_setting("haptics", true)
	GameManager.sfx_on = false

	print("== v13: Reset Progress clears the intros")
	GameManager.reset_progress()
	check(not GameManager.seen_paint_intro and not GameManager.seen_tube_intro, "Reset Progress clears seen_paint_intro / seen_tube_intro")
	GameManager.seen_rare_egg = true
	GameManager.seen_rare_bag = true
	GameManager.seen_paint_intro = true
	GameManager.seen_tube_intro = true
	GameManager.seen_bag_paint_intro = true
	GameManager.seen_bag_juice_intro = true
	GameManager.save_game()


func _v14_tests(main: Control, board: BoardController) -> void:
	_mark_intros_seen()
	print("== v14: zone themes")
	var want := {1: "produce_dairy", 5: "produce_dairy", 6: "snacks_drinks", 10: "snacks_drinks", 11: "cold_storage", 15: "cold_storage", 16: "backroom_vip", 20: "backroom_vip"}
	var map_ok := true
	for n: int in want.keys():
		if LevelData.get_zone_for_level(n) != want[n] or MenuScreen.get_zone_for_level(n) != want[n]:
			map_ok = false
	check(map_ok, "get_zone_for_level: 1-5 produce_dairy, 6-10 snacks_drinks, 11-15 cold_storage, 16-20 backroom_vip")
	var files_ok := true
	for z: String in LevelData.ZONES:
		var path := MenuScreen.zone_bg_path(z)
		var tex := load(path) as Texture2D
		var imp := ConfigFile.new()
		imp.load(path + ".import")
		if path == MenuScreen.BG_PATH or tex == null or tex.get_size() != Vector2(1512, 2688) \
				or not bool(imp.get_value("params", "mipmaps/generate", false)) or not bool(imp.get_value("params", "process/fix_alpha_border", false)):
			files_ok = false
			print("    bad zone menu image: ", path)
	check(files_ok, "the 4 zone menu backgrounds load as 1512x2688 textures with mipmaps + fix_alpha_border")
	var keep := GameManager.unlocked_level
	main.show_main_menu("home")
	await get_tree().process_frame
	var menu: MenuScreen = main.menu
	for n2: int in [1, 6, 11, 16]:
		GameManager.unlocked_level = n2
		menu.refresh()
		var z2 := LevelData.get_zone_for_level(n2)
		var bg_ok: bool = menu.current_zone == z2 and menu._bg.texture != null and menu._bg.texture.resource_path == MenuScreen.zone_bg_path(z2)
		var crops_ok := true
		for at: AtlasTexture in menu._atlases:
			if at.atlas != menu._bg.texture:
				crops_ok = false
		var patch_ok: bool = menu._note_patch == null or menu._note_patch.texture.resource_path == MenuScreen.ZONE_NOTE_PATCH % z2
		check(bg_ok and crops_ok and patch_ok and menu._shift_btn.bands.size() == 10 and menu._bg.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS,
			"Home at level %d uses %s (crops, lives patch, Shift clock patch follow)" % [n2, z2])
	GameManager.unlocked_level = keep
	menu.refresh()
	var bd := main.get_node("Background")
	print("== v15: zone level backgrounds + Level button")
	var lvl_files_ok := true
	for z4: String in LevelData.ZONES:
		var p4: String = bd.zone_picture_path(z4)
		var t4 := load(p4) as Texture2D if p4 != "" else null
		var imp4 := ConfigFile.new()
		imp4.load(p4 + ".import")
		if not p4.begins_with("res://assets/ui/%s_level." % z4) or t4 == null or t4.get_size() != Vector2(1512, 2688) \
				or not bool(imp4.get_value("params", "mipmaps/generate", false)) or not bool(imp4.get_value("params", "process/fix_alpha_border", false)):
			lvl_files_ok = false
			print("    bad zone level image: ", z4, " ", p4)
	check(lvl_files_ok, "the 4 *_level backgrounds load (1512x2688, mipmaps + fix_alpha_border)")
	var pic: TextureRect = bd.get_node("ZonePicture")
	check(pic.expand_mode == TextureRect.EXPAND_IGNORE_SIZE and pic.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_COVERED \
			and pic.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "backdrop TextureRect: EXPAND_IGNORE_SIZE + KEEP_ASPECT_COVERED, linear + mipmaps")
	var sb: Control = main.get_node("GameUI/Banner/StoreBanner")
	for n3: int in [1, 5, 6, 10, 11, 15, 16, 20]:
		main.start_level(n3)
		await wait_idle(board)
		var z3 := LevelData.get_zone_for_level(n3)
		var want_path := "res://assets/ui/%s_level" % z3
		var covers: bool = pic.visible and pic.position.x <= 0.5 and pic.position.y <= 0.5 \
				and pic.position.x + pic.size.x >= bd.size.x - 0.5 and pic.position.y + pic.size.y >= bd.size.y - 0.5
		check(bd.zone == z3 and bd.theme_id == z3 + ":picture" and pic.texture != null and pic.texture.resource_path.begins_with(want_path) and covers,
			"level %d: backdrop shows %s_level, cover-fitted to the viewport" % [n3, z3])
		check(sb.visible and sb.plate_only and not bd.picture_has_sign(), "level %d: Buzz-Market sign plate drawn over the stripe band" % n3)
	# the stripe band lines up with the HUD banner (centre within 12 px)
	var band_y: float = pic.position.y + pic.size.y * bd.ZONE_SIGN_FRACTION
	var banner: Control = main.get_node("GameUI/Banner")
	check(absf(band_y - (banner.position.y + banner.size.y / 2.0)) < 12.0, "zone picture stripe band sits behind the Buzz-Market banner")
	# fallback: a missing zone picture falls back to bg_store (sign baked in, no plate)
	check(bd.zone_picture_path("no_such_zone") == "" and bd._store_bg != null and bd._store_bg.resource_path.begins_with("res://assets/ui/bg_store"),
		"bg_store.jpg stays as the safe fallback")
	var keep_pic: Texture2D = bd._bg
	bd._bg = bd._store_bg
	check(bd.picture_has_sign(), "bg_store fallback counts as having the sign painted in")
	bd._bg = keep_pic
	# v16 menu: original Level button spot + zone title logos layered above it
	print("== v16: zone title logos")
	check(MenuScreen.R_LEVEL_BUTTON == Rect2(396, 2004, 720, 292), "Home Level button back at its original spot")
	var logos_ok := true
	for z5: String in LevelData.ZONES:
		var lp5 := MenuScreen.zone_logo_path(z5)
		var lt5 := load(lp5) as Texture2D if lp5 != "" else null
		var imp5 := ConfigFile.new()
		imp5.load(lp5 + ".import")
		if lp5 != "res://assets/ui/%s_logo.png" % z5 or lt5 == null or not lt5.get_image().detect_alpha() \
				or not bool(imp5.get_value("params", "mipmaps/generate", false)) or not bool(imp5.get_value("params", "process/fix_alpha_border", false)):
			logos_ok = false
			print("    bad zone logo: ", z5, " ", lp5)
	check(logos_ok, "the 4 *_logo.png files load as transparent textures (mipmaps + fix_alpha_border)")
	var keep2 := GameManager.unlocked_level
	main.show_main_menu("home")
	var menu2: MenuScreen = main.menu
	var logo: TextureRect = menu2._zone_logo
	check(logo.expand_mode == TextureRect.EXPAND_IGNORE_SIZE and logo.stretch_mode == TextureRect.STRETCH_KEEP_ASPECT_CENTERED \
			and logo.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "zone logo TextureRect: EXPAND_IGNORE_SIZE + KEEP_ASPECT_CENTERED, linear + mipmaps")
	check(logo.get_parent() == menu2._level_btn.get_parent() and logo.get_index() > menu2._level_btn.get_index() \
			and menu2._home.get_index() > menu2._bg.get_index(), "layer order: background < Level button < zone logo")
	for n5: int in [1, 5, 6, 10, 11, 15, 16, 20]:
		GameManager.unlocked_level = n5
		menu2.refresh()
		await get_tree().process_frame
		var z6 := LevelData.get_zone_for_level(n5)
		var btn_r := Rect2(menu2._level_btn.position, menu2._level_btn.size)
		var lr := Rect2(logo.position, logo.size)
		var centred := absf(lr.get_center().x - btn_r.get_center().x) < btn_r.size.x * 0.02
		var on_rim := lr.end.y > btn_r.position.y and lr.end.y < btn_r.get_center().y
		check(logo.visible and logo.texture != null and logo.texture.resource_path == "res://assets/ui/%s_logo.png" % z6 and centred and on_rim,
			"Home at level %d: %s logo, centred, sitting on the button's top rim" % [n5, z6])
	GameManager.unlocked_level = keep2
	menu2.refresh()


func _count_rare_front(board: BoardController) -> int:
	var n := 0
	for s in board.shelves:
		for i in 3:
			if not s.locked and not s.is_frozen(i) and ItemCatalog.is_rare(String(s.front[i])):
				n += 1
	return n


func _find_meta(n: Node, key: String) -> bool:
	if n.has_meta(key):
		return true
	for c in n.get_children():
		if _find_meta(c, key):
			return true
	return false


func _find_text(n: Node, t: String, prefix: bool = false) -> bool:
	var txt := ""
	if n is Label:
		txt = (n as Label).text
	elif n is Button:
		txt = (n as Button).text
	if txt == t or (prefix and txt.begins_with(t)):
		return true
	for c in n.get_children():
		if _find_text(c, t, prefix):
			return true
	return false


func _mark_intros_seen() -> void:
	GameManager.seen_rare_egg = true
	GameManager.seen_rare_bag = true
	GameManager.seen_paint_intro = true
	GameManager.seen_tube_intro = true
	GameManager.seen_bag_paint_intro = true
	GameManager.seen_bag_juice_intro = true
	GameManager.seen_bag_paint_intro = true
	GameManager.seen_bag_juice_intro = true


func _v11_tests(main: Control, board: BoardController) -> void:
	board.randomize_limited = false
	_mark_intros_seen()
	print("== Win popup: Next")
	var saved_shift := GameManager.shift_minutes
	GameManager.shift_minutes = 0
	var unlocked_before := GameManager.unlocked_level
	main.start_level(1)
	await wait_idle(board)
	var coins_before := GameManager.coins
	main.time_left = 25.2
	main._on_board_cleared()
	await get_tree().process_frame
	check(_find_button_exact(main.modal_layer, "Next") and _find_text(main.modal_layer, "Retry") and not _find_text(main.modal_layer, "Back to Menu"), "Win popup: Next + Retry, no Back to Menu")
	check(_find_text(main.modal_layer, "+25m Shift!", true), "the Shift minute chip is still on the Win popup")
	check(GameManager.get_stars(1) > 0 and GameManager.coins > coins_before and GameManager.shift_minutes == 25 and GameManager.unlocked_level >= maxi(unlocked_before, 2), "a win still saves stars, coins, unlocks and +25m Shift")
	var nxt: Button = main._find_button(main.modal_layer, "Next")
	nxt.pressed.emit()
	await get_tree().process_frame
	check(main.state == main.State.MENU and main.main_menu.visible and not main.game_ui.visible and main.menu.current_tab == "home",
		"Next opens the Main Menu Home tab (it does not start level 2)")
	check(main.menu._level_btn.text == "Level %d" % GameManager.unlocked_level and main.menu._coins_pill.text == str(GameManager.coins)
			and main.menu.current_zone == LevelData.get_zone_for_level(GameManager.unlocked_level),
		"Home shows the updated Level button, coins and zone theme")
	var cfg_n := ConfigFile.new()
	cfg_n.load("user://save.cfg")
	check(int(cfg_n.get_value("progress", "unlocked_level", 0)) >= 2 and (cfg_n.get_value("progress", "stars", {}) as Dictionary).size() > 0, "progress is saved before Next")
	main.start_level(20)
	await wait_idle(board)
	main.time_left = 10.0
	main._on_board_cleared()
	await get_tree().process_frame
	main._find_button(main.modal_layer, "Next").pressed.emit()
	await get_tree().process_frame
	check(main.state == main.State.MENU and main.main_menu.visible and main.menu.current_tab == "home", "Next after level 20 opens the Main Menu")
	GameManager.shift_minutes = saved_shift
	print("== One-time rare item intros")
	GameManager.seen_rare_egg = false
	GameManager.seen_rare_bag = false
	GameManager.save_game()
	main.start_level(6)
	await get_tree().process_frame
	check(main.modal_layer.visible and _find_meta(main.modal_layer, "rare_intro") and _find_text(main.modal_layer, main.RARE_INTRO_TEXT) and _find_text(main.modal_layer, "Got It!"), "level 6: rare egg intro popup with the message and Got It!")
	var pic_ok := false
	for n in main.modal_layer.find_children("*", "TextureRect", true, false):
		if (n as TextureRect).texture == ItemCatalog.sprite_texture("rare_egg"):
			pic_ok = true
	check(pic_ok, "the intro shows rare_egg.png")
	var tl: float = main.time_left
	await get_tree().create_timer(0.5).timeout
	check(main.state == main.State.PAUSED and not board.input_enabled and is_equal_approx(main.time_left, tl), "the level waits while the intro is open")
	main._find_button(main.modal_layer, "Got It!").pressed.emit()
	await get_tree().create_timer(0.4).timeout
	check(main.state == main.State.PLAYING and board.input_enabled and not main.timer_running and is_equal_approx(main.time_left, main.time_limit), "after Got It! the clock still waits for the first tap")
	var cfg := ConfigFile.new()
	cfg.load("user://save.cfg")
	check(bool(cfg.get_value("intro", "seen_rare_egg", false)) and not bool(cfg.get_value("intro", "seen_rare_bag", true)), "seen_rare_egg is saved in user://save.cfg")
	main.start_level(12)
	await get_tree().process_frame
	check(not _find_meta(main.modal_layer, "rare_intro"), "the egg intro shows only once")
	main.start_level(16)
	await get_tree().process_frame
	check(_find_meta(main.modal_layer, "rare_intro") and _find_text(main.modal_layer, main.RARE_INTRO_TEXT), "level 16: Limited bag intro")
	main._close_rare_intro()
	check(GameManager.seen_rare_bag, "seen_rare_bag is set")
	print("== Supermarket music")
	var ms: AudioStream = load("res://audio/supermarket_bgm.mp3")
	check(ms is AudioStreamMP3 and (ms as AudioStreamMP3).loop and ms.get_length() > 10.0, "supermarket_bgm.mp3 loads and loops (%.0f s)" % (ms.get_length() if ms else 0.0))
	check(AudioManager.is_bgm_loaded() and AudioManager._music_player.bus == "Music", "it is the background music, on the Music bus")
	GameManager.music_on = true
	AudioManager.apply_music()
	var on := AudioManager._music_player.playing
	GameManager.music_on = false
	AudioManager.apply_music()
	check(on and not AudioManager._music_player.playing, "the Music toggle starts and stops it")
	print("== Cheats in levels 17 and 18, fridges in 10 / 12 / 14 / 15")
	var want := {17: ["paint_jar_red", "no_color_bag"], 18: ["orange_juice", "no_color_bag"]}
	for lv_n: int in want.keys():
		var lv: Dictionary = LevelData.get_level(lv_n)
		var cnt := {}
		for sh: Dictionary in lv["shelves"]:
			var all: Array = (sh["front"] as Array).duplicate()
			for layer: Array in sh["queue"]:
				all.append_array(layer)
			for raw in all:
				cnt[String(raw)] = int(cnt.get(String(raw), 0)) + 1
		var pair: Array = want[lv_n]
		check(int(cnt.get(pair[0], 0)) >= 3 and int(cnt.get(pair[1], 0)) >= 3 and not ItemCatalog.recipe(pair[0], pair[1]).is_empty() and LevelData.validate_level(lv, true).is_empty(),
			"level %d stocks 3+ %s and 3+ %s and validates" % [lv_n, pair[0], pair[1]])
	for fl: int in [10, 12, 14, 15]:
		var lvf: Dictionary = LevelData.get_level(fl)
		var fr := 0
		for sh2: Dictionary in lvf["shelves"]:
			if String(sh2.get("lock_type", "")) == "fridge":
				fr += 1
		check(fr == 2 and LevelData.validate_level(lvf, true).is_empty(), "level %d has a locked fridge and validates" % fl)
	print("== Drag a tool onto a cream bag (pointer path)")
	main.start_level(1)
	await wait_idle(board)
	var a: ShelfUnit = board.shelves[0]
	var b: ShelfUnit = board.shelves[1]
	a.front = ["orange_juice", "", ""]
	a.queue = []
	b.front = ["no_color_bag", "milk", ""]
	b.queue = []
	a.refresh()
	b.refresh()
	await get_tree().process_frame
	var jn: ItemNode = a.item_nodes[0]
	board._on_item_pressed(jn)
	board._start_drag()
	var drop := b.global_position + b.slot_rect(0).get_center()
	board._release(drop)
	await wait_idle(board)
	check(a.front[0] == "empty_juice" and b.front[0] == "fake_yellow_bag", "dropping orange juice on a cream bag pours it")
	board.randomize_limited = true


func _v9_tests(main: Control, board: BoardController) -> void:
	board.randomize_limited = false
	print("== Cheats: juice pour + paint on cream bag, Nice Trick")
	main.start_level(1)
	await wait_idle(board)
	var a: ShelfUnit = board.shelves[0]
	var b: ShelfUnit = board.shelves[1]
	var c: ShelfUnit = board.shelves[2]
	a.front = ["orange_juice", "paint_jar_red", ""]
	a.queue = []
	b.front = ["no_color_bag", "no_color_bag", "milk"]
	b.queue = []
	c.front = ["", "", ""]
	c.queue = []
	for sh in [a, b, c]:
		sh.refresh()
	check(board.paint_at(a, 0, b, 0) and a.front[0] == "empty_juice" and b.front[0] == "fake_yellow_bag", "juice poured on a cream bag -> empty_juice + fake_yellow_bag")
	await wait_idle(board)
	check(board.paint_at(a, 1, b, 1) and a.front[1] == "jar_empty" and b.front[1] == "fake_red_bag", "red paint on a cream bag -> jar_empty + fake_red_bag")
	await wait_idle(board)
	check(not board.paint_at(a, 0, b, 2), "an empty bottle can't pour")
	check(ItemCatalog.has_sprite("empty_juice") and LevelData._counts_work_after_paint({"empty_juice": 3}), "empty_juice is a normal matchable item")
	var coins0 := GameManager.coins
	var popped := [""]
	var hook := func(id: String, _p: Vector2) -> void: popped[0] = id
	board.trick_cleared.connect(hook)
	c.front = ["fake_yellow_bag", "fake_yellow_bag", "fake_yellow_bag"]
	c.refresh()
	board._resolve()
	await wait_idle(board)
	await get_tree().process_frame
	check(popped[0] == "fake_yellow_bag" and GameManager.coins == coins0 + 20, "3 fake bags -> Nice Trick! and +20 gold")
	var nice := false
	for ch in main.get_children():
		if ch is Label and String(ch.get_meta("pop_text", "")) == "Nice Trick!":
			nice = true
	check(nice, "the Nice Trick! pop-up shows")
	board.trick_cleared.disconnect(hook)
	print("== Rare items pay +50 gold")
	main.start_level(1)
	await wait_idle(board)
	coins0 = GameManager.coins
	board.shelves[2].front = ["rare_egg", "rare_egg", "rare_egg"]
	board.shelves[2].refresh()
	board._resolve()
	await wait_idle(board)
	check(board.rare_cleared_count == 1 and GameManager.coins == coins0 + 50, "matching 3 rare eggs gives +50 gold")
	print("== Back rows show the real item")
	main.start_level(8)
	await wait_idle(board)
	var previews := 0
	var ok_prev := true
	for sh in board.shelves:
		for pn in sh.preview_nodes:
			previews += 1
			var it := pn as ItemNode
			if it.mystery or not it.has_sprite() or not it.modulate.is_equal_approx(ItemNode.BACK_ROW_TINT):
				ok_prev = false
	check(previews > 0 and ok_prev, "every back-row item shows its sprite, darkened (%d)" % previews)
	print("== Timer starts on the first tap")
	main.start_level(4)
	await wait_idle(board)
	await get_tree().create_timer(0.6).timeout
	check(is_equal_approx(main.time_left, main.time_limit) and not main.timer_running, "the clock waits at full time until the first tap")
	board._on_shelf_pressed(board.shelves[0], Vector2.ZERO)
	await get_tree().create_timer(0.6).timeout
	check(main.timer_running and main.time_left < main.time_limit - 0.3, "the first tap starts the countdown")
	print("== Rack built bay by bay; fridge cells get no bay")
	main.start_level(10)
	await wait_idle(board)
	await get_tree().process_frame
	var fg: Dictionary = {}
	for g: Dictionary in board.lock_groups:
		if String(g["type"]) == "fridge":
			fg = g
	var gr := board.group_rect(fg)
	var overlap := false
	for br: Rect2 in board.bay_rects():
		var inter := br.intersection(gr)
		if inter.size.x > 2.0 and inter.size.y > board._row_h * 0.25:
			overlap = true
	check(not fg.is_empty() and not overlap, "no shelf_bay_single.png is drawn behind the fridge")
	check(board.bay_rects().size() == board.shelves.size() - 2 + board._empty_cells.size(), "every non-fridge cell draws its own bay (%d)" % board.bay_rects().size())
	var above_lip := false
	var fcell := board._cell_of((fg["members"] as Array)[0])
	if fcell.y > 0:
		above_lip = gr.position.y < board.cell_origin(fcell).y and board._lip_layer.z_index > (fg["overlay"] as Control).z_index
	check(fcell.y == 0 or above_lip, "the bay above the fridge overlaps the fridge's top edge")
	var gone := not ResourceLoader.exists("res://assets/ui/shelf_gondola.png")
	for f: String in ["res://scripts/board_controller.gd", "res://scripts/shelf_unit.gd", "res://scripts/main.gd"]:
		if FileAccess.get_file_as_string(f).contains("shelf_gondola"):
			gone = false
	check(gone, "shelf_gondola.png is gone and nothing references it")
	print("== Lives, fail penalty and the 900-gold continue")
	var saved_coins := GameManager.coins
	GameManager.reset_progress()
	GameManager.lives = 2
	GameManager.life_timer_start = GameManager.now() - GameManager.LIFE_REGEN_SECONDS * 2 - 30
	GameManager.save_game()
	GameManager.lives = 0
	GameManager.load_game()
	GameManager.regen_lives()
	check(GameManager.lives == 4 and GameManager.next_life_in() > 0 and GameManager.next_life_in() <= GameManager.LIFE_REGEN_SECONDS, "offline time regenerates +1 life per 15 min (%d, next in %ds)" % [GameManager.lives, GameManager.next_life_in()])
	var cfg := ConfigFile.new()
	check(cfg.load("user://save.cfg") == OK and int(cfg.get_value("lives", "lives", -1)) == 4, "lives are saved in user://save.cfg")
	GameManager.lives = 5
	GameManager.life_timer_start = 0
	GameManager.shift_minutes = 200
	GameManager.coins = 100
	main.start_level(1)
	await wait_idle(board)
	main.timer_running = true
	main.time_left = 0.05
	await get_tree().create_timer(0.3).timeout
	check(main.state == main.State.LOST and GameManager.lives == 4 and GameManager.shift_minutes == 0, "time up: -1 life and the Shift bar resets to 0")
	check(_find_text(main.modal_layer, "+30s Extra Time — 900 Gold"), "Fail popup offers +30s Extra Time for 900 gold")
	check(not main._continue_level() and main.state == main.State.LOST and GameManager.coins == 100, "Continue needs 900 gold")
	GameManager.coins = 1000
	check(main._continue_level(), "Continue with 900+ gold")
	check(main.state == main.State.PLAYING and is_equal_approx(main.time_left, 30.0) and GameManager.coins == 100 and GameManager.lives == 5 and GameManager.shift_minutes == 200, "Continue: -900 gold, +30 s, life and Shift bar kept")
	GameManager.lives = 0
	main.start_level(2)
	await get_tree().process_frame
	check(_find_text(main.modal_layer, "Out of Lives"), "0 lives: the level doesn't start")
	GameManager.lives = 5
	GameManager.coins = saved_coins
	GameManager.save_game()
	print("== Menu background")
	main.show_main_menu()
	await get_tree().process_frame
	var mt: Texture2D = main.menu.bg_tex
	check(mt != null and mt.get_image().has_mipmaps() and main.menu._bg.texture_filter == CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS, "main_menu_bg.png loads with mipmaps and the mipmap filter")
	check(main.menu._note_patch != null and main.menu._life_timer.position.y >= main.menu._lives_pill.position.y, "the baked 'Full' note is covered by the live lives timer")
	board.randomize_limited = true


## Plays solver moves until cond() is true (or the line runs out).
func _play_until(board: BoardController, cond: Callable) -> void:
	var res := BoardController.solve_state(board.get_state(), board.matches_total, 60000)
	for mv: Array in res["moves"]:
		if cond.call():
			return
		await flip_mismatches(board)
		var src: ShelfUnit = board.shelves[int(mv[2])]
		var dst: ShelfUnit = board.shelves[int(mv[4])]
		if int(mv[1]) == 1:
			board.paint_at(src, int(mv[3]), dst, int(mv[5]))
		else:
			board.try_move(src, int(mv[3]), dst, dst.front.find(""))
		await wait_idle(board)


func _total(board: BoardController) -> int:
	var n := 0
	for s in board.shelves:
		n += s.item_count()
	return n


func _counts(board: BoardController) -> Dictionary:
	var d := {}
	for sh in board.shelves:
		for id: String in sh.front:
			if id != "":
				d[id] = int(d.get(id, 0)) + 1
		for layer: Array in sh.queue:
			for raw: String in layer:
				if raw != "":
					var b := LevelData.strip_mystery(raw)
					d[b] = int(d.get(b, 0)) + 1
	return d


## The intro panel that is open now (not one being freed), or null.
func _open_intro(main: Control) -> Control:
	var live: Array = []
	for top in main.modal_layer.get_children():
		if top.is_queued_for_deletion():
			continue
		for p in top.find_children("*", "PanelContainer", true, false):
			if p.has_meta("vbox"):
				live.append(p)
	return live[0] if live.size() == 1 else null


func _intro_key(p: Control) -> String:
	if p == null:
		return ""
	for k: String in ["rare_intro", "mechanic_intro"]:
		for n in [p] + p.find_children("*", "", true, false):
			if n.has_meta(k):
				return String(n.get_meta(k))
	return ""


func _intro_items(p: Control) -> Array:
	var out: Array = []
	for t in p.find_children("*", "TextureRect", true, false):
		if t.has_meta("item"):
			out.append(String(t.get_meta("item")))
	return out


func _v17_tests(main: Control, board: BoardController) -> void:
	print("== v17: intro popups")
	_mark_intros_seen()
	# trigger levels, from the level data
	var first := {"bag_paint": 0, "bag_juice": 0, "limited_orange_bag": 0}
	for n: int in range(1, LevelData.count() + 1):
		GameManager.seen_bag_paint_intro = false
		GameManager.seen_bag_juice_intro = false
		GameManager.seen_rare_bag = false
		for k: String in main.level_intros(LevelData.get_level(n)):
			if first.has(k) and first[k] == 0:
				first[k] = n
	_mark_intros_seen()
	print("    first levels: ", first)
	check(first["limited_orange_bag"] == 16 and first["bag_paint"] == 17 and first["bag_juice"] == 18,
		"trigger levels: Limited Bag L16, red paint bag trick L17, orange juice bag trick L18")
	# L16: the Limited bag uses the same Rare Item card as the egg
	GameManager.seen_rare_egg = false
	main.start_level(6)
	await get_tree().process_frame
	var egg := _open_intro(main)
	var egg_layout: String = egg.get_meta("intro_layout", "") if egg else ""
	var egg_shape: Array = []
	if egg:
		for c in (egg.get_meta("vbox") as VBoxContainer).get_children():
			egg_shape.append(c.get_class())
	main._close_rare_intro()
	GameManager.seen_rare_bag = false
	main.start_level(16)
	await get_tree().process_frame
	var bag := _open_intro(main)
	var bag_shape: Array = []
	if bag:
		for c in (bag.get_meta("vbox") as VBoxContainer).get_children():
			bag_shape.append(c.get_class())
	var has_glow := bag != null and not bag.find_children("RareGlow", "", true, false).is_empty()
	var bag_pic := false
	if bag:
		for t in bag.find_children("*", "TextureRect", true, false):
			if (t as TextureRect).texture == ItemCatalog.sprite_texture(ItemCatalog.LIMITED):
				bag_pic = true
	check(bag != null and _intro_key(bag) == ItemCatalog.LIMITED and egg_layout == "rare_card" and bag.get_meta("intro_layout", "") == "rare_card" and egg_shape == bag_shape,
		"level 16: Limited Bag intro uses the same rare_card layout as the Rare Egg")
	check(bag != null and _find_text(bag, "Rare Item!") and _find_text(bag, "Limited Edition Bag") and _find_text(bag, main.RARE_INTRO_TEXT) and _find_text(bag, "Got It!") and has_glow and bag_pic,
		"level 16 card: Rare Item!, limited_orange_bag.png over the golden rays, Limited Edition Bag, +50 Gold caption, Got It!")
	check(main.RARE_INTRO_TEXT == "Match the rare items, get your bonus gold! (+50 Gold)", "rare caption text")
	main._close_rare_intro()
	check(GameManager.seen_rare_bag, "seen_rare_bag set after the L16 intro")
	# L17: red paint bag trick
	GameManager.seen_bag_paint_intro = false
	main.start_level(17)
	await get_tree().process_frame
	var p17 := _open_intro(main)
	var items17 := _intro_items(p17) if p17 else []
	var filters_ok := true
	if p17:
		for t in p17.find_children("*", "TextureRect", true, false):
			if t.has_meta("item") and ((t as TextureRect).texture_filter != CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS or (t as TextureRect).stretch_mode != TextureRect.STRETCH_KEEP_ASPECT_CENTERED):
				filters_ok = false
	check(p17 != null and _intro_key(p17) == "bag_paint" and _find_text(p17, "Sneaky Trick!") and _find_text(p17, main.BAG_PAINT_INTRO_TEXT) and _find_text(p17, "Got It!")
			and _find_text(p17, "+") and _find_text(p17, "="), "level 17: Sneaky Trick! red paint bag intro")
	check(items17 == ["paint_jar_red", "no_color_bag", "fake_red_bag", "jar_empty"], "formula: paint_jar_red + no_color_bag = fake_red_bag (+ small jar_empty note)")
	check(filters_ok, "formula PNGs: LINEAR_WITH_MIPMAPS + KEEP_ASPECT_CENTERED")
	check(main.state == main.State.PAUSED and not board.input_enabled, "level 17 waits while the trick intro is open")
	main._find_button(p17, "Got It!").pressed.emit()
	await get_tree().process_frame
	check(GameManager.seen_bag_paint_intro and main.state == main.State.PLAYING and not main.timer_running, "after Got It! the L17 clock waits for the first tap")
	# L18: rare egg + juice trick are queued, one card at a time
	GameManager.seen_rare_egg = false
	GameManager.seen_bag_juice_intro = false
	main.start_level(18)
	await get_tree().process_frame
	var q1 := _open_intro(main)
	var k1 := _intro_key(q1)
	var items18 := _intro_items(q1) if q1 else []
	check(q1 != null and k1 == "bag_juice" and main._intro_queue == ["rare_egg"] and main.state == main.State.PAUSED,
		"level 18: juice trick first, the Rare Egg waits in the queue (one modal at a time)")
	check(_find_text(q1, main.BAG_JUICE_INTRO_TEXT) and items18 == ["orange_juice", "no_color_bag", "fake_yellow_bag", "empty_juice"],
		"formula: orange_juice + no_color_bag = fake_yellow_bag (+ small empty_juice note)")
	main._find_button(q1, "Got It!").pressed.emit()
	await get_tree().process_frame
	var q2 := _open_intro(main)
	check(q2 != null and _intro_key(q2) == "rare_egg" and main.state == main.State.PAUSED and not board.input_enabled,
		"closing it opens the Rare Egg card; the level is still paused")
	main._find_button(q2, "Got It!").pressed.emit()
	await get_tree().process_frame
	check(_open_intro(main) == null and main.state == main.State.PLAYING and board.input_enabled and not main.timer_running,
		"queue done: level plays, clock waits for the first tap")
	var cfg := ConfigFile.new()
	cfg.load("user://save.cfg")
	check(bool(cfg.get_value("intro", "seen_rare_bag", false)) and bool(cfg.get_value("intro", "seen_bag_paint_intro", false)) and bool(cfg.get_value("intro", "seen_bag_juice_intro", false)),
		"seen_rare_bag / seen_bag_paint_intro / seen_bag_juice_intro saved in save.cfg [intro]")
	main.start_level(17)
	await get_tree().process_frame
	check(_open_intro(main) == null, "the trick intros show only once")
	# Reset Progress clears the flags (keep the rest of the run's state)
	var keep_unlocked := GameManager.unlocked_level
	var keep_coins := GameManager.coins
	var keep_stars: Dictionary = GameManager.stars.duplicate(true)
	var keep_best: Dictionary = GameManager.best_scores.duplicate(true)
	var keep_boosters: Dictionary = GameManager.boosters.duplicate(true)
	var keep_lives := GameManager.lives
	var keep_shift := GameManager.shift_minutes
	GameManager.reset_progress()
	cfg = ConfigFile.new()
	cfg.load("user://save.cfg")
	check(not GameManager.seen_rare_bag and not GameManager.seen_bag_paint_intro and not GameManager.seen_bag_juice_intro
			and not bool(cfg.get_value("intro", "seen_bag_paint_intro", true)) and not bool(cfg.get_value("intro", "seen_bag_juice_intro", true)) and not bool(cfg.get_value("intro", "seen_rare_bag", true)),
		"Reset Progress clears the intro flags in save.cfg")
	GameManager.unlocked_level = keep_unlocked
	GameManager.coins = keep_coins
	GameManager.stars = keep_stars
	GameManager.best_scores = keep_best
	GameManager.boosters = keep_boosters
	GameManager.lives = keep_lives
	GameManager.shift_minutes = keep_shift
	_mark_intros_seen()
	GameManager.save_game()
	main.show_main_menu("home")

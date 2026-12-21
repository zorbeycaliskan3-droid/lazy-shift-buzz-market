## Dev helper (not exported): renders the game and saves screenshots.
##   godot --path . res://tools/screenshot.tscn -- <level> <out_dir> [scenario]
## scenarios: start (default), intro, restart, locked, unlock, scan, broom, freeze, turtle_offer, pause, limited,
##   win, fail, rare (one-time rare item intro), menu_home / menu_map / menu_settings, shift*
extends Node

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var level := int(args[0]) if args.size() > 0 else 10
	var out := String(args[1]) if args.size() > 1 else "/tmp"
	var scenario := String(args[2]) if args.size() > 2 else "start"
	GameManager.sfx_on = false
	GameManager.music_on = false
	await get_tree().process_frame
	var main: Control = load("res://scenes/main.tscn").instantiate()
	get_tree().root.add_child(main)
	await _frames(5)
	var board: BoardController = main.board
	board.randomize_limited = false
	# "rare": show the one-time rare item intro; every other shot skips it
	GameManager.seen_rare_egg = scenario != "rare"
	GameManager.seen_rare_bag = scenario != "rare"
	# "intro": the one-time Paint Cheat / Tube Flip intro of the level
	GameManager.seen_paint_intro = scenario != "intro"
	GameManager.seen_tube_intro = scenario != "intro"
	GameManager.seen_bag_paint_intro = not scenario in ["intro", "trick"]   # "trick": only the Sneaky Trick intros
	GameManager.seen_bag_juice_intro = not scenario in ["intro", "trick"]
	GameManager.lives = GameManager.MAX_LIVES
	main.start_level(level)
	await _wait(1.0)
	match scenario:
		"unlock":
			# play solver moves until every lock group is open
			var res := BoardController.solve_state(board.get_state(), board.matches_total, 60000)
			for mv: Array in res["moves"]:
				var all_open := true
				for g: Dictionary in board.lock_groups:
					if not bool(g["open"]):
						all_open = false
				if all_open:
					break
				var src: ShelfUnit = board.shelves[int(mv[2])]
				var dst: ShelfUnit = board.shelves[int(mv[4])]
				if int(mv[1]) == 1:
					board.paint_at(src, int(mv[3]), dst, int(mv[5]))
				else:
					board.try_move(src, int(mv[3]), dst, dst.front.find(""))
				await _idle(board)
			await _wait(2.5)
		"restart":
			main.request_restart()
			await _wait(0.6)
		"locked":
			main._on_booster("broom")
			await _wait(0.4)
		"scan":
			main._on_booster("barcode_scanner")
			await _wait(0.4)
		"broom":
			main._on_booster("broom")
			await _wait(0.5)
		"freeze":
			main._on_booster("freeze")
			main.activate_turtle()
			await _wait(0.6)
		"turtle_offer", "booster_offer":
			GameManager.boosters["broom"] = 0
			GameManager.coins = 2400
			main._on_booster("broom")
			await _wait(0.6)
		"booster_offer_poor":
			GameManager.boosters["freeze"] = 0
			GameManager.coins = 120
			main._on_booster("freeze")
			main.buy_offer_booster()
			await _wait(0.6)
		"ad":
			GameManager.boosters["broom"] = 0
			main._on_booster("broom")
			main.start_booster_ad()
			await _wait(1.4)
		"menu_home", "menu_map", "menu_settings":
			# pretend progress (in memory only): levels before <level> done
			GameManager.unlocked_level = level
			for i in range(1, level):
				GameManager.stars[str(i)] = 1 + (i * 7) % 3
			GameManager.shift_minutes = 300
			main.show_main_menu(scenario.substr(5))
			await _wait(1.0)
		"shift", "shift_full", "shift_claimed":
			# Shift popup over the Home tab: 2h 30m, a full 8h shift, or just claimed
			GameManager.shift_minutes = 150 if scenario == "shift" else 500
			main.show_main_menu("home")
			await _wait(0.4)
			if scenario == "shift_claimed":
				main.show_shift_popup(GameManager.claim_shift_reward())
			else:
				main.show_shift_popup()
			await _wait(1.2)
		"sign":
			# no tip: the store sign over the zone picture
			main._set_tip("")
			await _wait(0.3)
		"pause":
			main.pause_game()
			await _wait(0.6)
		"win":
			main.time_left = 30.4
			main._on_board_cleared()
			await _wait(1.2)
		"fail":
			main._on_time_up()
			await _wait(1.0)
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/level%d_%s.png" % [out, level, scenario])
	print("saved")
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _idle(board: BoardController) -> void:
	await get_tree().process_frame
	while board.busy:
		await get_tree().process_frame

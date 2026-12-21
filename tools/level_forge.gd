## Offline level tool (not exported). Run:
##   godot --headless --path . res://tools/level_forge.tscn
## It takes the current LevelData.LEVELS and applies the latest pass (see _ready),
## placing items at random and keeping a placement only when validate_level() passes
## and the solver proves the level winnable. Prints the new LEVELS literal.
## (_cold_drinks and _add_limited are kept from earlier passes.)
extends Node

const SOLVE_BUDGET := 60000
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	# v13: halve every time limit, relabel difficulties (Hard 8/15, Super Hard 11/20,
	# Normal elsewhere) and rebuild 8, 11, 15 and 20 as tight "Sort Express" boards:
	# more kinds, deeper back rows, only 2 free front slots, no pairs in any front row.
	# Each candidate must pass validate_level() and the solver; the one a casual player
	# (takes any visible trio, otherwise a random / pair-building move) wins least is kept.
	# Earlier passes (v9-v11) are already in LevelData; the v11 pass is in git history /
	# /tmp/level_forge_v11.gd.
	rng.seed = 20261313
	var levels: Array = LevelData.LEVELS.duplicate(true)
	var args := OS.get_cmdline_user_args()
	var only := int(args[0]) if args.size() > 0 else 0
	var before := {}
	for n: int in [8, 11, 15, 20]:
		before[n] = _casual_rate(levels[n - 1], 120)
	var t := 0
	for lv: Dictionary in levels:
		var n := int(lv["id"])
		lv["difficulty"] = "Hard" if n in [8, 15] else ("Super Hard" if n in [11, 20] else "Normal")
	# goods stay inside each zone's pool (ItemCatalog.ZONE_POOLS) plus tubes and cheats
	if only == 0 or only == 8:
		levels[7] = _harden(levels[7], [_sk(2), _sk(2), _sk(1), _sk(2), _sk(1), _sk(1, 2)],
			{"lays": 6, "ruffles": 6, "choco": 6, "donut": 6, "soda_can": 6, "orange_juice": 6, "ball_tube": 3, "jar_empty": 3}, 2, 70.0)
	if only == 0 or only == 11:
		levels[10] = _harden(levels[10], [_sk(2), _sk(2), _sk(2), _sk(1), _sk(2), _sk(1), _sk(1, 3)],
			{"beer": 9, "red_soda_can": 9, "fish": 9, "soda_can": 9, "orange_juice": 9, "ball_tube": 6}, 1, 90.0)
	if only == 0 or only == 15:
		var old15: Array = levels[14]["shelves"]
		var f1: Dictionary = old15[4].duplicate(true)
		var f2: Dictionary = old15[5].duplicate(true)
		levels[14] = _harden(levels[14], [_sk(2), _sk(2), _sk(1), _sk(1), f1, f2, _sk(1), _sk(1), _sk(1, 2), _sk(1, 4)],
			{"beer": 12, "red_soda_can": 9, "fish": 9, "soda_can": 9, "orange_juice": 9, "ball_tube": 6}, 2, 80.0)
	if only == 0 or only == 20:
		levels[19] = _harden(levels[19], [_sk(2), _sk(1), _sk(1), _sk(2), _sk(1), _sk(1), _sk(1), _sk(1, 3), _sk(1, 5)],
			{"phone": 12, "watch": 9, "teapot": 12, "ball_tube": 6, "paint_jar_red": 3, "jar_empty": 3,
			"no_color_bag": 6, "fake_red_bag": 3, "orange_juice": 3}, 1, 100.0)
	for lv2: Dictionary in levels:
		lv2["time_limit"] = _half(int(lv2["time_limit"]))
		t += int(lv2["time_limit"])
	var ok := true
	for lv3: Dictionary in levels:
		var errs := LevelData.validate_level(lv3, true)
		for e in errs:
			ok = false
			printerr(e)
	for n2: int in [8, 11, 15, 20]:
		var res := _solves(levels[n2 - 1])
		levels[n2 - 1]["halved"] = true
		print("L%d casual win rate in time %.0f%% (old layout, new timer) -> %.0f%%, fastest of 300 careful runs %d moves, %d s" % [n2, 100.0 * float(before[n2]),
			100.0 * _casual_rate(levels[n2 - 1], 200), _fastest(levels[n2 - 1], 300), int(levels[n2 - 1]["time_limit"])])
		levels[n2 - 1].erase("halved")
	for lv4: Dictionary in levels:
		print("L%d %s %d s, fastest careful run %d moves" % [int(lv4["id"]), lv4["difficulty"], int(lv4["time_limit"]), _fastest(lv4, 150)])
	print("### LEVELS_BEGIN")
	print(_format(levels))
	print("### LEVELS_END")
	print("ALL OK" if ok else "ERRORS")
	get_tree().quit(0 if ok else 1)


## The level's v13 time limit (levels still hold the old one until the end of _ready).
func _half_of(level: Dictionary) -> float:
	return float(_half(int(level["time_limit"]))) if not level.has("halved") else float(level["time_limit"])


## Half of the old limit, rounded to the nearest 5 s (x.5 rounds up).
static func _half(sec: int) -> int:
	return int(floor(float(sec) / 10.0 + 0.5)) * 5


## Shelf skeleton: depth back layers, unlock_matches > 0 = shutter.
func _sk(depth: int, unlock: int = 0) -> Dictionary:
	var d := {"front": ["", "", ""], "queue": [], "unlock_matches": unlock, "depth": depth}
	if unlock > 0:
		d["lock_type"] = "shutter"
	return d


## Builds many random fillings of the skeleton with the given item totals (fridge rows
## keep their frozen goods) and keeps the solvable one with the lowest casual win rate.
func _harden(base: Dictionary, skel: Array, totals: Dictionary, empties: int, seconds: float) -> Dictionary:
	var started := Time.get_ticks_msec()
	var best: Dictionary = {}
	var best_rate := 2.0
	var tried := 0
	var solvable := 0
	while Time.get_ticks_msec() - started < int(seconds * 1000.0):
		tried += 1
		var lv := _fill_skeleton(base, skel, totals, empties)
		if lv.is_empty():
			continue
		if not LevelData.validate_level(lv, false).is_empty():
			continue
		var res := BoardController.solve_state(BoardController.state_from_level(lv), 0, 25000)
		if not bool(res["ok"]):
			continue
		solvable += 1
		var rate := _casual_rate(lv, 60)
		if rate < best_rate and _fastest(lv, 150) <= int(_half_of(lv) / CAREFUL_PACE):
			best_rate = rate
			best = lv
	print("L%d: %d tried, %d solvable, best casual rate %.0f%%" % [int(base["id"]), tried, solvable, best_rate * 100.0])
	if best.is_empty():
		printerr("L%d: no solvable candidate" % int(base["id"]))
		return base
	return best


func _fill_skeleton(base: Dictionary, skel: Array, totals: Dictionary, empties: int) -> Dictionary:
	var lv: Dictionary = base.duplicate(true)
	var shelves: Array = []
	var pool: Array = []
	var left := totals.duplicate()
	for sk: Dictionary in skel:
		var sh: Dictionary = sk.duplicate(true)
		if String(sh.get("lock_type", "")) == "fridge":
			for id: String in sh["front"]:
				if id != "":
					var k := ItemCatalog.base_id(id)
					left[k] = int(left.get(k, 0)) - 1
		shelves.append(sh)
	for k2: String in left.keys():
		for i in int(left[k2]):
			pool.append(k2)
	pool.shuffle()
	# slots
	var open_front: Array = []
	var other_front: Array = []
	var layers: Array = []
	for si in shelves.size():
		var sh2: Dictionary = shelves[si]
		if String(sh2.get("lock_type", "")) == "fridge":
			continue
		var open := int(sh2.get("unlock_matches", 0)) == 0
		for i2 in 3:
			(open_front if open else other_front).append([si, i2])
		var q: Array = []
		for d in int(sh2.get("depth", 0)):
			q.append(["", "", ""])
			layers.append([si, d])
		sh2["queue"] = q
		sh2.erase("depth")
	# empty front slots: at most one per open shelf
	open_front.shuffle()
	var used := {}
	var empty_set := {}
	for s in open_front:
		if empty_set.size() >= empties:
			break
		if used.has(s[0]):
			continue
		used[s[0]] = true
		empty_set[Vector2i(s[0], s[1])] = true
	var front_slots: Array = []
	for s2 in open_front + other_front:
		if not empty_set.has(Vector2i(s2[0], s2[1])):
			front_slots.append(s2)
	var n_queue := pool.size() - front_slots.size()
	if n_queue < layers.size() or n_queue > layers.size() * 3:
		return {}
	var q_slots: Array = []
	var extra: Array = []
	for L in layers:
		var picks := [0, 1, 2]
		picks.shuffle()
		q_slots.append([L[0], L[1], picks[0]])
		extra.append([L[0], L[1], picks[1]])
		extra.append([L[0], L[1], picks[2]])
	extra.shuffle()
	for e in range(n_queue - layers.size()):
		q_slots.append(extra[e])
	var k3 := 0
	for s3 in front_slots:
		shelves[s3[0]]["front"][s3[1]] = _dress(pool[k3])
		k3 += 1
	for s4 in q_slots:
		shelves[s4[0]]["queue"][s4[1]][s4[2]] = _dress(pool[k3])
		k3 += 1
	# tight rows: no two of a kind in any front row, and no back layer that would
	# arrive holding a pair of what its own front row shows
	for sh3: Dictionary in shelves:
		if String(sh3.get("lock_type", "")) == "fridge":
			continue
		var seen := {}
		for id2: String in sh3["front"]:
			if id2 == "":
				continue
			var key := ItemCatalog.solver_key(id2)
			if seen.has(key):
				return {}
			seen[key] = true
		for layer: Array in sh3["queue"]:
			var seen2 := {}
			for id3: String in layer:
				if id3 == "":
					continue
				var key2 := ItemCatalog.solver_key(id3)
				if seen2.has(key2):
					return {}
				seen2[key2] = true
	lv["shelves"] = shelves
	return lv


func _dress(id: String) -> String:
	if ItemCatalog.is_flippable(id) and rng.randf() < 0.5:
		return id + ":1"
	return id


## Share of games a casual player wins: takes any trio it can see, otherwise builds a
## pair 60% of the time and makes a random move the rest; gives up after 250 moves.
## Fewest moves over runs of a careful player (trio first, else a pair 90% of the time).
func _fastest(level: Dictionary, runs: int) -> int:
	var best := 9999
	for r in runs:
		var n := _playout(level, 0.9, best)
		if n >= 0:
			best = mini(best, n)
	return best


func _playout(level: Dictionary, pair_p: float, cap: int = 250) -> int:
	var st := BoardController.state_from_level(level)
	var m := BoardController._sim_settle(st, 0)
	var steps := 0
	while steps < mini(cap, 250):
		if BoardController._sim_won(st):
			return steps
		var moves := BoardController._sim_moves(st, m)
		if moves.is_empty():
			return -1
		var mv: Array = moves[0]
		if int(mv[0]) < 1000:
			var pairs: Array = moves.filter(func(x: Array) -> bool: return int(x[0]) >= 100 and int(x[0]) < 1000)
			if not pairs.is_empty() and rng.randf() < pair_p:
				mv = pairs[rng.randi() % pairs.size()]
			else:
				mv = moves[rng.randi() % moves.size()]
		var res := BoardController._sim_apply(st, m, mv)
		st = res[0]
		m = res[1]
		steps += 1
	return steps if BoardController._sim_won(st) else -1


## Seconds a player needs per move: casual pace and the careful pace used to check that
## a level is still winnable in time.
const CASUAL_PACE := 1.5
const CAREFUL_PACE := 1.25


func _casual_rate(level: Dictionary, runs: int) -> float:
	var cap := int(_half_of(level) / CASUAL_PACE)
	var wins := 0
	for r in runs:
		var st := BoardController.state_from_level(level)
		var m := BoardController._sim_settle(st, 0)
		var steps := 0
		while steps <= cap:
			if BoardController._sim_won(st):
				wins += 1
				break
			var moves := BoardController._sim_moves(st, m)
			if moves.is_empty():
				break
			var mv: Array = moves[0]
			if int(mv[0]) < 1000:
				var pairs: Array = moves.filter(func(x: Array) -> bool: return int(x[0]) >= 100 and int(x[0]) < 1000)
				if not pairs.is_empty() and rng.randf() < 0.6:
					mv = pairs[rng.randi() % pairs.size()]
				else:
					mv = moves[rng.randi() % moves.size()]
			var res := BoardController._sim_apply(st, m, mv)
			st = res[0]
			m = res[1]
			steps += 1
	return float(wins) / float(runs)


func _rename(level: Dictionary, m: Dictionary) -> Dictionary:
	var lv: Dictionary = level.duplicate(true)
	for sh: Dictionary in lv["shelves"]:
		var f: Array = sh["front"]
		for i in 3:
			f[i] = m.get(f[i], f[i])
		for layer: Array in sh["queue"]:
			for i2 in 3:
				layer[i2] = m.get(layer[i2], layer[i2])
	return lv


## Turns n of the copies of `from` into `to` (random picks), keeping a solvable layout.
func _split(level: Dictionary, from: String, to: String, n: int) -> Dictionary:
	var spots: Array = []
	var shelves: Array = level["shelves"]
	for si in shelves.size():
		var sh: Dictionary = shelves[si]
		for i in 3:
			if sh["front"][i] == from:
				spots.append([si, -1, i])
		for li in (sh["queue"] as Array).size():
			for i2 in 3:
				if sh["queue"][li][i2] == from:
					spots.append([si, li, i2])
	for attempt in 300:
		spots.shuffle()
		var lv: Dictionary = level.duplicate(true)
		var sv: Array = lv["shelves"]
		for k in n:
			var sp: Array = spots[k]
			if int(sp[1]) < 0:
				sv[int(sp[0])]["front"][int(sp[2])] = to
			else:
				sv[int(sp[0])]["queue"][int(sp[1])][int(sp[2])] = to
		if not LevelData.validate_level(lv, false).is_empty():
			continue
		if bool(_solves(lv)["ok"]):
			print("level %d: split %s -> %s after %d tries" % [int(level["id"]), from, to, attempt + 1])
			return lv
	printerr("level %d: no solvable split" % int(level["id"]))
	return level


func _solves(level: Dictionary) -> Dictionary:
	return BoardController.solve_state(BoardController.state_from_level(level), 0, SOLVE_BUDGET)


# ------------------------------------------------------------------ level 10

func _cold_drinks() -> Dictionary:
	# slot template: [front filled, [layer fills]]
	var tmpl := [[2, [2]], [2, [2]], [3, [2]], [2, [3]], [3, [2]], [3, [1]]]
	var pool: Array = []
	for k: Array in [["soda_can", 4], ["milk", 5], ["donut", 6], ["cheese", 3], ["carrot", 3], ["orange_juice", 3]]:
		for n in int(k[1]):
			pool.append(String(k[0]))
	# keep the solvable layout the solver cracks fastest, so in-game hints and the
	# random placement of the visible bag stay snappy on single-threaded Web builds
	var best: Dictionary = {}
	var best_nodes := 1 << 30
	var found := 0
	for attempt in 400:
		var p := pool.duplicate()
		p.shuffle()
		var shelves: Array = []
		var bag_front := rng.randi_range(0, 3)
		var bag_backs: Array = [0, 1, 2, 3, 4, 5]
		bag_backs.shuffle()
		bag_backs = bag_backs.slice(0, 2)
		for si in tmpl.size():
			var t: Array = tmpl[si]
			var front := _fill(t[0], p, ItemCatalog.LIMITED if si == bag_front else "")
			var queue: Array = []
			for li in (t[1] as Array).size():
				var is_last: bool = li == (t[1] as Array).size() - 1
				queue.append(_fill(int(t[1][li]), p, ItemCatalog.LIMITED if (is_last and bag_backs.has(si)) else ""))
			var sh := {"front": front, "queue": queue, "unlock_matches": 0}
			if si >= 4:
				sh["unlock_matches"] = 1
				sh["lock_type"] = "shutter"
				sh["group"] = "shutter"
			shelves.append(sh)
		shelves.append({"front": ["soda_can", "soda_can", ""], "queue": [], "unlock_matches": 2, "lock_type": "fridge", "group": "fridge", "handle_side": "left"})
		shelves.append({"front": ["", "milk", ""], "queue": [], "unlock_matches": 2, "lock_type": "fridge", "group": "fridge", "handle_side": "left"})
		var lv := {"id": 10, "name": "Cold Drinks", "difficulty": "Hard", "time_limit": 150,
			"tutorial": "Fridge goods are frozen in place. Bring matching items to them!", "shelves": shelves}
		if not LevelData.validate_level(lv, false).is_empty():
			continue
		var r := _solves(lv)
		if bool(r["ok"]):
			found += 1
			if int(r["nodes"]) < best_nodes:
				best_nodes = int(r["nodes"])
				best = lv
			if found >= 12:
				break
	print("level 10: %d solvable layouts tried, best nodes %d" % [found, best_nodes])
	return best


## Fills n of 3 slots (random positions) from the pool; `forced` (if set) takes one slot.
func _fill(n: int, pool: Array, forced: String) -> Array:
	var slots := [0, 1, 2]
	slots.shuffle()
	var out := ["", "", ""]
	for k in n:
		if k == 0 and forced != "":
			out[slots[k]] = forced
		else:
			out[slots[k]] = pool.pop_back()
	return out


# ------------------------------------------------------------------ fridges

func _add_fridge(level: Dictionary, at: int, rows: Array, unlock: int, handle: String) -> Dictionary:
	var extra: Array = []
	var counts := {}
	for row: Array in rows:
		for id: String in row:
			if id != "":
				counts[id] = int(counts.get(id, 0)) + 1
	for id2: String in counts.keys():
		for n in (3 - int(counts[id2]) % 3) % 3:
			extra.append(id2)
	var best: Dictionary = {}
	var best_nodes := -1
	var found := 0
	for attempt in 300:
		var lv: Dictionary = level.duplicate(true)
		var shelves: Array = lv["shelves"]
		# compensating goods go into empty back-layer slots (or a new back layer) of open shelves
		var spots: Array = []
		for si in shelves.size():
			var sh: Dictionary = shelves[si]
			if int(sh.get("unlock_matches", 0)) > 0:
				continue
			var q: Array = sh["queue"]
			for li in q.size():
				for i in 3:
					if String(q[li][i]) == "":
						spots.append([si, li, i])
		spots.shuffle()
		if spots.size() < extra.size():
			break
		for k in extra.size():
			var sp: Array = spots[k]
			shelves[int(sp[0])]["queue"][int(sp[1])][int(sp[2])] = extra[k]
		var f1 := {"front": (rows[0] as Array).duplicate(), "queue": [], "unlock_matches": unlock, "lock_type": "fridge", "group": "fridge", "handle_side": handle}
		var f2 := {"front": (rows[1] as Array).duplicate(), "queue": [], "unlock_matches": unlock, "lock_type": "fridge", "group": "fridge", "handle_side": handle}
		shelves.insert(at, f2)
		shelves.insert(at, f1)
		if not LevelData.validate_level(lv, false).is_empty():
			for e in LevelData.validate_level(lv, false):
				printerr("  fridge candidate: ", e)
			continue
		var r := _solves(lv)
		if bool(r["ok"]):
			found += 1
			if int(r["nodes"]) > best_nodes:
				best_nodes = int(r["nodes"])
				best = lv
			if found >= 5:
				break
	print("level %d fridge: %d solvable, best nodes %d" % [int(level["id"]), found, best_nodes])
	return best if not best.is_empty() else level


# ------------------------------------------------------------------ limited bags

func _add_limited(level: Dictionary) -> Dictionary:
	var shelves: Array = level["shelves"]
	var fronts: Array = []
	for si in shelves.size():
		var sh: Dictionary = shelves[si]
		if int(sh.get("unlock_matches", 0)) == 0 and String(sh.get("lock_type", "")) != "fridge":
			for i in 3:
				if String(sh["front"][i]) == "":
					fronts.append([si, i])
	var backs: Array = []   # [shelf, slot or -1 = new layer]
	for si in shelves.size():
		var sh2: Dictionary = shelves[si]
		var q: Array = sh2["queue"]
		if q.is_empty():
			continue
		var last: Array = q[q.size() - 1]
		for i in 3:
			if String(last[i]) == "":
				backs.append([si, i])
		backs.append([si, -1])
	var best: Dictionary = {}
	var best_score := -1
	var found := 0
	for attempt in 250:
		var f: Array = fronts[rng.randi_range(0, fronts.size() - 1)]
		var b1: Array = backs[rng.randi_range(0, backs.size() - 1)]
		var b2: Array = backs[rng.randi_range(0, backs.size() - 1)]
		if int(b1[0]) == int(b2[0]):
			continue
		var lv: Dictionary = level.duplicate(true)
		var sv: Array = lv["shelves"]
		sv[int(f[0])]["front"][int(f[1])] = ItemCatalog.LIMITED
		for b: Array in [b1, b2]:
			var q2: Array = sv[int(b[0])]["queue"]
			if int(b[1]) < 0:
				var layer := ["", "", ""]
				layer[rng.randi_range(0, 2)] = ItemCatalog.LIMITED
				q2.append(layer)
			else:
				q2[q2.size() - 1][int(b[1])] = ItemCatalog.LIMITED
		if not LevelData.validate_level(lv, false).is_empty():
			continue
		var r := _solves(lv)
		if not bool(r["ok"]):
			continue
		found += 1
		# prefer bags buried deep (more layers in front of them), then harder solves
		var depth := 0
		for b3: Array in [b1, b2]:
			depth += (sv[int(b3[0])]["queue"] as Array).size()
		var score := depth * 100000 + mini(int(r["nodes"]), 99999)
		if score > best_score:
			best_score = score
			best = lv
		if found >= 6:
			break
	print("level %d limited: %d solvable placements, best score %d" % [int(level["id"]), found, best_score])
	return best if not best.is_empty() else level


# ------------------------------------------------------------------ output

func _format(levels: Array) -> String:
	var out := "const LEVELS: Array = [\n"
	for lv: Dictionary in levels:
		out += "\t{\n"
		var head := "\t\t\"id\": %d, \"name\": %s, \"difficulty\": %s, \"time_limit\": %d," % [int(lv["id"]), _q(lv["name"]), _q(lv["difficulty"]), int(lv["time_limit"])]
		out += head + "\n"
		if lv.has("tutorial"):
			out += "\t\t\"tutorial\": %s,\n" % _q(lv["tutorial"])
		out += "\t\t\"shelves\": [\n"
		for sh: Dictionary in lv["shelves"]:
			var q := PackedStringArray()
			for layer: Array in sh["queue"]:
				q.append(_arr(layer))
			var line := "\t\t\t{\"front\": %s, \"queue\": [%s], \"unlock_matches\": %d" % [_arr(sh["front"]), ", ".join(q), int(sh.get("unlock_matches", 0))]
			for key in ["lock_type", "group", "handle_side"]:
				if sh.has(key):
					line += ", \"%s\": %s" % [key, _q(sh[key])]
			out += line + "},\n"
		out += "\t\t],\n\t},\n"
	out += "]\n"
	return out


func _arr(a: Array) -> String:
	var parts := PackedStringArray()
	for x in a:
		parts.append(_q(x))
	return "[" + ", ".join(parts) + "]"


func _q(v) -> String:
	return "\"%s\"" % String(v).c_escape()

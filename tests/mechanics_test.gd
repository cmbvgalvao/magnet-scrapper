extends SceneTree
## Headless checks for repel, heavy scrap, the bank combo and power-ups. Run: <godot> --headless --path . --script res://tests/mechanics_test.gd
## Polarity flip (repel), heavy scrap + bank combo, power-ups (shield, wide magnet, pulse).

const DT: float = 1.0 / 60.0

var fails: int = 0


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func quiet() -> Game:
	var g := Game.new(7)
	g.auto_spawn = false
	g.clear_field()
	return g


## Steps n frames; returns every event seen.
func run(g: Game, n: int, move: Vector2 = Vector2.ZERO, magnet: bool = false, repel: bool = false) -> Array[String]:
	var seen: Array[String] = []
	for i in n:
		g.step(DT, move, magnet, repel)
		seen.append_array(g.events)
	return seen


func _initialize() -> void:
	test_repel()
	test_heavy()
	test_combo()
	test_powerups()
	test_field()
	print("mechanics_test: %d failed" % fails)
	quit(1 if fails > 0 else 0)


func test_repel() -> void:
	var g := quiet()
	var s0 := g.player + Vector2(100, 0)
	g.add_scrap(s0)
	run(g, 30, Vector2.ZERO, false, true)
	check(g.scrap.size() == 1 and g.scrap[0].distance_to(g.player) >= Game.MAGNET_R - 1.0,
		"repel pushes scrap in range away (%.0f px)" % g.scrap[0].distance_to(g.player))
	g = quiet()
	g.add_scrap(g.player + Vector2(Game.MAGNET_R + 40, 0))
	run(g, 30, Vector2.ZERO, false, true)
	check(is_equal_approx(g.scrap[0].distance_to(g.player), Game.MAGNET_R + 40), "repel leaves scrap out of range alone")
	g = quiet()
	g.add_scrap(g.player + Vector2(100, 0))
	run(g, 30, Vector2.ZERO, true, true)
	check(g.scrap[0].distance_to(g.player) > 100.0, "repel wins when both keys are held")
	g = quiet()
	g.add_mine(g.player + Vector2(150, 0), Vector2(-Game.MINE_DRIFT, 0))  # drifting straight at you
	var seen := run(g, 90, Vector2.ZERO, false, true)
	check(not ("boom" in seen) and g.mines[0].pos.distance_to(g.player) > 150.0, "repel turns an incoming mine away")
	check(g.mines[0].vel.length() <= Game.MINE_MAX + 0.01, "a repelled mine stays under the speed cap")
	g = quiet()
	g.add_scrap(Vector2(Game.ARENA.x - 30, 360))
	g.player = Vector2(Game.ARENA.x - 60, 360)
	run(g, 60, Vector2.ZERO, false, true)
	check(g.scrap[0].x <= Game.ARENA.x - Game.SCRAP_R, "repelled scrap stays inside the arena")


func test_heavy() -> void:
	var g := quiet()
	g.add_heavy(g.player + Vector2(100, 0))
	g.add_scrap(g.player + Vector2(0, 100))
	run(g, 10, Vector2.ZERO, true)
	var hd := g.heavy[0].distance_to(g.player)
	var sd := g.scrap[0].distance_to(g.player)
	check(hd > sd, "heavy scrap is pulled slower than normal scrap (%.0f vs %.0f px)" % [hd, sd])
	var seen := run(g, 120, Vector2.ZERO, true)
	check(g.heavy.is_empty() and "pickup" in seen, "heavy scrap is picked up")
	check(g.carried == 1 + Game.HEAVY_VALUE, "heavy scrap carries %d (carrying %d)" % [Game.HEAVY_VALUE, g.carried])
	var slow := quiet()
	slow.carried = Game.HEAVY_VALUE
	var light := quiet()
	light.carried = 1
	check(slow.speed() < light.speed(), "carrying heavy scrap slows you more")
	g.player = Game.PAD
	g.step(DT)
	check(g.score == 1 + Game.HEAVY_VALUE, "banking heavy scrap scores its value")


func test_combo() -> void:
	var g := quiet()
	g.carried = 2
	g.player = Game.PAD
	g.step(DT)
	check(g.score == 2 and g.combo == 1, "first bank: x1 (score %d, combo %d)" % [g.score, g.combo])
	g.carried = 2
	g.step(DT)
	check(g.score == 2 + 4 and g.combo == 2, "a second bank inside the window: x2 (score %d)" % g.score)
	g.carried = 2
	g.step(DT)
	g.carried = 2
	g.step(DT)
	check(g.combo == Game.COMBO_MAX, "combo caps at x%d" % Game.COMBO_MAX)
	check(g.score == 2 + 4 + 6 + 2 * Game.COMBO_MAX, "capped bank pays x%d (score %d)" % [Game.COMBO_MAX, g.score])
	g = quiet()
	g.carried = 1
	g.player = Game.PAD
	g.step(DT)
	g.player = Game.PLAYER_START
	run(g, int((Game.COMBO_WINDOW + 0.2) / DT))
	check(g.combo == 0, "the combo runs out after %.0f s" % Game.COMBO_WINDOW)
	g.carried = 1
	g.player = Game.PAD
	g.step(DT)
	check(g.combo == 1 and g.score == 2, "a late bank starts over at x1")
	g = quiet()
	g.carried = 1
	g.player = Game.PAD
	g.step(DT)
	g.player = Game.PLAYER_START
	g.add_mine(g.player, Vector2.ZERO)
	var seen := run(g, 2)
	check("boom" in seen and g.combo == 0, "a mine hit resets the combo")
	g = quiet()
	g.carried = 1
	g.player = Game.PAD
	g.step(DT)
	g.carried = 1
	g.step(DT)
	check("combo" in g.events, "a combo bank sends a 'combo' event")


func test_powerups() -> void:
	# Shield: the next hit costs nothing.
	var g := quiet()
	g.add_power(g.player + Vector2(30, 0), "shield")
	var seen := run(g, 2)
	check(g.shield and g.power_kind == "" and "power_shield" in seen, "touching a shield power-up arms the shield")
	g.carried = 3
	g.add_mine(g.player, Vector2.ZERO)
	seen = run(g, 2)
	check(g.hull == Game.START_HULL and g.carried == 3 and not g.shield, "the shield blocks one hit (hull %d, carrying %d)" % [g.hull, g.carried])
	check("shield" in seen and not ("boom" in seen) and g.mines.is_empty(), "a blocked hit sends 'shield' and removes the mine")
	g.safe_left = 0.0
	g.add_mine(g.player, Vector2.ZERO)
	run(g, 2)
	check(g.hull == Game.START_HULL - 1, "the next hit after that costs hull again")

	# Wide magnet: bigger scrap radius for a while; mine reach unchanged.
	g = quiet()
	g.add_power(g.player + Vector2(30, 0), "wide")
	run(g, 2)
	check(g.magnet_r() > Game.MAGNET_R and g.wide_left > 0.0, "wide power-up grows the magnet (%.0f px)" % g.magnet_r())
	var far := g.player + Vector2(Game.MAGNET_R + 40, 0)
	g.add_scrap(far)
	run(g, 5, Vector2.ZERO, true)
	check(g.scrap[0].distance_to(g.player) < Game.MAGNET_R + 40, "wide magnet pulls scrap beyond the normal radius")
	check(g.mine_pull_r() == Game.MINE_PULL_R, "wide magnet doesn't reach mines farther")
	run(g, int(Game.WIDE_TIME / DT) + 5)
	check(g.magnet_r() == Game.MAGNET_R, "wide magnet wears off after %.0f s" % Game.WIDE_TIME)

	# Pulse: blasts nearby mines away at once.
	g = quiet()
	g.add_mine(g.player + Vector2(120, 0), Vector2(-Game.MINE_DRIFT, 0))
	var drift := Game.MINE_DRIFT * Spawner.drift_scale(0.0)
	g.add_mine(g.player + Vector2(Game.PULSE_R + 100, 0), Vector2(0, drift))
	g.add_power(g.player + Vector2(0, 30), "pulse")
	seen = run(g, 2)
	check("power_pulse" in seen and g.mines[0].vel.x > Game.MINE_DRIFT, "pulse throws a near mine away")
	check(is_equal_approx(g.mines[1].vel.y, drift), "pulse leaves far mines alone")

	# Field rules.
	g = quiet()
	g.add_power(g.player + Vector2(300, 0), "wide")
	run(g, int((Game.POWER_LIFE + 0.2) / DT))
	check(g.power_kind == "", "an untouched power-up fades after %.0f s" % Game.POWER_LIFE)
	g = Game.new(11)
	check(g.power_kind == "", "no power-up at the start of a run")
	var spawned := false
	for i in int((Game.POWER_EVERY + 1.0) / DT):
		g.step(DT)
		if g.power_kind != "":
			spawned = true
			break
	check(spawned and g.power_kind in Game.POWER_KINDS, "a power-up appears within %.0f s" % (Game.POWER_EVERY + 1.0))


func test_field() -> void:
	var g := Game.new(3)
	check(g.heavy.size() == Game.HEAVY_COUNT, "a run starts with %d heavy scrap" % Game.HEAVY_COUNT)
	var a := Game.new(42)
	var b := Game.new(42)
	var same := true
	for i in 600:
		a.step(DT, Vector2(1, 0.3), true)
		b.step(DT, Vector2(1, 0.3), true)
	same = a.player == b.player and a.score == b.score and a.power_kind == b.power_kind and a.heavy == b.heavy
	check(same, "the same seed gives the same run with heavy scrap and power-ups")
	g.carried = 2
	g.shield = true
	g.combo = 2
	g.reset(3)
	check(not g.shield and g.combo == 0 and g.wide_left == 0.0 and g.power_kind == "", "reset clears power-ups and combo")

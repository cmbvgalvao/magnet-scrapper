extends SceneTree
## Headless checks. Run: <godot> --headless --path . --script res://tests/selftest.gd
## Each check builds its own Game with auto_spawn off and places scrap/mines by hand,
## so results don't depend on the random field.

const DT: float = 1.0 / 60.0

var fails: int = 0


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


## A quiet game: empty field, no respawns, player in the middle.
func quiet() -> Game:
	var g := Game.new(1)
	g.auto_spawn = false
	g.clear_field()
	g.player = Vector2(640, 360)
	return g


func run(g: Game, seconds: float, move: Vector2 = Vector2.ZERO, magnet: bool = false) -> void:
	for i in int(round(seconds / DT)):
		g.step(DT, move, magnet)


func _initialize() -> void:
	test_timer_and_hull()
	test_movement()
	test_pull()
	test_bank()
	test_mines()
	test_restart_and_seed()
	test_full_run()
	test_main_scene()
	print("selftest: %d failed" % fails)
	quit(1 if fails > 0 else 0)


func test_timer_and_hull() -> void:
	var g := quiet()
	check(g.time_left == Game.RUN_TIME and g.hull == Game.START_HULL, "new run starts full")
	run(g, 45.0)
	check(not g.over and absf(g.time_left - 45.0) < 0.05, "half-way: run still going")
	run(g, 46.0)
	check(g.over and g.time_left == 0.0, "timer end ends the run")
	var h := quiet()
	h.hull = 0
	h.step(DT)
	check(h.over, "hull 0 ends the run")
	var p := h.player
	h.step(DT, Vector2.RIGHT, true)
	check(h.player == p, "after the end, input does nothing")


func test_movement() -> void:
	var g := quiet()
	run(g, 1.0, Vector2.RIGHT)
	check(absf(g.player.x - (640.0 + Game.PLAYER_SPEED)) < 1.0 and g.player.y == 360.0, "moves right at PLAYER_SPEED")
	run(g, 10.0, Vector2(1, -1))
	check(g.player.x <= Game.ARENA.x - Game.PLAYER_R + 0.01 and g.player.y >= Game.PLAYER_R - 0.01, "stays inside the arena")


func test_pull() -> void:
	var g := quiet()
	var near := g.player + Vector2(Game.MAGNET_R - 20.0, 0)
	var far := g.player + Vector2(0, Game.MAGNET_R + 60.0)
	g.add_scrap(near)
	g.add_scrap(far)
	run(g, 1.0)
	check(g.scrap.size() == 2 and g.scrap[0] == near, "magnet off: scrap stays put")
	var picked := false
	for i in 60 * 2:
		g.step(DT, Vector2.ZERO, true)
		if "pickup" in g.events:
			picked = true
	check(picked and g.carried == 1 and g.scrap.size() == 1, "magnet on: near scrap pulled in and carried")
	check(g.scrap[0] == far, "magnet on: scrap outside the radius stays put")


func test_bank() -> void:
	var g := quiet()
	g.carried = 3
	g.player = Game.PAD + Vector2(Game.PAD_R + 200.0, 0)
	run(g, 0.2)
	check(g.score == 0 and g.carried == 3, "off the pad: nothing banked")
	var banked := false
	for i in 60 * 3:
		g.step(DT, Vector2.LEFT, false)
		if "bank" in g.events:
			banked = true
	check(banked and g.score == 3 and g.carried == 0, "drive onto the pad: carried scrap banked")
	run(g, 0.5)
	check(g.score == 3, "banking twice adds nothing")


func test_mines() -> void:
	# Drift and bounce, magnet off.
	var g := quiet()
	g.add_mine(Vector2(30, 100), Vector2(-50, 0))
	run(g, 1.0)
	check(g.mines.size() == 1 and g.mines[0].vel.x > 0.0, "mine drifts and bounces off the wall")
	# Magnet pulls a mine in; the hit costs carried scrap and 1 hull.
	var m := quiet()
	m.carried = 4
	m.add_mine(m.player + Vector2(Game.MAGNET_R - 10.0, 0), Vector2.ZERO)
	run(m, 1.0)
	check(m.hull == Game.START_HULL and m.mines.size() == 1, "magnet off: still mine is no threat")
	var boom := false
	for i in 60 * 4:
		m.step(DT, Vector2.ZERO, true)
		if "boom" in m.events:
			boom = true
	check(boom and m.hull == Game.START_HULL - 1, "magnet pulls the mine in: hit costs 1 hull")
	check(m.carried == 0 and m.mines.is_empty(), "hit loses carried scrap and removes the mine")
	# Safe time: a second mine right after a hit does nothing until it runs out.
	var s := quiet()
	s.add_mine(s.player, Vector2.ZERO)
	s.step(DT)
	s.add_mine(s.player, Vector2.ZERO)
	run(s, Game.SAFE_TIME * 0.5)
	check(s.hull == Game.START_HULL - 1 and s.mines.size() == 1, "safe time after a hit: no second hit")
	run(s, Game.SAFE_TIME)
	check(s.hull == Game.START_HULL - 2, "after the safe time, mines hurt again")
	var p := quiet()
	p.add_mine(p.player, Vector2.ZERO)
	p.step(DT)
	p.add_mine(p.player + Vector2(Game.MAGNET_R - 10.0, 0), Vector2.ZERO)
	run(p, Game.SAFE_TIME * 0.5, Vector2.ZERO, true)
	check(p.mines[0].vel == Vector2.ZERO, "safe time: the magnet doesn't pull mines")
	# Three hits end the run.
	var k := quiet()
	for i in 3:
		k.add_mine(k.player, Vector2.ZERO)
		k.step(DT)
		run(k, Game.SAFE_TIME + 0.1)
	check(k.hull == 0 and k.over, "three mine hits end the run")
	# A mine that hit you comes back after a delay, not at once.
	var r := Game.new(2)
	r.player = Vector2(640, 360)
	r.mines.clear()
	for i in Spawner.mine_count(0.0) - 1:
		r.add_mine(Vector2(60 + 40 * i, 60), Vector2.ZERO)
	r.add_mine(r.player, Vector2.ZERO)
	r.step(DT)
	check(r.mines.size() == Spawner.mine_count(0.0) - 1, "hit mine is gone (auto spawn on)")
	run(r, Game.MINE_RESPAWN * 0.5)
	check(r.mines.size() == Spawner.mine_count(0.0) - 1, "no respawn before MINE_RESPAWN")
	run(r, Game.MINE_RESPAWN * 0.6)
	check(r.mines.size() == Spawner.mine_count(0.0), "mine respawns after MINE_RESPAWN")


func test_restart_and_seed() -> void:
	var a := Game.new(7)
	var b := Game.new(7)
	check(a.scrap.size() == Game.SCRAP_COUNT and a.mines.size() == Spawner.mine_count(0.0), "new run fills the field")
	check(a.scrap == b.scrap and a.mines[0].pos == b.mines[0].pos, "same seed, same field")
	run(a, 5.0, Vector2.UP, true)
	a.score = 9
	a.reset(7)
	check(a.score == 0 and a.time_left == Game.RUN_TIME and not a.over and a.scrap == b.scrap, "reset gives a fresh run")


## A scripted bot plays a whole run with respawns on: no errors, the run ends.
func test_full_run() -> void:
	var g := Game.new(3)
	var steps := 0
	while not g.over and steps < 60 * 120:
		var target: Vector2 = Game.PAD if g.carried >= 5 else (g.scrap[0] if not g.scrap.is_empty() else Game.PAD)
		var dir := target - g.player
		g.step(DT, dir.normalized() if dir.length() > 4.0 else Vector2.ZERO, g.carried < 5)
		steps += 1
	check(g.over, "bot run ends (score %d, hull %d, %.1f s left)" % [g.score, g.hull, g.time_left])
	check(g.scrap.size() == Game.SCRAP_COUNT, "scrap respawns to keep the field full")


func test_main_scene() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	check(scene != null and scene.can_instantiate(), "main scene loads")
	var node: Node = scene.instantiate()
	root.add_child(node)
	node.start_run()   # the scene opens on the title screen
	for i in 10:
		node._process(DT)
	check(node.game is Game and absf(node.game.time_left - (Game.RUN_TIME - 10 * DT)) < 0.01, "main scene steps the game")
	node.queue_free()

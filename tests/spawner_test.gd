extends SceneTree
## Difficulty ramp checks. Run: <godot> --headless --path . --script res://tests/spawner_test.gd
## Unit checks on Spawner.mine_count / drift_scale, then a Game with auto spawn on.

const DT: float = 1.0 / 60.0
const EPS: float = 0.001

var fails: int = 0


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	test_values()
	test_never_down()
	test_field_holds_count()
	test_speeds()
	print("spawner_test: %d failed" % fails)
	quit(1 if fails > 0 else 0)


func test_values() -> void:
	var times := Spawner.STEP_TIMES
	check(Spawner.MAX_MINES == Spawner.START_MINES + times.size(), "MAX_MINES matches STEP_TIMES (%d)" % Spawner.MAX_MINES)
	check(Spawner.mine_count(0.0) == Spawner.START_MINES, "start: %d mines" % Spawner.START_MINES)
	check(Spawner.START_MINES < Game.MINE_COUNT, "start is gentler than the old fixed count")
	check(is_equal_approx(Spawner.drift_scale(0.0), Spawner.DRIFT_START), "start: drift scale %.2f" % Spawner.DRIFT_START)
	check(Spawner.DRIFT_START < 1.0, "start drifts slower than before")
	# Each step: one more mine exactly at its step time, not a moment before.
	var ok := true
	var last := 0.0
	for k in range(1, times.size() + 1):
		var t: float = times[k - 1]
		if t <= last:
			ok = false
			print("  step %d at %.1f s is not after the one before" % [k, t])
		last = t
		if Spawner.mine_count(t - 0.01) != Spawner.START_MINES + k - 1 or Spawner.mine_count(t) != Spawner.START_MINES + k:
			ok = false
			print("  step %d at %.1f s: %d -> %d" % [k, t, Spawner.mine_count(t - 0.01), Spawner.mine_count(t)])
		if Spawner.drift_scale(t) <= Spawner.drift_scale(t - 0.01):
			ok = false
			print("  step %d at %.1f s: drift doesn't rise" % [k, t])
	check(ok, "one more mine (and faster drift) at each of %s s" % str(times))
	check(times[0] >= 15.0, "a calm start: first step after at least 15 s")
	check(last <= Game.RUN_TIME - 20.0, "the last step comes by the last 20 s (%.0f s)" % last)
	check(Spawner.mine_count(Game.RUN_TIME) == Spawner.MAX_MINES, "end: %d mines" % Spawner.MAX_MINES)
	check(Spawner.mine_count(Game.RUN_TIME - 20.0) >= 7, "last 20 s: at least 7 mines")
	check(is_equal_approx(Spawner.drift_scale(Game.RUN_TIME), Spawner.DRIFT_END), "end: drift scale %.2f" % Spawner.DRIFT_END)
	check(Spawner.DRIFT_END > 1.0, "end drifts faster than before")
	check(Spawner.mine_count(-1.0) == Spawner.START_MINES and Spawner.mine_count(500.0) == Spawner.MAX_MINES, "clamped outside 0..RUN_TIME")


func test_never_down() -> void:
	var ok := true
	var last_n := Spawner.mine_count(0.0)
	var last_d := Spawner.drift_scale(0.0)
	var t := 0.0
	while t <= Game.RUN_TIME:
		var n := Spawner.mine_count(t)
		var d := Spawner.drift_scale(t)
		if n < last_n or d < last_d - EPS:
			ok = false
		if n != Spawner.mine_count(t) or d != Spawner.drift_scale(t):
			ok = false  # pure: same input, same output
		last_n = n
		last_d = d
		t += 0.05
	check(ok, "mine count and drift never go down over the run")


## Auto spawn on, no input, hull padded so the run lasts: the field always holds
## mine_count(elapsed) mines, counting mines waiting to respawn.
func test_field_holds_count() -> void:
	var g := Game.new(5)
	g.hull = 99
	check(g.mines.size() == Spawner.START_MINES, "new run starts with %d mines" % Spawner.START_MINES)
	var ok := true
	var seen := {}
	var hits := 0
	while not g.over:
		# Chase the first mine so there are hits and mines waiting to respawn.
		var move := (g.mines[0].pos - g.player).normalized() if not g.mines.is_empty() else Vector2.ZERO
		g.step(DT, move)
		if "boom" in g.events:
			hits += 1
		var want := Spawner.mine_count(g.elapsed())
		var have := g.mines.size() + g.mine_wait.size()
		if have != want:
			ok = false
			print("  at %.2f s: have %d, want %d" % [g.elapsed(), have, want])
			break
		seen[want] = true
	check(ok, "field holds mine_count(elapsed) every step, respawn waits included")
	check(hits >= 5, "the chase run had hits to respawn (%d)" % hits)
	check(seen.size() == Spawner.MAX_MINES - Spawner.START_MINES + 1, "every level was reached in a run")
	check(g.mines.size() + g.mine_wait.size() == Spawner.MAX_MINES, "end of run: %d mines" % Spawner.MAX_MINES)


## Newly spawned mines move at the current drift; pulled mines calm back to it.
func test_speeds() -> void:
	var g := Game.new(6)
	g.hull = 99
	var ok := true
	var known := {}
	for m in g.mines:
		known[m] = true
	while not g.over:
		g.step(DT)
		var drift := Game.MINE_DRIFT * Spawner.drift_scale(g.elapsed())
		for m in g.mines:
			if not known.has(m):
				known[m] = true
				if absf(m.vel.length() - drift) > 0.5:
					ok = false
					print("  new mine at %.2f s: speed %.1f, drift %.1f" % [g.elapsed(), m.vel.length(), drift])
			if m.vel.length() > drift + 0.5:
				ok = false
				print("  mine faster than drift at %.2f s: %.1f > %.1f" % [g.elapsed(), m.vel.length(), drift])
	check(ok, "new mines spawn at the current drift; none exceed it unpulled")
	# Calm: at the end of the run, a mine flung at MINE_MAX slows back to the current drift.
	var c := Game.new(7)
	c.time_left = 10.0
	c.auto_spawn = false
	c.clear_field()
	c.add_mine(Vector2(640, 100), Vector2(Game.MINE_MAX, 0))
	for i in 60 * 4:
		c.step(DT)
	var want := Game.MINE_DRIFT * Spawner.drift_scale(c.elapsed())
	check(absf(c.mines[0].vel.length() - want) < 0.5, "fast mine calms to drift %.1f (got %.1f)" % [want, c.mines[0].vel.length()])

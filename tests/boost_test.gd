extends SceneTree
## Headless checks for the boost power-up. Run: <godot> --headless --path . --script res://tests/boost_test.gd
## Boost power-up: faster movement for a while, then back to normal.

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


func run(g: Game, n: int, move: Vector2 = Vector2.ZERO) -> Array[String]:
	var seen: Array[String] = []
	for i in n:
		g.step(DT, move)
		seen.append_array(g.events)
	return seen


func _initialize() -> void:
	check("boost" in Game.POWER_KINDS, "boost is one of the random power-ups")

	var g := quiet()
	var base := g.speed()
	g.add_power(g.player + Vector2(0, 30), "boost")
	var seen := run(g, 2)
	check("power_boost" in seen and g.power_kind == "", "picking up boost sends 'power_boost' and clears the field")
	check(g.boost_left > 0.0 and is_equal_approx(g.speed(), base * Game.BOOST_SCALE), "boost speeds you up x%.1f (%.0f px/s)" % [Game.BOOST_SCALE, g.speed()])

	# Boost still stacks with the carry slow-down (heavy loads stay slower).
	g.carried = 5
	check(is_equal_approx(g.speed(), Game.PLAYER_SPEED * (1.0 - Game.CARRY_SLOW * 5) * Game.BOOST_SCALE), "carried scrap still slows a boosted magnet")
	g.carried = 0

	# Moving covers more ground while boosted.
	var a := quiet()
	var b := quiet()
	b.boost_left = Game.BOOST_TIME
	run(a, 30, Vector2(1, 0))
	run(b, 30, Vector2(1, 0))
	check(b.player.x - a.player.x > 30, "a boosted magnet moves farther in 0.5 s (%.0f vs %.0f px)" % [b.player.x - Game.PLAYER_START.x, a.player.x - Game.PLAYER_START.x])

	run(g, int(Game.BOOST_TIME / DT) + 5)
	check(g.boost_left == 0.0 and is_equal_approx(g.speed(), base), "boost wears off after %.0f s" % Game.BOOST_TIME)

	g.boost_left = 3.0
	g.reset(3)
	check(g.boost_left == 0.0, "reset clears boost")

	# Presentation: a pickup ring + sparks, its own sound pitch, a 32 px sprite.
	g = quiet()
	g.add_power(g.player + Vector2(0, 30), "boost")
	g.step(DT)
	var fx := Fx.new()
	fx.on_step(g, DT)
	check(fx.ring_count() == 1 and fx.rings[0].color == Fx.BOOST_COL, "boost pickup shows a magenta ring")
	fx.free()
	check(Sfx.ALIAS.has("power_boost"), "boost pickup has a sound")
	var t := load("res://assets/sprites/power_boost.png") as Texture2D
	check(t != null and t.get_width() == 32, "boost sprite loads at 32 px")

	quit(1 if fails > 0 else 0)

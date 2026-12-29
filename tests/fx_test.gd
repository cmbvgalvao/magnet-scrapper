extends SceneTree
## Headless checks for the juice layer. Run: <godot> --headless --path . --script res://tests/fx_test.gd
## Builds quiet games (no auto spawn), triggers boom/bank/pickup by hand and steps Game + Fx together.

const DT: float = 1.0 / 60.0

var fails: int = 0


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func quiet() -> Game:
	var g := Game.new(1)
	g.auto_spawn = false
	g.clear_field()
	g.player = Vector2(640, 360)
	return g


## Step game and fx together; returns the events seen.
func run(g: Game, fx: Fx, seconds: float, move: Vector2 = Vector2.ZERO, magnet: bool = false) -> Array[String]:
	var seen: Array[String] = []
	for i in int(round(seconds / DT)):
		g.step(DT, move, magnet)
		fx.on_step(g, DT)
		seen.append_array(g.events)
	return seen


func _initialize() -> void:
	test_idle()
	test_boom()
	test_pickup()
	test_bank()
	test_clear()
	test_repeatable()
	test_visual_only()
	print("fx_test: %d failed" % fails)
	quit(1 if fails > 0 else 0)


func test_idle() -> void:
	var g := quiet()
	var fx := Fx.new()
	run(g, fx, 1.0)
	check(fx.shake_offset() == Vector2.ZERO and not fx.alive(), "nothing happening: no shake, no effects")
	fx.free()


func test_boom() -> void:
	var g := quiet()
	var fx := Fx.new()
	g.add_mine(g.player + Vector2(Game.PLAYER_R + Game.MINE_R - 1.0, 0), Vector2.ZERO)
	var seen := run(g, fx, DT)
	check("boom" in seen, "setup: mine hit gives boom")
	check(fx.shake_offset().length() > 3.0, "shake is strong right after a boom (%.1f px)" % fx.shake_offset().length())
	check(fx.particle_count() >= 10, "boom makes a burst (%d particles)" % fx.particle_count())
	var hot := 0
	for p in fx.particles:
		if p.color.r > 0.8 and p.color.b < 0.4:
			hot += 1
	check(hot == fx.particle_count(), "boom burst is red/orange")
	check(fx.particles[0].pos.distance_to(g.player) < 10.0, "burst starts at the player")
	check(fx.ring_count() == 1, "boom makes a shock ring")
	run(g, fx, 1.0)
	check(fx.shake_offset().length() < 0.01, "shake gone after 1 s")
	check(fx.particle_count() == 0 and not fx.alive(), "particles expired after 1 s")
	fx.free()


func test_pickup() -> void:
	var g := quiet()
	var fx := Fx.new()
	g.add_scrap(g.player + Vector2(5, 0))
	var seen := run(g, fx, DT)
	check("pickup" in seen, "setup: pickup event")
	check(fx.particle_count() > 0 and fx.particle_count() < 10, "pickup makes a small spark (%d)" % fx.particle_count())
	check(fx.ring_count() == 1, "pickup makes one pop ring")
	check(fx.shake_offset() == Vector2.ZERO, "pickup does not shake")
	var r0: float = fx.rings[0].radius()
	run(g, fx, 0.1)
	check(fx.ring_count() == 1 and fx.rings[0].radius() > r0, "pop ring grows")
	run(g, fx, 0.8)
	check(not fx.alive(), "pickup effects gone within 0.9 s")
	fx.free()


func test_bank() -> void:
	var g := quiet()
	var fx := Fx.new()
	g.player = Game.PAD + Vector2(Game.PAD_R + 100.0, 0)
	for k in 3:
		g.add_scrap(g.player + Vector2(0, 2 + k))
	run(g, fx, DT)
	check(g.carried == 3, "setup: carrying 3")
	run(g, fx, 0.9)  # let pickup effects end
	var seen := run(g, fx, 1.0, Vector2.LEFT)
	check("bank" in seen and g.score == 3, "setup: banked 3")
	check(fx.texts.size() == 1 and fx.texts[0].text == "+3", "floating text says +3 (%s)" % [fx.texts[0].text if fx.texts.size() > 0 else "none"])
	check(fx.texts.size() == 1 and fx.texts[0].pos().y < Game.PAD.y, "floating text rises above the pad")
	# Bank again with 2 more: text must be +2, not the total score.
	var fx2 := Fx.new()
	var g2 := quiet()
	g2.score = 7
	g2.player = Game.PAD
	g2.carried = 2
	fx2.on_step(g2, 0.0)  # sync
	g2.step(DT)
	fx2.on_step(g2, DT)
	check(fx2.texts.size() == 1 and fx2.texts[0].text == "+2", "+N is the banked amount, not the score")
	var greens := 0
	for p in fx2.particles:
		if p.color.g > 0.6 and p.color.r < 0.5:
			greens += 1
	check(greens >= 8 and fx2.particles[0].pos.distance_to(Game.PAD) < 10.0, "green burst at the pad (%d)" % greens)
	var s := fx2.shake_offset().length()
	check(s > 0.0 and s < 5.0, "bank gives a small shake (%.2f px)" % s)
	run(g2, fx2, 1.0)
	check(not fx2.alive() and fx2.shake_offset() == Vector2.ZERO, "bank effects gone after 1 s")
	fx.free()
	fx2.free()


func test_clear() -> void:
	var g := quiet()
	var fx := Fx.new()
	g.add_mine(g.player + Vector2(10, 0), Vector2.ZERO)
	g.add_scrap(g.player + Vector2(-5, 0))
	run(g, fx, DT)
	check(fx.alive() and fx.shake_offset() != Vector2.ZERO, "setup: effects alive")
	fx.clear()
	check(not fx.alive() and fx.particle_count() == 0 and fx.ring_count() == 0 and fx.texts.is_empty() and fx.shake_offset() == Vector2.ZERO, "clear() empties everything")
	fx.free()


func boom_trace() -> Array[Vector2]:
	var g := quiet()
	var fx := Fx.new()
	g.add_mine(g.player + Vector2(10, 0), Vector2.ZERO)
	var out: Array[Vector2] = []
	for i in 20:
		g.step(DT)
		fx.on_step(g, DT)
		out.append(fx.shake_offset())
	fx.free()
	return out


func test_repeatable() -> void:
	check(boom_trace() == boom_trace(), "shake is repeatable (seeded)")


func test_visual_only() -> void:
	var g := quiet()
	var fx := Fx.new()
	g.add_mine(g.player + Vector2(10, 0), Vector2.ZERO)
	g.add_scrap(g.player + Vector2(-5, 0))
	g.step(DT)
	var before := [g.player, g.score, g.carried, g.hull, g.time_left, g.scrap.size(), g.mines.size(), g.events.duplicate()]
	fx.on_step(g, DT)
	var after := [g.player, g.score, g.carried, g.hull, g.time_left, g.scrap.size(), g.mines.size(), g.events.duplicate()]
	check(before == after, "on_step does not change game state")
	fx.free()

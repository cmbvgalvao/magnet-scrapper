class_name Fx
extends Node2D
## Juice and feel: screen shake, particles, tweened pickups.
## main.gd adds one Fx as its last child (drawn on top of the field), calls on_step() after each
## game.step(), and offsets the whole scene by shake_offset(). Visual only: never change game state.
## Effects advance only in on_step(dt) (no SceneTree tweens), so headless tests and the screenshot
## mode see exactly what a player would; easing uses Tween.interpolate_value curves.

# --- Tuning (all effects end in under ~0.8 s) ---
const SHAKE_BOOM: float = 14.0      # px amplitude right after a mine hit
const SHAKE_BANK: float = 3.0       # px amplitude on banking
const SHAKE_DECAY: float = 10.0     # 1/s exponential decay
const SHAKE_MIN: float = 0.2        # below this the shake snaps to zero

const BOOM_COLS: Array[Color] = [Color(1.0, 0.35, 0.2), Color(1.0, 0.6, 0.15), Color(1.0, 0.85, 0.3)]
const SPARK_COL: Color = Color(0.82, 0.8, 0.76)
const BANK_COL: Color = Color(0.4, 0.95, 0.5)
const TEXT_COL: Color = Color(0.55, 1.0, 0.6)
const RING_COL: Color = Color(0.85, 0.95, 1.0)
const SHIELD_COL: Color = Color(0.35, 0.95, 1.0)   # shield / power-up pickups
const PULSE_COL: Color = Color(1.0, 0.85, 0.3)
const BOOST_COL: Color = Color(1.0, 0.4, 0.85)   # boost pickup

const TEXT_TIME: float = 0.8
const TEXT_RISE: float = 70.0       # px the "+N" floats up
const RING_TIME: float = 0.25
const DRAG: float = 4.0             # 1/s particle slow-down


class Particle:
	var pos: Vector2
	var vel: Vector2
	var age: float = 0.0
	var dur: float
	var size: float
	var color: Color

	func _init(p: Vector2, v: Vector2, d: float, s: float, c: Color) -> void:
		pos = p
		vel = v
		dur = d
		size = s
		color = c


class Ring:
	var center: Vector2
	var age: float = 0.0
	var dur: float
	var r_from: float
	var r_to: float
	var color: Color

	func _init(c: Vector2, a: float, b: float, col: Color, d: float) -> void:
		center = c
		color = col
		dur = d
		r_from = a
		r_to = b

	func radius() -> float:
		return Tween.interpolate_value(r_from, r_to - r_from, minf(age, dur), dur, Tween.TRANS_BACK, Tween.EASE_OUT)


class FloatText:
	var text: String
	var origin: Vector2
	var age: float = 0.0
	var dur: float = TEXT_TIME

	func _init(t: String, o: Vector2) -> void:
		text = t
		origin = o

	func pos() -> Vector2:
		var up: float = Tween.interpolate_value(0.0, TEXT_RISE, minf(age, dur), dur, Tween.TRANS_CUBIC, Tween.EASE_OUT)
		return origin - Vector2(0, up)

	func alpha() -> float:
		var t := age / dur
		return 1.0 if t < 0.4 else clampf(1.0 - (t - 0.4) / 0.6, 0.0, 1.0)


var particles: Array[Particle] = []
var rings: Array[Ring] = []
var texts: Array[FloatText] = []
var rng := RandomNumberGenerator.new()
var _shake: float = 0.0
var _offset: Vector2 = Vector2.ZERO
var _last_score: int = 0


func _init() -> void:
	rng.seed = 1234


## Called once per frame after game.step(); read game.events (pickup, bank, boom, end) and positions.
func on_step(game: Game, delta: float) -> void:
	for e in game.events:
		match e:
			"boom":
				_shake = maxf(_shake, SHAKE_BOOM)
				_burst(game.player, 30, 200.0, 560.0, 0.45, 0.75, 3.0, 6.5, BOOM_COLS)
				rings.append(Ring.new(game.player, Game.PLAYER_R, Game.PLAYER_R * 5.0, BOOM_COLS[1], 0.4))
			"pickup":
				_burst(game.player, 5, 60.0, 150.0, 0.15, 0.3, 1.5, 2.5, [SPARK_COL])
				rings.append(Ring.new(game.player, Game.PLAYER_R * 0.8, Game.PLAYER_R + 14.0, RING_COL, RING_TIME))
			"bank":
				_shake = maxf(_shake, SHAKE_BANK)
				_burst(Game.PAD, 22, 150.0, 340.0, 0.35, 0.6, 2.5, 4.5, [BANK_COL])
				var gain := "+%d" % (game.score - _last_score)
				if game.combo >= 2:
					gain += "  x%d" % game.combo
				texts.append(FloatText.new(gain, Game.PAD + Vector2(0, -Game.PAD_R * 0.3)))
			"shield":   # a blocked hit: small shake, cyan ring
				_shake = maxf(_shake, SHAKE_BANK * 2.0)
				_burst(game.player, 16, 120.0, 320.0, 0.3, 0.5, 2.0, 4.0, [SHIELD_COL])
				rings.append(Ring.new(game.player, Game.PLAYER_R, Game.PLAYER_R * 4.0, SHIELD_COL, 0.35))
			"power_pulse":
				_shake = maxf(_shake, SHAKE_BANK * 2.0)
				rings.append(Ring.new(game.player, Game.PLAYER_R, Game.PULSE_R, PULSE_COL, 0.45))
			"power_boost":
				rings.append(Ring.new(game.player, Game.PLAYER_R, Game.PLAYER_R * 3.0, BOOST_COL, 0.3))
				_burst(game.player, 12, 160.0, 360.0, 0.25, 0.45, 2.0, 3.5, [BOOST_COL])
			"power_shield", "power_wide":
				rings.append(Ring.new(game.player, Game.PLAYER_R, Game.PLAYER_R * 3.0, SHIELD_COL, 0.3))
	_last_score = game.score
	_advance(delta)


## Offset to apply to the whole scene this frame (screen shake).
func shake_offset() -> Vector2:
	return _offset


## Drop running effects (called on restart).
func clear() -> void:
	particles.clear()
	rings.clear()
	texts.clear()
	_shake = 0.0
	_offset = Vector2.ZERO
	_last_score = 0
	queue_redraw()


func alive() -> bool:
	return not particles.is_empty() or not rings.is_empty() or not texts.is_empty() or _shake > 0.0


func particle_count() -> int:
	return particles.size()


func ring_count() -> int:
	return rings.size()


func _burst(at: Vector2, n: int, v_min: float, v_max: float, d_min: float, d_max: float, s_min: float, s_max: float, cols: Array) -> void:
	for i in n:
		var dir := Vector2.from_angle(rng.randf() * TAU)
		var c: Color = cols[rng.randi() % cols.size()]
		particles.append(Particle.new(at, dir * rng.randf_range(v_min, v_max), rng.randf_range(d_min, d_max), rng.randf_range(s_min, s_max), c))


func _advance(delta: float) -> void:
	var was_alive := alive()
	# Shake: exponential decay, random direction each frame from our own seeded RNG.
	_shake *= exp(-SHAKE_DECAY * delta)
	if _shake < SHAKE_MIN:
		_shake = 0.0
	_offset = Vector2.ZERO if _shake == 0.0 else Vector2.from_angle(rng.randf() * TAU) * _shake * rng.randf_range(0.5, 1.0)

	var damp := exp(-DRAG * delta)
	for i in range(particles.size() - 1, -1, -1):
		var p := particles[i]
		p.age += delta
		if p.age >= p.dur:
			particles.remove_at(i)
			continue
		p.pos += p.vel * delta
		p.vel *= damp
	for i in range(rings.size() - 1, -1, -1):
		rings[i].age += delta
		if rings[i].age >= rings[i].dur:
			rings.remove_at(i)
	for i in range(texts.size() - 1, -1, -1):
		texts[i].age += delta
		if texts[i].age >= texts[i].dur:
			texts.remove_at(i)
	if was_alive or alive():
		queue_redraw()


func _draw() -> void:
	for p in particles:
		var t := p.age / p.dur
		draw_circle(p.pos, p.size * (1.0 - 0.6 * t), Color(p.color, 1.0 - t * t))
	for r in rings:
		var t := r.age / r.dur
		draw_arc(r.center, r.radius(), 0.0, TAU, 32, Color(r.color, 0.9 * (1.0 - t)), 2.5 * (1.0 - 0.5 * t))
	var font := GameFont.font()
	for ft in texts:
		var a := ft.alpha()
		var at := ft.pos() + Vector2(-40, 0)
		draw_string_outline(font, at, ft.text, HORIZONTAL_ALIGNMENT_CENTER, 80, 30, 4, Color(0, 0, 0, 0.6 * a))
		draw_string(font, at, ft.text, HORIZONTAL_ALIGNMENT_CENTER, 80, 30, Color(TEXT_COL, a))

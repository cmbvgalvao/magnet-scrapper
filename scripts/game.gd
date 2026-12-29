class_name Game
extends RefCounted
## Run state and rules. No input or rendering here, so tests can step it headless.
## Call step(dt, move, magnet) once per frame; read `events` after it for sounds/effects.

# --- Tuning ---
const ARENA: Vector2 = Vector2(1280, 720)
const RUN_TIME: float = 90.0
const START_HULL: int = 3

const PLAYER_START: Vector2 = Vector2(640, 360)
const PLAYER_R: float = 20.0
const PLAYER_SPEED: float = 320.0
const CARRY_SLOW: float = 0.04       # speed lost per carried scrap (fraction)
const MIN_SPEED_FACTOR: float = 0.5  # never slower than this

const MAGNET_R: float = 160.0
const SCRAP_PULL: float = 300.0      # px/s scrap moves toward you while the magnet is on
const SCRAP_R: float = 8.0
const SCRAP_COUNT: int = 12

const MINE_R: float = 14.0
const MINE_COUNT: int = 5
const MINE_PULL_R: float = 230.0     # the magnet reaches mines farther than scrap (MAGNET_R)
const MINE_DRIFT: float = 55.0       # normal drift speed
const MINE_PULL: float = 240.0       # px/s^2 toward you while the magnet is on
const MINE_MAX: float = 210.0        # speed cap while pulled (still under PLAYER_SPEED)
const MINE_CALM: float = 80.0        # px/s^2 a fast mine slows back to drift speed
const SAFE_TIME: float = 1.2         # s after a hit: no damage, magnet doesn't pull mines
const MINE_RESPAWN: float = 3.0      # s before a mine that hit you comes back

const PAD: Vector2 = Vector2(110, 610)
const PAD_R: float = 60.0

# Polarity flip (repel), heavy scrap, bank combo, power-ups.
const REPEL_PUSH: float = 360.0      # px/s scrap in MAGNET_R is pushed away while repelling
const REPEL_MINE: float = 700.0      # px/s^2 mines in MINE_PULL_R are pushed away (capped at MINE_MAX)
const HEAVY_COUNT: int = 2
const HEAVY_R: float = 14.0
const HEAVY_VALUE: int = 3           # worth 3 scrap, and weighs 3 (CARRY_SLOW per point)
const HEAVY_PULL: float = 150.0      # pulled at half the normal scrap speed
const COMBO_WINDOW: float = 6.0      # s after a bank in which the next bank steps the combo up
const COMBO_MAX: int = 3             # bank pays carried x combo
const POWER_KINDS: Array[String] = ["shield", "wide", "pulse", "boost"]
const POWER_R: float = 16.0
const POWER_EVERY: float = 15.0      # s between a power-up going (taken or faded) and the next one
const POWER_LIFE: float = 10.0       # s an untouched power-up stays on the field
const WIDE_TIME: float = 8.0
const WIDE_SCALE: float = 1.6        # magnet radius for scrap while wide
const PULSE_R: float = 320.0
const BOOST_TIME: float = 8.0
const BOOST_SCALE: float = 1.5       # move speed while boosted
const PULSE_SPEED: float = 420.0     # px/s a pulse throws mines away (they calm back to drift)

const SPAWN_MARGIN: float = 40.0
const SCRAP_SPAWN_GAP: float = 150.0  # min distance from the player
const MINE_SPAWN_GAP: float = 300.0


class Mine:
	var pos: Vector2
	var vel: Vector2

	func _init(p: Vector2, v: Vector2) -> void:
		pos = p
		vel = v


# --- State ---
var time_left: float
var hull: int
var score: int
var carried: int
var over: bool
var player: Vector2
var scrap: Array[Vector2] = []
var mines: Array[Mine] = []
var safe_left: float = 0.0     # safe time still running after a hit
var mine_wait: Array[float] = []  # respawn countdowns for mines that hit you
var auto_spawn: bool = true   # keep the field full; tests turn it off
var events: Array[String] = []  # this step's events: pickup, bank, combo, boom, shield, power_<kind>, end
var rng := RandomNumberGenerator.new()
var rng2 := RandomNumberGenerator.new()  # heavy scrap / power-up spawns, kept apart so the base field replays the same per seed

var heavy: Array[Vector2] = []
var combo: int = 0              # current bank multiplier (0 = no chain)
var combo_left: float = 0.0     # s left to bank again and step the combo up
var power_kind: String = ""     # power-up on the field ("" = none)
var power_pos: Vector2 = Vector2.ZERO
var power_life: float = 0.0
var power_wait: float = POWER_EVERY
var shield: bool = false
var wide_left: float = 0.0
var boost_left: float = 0.0


func _init(seed_value: int = 1) -> void:
	reset(seed_value)


func reset(seed_value: int) -> void:
	rng.seed = seed_value
	rng2.seed = seed_value * 7919 + 1
	combo = 0
	combo_left = 0.0
	power_wait = POWER_EVERY
	shield = false
	wide_left = 0.0
	boost_left = 0.0
	time_left = RUN_TIME
	hull = START_HULL
	score = 0
	carried = 0
	over = false
	player = PLAYER_START
	safe_left = 0.0
	mine_wait.clear()
	events.clear()
	clear_field()
	for i in SCRAP_COUNT:
		add_scrap(_free_spot(SCRAP_SPAWN_GAP))
	for i in Spawner.mine_count(0.0):
		_spawn_mine()
	for i in HEAVY_COUNT:
		add_heavy(_free_spot(SCRAP_SPAWN_GAP, rng2))


func clear_field() -> void:
	scrap.clear()
	mines.clear()
	heavy.clear()
	power_kind = ""


func add_heavy(p: Vector2) -> void:
	heavy.append(p)


func add_power(p: Vector2, kind: String) -> void:
	power_kind = kind
	power_pos = p
	power_life = POWER_LIFE


## Magnet reach for scrap (grows while the wide power-up runs).
func magnet_r() -> float:
	return MAGNET_R * WIDE_SCALE if wide_left > 0.0 else MAGNET_R


## Magnet reach for mines (the wide power-up doesn't change it).
func mine_pull_r() -> float:
	return MINE_PULL_R


func add_scrap(p: Vector2) -> void:
	scrap.append(p)


func add_mine(p: Vector2, v: Vector2) -> void:
	mines.append(Mine.new(p, v))


## Seconds since the run started (the difficulty ramp reads this).
func elapsed() -> float:
	return RUN_TIME - time_left


func speed() -> float:
	var s := PLAYER_SPEED * maxf(MIN_SPEED_FACTOR, 1.0 - CARRY_SLOW * carried)
	return s * BOOST_SCALE if boost_left > 0.0 else s


## repel: the polarity flip; pushes scrap and mines away instead of pulling (wins over magnet).
func step(dt: float, move: Vector2 = Vector2.ZERO, magnet: bool = false, repel: bool = false) -> void:
	events.clear()
	if over:
		return
	time_left = maxf(time_left - dt, 0.0)
	safe_left = maxf(safe_left - dt, 0.0)
	wide_left = maxf(wide_left - dt, 0.0)
	boost_left = maxf(boost_left - dt, 0.0)
	combo_left = maxf(combo_left - dt, 0.0)
	if combo_left <= 0.0:
		combo = 0
	if repel:
		magnet = false

	if move.length() > 1.0:
		move = move.normalized()
	player += move * speed() * dt
	player = player.clamp(Vector2(PLAYER_R, PLAYER_R), ARENA - Vector2(PLAYER_R, PLAYER_R))

	_step_scrap(dt, magnet, repel)
	_step_heavy(dt, magnet, repel)
	_step_mines(dt, magnet, repel)
	_step_power(dt)

	if carried > 0 and player.distance_to(PAD) <= PAD_R:
		combo = mini(combo + 1, COMBO_MAX)
		combo_left = COMBO_WINDOW
		score += carried * combo
		carried = 0
		events.append("bank")
		if combo >= 2:
			events.append("combo")

	if auto_spawn:
		while scrap.size() < SCRAP_COUNT:
			add_scrap(_free_spot(SCRAP_SPAWN_GAP))
		while heavy.size() < HEAVY_COUNT:
			add_heavy(_free_spot(SCRAP_SPAWN_GAP, rng2))
		if power_kind == "":
			power_wait -= dt
			if power_wait <= 0.0:
				add_power(_free_spot(SCRAP_SPAWN_GAP, rng2), POWER_KINDS[rng2.randi() % POWER_KINDS.size()])
		for k in range(mine_wait.size() - 1, -1, -1):
			mine_wait[k] -= dt
			if mine_wait[k] <= 0.0:
				mine_wait.remove_at(k)
		while mines.size() + mine_wait.size() < Spawner.mine_count(elapsed()):
			_spawn_mine()

	if time_left <= 0.0 or hull <= 0:
		over = true
		events.append("end")


func _step_scrap(dt: float, magnet: bool, repel: bool) -> void:
	_step_pieces(scrap, SCRAP_R, SCRAP_PULL, 1, dt, magnet, repel)


func _step_heavy(dt: float, magnet: bool, repel: bool) -> void:
	_step_pieces(heavy, HEAVY_R, HEAVY_PULL, HEAVY_VALUE, dt, magnet, repel)


## Pull (or push) a list of scrap pieces and pick up the ones touching you.
func _step_pieces(list: Array[Vector2], r: float, pull: float, value: int, dt: float, magnet: bool, repel: bool) -> void:
	var reach := magnet_r()
	var i := list.size() - 1
	while i >= 0:
		var s := list[i]
		var d := s.distance_to(player)
		if magnet and d <= reach:
			s = s.move_toward(player, pull * dt)
		elif repel and d <= MAGNET_R and d > 0.0:
			s += (s - player) / d * REPEL_PUSH * dt
			s = s.clamp(Vector2(r, r), ARENA - Vector2(r, r))
		list[i] = s
		d = s.distance_to(player)
		if d <= PLAYER_R + r:
			list.remove_at(i)
			carried += value
			events.append("pickup")
		i -= 1


func _step_power(dt: float) -> void:
	if power_kind == "":
		return
	power_life -= dt
	if player.distance_to(power_pos) <= PLAYER_R + POWER_R:
		events.append("power_" + power_kind)
		match power_kind:
			"shield":
				shield = true
			"wide":
				wide_left = WIDE_TIME
			"boost":
				boost_left = BOOST_TIME
			"pulse":
				for m in mines:
					var away := m.pos - player
					if away.length() <= PULSE_R:
						m.vel = (away.normalized() if away.length() > 0.0 else Vector2.RIGHT) * PULSE_SPEED
		power_kind = ""
		power_wait = POWER_EVERY
	elif power_life <= 0.0:
		power_kind = ""
		power_wait = POWER_EVERY


func _step_mines(dt: float, magnet: bool, repel: bool) -> void:
	var drift := MINE_DRIFT * Spawner.drift_scale(elapsed())
	var i := mines.size() - 1
	while i >= 0:
		var m := mines[i]
		var to_player := player - m.pos
		if repel and to_player.length() <= mine_pull_r() and to_player.length() > 0.0:
			m.vel = (m.vel - to_player.normalized() * REPEL_MINE * dt).limit_length(MINE_MAX)
		elif magnet and safe_left <= 0.0 and to_player.length() <= mine_pull_r():
			m.vel = (m.vel + to_player.normalized() * MINE_PULL * dt).limit_length(MINE_MAX)
		elif m.vel.length() > 0.0 and not is_equal_approx(m.vel.length(), drift):
			# Ease toward the ramp's drift speed: fast mines calm down, slow ones speed up.
			m.vel = m.vel.move_toward(m.vel.normalized() * drift, MINE_CALM * dt)
		m.pos += m.vel * dt
		# Bounce off the walls.
		if m.pos.x < MINE_R or m.pos.x > ARENA.x - MINE_R:
			m.vel.x = -m.vel.x
			m.pos.x = clampf(m.pos.x, MINE_R, ARENA.x - MINE_R)
		if m.pos.y < MINE_R or m.pos.y > ARENA.y - MINE_R:
			m.vel.y = -m.vel.y
			m.pos.y = clampf(m.pos.y, MINE_R, ARENA.y - MINE_R)
		if safe_left <= 0.0 and m.pos.distance_to(player) <= PLAYER_R + MINE_R:
			mines.remove_at(i)
			safe_left = SAFE_TIME
			mine_wait.append(MINE_RESPAWN)
			if shield:
				shield = false
				events.append("shield")
			else:
				hull -= 1
				carried = 0
				combo = 0
				combo_left = 0.0
				events.append("boom")
		i -= 1


## A random spot inside the arena, at least `gap` from the player and off the pad.
func _free_spot(gap: float, r: RandomNumberGenerator = rng) -> Vector2:
	var p := Vector2.ZERO
	for tries in 30:
		p = Vector2(r.randf_range(SPAWN_MARGIN, ARENA.x - SPAWN_MARGIN), r.randf_range(SPAWN_MARGIN, ARENA.y - SPAWN_MARGIN))
		if p.distance_to(player) >= gap and p.distance_to(PAD) > PAD_R + 30.0:
			break
	return p


func _spawn_mine() -> void:
	var dir := Vector2.from_angle(rng.randf() * TAU)
	add_mine(_free_spot(MINE_SPAWN_GAP), dir * MINE_DRIFT * Spawner.drift_scale(elapsed()))

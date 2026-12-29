extends Node2D
## Input, placeholder drawing and HUD. All rules live in game.gd.

const BG := Color(0.08, 0.09, 0.1)
const PAD_COL := Color(0.3, 0.85, 0.45)
const SCRAP_COL := Color(0.72, 0.68, 0.6)
const MINE_COL := Color(0.95, 0.3, 0.25)
const PLAYER_COL := Color(0.35, 0.6, 1.0)
const FIELD_COL := Color(0.4, 0.8, 1.0, 0.12)

var game: Game = Game.new(randi())
var magnet_on: bool = false
var repel_on: bool = false   # polarity flip (Shift or E)
const REPEL_COL := Color(1.0, 0.6, 0.2, 0.12)
const HEAVY_TINT := Color(1.25, 0.85, 0.5)
const DRAW_HEAVY: float = 46.0
const POWER_COLS: Dictionary = {"shield": Color(0.35, 0.95, 1.0), "wide": Color(0.5, 1.0, 0.55), "pulse": Color(1.0, 0.85, 0.3), "boost": Color(1.0, 0.4, 0.85)}
const POWER_LETTER: Dictionary = {"shield": "S", "wide": "W", "pulse": "P", "boost": "B"}
const TEX_POWER: Dictionary = {   # 32 px
	"shield": preload("res://assets/sprites/power_shield.png"),
	"wide": preload("res://assets/sprites/power_wide.png"),
	"pulse": preload("res://assets/sprites/power_pulse.png"),
	"boost": preload("res://assets/sprites/power_boost.png"),
}
const TEX_HULL: Texture2D = preload("res://assets/sprites/hull.png")
const DRAW_POWER: float = 40.0
const DRAW_HULL: float = 30.0
const HULL_LOST := Color(0.45, 0.45, 0.55, 0.6)   # tint for a lost hull point
const HUD_SIZE: int = 24
const HUD_OUTLINE := Color(0, 0, 0, 0.75)
var fx: Fx = Fx.new()   # juice layer, drawn on top (scripts/fx.gd)
const FLASH_TIME: float = 1.5  # s the "+1 MINE" banner shows at each ramp step
var ramp_level: int = 0
var flash_left: float = 0.0

# Sprites (assets/sprites, made with PixelLab). T toggles it against the placeholder shapes.
const TEX_PLAYER: Texture2D = preload("res://assets/sprites/player.png")
const TEX_SCRAP: Texture2D = preload("res://assets/sprites/scrap.png")
const TEX_MINE: Texture2D = preload("res://assets/sprites/mine.png")
const TEX_PAD: Texture2D = preload("res://assets/sprites/pad.png")
const TEX_BG: Texture2D = preload("res://assets/sprites/bg.png")  # tools/make_bg.py, drawn 4x
const DRAW_PLAYER: float = 64.0   # px drawn; the sprites fill ~85-95% of their canvas
const DRAW_SCRAP: float = 30.0
const DRAW_CARRIED: float = 18.0
const DRAW_MINE: float = 38.0     # mine body + spikes, like the placeholder
const DRAW_PAD: float = 136.0
var use_art: bool = true
var sfx: Sfx = Sfx.new()
var music: Music = Music.new()
var toast_text: String = ""         # short note top-right, e.g. "MUSIC: HIGH"
var toast_left: float = 0.0
const TOAST_TIME: float = 1.5

var screen: String = "story"      # "story" (4 panels) | "title" (press SPACE) | "play"; the end screen is play with game.over

# Story intro: 320x180 scenes (drawn 4x) with no robot in them; the game
# draws the real player / power-up sprites on top so every panel shows the robot you play.
const TEX_OVER: Texture2D = preload("res://assets/story/gameover.png")
const STORY: Array = [
	{"tex": preload("res://assets/story/story_1_launch.png"), "title": "LAUNCH",
		"lines": ["Your scrap drone leaves the base for a 90-second run.",
			"Move with WASD or the arrow keys. Hold SPACE to turn on the magnet and pull in scrap."]},
	{"tex": preload("res://assets/story/story_2_mines.png"), "title": "DODGE THE MINES",
		"lines": ["Careful: the magnet pulls mines in too. A hit costs the scrap you carry and 1 of 3 hull points.",
			"Hold SHIFT or E to flip the magnet and push mines (and scrap) away."]},
	{"tex": preload("res://assets/story/story_3_powerups.png"), "title": "GRAB POWER-UPS",
		"lines": ["One appears every 15 s and fades after 10 s. Fly into it to take it.",
			"S: shield blocks a hit    W: wide magnet    P: pulse blasts mines away    B: boost, faster for 8 s"]},
	{"tex": preload("res://assets/story/story_4_bank.png"), "title": "BRING IT HOME",
		"lines": ["Fly onto the DROP pad to bank the scrap you carry. Big scrap is worth 3.",
			"Bank again within 6 s for a combo: x2, then x3. Good luck out there!"]},
]
const STORY_PAD := Vector2(1190, 360)   # the landing pad in story_4_bank.png, in screen px
var story_page: int = 0
var story_t: float = 0.0   # s since this panel showed (drives the robot's animation)
var paused: bool = false
var over_t: float = 0.0    # s since the run ended (drives the wreck)
var last_ui_sound: String = ""   # for tests: the last pause/resume sound asked for
var best: HighScore = HighScore.new()
var new_best: bool = false
var _scored: bool = false          # this run's score already submitted


## Screenshot mode for checks: godot --path . -- --shot=<png> --t=<seconds> [--seed=<n>]
## Steps a scripted run to t seconds (magnet on, heading for scrap), saves a PNG and quits.
func _ready() -> void:
	add_child(fx)
	add_child(sfx)
	add_child(music)
	get_tree().auto_accept_quit = false   # _notification stops the sounds first
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST  # crisp pixel art
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else ""
	use_art = args.get("art", "1") != "0"
	if not args.has("shot"):
		return
	set_process(false)
	sfx.enabled = false
	music.enabled = false
	game.reset(int(args.get("seed", "5")))
	if args.has("title"):   # --title: screenshot of the title screen
		args["t"] = "0"
		screen = "title"
	elif args.has("story"):   # --story=<0-3>: screenshot of a story panel (--t = its animation time)
		story_page = clampi(int(args["story"]), 0, STORY.size() - 1)
		story_t = float(args.get("t", "2"))
		args["t"] = "0"
	else:
		screen = "play"
	for i in int(float(args.get("t", "6")) * 60):
		var target: Vector2 = Game.PAD if game.carried >= 4 or game.scrap.is_empty() else game.scrap[0]
		game.step(1.0 / 60.0, (target - game.player).normalized(), game.carried < 4)
		fx.on_step(game, 1.0 / 60.0)
		_track_ramp(1.0 / 60.0)
	position = fx.shake_offset()
	if args.has("boost"):   # --boost: boosted, with a boost power-up on the field
		game.boost_left = Game.BOOST_TIME
		game.add_power(game.player + Vector2(140, -90), "boost")
	if args.has("over"):   # --over=<s>: the end screen <s> seconds in (wreck; add --timeup for the home panel)
		game.hull = 1 if args.has("timeup") else 0
		game.time_left = 0.0 if args.has("timeup") else game.time_left
		game.over = true
		over_t = float(args["over"]) if args["over"] != "" else 2.0
	paused = args.has("paused") and screen == "play" and not game.over   # --paused: the pause overlay
	repel_on = args.has("repel") and screen == "play"   # --repel: show the repel field instead
	magnet_on = game.carried < 4 and not game.over and screen == "play" and not repel_on
	queue_redraw()
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(args["shot"])
	get_tree().quit()


func _process(delta: float) -> void:
	music.on = best.music_on
	music.level = best.music_level
	toast_left = maxf(toast_left - delta, 0.0)
	music.on_step(delta, (screen == "play" and game.over) or paused)
	if screen != "play":
		story_t += delta
		position = Vector2.ZERO
		queue_redraw()
		return
	if paused:
		queue_redraw()
		return
	var move := Vector2(
		_axis(KEY_D, KEY_RIGHT) - _axis(KEY_A, KEY_LEFT),
		_axis(KEY_S, KEY_DOWN) - _axis(KEY_W, KEY_UP))
	repel_on = (Input.is_physical_key_pressed(KEY_SHIFT) or Input.is_physical_key_pressed(KEY_E)) and not game.over
	magnet_on = Input.is_physical_key_pressed(KEY_SPACE) and not game.over and not repel_on
	game.step(delta, move, magnet_on, repel_on)
	fx.on_step(game, delta)
	sfx.on_step(game, magnet_on, delta)
	position = fx.shake_offset()
	_track_ramp(delta)
	if game.over:
		over_t += delta
	if game.over and not _scored:
		_scored = true
		new_best = best.submit(game.score)
	queue_redraw()


## Starts the "+1 MINE" banner when the difficulty ramp steps up.
func _track_ramp(dt: float) -> void:
	flash_left = maxf(flash_left - dt, 0.0)
	var lv := Spawner.level(game.elapsed())
	if lv > ramp_level:
		flash_left = FLASH_TIME
	ramp_level = lv


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T:
		use_art = not use_art
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_M:
		best.set_music(not best.music_on)
		music.on = best.music_on
		_toast("MUSIC: " + ("ON" if music.on else "OFF"))
		return
	if event.physical_keycode == KEY_V:
		best.set_music_level((best.music_level + 1) % Music.LEVEL_DB.size())
		music.level = best.music_level
		_toast("MUSIC: " + Music.LEVEL_NAMES[music.level])
		return
	var k: Key = event.physical_keycode
	if screen == "story":
		if k in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER, KEY_RIGHT, KEY_D]:
			_turn_page(story_page + 1)
		elif k in [KEY_LEFT, KEY_A]:
			_turn_page(maxi(story_page - 1, 0))
		elif k == KEY_ESCAPE:
			_turn_page(STORY.size())
		return
	if screen == "play" and not game.over and k in [KEY_P, KEY_ESCAPE]:
		set_paused(not paused)
		return
	if paused:
		return
	if screen == "title" and event.physical_keycode in [KEY_SPACE, KEY_ENTER, KEY_KP_ENTER]:
		start_run()
	elif screen == "play" and game.over and event.physical_keycode == KEY_R:
		screen = "title"
		sfx.clear()


## Shows story panel n; past the last one, the "press SPACE" panel.
func _turn_page(n: int) -> void:
	story_t = 0.0
	if n >= STORY.size():
		screen = "title"
	else:
		story_page = n


func set_paused(on: bool) -> void:
	paused = on
	last_ui_sound = "pause" if on else "resume"
	if on:
		sfx.clear()   # stop the hum and one-shots; the hum fades back in on resume
	sfx.play_ui(last_ui_sound)


func _toast(text: String) -> void:
	toast_text = text
	toast_left = TOAST_TIME


## Window close: stop the sounds, give the audio thread a moment to drop the playing
## loop, then quit (quitting at once leaks the music playback at exit).
func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and screen == "play" and not game.over and not paused:
		set_paused(true)   # alt-tab mid-run pauses
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		on_close_request()
		await get_tree().create_timer(0.15).timeout
		get_tree().quit()


func on_close_request() -> void:
	set_process(false)
	sfx.clear()
	music.stop_now()


## Top-right note after M or V.
func _draw_toast(font: Font) -> void:
	if toast_left <= 0.0:
		return
	var a := clampf(toast_left / 0.4, 0.0, 1.0)
	draw_string_outline(font, Vector2(0, 70), toast_text, HORIZONTAL_ALIGNMENT_RIGHT, Game.ARENA.x - 24, 20, 4, Color(0, 0, 0, 0.7 * a))
	draw_string(font, Vector2(0, 70), toast_text, HORIZONTAL_ALIGNMENT_RIGHT, Game.ARENA.x - 24, 20, Color(1, 1, 1, a))


## A fresh run from the title screen.
func start_run() -> void:
	game.reset(randi())
	fx.clear()
	sfx.clear()
	ramp_level = 0
	flash_left = 0.0
	new_best = false
	_scored = false
	paused = false
	over_t = 0.0
	screen = "play"


func _axis(a: Key, b: Key) -> float:
	return 1.0 if Input.is_physical_key_pressed(a) or Input.is_physical_key_pressed(b) else 0.0


func _draw() -> void:
	var font := GameFont.font()
	if screen == "story":
		_draw_story(font)
		_draw_toast(font)
		return
	if screen == "title":
		_draw_title(font)
		_draw_toast(font)
		return
	var floor_rect := Rect2(Vector2(-24, -24), Game.ARENA + Vector2(48, 48))  # oversized so shake shows no edge
	if use_art:
		draw_texture_rect(TEX_BG, floor_rect, false)
	else:
		draw_rect(floor_rect, BG)

	# Drop pad.
	if use_art:
		_sprite(TEX_PAD, Game.PAD, DRAW_PAD)
		draw_string_outline(font, Game.PAD + Vector2(-29, 7), "DROP", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 4, Color(0, 0, 0, 0.8))
	else:
		draw_circle(Game.PAD, Game.PAD_R, Color(PAD_COL, 0.15))
		draw_arc(Game.PAD, Game.PAD_R, 0, TAU, 48, PAD_COL, 3.0)
	draw_string(font, Game.PAD + Vector2(-29, 7), "DROP", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, PAD_COL)

	for s in game.scrap:
		if use_art:
			_sprite(TEX_SCRAP, s, DRAW_SCRAP)
		else:
			draw_rect(Rect2(s - Vector2(Game.SCRAP_R, Game.SCRAP_R), Vector2(Game.SCRAP_R, Game.SCRAP_R) * 2), SCRAP_COL)

	for h in game.heavy:
		if use_art:
			_sprite(TEX_SCRAP, h, DRAW_HEAVY, HEAVY_TINT)
		else:
			draw_rect(Rect2(h - Vector2(Game.HEAVY_R, Game.HEAVY_R), Vector2(Game.HEAVY_R, Game.HEAVY_R) * 2), Color(0.85, 0.55, 0.3))
		draw_string_outline(font, h + Vector2(-6, 7), "3", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 4, Color(0, 0, 0, 0.8))
		draw_string(font, h + Vector2(-6, 7), "3", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 0.9, 0.7))

	if game.power_kind != "":
		var pc: Color = POWER_COLS[game.power_kind]
		var blink := game.power_life > 2.0 or fmod(game.power_life, 0.3) > 0.12   # blinks before it fades
		if blink and use_art:
			var bob := 1.0 + 0.08 * sin(Time.get_ticks_msec() / 160.0)
			draw_circle(game.power_pos, Game.POWER_R * 1.7 * bob, Color(pc, 0.2))   # glow so it reads on the dark field
			_sprite(TEX_POWER[game.power_kind], game.power_pos, DRAW_POWER * bob)
		elif blink:
			var bob := 1.0 + 0.12 * sin(Time.get_ticks_msec() / 160.0)
			draw_circle(game.power_pos, Game.POWER_R * 1.7 * bob, Color(pc, 0.2))
			draw_circle(game.power_pos, Game.POWER_R, Color(0.05, 0.06, 0.08))
			draw_arc(game.power_pos, Game.POWER_R, 0, TAU, 32, pc, 3.0)
			draw_string(font, game.power_pos + Vector2(-6, 7), POWER_LETTER[game.power_kind], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, pc)

	for m in game.mines:
		if use_art:
			draw_circle(m.pos, Game.MINE_R + 8, Color(MINE_COL, 0.22))  # halo: dark-red sprite reads on the dark floor
			_sprite(TEX_MINE, m.pos, DRAW_MINE)
			continue
		for k in 8:
			var d := Vector2.from_angle(k * TAU / 8)
			draw_line(m.pos + d * Game.MINE_R * 0.6, m.pos + d * (Game.MINE_R + 5), MINE_COL, 2.0)
		draw_circle(m.pos, Game.MINE_R, MINE_COL)

	# Magnet field and player.
	if magnet_on:
		var reach := game.magnet_r()
		draw_circle(game.player, reach, FIELD_COL)
		draw_arc(game.player, reach, 0, TAU, 64, Color(FIELD_COL, 0.5), 2.0)
		draw_arc(game.player, Game.MINE_PULL_R, 0, TAU, 64, Color(MINE_COL, 0.25), 1.0)
	elif repel_on:
		draw_circle(game.player, Game.MAGNET_R, REPEL_COL)
		for k in 3:   # rings moving outward: push
			var r := Game.PLAYER_R + fmod(Time.get_ticks_msec() / 4.0 + k * 70.0, Game.MINE_PULL_R - Game.PLAYER_R)
			draw_arc(game.player, r, 0, TAU, 48, Color(REPEL_COL, 0.5 * (1.0 - r / Game.MINE_PULL_R)), 2.0)
	if game.boost_left > 0.0:   # spinning dashed ring while boosted
		var spin := Time.get_ticks_msec() / 150.0
		for k in 6:
			var a0 := spin + k * TAU / 6.0
			draw_arc(game.player, Game.PLAYER_R + 11, a0, a0 + 0.6, 6, POWER_COLS["boost"], 3.0)
	if game.shield:
		draw_arc(game.player, Game.PLAYER_R + 18, 0, TAU, 40, POWER_COLS["shield"], 3.0)
	if use_art:
		_sprite(TEX_PLAYER, game.player, DRAW_PLAYER, Color(1.25, 1.25, 1.4) if magnet_on else Color.WHITE)
	else:
		draw_circle(game.player, Game.PLAYER_R, PLAYER_COL)
		draw_circle(game.player, Game.PLAYER_R * 0.45, Color(1, 1, 1, 0.8) if magnet_on else BG)
	for k in game.carried:
		var a := k * TAU / maxf(game.carried, 6) + Time.get_ticks_msec() / 600.0
		var at := game.player + Vector2.from_angle(a) * (Game.PLAYER_R + 12)
		if use_art:
			_sprite(TEX_SCRAP, at, DRAW_CARRIED)
		else:
			draw_rect(Rect2(at - Vector2(4, 4), Vector2(8, 8)), SCRAP_COL)

	# HUD.
	# HUD: TIME, hull drone icons, SCORE, CARRYING, in the game font with a dark outline (reads over the galaxy).
	var x := _hud_text(font, 24.0, "TIME %d" % ceili(game.time_left)) + 28.0
	for k in Game.START_HULL:
		var c := (x + DRAW_HULL / 2.0) + k * (DRAW_HULL + 4.0)
		if use_art:
			_sprite(TEX_HULL, Vector2(c, 28), DRAW_HULL, Color.WHITE if k < game.hull else HULL_LOST)
		else:
			draw_circle(Vector2(c, 28), 9.0, PLAYER_COL if k < game.hull else Color(HULL_LOST, 0.4))
	x += Game.START_HULL * (DRAW_HULL + 4.0) + 24.0
	x = _hud_text(font, x, "SCORE %d" % game.score) + 28.0
	_hud_text(font, x, "CARRYING %d" % game.carried)
	var tags := ""
	if game.combo >= 1 and game.combo_left > 0.0:
		tags += "NEXT BANK x%d (%.0f s)    " % [mini(game.combo + 1, Game.COMBO_MAX), ceilf(game.combo_left)]
	if game.shield:
		tags += "SHIELD    "
	if game.wide_left > 0.0:
		tags += "WIDE %.0f s    " % ceilf(game.wide_left)
	if game.boost_left > 0.0:
		tags += "BOOST %.0f s" % ceilf(game.boost_left)
	if tags != "":
		draw_string_outline(font, Vector2(24, 70), tags, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, 4, HUD_OUTLINE)
		draw_string(font, Vector2(24, 70), tags, HORIZONTAL_ALIGNMENT_LEFT, -1, 20, POWER_COLS["pulse"])
	_small_text(Vector2(24, 706), "WASD/arrows move   hold SPACE: magnet   hold SHIFT/E: repel   bank on DROP   P/ESC: pause   T: art   M: music   V: volume", 17, Color(1, 1, 1, 0.6))

	if flash_left > 0.0 and not game.over:
		var a := clampf(flash_left / 0.5, 0.0, 1.0)  # full, then fades over the last 0.5 s
		var pulse := 1.0 + 0.15 * sin((FLASH_TIME - flash_left) * 14.0)
		draw_string_outline(font, Vector2(0, 100), "+1 MINE", HORIZONTAL_ALIGNMENT_CENTER, Game.ARENA.x, int(34 * pulse), 5, Color(0, 0, 0, 0.6 * a))
		draw_string(font, Vector2(0, 100), "+1 MINE", HORIZONTAL_ALIGNMENT_CENTER, Game.ARENA.x, int(34 * pulse), Color(MINE_COL, a))

	if game.over:
		_draw_over(font)
	elif paused:
		draw_rect(Rect2(Vector2(-24, -24), Game.ARENA + Vector2(48, 48)), Color(0, 0, 0, 0.6))
		_big_text(font, 320, "PAUSED", 64, PLAYER_COL)
		_big_text(font, 390, "Press P or ESC to resume", 26, Color(1, 1, 1, 0.85))
		_big_text(GameFont.small(), 440, "M: music    V: volume    T: art", 20, Color(1, 1, 1, 0.75))
	_draw_toast(font)


## Which end panel: "home" when the 90 s ran out with hull left, "wreck" when the hull was lost.
func end_kind() -> String:
	return "wreck" if game.hull <= 0 else "home"


func _draw_over(font: Font) -> void:
	if end_kind() == "home":
		_draw_home(font)
	else:
		_draw_wreck(font)


## Time-up panel: the launch hangar again, the drone flies back in (panel 1 in reverse) towing its scrap.
func _draw_home(font: Font) -> void:
	var a := clampf(over_t / 0.6, 0.0, 1.0)
	draw_texture_rect(STORY[0]["tex"], Rect2(Vector2(-24, -24), Game.ARENA + Vector2(48, 48)), false, Color(1, 1, 1, a))
	draw_rect(Rect2(Vector2(-24, -24), Game.ARENA + Vector2(48, 48)), Color(0, 0, 0, 0.2 * a))
	var e := 1.0 - pow(1.0 - clampf(over_t / 2.4, 0.0, 1.0), 3.0)   # eases into the hangar, then hovers
	var at := Vector2(640, 330).lerp(Vector2(640, 225), e) + Vector2(0, sin(over_t * 2.2) * 5.0)
	var size := lerpf(240.0, 165.0, e)
	var n := clampi(game.score, 3, 8)   # a ring of scrap, more for a bigger haul
	for k in n:
		var ang := k * TAU / n + over_t * 1.4
		var sc := Color(1, 1, 1, a)
		if use_art:
			_sprite(TEX_SCRAP, at + Vector2.from_angle(ang) * size * 0.62, size * 0.26, sc)
		else:
			draw_circle(at + Vector2.from_angle(ang) * size * 0.62, size * 0.08, Color(PAD_COL, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if use_art:
		draw_texture_rect(TEX_PLAYER, Rect2(at - Vector2(size, size) / 2.0, Vector2(size, size)), false, Color(1, 1, 1, a))
	else:
		draw_circle(at, size * 0.35, Color(PLAYER_COL, a))
	for i in 9:   # little twinkles around the hangar door
		var tw := fmod(over_t * 1.7 + i * 0.29, 1.0)
		if tw < 0.4:
			var sp := Vector2(640 + sin(i * 2.7) * 300.0, 200 + cos(i * 1.9) * 110.0)
			var r := 3.0 + 4.0 * sin(tw / 0.4 * PI)
			draw_line(sp - Vector2(r, 0), sp + Vector2(r, 0), Color(1, 1, 0.8, a), 2.0)
			draw_line(sp - Vector2(0, r), sp + Vector2(0, r), Color(1, 1, 0.8, a), 2.0)
	draw_rect(Rect2(0, 368, Game.ARENA.x, 252), Color(0, 0, 0, 0.55 * a))   # text band over the busy hangar
	_big_text(font, 420, "RUN COMPLETE", 52, Color(PAD_COL, a))
	_big_text(GameFont.small(), 458, "Time up - your drone made it home", 22, Color(1, 1, 1, 0.85 * a))
	_end_score(font, a)


## Hull-lost panel: the wreck backdrop fades in over the field, the robot sprite drifts apart in two halves.
func _draw_wreck(font: Font) -> void:
	var a := clampf(over_t / 0.6, 0.0, 1.0)
	draw_texture_rect(TEX_OVER, Rect2(Vector2(-24, -24), Game.ARENA + Vector2(48, 48)), false, Color(1, 1, 1, a))
	draw_rect(Rect2(Vector2(-24, -24), Game.ARENA + Vector2(48, 48)), Color(0, 0, 0, 0.25 * a))
	var c := Vector2(640, 220)
	var apart := 60.0 * (1.0 - exp(-over_t / 1.5))   # eases out, never flies off
	var size := 260.0
	var spin := 0.12 * over_t + 0.03 * sin(over_t * 1.3)
	for side in [-1, 1]:
		var src := Rect2(0 if side < 0 else 32, 0, 32, 64)
		var at := c + Vector2(side * (size * 0.25 + apart), sin(over_t * 0.9 + side) * 6.0 + side * apart * 0.3)
		draw_set_transform(at, side * spin, Vector2.ONE)
		var tint := Color(0.75, 0.7, 0.7, a)
		if use_art:
			draw_texture_rect_region(TEX_PLAYER, Rect2(-size * 0.25, -size * 0.5, size * 0.5, size), src, tint)
		else:
			draw_rect(Rect2(-size * 0.25, -size * 0.5, size * 0.5, size), Color(PLAYER_COL, a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	for i in 7:   # sparks flicker along the break
		var on := fmod(over_t * 3.0 + i * 0.37, 1.0) < 0.35
		if on:
			var sp := c + Vector2(sin(i * 2.1 + over_t) * 18.0, -80.0 + i * 26.0)
			draw_circle(sp, 3.5 + (i % 3), Color(1.0, 0.85 - i * 0.05, 0.3, a))
	_big_text(font, 420, "HULL DESTROYED", 52, Color(MINE_COL, a))
	_big_text(GameFont.small(), 458, "Your drone broke apart in the minefield", 22, Color(1, 1, 1, 0.85 * a))
	_end_score(font, a)


## Score, best and replay lines shared by both end panels.
func _end_score(font: Font, a: float) -> void:
	_big_text(font, 500, "Banked scrap: %d" % game.score, 32, Color(1, 1, 1, a))
	if new_best:
		_big_text(font, 545, "NEW BEST!", 30, Color(PAD_COL, a))
	else:
		_big_text(font, 545, "Best: %d" % best.best, 24, Color(1, 1, 1, 0.8 * a))
	_big_text(font, 590, "Press R to play again", 24, Color(1, 1, 1, 0.75 * a))


## Centred text with a dark outline (reads over the story art).
func _big_text(font: Font, y: float, text: String, size: int, col: Color) -> void:
	draw_string_outline(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, Game.ARENA.x, size, maxi(4, size / 7), Color(0, 0, 0, 0.8 * col.a))
	draw_string(font, Vector2(0, y), text, HORIZONTAL_ALIGNMENT_CENTER, Game.ARENA.x, size, col)


## One story panel: the scene, the real robot acting it out, and a caption band.
func _draw_story(font: Font) -> void:
	var page: Dictionary = STORY[story_page]
	draw_texture_rect(page["tex"], Rect2(Vector2.ZERO, Game.ARENA), false)
	var t := story_t
	var bob := Vector2(0, sin(t * 2.2) * 6.0)
	match story_page:
		0:   # flies out of the hangar toward you
			var e := 1.0 - pow(1.0 - clampf(t / 1.8, 0.0, 1.0), 3.0)
			_story_robot(Vector2(640, 420).lerp(Vector2(640, 320), e) + bob * e, lerpf(60.0, 200.0, e))
		1:   # weaves through the minefield
			var at := Vector2(640 + 260.0 * sin(t * 1.2), 290 + 45.0 * sin(t * 2.4))
			_story_robot(at, 170.0, 0.25 * cos(t * 1.2))
		2:   # the four power-ups float around it
			var kinds: Array[String] = ["shield", "wide", "pulse", "boost"]
			for i in 4:
				var p := Vector2(250 + i * 260.0, 150 + (90.0 if i in [0, 3] else 0.0)) + Vector2(0, sin(t * 2.0 + i) * 8.0)
				draw_circle(p, 62.0, Color(POWER_COLS[kinds[i]], 0.2))
				_sprite(TEX_POWER[kinds[i]], p, 104.0)
				_big_text_at(font, p + Vector2(0, 92), POWER_LETTER[kinds[i]], 30, POWER_COLS[kinds[i]])
			_story_robot(Vector2(640, 410) + bob, 170.0)
		3:   # tows its scrap home to the pad, then again
			var cycle := fmod(t, 4.2)
			var e := clampf(cycle / 3.4, 0.0, 1.0)
			var at := Vector2(200, 360).lerp(STORY_PAD + Vector2(-150, 0), e * e * (3.0 - 2.0 * e))
			for k in 5:
				var ang := k * TAU / 5.0 + t * 1.6
				_sprite(TEX_SCRAP, at + Vector2.from_angle(ang) * 105.0, 46.0)
			_story_robot(at + bob, 160.0)
	# Caption band.
	draw_rect(Rect2(0, 548, Game.ARENA.x, 172), Color(0, 0, 0, 0.72))
	draw_string(font, Vector2(48, 596), page["title"], HORIZONTAL_ALIGNMENT_LEFT, -1, 36, PLAYER_COL)
	for i in page["lines"].size():
		_small_text(Vector2(48, 638 + i * 30), page["lines"][i], 22, Color(1, 1, 1, 0.95 if i == 0 else 0.85))
	_small_text(Vector2(48, 708), "SPACE or RIGHT: next     LEFT: back     ESC: skip", 18, Color(1, 1, 1, 0.65))
	for i in STORY.size():   # page dots
		var dc := Vector2(Game.ARENA.x - 48 - (STORY.size() - 1 - i) * 22.0, 590)
		if i == story_page:
			draw_circle(dc, 6.0, PLAYER_COL)
		else:
			draw_arc(dc, 6.0, 0, TAU, 16, Color(1, 1, 1, 0.5), 2.0)
	_small_text(Vector2(0, 708), "%d / %d" % [story_page + 1, STORY.size()], 18, Color(1, 1, 1, 0.65), HORIZONTAL_ALIGNMENT_RIGHT, Game.ARENA.x - 40)


func _big_text_at(font: Font, at: Vector2, text: String, size: int, col: Color) -> void:
	draw_string_outline(font, at + Vector2(-60, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 120, size, 4, Color(0, 0, 0, 0.8))
	draw_string(font, at + Vector2(-60, 0), text, HORIZONTAL_ALIGNMENT_CENTER, 120, size, col)


## The real player sprite (or its placeholder) at a story size, optionally tilted.
func _story_robot(at: Vector2, size: float, tilt: float = 0.0) -> void:
	draw_set_transform(at, tilt, Vector2.ONE)
	if use_art:
		draw_texture_rect(TEX_PLAYER, Rect2(-size / 2.0, -size / 2.0, size, size), false)
	else:
		draw_circle(Vector2.ZERO, size * 0.35, PLAYER_COL)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Title screen over the frozen field: name, rule, controls, best score.
func _draw_title(font: Font) -> void:
	# The last story panel: the hangar again, the drone waiting at the door.
	draw_texture_rect(STORY[0]["tex"], Rect2(Vector2.ZERO, Game.ARENA), false, Color(0.55, 0.55, 0.6))
	_story_robot(Vector2(640, 350) + Vector2(0, sin(story_t * 2.2) * 6.0), 160.0)
	_big_text(font, 170, "MAGNET SCRAPPER", 72, PLAYER_COL)
	if best.best > 0:
		_big_text(font, 470, "Best: %d" % best.best, 28, PAD_COL)
	var a := 0.55 + 0.45 * sin(Time.get_ticks_msec() / 300.0)
	_big_text(font, 540, "Press SPACE to start", 36, Color(1, 1, 1, a))
	_big_text(GameFont.small(), 690, "P / ESC: pause    M: music    V: volume    T: art", 19, Color(1, 1, 1, 0.75))


## A line in the clean font with a dark outline (story captions, controls).
func _small_text(at: Vector2, text: String, size: int, col: Color, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1) -> void:
	var f := GameFont.small()
	draw_string_outline(f, at, text, align, width, size, 4, Color(0, 0, 0, 0.85 * col.a))
	draw_string(f, at, text, align, width, size, col)


## One HUD label at x on the top line; returns the x where it ends.
func _hud_text(font: Font, x: float, text: String) -> float:
	draw_string_outline(font, Vector2(x, 38), text, HORIZONTAL_ALIGNMENT_LEFT, -1, HUD_SIZE, 5, HUD_OUTLINE)
	draw_string(font, Vector2(x, 38), text, HORIZONTAL_ALIGNMENT_LEFT, -1, HUD_SIZE)
	return x + font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, HUD_SIZE).x


## Draws a texture centred on `at`, scaled to `size` px wide (square sprites).
func _sprite(tex: Texture2D, at: Vector2, size: float, tint: Color = Color.WHITE) -> void:
	draw_texture_rect(tex, Rect2(at - Vector2(size, size) / 2.0, Vector2(size, size)), false, tint)

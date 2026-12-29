class_name Sfx
extends Node
## Sound effects (assets/sfx, made with ElevenLabs). Call on_step() after game.step(), like Fx.
## One-shots play from game.events; the hum loops while the magnet is on.

const PICKUP_GAP: float = 0.06   # s; several pickups in a burst play as one clink
const HUM_FADE: float = 120.0    # dB per s: the hum fades in/out in ~0.25 s instead of a hard cut
const HUM_DB: float = -10.0
const OFF_DB: float = -40.0
const ALIAS: Dictionary = {   # event -> [sound, pitch]
	"power_shield": ["bank", 1.4], "power_wide": ["bank", 1.4], "power_pulse": ["boom", 1.8],
	"power_boost": ["bank", 1.8],
	"shield": ["boom", 1.5],
}

var enabled: bool = true
var _players: Dictionary = {}    # event name -> AudioStreamPlayer
var _hum: AudioStreamPlayer
var _ui: Dictionary = {}         # "pause" / "resume" blips and the end jingles (tools/make_blips.py)
var _pickup_cool: float = 0.0
var last_end: String = ""        # for tests: the end jingle picked ("end_home" time up / "end_wreck" hull lost)


func _init() -> void:
	for n in ["pickup", "bank", "boom"]:
		var p := AudioStreamPlayer.new()
		p.stream = load("res://assets/sfx/%s.mp3" % n)
		p.volume_db = -4.0 if n == "pickup" else 0.0
		add_child(p)
		_players[n] = p
	_hum = AudioStreamPlayer.new()
	var s := load("res://assets/sfx/hum.mp3") as AudioStreamMP3
	s.loop = true
	_hum.stream = s
	_hum.volume_db = OFF_DB
	add_child(_hum)
	for n in ["pause", "resume", "end_home", "end_wreck"]:
		var u := AudioStreamPlayer.new()
		u.stream = load("res://assets/sfx/%s.wav" % n)
		u.volume_db = -6.0 if n in ["pause", "resume"] else -3.0
		add_child(u)
		_ui[n] = u


func on_step(game: Game, magnet_on: bool, delta: float) -> void:
	_pickup_cool = maxf(_pickup_cool - delta, 0.0)
	var end_sound := ""
	if "end" in game.events:   # which ending: survived the 90 s, or lost the hull
		end_sound = "end_wreck" if game.hull <= 0 else "end_home"
		last_end = end_sound
	if not enabled or not is_inside_tree():  # players can only play inside the scene tree
		_hum.stop()
		return
	for e in game.events:
		if e == "pickup":
			if _pickup_cool > 0.0:
				continue
			_pickup_cool = PICKUP_GAP
			_players[e].pitch_scale = randf_range(0.92, 1.08)
		elif e == "bank" or e == "boom":
			_players[e].pitch_scale = 1.0
		elif ALIAS.has(e):  # power-up events reuse a sound at another pitch
			var p: AudioStreamPlayer = _players[ALIAS[e][0]]
			p.pitch_scale = ALIAS[e][1]
			p.play()
			continue
		if _players.has(e):
			_players[e].play()
	if end_sound != "":
		_ui[end_sound].play()
	# Hum: fade toward HUM_DB while the magnet is on, toward silence when off.
	var target := HUM_DB if magnet_on and not game.over else OFF_DB
	_hum.volume_db = move_toward(_hum.volume_db, target, HUM_FADE * delta)
	if _hum.volume_db > OFF_DB + 0.5 and not _hum.playing:
		_hum.play()
	elif _hum.volume_db <= OFF_DB + 0.5 and _hum.playing:
		_hum.stop()


## A menu sound (pause / resume), not tied to game events.
func play_ui(n: String) -> void:
	if enabled and is_inside_tree() and _ui.has(n):
		_ui[n].play()


func clear() -> void:
	for p in _players.values():
		p.stop()
	for u in _ui.values():
		u.stop()
	_hum.stop()
	_hum.volume_db = OFF_DB
	_pickup_cool = 0.0


## Closing the window mid-sound may leave playbacks alive at exit; stop them here.
func _exit_tree() -> void:
	clear()


## For tests: which one-shot players exist and loaded a stream.
func loaded() -> Array:
	var out: Array = []
	for n in _players:
		if _players[n].stream != null:
			out.append(n)
	if _hum.stream != null:
		out.append("hum")
	for n in _ui:
		if _ui[n].stream != null:
			out.append(n)
	return out

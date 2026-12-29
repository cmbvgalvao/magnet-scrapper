class_name Music
extends Node
## Background music: one seeded chiptune loop (tools/make_music.py -> assets/music/loop.wav).
## Call on_step() every frame, on every screen. Fades in, ducks on the end screen, pauses when muted (M);
## V picks Low/Medium/High.

const LEVEL_DB: Array[float] = [-20.0, -12.0, -6.0]   # V key: Low, Medium, High
const LEVEL_NAMES: Array[String] = ["LOW", "MEDIUM", "HIGH"]
const DUCK: float = 8.0           # dB quieter on the end screen
const OFF_DB: float = -45.0
const FADE: float = 40.0          # dB per s: ~0.8 s fade in/out

var on: bool = true               # the player's M setting (main loads/saves it via HighScore)
var level: int = 1                # the player's V setting, index into LEVEL_DB
var enabled: bool = true          # false in screenshot mode and tests
var player: AudioStreamPlayer


func _init() -> void:
	player = AudioStreamPlayer.new()
	var s := load("res://assets/music/loop.wav") as AudioStreamWAV
	s.loop_mode = AudioStreamWAV.LOOP_FORWARD
	s.loop_begin = 0
	s.loop_end = int(round(s.get_length() * s.mix_rate))
	player.stream = s
	player.volume_db = OFF_DB
	add_child(player)


func on_step(delta: float, ducked: bool) -> void:
	if not enabled or not is_inside_tree():
		player.stop()
		return
	var target := (LEVEL_DB[level] - (DUCK if ducked else 0.0)) if on else OFF_DB
	player.volume_db = move_toward(player.volume_db, target, FADE * delta)
	if on:
		if player.stream_paused:
			player.stream_paused = false
		elif not player.playing:
			player.play()
	elif player.volume_db <= OFF_DB + 0.5:
		player.stream_paused = true   # keeps its place for when M turns it back on


## Stops at once. Main calls it on the window close, then waits before quitting so the
## audio thread releases the playback (else "ObjectDB instances leaked" at exit).
func stop_now() -> void:
	player.stop()


func _exit_tree() -> void:
	player.stop()
	player.stream = null   # a playing WAV otherwise shows as a leaked resource at exit

extends SceneTree
## Headless checks for the background music. Run: <godot> --headless --path . --script res://tests/music_test.gd
## The loop loads and loops seamlessly; Music fades in, ducks on the end screen, fades out and pauses when muted;
## M toggles it on any screen, V cycles Low/Medium/High; both are saved next to the best score (and survive a new best).
## Closing the window stops the sounds and waits before quitting, so the audio thread lets go of the playing loop.

const DT: float = 1.0 / 60.0
const TEST_PATH: String = "user://test_music.cfg"

var fails: int = 0


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.pressed = true
	return e


func _initialize() -> void:
	test_setting()
	await test_music_node()
	await test_main_m_key()
	HighScore.new(TEST_PATH).reset()
	print("music_test: %d failed" % fails)
	quit(1 if fails > 0 else 0)


func test_setting() -> void:
	var h := HighScore.new(TEST_PATH)
	h.reset()
	check(h.music_on, "music is on by default")
	check(h.music_level == 1, "volume defaults to Medium")
	h.set_music_level(2)
	check(HighScore.new(TEST_PATH).music_level == 2, "volume High survives a reload")
	h.set_music(false)
	check(not HighScore.new(TEST_PATH).music_on, "music off survives a reload")
	check(h.submit(12), "a new best still saves")
	var again := HighScore.new(TEST_PATH)
	check(again.best == 12 and not again.music_on and again.music_level == 2, "a new best keeps the music settings (best %d)" % again.best)
	h.set_music(true)
	check(HighScore.new(TEST_PATH).best == 12, "changing the setting keeps the best score")
	h.reset()


func test_music_node() -> void:
	var m := Music.new()
	root.add_child(m)
	await process_frame
	var s := m.player.stream as AudioStreamWAV
	check(s != null, "loop.wav loads as an AudioStreamWAV")
	check(s != null and s.loop_mode == AudioStreamWAV.LOOP_FORWARD, "the loop is set to repeat")
	check(s != null and absf(s.get_length() - 29.09) < 0.1, "the loop is ~29 s (%.2f s)" % (s.get_length() if s else 0.0))
	check(m.player.volume_db <= Music.OFF_DB + 0.5, "starts silent")
	for i in 120:
		m.on_step(DT, false)
	check(is_equal_approx(m.player.volume_db, Music.LEVEL_DB[1]) and m.player.playing, "fades in to play volume (%.1f dB)" % m.player.volume_db)
	for i in 120:
		m.on_step(DT, true)
	check(is_equal_approx(m.player.volume_db, Music.LEVEL_DB[1] - Music.DUCK), "ducks on the end screen (%.1f dB)" % m.player.volume_db)
	m.level = 2
	for i in 120:
		m.on_step(DT, false)
	check(is_equal_approx(m.player.volume_db, Music.LEVEL_DB[2]), "High is louder (%.1f dB)" % m.player.volume_db)
	m.level = 0
	for i in 120:
		m.on_step(DT, true)
	check(is_equal_approx(m.player.volume_db, Music.LEVEL_DB[0] - Music.DUCK), "Low ducks below Low (%.1f dB)" % m.player.volume_db)
	check(Music.LEVEL_DB[0] < Music.LEVEL_DB[1] and Music.LEVEL_DB[1] < Music.LEVEL_DB[2], "Low < Medium < High")
	m.level = 1
	m.on = false
	for i in 120:
		m.on_step(DT, false)
	check(m.player.volume_db <= Music.OFF_DB + 0.5 and m.player.stream_paused, "muting fades out and pauses")
	m.on = true
	m.on_step(DT, false)
	check(m.player.playing and not m.player.stream_paused, "unmuting resumes")
	m.enabled = false
	m.on_step(DT, false)
	check(not m.player.playing, "disabled (shots/tests) stops it")
	m.queue_free()
	await process_frame


func test_main_m_key() -> void:
	var node: Node = load("res://scenes/main.tscn").instantiate()
	node.best = HighScore.new(TEST_PATH)
	node.best.reset()
	root.add_child(node)
	await process_frame
	node.sfx.enabled = false
	check(node.music.on, "main starts with music on (saved default)")
	node._unhandled_input(key(KEY_M))
	check(not node.music.on and not node.best.music_on, "M on the title mutes and saves it")
	check(node.screen != "play", "M doesn't start a run")
	node._unhandled_input(key(KEY_SPACE))
	node._unhandled_input(key(KEY_M))
	check(node.music.on and HighScore.new(TEST_PATH).music_on, "M during a run unmutes and saves it")
	node._unhandled_input(key(KEY_V))
	check(node.music.level == 2 and HighScore.new(TEST_PATH).music_level == 2, "V steps Medium -> High and saves it")
	check(node.toast_text == "MUSIC: HIGH" and node.toast_left > 0.0, "V shows the new level on screen")
	node._unhandled_input(key(KEY_V))
	check(node.music.level == 0, "V wraps High -> Low")
	node._unhandled_input(key(KEY_V))
	check(node.music.level == 1, "V steps Low -> Medium")
	check(not get_root().get_tree().auto_accept_quit, "main handles the window close itself")
	node.sfx.enabled = true
	node.music.enabled = true
	node._process(DT)
	node.on_close_request()
	check(not node.music.player.playing and not node.sfx._hum.playing, "closing stops music and sounds before quitting")
	node.music.enabled = false
	node.queue_free()
	await process_frame

extends SceneTree
## Headless checks for the story, pause and end screens. Run: <godot> --headless --path . --script res://tests/story_test.gd
## Story intro (4 panels, then the "press SPACE" panel), replays skip the story, pause (P / Esc) with
## its own sounds, and the story / game-over art.

const DT: float = 1.0 / 60.0
const TEST_PATH: String = "user://test_best7.cfg"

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
	test_assets()
	await test_story()
	await test_pause()
	HighScore.new(TEST_PATH).reset()
	print("story_test: %d failed" % fails)
	quit(1 if fails > 0 else 0)


func test_assets() -> void:
	for n in ["story_1_launch", "story_2_mines", "story_3_powerups", "story_4_bank", "gameover"]:
		var t := load("res://assets/story/%s.png" % n) as Texture2D
		check(t != null and t.get_width() == 320 and t.get_height() == 180, "%s loads at 320x180 (drawn 4x)" % n)
	for n in ["pause", "resume"]:
		var s := load("res://assets/sfx/%s.wav" % n) as AudioStreamWAV
		check(s != null and s.get_length() > 0.1 and s.get_length() < 0.5, "%s blip loads (%.2f s)" % [n, s.get_length() if s else 0.0])
	var sfx := Sfx.new()
	check("pause" in sfx.loaded() and "resume" in sfx.loaded(), "Sfx loads the pause and resume blips")
	sfx.free()


func make() -> Node:
	var node: Node = load("res://scenes/main.tscn").instantiate()
	node.best = HighScore.new(TEST_PATH)
	node.best.reset()
	root.add_child(node)
	return node


func test_story() -> void:
	var node := make()
	await process_frame
	node.sfx.enabled = false
	check(node.screen == "story" and node.story_page == 0, "the game opens on story panel 1")
	check(node.STORY.size() == 4, "the story has 4 panels")
	var t0: float = node.game.time_left
	for i in 20:
		node._process(DT)
	check(node.game.time_left == t0, "the run doesn't tick during the story")
	node._unhandled_input(key(KEY_SPACE))
	check(node.screen == "story" and node.story_page == 1, "Space turns to panel 2")
	node._unhandled_input(key(KEY_RIGHT))
	check(node.story_page == 2, "Right arrow turns the page too")
	node._unhandled_input(key(KEY_LEFT))
	check(node.story_page == 1, "Left arrow goes back a page")
	node._unhandled_input(key(KEY_LEFT))
	node._unhandled_input(key(KEY_LEFT))
	check(node.story_page == 0, "Left on panel 1 stays on panel 1")
	for i in 4:
		node._unhandled_input(key(KEY_SPACE))
	check(node.screen == "title", "after panel 4, Space shows the 'press SPACE' panel")
	node._unhandled_input(key(KEY_SPACE))
	check(node.screen == "play", "Space on the last panel starts the run")

	node.game.time_left = DT / 2.0
	node._process(DT)
	check(node.game.over, "the run ends")
	check(node.end_kind() == "home", "time up (hull left) shows the 'run complete' home panel, not the wreck")
	check(node.sfx.last_end == "end_home", "time up picks the run-complete fanfare (%s)" % node.sfx.last_end)
	for i in 30:
		node._process(DT)
	check(node.over_t > 0.4, "the end screen animates (%.2f s)" % node.over_t)
	check(node.sfx.last_end == "end_home", "the fanfare is picked once, not every frame")
	node.game.hull = 0
	check(node.end_kind() == "wreck", "losing the last hull point shows the wreck panel")
	var g := Game.new(3)
	g.hull = 1
	g.step(DT)
	g.hull = 0
	g.step(DT)
	check(g.over and "end" in g.events, "a hull death ends the run with an 'end' event")
	node.sfx.on_step(g, false, DT)
	check(node.sfx.last_end == "end_wreck", "a hull death picks the wreck jingle (%s)" % node.sfx.last_end)
	for n in ["end_home", "end_wreck"]:
		var s := load("res://assets/sfx/%s.wav" % n) as AudioStreamWAV
		check(s != null and s.get_length() > 0.5 and s.get_length() < 2.5, "%s jingle loads (%.2f s)" % [n, s.get_length() if s else 0.0])
	node._unhandled_input(key(KEY_R))
	check(node.screen == "title", "a replay (R) goes straight to the 'press SPACE' panel, no story")
	node.queue_free()
	await process_frame

	node = make()
	await process_frame
	node.sfx.enabled = false
	node._unhandled_input(key(KEY_ESCAPE))
	check(node.screen == "title", "Esc skips the story to the last panel")
	node.queue_free()
	await process_frame


func test_pause() -> void:
	var node := make()
	await process_frame
	node.sfx.enabled = false
	node._unhandled_input(key(KEY_ESCAPE))
	node._unhandled_input(key(KEY_SPACE))
	check(node.screen == "play" and not node.paused, "a run starts unpaused")
	node._unhandled_input(key(KEY_P))
	check(node.paused, "P pauses")
	check(node.last_ui_sound == "pause", "pausing plays the pause sound")
	var t0: float = node.game.time_left
	for i in 30:
		node._process(DT)
	check(node.game.time_left == t0, "the run is frozen while paused")
	node._unhandled_input(key(KEY_P))
	check(not node.paused and node.last_ui_sound == "resume", "P again resumes, with the resume sound")
	node._process(DT)
	check(node.game.time_left < t0, "the run ticks again after resuming")
	node._unhandled_input(key(KEY_ESCAPE))
	check(node.paused, "Esc pauses too")
	node._unhandled_input(key(KEY_ESCAPE))
	check(not node.paused, "Esc resumes")
	node._unhandled_input(key(KEY_P))
	node._unhandled_input(key(KEY_R))
	check(node.screen == "play" and node.paused, "R does nothing while paused mid-run")
	node._unhandled_input(key(KEY_P))
	node.game.time_left = DT / 2.0
	node._process(DT)
	node._unhandled_input(key(KEY_P))
	check(not node.paused, "no pausing on the end screen")
	node._unhandled_input(key(KEY_R))
	node._unhandled_input(key(KEY_SPACE))
	check(node.screen == "play" and not node.paused, "a new run starts unpaused")
	node.queue_free()
	await process_frame

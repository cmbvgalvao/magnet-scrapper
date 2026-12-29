extends SceneTree
## Headless checks for the title screen and high score. Run: <godot> --headless --path . --script res://tests/title_test.gd
## HighScore keeps the best score in a ConfigFile; main starts on a title screen, Space/Enter starts a run,
## the end of a run submits the score once, R goes back to the title.

const DT: float = 1.0 / 60.0
const TEST_PATH: String = "user://test_best.cfg"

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
	test_highscore()
	await test_main_flow()
	HighScore.new(TEST_PATH).reset()
	print("title_test: %d failed" % fails)
	quit(1 if fails > 0 else 0)


func test_highscore() -> void:
	var h := HighScore.new(TEST_PATH)
	h.reset()
	check(h.best == 0, "no saved file: best is 0")
	check(not h.submit(0), "a 0 score is not a new best")
	check(h.submit(5) and h.best == 5, "5 is a new best")
	check(not h.submit(3) and h.best == 5, "3 is not a new best")
	check(not h.submit(5), "a tie is not a new best")
	check(HighScore.new(TEST_PATH).best == 5, "the best score survives a reload")
	h.reset()
	check(HighScore.new(TEST_PATH).best == 0, "reset clears the saved best")


func test_main_flow() -> void:
	var node: Node = load("res://scenes/main.tscn").instantiate()
	node.best = HighScore.new(TEST_PATH)
	node.best.reset()
	root.add_child(node)
	await process_frame
	node.sfx.enabled = false
	check(node.screen == "story", "the game opens on the story")
	node._unhandled_input(key(KEY_ESCAPE))
	check(node.screen == "title", "Esc skips the story to the title panel")
	var t0: float = node.game.time_left
	for i in 30:
		node._process(DT)
	check(node.game.time_left == t0, "the run doesn't tick on the title screen")
	node._unhandled_input(key(KEY_R))
	check(node.screen == "title", "R does nothing on the title screen")

	node._unhandled_input(key(KEY_SPACE))
	check(node.screen == "play", "Space starts a run")
	check(node.game.time_left == Game.RUN_TIME and not node.game.over, "the run starts fresh")
	node._process(DT)
	check(node.game.time_left < Game.RUN_TIME, "the run ticks once playing")

	node.game.score = 7
	node.game.time_left = DT / 2.0
	node._process(DT)
	check(node.game.over, "the run ends when time runs out")
	check(node.new_best and node.best.best == 7, "the end submits the score: new best 7")
	node.game.score = 9   # a later frame on the end screen must not submit again
	node._process(DT)
	check(node.best.best == 7, "the score is submitted only once per run")

	node._unhandled_input(key(KEY_R))
	check(node.screen == "title", "R on the end screen goes back to the title")
	node._unhandled_input(key(KEY_ENTER))
	check(node.screen == "play" and not node.new_best, "Enter also starts a run; new-best flag cleared")
	node.game.score = 4
	node.game.time_left = DT / 2.0
	node._process(DT)
	check(node.game.over and not node.new_best and node.best.best == 7, "a lower score is not a new best")
	node.queue_free()
	await process_frame

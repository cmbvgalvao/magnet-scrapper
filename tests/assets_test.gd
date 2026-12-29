extends SceneTree
## Headless checks for the assets. Run: <godot> --headless --path . --script res://tests/assets_test.gd
## Sprites load at their sizes; Sfx loads all four sounds, loops the hum, fades it with the magnet.

const DT: float = 1.0 / 60.0

var fails: int = 0


func check(ok: bool, what: String) -> void:
	print(("PASS " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _initialize() -> void:
	var sizes := {"player": 64, "scrap": 32, "mine": 32, "pad": 128,
		"power_shield": 32, "power_wide": 32, "power_pulse": 32, "power_boost": 32, "hull": 32}
	for n in sizes:
		var t := load("res://assets/sprites/%s.png" % n) as Texture2D
		check(t != null and t.get_width() == sizes[n] and t.get_height() == sizes[n], "sprite %s loads at %dpx" % [n, sizes[n]])

	var bg := load("res://assets/sprites/bg.png") as Texture2D
	check(bg != null and bg.get_width() * 4 == 1328 and bg.get_height() * 4 == 768, "background covers the arena + shake margin at 4x")
	var img := bg.get_image() if bg else null
	var lums: Array[float] = []
	if img:
		for y in img.get_height():
			for x in img.get_width():
				lums.append(img.get_pixel(x, y).get_luminance())
	lums.sort()
	var p99: float = lums[int(lums.size() * 0.99)] if img else 1.0
	check(img != null and p99 < 0.25, "background stays dark so sprites read (99%% of pixels under 0.25, p99 %.2f)" % p99)

	var f := GameFont.font()
	check(f != null and f != ThemeDB.fallback_font, "the HUD uses the Pixelify Sans game font")
	check(f != null and f.get_string_size("SCORE 18", HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x > 40.0, "the game font measures text")
	check(GameFont.font() == f, "the game font is loaded once and shared")
	check(GameFont.small() != null and GameFont.small() != f, "long lines use a separate clean font")
	# Readability: no pixel-font text under MIN_PIXEL_SIZE, no clean-font text under 17 px (scans the draw calls).
	var tiny: Array[String] = []
	var scanned := 0
	for path in ["res://scripts/main.gd", "res://scripts/fx.gd"]:
		var src := FileAccess.get_file_as_string(path).split("\n")
		# Outline calls end "..., size, width, colour)"; plain ones "..., size, colour)". Non-literal sizes are skipped.
		var re_out := RegEx.create_from_string("draw_string_outline\\(font,.*, ([^,]+), [^,]+, (?:Color|HUD_OUTLINE)")
		var re_pix := RegEx.create_from_string("(?:draw_string|_big_text)\\(font,.*, ([^,]+), (?:Color|PAD_COL|POWER|pc|col|PLAYER)")
		var re_small := RegEx.create_from_string("(?:_small_text\\(.*?\", |_big_text\\(GameFont\\.small\\(\\), \\d+, .*?\", )(\\d+),")
		for i in src.size():
			var mm: RegExMatch = re_out.search(src[i]) if "draw_string_outline" in src[i] else re_pix.search(src[i])
			if mm != null and mm.get_string(1).strip_edges().is_valid_int():
				scanned += 1
				if int(mm.get_string(1)) < GameFont.MIN_PIXEL_SIZE:
					tiny.append("%s:%d pixel %s" % [path.get_file(), i + 1, mm.get_string(1)])
			for ms in re_small.search_all(src[i]):
				scanned += 1
				if int(ms.get_string(1)) < 17:
					tiny.append("%s:%d clean %s" % [path.get_file(), i + 1, ms.get_string(1)])
	check(scanned >= 25 and tiny.is_empty(), "no text too small to read (%d draw calls scanned; too small: %s)" % [scanned, tiny])

	var sfx := Sfx.new()
	root.add_child(sfx)
	await process_frame   # in _initialize the node only enters the tree on the next frame
	check(sfx.is_inside_tree(), "sfx node is in the scene tree")
	var got := sfx.loaded()
	got.sort()
	check(got == ["bank", "boom", "end_home", "end_wreck", "hum", "pause", "pickup", "resume"], "all eight sounds load (%s)" % [got])
	var hum := load("res://assets/sfx/hum.mp3") as AudioStreamMP3
	check(hum != null and hum.get_length() > 5.0, "hum is a long loop source (%.1f s)" % (hum.get_length() if hum else 0.0))

	var g := Game.new(1)
	g.auto_spawn = false
	g.clear_field()
	for i in 30:   # 0.5 s with the magnet on: hum fades up to its level
		g.step(DT, Vector2.ZERO, true)
		sfx.on_step(g, true, DT)
	check(is_equal_approx(sfx._hum.volume_db, Sfx.HUM_DB), "hum fades in with the magnet (%.1f dB)" % sfx._hum.volume_db)
	for i in 30:
		g.step(DT, Vector2.ZERO, false)
		sfx.on_step(g, false, DT)
	check(sfx._hum.volume_db <= Sfx.OFF_DB + 0.5 and not sfx._hum.playing, "hum fades out and stops when the magnet is off")

	g.events.assign(["pickup", "pickup", "pickup"])
	sfx.on_step(g, false, DT)
	check(sfx._pickup_cool > 0.0, "a pickup burst starts the clink cooldown")
	g.events.assign(["boom", "bank", "end"])
	sfx.on_step(g, false, DT)   # must not error on events without a sound ("end")
	check(true, "boom/bank/end events play without errors")

	sfx.enabled = false
	sfx.on_step(g, true, DT)
	check(not sfx._hum.playing, "disabled sfx stays silent (screenshot mode)")

	sfx.clear()  # stop playing one-shots, then free, so nothing leaks at exit
	await process_frame
	sfx.free()
	print("assets_test: %d failed" % fails)
	quit(1 if fails > 0 else 0)

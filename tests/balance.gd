extends SceneTree
## Balance sweep: two scripted bots play 20 seeds each; prints score and survival.
## Run: <godot> --headless --path . --script res://tests/balance.gd   (always exit 0; read the numbers)

const DT: float = 1.0 / 60.0
const SEEDS: int = 20


## greedy: magnet on until it carries `cap`, then banks. careful: also turns the magnet off when a mine is near
## and steers away from mines closer than 110 px (a rough stand-in for a person dodging).
## react > 0: the bot only re-decides every `react` seconds (a person's reaction time), holding its last input between.
func play(seed_value: int, cap: int, careful: bool, react: float = 0.0) -> Dictionary:
	var g := Game.new(seed_value)
	var hits := 0
	var wait := 0.0
	var held_move := Vector2.ZERO
	var held_magnet := false
	while not g.over:
		wait -= DT
		if react > 0.0 and wait > 0.0:
			g.step(DT, held_move, held_magnet)
			if "boom" in g.events:
				hits += 1
			continue
		wait = react
		var target: Vector2 = Game.PAD if g.carried >= cap or g.scrap.is_empty() else _nearest(g.player, g.scrap)
		var magnet := g.carried < cap
		if careful:
			for m in g.mines:
				if m.pos.distance_to(g.player) < Game.MAGNET_R + 30.0:
					magnet = false
		var dir := target - g.player
		var move := dir.normalized() if dir.length() > 4.0 else Vector2.ZERO
		if careful:
			for m in g.mines:
				var away := g.player - m.pos
				if away.length() < 110.0:
					move += away.normalized() * 2.0 * (1.0 - away.length() / 110.0)
		held_move = move.normalized() if move.length() > 0.01 else Vector2.ZERO
		held_magnet = magnet
		g.step(DT, held_move, held_magnet)
		if "boom" in g.events:
			hits += 1
	return {"score": g.score, "died": g.hull <= 0, "left": g.time_left, "hits": hits}


func _nearest(p: Vector2, pts: Array[Vector2]) -> Vector2:
	var best := pts[0]
	for q in pts:
		if q.distance_to(p) < best.distance_to(p):
			best = q
	return best


func _initialize() -> void:
	for bot in [["greedy", 5, false, 0.0], ["careful", 5, true, 0.0], ["human", 5, true, 0.3]]:
		var score := 0.0
		var deaths := 0
		var left := 0.0
		var hits := 0
		for s in SEEDS:
			var r := play(100 + s, bot[1], bot[2], bot[3])
			score += r.score
			hits += r.hits
			if r.died:
				deaths += 1
				left += r.left
		print("%s: mean score %.1f, hits/run %.2f, died %d/%d, mean time left at death %.1f s" % [bot[0], score / SEEDS, float(hits) / SEEDS, deaths, SEEDS, left / maxf(deaths, 1)])
	quit(0)

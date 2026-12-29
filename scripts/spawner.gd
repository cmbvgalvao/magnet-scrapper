class_name Spawner
## Difficulty ramp.
## game.gd asks these once per step; `elapsed` is seconds since the run started (0..RUN_TIME).
## Pure functions of elapsed time, so runs stay seeded and the tests can call them directly.
## The ramp moves in clear steps: at each time in STEP_TIMES one more mine joins the field
## and the drift goes up one notch, so the player can feel each escalation.

# --- Ramp tuning ---
const START_MINES: int = 3       # mines at the start (the old fixed count was 5)
const STEP_TIMES: Array[float] = [30.0, 45.0, 55.0, 63.0, 70.0]  # s: one more mine at each (gaps 30, 15, 10, 8, 7: the tempo speeds up)
const DRIFT_START: float = 0.8   # drift multiplier at the start (calm first half-minute)
const DRIFT_END: float = 1.3     # drift multiplier after the last step
const MAX_MINES: int = START_MINES + 5  # keep in step with STEP_TIMES.size()


## Ramp level: 0 at the start, STEP_TIMES.size() after the last step.
static func level(elapsed: float) -> int:
	var n := 0
	for t in STEP_TIMES:
		if elapsed >= t:
			n += 1
	return n


## How many mines the field should hold at this point of the run.
static func mine_count(elapsed: float) -> int:
	return START_MINES + level(elapsed)


## Multiplier on mine drift speed (new mines spawn at this speed; fast mines calm back to it).
static func drift_scale(elapsed: float) -> float:
	return lerpf(DRIFT_START, DRIFT_END, float(level(elapsed)) / float(STEP_TIMES.size()))

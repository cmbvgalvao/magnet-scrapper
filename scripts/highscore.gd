class_name HighScore
extends RefCounted
## The best banked score and the music setting, kept in a ConfigFile under user:// (tests pass their own path).

var path: String
var best: int = 0
var music_on: bool = true
var music_level: int = 1          # 0 Low, 1 Medium, 2 High


func _init(file_path: String = "user://best.cfg") -> void:
	path = file_path
	var c := ConfigFile.new()
	if c.load(path) == OK:
		best = int(c.get_value("score", "best", 0))
		music_on = bool(c.get_value("settings", "music", true))
		music_level = clampi(int(c.get_value("settings", "music_level", 1)), 0, 2)


## Saves `score` if it beats the best (a tie doesn't). Returns true for a new best.
func submit(score: int) -> bool:
	if score <= best:
		return false
	best = score
	_save()
	return true


## M key: music on/off, saved with the best score.
func set_music(on: bool) -> void:
	music_on = on
	_save()


## V key: music volume level, saved the same way.
func set_music_level(lv: int) -> void:
	music_level = lv
	_save()


func _save() -> void:
	var c := ConfigFile.new()
	c.set_value("score", "best", best)
	c.set_value("settings", "music", music_on)
	c.set_value("settings", "music_level", music_level)
	c.save(path)


func reset() -> void:
	best = 0
	music_on = true
	music_level = 1
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

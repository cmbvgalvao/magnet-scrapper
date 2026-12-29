class_name GameFont
## The game's fonts: Pixelify Sans (SIL OFL, assets/fonts), semi-bold, for the HUD, labels and headlines;
## small() = Godot's built-in clean sans for long lines (story captions, controls), which read badly in the pixel font.

const PATH: String = "res://assets/fonts/PixelifySans.ttf"
const MIN_PIXEL_SIZE: int = 20   # the pixel font gets muddy below this; smaller text uses small()
const WEIGHT: int = 600   # variable font axis "wght": 400 regular .. 700 bold

static var _font: Font


static func font() -> Font:
	if _font == null:
		var v := FontVariation.new()
		v.base_font = load(PATH)
		v.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("weight"): WEIGHT}
		_font = v
	return _font


## The clean sans (Godot's built-in fallback font, no file needed) for long or small lines.
static func small() -> Font:
	return ThemeDB.fallback_font

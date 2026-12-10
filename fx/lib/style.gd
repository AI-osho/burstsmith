extends RefCounted
## Effect styles. A style fixes the palette roles (core = white-hot, hot, mid, dark, smoke), how bright HDR parts
## get, how strong screen distortion is, and whether shapes come from the painted textures or are procedural.

const STYLES := {
	"ember": {
		"name": "ember",
		"palette": {"core": "#FFF3B0", "hot": "#FFB000", "mid": "#FF5A1F", "dark": "#8C1C13", "smoke": "#4A4A4A"},
		"hdr": 1.0, "distortion": 1.0, "shapes": "painted",
	},
	"arcane": {
		"name": "arcane",
		"palette": {"core": "#F4ECFF", "hot": "#C29BFF", "mid": "#7A4DFF", "dark": "#2B1670", "smoke": "#3D3852"},
		"hdr": 1.0, "distortion": 0.8, "shapes": "painted",
	},
	"life": {
		"name": "life",
		"palette": {"core": "#F2FFE8", "hot": "#9CFF7A", "mid": "#2FD36B", "dark": "#0E5A33", "smoke": "#3E5248"},
		"hdr": 1.0, "distortion": 0.6, "shapes": "painted",
	},
	"holy": {
		"name": "holy",
		"palette": {"core": "#FFFDF0", "hot": "#FFE68A", "mid": "#F5B43A", "dark": "#7A4A12", "smoke": "#5A5248"},
		"hdr": 1.0, "distortion": 0.7, "shapes": "painted",
	},
	"volt": {
		"name": "volt",
		"palette": {"core": "#F4FBFF", "hot": "#FFF06A", "mid": "#3FA9FF", "dark": "#123C8C", "smoke": "#3A4152"},
		"hdr": 1.0, "distortion": 0.9, "shapes": "painted",
	},
}

static func get_style(name: String) -> Dictionary:
	return STYLES.get(name, STYLES.ember).duplicate(true)

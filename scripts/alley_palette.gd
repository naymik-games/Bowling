@tool
class_name AlleyPalette
extends RefCounted

## One place for the alley's colors. The lane and backdrop scripts both read from here.
##
## Change `active_style` at runtime from the Home Screen (or toggle `rebuild_in_editor`
## on the Lane and ally_backdrop nodes to refresh the editor preview).

enum Style { SEVENTIES, FIFTIES }

const DEFAULT_STYLE := Style.FIFTIES

static var active_style: int = DEFAULT_STYLE

static func set_style(style: int) -> void:
	active_style = style

static func get_colors(style: int = -1) -> Dictionary:
	var chosen := active_style if style < 0 else style
	if chosen == Style.FIFTIES:
		return _fifties()
	return _seventies()

# Saturated but earthy: harvest gold, burnt orange, avocado, chocolate, brass.
static func _seventies() -> Dictionary:
	return {
		# Lane / approach
		"lane": Color(0.80, 0.56, 0.26),
		"approach": Color(0.55, 0.33, 0.16),
		"markings": Color(0.22, 0.12, 0.07),
		"foul_line": Color(0.82, 0.28, 0.10),
		"gutter": Color(0.16, 0.10, 0.07),
		"rail": Color(0.62, 0.28, 0.10),
		"rail_metallic": 0.0,
		# How bright the neighbouring (visual-only) lanes are, 0..1
		"side_dim": 0.62,
		# Pit and pin setters
		"pit_floor": Color(0.10, 0.07, 0.05),
		"pit_wall": Color(0.20, 0.12, 0.08),
		"setter": Color(0.34, 0.40, 0.15),
		"setter_lip": Color(0.88, 0.62, 0.12),
		"setter_post": Color(0.22, 0.15, 0.10),
		# Backdrop
		"backdrop_wall": Color(0.20, 0.11, 0.07),
		"backdrop_ledge": Color(0.42, 0.24, 0.12),
		"trim_metal": Color(0.80, 0.60, 0.25),
		"trim_metallic": 0.8,
		"stripes": [Color(0.80, 0.35, 0.08), Color(0.90, 0.65, 0.12), Color(0.40, 0.45, 0.14)],
		"screen_base": Color(0.30, 0.16, 0.06),
		"screen_glow": Color(1.0, 0.72, 0.25),
		"screen_dim": Color(0.14, 0.08, 0.04),
		"screen_energy": 1.2,
		"ceiling": Color(0.12, 0.08, 0.06),
		"ceiling_light": Color(1.0, 0.78, 0.40),
		"ceiling_light_energy": 1.5,
		# Ball and aim guide
		"ball": Color(0.46, 0.09, 0.11),
		"ball_swirl": Color(0.88, 0.48, 0.12),
		"ball_hole": Color(0.05, 0.03, 0.03),
		"guide": Color(0.25, 0.90, 0.80),
		# Scorecard UI: light paper, black ink
		"paper": Color(0.96, 0.92, 0.80),
		"ink": Color(0.05, 0.04, 0.04),
	}

# Diner feel: turquoise, cherry red, cream, with chrome accents.
static func _fifties() -> Dictionary:
	return {
		"lane": Color(0.88, 0.70, 0.44),
		"approach": Color(0.62, 0.42, 0.24),
		"markings": Color(0.18, 0.12, 0.09),
		"foul_line": Color(0.80, 0.12, 0.16),
		"gutter": Color(0.12, 0.14, 0.16),
		"rail": Color(0.85, 0.87, 0.90),
		"rail_metallic": 1.0,
		"side_dim": 0.65,
		"pit_floor": Color(0.08, 0.10, 0.12),
		"pit_wall": Color(0.12, 0.20, 0.22),
		"setter": Color(0.14, 0.58, 0.56),
		"setter_lip": Color(0.80, 0.12, 0.16),
		"setter_post": Color(0.35, 0.38, 0.40),
		"backdrop_wall": Color(0.05, 0.20, 0.22),
		"backdrop_ledge": Color(0.78, 0.72, 0.58),
		"trim_metal": Color(0.85, 0.88, 0.92),
		"trim_metallic": 1.0,
		"stripes": [Color(0.78, 0.14, 0.16), Color(0.92, 0.86, 0.70), Color(0.14, 0.58, 0.56)],
		"screen_base": Color(0.06, 0.16, 0.18),
		"screen_glow": Color(1.0, 0.92, 0.70),
		"screen_dim": Color(0.03, 0.09, 0.10),
		"screen_energy": 1.2,
		"ceiling": Color(0.08, 0.12, 0.14),
		"ceiling_light": Color(1.0, 0.97, 0.88),
		"ceiling_light_energy": 1.6,
		"ball": Color(0.78, 0.12, 0.16),
		"ball_swirl": Color(0.95, 0.88, 0.72),
		"ball_hole": Color(0.05, 0.05, 0.06),
		"guide": Color(0.537, 0.163, 0.128, 1.0),
		"paper": Color(0.97, 0.95, 0.88),
		"ink": Color(0.05, 0.05, 0.06),
	}

class_name Teams
extends RefCounted
## Team ids, names and colours. Team -1 = free-for-all (everyone is an enemy).

const NONE := -1
const GREEN := 0
const ORANGE := 1

const TEAM_NAMES := ["Green Team", "Orange Team"]
const TEAM_COLORS := [Color(0.30, 0.78, 0.22), Color(1.0, 0.52, 0.10)]
## Team colours in use (Settings swaps in a colour-blind friendly pair; defaults to TEAM_COLORS).
static var palette: Array = [Color(0.30, 0.78, 0.22), Color(1.0, 0.52, 0.10)]

## Colours used for free-for-all players (soldier plastic tint).
const FFA_COLORS := [
	Color(0.30, 0.78, 0.22), # green
	Color(1.00, 0.52, 0.10), # orange
	Color(0.22, 0.55, 1.00), # blue
	Color(0.95, 0.85, 0.20), # yellow
	Color(0.85, 0.25, 0.85), # purple
	Color(0.90, 0.20, 0.25), # red
	Color(0.25, 0.85, 0.85), # cyan
	Color(0.95, 0.95, 0.95), # white
	Color(0.55, 0.40, 0.25), # brown
	Color(1.00, 0.55, 0.75), # pink
	Color(0.35, 0.35, 0.40), # graphite
	Color(0.60, 0.90, 0.35), # lime
]


static func color_of(team: int, slot: int = 0) -> Color:
	if team >= 0 and team < palette.size():
		return palette[team]
	return FFA_COLORS[posmod(slot, FFA_COLORS.size())]


static func name_of(team: int) -> String:
	if team >= 0 and team < TEAM_NAMES.size():
		return TEAM_NAMES[team]
	return "Free-for-all"


## True when a and b should hurt each other.
static func are_enemies(team_a: int, team_b: int, id_a: int, id_b: int) -> bool:
	if id_a == id_b:
		return false
	if team_a < 0 or team_b < 0:
		return true
	return team_a != team_b

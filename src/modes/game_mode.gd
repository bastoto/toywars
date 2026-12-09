class_name GameMode
extends Node
## Base rules: scoring, end conditions, HUD text and bot objectives. Subclasses override.

var m: Match
var mode_name := "Mode"
var team_based := false
var team_scores: Array[int] = [0, 0]
var score_limit := 25
## Household objects (fridge, TV, books...) usable in this mode. Off in versus unless the match
## config sets "interactables": true; story mode turns it on. See docs/INTERACTION.md.
var interactables := false


func setup(match_node: Match) -> void:
	m = match_node
	score_limit = int(m.config.get("score_limit", 25))
	interactables = bool(m.config.get("interactables", interactables))
	Interact.set_mode_enabled(interactables)


func on_kill(_killer: Participant, _victim: Participant) -> void:
	pass


func on_toy_destroyed(_attacker: Participant, _toy: Pawn) -> void:
	pass


## A trooper is about to be removed (death). Called before on_kill.
func on_trooper_died(_p: Participant, _pos: Vector3) -> void:
	pass


## Can this participant take over that toy right now?
func can_possess(_p: Participant, _toy: Pawn) -> bool:
	return true


## Prompt when can_possess() says no (story mode explains why a toy won't wake).
func possess_refused_text(_p: Participant, _toy: Pawn) -> String:
	return "Can't ride toys while carrying the flag!"


## Extra HUD line for a participant (objective status). Empty = none.
func status_text(_p: Participant) -> String:
	return ""


func tick(_delta: float) -> void:
	pass


## Online: mode state sent to clients a few times per second. Extend in subclasses.
func net_state() -> Dictionary:
	return {"ts": [team_scores[0], team_scores[1]]}


func apply_net_state(s: Dictionary) -> void:
	var ts: Array = s.get("ts", [0, 0])
	team_scores[0] = int(ts[0])
	team_scores[1] = int(ts[1])


func is_finished() -> bool:
	return false


## Text for the top of the HUD (score part only; the match adds the timer).
func hud_text(_p: Participant) -> String:
	return ""


func winner_text() -> String:
	return "Match over"


## Where a bot should go when it has nothing better to do. Empty = roam/hunt.
func bot_objective(_bot: Participant) -> Dictionary:
	return {}


## Highest-scoring participant (FFA) or team id (team modes); -1 on tie.
func leading_team() -> int:
	if team_scores[0] == team_scores[1]:
		return -1
	return 0 if team_scores[0] > team_scores[1] else 1


func team_score_text() -> String:
	return "[color=#%s]%d[/color]  -  [color=#%s]%d[/color]" % [
		Teams.TEAM_COLORS[0].to_html(false), team_scores[0], Teams.TEAM_COLORS[1].to_html(false), team_scores[1]]

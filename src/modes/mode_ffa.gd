class_name ModeFFA
extends GameMode
## Free-for-all: every knock-out is a point. First to the score limit wins.


func _init() -> void:
	mode_name = "Free-for-all"
	team_based = false


func on_kill(killer: Participant, victim: Participant) -> void:
	if killer and killer != victim:
		killer.score += 1
	elif victim:
		victim.score = maxi(victim.score - 1, 0)


func is_finished() -> bool:
	for p in m.participants:
		if p.score >= score_limit:
			return true
	return false


func hud_text(p: Participant) -> String:
	var best := 0
	for o in m.participants:
		best = maxi(best, o.score)
	return "You %d   ·   Leader %d   ·   First to %d" % [p.score, best, score_limit]


func winner_text() -> String:
	var best: Participant = null
	for o in m.participants:
		if best == null or o.score > best.score:
			best = o
	return "%s wins!" % best.name if best else "Draw!"

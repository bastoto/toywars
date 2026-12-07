class_name ModeTDM
extends GameMode
## Team Battle: Green Team vs Orange Team, every enemy knock-out scores for your team.


func _init() -> void:
	mode_name = "Team Battle"
	team_based = true


func on_kill(killer: Participant, victim: Participant) -> void:
	if killer and victim and killer != victim and killer.team != victim.team and killer.team >= 0:
		team_scores[killer.team] += 1
		killer.score += 1


func is_finished() -> bool:
	return team_scores[0] >= score_limit or team_scores[1] >= score_limit


func hud_text(_p: Participant) -> String:
	return "GREEN %d  ·  %d ORANGE   (to %d)" % [team_scores[0], team_scores[1], score_limit]


func winner_text() -> String:
	var t := leading_team()
	return "Draw!" if t < 0 else "%s wins!" % Teams.name_of(t)

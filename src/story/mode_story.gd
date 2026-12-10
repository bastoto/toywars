class_name ModeStory
extends GameMode
## Story mode (single-player campaign): the hero is team 0, Dimmed enemies team 1. No score, no end
## by time; the StoryDirector (match.story) runs quests, dialogue and chapters. Possession is limited to
## the toys the story has unlocked.

var director: StoryDirector


func _init() -> void:
	mode_name = "Story"
	team_based = true
	interactables = true    # contract: story turns the Interact system on (GameMode.setup applies it)


func setup(match_node: Match) -> void:
	super.setup(match_node)
	score_limit = 999999
	director = StoryDirector.new()
	director.name = "Story"
	m.add_child(director)
	m.set("story", director)
	director.setup(m, self)
	m.elapsed = 3.0 # no "FIGHT!" banner
	director.start.call_deferred()


func can_possess(p: Participant, toy: Pawn) -> bool:
	if p == null or p.is_bot:
		return false
	return director.can_possess(toy)


func possess_refused_text(_p: Participant, toy: Pawn) -> String:
	if toy.has_meta("story_enemy"):
		return "That toy is Dimmed: calm it down first"
	# the HUD translates it (GameText.parse_prompt): chapter toys say why ("asleep"), the rest point on
	var why := director.asleep_text(toy)
	return why if why != "" else "This toy is still fast asleep. Follow the story: it will wake when it's needed"


func tick(delta: float) -> void:
	director.tick(delta)


func on_toy_destroyed(_attacker: Participant, toy: Pawn) -> void:
	if toy.has_meta("story_enemy"):
		StoryEnemies.on_destroyed(director, toy)


func status_text(_p: Participant) -> String:
	return ""


func hud_text(_p: Participant) -> String:
	return ""


func winner_text() -> String:
	return ""


func bot_objective(_bot: Participant) -> Dictionary:
	return {}

class_name StoryEnemyController
extends BotController
## Bot AI for Dimmed toys: the normal bot brain, but it never hops out of its toy.


func fill_input(pawn: Pawn, out: InputState, delta: float) -> void:
	super.fill_input(pawn, out, delta)
	out.possess = false

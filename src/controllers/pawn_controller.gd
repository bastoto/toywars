class_name PawnController
extends Node
## Source of InputState for a participant's current pawn. Aim angles live here so they
## survive possessing a new toy.

var participant: Participant = null
var aim_yaw := 0.0
var aim_pitch := 0.0


## Fill `out` for this physics tick. `pawn` is the participant's current pawn.
func fill_input(_pawn: Pawn, _out: InputState, _delta: float) -> void:
	pass


func set_aim(yaw: float, pitch: float) -> void:
	aim_yaw = yaw
	aim_pitch = pitch

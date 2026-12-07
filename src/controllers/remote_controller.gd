class_name RemoteController
extends PawnController
## Input set from outside: network clients (via RPC) and scripted test scenarios.

var state := InputState.new()


func fill_input(_pawn: Pawn, out: InputState, _delta: float) -> void:
	aim_yaw = state.aim_yaw
	aim_pitch = state.aim_pitch
	out.copy_from(state)
	state.clear_edges()


func set_aim(yaw: float, pitch: float) -> void:
	aim_yaw = yaw
	aim_pitch = pitch
	state.aim_yaw = yaw
	state.aim_pitch = pitch

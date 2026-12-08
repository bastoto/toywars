class_name Participant
extends RefCounted
## A player in the match: human (local or remote) or bot.

var id := 0                 ## unique within the match
var name := "Player"
var team := Teams.NONE
var color := Color.GREEN
var is_bot := false
var peer_id := 1            ## network peer controlling it (1 = server/host)
var local_index := -1       ## >= 0 when a human on this machine (split-screen slot)
var device := -1            ## input device for local humans: -1 = keyboard+mouse, >= 0 = gamepad id
var bot_skill := 0.5        ## 0..1

var controller: PawnController = null
var trooper: Pawn = null    ## the soldier body (null while dead / waiting to respawn)
var pawn: Pawn = null       ## what is controlled right now (trooper or a toy)

var kills := 0
var deaths := 0
var score := 0
var respawn_time := 0.0     ## seconds left before respawn (when dead)
var stats := {}             ## extra per-match stats for the results screen: takeovers, wrecks (server side)
var camera_fps := false     ## local camera preference: first-person?


func is_local_human() -> bool:
	return local_index >= 0 and not is_bot


func to_dict() -> Dictionary:
	return {
		"id": id, "name": name, "team": team, "color": color.to_html(), "bot": is_bot,
		"peer": peer_id, "k": kills, "d": deaths, "s": score,
	}

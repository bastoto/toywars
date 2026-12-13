extends Node
## Autoload "Game": session-level state and scene flow (menu <-> match).

const MATCH_SCENE := "res://src/core/match.tscn"
const MENU_SCENE := "res://src/ui/main_menu.tscn"

var match_node: Match = null
## Config for the next/current match. See default_config().
var config := {}


## Adaptive music (menus, match sets by room and time of day, stingers, results): see docs/AUDIO.md.
var music: MusicDirector
## In-vehicle radio (stations on a virtual clock, plays while a local player drives a radio toy): docs/RADIO.md.
var radio: Radio
var _switching := false     ## a loading screen is up and the scene change is one frame away


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	music = MusicDirector.new()
	music.name = "Music"
	add_child(music)
	radio = Radio.new()
	radio.name = "Radio"
	add_child(radio)


## Crossfades to a track of the soundtrack by file (res:// path) or id (MusicTracks). Kept for old callers;
## menus and matches use the director's contexts (Game.music).
func play_music(path: String, fade := 1.0) -> void:
	var id := path.get_file().get_basename().trim_prefix("toybox_")
	if MusicDirector.meta(id).is_empty():
		return
	music.context = "custom"
	music.play(id, fade)


func is_authority() -> bool:
	var mp := multiplayer.multiplayer_peer
	if mp == null or mp is OfflineMultiplayerPeer:
		return true
	return multiplayer.is_server()


func is_online() -> bool:
	var mp := multiplayer.multiplayer_peer
	return mp != null and not (mp is OfflineMultiplayerPeer)


static func default_config() -> Dictionary:
	return {
		"mode": "tdm",            # ffa | tdm | ctf | koth | takeover
		"map": "bedroom",         # built-in name or a MapData dictionary
		"bots": 5,
		"bot_skill": 0.5,
		"score_limit": 25,
		"time_limit": 600.0,
		"friendly_fire": false,
		"time_of_day": "afternoon", # morning | afternoon | golden | night (Lighting.TIMES)
		"locals": [{"name": "Player", "device": -1}],
		"seed": 0,
		"intro": true,            # team modes open with the team cinematic (src/intro/team_intro.gd)
	}


func start_match(cfg: Dictionary) -> void:
	if _switching:
		return
	config = default_config()
	config.merge(cfg, true)
	get_tree().paused = false
	music.loading()
	# UI: loading card (tips); give it one drawn frame before the blocking room build
	if LoadingScreen.open(config) != null:
		_switching = true
		await get_tree().process_frame
		await get_tree().process_frame
		_switching = false
	get_tree().change_scene_to_file(MATCH_SCENE)


func go_to_menu() -> void:
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	if is_online():
		multiplayer.multiplayer_peer.close()
		multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	if _switching:
		return
	if LoadingScreen.open({}, true) != null:
		_switching = true
		await get_tree().process_frame
		await get_tree().process_frame
		_switching = false
	get_tree().change_scene_to_file(MENU_SCENE)

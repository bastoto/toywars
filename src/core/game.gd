extends Node
## Autoload "Game": session-level state and scene flow (menu <-> match).

const MATCH_SCENE := "res://src/core/match.tscn"
const MENU_SCENE := "res://src/ui/main_menu.tscn"

var match_node: Match = null
## Config for the next/current match. See default_config().
var config := {}


var _music: AudioStreamPlayer
var _music_path := ""
var _switching := false     ## a loading screen is up and the scene change is one frame away


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_music = AudioStreamPlayer.new()
	_music.bus = "Music"
	_music.volume_db = -4.0
	add_child(_music)


## Crossfades to a music track (res:// path). Same track = no restart.
func play_music(path: String, fade := 1.0) -> void:
	if DisplayServer.get_name() == "headless" or path == _music_path or not ResourceLoader.exists(path):
		return
	_music_path = path
	var tw := create_tween()
	if _music.playing:
		tw.tween_property(_music, "volume_db", -40.0, fade * 0.5)
	tw.tween_callback(func() -> void:
		_music.stream = load(path)
		_music.volume_db = -40.0
		_music.play())
	tw.tween_property(_music, "volume_db", -4.0, fade * 0.5)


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
	}


func start_match(cfg: Dictionary) -> void:
	if _switching:
		return
	config = default_config()
	config.merge(cfg, true)
	get_tree().paused = false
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

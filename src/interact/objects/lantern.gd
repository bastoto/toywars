extends "res://src/interact/interactable.gd"
## hallway.lantern: Lumen's brass winding key (story chapter 7, the climax). Interact adds it to the story's
## lantern node ("Lumen", StoryLantern) as soon as that exists, so it goes wherever Lumen is placed; it
## replaces Lumen's own small key. Chapter 7 sets Lumen down on the hall cabinet top for the winding
## (marker hallway.ixc_lumen_wind, key facing the player).
## Use: hold (4 s, Pip on foot only): the key turns notch by notch with ratchet clicks, and Lumen's light
## warms from cold blue to gold as the spring fills. Done: the wind-up's last turn. State: {wound: bool}.

const HOLD := 4.0
const NOTCHES := 12
const COLD := Color(0.45, 0.68, 1.0)
const WARM := Color(1.0, 0.74, 0.4)

var key: Node3D
var light: OmniLight3D
var _shown := false
var _check := 0.0
var _notch := -1
var _lumen_key: Node3D


## Adds the key to Lumen (the story's lantern node). Its id is hallway.lantern wherever Lumen stands.
static func attach(lumen: Node3D) -> Node3D:
	var root := Node3D.new()
	root.name = "LumenKeyRoot"
	root.set_meta("room_id", "hallway")
	lumen.add_child(root)
	var l: Node3D = load("res://src/interact/objects/lantern.gd").new()
	l.local_id = "lantern"
	l.name = "LumenKey"
	l.label = "Lumen's winding key"
	l.phrases = {"use": "Wind Lumen's key with your spark"}
	l.hold_time = HOLD
	l.requires = ["trooper"]
	l.requires_text = "Only Pip's own spark can wind it"
	l.reach = 20.0         # Pip winds it from the cabinet top, Lumen stands on the STORAGE box above him
	l.target_radius = 4.0
	l.set_meta("no_merge", true)
	root.add_child(l)
	l._build()
	return l


func _build() -> void:
	var brass := Mats.toy(Color(0.88, 0.68, 0.3), 0.22, "metal")
	var dark := Mats.toy(Color(0.4, 0.28, 0.14), 0.35, "metal")
	# the key sits where Lumen's own key is (its back, low on the base), a size up: shaft, collar, bow
	key = Node3D.new()
	key.position = Vector3(0, 0.9, -3.2)
	add_child(key)
	MeshGen.rcyl(0.22, 1.6, 0.06, brass, Vector3(0, 0, -0.8), key, 10).rotation.x = PI * 0.5
	MeshGen.rcyl(0.42, 0.3, 0.08, dark, Vector3(0, 0, -0.15), key, 14).rotation.x = PI * 0.5
	for s in [-1.0, 1.0]:
		var lobe := MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(0, -0.35), Vector2(1.1, -0.75), Vector2(1.45, 0.0), Vector2(1.1, 0.75), Vector2(0, 0.35)]), 0.2, 0.07, "lumen_key_lobe"), brass, Vector3(0, 0, -1.7), key)
		lobe.scale = Vector3(s, 1, 1)
		MeshGen.torus(0.18, 0.32, dark, Vector3(s * 0.95, 0, -1.7), key).rotation.x = PI * 0.5
	for mi in merge_part(key):
		highlight_meshes.append(mi)
	focus = key.position + Vector3(0, 0, -1.7)
	light = OmniLight3D.new()
	light.position = Vector3(0, 5.6, 0)
	light.omni_range = 70.0
	light.omni_attenuation = 0.7
	light.shadow_enabled = false
	light.light_energy = 0.0
	light.visible = false
	add_child(light)
	_show(false)


func default_state() -> Dictionary:
	return {"wound": false}


func primary_verb() -> String:
	return "" if bool(state.get("wound", false)) else "use"


func targetable() -> bool:
	return _shown and not bool(state.get("wound", false))


func perform(verb: String, _actor: Pawn) -> bool:
	if verb != "use" or bool(state.get("wound", false)):
		return false
	Interact.set_state(id, {"wound": true})
	return true


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var wound := bool(s.get("wound", false))
	if wound and not bool(old.get("wound", false)) and not instant and is_inside_tree():
		InteractFx.sound("key_full", focus_global(), 2.0)
		InteractFx.sparkle(global_transform * Vector3(0, 5.6, 0), WARM)
	_set_warmth(1.0 if wound else 0.0)


func _process(delta: float) -> void:
	_check -= delta
	if _check <= 0.0:
		_check = 0.25
		_show(_lumen_here())
	if not _shown or bool(state.get("wound", false)):
		if bool(state.get("wound", false)) and key:
			key.rotation.z += delta * 0.8 # the spring runs gently now
		return
	var p := _hold_progress()
	# notch by notch: the key turns a twelfth at a time, a ratchet click per notch
	var n := int(floor(p * NOTCHES))
	if n != _notch:
		if n > _notch and n > 0:
			InteractFx.sound("key_click", focus_global(), -2.0 + 4.0 * p)
			if n == NOTCHES / 2:
				InteractFx.sound("key_wind", focus_global(), -4.0)
		_notch = n
	key.rotation.z = lerp_angle(key.rotation.z, -TAU * float(n) / NOTCHES * 1.5, minf(1.0, delta * 18.0))
	_set_warmth(p)


## Holding progress of whoever is winding (0..1), from the Interact registry's hold state.
func _hold_progress() -> float:
	for pid in Interact._holds:
		var h: Dictionary = Interact._holds[pid]
		if str(h.get("id", "")) == id and float(h.get("need", 0.0)) > 0.0:
			return clampf(float(h.t) / float(h.need), 0.0, 1.0)
	return 0.0


func _set_warmth(p: float) -> void:
	if light == null:
		return
	light.visible = _shown and p > 0.01
	light.light_color = COLD.lerp(WARM, p)
	light.light_energy = 0.4 + 3.2 * p
	# Lumen's own moon, stars and light follow the spring while it is being wound (the story sets the final
	# warm glow when the winding is done)
	if p > 0.01 and not bool(state.get("wound", false)):
		var lu := get_parent().get_parent() if get_parent() else null
		if lu:
			var c := COLD.lerp(WARM, p)
			var mm = lu.get("_moon_mat")
			if mm is StandardMaterial3D:
				(mm as StandardMaterial3D).emission = c
				(mm as StandardMaterial3D).emission_energy_multiplier = 2.2 + 1.6 * p
			var ll = lu.get("_light")
			if ll is OmniLight3D:
				(ll as OmniLight3D).light_color = c


func _lumen_here() -> bool:
	var lu := get_parent().get_parent() as Node3D if get_parent() else null
	if lu == null:
		return false
	var k = lu.get("_key")
	if k is Node3D:
		_lumen_key = k
	return lu.visible


func _show(on: bool) -> void:
	if on == _shown and key and key.visible == on:
		return
	_shown = on
	if key:
		key.visible = on
	if _lumen_key and is_instance_valid(_lumen_key):
		_lumen_key.visible = not on
	if not on and light:
		light.visible = false

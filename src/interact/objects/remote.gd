class_name RemoteButton
extends Interactable
## One big button of the TV remote (living_room.remote_power / remote_ch_up / remote_ch_down /
## remote_vol). Press it with the interact button, or physically: jump or land on it, or drive a toy over
## it. Every press also reports `interacted("living_room.remote", "press", actor)` and sets
## living_room.remote's state {button, presses}, so the story can listen to the remote as one object.
## The remote's lock (set_locked("living_room.remote", ...)) locks every button; a requirement can be
## set per button (set_requires("living_room.remote_power", ["teddy"]): "the power button is stiff").

const PHYS_COOLDOWN := 0.7

var button := "power"              ## power | ch_up | ch_down | vol
var remote_id := ""                ## "<room>.remote"
var tv_id := ""                    ## "<room>.tv"
var cap: Node3D
var _area: Area3D
var _cool := 0.0


static func build(remote: Node3D, which: String, pos: Vector3, size: Vector3, col: Color, round_cap := false) -> RemoteButton:
	var b := RemoteButton.new()
	b.button = which
	b.local_id = "remote_" + which
	b.label = "Remote"
	b.name = "Button_" + which
	b.position = pos
	b.reach = 5.0
	b.target_radius = maxf(size.x, size.z) * 0.6 + 0.3
	b.priority = 0.3
	b.focus = Vector3(0, size.y, 0)
	b.phrases = {"press": {"power": "Press Power", "ch_up": "Next channel", "ch_down": "Previous channel", "vol": "Volume"}[which]}
	remote.add_child(b)
	b._build(size, col, round_cap)
	return b


func _ready() -> void:
	super._ready()
	if id != "":
		var room := id.get_slice(".", 0)
		remote_id = room + ".remote"
		tv_id = room + ".tv"
		lock_parent = remote_id


func default_state() -> Dictionary:
	return {}


func primary_verb() -> String:
	return "press"


func perform(verb: String, actor: Pawn) -> bool:
	if verb != "press":
		return false
	var tv := Interact.get_state(tv_id)
	match button:
		"power":
			Interact.set_state(tv_id, {"on": not bool(tv.get("on", false))})
		"ch_up":
			if bool(tv.get("on", false)):
				TVInteract.step_channel(tv_id, 1)
		"ch_down":
			if bool(tv.get("on", false)):
				TVInteract.step_channel(tv_id, -1)
		"vol":
			if bool(tv.get("on", false)):
				TVInteract.step_volume(tv_id)
	var rs := Interact.get_state(remote_id)
	Interact.set_state(remote_id, {"button": button, "presses": int(rs.get("presses", 0)) + 1})
	Interact.set_state(id, {"presses": int(state.get("presses", 0)) + 1})
	Interact.emit_interacted(remote_id, "press", actor)
	return true


## Every peer: the cap dips and clicks.
func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	if instant or int(s.get("presses", 0)) == int(old.get("presses", 0)):
		return
	var t := create_tween()
	t.tween_property(cap, "position:y", -0.22, 0.05)
	t.tween_property(cap, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	InteractFx.sound("remote_click", global_position, -4.0)


## Physical presses (server): a body arriving on the button from above.
func on_enabled(on: bool) -> void:
	if on and _area == null and Game.is_authority() and is_inside_tree():
		_area = Area3D.new()
		_area.collision_layer = 0
		_area.collision_mask = Layers.PAWNS
		_area.monitorable = false
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(target_radius * 1.6, 1.4, target_radius * 1.6)
		cs.shape = sh
		cs.position = Vector3(0, focus.y + 0.6, 0)
		_area.add_child(cs)
		add_child(_area)
		_area.body_entered.connect(_on_body)
	elif not on and _area:
		_area.queue_free()
		_area = null


func _on_body(body: Node) -> void:
	var pw := body as Pawn
	if pw == null or not pw.alive:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if now < _cool:
		return
	# a jump / landing (or a toy rolling onto it): walking slowly across does not press
	if pw.velocity.y > -2.0 and not pw.is_toy:
		return
	_cool = now + PHYS_COOLDOWN
	Interact.server_try(pw, id, "press", true)


func _build(size: Vector3, col: Color, round_cap: bool) -> void:
	cap = Node3D.new()
	add_child(cap)
	var m := Mats.toy(col, 0.3, "gloss")
	var mi: MeshInstance3D
	if round_cap:
		mi = MeshGen.rcyl(size.x * 0.5, size.y, size.y * 0.35, m, Vector3(0, size.y * 0.5, 0), cap, 16)
	else:
		mi = InteractFx.box(size, minf(size.y * 0.45, 0.2), m, Vector3(0, size.y * 0.5, 0), cap)
	highlight_meshes.append(mi)
	# a printed symbol on the cap
	var sym := Mats.toy(Color(0.97, 0.96, 0.92), 0.3, "gloss")
	match button:
		"power":
			MeshGen.torus(size.x * 0.17, size.x * 0.25, sym, Vector3(0, size.y + 0.02, 0), cap)
		"ch_up":
			MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(-0.3, -0.18), Vector2(0.3, -0.18), Vector2(0, 0.24)]), 0.05, 0.0, "rm_up"), sym, Vector3(0, size.y + 0.02, 0), cap).rotation.x = -PI * 0.5
		"ch_down":
			MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(-0.3, 0.18), Vector2(0, -0.24), Vector2(0.3, 0.18)]), 0.05, 0.0, "rm_dn"), sym, Vector3(0, size.y + 0.02, 0), cap).rotation.x = -PI * 0.5
		"vol":
			for k in 3:
				InteractFx.box(Vector3(0.1, 0.05, 0.12 + k * 0.1), 0.02, sym, Vector3(-0.2 + k * 0.2, size.y + 0.02, 0), cap)

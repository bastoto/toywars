extends "res://src/interact/interactable.gd"
## Generic one-shot press: a piano key, the toilet flush, winding a clock, the night-light socket.
## The part dips (or turns) and springs back, a sound plays, an optional effect runs on every peer.
## Physical presses (piano keys): jumping or landing on it, or a toy rolling over it.
## State: {presses: int} (+ whatever `extra` the builder's callback writes).

var verb_name := "press"
var snd := ""
var snd_db := 0.0
var cap: Node3D
var dip := Vector3(0, -0.4, 0)
var turn := Vector3.ZERO
var physical := false
var relay_id := ""                  ## also report interacted(relay_id, verb) (the piano as one object)
var effect := Callable()            ## every peer, on a new press: effect.call(self)
var server_effect := Callable()     ## server, on press: server_effect.call(self, actor)
var cooldown := 0.25
var walk_press := false
var default_state_override := {}             ## physical: stepping on it is enough (piano keys)
var _area: Area3D
var _cool := 0.0
var _cap0 := Transform3D()


static func make(b: Node3D, lid: String, label_: String, at: Vector3, verb_: String, phrase: String) -> Node3D:
	var p: Node3D = load("res://src/interact/objects/press.gd").new()
	p.local_id = lid
	p.label = label_
	p.name = "Press_" + lid
	p.position = at
	p.verb_name = verb_
	p.phrases = {verb_: phrase}
	p.reach = 6.0
	p.target_radius = 1.4
	b.add_child(p)
	return p


func finish() -> void:
	if cap:
		_cap0 = cap.transform
		for mi in merge_part(cap):
			highlight_meshes.append(mi)


func default_state() -> Dictionary:
	return default_state_override.duplicate()


func primary_verb() -> String:
	return verb_name


func perform(verb: String, actor: Pawn) -> bool:
	if verb != verb_name:
		return false
	var now := Time.get_ticks_msec() / 1000.0
	if now < _cool:
		return false
	_cool = now + cooldown
	if server_effect.is_valid():
		server_effect.call(self, actor)
	Interact.set_state(id, {"presses": int(state.get("presses", 0)) + 1})
	if relay_id != "":
		var rid := relay_id if relay_id.contains(".") else id.get_slice(".", 0) + "." + relay_id
		Interact.emit_interacted(rid, verb, actor)
	return true


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	if instant or int(s.get("presses", 0)) == int(old.get("presses", 0)):
		return
	if cap:
		var t := create_tween()
		t.tween_property(cap, "transform", Transform3D(_cap0.basis * Basis.from_euler(turn), _cap0.origin + dip), 0.06)
		t.tween_property(cap, "transform", _cap0, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	if snd != "":
		InteractFx.sound(snd, focus_global(), snd_db, 0.0)
	if effect.is_valid():
		effect.call(self)


func on_enabled(on: bool) -> void:
	if on and physical and _area == null and Game.is_authority() and is_inside_tree():
		_area = Area3D.new()
		_area.collision_layer = 0
		_area.collision_mask = Layers.PAWNS
		_area.monitorable = false
		var cs := CollisionShape3D.new()
		var sh := BoxShape3D.new()
		sh.size = Vector3(target_radius * 1.4, 1.2, target_radius * 1.4)
		cs.shape = sh
		cs.position = focus + Vector3(0, 0.6, 0)
		_area.add_child(cs)
		add_child(_area)
		_area.body_entered.connect(func(body: Node) -> void:
			var pw := body as Pawn
			if pw and pw.alive and (walk_press or pw.velocity.y < -2.0 or pw.is_toy):
				Interact.server_try(pw, id, verb_name, true))
	elif not on and _area:
		_area.queue_free()
		_area = null

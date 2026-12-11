class_name Interactable
extends Node3D
## A usable household object (or one part of it: a door, a button, a book). The registry is the autoload
## Interact; this node is the live, built object. Subclasses build their moving parts as children, say which
## verb applies now (verbs_now / primary_verb), apply a verb on the server (perform: they only call
## Interact.set_state) and animate every state change on every peer (apply_state) - so online clients
## see and hear the same thing from the replicated state alone.
##
## Perf: nothing runs while idle (no _process, no physics wake-ups); moving parts animate with tweens
## only while they move. The node is tagged no_merge so the room's mesh merging leaves its parts alone.

## Object id in its room ("fridge", "book_3"). The full id is "<room_id>.<local_id>" (see resolve_id).
var local_id := ""
var id := ""
## English name shown in prompts (translated) and the verbs' phrases (verb -> English phrase).
var label := "Object"
var phrases := {}
## How close the actor (pawn origin) must be to the focus point, in units (trooper = 1.8 tall).
var reach := 6.0
## Local point the player aims at (prompt anchor, range origin) and how far off the view ray may pass.
var focus := Vector3.ZERO
var target_radius := 1.5
## Preferred over neighbours when several are in the cone (small parts sitting on a big one).
var priority := 0.0
## Toy kinds allowed to use it ("teddy", "robot", "tank"... or "trooper"); empty = anyone.
var requires: Array = []
var requires_text := "Needs a heavy toy"
## Seconds the button must be held (0 = a tap).
var hold_time := 0.0
## Containers reveal Interact.get_contents(id) at item_anchor when their state has open = true.
var container := false
var item_anchor: Node3D
## Contents for versus / test play when nobody (story) set any.
var default_contents := ""
## The id that locks this one (remote buttons share the remote's lock).
var lock_parent := ""
## Meshes lit by the highlight overlay while targeted.
var highlight_meshes: Array[MeshInstance3D] = []
## Collision bodies of this object (the line-of-sight test does not count them as blockers).
var bodies: Array[CollisionObject3D] = []

var enabled := false
var state := {}
var _item: Node3D
var _registered := false


func _init() -> void:
	set_meta("no_merge", true)


func _ready() -> void:
	if Game.match_node == null or not is_inside_tree():
		return # menu diorama / room editor: a still decoration
	if id == "":
		id = resolve_id(self, local_id)
	if id == "" or id.ends_with("."):
		return
	_registered = true
	Interact.register(self)
	_guard_host()


## Story: the physics prop that carries this object (the toy chest's body, the desk lamp) can't be shot to
## pieces: the object would go with it and a quest that needs it could never finish. Books keep breaking:
## BookProp drops what it holds (book_prop.gd shatter_local).
func _guard_host() -> void:
	if str(Game.match_node.config.get("mode", "")) != "story":
		return
	var a := get_parent()
	while a and not (a is PhysicsProp):
		a = a.get_parent()
	if a is PhysicsProp and not (a is BookProp):
		(a as PhysicsProp).max_hp = INF
		(a as PhysicsProp).hp = INF


func _exit_tree() -> void:
	if _registered:
		Interact.unregister(self)
		_registered = false


## "<room_id>.<local_id>": the room id comes from the nearest ancestor with meta "room_id" (the house's
## connected apartment sets it on each room root), else from the map's room theme.
static func resolve_id(n: Node, lid: String) -> String:
	var a := n.get_parent()
	while a:
		if a.has_meta("room_id"):
			return "%s.%s" % [a.get_meta("room_id"), lid]
		a = a.get_parent()
	var m := Game.match_node
	var room: Dictionary = m.map_data.get("room", {}) if m else {}
	return "%s.%s" % [str(room.get("theme", "bedroom")), lid]


# --- to override -----------------------------------------------------------------------------------------

func default_state() -> Dictionary:
	return {}


## Verbs that are valid right now (the server refuses others: no double toggles from stale clients).
func verbs_now() -> Array:
	var v := primary_verb()
	return [v] if v != "" else []


## The verb the prompt offers (from the current state).
func primary_verb() -> String:
	return ""


## Server: apply the verb (call Interact.set_state...). Return true when something happened.
func perform(_verb: String, _actor: Pawn) -> bool:
	return false


## Every peer: animate from `old` to `s` (instant = just built / loaded: snap, no sounds).
func apply_state(_s: Dictionary, _old: Dictionary, _instant: bool) -> void:
	pass


## Whether it can be aimed at now (e.g. a book only once it is out of the shelf for "open").
func targetable() -> bool:
	return is_visible_in_tree()


## Mode switched on/off (versus default: off). Subclasses create/free physical triggers here.
func on_enabled(_on: bool) -> void:
	pass


# --- shared --------------------------------------------------------------------------------------------

func prompt_text(verb: String) -> String:
	return str(phrases.get(verb, verb.capitalize()))


func requirement_text() -> String:
	return requires_text


func lock_id() -> String:
	return lock_parent if lock_parent != "" else id


func requirement_ok(actor: Pawn) -> bool:
	var req: Array = requires
	if Interact._requires.has(id):
		req = Interact._requires[id]
	elif lock_parent != "" and Interact._requires.has(lock_parent):
		req = Interact._requires[lock_parent]
	if req.is_empty():
		return true
	if actor == null:
		return false
	return actor.kind in req or ("trooper" in req and actor is Trooper)


func focus_global() -> Vector3:
	return global_transform * focus


func distance_to_actor(actor: Pawn) -> float:
	return (actor.global_position + Vector3.UP * 0.9).distance_to(focus_global())


func owns_collider(c: Object) -> bool:
	if c == null:
		return false
	for b in bodies:
		if b == c:
			return true
	var n := c as Node
	return n != null and (n == get_parent() or is_ancestor_of(n))


func _set_enabled(on: bool) -> void:
	enabled = on
	on_enabled(on)
	if not on:
		_highlight(false)


func _apply(s: Dictionary, old: Dictionary, instant: bool) -> void:
	state = s.duplicate(true)
	apply_state(s, old, instant)
	if instant:
		_snap_bodies()
	if container:
		_refresh_item()


## After an instant state change (a rebuilt room, a loaded save): the moving colliders jump to their place.
## Moved plainly, a kinematic body sweeps there in one physics tick and bats away every prop on its way
## (docs/PHYSICS.md). For the jump the body is static: it is simply somewhere else.
func _snap_bodies() -> void:
	for b in bodies:
		if b is AnimatableBody3D and is_instance_valid(b) and b.is_inside_tree():
			var rid := b.get_rid()
			PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_STATIC)
			PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, b.global_transform)
			PhysicsServer3D.body_set_mode(rid, PhysicsServer3D.BODY_MODE_KINEMATIC)


## Server: a request was refused (locked / wrong toy). Cosmetic only.
func _refused(_actor: Pawn, _why: String) -> void:
	pass


## Local feedback when a press is refused (locked / wrong toy): a short shake.
func wiggle() -> void:
	var t := create_tween()
	var p0 := position
	for i in 4:
		t.tween_property(self, "position", p0 + Vector3((0.12 if i % 2 == 0 else -0.12), 0, 0), 0.04)
	t.tween_property(self, "position", p0, 0.04)


func _highlight(on: bool) -> void:
	var mat: Material = Interact.highlight_material() if on else null
	for mi in highlight_meshes:
		if is_instance_valid(mi):
			mi.material_overlay = mat


# --- contents -------------------------------------------------------------------------------------------

## Shows / hides the revealed item (container open + contents set).
func _refresh_item() -> void:
	if not container or item_anchor == null:
		return
	var item := Interact.get_contents(id)
	var show := item != "" and bool(state.get("open", false)) and enabled
	if show:
		if _item == null or not is_instance_valid(_item) or str(_item.get_meta("item_id", "")) != item:
			if _item and is_instance_valid(_item):
				_item.queue_free()
			_item = load("res://src/interact/interact_item.gd").make(id, item) # by path: no class cycle (it would keep ~5 MB of parse data)
			item_anchor.add_child(_item)
	elif _item and is_instance_valid(_item):
		_item.queue_free()
		_item = null


# --- helpers for subclasses ----------------------------------------------------------------------------

## A pivot whose meshes merge per material once built (call merge_part after adding meshes).
static func part(parent: Node3D, pos := Vector3.ZERO) -> Node3D:
	var p := Node3D.new()
	p.position = pos
	parent.add_child(p)
	return p


## Merges a moving part's meshes per material (fewer draws) and returns the merged mesh instances.
static func merge_part(p: Node3D) -> Array[MeshInstance3D]:
	MeshMerge.merge(p)
	HouseProps._free_empty(p)
	var out: Array[MeshInstance3D] = []
	for c in p.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh != null:
			out.append(c)
	return out


## Kinematic collider that moves with a part (doors, drawers). Pawns are pushed by it.
static func moving_body(parent: Node3D, size: Vector3, pos: Vector3, layer := Layers.WORLD) -> AnimatableBody3D:
	var b := AnimatableBody3D.new()
	b.collision_layer = layer
	b.collision_mask = 0
	b.sync_to_physics = false
	parent.add_child(b)
	# a lid / door / drawer that rides on a physics prop (the toy chest) never collides with that prop: the two
	# touch all the time, and a kinematic part pushing the body it is attached to kept the chest creeping, awake
	var host: Node = parent
	while host != null and not (host is PhysicsBody3D):
		host = host.get_parent()
	if host is PhysicsBody3D:
		b.add_collision_exception_with(host)
		(host as PhysicsBody3D).add_collision_exception_with(b)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	b.add_child(cs)
	return b


## Adds a box shape to an existing body.
static func add_box(b: CollisionObject3D, size: Vector3, pos: Vector3, rot := Vector3.ZERO) -> void:
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = size
	cs.shape = sh
	cs.position = pos
	cs.rotation = rot
	b.add_child(cs)


## Pawns standing on / inside a box (local to `space`), server side.
func pawns_in_box(space: Node3D, center: Vector3, half: Vector3) -> Array[Pawn]:
	var out: Array[Pawn] = []
	if not is_inside_tree():
		return out
	var inv := space.global_transform.affine_inverse()
	for n in get_tree().get_nodes_in_group("pawns"):
		var pw := n as Pawn
		if pw == null or not pw.alive or not pw.is_inside_tree() or not pw.visible:
			continue
		var lp := inv * pw.global_position - center
		if absf(lp.x) <= half.x and absf(lp.y) <= half.y and absf(lp.z) <= half.z:
			out.append(pw)
	return out

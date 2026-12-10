extends "res://src/interact/interactable.gd"
## The window curtains (<room>.curtains, verb pull): a pull cord by the window draws them shut across the
## glass or back open. Shut, the sunlight is cut (sun, window fill, shafts and dust; see room_light.gd), so
## with the light switch off the room goes dark: an ambush in versus, hiding in the story.
## State: {open: bool} (default open). Built by a hook in MapBuilder._room (the shell is the house lane's).

var cloths: Array = []              ## [left, right] cloth meshes (reparented here)
var ties: Array = []
var win_x := 0.0
var win_w := 46.0
var _home: Array = []               ## cloth transforms when open
var _span: Array = []               ## cloth mesh x extent [min, max] (local)
var _tween: Tween


## Takes the shell's curtain cloths and tie-backs over (objects on only).
static func adopt(shell: Node3D, cloths_: Array, ties_: Array, wx: float, ww: float, sill: float, hd: float) -> Node3D:
	var c: Node3D = load("res://src/interact/objects/curtains.gd").new()
	c.local_id = "curtains"
	c.label = "Curtains"
	c.name = "Curtains"
	c.phrases = {"pull": "Pull the curtain cord"}
	c.win_x = wx
	c.win_w = ww
	c.reach = 6.0
	c.target_radius = 1.8
	shell.add_child(c)
	for n in cloths_ + ties_: # same space (c sits at the shell origin): keep the local transforms
		(n as Node3D).get_parent().remove_child(n)
		c.add_child(n)
	c.cloths = cloths_
	c.ties = ties_
	for n in cloths_:
		c._home.append((n as Node3D).transform)
		var bb: AABB = (n as MeshInstance3D).mesh.get_aabb() if n is MeshInstance3D and (n as MeshInstance3D).mesh else AABB(Vector3(-5.5, 0, 0), Vector3(11, 1, 1))
		c._span.append(Vector2(bb.position.x, bb.end.x))
	# the pull cord down the wall beside the right curtain, a wooden acorn at a soldier's height
	var cx := wx + ww * 0.5 + 16.0
	var cord := MeshGen.cylinder(0.12, sill + 8.0, Mats.toy(Color(0.95, 0.92, 0.85), 0.7, "matte"), Vector3(cx, (sill + 8.0) * 0.5 + 3.0, -hd + 1.4), c, -1.0, 5)
	cord.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var acorn := MeshGen.inst(MeshGen.lathe(PackedVector2Array([Vector2(0, -1.2), Vector2(0.7, -0.9), Vector2(0.8, 0.3), Vector2(0.3, 1.0), Vector2(0, 1.1)]), 12, "curtain_acorn"), PropCatalog.wood(Color(0.8, 0.6, 0.4), false), Vector3(cx, 3.0, -hd + 1.4), c)
	c.highlight_meshes.append(acorn)
	c.focus = Vector3(cx, 3.0, -hd + 1.4)
	return c


func default_state() -> Dictionary:
	return {"open": true}


func primary_verb() -> String:
	return "pull"


func prompt_text(_verb: String) -> String:
	return "Close the curtains" if bool(state.get("open", true)) else "Open the curtains"


func perform(verb: String, _actor: Pawn) -> bool:
	if verb != "pull":
		return false
	Interact.set_state(id, {"open": not bool(state.get("open", true))})
	return true


func apply_state(s: Dictionary, old: Dictionary, instant: bool) -> void:
	var open := bool(s.get("open", true))
	for t in ties:
		(t as Node3D).visible = open
	if _tween:
		_tween.kill()
	if not instant and is_inside_tree():
		_tween = create_tween().set_parallel()
		InteractFx.sound("curtain_pull", focus_global(), 0.0)
	for i in cloths.size():
		var n := cloths[i] as Node3D
		var to: Transform3D = _home[i]
		var sp: Vector2 = _span[i]
		# shut, a cloth hangs straight (no tie-back pinch: the tied drape only stretched still showed the
		# window through its curved inner edge); the builder leaves the straight mesh in meta closed_mesh
		var mi := n as MeshInstance3D
		if mi and mi.has_meta("closed_mesh"):
			if not mi.has_meta("open_mesh"):
				mi.set_meta("open_mesh", mi.mesh)
			mi.mesh = mi.get_meta("open_mesh") if open else mi.get_meta("closed_mesh")
			if not open:
				var bb: AABB = mi.mesh.get_aabb()
				sp = Vector2(bb.position.x, bb.end.x)
		if not open:
			# spread each cloth over its half of the window (from the frame to the middle, a little overlap)
			var half := win_w * 0.5 + 3.0
			var sx := half / maxf(sp.y - sp.x, 1.0)
			var side := -1.0 if to.origin.x < win_x else 1.0
			var lo := win_x - half + 1.0 if side < 0.0 else win_x - 1.0
			# scaled mesh spans [ox + sp.x * sx, ox + sp.y * sx]: put its left end at lo
			var ox := lo - sp.x * sx
			to = Transform3D(Basis.from_scale(Vector3(sx, 1.0, 1.0)) * to.basis, Vector3(ox, to.origin.y, to.origin.z + 0.4))
		if instant or _tween == null or not is_inside_tree():
			n.transform = to
		else:
			_tween.tween_property(n, "transform", to, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	Interact.room_light_refresh(self)

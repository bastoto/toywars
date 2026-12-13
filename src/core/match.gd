class_name Match
extends Node3D
## A running match: world, participants, possession, spawning, scoring and the local split-screen views.

signal match_ended(text: String)

const BOT_NAMES := [
	"Pvt. Pickles", "Sgt. Crayon", "Cpl. Marbles", "Lt. Cuddles", "Pvt. Puddles", "Sgt. Sprinkles",
	"Gen. Gumdrop", "Cpl. Confetti", "Pvt. Pogo", "Maj. Mittens", "Pvt. Pinwheel", "Cpl. Kazoo",
	"Pvt. Yo-Yo", "Sgt. Biscuit", "Lt. Noodle", "Pvt. Bubbles", "Cpl. Buttons", "Sgt. Doodle",
	"Pvt. Jellybean", "Capt. Teacup",
]
const RESPAWN_TIME := 3.0
const TOY_RESPAWN_TIME := 20.0

var config := {}
var info := {}
var participants: Array[Participant] = []
var mode: GameMode
var time_left := 600.0
var over := false
var elapsed := 0.0

var world_root: Node3D
var pawns_root: Node3D
var fx_root: Node3D
var proj_root: Node3D
var controllers_root: Node
var views: Array[PlayerView] = []
var toy_spawners: Array[Dictionary] = []   ## {type, xform, toy, timer}

var _by_id := {}
var _next_net_id := 1
var _next_pid := 0
var map_data := {}
var story: Node = null              ## story mode: StoryDirector (src/story/, docs/STORY.md)
var house: Node3D = null             ## House (untyped here: loaded only with the apartment); the connected apartment (src/map/house); null on single-room maps
var client_mode := false            ## online client: no simulation, state comes from the server
var _pawn_by_net := {}               ## client: net id -> Pawn
var props_by_id := {}                ## physics props (same ids on server and clients)
var _prop_was_awake := {}
var _views_root: Control
var _pause_menu: Control
var _end_timer := -1.0
## Pre-match team cinematic (src/intro/team_intro.gd, docs/INTRO.md). While intro_hold > 0 the authority keeps
## the match frozen (no clock, no bots, no pawn simulation); online it is a fixed wall of TeamIntro.LENGTH s
## replicated in net_state, offline it lasts as long as the (skippable) cinematic. The intro scripts are loaded
## on demand (no cost in story, free-for-all or with the intro off).
const INTRO_SCRIPT := "res://src/intro/team_intro.gd"
var intro: Node = null               ## TeamIntro while it plays
var intro_hold := 0.0
var _views_held := false
var _views_pending: Array[Participant] = []
var _intro_seen := false


func _ready() -> void:
	Game.match_node = self
	config = Game.config.duplicate(true)
	if config.is_empty():
		config = Game.default_config()
	seed(int(config.get("seed", 0)) if int(config.get("seed", 0)) != 0 else randi())
	time_left = float(config.get("time_limit", 600.0))
	Interact.begin_match(config) # interact lane hook: fresh object registry before the room is built
	_build_roots()
	client_mode = bool(config.get("net_client", false))
	var map_cfg: Variant = config.get("map", "bedroom")
	if map_cfg is Dictionary:
		map_data = map_cfg
	else:
		map_data = MapLibrary.get_map(str(map_cfg))
	info = MapBuilder.build(map_data, world_root)
	Interact.clear_spawns(info) # interact lane hook: spawns under objects-on-only furniture move out
	house = info.get("house") # (house lane hook: the apartment streams its rooms and owns their nav meshes)
	for pp in info.get("props", []):
		props_by_id[(pp as PhysicsProp).prop_id] = pp
	_create_views_root()
	var barks := Barks.new()   # character barks (docs/BARKS.md): every machine plays, the authority decides
	barks.name = "Barks"
	add_child(barks)
	Game.music.match_started(self)
	if str(config.get("mode", "")) != "story":
		get_tree().create_timer(0.6).timeout.connect(func() -> void:
			if intro_hold <= 0.0 and intro == null:
				Sfx.play_ui("vo_fight", -2.0, false)) # (with the intro: when the hold ends)
	if client_mode:
		_create_mode()
		Net.client_match_ready()
		return
	_bake_navigation()
	_create_mode()
	_create_participants()
	_create_toys()
	for p in participants:
		spawn_trooper(p)
	_begin_intro()
	for p in local_participants():
		add_view(p)
	_capture_mouse(true)


func _exit_tree() -> void:
	if Game.match_node == self:
		Game.match_node = null


func is_online() -> bool:
	return Game.is_online()


func is_over() -> bool:
	return over


# --- setup --------------------------------------------------------------------

func _build_roots() -> void:
	world_root = Node3D.new()
	world_root.name = "World"
	add_child(world_root)
	pawns_root = Node3D.new()
	pawns_root.name = "Pawns"
	add_child(pawns_root)
	proj_root = Node3D.new()
	proj_root.name = "Projectiles"
	add_child(proj_root)
	fx_root = Node3D.new()
	fx_root.name = "Fx"
	add_child(fx_root)
	controllers_root = Node.new()
	controllers_root.name = "Controllers"
	add_child(controllers_root)


func _create_mode() -> void:
	match str(config.get("mode", "tdm")):
		"ffa":
			mode = ModeFFA.new()
		"ctf":
			mode = ModeCTF.new()
		"koth":
			mode = ModeKOTH.new()
		"takeover":
			mode = ModeTakeover.new()
		"story":
			mode = load("res://src/story/mode_story.gd").new() # loaded on demand: story code costs no memory in versus
		_:
			mode = ModeTDM.new()
	mode.name = "Mode"
	add_child(mode)
	mode.setup(self)


func _create_participants() -> void:
	var locals: Array = config.get("locals", [{"name": "Player", "device": -1}])
	var team_counts := [0, 0]
	var slot := 0
	for i in locals.size():
		var l: Dictionary = locals[i]
		var p := Participant.new()
		p.id = _alloc_pid()
		p.name = str(l.get("name", "Player %d" % (i + 1)))
		p.local_index = i
		p.device = int(l.get("device", -1))
		p.peer_id = multiplayer.get_unique_id() if Game.is_online() else 1
		if mode.team_based:
			p.team = int(l.get("team", 0))
			team_counts[p.team] += 1
		var hc := HumanController.new()
		hc.device = p.device
		hc.mouse_sensitivity = Settings.mouse_sensitivity
		hc.pad_look_speed = Vector2(Settings.pad_look_speed, Settings.pad_look_speed * 0.68)
		hc.invert_y = Settings.invert_y
		hc.participant = p
		hc.name = "Human%d" % i
		controllers_root.add_child(hc)
		hc.pause_requested.connect(toggle_pause.bind(p))
		p.controller = hc
		p.color = Teams.color_of(p.team, slot)
		if not mode.team_based and l.has("color"):
			p.color = l.color   # colour picked in the local lobby (free-for-all)
		slot += 1
		_add_participant(p)
	var bots := int(config.get("bots", 5))
	var names := BOT_NAMES.duplicate()
	names.shuffle()
	for i in bots:
		var p := Participant.new()
		p.id = _alloc_pid()
		p.name = names[i % names.size()]
		p.is_bot = true
		p.bot_skill = float(config.get("bot_skill", 0.5))
		if mode.team_based:
			p.team = 0 if team_counts[0] <= team_counts[1] else 1
			team_counts[p.team] += 1
		p.color = Teams.color_of(p.team, slot)
		slot += 1
		var bc := make_bot_controller(p)
		controllers_root.add_child(bc)
		p.controller = bc
		_add_participant(p)


## Bots: BotController when available (falls back to a still RemoteController).
func make_bot_controller(p: Participant) -> PawnController:
	var c: PawnController
	var script_path := "res://src/controllers/bot_controller.gd"
	if ResourceLoader.exists(script_path):
		c = load(script_path).new()
	else:
		c = RemoteController.new()
	c.participant = p
	c.name = "Bot%d" % p.id
	return c


func _add_participant(p: Participant) -> void:
	participants.append(p)
	_by_id[p.id] = p


func get_participant(id: int) -> Participant:
	return _by_id.get(id, null)


func local_participants() -> Array[Participant]:
	var out: Array[Participant] = []
	for p in participants:
		if p.is_local_human():
			out.append(p)
	return out


func _create_toys() -> void:
	for t in info.get("toys", []):
		var sp := {"type": t.type, "xform": t.xform, "toy": null, "timer": 0.0}
		toy_spawners.append(sp)
		_spawn_toy(sp)


func _spawn_toy(sp: Dictionary) -> void:
	var toy := ToyRegistry.create(str(sp.type))
	if toy == null:
		return
	toy.net_id = _alloc_net_id()
	toy.spawner = null
	toy.transform = sp.xform   # placed before it enters the world: a body added at the origin and then moved sweeps there (Pawn.teleport_to)
	pawns_root.add_child(toy)
	toy.global_transform = sp.xform   # physics-ok: the same place it was given before entering the tree
	toy.reset_physics_interpolation()
	toy.destroyed.connect(_on_pawn_destroyed)
	sp.toy = toy
	Fx.burst(toy.global_position + Vector3.UP, Color(1, 1, 1), 1.0)


func _alloc_pid() -> int:
	_next_pid += 1
	return _next_pid - 1


func _alloc_net_id() -> int:
	_next_net_id += 1
	return _next_net_id


# --- views --------------------------------------------------------------------

func _create_views_root() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Views"
	add_child(layer)
	_views_root = Control.new()
	_views_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_views_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(_views_root)
	get_viewport().size_changed.connect(_layout_views)


## Adds a split-screen pane for a local human (held back while the team intro plays full-screen).
func add_view(p: Participant) -> void:
	if _views_held:
		if not _views_pending.has(p):
			_views_pending.append(p)
		return
	var v := PlayerView.new()
	v.participant = p
	v.local_index = views.size()
	v.compact = local_participants().size() > 1
	_views_root.add_child(v)
	views.append(v)
	_layout_views()

func _layout_views() -> void:
	var n := views.size()
	for i in n:
		var v := views[i]
		var r := Rect2(0, 0, 1, 1)
		if n == 2:
			r = Rect2(0, 0.5 * i, 1, 0.5)
		elif n >= 3:
			r = Rect2(0.5 * (i % 2), 0.5 * floorf(i / 2.0), 0.5, 0.5)
		v.anchor_left = r.position.x
		v.anchor_top = r.position.y
		v.anchor_right = r.position.x + r.size.x
		v.anchor_bottom = r.position.y + r.size.y
		v.offset_left = 0
		v.offset_top = 0
		v.offset_right = -2 if r.position.x + r.size.x < 1.0 else 0
		v.offset_bottom = -2 if r.position.y + r.size.y < 1.0 else 0


# --- team intro -------------------------------------------------------------------

## Authority: freeze the match for the team cinematic and start it for the local players.
func _begin_intro() -> void:
	if not _intro_wanted():
		return
	intro_hold = float(config.get("intro_hold", load(INTRO_SCRIPT).get("LENGTH")))   # (intro_hold: tests only)
	pawns_root.process_mode = Node.PROCESS_MODE_DISABLED
	controllers_root.process_mode = Node.PROCESS_MODE_DISABLED
	if not local_participants().is_empty():
		_start_intro(0.0)


func _start_intro(offset: float) -> void:
	if DisplayServer.get_name() == "headless" or intro != null:
		return
	intro = load(INTRO_SCRIPT).new()
	add_child(intro)
	intro.call("setup", self, offset)
	_views_held = true


## The intro covers the screen with its VS card (or ended): create the held-back views underneath.
func intro_reveal_views() -> void:
	if not _views_held:
		return
	_views_held = false
	for p in _views_pending:
		if is_instance_valid(self) and participants.has(p):
			add_view(p)
	_views_pending.clear()
	_capture_mouse(true)


func _tick_intro_hold(delta: float) -> void:
	var playing := intro != null and is_instance_valid(intro) and not bool(intro.get("done"))
	if not is_online():
		if not playing:
			_end_intro_hold() # offline: the match starts the moment the cinematic ends or is skipped
		return
	intro_hold -= delta # online: a fixed wait, the same for everyone (a host who skips just waits)
	if intro_hold <= 0.0:
		_end_intro_hold()


func _end_intro_hold() -> void:
	intro_hold = 0.0
	pawns_root.process_mode = Node.PROCESS_MODE_INHERIT
	controllers_root.process_mode = Node.PROCESS_MODE_INHERIT
	if intro and is_instance_valid(intro):
		intro.call("finish_now")
	intro_reveal_views()
	Sfx.play_ui("vo_fight", -2.0, false)


## Team modes open with the cinematic (config "intro", default on); never story or free-for-all.
func _intro_wanted() -> bool:
	if mode == null or not mode.team_based or story != null or str(config.get("mode", "")) == "story":
		return false
	return bool(config.get("intro", true))


## Client: follow the server's hold (net_state "intro"): play the cinematic in step with it if it is still
## young enough when we arrive, end it the moment the server starts the match.
func _client_intro(hold: float) -> void:
	if not _intro_seen:
		_intro_seen = true
		if hold > 2.5 and _intro_wanted():
			_start_intro(float(load(INTRO_SCRIPT).get("LENGTH")) - hold)
	if hold <= 0.0 and intro_hold > 0.0:
		if intro and is_instance_valid(intro):
			intro.call("finish_now")
		intro_reveal_views()
		Sfx.play_ui("vo_fight", -2.0, false)
	intro_hold = hold


func view_of(p: Participant) -> PlayerView:
	for v in views:
		if v.participant == p:
			return v
	return null


func _capture_mouse(on: bool) -> void:
	if DisplayServer.get_name() == "headless":
		return
	var has_kbm := false
	for p in local_participants():
		if p.device < 0:
			has_kbm = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if on and has_kbm else Input.MOUSE_MODE_VISIBLE


## by = the local player who pressed pause (split-screen: they drive the menu with their device).
func toggle_pause(by: Participant = null) -> void:
	if over:
		return
	var showing := _pause_menu != null and is_instance_valid(_pause_menu)
	if showing:
		_pause_menu.queue_free()
		_pause_menu = null
		if not Game.is_online():
			get_tree().paused = false
		_set_humans_enabled(true)
		_capture_mouse(true)
	else:
		_pause_menu = PauseMenu.new()
		_pause_menu.participant = by
		_pause_menu.resume_pressed.connect(toggle_pause)
		_pause_menu.quit_pressed.connect(Game.go_to_menu)
		var layer := CanvasLayer.new()
		layer.layer = 10
		layer.process_mode = Node.PROCESS_MODE_ALWAYS
		add_child(layer)
		layer.add_child(_pause_menu)
		_pause_menu.tree_exited.connect(layer.queue_free)
		if not Game.is_online():
			get_tree().paused = true
		_set_humans_enabled(false)
		_capture_mouse(false)


func _set_humans_enabled(on: bool) -> void:
	for p in local_participants():
		if p.controller is HumanController:
			(p.controller as HumanController).enabled = on


# --- spawning -----------------------------------------------------------------

func pick_spawn(team: int) -> Transform3D:
	var candidates: Array = []
	for s in info.get("spawns", []):
		if not mode.team_based or s.team == team or s.team < 0:
			candidates.append(s.xform)
	if candidates.is_empty():
		for s in info.get("spawns", []):
			candidates.append(s.xform)
	if candidates.is_empty():
		return Transform3D(Basis.IDENTITY, Vector3(0, 2, 0))
	# prefer the spawn farthest from the nearest enemy
	var best: Transform3D = candidates[randi() % candidates.size()]
	var best_score := -INF
	for xf: Transform3D in candidates:
		var nearest := 999.0
		for o in participants:
			if o.pawn and is_instance_valid(o.pawn) and o.pawn.alive and (not mode.team_based or o.team != team):
				nearest = minf(nearest, o.pawn.global_position.distance_to(xf.origin))
		var sc := nearest + randf() * 12.0
		# never stack two pawns on one spawn point (physics would push one through the floor)
		for n in get_tree().get_nodes_in_group("pawns"):
			if (n as Pawn).alive and (n as Pawn).global_position.distance_to(xf.origin) < 3.0:
				sc -= 1000.0
		if sc > best_score:
			best_score = sc
			best = xf
	return best


func spawn_trooper(p: Participant) -> Trooper:
	var xf := pick_spawn(p.team)
	var t := Trooper.new()
	t.tint_color = p.color
	t.net_id = _alloc_net_id()
	t.name = "Trooper_%d" % p.id
	var spot := xf.origin + Vector3.UP * 0.2
	if _spawn_blocked(spot):
		for i in 8:
			var a := TAU * i / 8.0
			var alt := spot + Vector3(cos(a), 0, sin(a)) * 3.0
			if not _spawn_blocked(alt):
				spot = alt
				break
	t.position = spot
	pawns_root.add_child(t)
	t.global_transform = Transform3D(Basis.IDENTITY, spot)
	t.reset_physics_interpolation()
	var yaw := xf.basis.get_euler().y
	p.controller.set_aim(yaw, -0.05)
	if is_online() and not p.is_bot and p.local_index < 0:
		Net.send_set_aim(p.peer_id, yaw)
	t.set_participant(p)
	t.rotation.y = yaw
	t.invulnerable_time = 1.5
	t.destroyed.connect(_on_pawn_destroyed)
	p.trooper = t
	p.pawn = t
	return t


func _spawn_blocked(p: Vector3) -> bool:
	for n in get_tree().get_nodes_in_group("pawns"):
		if (n as Pawn).alive and (n as Pawn).global_position.distance_to(p) < 2.2:
			return true
	var q := PhysicsShapeQueryParameters3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	q.shape = cap
	q.transform = Transform3D(Basis.IDENTITY, p + Vector3.UP * 1.0)
	q.collision_mask = Layers.SOLID
	return not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty()

# --- possession -----------------------------------------------------------------

func find_possessable_toy(trooper: Pawn) -> Pawn:
	var best: Pawn = null
	var best_d := INF
	for n in get_tree().get_nodes_in_group("toys"):
		var toy := n as Pawn
		if toy == null or not toy.alive or toy.occupant != null:
			continue
		var d := toy.global_position.distance_to(trooper.global_position)
		if d < toy.possess_radius and d < best_d:
			best = toy
			best_d = d
	return best


func request_possess_toggle(pawn: Pawn) -> void:
	var p := pawn.participant
	if p == null or over:
		return
	if pawn is Trooper and pawn.host_toy == null:
		var toy := find_possessable_toy(pawn)
		if toy and mode.can_possess(p, toy):
			possess(p, pawn, toy)
	elif pawn.is_toy and pawn.occupant:
		eject(pawn)


func possess(p: Participant, trooper: Pawn, toy: Pawn) -> void:
	trooper.host_toy = toy
	toy.occupant = trooper
	trooper.process_mode = Node.PROCESS_MODE_DISABLED
	if trooper.has_method("dive_into") and DisplayServer.get_name() != "headless":
		trooper.call("dive_into", toy)   # cosmetic: dives in head first, then hides
	else:
		trooper.visible = false
	trooper.collision_layer = 0
	trooper.collision_mask = 0
	toy.set_participant(p)
	p.pawn = toy
	p.stats["takeovers"] = int(p.stats.get("takeovers", 0)) + 1
	Fx.burst(toy.global_position + Vector3.UP * 1.5, p.color, 1.2)
	Sfx.play_at("possess", toy.global_position)
	Barks.event(toy, "possess")


func eject(toy: Pawn, violent := false) -> void:
	var trooper := toy.occupant
	var p := toy.participant
	if not violent and toy.alive:
		Barks.event(toy, "leave")
	toy.occupant = null
	toy.set_participant(null)
	if trooper == null or not is_instance_valid(trooper):
		return
	trooper.host_toy = null
	trooper.visible = true
	trooper.process_mode = Node.PROCESS_MODE_INHERIT
	trooper.collision_layer = Layers.PAWNS
	trooper.collision_mask = Layers.WORLD | Layers.PAWNS | Layers.PROPS
	var pos: Vector3 = toy.call("eject_position") if toy.has_method("eject_position") else toy.global_position + Vector3.UP * 3.0
	trooper.teleport_to(Transform3D(trooper.global_basis, pos))
	trooper.reset_physics_interpolation()
	if toy.kind == "plane" and not toy.grounded():
		# ejection seat: pop up and clear of the plane, keep some of its momentum
		trooper.velocity = Vector3(0, 16, 0) + toy.velocity * 0.45
		Fx.burst(pos, Color(1, 0.9, 0.6), 1.2)
		Sfx.play_at("whoosh", pos)
	else:
		trooper.velocity = Vector3(0, 7, 0) + toy.velocity * 0.3
	if violent:
		trooper.invulnerable_time = 1.0
	if p:
		p.pawn = trooper
		trooper.input.aim_yaw = p.controller.aim_yaw
	Sfx.play_at("eject", pos)


func possess_prompt(p: Participant) -> String:
	var pawn := p.pawn
	if pawn == null or not pawn.alive:
		return ""
	var key := "E" if p.device < 0 else "Y"
	if pawn is Trooper and (pawn as Trooper).can_open_chute():
		return "[%s] Open parachute!" % ("Space" if p.device < 0 else "A")
	if pawn.kind == "plane" and not pawn.grounded():
		return "[%s] Eject" % key if pawn.health_ratio() < 0.5 else ""
	if pawn is Trooper and pawn.host_toy == null:
		var toy := find_possessable_toy(pawn)
		if toy and mode.can_possess(p, toy):
			return "[%s] Take over the %s" % [key, toy.display_name]
		elif toy:
			return mode.possess_refused_text(p, toy)
	elif pawn.is_toy:
		return ""
	return ""


# --- events -------------------------------------------------------------------

func on_pawn_damaged(pawn: Pawn, _amount: float, attacker_id: int) -> void:
	var a := get_participant(attacker_id)
	if a and not a.is_bot and a.local_index < 0 and pawn.participant != a and is_online():
		Net.send_hit_marker(a.peer_id)
	if a and a.is_local_human() and pawn.participant != a:
		var v := view_of(a)
		if v:
			v.hud.hit_confirmed()


## Any machine, a pawn is being destroyed (Pawn.destroy, before it is marked dead): barks (authority only).
## (Pawn calls this rather than Barks directly: a Pawn -> Barks reference cost ~2 MB of static memory in
## budget -Low, presumably from the Pawn <-> Barks <-> Trooper script cycle; same for Combat, Fx, modes.)
func on_pawn_dying(pawn: Pawn, killer_id: int) -> void:
	Barks.on_destroyed(pawn, killer_id)


## Barks entry points for the game code (modes, Combat, Fx go through the match: see on_pawn_dying).
func bark(pawn: Pawn, ev: String) -> void:
	Barks.event(pawn, ev)


func bark_near_miss(shooter: Pawn, from: Vector3, to: Vector3, hit: Object) -> void:
	Barks.near_miss(shooter, from, to, hit)


func bark_remote(args: Array) -> void:
	Barks.play_remote(args)


func _on_pawn_destroyed(pawn: Pawn, killer_id: int) -> void:
	if Game.is_online():
		Net.send_death(pawn)   # (clients: the killing blow, so their corpse flies the same way)
	var killer := get_participant(killer_id)
	if pawn is Trooper:
		var victim := pawn.participant
		if victim == null:
			return
		mode.on_trooper_died(victim, pawn.global_position)
		victim.deaths += 1
		victim.trooper = null
		victim.pawn = null
		victim.respawn_time = RESPAWN_TIME
		if killer and killer != victim:
			killer.kills += 1
		mode.on_kill(killer, victim)
		var txt := "%s  ✖  %s" % [killer.name, victim.name] if killer and killer != victim else "%s got knocked over" % victim.name
		feed(txt, killer.color if killer else Color(0.9, 0.9, 0.9))
	elif pawn.is_toy:
		var owner_p := pawn.participant
		if pawn.occupant:
			eject(pawn, true)
		mode.on_toy_destroyed(killer, pawn)
		if killer and killer != owner_p:
			killer.stats["wrecks"] = int(killer.stats.get("wrecks", 0)) + 1
		if killer:
			feed("%s wrecked %s" % [killer.name, ("%s's %s" % [owner_p.name, pawn.display_name]) if owner_p else "a " + pawn.display_name], killer.color)
		for sp in toy_spawners:
			if sp.toy == pawn:
				sp.toy = null
				sp.timer = TOY_RESPAWN_TIME


func feed(text: String, color := Color.WHITE) -> void:
	if is_online() and Game.is_authority():
		Net.send_feed(text, color)
	print("[feed %.0f] %s" % [elapsed, text])
	for v in views:
		v.hud.add_feed(text, color)


func shake_at(pos: Vector3, radius: float) -> void:
	for v in views:
		if v.rig and v.rig.camera:
			var d := v.rig.camera.global_position.distance_to(pos)
			var s := clampf(1.0 - d / (radius * 7.0), 0.0, 1.0) * Settings.screen_shake
			if s > 0.0:
				v.rig.add_shake(s * 0.9)


func add_projectile(p: Node3D) -> void:
	proj_root.add_child(p)
	if is_online() and Game.is_authority() and p is Projectile:
		var pr := p as Projectile
		Net.send_fx("proj", [pr.visual_kind, pr.global_position, pr.velocity, pr.gravity_scale, pr.bounce, pr.lifetime, pr.fuse, pr.spin])


## Network: replicate an effect to clients (implemented by the net layer).
func broadcast_fx(kind: String, args: Array) -> void:
	Net.send_fx(kind, args)


# --- loop -----------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if not Game.is_authority():
		return
	if intro_hold > 0.0:
		_tick_intro_hold(delta)
		return
	elapsed += delta
	if over:
		_end_timer -= delta
		if _end_timer <= 0.0 and not config.get("stay_after_end", false):
			if is_online():
				Net.restart_match(config)
				_end_timer = 999.0
			else:
				Game.go_to_menu()
		return
	time_left -= delta
	for p in participants:
		if p.trooper == null and p.pawn == null:
			p.respawn_time -= delta
			if p.respawn_time <= 0.0:
				spawn_trooper(p)
	for sp in toy_spawners:
		if sp.toy == null:
			sp.timer -= delta
			if sp.timer <= 0.0:
				_spawn_toy(sp)
	mode.tick(delta)
	if mode.is_finished() or time_left <= 0.0:
		end_match()


func end_match() -> void:
	if over:
		return
	over = true
	_end_timer = 9.0
	_bark_outcome()
	var txt := mode.winner_text()
	match_ended.emit(txt)
	_set_humans_enabled(false)
	if is_online():
		_announce_end.rpc()
	else:
		_announce_end()


## Authority: every controlled pawn says its win / lose line (Barks limits what each machine hears:
## the local player's own pawn first, then the loudest others).
func _bark_outcome() -> void:
	var lead := mode.leading_team() if mode.team_based else -1
	var best: Participant = null
	for o in participants:
		if best == null or o.score > best.score:
			best = o
	for o in participants:
		if o.pawn and is_instance_valid(o.pawn) and o.pawn.alive:
			var won := o.team == lead if mode.team_based else o == best
			Barks.event(o.pawn, "win" if won else "lose")


## Victory/defeat jingle + voice for the local players (runs on every machine).
@rpc("authority", "call_local", "reliable")
func _announce_end() -> void:
	over = true
	var locals := local_participants()
	Game.music.match_ended(GameText.outcome_for(self, locals[0]) if not locals.is_empty() else 0)
	if locals.is_empty():
		return
	var me := locals[0]
	var won := false
	if mode.team_based:
		won = mode.leading_team() == me.team
	else:
		var best := me
		for o in participants:
			if o.score > best.score:
				best = o
		won = best == me
	Sfx.play_ui("vo_you_win" if won else "vo_you_lose", 0.0, false)
	_end_poses()


## Results: winners cheer, losers slump (every pawn on every machine; cosmetic).
func _end_poses() -> void:
	var lead := mode.leading_team() if mode.team_based else -1
	var best: Participant = null
	for o in participants:
		if best == null or o.score > best.score:
			best = o
	for n in pawns_root.get_children():
		var pw := n as Pawn
		if pw == null or not pw.alive or pw.participant == null:
			continue
		pw.end_pose(pw.participant.team == lead if mode.team_based else pw.participant == best)


# --- HUD text -------------------------------------------------------------------

func center_message(p: Participant) -> String:
	if over:
		return mode.winner_text()
	if intro_hold > 0.0:
		return "Get ready!"
	if p.pawn == null:
		return "Back in %d..." % ceili(maxf(p.respawn_time, 0.0))
	if elapsed < 2.5:
		return "%s — FIGHT!" % mode.mode_name
	return mode.status_text(p)


func score_text(p: Participant) -> String:
	var t := maxf(time_left, 0.0)
	return "%s     %d:%02d" % [mode.hud_text(p), int(t) / 60, int(t) % 60]


func scoreboard_text() -> String:
	var lines: Array[String] = []
	var sorted := participants.duplicate()
	sorted.sort_custom(func(a: Participant, b: Participant) -> bool: return a.score > b.score)
	lines.append("%-18s %5s %5s %5s" % ["", "SCORE", "K", "D"])
	for p in sorted:
		var tag := "" if p.team < 0 else ("[G] " if p.team == 0 else "[O] ")
		lines.append("%-18s %5d %5d %5d" % [tag + p.name, p.score, p.kills, p.deaths])
	return "\n".join(lines)


# --- navigation -------------------------------------------------------------------

var nav_region: NavigationRegion3D
var nav_ready := false


## Bakes a nav mesh from the room's static colliders (runs once at match start).
func _bake_navigation() -> void:
	if house != null:
		nav_ready = true # (house lane hook: each apartment room bakes its own region as it loads)
		return
	var t0 := Time.get_ticks_msec()
	var nm := NavigationMesh.new()
	nm.cell_size = 0.25
	nm.cell_height = 0.25
	nm.agent_radius = 0.75
	nm.agent_height = 1.75
	nm.agent_max_climb = 0.75
	nm.agent_max_slope = 46.0
	nm.region_min_size = 4.0
	nm.edge_max_error = 1.5
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = Layers.WORLD
	nm.geometry_source_geometry_mode = NavigationMesh.SOURCE_GEOMETRY_ROOT_NODE_CHILDREN
	var size: Vector3 = info.get("size", Vector3(144, 92, 112))
	nm.filter_baking_aabb = AABB(Vector3(-size.x * 0.5 - 1, -1, -size.z * 0.5 - 1), Vector3(size.x + 2, size.y - 4, size.z + 2))
	var src := NavigationMeshSourceGeometryData3D.new()
	NavigationServer3D.parse_source_geometry_data(nm, src, world_root)
	NavigationServer3D.bake_from_source_geometry_data(nm, src)
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Nav"
	nav_region.navigation_mesh = nm
	world_root.add_child(nav_region)
	nav_ready = true
	print("[match] nav mesh baked in %d ms (%d polygons)" % [Time.get_ticks_msec() - t0, nm.get_polygon_count()])


func nav_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return PackedVector3Array()
	return NavigationServer3D.map_get_path(map, from, to, true)


func nav_closest(p: Vector3) -> Vector3:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return p
	return NavigationServer3D.map_get_closest_point(map, p)


## A random reachable point on the floor nav mesh (for roaming).
func nav_random_point() -> Vector3:
	var map := get_world_3d().navigation_map
	if NavigationServer3D.map_get_iteration_id(map) == 0:
		return Vector3.ZERO
	return NavigationServer3D.map_get_random_point(map, 1, true)

# --- online -----------------------------------------------------------------------

func make_human_controller(p: Participant, device: int) -> HumanController:
	var hc := HumanController.new()
	hc.device = device
	hc.mouse_sensitivity = Settings.mouse_sensitivity
	hc.pad_look_speed = Vector2(Settings.pad_look_speed, Settings.pad_look_speed * 0.68)
	hc.invert_y = Settings.invert_y
	hc.participant = p
	hc.name = "Human%d" % p.id
	controllers_root.add_child(hc)
	hc.pause_requested.connect(toggle_pause.bind(p))
	return hc


func participant_for_peer(peer: int) -> Participant:
	for p in participants:
		if p.peer_id == peer and not p.is_bot and p.local_index < 0:
			return p
	return null


## Server: a network player joins. Takes a bot's place if the room is full ("bots fill slots").
func add_remote_participant(peer: int, pname: String) -> Participant:
	var counts := [0, 0]
	for o in participants:
		if o.team >= 0:
			counts[o.team] += 1
	var team := -1
	if mode.team_based:
		team = 0 if counts[0] <= counts[1] else 1
	# swap out a bot of that team so the match stays the same size
	var max_total := int(config.get("max_players", 16))
	if participants.size() >= max_total or int(config.get("bots", 0)) > 0:
		for o in participants:
			if o.is_bot and (team < 0 or o.team == team):
				_remove_participant(o)
				break
	var p := Participant.new()
	p.id = _alloc_pid()
	p.name = pname if pname != "" else "Player %d" % p.id
	p.peer_id = peer
	p.team = team
	p.color = Teams.color_of(team, p.id)
	var rc := RemoteController.new()
	rc.participant = p
	rc.name = "Remote%d" % p.id
	controllers_root.add_child(rc)
	p.controller = rc
	_add_participant(p)
	spawn_trooper(p)
	feed("%s joined the battle!" % p.name, p.color)
	return p


func remove_remote_participant(peer: int) -> void:
	var p := participant_for_peer(peer)
	if p == null:
		return
	feed("%s left" % p.name, Color(0.8, 0.8, 0.8))
	var team := p.team
	_remove_participant(p)
	# bring a bot back in
	if int(config.get("bots", 0)) > 0 or local_participants().is_empty():
		var b := Participant.new()
		b.id = _alloc_pid()
		b.name = BOT_NAMES[randi() % BOT_NAMES.size()]
		b.is_bot = true
		b.bot_skill = float(config.get("bot_skill", 0.5))
		b.team = team
		b.color = Teams.color_of(team, b.id)
		var bc := make_bot_controller(b)
		controllers_root.add_child(bc)
		b.controller = bc
		_add_participant(b)
		spawn_trooper(b)


func _remove_participant(p: Participant) -> void:
	if p.pawn and is_instance_valid(p.pawn) and p.pawn.is_toy:
		eject(p.pawn)
	if p.trooper and is_instance_valid(p.trooper):
		p.trooper.queue_free()
	if p.controller and is_instance_valid(p.controller):
		p.controller.queue_free()
	participants.erase(p)
	_by_id.erase(p.id)


## Server -> client, a few times per second (reliable): who is playing, scores, objectives.
func net_state() -> Dictionary:
	var ps: Array = []
	for p in participants:
		ps.append([p.id, p.name, p.team, p.color, p.is_bot, p.peer_id, p.kills, p.deaths, p.score,
			p.pawn.net_id if p.pawn and is_instance_valid(p.pawn) else 0,
			p.trooper.net_id if p.trooper and is_instance_valid(p.trooper) else 0, p.respawn_time])
	return {"ps": ps, "time": time_left, "over": over, "el": elapsed, "mode": mode.net_state(), "intro": intro_hold}


func client_apply_state(s: Dictionary) -> void:
	time_left = s.get("time", time_left)
	elapsed = s.get("el", elapsed)
	_client_intro(float(s.get("intro", 0.0)))
	var seen := {}
	for row: Array in s.get("ps", []):
		var id: int = row[0]
		seen[id] = true
		var p := get_participant(id)
		if p == null:
			p = Participant.new()
			p.id = id
			p.peer_id = row[5]
			_add_participant(p)
			if id == Net.my_pid:
				p.local_index = 0
				p.device = HumanController.DEVICE_ANY
				p.controller = make_human_controller(p, p.device)
				if Net._pending_aim != INF:
					p.controller.set_aim(Net._pending_aim, -0.05)
					Net._pending_aim = INF
				add_view(p)
				_capture_mouse(true)
		p.name = row[1]
		p.team = row[2]
		p.color = row[3]
		p.is_bot = row[4]
		p.kills = row[6]
		p.deaths = row[7]
		p.score = row[8]
		p.respawn_time = row[11]
	for p in participants.duplicate():
		if not seen.has(p.id):
			participants.erase(p)
			_by_id.erase(p.id)
	mode.apply_net_state(s.get("mode", {}))
	if s.get("over", false) and not over:
		over = true
		_set_humans_enabled(false)


## Client: positions/health/etc. of every pawn, 20 times a second.
## Client: apply (a part of) a snapshot. `seen` collects the net ids of every part of the same snapshot;
## pawns missing from it are removed only when `complete` (all parts arrived: net.gd splits snapshots).
func client_apply_snapshot(rows: PackedFloat32Array, seen := {}, complete := true) -> void:
	var stride := Pawn.NET_STRIDE
	var i := 0
	while i + stride <= rows.size():
		var nid := int(rows[i])
		seen[nid] = true
		var existing: Variant = _pawn_by_net.get(nid, null)
		var pw: Pawn = existing if is_instance_valid(existing) else null
		if pw == null:
			if int(rows[i + 14]) & Pawn.NF_ALIVE == 0:
				i += stride # already dead on the server and gone here: don't resurrect it
				continue
			pw = _client_create_pawn(int(rows[i + 1]), nid)
		if pw:
			var owner := int(rows[i + 2])
			var op := get_participant(owner)
			if owner != pw.owner_pid and (op != null or owner < 0):
				pw.owner_pid = owner
				pw.set_participant(op)
				if pw.is_toy:
					pw.occupant = op.trooper if op and is_instance_valid(op.trooper) else null
			pw.net_apply(rows, i)
		i += stride
	# who controls what, right now (camera follows immediately after possessing)
	for p in participants:
		var toy: Pawn = null
		var tr: Pawn = null
		for nid2 in _pawn_by_net:
			var qv: Variant = _pawn_by_net[nid2]
			if not is_instance_valid(qv):
				continue # freed this frame (wrecked toy, dead trooper)
			var q := qv as Pawn
			if q.alive and q.owner_pid == p.id:
				if q.is_toy:
					toy = q
				else:
					tr = q
		p.trooper = tr
		p.pawn = toy if toy else tr
	if not complete:
		return
	for nid in _pawn_by_net.keys():
		if not seen.has(nid):
			var pv: Variant = _pawn_by_net[nid]
			_pawn_by_net.erase(nid)
			if is_instance_valid(pv) and (pv as Pawn).alive:
				(pv as Pawn).queue_free()


## Client: the server says this pawn died (Net.send_death): the blow first, then the death, so the local
## corpse / wreck pieces get the same impulse as on the server.
func client_pawn_died(a: PackedFloat32Array) -> void:
	if not is_instance_valid(self) or not is_inside_tree():
		return
	var v: Variant = _pawn_by_net.get(int(a[0]), null)
	if not is_instance_valid(v):
		return
	var pw := v as Pawn
	if not pw.alive:
		return
	pw.hit_impulse = Vector3(a[1], a[2], a[3])
	pw.hit_dir = Vector3(a[4], a[5], a[6])
	pw.velocity = Vector3(a[7], a[8], a[9])
	pw.global_position = Vector3(a[10], a[11], a[12])   # physics-ok: network client, the server owns the physics
	pw.destroy(-1)


func _client_create_pawn(kind_code: int, nid: int) -> Pawn:
	if kind_code < 0 or kind_code >= Pawn.KINDS.size():
		return null
	var kind: String = Pawn.KINDS[kind_code]
	var pw: Pawn = Trooper.new() if kind == "trooper" else ToyRegistry.create(kind)
	if pw == null:
		return null
	pw.net_id = nid
	pw.name = "%s_%d" % [kind, nid]
	pawns_root.add_child(pw)
	_pawn_by_net[nid] = pw
	return pw


## Client: a look-alike projectile so shells and rockets are visible (the server owns the real one).
func spawn_cosmetic_projectile(a: Array) -> void:
	var p := Projectile.new()
	p.cosmetic = true
	p.visual_kind = a[0]
	p.position = a[1]
	p.velocity = a[2]
	p.gravity_scale = a[3]
	p.bounce = a[4]
	p.lifetime = a[5]
	p.fuse = a[6]
	p.spin = a[7]
	var vis := ProjectileVisuals.make(p.visual_kind)
	p.add_child(vis)
	p.visual = vis
	proj_root.add_child(p)

# --- physics props (online) ----------------------------------------------------------

func unregister_prop(p: PhysicsProp) -> void:
	props_by_id.erase(p.prop_id)
	_prop_was_awake.erase(p.prop_id)


## Client: the server says this prop broke.
func client_break_prop(id: int) -> void:
	var v: Variant = props_by_id.get(id, null)
	props_by_id.erase(id)
	if is_instance_valid(v):
		var p := v as PhysicsProp
		p.broken = true
		p.shatter_local()
		p.queue_free()


## Server: transforms of moving props (plus one final row when a prop falls asleep). full = all.
func net_props_rows(full: bool) -> PackedFloat32Array:
	var rows := PackedFloat32Array()
	for id in props_by_id:
		var v: Variant = props_by_id[id]
		if not is_instance_valid(v):
			continue
		var p := v as PhysicsProp
		var awake := not p.sleeping or p.scripted   # (a scripted move is frozen, so "asleep": clients still follow it)
		if full or awake or _prop_was_awake.get(id, false):
			var q := p.global_basis.get_rotation_quaternion()
			var o := p.global_position
			rows.append_array([float(id), o.x, o.y, o.z, q.x, q.y, q.z, q.w])
		if not full:
			_prop_was_awake[id] = awake
	return rows


func client_apply_props(rows: PackedFloat32Array, full: bool) -> void:
	var seen := {}
	var i := 0
	while i + 8 <= rows.size():
		var id := int(rows[i])
		seen[id] = true
		var v: Variant = props_by_id.get(id, null)
		if is_instance_valid(v):
			var xf := Transform3D(Basis(Quaternion(rows[i + 4], rows[i + 5], rows[i + 6], rows[i + 7]).normalized()), Vector3(rows[i + 1], rows[i + 2], rows[i + 3]))
			(v as PhysicsProp).net_set(xf)
		i += 8
	if full:
		# props already broken on the server before we joined
		for id in props_by_id.keys():
			if not seen.has(id):
				var v: Variant = props_by_id[id]
				props_by_id.erase(id)
				if is_instance_valid(v):
					(v as Node).queue_free()

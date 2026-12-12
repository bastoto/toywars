class_name StoryEnemies
extends RefCounted
## Dimmed toys: roster toys driven by the bot AI (StoryEnemyController) on team 1, tinted Lumen's cold
## blue, that never hop out. Bosses get more health and a name on the boss bar.
## Action: {do: "spawn_enemy", kind, marker, offset [x,y,z], tag, count, boss: "Clash", health: x1..}

const DIMMED := Color(0.45, 0.72, 1.0)
const SKILL := [0.25, 0.5, 0.72]
const BOSS_HP := [0.7, 1.0, 1.4]


static func spawn(d: StoryDirector, a: Dictionary) -> void:
	var m := d.m
	var kind := str(a.get("kind", "monkey"))
	var tag := str(a.get("tag", "enemies"))
	var n := int(a.get("count", 1))
	var base := d.marker_xform(str(a.get("marker", "")))
	for i in n:
		var p := Participant.new()
		p.id = m._alloc_pid()
		p.name = str(a.get("name", "Dimmed toy"))
		p.is_bot = true
		p.team = 1
		p.bot_skill = SKILL[clampi(d.state.difficulty, 0, 2)]
		p.color = DIMMED
		var bc := StoryEnemyController.new()
		bc.participant = p
		bc.name = "Dimmed%d" % p.id
		m.controllers_root.add_child(bc)
		p.controller = bc
		m._add_participant(p)
		var toy := ToyRegistry.create(kind)
		if toy == null:
			continue
		toy.net_id = m._alloc_net_id()
		toy.set_meta("story_enemy", tag)
		m.pawns_root.add_child(toy)
		var off := MapBuilder.v3(a.get("offset"), Vector3.ZERO) + Vector3(cos(i * 2.4) * 4.0 * mini(i, 1), 0, sin(i * 2.4) * 4.0 * mini(i, 1))
		toy.teleport_to(Transform3D(base.basis, base.origin + base.basis * off + Vector3.UP * 0.3))   # (a jump, not a sweep: Pawn.teleport_to)
		toy.reset_physics_interpolation()
		toy.destroyed.connect(m._on_pawn_destroyed)
		var hp: float = float(a.get("health", 1.0)) * (BOSS_HP[clampi(d.state.difficulty, 0, 2)] if a.has("boss") else 1.0)
		toy.max_health *= hp
		toy.health = toy.max_health
		if bool(a.get("shielded", false)):
			toy.set_meta("story_shield", true)   # immune until a story action ("unshield") opens it
		# a hidden trooper "inside" (the match's possession bookkeeping expects one)
		var tr := Trooper.new()
		tr.tint_color = DIMMED
		tr.net_id = m._alloc_net_id()
		m.pawns_root.add_child(tr)
		tr.teleport_to(Transform3D(Basis.IDENTITY, toy.global_position + Vector3.UP * 3.0))
		tr.set_participant(p)
		p.trooper = tr
		tr.host_toy = toy
		toy.occupant = tr
		tr.process_mode = Node.PROCESS_MODE_DISABLED
		tr.visible = false
		tr.collision_layer = 0
		tr.collision_mask = 0
		toy.set_participant(p)
		p.pawn = toy
		toy.set_meta("story_participant", p.id)
		if not bool(a.get("wreck", false)):
			# beaten Dimmed toys fall asleep (they wake later as themselves) instead of breaking
			toy.health_changed.connect(_on_hp.bind(d, toy))
		Fx.burst(toy.global_position + Vector3.UP * 2.0, DIMMED, 1.4)
		d.enemy_spawned(tag, toy, str(a.get("boss", "")))


static func _on_hp(_pw: Pawn, d: StoryDirector, toy: Pawn) -> void:
	if toy.health > 0.5 or not toy.has_meta("story_enemy"):
		return
	toy.health = 1.0          # read right after this signal: the toy is not destroyed
	toy.invulnerable_time = 1.0
	calm.call_deferred(d, toy)


## The cold glow leaves a beaten Dimmed toy: its bot leaves, the toy goes back to sleep (stays in the room).
static func calm(d: StoryDirector, toy: Pawn) -> void:
	if not is_instance_valid(toy) or not toy.has_meta("story_enemy"):
		return
	toy.remove_meta("story_enemy")
	toy.set_meta("story_calmed", true)
	var p := d.m.get_participant(int(toy.get_meta("story_participant", -1)))
	toy.occupant = null
	toy.set_participant(null)
	if p:
		p.pawn = null
		d.m._remove_participant(p)
	toy.health = toy.max_health * 0.5
	toy.velocity = Vector3.ZERO
	Fx.burst(toy.global_position + Vector3.UP * 2.0, Color(1.0, 0.85, 0.5), 1.6)
	Sfx.play_at("possess", toy.global_position, -2.0)


## A Dimmed toy was wrecked: its bot leaves the match (no respawn).
static func on_destroyed(d: StoryDirector, toy: Pawn) -> void:
	var pid := int(toy.get_meta("story_participant", -1))
	var p := d.m.get_participant(pid)
	if p:
		d.m._remove_participant(p)


static func clear(d: StoryDirector, tag: String) -> void:
	for n in d.m.get_tree().get_nodes_in_group("toys"):
		var t := n as Pawn
		if t.has_meta("story_enemy") and (tag == "" or str(t.get_meta("story_enemy")) == tag):
			on_destroyed(d, t)
			t.queue_free()

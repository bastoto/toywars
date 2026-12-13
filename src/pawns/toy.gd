class_name Toy
extends Pawn
## Base for every possessable toy. Asleep (dim eyes, floating "z") until a trooper jumps in.

@export var eject_height := 3.0
@export var ram_damage_scale := 0.0     ## > 0: hitting enemies at speed hurts them
@export var ram_min_speed := 10.0
## Looping engine sound (sfx name) and the speed that maps to full pitch.
@export var engine_sound := ""
@export var engine_top_speed := 25.0
## Vehicles (RC truck, plane, tank) have a car radio: Game.radio plays while a local player drives (docs/RADIO.md).
@export var has_radio := false

var _engine: AudioStreamPlayer3D

var awake := false
var _eye_mats: Array[StandardMaterial3D] = []
var _team_mats: Array[StandardMaterial3D] = []
var _ring: MeshInstance3D
var _ring_mat: StandardMaterial3D
var _zzz: Label3D
var _zzz_t := 0.0
var _ram_cd := {}
var base_color := Color(0.6, 0.6, 0.6)


func _init() -> void:
	is_toy = true


func _ready() -> void:
	super._ready()
	_ring_mat = Mats.fx(Color(1, 1, 1, 0.55))
	_ring = MeshGen.torus(possess_radius * 0.55, possess_radius * 0.62, _ring_mat, Vector3(0, 0.15, 0), self)
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	_zzz = Label3D.new()
	_zzz.text = "z Z"
	_zzz.font_size = 96
	_zzz.pixel_size = 0.012
	_zzz.outline_size = 18
	_zzz.modulate = Color(1, 1, 1, 0.9)
	_zzz.outline_modulate = Color(0.2, 0.25, 0.45, 0.8)
	_zzz.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_zzz.no_depth_test = false
	_zzz.position = Vector3(0, eject_height + 0.8, 0)
	var f := UiTheme.font()
	if f:
		_zzz.font = f
	add_child(_zzz)
	_update_awake()
	if engine_sound != "" and DisplayServer.get_name() != "headless":
		var list := Sfx.streams_for(engine_sound)
		if not list.is_empty():
			_engine = AudioStreamPlayer3D.new()
			_engine.stream = list[0]
			_engine.bus = "SFX"
			_engine.unit_size = 10.0
			_engine.max_distance = 90.0
			_engine.volume_db = -60.0
			_engine.position.y = 1.0
			add_child(_engine)
			_engine.play()


## Eye/headlight material (glows in team colour when possessed).
func eye_material() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.15, 0.15, 0.18)
	m.roughness = 0.2
	m.metallic_specular = 0.9
	m.rim = 0.0
	m.clearcoat = 0.0
	Mats.lit_base(m) # emission always on (energy 0 while asleep) and the shared plastic shader (perf)
	_eye_mats.append(m)
	return m


## Accent material recoloured with the controlling team (stripes, flags).
func team_material(rough := 0.35) -> StandardMaterial3D:
	var m := Mats.plastic(Color(0.85, 0.85, 0.85), rough, true)
	_team_mats.append(m)
	register_flash_material(m)
	return m


## Main body material that flashes when hit.
func body_material(c: Color, rough := 0.35) -> StandardMaterial3D:
	var m := Mats.plastic(c, rough, true)
	register_flash_material(m)
	return m


func _on_control_changed() -> void:
	_update_awake()


func _update_awake() -> void:
	var was := awake
	awake = participant != null
	if awake and not was and is_inside_tree():
		wake_pop(0.3)           # the trooper's dive lands, then the toy jolts awake
		var f := death_face()
		if f:
			f.mood = 0.0
	elif was and not awake and alive:
		squash_kick(-3.5)       # slumps back to sleep
	var c := tint_color if awake else Color(0.85, 0.85, 0.85)
	for m in _team_mats:
		m.albedo_color = c
	for m in _eye_mats:
		m.emission = tint_color
		m.emission_energy_multiplier = 3.0 if awake else 0.0
		m.albedo_color = tint_color if awake else Color(0.15, 0.15, 0.18)
	if _ring:
		_ring.visible = awake
		_ring_mat.albedo_color = Color(tint_color, 0.55)
	if _zzz:
		_zzz.visible = not awake and alive


func _apply_tint() -> void:
	_update_awake()


func _update_flash() -> void:
	super._update_flash()
	if _flash_time <= 0.0:
		_update_awake()


const ZZZ_MAX_SCREEN := 0.05 ## the sleep "z Z" never gets taller than this fraction of the screen height
const ZZZ_WORLD_H := 96.0 * 0.012 ## its unscaled height (font_size * pixel_size)


## Shrinks the sleep label when a camera is close (it covered a third of the screen next to a toy),
## so it stays a hint; from further away it keeps its normal world size. Uses the nearest player camera.
func _zzz_fit_screen() -> void:
	var cams: Array[Camera3D] = []
	var m := Game.match_node
	if m:
		for v in m.views:
			if v and v.rig and is_instance_valid(v.rig.camera):
				cams.append(v.rig.camera)
	if cams.is_empty():
		var c := get_viewport().get_camera_3d()
		if c:
			cams.append(c)
	var k := 1.0
	var world_h := ZZZ_WORLD_H * global_basis.get_scale().y
	for c in cams:
		var d := c.global_position.distance_to(_zzz.global_position)
		var view_h := 2.0 * d * tan(deg_to_rad(c.fov) * 0.5)
		k = minf(k, ZZZ_MAX_SCREEN * view_h / maxf(world_h, 0.001))
	k = maxf(k, 0.05)
	if absf(_zzz.scale.x - k) > 0.01:
		_zzz.scale = Vector3.ONE * k


func _physics_process(delta: float) -> void:
	super._physics_process(delta)
	if _engine:
		var spd := velocity.length()
		var target_db := -10.0 + clampf(spd / engine_top_speed, 0.0, 1.0) * 6.0 if awake and alive else -60.0
		_engine.volume_db = lerpf(_engine.volume_db, target_db, 1.0 - exp(-6.0 * delta))
		_engine.pitch_scale = lerpf(_engine.pitch_scale, 0.8 + clampf(spd / engine_top_speed, 0.0, 1.5) * 0.7, 1.0 - exp(-8.0 * delta))
	_update_damage_fx(delta)
	if _zzz and _zzz.visible:
		_zzz_t += delta
		_zzz.position.y = eject_height + 0.8 + sin(_zzz_t * 2.0) * 0.25
		# perf: fade with the instance transparency (a Label3D rebuilds its text mesh whenever its
		# modulate changes: 22 sleeping toys did that every physics tick); same alpha 0.6..0.9 as before
		_zzz.transparency = 1.0 - (0.6 + 0.3 * sin(_zzz_t * 3.0)) / 0.9
		_zzz_fit_screen()
	for k in _ram_cd.keys():
		_ram_cd[k] -= delta
		if _ram_cd[k] <= 0.0:
			_ram_cd.erase(k)


## Call after move_and_slide(): damages enemies we drove into.
func process_ram(speed: float) -> void:
	if ram_damage_scale <= 0.0 or speed < ram_min_speed or participant == null:
		return
	for i in get_slide_collision_count():
		var c := get_slide_collision(i)
		var other := c.get_collider()
		if other is Pawn and other != self and not _ram_cd.has(other):
			var v := other as Pawn
			var dmg := (speed - ram_min_speed * 0.5) * ram_damage_scale
			if Combat.deal(v, dmg, participant.id, c.get_position(), velocity.normalized() * speed * 0.6 + Vector3.UP * 6.0):
				_ram_cd[other] = 0.6
				Fx.impact(c.get_position(), c.get_normal(), true)
				Sfx.play_at("ram", c.get_position())


func eject_position() -> Vector3:
	var base := global_position + Vector3.UP * eject_height
	var space := get_world_3d().direct_space_state
	# prefer straight up; if blocked, try the sides
	for off in [Vector3.ZERO, global_basis.x * 4.0, -global_basis.x * 4.0, global_basis.z * 5.0]:
		var p: Vector3 = base + off
		var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 1.0, p + Vector3.UP * 1.8, Layers.SOLID)
		if space.intersect_ray(q).is_empty():
			return p
	return base


# --- death ------------------------------------------------------------------------------------
# A wrecked toy doesn't just vanish: it is knocked out (sparks, smoke, its eyes go dizzy and dark),
# plays its own death throes for death_time() seconds on a Corpse body (tumbling, flopping, winding
# down, dropping what it held), then bursts into its charred parts. Gameplay (the kill, the blast
# damage) happens at once; everything after is local cosmetics on every peer.

var dying_t := -1.0
var _broken := false
var _corpse: Corpse
var _limp: Limp
var _death := {}


func _on_destroyed() -> void:
	collision_layer = 0
	collision_mask = 0
	if _zzz:
		_zzz.visible = false
	if _ring:
		_ring.visible = false
	if _engine:
		_engine.stop()
	# the blast hurts right away (its fireball is shown when the toy finally breaks apart)
	Combat.explode(Game.match_node, global_position + Vector3.UP * 1.0, 6.0, 30.0, last_attacker_id, 10.0, 1.2, -1.0, false)
	for m in _eye_mats:
		m.emission_energy_multiplier = 0.0
		m.albedo_color = Color(0.1, 0.1, 0.12)
	dying_t = 0.0
	var t := death_time()
	if DisplayServer.get_name() != "headless" and Game.match_node and is_inside_tree():
		_begin_death(t)
	var tw := create_tween()
	tw.tween_interval(t)
	tw.tween_callback(_break_up)


func end_pose(won: bool) -> void:
	super.end_pose(won)
	var f := death_face()
	if f:
		f.mood = 1.0 if won else -1.0


## Seconds between the knock-out and the break-up. Override per toy.
func death_time() -> float:
	return 1.25


## The toy's face (dizzy eyes while dying). Override.
func death_face() -> Face:
	return null


## Corpse + limbs for the death throes. Override and extend the default:
## box/center (corpse body), mass, bounce, lin/ang (initial velocity, world), limbs
## ([pivot, axis, limit, length, freq, zeta, bend]...), drops ([pivot, extra velocity]...).
func _death_rig() -> Dictionary:
	var box := Vector3(2, 2, 2)
	var center := Vector3(0, 1, 0)
	var capsule := false
	for c in get_children():
		if c is CollisionShape3D:
			var sh := (c as CollisionShape3D).shape
			center = (c as CollisionShape3D).position
			if sh is BoxShape3D:
				box = (sh as BoxShape3D).size
			elif sh is CapsuleShape3D:
				var cap := sh as CapsuleShape3D
				box = Vector3(cap.radius * 1.8, cap.height * 0.96, cap.radius * 1.8)
				capsule = absf((c as CollisionShape3D).rotation.x) < 0.1 # upright body (not the plane)
			break
	# knocked away from the blow, toppling over
	var away := Vector3.ZERO
	if hit_impulse.length_squared() > 0.01:
		away = hit_impulse
	elif hit_dir != Vector3.ZERO:
		away = -(global_basis * hit_dir)
	away.y = 0.0
	if away.length_squared() < 0.0001:
		away = global_basis * Vector3(randf_range(-1, 1), 0, randf_range(-0.3, 1.0))
	var push := clampf(hit_impulse.length() * 0.25, 2.5, 8.0)
	away = away.normalized()
	var lin := Vector3(velocity.x, maxf(velocity.y, 0.0), velocity.z) * 0.7 + away * push + Vector3.UP * 3.0
	var ang := Vector3.UP.cross(away) * 2.2 + Vector3(0, randf_range(-1.5, 1.5), 0)
	return {"box": box, "center": center, "mass": maxf(body_mass, 0.05), "bounce": 0.25, "capsule": capsule,
		"lin": lin, "ang": ang, "limbs": [], "drops": [], "late": false}


func _begin_death(t: float) -> void:
	_death = _death_rig()
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_death_life = t + 1.5
	if not _death.late:
		start_corpse(_death.lin, _death.ang)
	_limp = Limp.new().setup(model)
	for l: Array in _death.limbs:
		_limp.add(l[0], l[1], l[2], l[3], l[4] if l.size() > 4 else 2.6, l[5] if l.size() > 5 else 0.32, l[6] if l.size() > 6 else 0.0)
	for d: Array in _death.drops:
		drop_part(d[0], d[1])
	var at := global_position + Vector3.UP * eject_height * 0.5
	Particles.sparks(at, Vector3.UP, 18, 9.0)
	Particles.smoke(at, maxf(anim_size * 0.25, 0.8), 8, 1.6, 0.35)
	var sm := Particles.smoke_trail(self, Vector3.UP * eject_height * 0.5, 1.0, 0.3)
	if sm:
		sm.emitting = true
	Sfx.play_at("crash", at, 0.0, 0.1, 90.0, false)
	squash_kick(-7.0)
	_death_begin()


var _death_life := 2.0


## The body becomes a tumbling Corpse now (wind-up toys stand and run down first, then call this).
func start_corpse(lin: Vector3, ang: Vector3) -> void:
	if _corpse or _death.is_empty() or not is_inside_tree():
		return
	_corpse = Corpse.spawn(self, _death.box, _death.center, lin, ang, _death.mass, _death.bounce, _death_life, _death.capsule)


## Per-toy extras when the death throes start (sounds, popping a part off). Override.
func _death_begin() -> void:
	pass


## Per-toy death throes, every pose (before the limbs flop). t = seconds since the knock-out.
func _death_pose(_dt: float, _t: float) -> void:
	pass


## Breaks `pivot` (and what hangs under it) off the toy as a physical piece flying with `vel`.
func drop_part(pivot: Node3D, vel: Vector3) -> void:
	if pivot == null or rig == null:
		return
	var v0 := velocity * 0.5 + vel
	rig.detach(pivot, func(mi: MeshInstance3D) -> void:
		Debris.mesh_piece(mi, v0 + Vector3(randf_range(-1, 1), randf_range(0, 1), randf_range(-1, 1)), false, 6.0))


func _dead_follow() -> void:
	if _corpse and not _corpse.asleep and _corpse.valid():
		global_transform = _corpse.pawn_xf()


func _pose_dead(dt: float) -> void:
	if dying_t < 0.0 or _limp == null:
		return # (dedicated server / no effects: no death throes, just the break-up timer)
	dying_t += dt
	var near := anim_lod == AnimLod.NEAR
	var floor_y := global_position.y
	if _corpse:
		_corpse.tick(dt)
		floor_y = _corpse.floor_y
		if _corpse.impact > 2.5:
			if _limp:
				_limp.kick(clampf(_corpse.impact * 0.6, 0.0, 9.0))
			squash_kick(-clampf(_corpse.impact * 0.5, 0.0, 6.0))
			if near and _corpse.impact > 5.0:
				Sfx.play_at("crash", global_position, -6.0, 0.15, 60.0, false)
	_death_pose(dt, dying_t)
	if _limp:
		_limp.update(global_transform, dt, floor_y, _corpse != null and _corpse.asleep)
	var f := death_face()
	if f and near:
		f.awake = true
		f.dazed = 1.0
		f.focus = 0.0
		f.update(dt)


## The end of the death throes: fireball, the toy bursts into its charred parts, a burning wreck spot.
func _break_up() -> void:
	if not is_inside_tree() or _broken:
		return
	_broken = true
	var pos := global_position
	if _corpse and _corpse.valid():
		pos = _corpse.pawn_xf().origin
	var headless := DisplayServer.get_name() == "headless"
	if not headless:
		Fx.explosion(pos + Vector3.UP * 1.0, 7.2, false)
		Sfx.explosion(pos, 7.2, "explo_wreck", 0.0, false)
		Sfx.play_at("toy_wreck", pos, 0.0, 0.08, 120.0, false)
	# the toy breaks into its real parts: physical, charred, tumbling debris
	var blast_center := pos + Vector3.UP * 0.5
	var base_v: Vector3 = _corpse.body.linear_velocity * 0.5 if _corpse and _corpse.valid() else velocity * 0.6
	var throw_piece := func(mi: MeshInstance3D) -> void:
		var center := mi.global_transform * mi.mesh.get_aabb().get_center()
		var away := (center - blast_center).normalized()
		var vel := base_v + (away + Vector3.UP * 1.2).normalized() * randf_range(6.0, 13.0)
		Debris.mesh_piece(mi, vel, true, 9.0)
	if rig:
		rig.spawn_pieces(throw_piece)
	for mi in _mesh_parts(model):
		if rig and mi.get_parent() == rig.skeleton:
			continue
		throw_piece.call(mi)
	model.visible = false
	if _corpse:
		_corpse.free_body()
	# a smoking, burning wreck spot for a few seconds
	var root := Game.match_node.fx_root if Game.match_node else null
	if root and not headless:
		var spot := Node3D.new()
		root.add_child(spot)
		spot.global_position = pos
		var sm := Particles.smoke_trail(spot, Vector3.UP * 0.5, 1.6, 0.18)
		var fi := Particles.fire(spot, Vector3.UP * 0.3, 1.0)
		var tw := spot.create_tween()
		tw.tween_interval(5.0)
		tw.tween_callback(func() -> void:
			if sm: sm.emitting = false
			if fi: fi.emitting = false)
		tw.tween_interval(2.5)
		tw.tween_callback(spot.queue_free)
	var t2 := create_tween()
	t2.tween_interval(0.5)
	t2.tween_callback(queue_free)


static func _mesh_parts(n: Node) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for c in n.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).mesh and (c as MeshInstance3D).is_visible_in_tree():
			out.append(c)
		out.append_array(_mesh_parts(c))
	return out


# --- damage smoke & fire --------------------------------------------------------------

var _dmg_smoke: GPUParticles3D
var _dmg_fire: GPUParticles3D
var _dmg_check := 0.0


func _update_damage_fx(delta: float) -> void:
	_dmg_check -= delta
	if _dmg_check > 0.0:
		return
	_dmg_check = 0.3
	var r := health_ratio()
	var want_smoke := alive and r < 0.5
	var want_fire := alive and r < 0.25
	if want_smoke and _dmg_smoke == null:
		_dmg_smoke = Particles.smoke_trail(self, Vector3.UP * eject_height * 0.55, 0.9, 0.3)
	if _dmg_smoke:
		_dmg_smoke.emitting = want_smoke
	if want_fire and _dmg_fire == null:
		_dmg_fire = Particles.fire(self, Vector3.UP * eject_height * 0.45, 0.7)
	if _dmg_fire:
		_dmg_fire.emitting = want_fire

func ammo_text() -> String:
	return ""

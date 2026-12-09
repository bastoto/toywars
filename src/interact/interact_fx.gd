class_name InteractFx
extends RefCounted
## Sounds and particles of the household objects. Everything here is local and cosmetic: each peer
## calls it from the replicated state change (Interactable.apply_state), so nothing is sent twice.
## Particles reuse the shared soft billboard and process-material cache of Particles (no new shader).

## One-shot positional sound (local only: every peer plays it from the state change).
static func sound(name: String, pos: Vector3, vol_db := 0.0, jitter := -1.0) -> void:
	Sfx.play_at(name, pos, vol_db, jitter, -1.0, false)


## Looping positional sound attached to a part (water, hum, TV). Returns the player (caller frees it).
static func loop(parent: Node3D, name: String, vol_db := 0.0, unit := 8.0, max_dist := 90.0) -> AudioStreamPlayer3D:
	if DisplayServer.get_name() == "headless":
		return null
	var list := Sfx.streams_for(name)
	if list.is_empty():
		return null
	var st: AudioStream = list[0]
	if st is AudioStreamOggVorbis:
		(st as AudioStreamOggVorbis).loop = true
	elif st is AudioStreamWAV:
		(st as AudioStreamWAV).loop_mode = AudioStreamWAV.LOOP_FORWARD
	var p := AudioStreamPlayer3D.new()
	p.stream = st
	p.volume_db = vol_db + Sfx.volume_db
	p.unit_size = unit
	p.max_distance = max_dist
	p.attenuation_filter_cutoff_hz = 5000.0
	p.attenuation_filter_db = -14.0
	p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	p.area_mask = Ambience.ZONE_LAYER
	parent.add_child(p)
	p.play(randf() * maxf(st.get_length() - 0.1, 0.0))
	return p


static func stop_loop(p: AudioStreamPlayer3D, fade := 0.25) -> void:
	if p == null or not is_instance_valid(p):
		return
	if fade <= 0.0 or not p.is_inside_tree():
		p.queue_free()
		return
	var t := p.create_tween()
	t.tween_property(p, "volume_db", p.volume_db - 30.0, fade)
	t.tween_callback(p.queue_free)


## Cold mist rolling out of the fridge and sinking to the floor (a couple of seconds).
static func mist(pos: Vector3, out_dir: Vector3, width: float) -> void:
	var pm := Particles._cached("ix_mist_%.1f" % width, func() -> ParticleProcessMaterial:
		var m := Particles._pm(Vector3(0, -0.15, 1), 25.0, Vector2(0.8, 1.8), Vector3(0, -1.2, 0), Vector2(4.5, 7.5))
		m.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		m.emission_box_extents = Vector3(width * 0.5, 6.0, 0.6)
		m.damping_min = 0.6
		m.damping_max = 1.2
		m.scale_curve = Particles._curve([Vector2(0, 0.4), Vector2(1, 1.6)])
		m.color_ramp = Particles._ramp([Color(0.8, 0.9, 1.0, 0.0), Color(0.84, 0.92, 1.0, 0.09), Color(0.86, 0.94, 1.0, 0.06), Color(0.9, 0.95, 1.0, 0.0)])
		return m)
	var amount := 18 if Settings.quality >= 1 else 7
	Particles.emit(pos, amount, 3.4, Particles._quad(false, false), pm, true, 0.15, Particles.basis_along(-out_dir))


## Water droplets splashing up where a stream lands (continuous; caller frees the returned node).
static func splash(parent: Node3D, local_pos: Vector3) -> GPUParticles3D:
	if DisplayServer.get_name() == "headless" or parent == null:
		return null
	var pm := _splash_pm()
	var p := GPUParticles3D.new()
	p.amount = 14 if Settings.quality >= 1 else 6
	p.lifetime = 0.5
	p.process_material = pm
	p.draw_pass_1 = Particles._quad(false, false)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-4, -2, -4), Vector3(8, 6, 8))
	p.local_coords = false
	p.position = local_pos
	parent.add_child(p)
	p.emitting = true
	return p


static func _splash_pm() -> ParticleProcessMaterial:
	return Particles._cached("ix_splash", func() -> ParticleProcessMaterial:
		var m := Particles._pm(Vector3.UP, 60.0, Vector2(3.0, 6.0), Vector3(0, -26, 0), Vector2(0.45, 0.8))
		m.color_ramp = Particles._ramp([Color(0.75, 0.9, 1.0, 0.85), Color(0.7, 0.88, 1.0, 0.6), Color(0.7, 0.88, 1.0, 0.0)])
		return m)


## A one-shot burst of water droplets (a flush, a splash).
static func splash_burst(pos: Vector3, amount := 18) -> void:
	var pm := _splash_pm()
	Particles.emit(pos, amount if Settings.quality >= 1 else amount / 2, 0.7, Particles._quad(false, false), pm, true, 0.9)


static func dust(pos: Vector3, color := Color(0.82, 0.76, 0.66), amount := 10, size := 0.9) -> void:
	Particles.dust(pos, size, color, amount)


## A little steam / smoke puff (toast pop, kettle).
static func puff(pos: Vector3, size := 0.8, dark := 0.15, amount := 6) -> void:
	Particles.smoke(pos, size, amount, 1.6, dark)


static func sparkle(pos: Vector3, color := Color(1.0, 0.85, 0.35)) -> void:
	Fx.burst(pos, color, 0.6, false)

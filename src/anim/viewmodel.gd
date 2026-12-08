class_name Viewmodel
extends Node3D
## First-person rifle + hands for a local trooper, drawn only on its own camera (render layer).
## Built at a reduced scale close to the eye so it never pokes through walls; looks identical.
## Motion layers (all subtle, no camera roll -> no motion sickness):
##   stride bob (figure-8 from the gait phase), look sway (the rifle lags behind fast turns),
##   recoil (kick back + muzzle climb, from the trooper's recoil spring), landing dip,
##   low ready / port arms when sprinting, reload (tilt + left hand to the magazine),
##   grenade throw (rifle dips away, left hand throws).

const SCALE := 0.24

var _gun: Node3D
var _mag: Node3D
var _left: Node3D
var _nade: Node3D
var _mat: StandardMaterial3D
var _sway := Spring3.new(3.2, 0.6)
var _bob_w := 0.0
var _last_yaw := 0.0
var _last_pitch := 0.0
var _have_last := false


func build(color: Color, layer: int) -> void:
	scale = Vector3.ONE * SCALE
	position = Vector3.ZERO
	_mat = Mats.plastic(color, 0.48, true)
	Mats.soft_plastic(_mat, color)
	_mat.clearcoat = 0.15
	var m := _mat
	_gun = Node3D.new()
	add_child(_gun)
	# rifle (same proportions as the third-person model, butt at the pivot, barrel along -Z)
	MeshGen.rbox(Vector3(0.06, 0.13, 0.24), 0.025, m, Vector3(0, -0.03, -0.1), _gun)
	MeshGen.rbox(Vector3(0.07, 0.11, 0.42), 0.025, m, Vector3(0, 0.0, -0.4), _gun)
	MeshGen.rbox(Vector3(0.05, 0.12, 0.06), 0.018, m, Vector3(0, -0.1, -0.27), _gun).rotation.x = 0.3
	MeshGen.rbox(Vector3(0.08, 0.09, 0.28), 0.03, m, Vector3(0, 0.0, -0.72), _gun)
	MeshGen.rbox(Vector3(0.03, 0.05, 0.12), 0.01, m, Vector3(0, 0.08, -0.36), _gun)
	var barrel := MeshGen.cylinder(0.022, 0.32, m, Vector3(0, 0.012, -1.0), _gun, -1.0, 8)
	barrel.rotation.x = PI * 0.5
	MeshGen.rbox(Vector3(0.018, 0.06, 0.02), 0.006, m, Vector3(0, 0.06, -1.04), _gun)
	_mag = Node3D.new()
	_mag.position = Vector3(0, -0.055, -0.43)
	_gun.add_child(_mag)
	MeshGen.rbox(Vector3(0.05, 0.16, 0.07), 0.018, m, Vector3(0, -0.08, -0.01), _mag).rotation.x = -0.18
	# right hand on the grip + forearm reaching back out of view
	MeshGen.sphere(0.068, m, Vector3(0.0, -0.13, -0.27), _gun, 12).scale = Vector3(0.9, 1.05, 1.0)
	var rf := MeshGen.capsule(0.064, 0.5, m, Vector3(0.07, -0.2, -0.05), _gun)
	rf.rotation = Vector3(-1.15, 0.0, 0.35)
	MeshGen.cylinder(0.075, 0.06, m, Vector3(0.04, -0.17, -0.17), _gun, -1.0, 10).rotation = Vector3(-1.15, 0.0, 0.35)
	# left hand + forearm under the handguard (its own pivot: it reloads and throws)
	_left = Node3D.new()
	_left.position = Vector3(0.0, -0.075, -0.62)
	add_child(_left)
	MeshGen.sphere(0.068, m, Vector3.ZERO, _left, 12).scale = Vector3(1.0, 0.85, 1.05)
	var lf := MeshGen.capsule(0.064, 0.55, m, Vector3(-0.12, -0.1, 0.2), _left)
	lf.rotation = Vector3(-1.0, 0.0, -0.55)
	MeshGen.cylinder(0.075, 0.06, m, Vector3(-0.05, -0.04, 0.07), _left, -1.0, 10).rotation = Vector3(-1.0, 0.0, -0.55)
	_nade = Node3D.new()
	_nade.position = Vector3(0, 0.02, -0.06)
	_left.add_child(_nade)
	MeshGen.sphere(0.075, Mats.plastic(Color(0.25, 0.35, 0.2)), Vector3.ZERO, _nade, 10).scale = Vector3(1, 1.25, 1)
	_nade.visible = false
	_set_layer(self, layer)


func _set_layer(n: Node, layer: int) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).layers = layer
		(n as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in n.get_children():
		_set_layer(c, layer)


func set_color(c: Color) -> void:
	if _mat:
		_mat.albedo_color = c


## Called every frame by the camera rig. st = Trooper.anim_state().
func update_pose(st: Dictionary, yaw: float, pitch: float, dt: float) -> void:
	if dt <= 0.0:
		return
	if not _have_last:
		_last_yaw = yaw
		_last_pitch = pitch
		_have_last = true
	var dyaw := wrapf(yaw - _last_yaw, -PI, PI) / dt
	var dpitch := (pitch - _last_pitch) / dt
	_last_yaw = yaw
	_last_pitch = pitch
	var aim: float = st.aim
	var sprint: float = st.sprint
	var moving: float = st.moving
	var run: float = st.run
	var phase: float = st.phase
	var kick: Vector3 = st.kick
	var reload: float = st.reload
	var thr: float = st.throw
	var crouch: float = clampf(st.crouch, 0.0, 1.0)
	# look sway: the rifle lags behind turns (angles), clamped small
	var sw := _sway.step(Vector3(clampf(-dpitch * 0.012, -0.06, 0.06), clampf(-dyaw * 0.012, -0.08, 0.08), 0.0), dt)
	# stride bob: figure-8 (side once per stride, down twice)
	_bob_w = AnimMath.damp(_bob_w, moving * (0.0 if st.airborne else 1.0), 0.08, dt)
	var amp := lerpf(0.035, 0.06, run) * _bob_w
	var ph := TAU * phase
	var bob := Vector3(sin(ph) * amp, -absf(cos(ph)) * amp * 0.9, 0.0)
	# base: rifle shouldered low on the right, barrel converging on the crosshair; a calm low ready
	# when not shooting, canted across the chest when sprinting (all in camera space, real units)
	var pos := Vector3(0.2, -0.21, 0.0).lerp(Vector3(0.21, -0.25, 0.03), 1.0 - aim)
	var rot := Vector3(0.02, 0.065, 0.0).lerp(Vector3(-0.1, 0.12, 0.12), 1.0 - aim)
	pos = pos.lerp(Vector3(0.17, -0.3, 0.02), sprint)
	rot = rot.lerp(Vector3(0.22, 0.45, 0.45), sprint)
	pos.y -= crouch * 0.02
	pos += bob * (1.0 + sprint * 0.6)
	pos.y += float(st.land) * 0.05
	# recoil: back + muzzle climb
	pos.z += kick.z * 0.9
	rot.x += kick.x * 0.6
	# reload: tilt the rifle toward the eye, left hand to the magazine and back
	var rk := 0.0
	if reload > 0.0:
		rk = AnimMath.band(reload, 0.0, 0.2) * (1.0 - AnimMath.band(reload, 1.3, 1.5))
		rot += Vector3(0.1, 0.25, -0.5) * rk
		pos += Vector3(-0.05, 0.02, 0.0) * rk
	var mag_out := 0.0
	if reload > 0.0:
		mag_out = AnimMath.band(reload, 0.35, 0.55) * (1.0 - AnimMath.band(reload, 1.05, 1.25))
	_mag.position = Vector3(0, -0.055 - mag_out * 0.35, -0.43)
	_mag.visible = not (reload > 0.62 and reload < 0.85)
	# throw: the rifle dips a little, the left hand winds up low-left and throws past the crosshair
	var t := thr / 0.55
	if t < 1.0:
		var tw := AnimMath.band(t, 0.0, 0.12) * (1.0 - AnimMath.band(t, 0.7, 1.0))
		pos += Vector3(0.04, -0.08, 0.05) * tw
		rot += Vector3(-0.25, -0.1, 0.0) * tw
	var gun_xf := Transform3D(Basis.from_euler(rot + sw), pos)
	_gun.transform = gun_xf
	var lhand := gun_xf * Vector3(0.0, -0.075, -0.62)
	if reload > 0.0:
		var at_mag := gun_xf * Vector3(0.0, -0.2 - mag_out * 0.35, -0.44)
		var w := AnimMath.band(reload, 0.05, 0.3) * (1.0 - AnimMath.band(reload, 1.3, 1.48))
		var away := AnimMath.band(reload, 0.6, 0.75) * (1.0 - AnimMath.band(reload, 0.85, 1.0))
		lhand = lhand.lerp(at_mag, w) + Vector3(-0.05, -0.3, 0.1) * away
	if t < 1.0:
		var wind := Vector3(-0.24, -0.2, -0.22)
		var rel := Vector3(-0.06, 0.0, -0.55)
		var h := lhand.lerp(wind, AnimMath.smooth01(t / 0.25))
		if t >= 0.25:
			h = wind.lerp(rel, AnimMath.smooth01((t - 0.25) / 0.15))
		if t >= 0.4:
			h = rel.lerp(lhand, AnimMath.smooth01((t - 0.4) / 0.6))
		lhand = h
	_nade.visible = t < 0.3
	_left.position = lhand
	_left.basis = gun_xf.basis

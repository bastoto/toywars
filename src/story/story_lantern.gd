class_name StoryLantern
extends Node3D
## Lumen: Grandpa Jules's wind-up moon lantern (the antagonist), ~9 units tall: a round brass base with
## the winding key at the back, a crescent moon on a stem, a pierced dome with star windows, and its
## light: cold blue (draining), warm amber (healed) or off. Placed by the story ({do: "lantern"}).

var glow := "cold"
var _moon_mat: StandardMaterial3D
var _light: OmniLight3D
var _key: Node3D
var _t := 0.0


static func place(d: StoryDirector, marker: String, g: String) -> StoryLantern:
	var l := d.m.world_root.get_node_or_null("Lumen") as StoryLantern
	if g == "remove":
		if l:
			l.queue_free()
		return null
	if l == null:
		l = StoryLantern.new()
		l.name = "Lumen"
		d.m.world_root.add_child(l)
	if marker != "":
		var xf: Transform3D = d.house().call("marker", marker)
		l.global_transform = xf
	l.set_glow(g)
	return l


func _ready() -> void:
	var brass := Mats.toy(Color(0.86, 0.66, 0.32), 0.25, "metal")
	var dark := Mats.toy(Color(0.35, 0.24, 0.14), 0.4, "metal")
	MeshGen.inst(MeshGen.lathe(PackedVector2Array([Vector2(0, 0), Vector2(3.0, 0), Vector2(3.2, 0.5), Vector2(2.8, 1.2), Vector2(1.0, 1.6), Vector2(0, 1.7)]), 32, "lumen_base"), brass, Vector3.ZERO, self)
	MeshGen.cylinder(0.25, 3.0, dark, Vector3(0, 3.0, 0), self, -1.0, 8)
	_moon_mat = StandardMaterial3D.new()
	_moon_mat.emission_enabled = true
	_moon_mat.albedo_color = Color(0.95, 0.85, 0.55)
	var moon := PackedVector2Array()
	for k in 25:
		var a := PI * 0.5 + PI * k / 24.0
		moon.append(Vector2(cos(a), sin(a)) * 1.9)
	for k in 25:
		var a := PI * 1.5 - PI * k / 24.0
		moon.append(Vector2(cos(a) * 1.1 - 0.7, sin(a) * 1.55))
	var mm := MeshGen.inst(MeshGen.extrude(moon, 0.6, 0.15, "lumen_moon"), _moon_mat, Vector3(0.3, 5.6, -0.3), self)
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the pierced dome: ribs and a crown, star windows glowing with the moon's light
	for i in 8:
		var a := TAU * i / 8.0
		var rib := MeshGen.cylinder(0.12, 6.2, brass, Vector3(cos(a) * 2.5, 5.2, sin(a) * 2.5), self, -1.0, 6)
		rib.rotation = Vector3(sin(a) * -0.12, 0, cos(a) * 0.12)
	MeshGen.torus(2.3, 2.7, brass, Vector3(0, 2.1, 0), self)
	MeshGen.torus(1.6, 2.0, brass, Vector3(0, 8.2, 0), self)
	MeshGen.inst(MeshGen.lathe(PackedVector2Array([Vector2(0, 0), Vector2(1.9, 0), Vector2(1.2, 0.9), Vector2(0.3, 1.4), Vector2(0, 1.5)]), 24, "lumen_crown"), brass, Vector3(0, 8.3, 0), self)
	MeshGen.torus(0.35, 0.55, brass, Vector3(0, 10.0, 0), self).rotation.x = PI * 0.5
	for i in 6:
		var a := TAU * i / 6.0 + 0.3
		var st := MeshGen.inst(MeshGen.extrude(MeshGen.star_poly(5, 0.45, 0.2), 0.1, 0.03, "lumen_star"), _moon_mat, Vector3(cos(a) * 2.55, 4.0 + (i % 2) * 2.4, sin(a) * 2.55), self)
		st.rotation.y = -a + PI * 0.5
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# winding key at the back
	_key = Node3D.new()
	_key.position = Vector3(0, 0.9, -3.3)
	add_child(_key)
	MeshGen.cylinder(0.15, 1.2, brass, Vector3(0, 0, -0.5), _key, -1.0, 8).rotation.x = PI * 0.5
	for s in [-1.0, 1.0]:
		var w := MeshGen.inst(MeshGen.extrude(PackedVector2Array([Vector2(0, -0.3), Vector2(0.9, -0.5), Vector2(1.0, 0.5), Vector2(0, 0.3)]), 0.15, 0.05, "lumen_key_wing"), brass, Vector3(0, 0, -1.1), _key)
		w.scale = Vector3(s, 1, 1)
	var body := StaticBody3D.new()   # solid: you stand next to it, not inside it
	body.collision_layer = Layers.WORLD
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 3.0
	cyl.height = 10.0
	cs.shape = cyl
	cs.position = Vector3(0, 5.0, 0)
	body.add_child(cs)
	add_child(body)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 5.6, 0)
	_light.omni_range = 60.0
	_light.omni_attenuation = 0.6
	_light.shadow_enabled = false
	add_child(_light)
	set_glow(glow)


func set_glow(g: String) -> void:
	glow = g
	if _moon_mat == null:
		return
	var c := Color(0.45, 0.68, 1.0) if g == "cold" else Color(1.0, 0.74, 0.4)
	_moon_mat.emission = c
	_moon_mat.emission_energy_multiplier = 0.0 if g == "off" else 2.2
	_light.light_color = c
	_light.visible = g != "off"
	_light.light_energy = 3.0


func _process(delta: float) -> void:
	_t += delta
	if _key and glow != "off":
		_key.rotation.z += delta * (0.6 if glow == "warm" else 0.2)
	if _light and glow == "cold":
		_light.light_energy = 2.6 + sin(_t * 1.7) * 0.6

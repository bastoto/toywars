class_name StoryMood
extends RefCounted
## Story lighting beats on top of the room's mood: "cold" (Lumen's blue light floods in: the sun dims,
## a cold fill rises), "normal" (back). Cheap: one shadowless omni, tweened energies.


static func apply(m: Match, mood: String, time := 1.5) -> void:
	var sun := m.world_root.find_child("Sun", true, false) as DirectionalLight3D
	var cold := m.world_root.get_node_or_null("StoryCold") as OmniLight3D
	if sun and not sun.has_meta("story_e"):
		sun.set_meta("story_e", sun.light_energy)
	match mood:
		"cold":
			if cold == null:
				cold = OmniLight3D.new()
				cold.name = "StoryCold"
				var size: Vector3 = m.info.get("size", Vector3(144, 92, 112))
				cold.position = Vector3(0, size.y * 0.6, 0)
				cold.omni_range = maxf(size.x, size.z) * 1.1
				cold.omni_attenuation = 0.4
				cold.light_color = Color(0.45, 0.65, 1.0)
				cold.light_energy = 0.0
				cold.shadow_enabled = false
				m.world_root.add_child(cold)
			var tw := m.create_tween().set_parallel(true)
			tw.tween_property(cold, "light_energy", 2.2, time)
			if sun:
				tw.tween_property(sun, "light_energy", float(sun.get_meta("story_e")) * 0.35, time)
		_:
			var tw2 := m.create_tween().set_parallel(true)
			if cold:
				tw2.tween_property(cold, "light_energy", 0.0, time)
			if sun:
				tw2.tween_property(sun, "light_energy", float(sun.get_meta("story_e")), time)

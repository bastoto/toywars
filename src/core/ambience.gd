class_name Ambience
extends Node3D
## Room ambience for a match: a quiet room-tone bed, positional emitters (birds or crickets at the
## window, clocks, fridge hum, TV murmur, fire crackle, dripping taps, pipes) and a per-room reverb.
## Chosen from the room theme and time of day (Lighting.current); emitters sit on matching props
## (found by type name, like Lighting.practicals) or on room.sounds = [{type, pos}], else on defaults.
## Plays on the "Ambience" bus (own volume slider); 3D sounds in the room (SFX too) get the room reverb
## through an Area3D on ZONE_LAYER. Sounds: tools/sfx/make_ambience.py -> assets/audio/ambience/.
## All players are persistent children (no spawning); one-shots re-arm a Timer.

const ZONE_LAYER := 1 << 19          ## physics layer of the room's reverb zone (3D players scan it)
const DIR := "res://assets/audio/ambience/"
const BUS := "Ambience"
const VERB_BUS := "RoomVerb"

## Emitter kinds -> sound, volume (dB), unit size (how far it carries), one-shot interval [min, max] s.
const KINDS := {
	"birds_busy": {"snd": "birds_busy", "db": -9.0, "unit": 40.0},
	"birds_calm": {"snd": "birds_calm", "db": -11.0, "unit": 36.0},
	"crickets": {"snd": "crickets", "db": -12.0, "unit": 36.0},
	"traffic": {"snd": "traffic", "db": -20.0, "unit": 60.0},
	"clock": {"snd": "clock_small", "db": -14.0, "unit": 14.0},
	"clock_big": {"snd": "clock_big", "db": -9.0, "unit": 30.0},
	"fridge": {"snd": "fridge", "db": -17.0, "unit": 18.0},
	"tv": {"snd": "tv_murmur", "db": -12.0, "unit": 26.0},
	"fire": {"snd": "fire", "db": -9.0, "unit": 24.0},
	"fan": {"snd": "bath_fan", "db": -20.0, "unit": 30.0},
	"drip": {"snd": "drip", "db": -12.0, "unit": 14.0, "every": [1.2, 4.5]},
	"pipes": {"snd": "pipe", "db": -15.0, "unit": 28.0, "every": [9.0, 22.0]},
}

## Per theme: the bed and the emitters (anchor names resolved by _anchor). Times of day pick the window sound.
const THEME_SETS := {
	"bedroom": {"bed": "room_tone", "bed_db": -26.0, "emit": [["clock", "clock"]]},
	"kitchen": {"bed": "room_tone", "bed_db": -25.0, "emit": [["fridge", "fridge"], ["drip", "sink"], ["clock", "clock"]]},
	"bathroom": {"bed": "room_tone", "bed_db": -27.0, "emit": [["drip", "tap"], ["drip", "bath"], ["pipes", "wall"], ["fan", "ceiling"]]},
	"living_room": {"bed": "room_tone", "bed_db": -26.0, "emit": [["tv", "tv"], ["fire", "fire"], ["clock_big", "clock"]]},
	"hallway": {"bed": "room_tone", "bed_db": -28.0, "emit": [["pipes", "wall"], ["clock", "clock"]]},   # apartment hub (house lane)
}
const WINDOW_SETS := {
	"day_morning": [["birds_busy", "window"]],
	"day": [["birds_calm", "window"], ["traffic", "window"]],
	"evening": [["birds_calm", "window"], ["traffic", "window"]],
	"night": [["crickets", "window"]],
}
## Prop type keywords -> anchor names (first match wins).
const PROP_ANCHORS := [["fridge", "fridge"], ["refrigerator", "fridge"], ["sink", "sink"], ["tap", "tap"],
	["faucet", "tap"], ["bath", "bath"], ["tub", "bath"], ["shower", "bath"], ["television", "tv"], ["tv", "tv"],
	["fireplace", "fire"], ["hearth", "fire"], ["grandfather", "clock"], ["clock", "clock"], ["toilet", "wall"]]

var room := {}
var size := Vector3(144, 92, 112)
var mood := {}
var _anchors := {}
var emitters: Array[Dictionary] = []   ## {kind, pos} (logged by the light scenario)


## Adds the ambience of a built map under `parent` (match only: MapBuilder.build calls this).
static func build(map: Dictionary, room_size: Vector3, parent: Node3D) -> Ambience:
	ensure_buses()
	var a := Ambience.new()
	a.name = "Ambience"
	a.room = map.get("room", {})
	a.size = room_size
	a.mood = Lighting.current if not Lighting.current.is_empty() else Lighting.mood_of(a.room)
	a._find_anchors(map, parent)
	parent.add_child(a)
	return a


## Ambience bus (own volume, Settings.ambience_volume) and the room reverb bus. Created once at startup.
static func ensure_buses() -> void:
	if AudioServer.get_bus_index(BUS) < 0:
		AudioServer.add_bus()
		var i := AudioServer.bus_count - 1
		AudioServer.set_bus_name(i, BUS)
		AudioServer.set_bus_send(i, "Master")
	if AudioServer.get_bus_index(VERB_BUS) < 0:
		AudioServer.add_bus()
		var j := AudioServer.bus_count - 1
		AudioServer.set_bus_name(j, VERB_BUS)
		AudioServer.set_bus_send(j, "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master")
		var rv := AudioEffectReverb.new()
		rv.dry = 0.0
		rv.wet = 1.0
		rv.predelay_msec = 20.0
		rv.hipass = 0.15
		AudioServer.add_bus_effect(j, rv)


func _ready() -> void:
	var theme: String = mood.get("theme", "bedroom")
	var ts: Dictionary = THEME_SETS.get(theme, THEME_SETS["bedroom"])
	_reverb(mood.get("reverb", [0.3, 0.7, 0.1]))
	# bed: non-positional room tone (quieter at night)
	var bed := AudioStreamPlayer.new()
	bed.name = "Bed"
	bed.stream = _loop(str(ts.bed))
	bed.bus = BUS
	bed.volume_db = float(ts.bed_db) - (3.0 if mood.get("tod") == "night" else 0.0)
	add_child(bed)
	if bed.stream:
		bed.play(randf() * bed.stream.get_length())
	var list: Array = (ts.emit as Array).duplicate()
	if MapBuilder.has_window(room):   # (the apartment hallway has none)
		list.append_array(WINDOW_SETS.get(str(mood.get("audio", "day")), WINDOW_SETS["day"]))
	for e in room.get("sounds", []):
		list.append([str(e.get("type", "")), MapBuilder.v3(e.get("pos"))])
	for e in list:
		var kind: String = e[0]
		if not KINDS.has(kind):
			continue
		var at: Variant = e[1]
		var pos: Vector3 = at if at is Vector3 else _anchor(str(at))
		_emitter(kind, pos)
	print("[ambience] %s / %s: %s" % [theme, mood.get("tod", "?"), ", ".join(emitters.map(func(x: Dictionary) -> String: return x.kind))])


func _loop(snd: String) -> AudioStream:
	var p := DIR + snd + ".ogg"
	if not ResourceLoader.exists(p):
		return null
	var s: AudioStream = load(p)
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = true
	return s


func _emitter(kind: String, pos: Vector3) -> void:
	var k: Dictionary = KINDS[kind]
	var p := AudioStreamPlayer3D.new()
	p.name = "Amb_" + kind
	p.bus = BUS
	p.volume_db = float(k.db) + (2.0 if mood.get("tod") == "night" and kind.begins_with("clock") else 0.0)
	p.unit_size = float(k.unit)
	p.max_db = 0.0
	p.area_mask = ZONE_LAYER
	p.attenuation_filter_cutoff_hz = 9000.0
	p.position = pos
	if k.has("every"):
		var r := AudioStreamRandomizer.new()
		for i in range(1, 9):
			var path := DIR + "%s_%d.ogg" % [k.snd, i]
			if ResourceLoader.exists(path):
				r.add_stream(-1, load(path))
		if r.streams_count == 0:
			p.free()
			return
		r.random_pitch = 1.08
		p.stream = r
		add_child(p)
		var tm := Timer.new()
		tm.one_shot = true
		tm.wait_time = randf_range(0.5, float(k.every[1]))
		var lo: float = k.every[0]
		var hi: float = k.every[1]
		tm.timeout.connect(func() -> void:
			p.play()
			tm.start(randf_range(lo, hi)))
		p.add_child(tm)
		tm.start()
	else:
		p.stream = _loop(str(k.snd))
		if p.stream == null:
			p.free()
			return
		add_child(p)
		p.play(randf() * p.stream.get_length())
	emitters.append({"kind": kind, "pos": pos})


## Room reverb: an Area3D over the room sends 3D sounds inside it to the reverb bus. [room_size, damping, amount]
func _reverb(rv: Array) -> void:
	var bi := AudioServer.get_bus_index(VERB_BUS)
	if bi >= 0 and AudioServer.get_bus_effect_count(bi) > 0:
		var fx := AudioServer.get_bus_effect(bi, 0) as AudioEffectReverb
		if fx:
			fx.room_size = float(rv[0])
			fx.damping = float(rv[1])
	var area := Area3D.new()
	area.name = "ReverbZone"
	area.collision_layer = ZONE_LAYER
	area.collision_mask = 0
	area.monitoring = false
	area.monitorable = true
	area.reverb_bus_enabled = true
	area.reverb_bus_name = VERB_BUS
	area.reverb_bus_amount = float(rv[2])
	area.reverb_bus_uniformity = 0.6
	area.position = Vector3(0, size.y * 0.5, 0)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	area.add_child(cs)
	add_child(area)


# --- where things are ------------------------------------------------------------------------------------

func _find_anchors(map: Dictionary, parent: Node3D) -> void:
	var props := parent.get_node_or_null("Props")
	if props == null:
		return
	for body in props.get_children():
		var t := str(body.get_meta("prop_type", body.name)).to_lower()
		for pa in PROP_ANCHORS:
			if t.contains(pa[0]) and not _anchors.has(pa[1]):
				var n := body as Node3D
				_anchors[pa[1]] = n.position + Vector3(0, 12.0, 0)
				break


func _anchor(name: String) -> Vector3:
	if _anchors.has(name):
		return _anchors[name]
	var hw := size.x * 0.5
	var hd := size.z * 0.5
	var wnd := MapBuilder.window_of(room)
	match name:
		"window":
			return Vector3(wnd.x, (wnd.sill + wnd.top) * 0.5, -hd - 8.0)
		"clock":
			# the bedroom's wall clock (MapBuilder._room); other rooms: room.clock or the south wall
			return MapBuilder.v3(room.get("clock"), Vector3(44, 83, hd - 1.0) if mood.get("theme") == "bedroom" else Vector3(-hw * 0.4, size.y * 0.55, hd - 2.0))
		"fridge":
			return Vector3(hw - 12.0, 30.0, -hd + 12.0)
		"sink", "tap":
			return Vector3(wnd.x, wnd.sill - 4.0, -hd + 8.0)
		"bath":
			return Vector3(-hw + 20.0, 10.0, hd - 20.0)
		"tv":
			return Vector3(hw - 6.0, 22.0, 0.0)
		"fire":
			return Vector3(-hw + 6.0, 10.0, 0.0)
		"wall":
			return Vector3(-hw + 1.0, 20.0, -hd * 0.3)
		"ceiling":
			return Vector3(0, size.y - 4.0, 0)
	return Vector3(0, size.y * 0.5, 0)

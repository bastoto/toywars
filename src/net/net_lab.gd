extends RefCounted
## Network test tooling, loaded only when a client joins (Net.join): simulated latency (--net_lag=ms one
## way, --net_jitter=ms: outgoing input and incoming snapshots / props / state / deaths are held back,
## order kept) and the input -> motion measurement the netclient test logs. Kept out of net.gd so an
## offline game never compiles or allocates any of it.

var lag_ms := 0.0
var jitter_ms := 0.0
var _out: Array = []          ## [release msec, Callable]
var _in: Array = []
var _last_out := 0
var _last_in := 0
var _motion_t0 := -1
var _motion_p0 := Vector3.ZERO
var _motion_prev := false
var motion_samples: Array[float] = []


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--net_lag="):
			lag_ms = float(a.get_slice("=", 1))
		elif a.begins_with("--net_jitter="):
			jitter_ms = float(a.get_slice("=", 1))


func lags() -> bool:
	return lag_ms > 0.0 or jitter_ms > 0.0


## Runs `c` now, or after the simulated latency (outgoing: out = true).
func lagged(c: Callable, out: bool) -> void:
	if not lags():
		c.call()
		return
	var t := Time.get_ticks_msec() + maxi(0, int(lag_ms + randf_range(-jitter_ms, jitter_ms)))
	if out:
		t = maxi(t, _last_out)
		_last_out = t
		_out.append([t, c])
	else:
		t = maxi(t, _last_in)
		_last_in = t
		_in.append([t, c])


func flush() -> void:
	if _out.is_empty() and _in.is_empty():
		return
	var now := Time.get_ticks_msec()
	for q: Array in [_out, _in]:
		while not q.is_empty() and int(q[0][0]) <= now:
			var c: Callable = q.pop_front()[1]
			c.call()


## When the stick starts moving, how long until our pawn does (logged; the netclient test averages them).
func measure_motion(pw: Node3D, moving: bool, predicted: bool) -> void:
	if moving and not _motion_prev:
		_motion_t0 = Time.get_ticks_msec()
		_motion_p0 = pw.global_position
	_motion_prev = moving
	if _motion_t0 >= 0 and Vector2(pw.global_position.x - _motion_p0.x, pw.global_position.z - _motion_p0.z).length() > 0.3:
		var ms := float(Time.get_ticks_msec() - _motion_t0)
		motion_samples.append(ms)
		print("[net] input -> motion %.0f ms (%s)" % [ms, "predicted" if predicted else "from snapshots"])
		_motion_t0 = -1

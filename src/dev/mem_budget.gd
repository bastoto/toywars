class_name MemBudget
extends RefCounted
## Memory / content budgets per quality profile, checked by the `budget` scenario:
##   powershell -File tools/shot.ps1 -Scenario budget            (High, 1 player, 10 bots, 40 s)
##   powershell -File tools/shot.ps1 -Scenario budget -Low       (Low / "Switch" profile, Mobile renderer)
##   ... -Extra "--players=4"                                     (4-player split-screen limits)
## Prints one "BUDGET <metric> value / limit PASS|FAIL" line per metric and "BUDGET RESULT: PASS|FAIL";
## the process exit code is 4 on FAIL. See docs/PERFORMANCE.md for where the numbers come from.
##
## ws    = peak process working set on Windows (includes ~480-540 MB of engine + GPU driver floor that
##         a console build doesn't have), mem = Godot static allocator, vid = all GPU allocations
##         (on Switch this is the same 4 GB pool as RAM), shaders = distinct shader variants in use
##         (each lit one costs ~35-45 MB of driver memory on High, ~10-15 MB on Low).

const BUDGETS := {
	# calibrated on main c997a29 content (graphics pass, skinned toys, 5 fighter toys): measured + ~10 %.
	# "shaders" = distinct draw-material shader variants in use (particle process shaders not counted).
	"high": {"ws": 1600.0, "mem": 200.0, "vid": 850.0, "tex_res": 48.0, "nodes": 3500, "objs": 10000, "draws": 2400,
		"shaders": 26, "max_tex_dim": 2048, "uncompressed_tex_mb": 4.0, "pipelines_late": 24, "orphans": 4},
	"high_split4": {"ws": 1750.0, "mem": 215.0, "vid": 1900.0, "tex_res": 48.0, "nodes": 3600, "objs": 10500, "draws": 7600,
		"shaders": 28, "max_tex_dim": 2048, "uncompressed_tex_mb": 4.0, "pipelines_late": 24, "orphans": 8},
	"high_split2": {"ws": 1650.0, "mem": 205.0, "vid": 1150.0, "tex_res": 48.0, "nodes": 3600, "objs": 10500, "draws": 4600,
		"shaders": 28, "max_tex_dim": 2048, "uncompressed_tex_mb": 4.0, "pipelines_late": 24, "orphans": 6},
	"low_split2": {"ws": 1025.0, "mem": 175.0, "vid": 290.0, "tex_res": 32.0, "nodes": 3300, "objs": 9500, "draws": 2200,
		"shaders": 24, "max_tex_dim": 2048, "uncompressed_tex_mb": 4.0, "pipelines_late": 24, "orphans": 6},
	"medium": {"ws": 1300.0, "mem": 190.0, "vid": 700.0, "tex_res": 48.0, "nodes": 3500, "objs": 10000, "draws": 2200,
		"shaders": 26, "max_tex_dim": 2048, "uncompressed_tex_mb": 4.0, "pipelines_late": 24, "orphans": 4},
	"low": {"ws": 1000.0, "mem": 170.0, "vid": 270.0, "tex_res": 32.0, "nodes": 3200, "objs": 9200, "draws": 1000,
		"shaders": 22, "max_tex_dim": 2048, "uncompressed_tex_mb": 4.0, "pipelines_late": 24, "orphans": 4},
	"low_split4": {"ws": 1050.0, "mem": 180.0, "vid": 300.0, "tex_res": 32.0, "nodes": 3400, "objs": 9800, "draws": 3400,
		"shaders": 24, "max_tex_dim": 2048, "uncompressed_tex_mb": 4.0, "pipelines_late": 24, "orphans": 8},
}


static func profile_name(players: int) -> String:
	var base := "high" if Settings.quality >= 2 else ("medium" if Settings.quality == 1 else "low")
	if players >= 3 and BUDGETS.has(base + "_split4"):
		return base + "_split4"
	# 2-player split renders the world twice (High: a second SDFGI volume, ~+300 MB VRAM; draws x2):
	# it was checked against the 1-player limits and always failed (switch lane fix)
	if players == 2 and BUDGETS.has(base + "_split2"):
		return base + "_split2"
	return base


## Compares measured values with the profile's limits. Returns true when everything passes.
static func check(dev: Node, profile: String, measured: Dictionary) -> bool:
	var limits: Dictionary = BUDGETS.get(profile, BUDGETS.high)
	var ok := true
	for k in limits:
		if not measured.has(k):
			continue
		var v := float(measured[k])
		var lim := float(limits[k])
		if k == "ws" and v < 0.0:
			dev.log_line("BUDGET %-20s n/a (working set only measured on Windows)" % k)
			continue
		var good := v <= lim
		ok = ok and good
		dev.log_line("BUDGET %-20s %10.1f / %-10.1f %s" % [k, v, lim, "PASS" if good else "FAIL"])
	dev.log_line("BUDGET RESULT (%s, renderer %s): %s" % [profile, RenderingServer.get_current_rendering_method(), "PASS" if ok else "FAIL"])
	return ok

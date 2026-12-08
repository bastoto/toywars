class_name GpuInfo
extends RefCounted
## Graphics adapter information for the settings menu.
## Godot can only pick the GPU at startup (--gpu-index N), so the list here is gathered from the OS:
##   Vulkan: `vulkaninfo --summary` lists devices in the same order Godot's --gpu-index uses.
##   Direct3D 12: Windows' adapter list (Win32_VideoController), high-performance GPUs first, the order
##                DXGI enumerates them by GPU preference. If it ever differs, the panel shows the mismatch
##                after the restart ("requested X, running on Y").
## Enumeration runs on a thread (vulkaninfo/PowerShell take ~0.3-1.5 s); results are cached per driver.

static var _cache := {}        ## driver -> Array[Dictionary] {index, name, type}
static var _thread: Thread
static var _pending := ""


## Info about the adapter the game is running on right now.
static func current() -> Dictionary:
	var types := {RenderingDevice.DEVICE_TYPE_INTEGRATED_GPU: "Integrated", RenderingDevice.DEVICE_TYPE_DISCRETE_GPU: "Dedicated",
		RenderingDevice.DEVICE_TYPE_VIRTUAL_GPU: "Virtual", RenderingDevice.DEVICE_TYPE_CPU: "Software (CPU)"}
	var drv := OS.get_video_adapter_driver_info()
	var driver_name := RenderingServer.get_current_rendering_driver_name()
	return {
		"name": RenderingServer.get_video_adapter_name(),
		"vendor": RenderingServer.get_video_adapter_vendor(),
		"type": types.get(RenderingServer.get_video_adapter_type(), "Unknown"),
		"api": "%s %s" % [{"vulkan": "Vulkan", "d3d12": "Direct3D 12", "metal": "Metal", "opengl3": "OpenGL"}.get(driver_name, driver_name), RenderingServer.get_video_adapter_api_version()],
		"driver": " ".join(drv) if drv.size() > 0 else "-",
		"driver_name": driver_name,
		"method": {"forward_plus": "Forward+", "mobile": "Mobile", "gl_compatibility": "Compatibility"}.get(RenderingServer.get_current_rendering_method(), RenderingServer.get_current_rendering_method()),
	}


static func cached(driver: String) -> Variant:
	if _thread and _thread.is_started() and not _thread.is_alive():
		_cache[_pending] = _thread.wait_to_finish()
		_thread = null
	return _cache.get(_key(driver), null)


static func _key(driver: String) -> String:
	if driver == "":
		return RenderingServer.get_current_rendering_driver_name()
	return driver


## Starts listing GPUs in the background; poll cached(driver) until it isn't null.
static func refresh(driver: String) -> void:
	var k := _key(driver)
	if _cache.has(k) or OS.get_name() != "Windows":
		if OS.get_name() != "Windows":
			_cache[k] = []
		return
	if _thread and _thread.is_started():
		if _thread.is_alive():
			return
		_cache[_pending] = _thread.wait_to_finish()
		if _cache.has(k):
			return
	_pending = k
	_thread = Thread.new()
	_thread.start(_probe.bind(k))


static func finish() -> void:
	if _thread and _thread.is_started():
		_thread.wait_to_finish()
	_thread = null


static func _probe(k: String) -> Array:
	var list: Array = []
	if k == "vulkan":
		list = _vulkan()
	if list.is_empty():
		list = _windows_adapters()
	return list


static func _vulkan() -> Array:
	var out: Array = []
	var code := OS.execute("vulkaninfo", ["--summary"], out, true)
	if code != 0 or out.is_empty():
		return []
	var list: Array = []
	var cur := {}
	for line in str(out[0]).split("\n"):
		var t := line.strip_edges()
		if t.begins_with("GPU") and t.ends_with(":") and t.substr(3, t.length() - 4).is_valid_int():
			if not cur.is_empty():
				list.append(cur)
			cur = {"index": int(t.substr(3, t.length() - 4)), "name": "", "type": ""}
		elif not cur.is_empty() and t.begins_with("deviceName"):
			cur.name = t.get_slice("=", 1).strip_edges()
		elif not cur.is_empty() and t.begins_with("deviceType"):
			var ty := t.get_slice("=", 1).strip_edges()
			cur.type = "Dedicated" if ty.contains("DISCRETE") else ("Integrated" if ty.contains("INTEGRATED") else ("Software (CPU)" if ty.contains("CPU") else "Virtual"))
	if not cur.is_empty():
		list.append(cur)
	# software rasterizers (llvmpipe...) are not useful choices
	return list.filter(func(g: Dictionary) -> bool: return g.type != "Software (CPU)")


static func _windows_adapters() -> Array:
	var out: Array = []
	var code := OS.execute("powershell", ["-NoProfile", "-NonInteractive", "-Command", "Get-CimInstance Win32_VideoController | ForEach-Object { $_.Name }"], out, true)
	if code != 0 or out.is_empty():
		return []
	var names: Array = []
	for line in str(out[0]).split("\n"):
		var n := line.strip_edges()
		if n != "" and not n.contains("Basic Render") and not n.contains("Basic Display") and not n in names:
			names.append(n)
	# high-performance (dedicated) adapters first, like DXGI's GPU-preference order
	var dedicated := func(n: String) -> bool:
		var l := n.to_lower()
		return l.contains("nvidia") or l.contains("radeon rx") or l.contains("radeon pro") or l.contains("arc ")
	var sorted: Array = names.filter(dedicated) + names.filter(func(n: String) -> bool: return not dedicated.call(n))
	var list: Array = []
	for i in sorted.size():
		list.append({"index": i, "name": sorted[i], "type": "Dedicated" if dedicated.call(sorted[i]) else "Integrated"})
	return list

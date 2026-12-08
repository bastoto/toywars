class_name LanDiscovery
extends Node
## LAN server browser over UDP. Clients broadcast a tiny query on PORT every 1.5 s; every hosting game
## (listen or dedicated) answers with its name, mode, room and player count. Answers older than
## STALE seconds drop out of the list. Plain UDP, no NAT traversal: local network only.

signal servers_changed(list: Array)

const PORT := 24679
const QUERY := "TOYBOX?1"
const ANSWER := "TOYBOX!1"
const STALE := 5.0

var info_cb: Callable          ## server: func() -> Dictionary
var servers := {}              ## client: "ip:port" -> info (+ "ip", "seen")
var _udp: PacketPeerUDP
var _server := false
var _t := 0.0


## Answer queries (hosting). Returns false when the port is taken (another server on this PC).
func start_server(cb: Callable) -> bool:
	stop()
	info_cb = cb
	_udp = PacketPeerUDP.new()
	if _udp.bind(PORT, "*") != OK:
		_udp = null
		return false
	_server = true
	return true


## Look for servers (server browser).
func start_client() -> bool:
	stop()
	_udp = PacketPeerUDP.new()
	_udp.set_broadcast_enabled(true)
	var ok := false
	for i in 8:
		if _udp.bind(randi_range(49152, 65000), "*") == OK:
			ok = true
			break
	if not ok:
		_udp = null
		return false
	_server = false
	_t = 0.0
	return true


func stop() -> void:
	if _udp:
		_udp.close()
	_udp = null
	_server = false
	if not servers.is_empty():
		servers.clear()
		servers_changed.emit([])


func is_running() -> bool:
	return _udp != null


func _process(delta: float) -> void:
	if _udp == null:
		return
	if _server:
		while _udp.get_available_packet_count() > 0:
			var pkt := _udp.get_packet()
			var ip := _udp.get_packet_ip()
			var port := _udp.get_packet_port()
			if pkt.get_string_from_utf8() == QUERY and info_cb.is_valid():
				_udp.set_dest_address(ip, port)
				_udp.put_packet((ANSWER + JSON.stringify(info_cb.call())).to_utf8_buffer())
		return
	_t -= delta
	if _t <= 0.0:
		_t = 1.5
		for addr in ["255.255.255.255", "127.0.0.1"]:
			_udp.set_dest_address(addr, PORT)
			_udp.put_packet(QUERY.to_utf8_buffer())
	var changed := false
	var now := Time.get_ticks_msec() / 1000.0
	while _udp.get_available_packet_count() > 0:
		var txt := _udp.get_packet().get_string_from_utf8()
		var ip := _udp.get_packet_ip()
		if not txt.begins_with(ANSWER):
			continue
		var info: Variant = JSON.parse_string(txt.substr(ANSWER.length()))
		if not (info is Dictionary):
			continue
		var d := info as Dictionary
		if ip == "127.0.0.1" or ip.begins_with("::"):
			ip = "127.0.0.1"
		d["ip"] = ip
		d["seen"] = now
		var key := "%s:%d" % [ip, int(d.get("port", 0))]
		# the same server answering on 127.0.0.1 and on its LAN address: keep the LAN one
		if ip == "127.0.0.1":
			var dup := false
			for k in servers:
				if int(servers[k].get("port", 0)) == int(d.get("port", 0)) and str(servers[k].get("id", "")) == str(d.get("id", "-")) and k != key:
					dup = true
			if dup:
				continue
		else:
			for k in servers.keys():
				if k.begins_with("127.0.0.1:") and str(servers[k].get("id", "")) == str(d.get("id", "-")):
					servers.erase(k)
		changed = changed or not servers.has(key)
		servers[key] = d
	for k in servers.keys():
		if now - float(servers[k].seen) > STALE:
			servers.erase(k)
			changed = true
	if changed:
		servers_changed.emit(list())


func list() -> Array:
	var out: Array = servers.values()
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return str(a.get("name", "")) < str(b.get("name", "")))
	return out

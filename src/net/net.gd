extends Node
## Autoload "Net": online play over ENet. Server-authoritative.
##
## Host: Net.host(cfg) starts a listen server and the match. Clients: Net.join(ip) connects,
## asks to join, receives the match config (incl. the full room layout) and a participant id,
## loads the match in client mode, then streams its controls up and receives snapshots down.
## Dedicated server: run with  -- --server [--mode=ctf --bots=8 --port=24680]  (headless works).
##
## The transport is isolated here so a console build can swap ENet for the platform's networking.

signal status(text: String)

const DEFAULT_PORT := 24680
const MAX_PEERS := 15
const SNAPSHOT_HZ := 20.0
const STATE_HZ := 4.0

var port := DEFAULT_PORT
var my_pid := -1                 ## client: our participant id
var _snap_t := 0.0
var _state_t := 0.0
var _props_t := 0.0
const PROPS_HZ := 15.0
## Unreliable packets must fit one ENet packet: the MTU is 1392 bytes, and a fragmented unreliable
## packet is lost whole if any fragment is. Snapshot / prop rows are split into parts of at most this
## many payload bytes (+ the RPC header, ~40 bytes). 10 bots + players made one 2140-byte snapshot.
const MAX_UNRELIABLE_BYTES := 1100
var _snap_seq := 0
var _snap_parts := {}             ## client: seq -> {parts, got, seen: {net_id: true}}
var _snap_last_full := 0          ## client: newest snapshot seq whose every part arrived
## Client-side prediction (run 9): our own trooper moves the moment we press, on the client; the server
## stays authoritative. Every input packet carries a sequence number, every snapshot part the last one the
## server applied for that peer (ack); Pawn.net_apply measures the error against the predicted position at
## that sequence and folds it in smoothly. --no_predict: off (the old wait-for-the-snapshot behaviour).
var predict := not ("--no_predict" in OS.get_cmdline_user_args())
var _in_seq := 0
var last_ack := -1                ## client: the server's latest applied input sequence for us
## Simulated latency on the client (nettest): --net_lag=ms one way, --net_jitter=ms. Outgoing input and
## incoming snapshots / props / state are held back that long (order kept).
var _lag_ms := 0.0
var _jitter_ms := 0.0
var _lag_out: Array = []          ## [release msec, Callable]
var _lag_in: Array = []
var _lag_last_out := 0
var _lag_last_in := 0
## input -> motion measurement (client, logged): when the stick starts moving, how long until the pawn does
var _motion_t0 := -1
var _motion_p0 := Vector3.ZERO
var _motion_prev := false
var motion_samples: Array[float] = []
var net_stats := {"snap_packets": 0, "snap_max_bytes": 0, "props_packets": 0, "props_max_bytes": 0}
var _ready_peers := {}           ## server: peers whose match scene is loaded
var _pending_cfg := {}
var _send_input := InputState.new()
var last_error := ""
## LAN server browser (UI): answers discovery queries while hosting; lan_scan_*() for the browser.
var lan: LanDiscovery
var _lan_id := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_ready_lag()
	multiplayer.peer_connected.connect(_on_peer_connected)
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(_on_connection_failed)
	multiplayer.server_disconnected.connect(_on_server_disconnected)
	lan = LanDiscovery.new()
	lan.name = "Lan"
	add_child(lan)
	_lan_id = "%d-%d" % [OS.get_process_id(), randi() % 100000]
	var args := " ".join(OS.get_cmdline_user_args())
	if args.contains("--server"):
		_start_dedicated.call_deferred()


func is_server() -> bool:
	return Game.is_online() and multiplayer.is_server()


func is_client() -> bool:
	return Game.is_online() and not multiplayer.is_server()


# --- starting -----------------------------------------------------------------------

func host(cfg: Dictionary, p := DEFAULT_PORT) -> bool:
	_snap_parts.clear()
	_snap_last_full = 0
	last_ack = -1
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_server(p, MAX_PEERS)
	if err != OK:
		last_error = "Could not open port %d (error %d)" % [p, err]
		status.emit(last_error)
		return false
	port = p
	multiplayer.multiplayer_peer = peer
	_ready_peers.clear()
	cfg["online"] = true
	Game.start_match(cfg)
	status.emit("Hosting on port %d" % p)
	lan.start_server(_lan_info)
	return true


func join(address: String, p := DEFAULT_PORT) -> bool:
	_snap_parts.clear()
	_snap_last_full = 0
	var peer := ENetMultiplayerPeer.new()
	var err := peer.create_client(address, p)
	if err != OK:
		last_error = "Could not connect (error %d)" % err
		status.emit(last_error)
		return false
	multiplayer.multiplayer_peer = peer
	status.emit("Connecting to %s:%d..." % [address, p])
	return true


func leave() -> void:
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	my_pid = -1
	if lan and lan._server:
		lan.stop()


## What this server tells LAN browsers.
func _lan_info() -> Dictionary:
	var m := Game.match_node
	var humans := 0
	var total := 0
	if m:
		for p in m.participants:
			total += 1
			if not p.is_bot:
				humans += 1
	var cfg: Dictionary = m.config if m else Game.config
	var map: Variant = cfg.get("map", "bedroom")
	return {"name": str(cfg.get("server_name", "Toybox server")), "mode": str(cfg.get("mode", "tdm")), "port": port,
		"map": str((map as Dictionary).get("name", "Custom room")) if map is Dictionary else MapLibrary.display_name(str(map)),
		"players": humans, "total": total, "max": int(cfg.get("max_players", 16)), "id": _lan_id, "version": 1}


func lan_scan_start() -> bool:
	return lan.start_client()


func lan_scan_stop() -> void:
	if lan and not lan._server:
		lan.stop()


func _start_dedicated() -> void:
	var cfg := Game.default_config()
	cfg["locals"] = []
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		if kv.size() < 2:
			continue
		match kv[0]:
			"mode": cfg["mode"] = kv[1]
			"bots": cfg["bots"] = int(kv[1])
			"map": cfg["map"] = kv[1]
			"score": cfg["score_limit"] = int(kv[1])
			"time": cfg["time_limit"] = float(kv[1])
			"port": port = int(kv[1])
	cfg["dedicated"] = true
	print("[net] dedicated server: mode=%s bots=%d port=%d" % [cfg.mode, cfg.bots, port])
	host(cfg, port)


## Local IPv4 addresses (to show friends what to type).
static func local_addresses() -> Array[String]:
	var out: Array[String] = []
	for a in IP.get_local_addresses():
		if a.count(".") == 3 and not a.begins_with("127.") and not a.begins_with("169.254"):
			out.append(a)
	return out


# --- connection events ----------------------------------------------------------------

func _on_peer_connected(id: int) -> void:
	if multiplayer.is_server():
		print("[net] peer %d connected" % id)


func _on_peer_disconnected(id: int) -> void:
	_ready_peers.erase(id)
	if multiplayer.is_server() and Game.match_node:
		Game.match_node.remove_remote_participant(id)


func _on_connected() -> void:
	status.emit("Connected! Joining...")
	_rpc_request_join.rpc_id(1, Settings.player_name)


func _on_connection_failed() -> void:
	last_error = "Could not reach the server."
	status.emit(last_error)
	leave()


func _on_server_disconnected() -> void:
	last_error = "The server closed the connection."
	status.emit(last_error)
	leave()
	if Game.match_node:
		Game.go_to_menu()


# --- handshake ----------------------------------------------------------------------

@rpc("any_peer", "reliable")
func _rpc_request_join(player_name: String) -> void:
	if not multiplayer.is_server():
		return
	var peer := multiplayer.get_remote_sender_id()
	var m := Game.match_node
	if m == null:
		return
	var p: Participant = m.add_remote_participant(peer, player_name.substr(0, 20))
	var cfg: Dictionary = m.config.duplicate(true)
	cfg["map"] = m.map_data            # send the whole room, so custom rooms just work
	cfg["locals"] = []
	cfg["net_client"] = true
	_rpc_join_accepted.rpc_id(peer, cfg, p.id)
	print("[net] %s joined as participant %d (peer %d)" % [p.name, p.id, peer])


@rpc("authority", "reliable")
func _rpc_join_accepted(cfg: Dictionary, pid: int) -> void:
	my_pid = pid
	status.emit("Joined!")
	Game.start_match(cfg)


## Client -> server: my match scene is ready, start sending me snapshots.
@rpc("any_peer", "reliable")
func _rpc_client_ready() -> void:
	if multiplayer.is_server():
		var peer := multiplayer.get_remote_sender_id()
		_ready_peers[peer] = true
		_send_state_to(peer)
		if Game.match_node:
			_rpc_props_full.rpc_id(peer, Game.match_node.net_props_rows(true))
		Interact.send_full_to(peer) # interact lane hook: household objects' states


## Server: after a match ends, start the next one and pull every connected player back in.
func restart_match(cfg: Dictionary) -> void:
	_ready_peers.clear()
	var next := cfg.duplicate(true)
	if next.get("map") is Dictionary and str(next.get("map_name", "")) != "":
		next["map"] = next["map_name"]
	Game.start_match(next)
	await get_tree().create_timer(1.0).timeout
	for peer in multiplayer.get_peers():
		_rpc_rejoin.rpc_id(peer)


@rpc("authority", "reliable")
func _rpc_rejoin() -> void:
	_rpc_request_join.rpc_id(1, Settings.player_name)


func client_match_ready() -> void:
	_rpc_client_ready.rpc_id(1)


# --- per tick ---------------------------------------------------------------------------

func _ready_lag() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--net_lag="):
			_lag_ms = float(a.get_slice("=", 1))
		elif a.begins_with("--net_jitter="):
			_jitter_ms = float(a.get_slice("=", 1))


func _lag_delay() -> int:
	return int(_lag_ms + randf_range(-_jitter_ms, _jitter_ms))


## Runs `c` now, or after the simulated latency (outgoing: out = true).
func _lagged(c: Callable, out: bool) -> void:
	if _lag_ms <= 0.0 and _jitter_ms <= 0.0:
		c.call()
		return
	var t := Time.get_ticks_msec() + maxi(0, _lag_delay())
	if out:
		t = maxi(t, _lag_last_out)
		_lag_last_out = t
		_lag_out.append([t, c])
	else:
		t = maxi(t, _lag_last_in)
		_lag_last_in = t
		_lag_in.append([t, c])


func _flush_lag() -> void:
	var now := Time.get_ticks_msec()
	for q: Array in [_lag_out, _lag_in]:
		while not q.is_empty() and int(q[0][0]) <= now:
			var c: Callable = q.pop_front()[1]
			c.call()


func _physics_process(delta: float) -> void:
	if _lag_out.size() + _lag_in.size() > 0:
		_flush_lag()
	var m := Game.match_node
	if lan._server and not Game.is_online():
		lan.stop()   # left the hosted game (Game.go_to_menu closes the peer directly)
	if m == null or not Game.is_online():
		return
	if multiplayer.is_server():
		_snap_t -= delta
		_state_t -= delta
		if _snap_t <= 0.0:
			_snap_t = 1.0 / SNAPSHOT_HZ
			_send_snapshot(m)
		_props_t -= delta
		if _props_t <= 0.0 and not _ready_peers.is_empty():
			_props_t = 1.0 / PROPS_HZ
			var rows := m.net_props_rows(false)
			if rows.size() > 0:
				for part in split_rows(rows, 8):
					net_stats.props_packets += 1
					net_stats.props_max_bytes = maxi(int(net_stats.props_max_bytes), part.size() * 4)
					for peer in _ready_peers:
						_rpc_props.rpc_id(peer, part, false)
		if _state_t <= 0.0:
			_state_t = 1.0 / STATE_HZ
			for peer in _ready_peers:
				_send_state_to(peer)
	else:
		_client_send_input(m, delta)


func _client_send_input(m: Match, delta: float) -> void:
	var p := m.get_participant(my_pid)
	if p == null or p.controller == null:
		return
	var pawn: Variant = p.pawn
	p.controller.fill_input(pawn if is_instance_valid(pawn) else null, _send_input, delta) # pawn may have just been freed
	_in_seq += 1
	var pk := _send_input.pack()
	pk.append(float(_in_seq))
	_lagged(func() -> void: _rpc_input.rpc_id(1, pk), true)
	# our own trooper: move it now (prediction); the snapshots correct it
	var pw: Pawn = pawn if is_instance_valid(pawn) else null
	for q in m.pawns_root.get_children():
		var qp := q as Pawn
		if qp and qp != pw and qp.predicted:
			qp.predicted = false   # (we left it: possessed a toy, died, respawned as another pawn)
	if pw and predict and pw.can_predict():
		pw.predicted = true
		pw.predict_step(_send_input, _in_seq, delta)
	elif pw:
		pw.predicted = false
	_measure_motion(pw)
	_send_input.clear_edges()


func _measure_motion(pw: Pawn) -> void:
	if pw == null:
		return
	var moving := _send_input.move.length() > 0.5
	if moving and not _motion_prev:
		_motion_t0 = Time.get_ticks_msec()
		_motion_p0 = pw.global_position
	_motion_prev = moving
	if _motion_t0 >= 0 and Vector2(pw.global_position.x - _motion_p0.x, pw.global_position.z - _motion_p0.z).length() > 0.3:
		var ms := float(Time.get_ticks_msec() - _motion_t0)
		motion_samples.append(ms)
		print("[net] input -> motion %.0f ms (%s)" % [ms, "predicted" if pw.predicted else "from snapshots"])
		_motion_t0 = -1


@rpc("any_peer", "unreliable_ordered")
func _rpc_input(packed: PackedFloat32Array) -> void:
	if not multiplayer.is_server() or Game.match_node == null:
		return
	var p: Participant = Game.match_node.participant_for_peer(multiplayer.get_remote_sender_id())
	if p and packed.size() > 5:
		p.set_meta("in_seq", int(packed[5]))
	if p and p.controller is RemoteController:
		(p.controller as RemoteController).state.unpack(packed)


func _send_snapshot(m: Match) -> void:
	if _ready_peers.is_empty():
		return
	var rows := PackedFloat32Array()
	for n in m.pawns_root.get_children():
		var pw := n as Pawn
		if pw and pw.net_id > 0:
			pw.net_pack(rows)
	var parts := split_rows(rows, Pawn.NET_STRIDE)
	_snap_seq += 1
	if _snap_seq % 200 == 1:   # every 10 s: how big the unreliable traffic is (MTU check)
		print("[net] snapshot %d: %d pawns, %d B in %d part(s); props max part %d B; MTU 1392" % [_snap_seq, rows.size() / Pawn.NET_STRIDE,
			rows.size() * 4, parts.size(), int(net_stats.props_max_bytes)])
	for k in parts.size():
		net_stats.snap_packets += 1
		net_stats.snap_max_bytes = maxi(int(net_stats.snap_max_bytes), parts[k].size() * 4)
		for peer in _ready_peers:
			var pp: Participant = m.participant_for_peer(peer)
			_rpc_snapshot.rpc_id(peer, parts[k], _snap_seq, k, parts.size(), int(pp.get_meta("in_seq", -1)) if pp else -1)


## Whole rows (stride floats each) in parts of at most MAX_UNRELIABLE_BYTES (always one part, even empty).
static func split_rows(rows: PackedFloat32Array, stride: int) -> Array[PackedFloat32Array]:
	var per := maxi(1, MAX_UNRELIABLE_BYTES / (stride * 4)) * stride
	var out: Array[PackedFloat32Array] = []
	var i := 0
	while i < rows.size():
		out.append(rows.slice(i, mini(i + per, rows.size())))
		i += per
	if out.is_empty():
		out.append(PackedFloat32Array())
	return out


## A snapshot in parts: each part's pawns update at once; pawns are only removed (missing from the
## snapshot) once every part of a snapshot arrived, so a lost part never deletes anybody.
@rpc("authority", "unreliable_ordered")
func _rpc_snapshot(rows: PackedFloat32Array, seq: int, part: int, parts: int, ack := -1) -> void:
	_lagged(func() -> void: _apply_snapshot(rows, seq, part, parts, ack), false)


func _apply_snapshot(rows: PackedFloat32Array, seq: int, part: int, parts: int, ack: int) -> void:
	if ack > last_ack:
		last_ack = ack
	var m := Game.match_node
	if m == null or seq < _snap_last_full:
		return
	var acc: Dictionary = _snap_parts.get(seq, {})
	if acc.is_empty():
		acc = {"parts": parts, "got": {}, "seen": {}}
		_snap_parts[seq] = acc
	(acc.got as Dictionary)[part] = true
	var complete := (acc.got as Dictionary).size() >= parts
	m.client_apply_snapshot(rows, acc.seen, complete)
	if complete:
		_snap_last_full = seq
		for old in _snap_parts.keys():
			if int(old) <= seq:
				_snap_parts.erase(old)
	elif _snap_parts.size() > 8:   # (parts of old snapshots that never completed)
		var oldest: int = _snap_parts.keys().min()
		_snap_parts.erase(oldest)


func _send_state_to(peer: int) -> void:
	var m := Game.match_node
	if m == null:
		return
	_rpc_state.rpc_id(peer, m.net_state())


@rpc("authority", "reliable")
func _rpc_state(state: Dictionary) -> void:
	if Game.match_node:
		Game.match_node.client_apply_state(state)


@rpc("authority", "unreliable_ordered")
func _rpc_props(rows: PackedFloat32Array, full: bool) -> void:
	if Game.match_node:
		Game.match_node.client_apply_props(rows, full)


@rpc("authority", "reliable")
func _rpc_props_full(rows: PackedFloat32Array) -> void:
	if Game.match_node:
		Game.match_node.client_apply_props(rows, true)


# --- events (effects, feed, hit markers) -------------------------------------------------

## Server: a pawn died. Clients get the blow that killed it (impulse, local hit direction, velocity, the
## pose) reliably, so their own corpse / wreck pieces fly the same way (each client simulates them
## locally: cheap, nothing more to sync). The snapshots also mark it dead; whichever arrives first wins,
## the impulse is applied either way when this one lands first.
func send_death(pw: Pawn) -> void:
	if not multiplayer.is_server() or pw.net_id <= 0:
		return
	var a := PackedFloat32Array([float(pw.net_id), pw.hit_impulse.x, pw.hit_impulse.y, pw.hit_impulse.z,
		pw.hit_dir.x, pw.hit_dir.y, pw.hit_dir.z, pw.velocity.x, pw.velocity.y, pw.velocity.z,
		pw.global_position.x, pw.global_position.y, pw.global_position.z])
	for peer in _ready_peers:
		_rpc_death.rpc_id(peer, a)


@rpc("authority", "reliable")
func _rpc_death(a: PackedFloat32Array) -> void:
	var m := Game.match_node
	if m == null or a.size() < 13:
		return
	_lagged(func() -> void: m.client_pawn_died(a), false)


func send_fx(kind: String, args: Array) -> void:
	for peer in _ready_peers:
		_rpc_fx.rpc_id(peer, kind, args)


@rpc("authority", "unreliable")
func _rpc_fx(kind: String, args: Array) -> void:
	if Game.match_node:
		Fx.play(kind, args)


func send_feed(text: String, color: Color) -> void:
	for peer in _ready_peers:
		_rpc_feed.rpc_id(peer, text, color)


@rpc("authority", "reliable")
func _rpc_feed(text: String, color: Color) -> void:
	if Game.match_node:
		Game.match_node.feed(text, color)


## Server -> client: face this way (after spawning).
func send_set_aim(peer: int, yaw: float) -> void:
	if peer in multiplayer.get_peers():
		_rpc_set_aim.rpc_id(peer, yaw)


@rpc("authority", "reliable")
func _rpc_set_aim(yaw: float) -> void:
	var m := Game.match_node
	if m:
		var p := m.get_participant(my_pid)
		if p and p.controller:
			p.controller.set_aim(yaw, -0.05)
		else:
			_pending_aim = yaw


var _pending_aim := INF


func send_hit_marker(peer: int) -> void:
	if _ready_peers.has(peer):
		_rpc_hit.rpc_id(peer)


@rpc("authority", "unreliable")
func _rpc_hit() -> void:
	var m := Game.match_node
	if m:
		for v in m.views:
			v.hud.hit_confirmed()

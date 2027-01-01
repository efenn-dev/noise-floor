class_name NetSession
extends Node
## Co-op B: the house-network link (Godot's own ENet; nothing third-party). One per process, under the tree's root so
## it outlives the scene reloads a game start does (`NetSession.current`). The host opens PORT, says so with a UDP
## beacon on BEACON_PORT every second (a joiner's title screen lists it: no typing), hands each joiner a slot
## (`rpc_hello` -> `rpc_welcome`), the world as a save (`rpc_snapshot`: the joiner writes it to JOIN_FILE and reloads
## the scene as a load) and then NetSync refreshes at REFRESH_HZ (`rpc_refresh`). A joiner sends its position up at
## STATE_HZ (`rpc_player_state`) and everything it does the moment it does it (co-op C: `rpc_action`, from GuestWorld);
## the host trusts it. Host and joiner both `attach` the SimWorld main.gd built.
## Pure link; the words and the world are main.gd's and NetSync's.

const PORT := 40611
const BEACON_PORT := 40612
const REFRESH_HZ := 10.0
const STATE_HZ := 20.0
const BEACON_EVERY := 1.0
# Both copies must have the same world and the same actions. Change this with either, so that an older copy isn't
# offered during discovery or let in by the handshake, even when both say "dev build".
const GAME_TAG := "noise-floor-homeward-lines-1"
const JOIN_FILE := "user://net_join.json"
const MAX_PEERS := 4
## Milliseconds without an answer before the other side counts as gone. A joiner's PC stands still while it builds the
## host's world (longer than ENet's own 5 s, which used to drop them without a word), so loading gets much longer.
const LOAD_PATIENCE := 120000
const LIVE_PATIENCE := 20000
const JOIN_TIMEOUT := 8.0  # seconds a joiner waits for a welcome before it says nobody answered (ENet's own wait is longer)

static var current: NetSession  # this process's link, if any

signal welcomed(slot: int)
signal snapshot_arrived
signal games_changed
signal link_failed(why: String)

var role := ""  # "host", "joiner" or ""
var player_name := ""
var sim: SimWorld  # the host's live world, or the joiner's copy (main.gd attaches it)
var sync: NetSync  # host side
var local_slot := -1  # joiner: my slot in the host's players
var peers: Dictionary = {}  # host: peer id -> slot
var games: Dictionary = {}  # joiner's title screen: "address:port" -> {name, address, port, version, seen}
var status := ""
var snapshot_ready := false
var _settled := false  # on a joiner: refreshes flow, so a silent link means a lost one
var halted := false  # on a joiner: the host has a menu up, so their world stands still
var beacon_address := "255.255.255.255"  # tests point it at 127.0.0.1
var counts := {"refreshes_sent": 0, "refreshes_got": 0, "states_got": 0, "beacons_got": 0,
		"actions_sent": 0, "actions_got": 0}
var _peer: ENetMultiplayerPeer
var _beacon: PacketPeerUDP
var _listen: PacketPeerUDP
var _refresh_t := 0.0
var _state_t := 0.0
var _beacon_t := 0.0
var _port := PORT
var _address := ""
var _waiting: Dictionary = {}  # host: peer id -> the one-off changes (NetSync.merge_changes) it missed while loading
var _live := {}  # host: peer ids that have finished loading (they've said where they stand)
var _join_t := 0.0  # joiner: seconds waiting for the welcome; -1 once it's given up


## The process's link, made under `root` the first time (outside the scene, so a reload keeps it).
static func start(root: Node) -> NetSession:
	if current != null and is_instance_valid(current):
		return current
	var n := NetSession.new()
	n.name = "NetSession"
	root.add_child(n)
	current = n
	return n


static func is_joiner() -> bool:
	return current != null and is_instance_valid(current) and current.role == "joiner"


static func is_host() -> bool:
	return current != null and is_instance_valid(current) and current.role == "host"


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS  # the link runs while a menu pauses the tree
	multiplayer.peer_disconnected.connect(_on_peer_left)
	multiplayer.connected_to_server.connect(_on_connected)
	multiplayer.connection_failed.connect(func() -> void: _fail("Couldn't reach the host"))
	multiplayer.server_disconnected.connect(func() -> void: _fail("The host closed the game"))


## Opens the port and starts the beacon. Returns "" or why not.
func host(p_name: String, port: int = PORT) -> String:
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_server(port, MAX_PEERS)
	if err != OK:
		_peer = null
		return "Couldn't open port %d (%s)" % [port, error_string(err)]
	multiplayer.multiplayer_peer = _peer
	role = "host"
	player_name = p_name
	_port = port
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon.set_dest_address(beacon_address, BEACON_PORT)
	status = "Hosting on port %d" % port
	return ""


## Connects to a host. The slot, the world and the refreshes follow (welcomed, snapshot_arrived). Returns "" or why not.
func join(address: String, port: int, p_name: String) -> String:
	_peer = ENetMultiplayerPeer.new()
	var err := _peer.create_client(address, port)
	if err != OK:
		_peer = null
		return "Couldn't start joining %s (%s)" % [address, error_string(err)]
	multiplayer.multiplayer_peer = _peer
	role = "joiner"
	player_name = p_name
	_address = address
	_join_t = 0.0
	status = "Connecting to %s..." % address
	return ""


## Hears hosts' beacons on this network (the join screen). Returns "" or why not.
func listen() -> String:
	if _listen != null:
		return ""
	_listen = PacketPeerUDP.new()
	var err := _listen.bind(BEACON_PORT, "0.0.0.0")
	if err != OK:
		_listen = null
		return "Couldn't listen for games (%s)" % error_string(err)
	return ""


func stop_listening() -> void:
	if _listen != null:
		_listen.close()
		_listen = null


## The world this link talks about: the host's live sim (refreshes come from it) or the joiner's copy (they go into it).
func attach(p_sim: SimWorld) -> void:
	var was := sim
	sim = p_sim
	sync = NetSync.new(sim) if role == "host" else null
	if role == "host" and player_name != "" and not sim.players.is_empty():
		sim.players[0].look = Settings.survivor
		sim.players[0].name = player_name  # the host's slot carries the host's name (over its head on the other screen)
	if role == "host" and was != null and was != sim:  # the host loaded a save: whoever is in gets that world
		var before := peers.duplicate()
		peers.clear()
		_live.clear()
		_waiting.clear()
		for id: int in before:
			var s: PlayerSlot = was.players[int(before[id])]
			_let_in(id, s.name, s.look)
	if role == "joiner":
		if _linked():
			rpc_id(1, "rpc_ready")
		_settled = false  # patient until the first refresh: this PC hasn't listened to the link while it loaded
		if sim is GuestWorld:
			(sim as GuestWorld).send = _send_action


func _be_patient(id: int, ms: int) -> void:
	var p := _peer.get_peer(id) if _peer != null else null
	if p != null:
		p.set_timeout(32, ms, ms)


func _linked() -> bool:
	return _peer != null and _peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED


## Co-op C: what I just did in my copy of the world, for the host to do in the real one.
func _send_action(d: Dictionary) -> void:
	if role == "joiner" and _linked():
		rpc_id(1, "rpc_action", var_to_bytes(d))
		counts["actions_sent"] += 1


func close() -> void:
	role = ""
	if sim is GuestWorld:
		(sim as GuestWorld).send = Callable()
	stop_listening()
	if _beacon != null:
		_beacon.close()
		_beacon = null
	if _peer != null:
		_peer.close()
		_peer = null
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	sim = null
	sync = null
	peers.clear()
	local_slot = -1
	snapshot_ready = false
	status = ""
	_waiting.clear()
	_live.clear()
	if current == self:
		current = null
		# The two PCs find each other's link by its node name. This one has to give the name up, or the next link is
		# called something else and nothing it says is understood: a second try at joining always failed.
		name = "NetSessionClosed"
		queue_free()


func _process(delta: float) -> void:
	delta /= maxf(Engine.time_scale, 0.01)  # everyone asleep speeds the game up, not the link
	if role == "host":
		_beacon_t += delta
		if _beacon != null and _beacon_t >= BEACON_EVERY:
			_beacon_t = 0.0
			_beacon.put_packet(JSON.stringify({"game": GAME_TAG, "name": player_name, "port": _port,
					"version": GameSession.version_line()}).to_utf8_buffer())
		if sim != null and sync != null and not peers.is_empty():
			_refresh_t += delta
			if _refresh_t >= 1.0 / REFRESH_HZ:
				var d := sync.refresh(_refresh_t)
				_refresh_t = 0.0
				d["halted"] = get_tree().paused
				_send_refresh(d)
	elif role == "joiner":
		if local_slot < 0 and _join_t >= 0.0:
			_join_t += delta
			if _join_t > JOIN_TIMEOUT:
				_join_t = -1.0
				_fail("Nobody answered at %s: is the host's game running?" % _address)
		if _linked() and sim != null and local_slot >= 0 and local_slot < sim.players.size():  # not once the host has gone
			_state_t += delta
			if _state_t >= 1.0 / STATE_HZ:
				_state_t = 0.0
				var st := NetSync.player_state(sim, local_slot)
				rpc_id(1, "rpc_player_state", st[0], st[1], st[2])
	if _listen != null:
		while _listen.get_available_packet_count() > 0:
			var bytes := _listen.get_packet()
			var from := _listen.get_packet_ip()
			var info: Variant = JSON.parse_string(bytes.get_string_from_utf8())
			if info is Dictionary and str(info.get("game", "")) == GAME_TAG:
				var port := int(info.get("port", PORT))
				var key := "%s:%d" % [from, port]
				var fresh := not games.has(key)
				games[key] = {"name": str(info.get("name", "a game")), "address": from, "port": port,
						"version": str(info.get("version", "")), "seen": Time.get_ticks_msec()}
				counts["beacons_got"] += 1
				if fresh:
					games_changed.emit()


## Everyone who's in gets the refresh. For one still loading, only what changed is kept, and goes along with its first
## refresh: a queue of full ones would leave it seconds behind.
func _send_refresh(d: Dictionary) -> void:
	var bytes := pack(d)
	for id: int in peers:
		if not _live.has(id):
			_waiting[id] = NetSync.merge_changes(_waiting.get(id, {}), d)
			continue
		if _waiting.has(id):
			var first := d.duplicate()
			first.merge(NetSync.merge_changes(_waiting[id], d), true)
			rpc_id(id, "rpc_refresh", pack(first))
			_waiting.erase(id)
		else:
			rpc_id(id, "rpc_refresh", bytes)
		counts["refreshes_sent"] += 1


func _on_connected() -> void:
	status = "Connected: asking for a place..."
	_be_patient(1, LOAD_PATIENCE)
	rpc_id(1, "rpc_hello", player_name, Settings.survivor, GAME_TAG)


func _on_peer_left(id: int) -> void:
	if role == "host" and peers.has(id):
		var slot := int(peers[id])
		peers.erase(id)
		_live.erase(id)
		_waiting.erase(id)
		if sim != null and slot < sim.players.size():
			sim.as_player(slot, sim.leave_game)
			sim.players[slot].away = true
			sim.add_message("%s left the game" % sim.players[slot].name, 5.0)


func _fail(why: String) -> void:
	if role == "":
		return
	status = why
	link_failed.emit(why)


## A joiner says who it is; the host gives it a slot (its old one by name, if free), the world, and tells everyone.
@rpc("any_peer", "call_remote", "reliable")
func rpc_hello(p_name: String, p_look := "", rules := "") -> void:
	if role != "host" or sim == null:
		return
	var id := multiplayer.get_remote_sender_id()
	if rules != GAME_TAG:
		_peer.disconnect_peer(id)
		return
	_drop_old_link(id, p_name)
	_let_in(id, p_name, p_look)


## Gives a joiner its slot and the world as it is now.
func _let_in(id: int, p_name: String, p_look: String) -> void:
	var slot := _slot_for(p_name)
	sim.players[slot].away = false
	sim.players[slot].look = p_look if SurvivorBody.MODELS.has(p_look) else ""
	peers[id] = slot
	_be_patient(id, LOAD_PATIENCE)
	sync.acks.erase(slot)  # their PC counts its actions from one again
	sync.forget()
	rpc_id(id, "rpc_welcome", slot)
	rpc_id(id, "rpc_snapshot", pack(NetSync.snapshot(sim)))
	sim.add_message("%s joined the game" % p_name, 5.0)


## The same player on the same PC, back before the old link was given up on: the old link goes, so they get their own
## slot (and pockets) again and not a new one.
func _drop_old_link(id: int, p_name: String) -> void:
	var address := _peer.get_peer(id).get_remote_address()
	for old: int in peers.keys():
		var link := _peer.get_peer(old)
		if old != id and sim.players[int(peers[old])].name == p_name and (link == null or link.get_remote_address() == address):
			sim.as_player(int(peers[old]), sim.leave_game)
			peers.erase(old)
			_live.erase(old)
			_waiting.erase(old)
			_peer.disconnect_peer(old)


func _slot_for(p_name: String) -> int:
	for i in range(1, sim.players.size()):
		if sim.players[i].name == p_name and not peers.values().has(i):
			return i
	var i := sim.add_player(p_name)
	var host_slot: PlayerSlot = sim.players[0]  # a newcomer arrives at the host's right hand, not on top of them
	var right := host_slot.facing.cross(Vector3.UP)
	if right.length_squared() < 1e-4:
		right = Vector3.RIGHT
	sim.players[i].pos = host_slot.pos + right.normalized() * 1.6
	sim.players[i].spawn_point = host_slot.spawn_point
	return i


## The host is about to load a save, and hears nothing while it does: whoever is in has to wait for it.
func say_loading() -> void:
	if role != "host" or peers.is_empty():
		return
	for id: int in peers:
		_be_patient(id, LOAD_PATIENCE)
		rpc_id(id, "rpc_loading")
	_peer.host.flush()  # now: this PC stands still from the next frame


@rpc("authority", "call_remote", "reliable")
func rpc_loading() -> void:
	_be_patient(1, LOAD_PATIENCE)
	if sim != null:
		sim.add_message("%s is loading a save: hold on" % sim.players[0].name, 30.0)


@rpc("authority", "call_remote", "reliable")
func rpc_welcome(slot: int) -> void:
	local_slot = slot
	if sim is GuestWorld:  # another world is on its way (the host loaded a save): nothing goes to or from this one
		(sim as GuestWorld).send = Callable()
	sim = null
	_be_patient(1, LOAD_PATIENCE)
	status = "In (slot %d). Loading the world..." % slot
	welcomed.emit(slot)


@rpc("authority", "call_remote", "reliable")
func rpc_snapshot(bytes: PackedByteArray) -> void:
	var d: Variant = unpack(bytes)
	if not d is Dictionary:
		_fail("The world didn't arrive whole")
		return
	var why := SaveGame.write_dict(d, JOIN_FILE)
	if why != "":
		_fail(why)
		return
	snapshot_ready = true
	status = "World received"
	snapshot_arrived.emit()


@rpc("authority", "call_remote", "reliable")  # a refresh is a few KB: over ENet's MTU, so reliable (fragmented) rather than lost
func rpc_refresh(bytes: PackedByteArray) -> void:
	if role != "joiner" or sim == null:
		return
	var d: Variant = unpack(bytes)
	if d is Dictionary:
		if not _settled:
			_settled = true
			_be_patient(1, LIVE_PATIENCE)
		NetSync.apply_refresh(sim, d, local_slot)
		counts["refreshes_got"] += 1
		if bool(d.get("halted", false)) != halted:
			halted = not halted
			sim.add_message(("%s has paused the game" if halted else "%s is back") % sim.players[0].name, 5.0)


@rpc("any_peer", "call_remote", "unreliable_ordered")
func rpc_player_state(pos: Vector3, facing: Vector3, doing: int) -> void:
	if role != "host" or sim == null:
		return
	var id := multiplayer.get_remote_sender_id()
	var slot := int(peers.get(id, -1))
	if slot > 0 and _live.has(id):
		NetSync.apply_player_state(sim, slot, pos, facing, doing)
		counts["states_got"] += 1


## A joiner has the world up and is ready for the refreshes.
@rpc("any_peer", "call_remote", "reliable")
func rpc_ready() -> void:
	var id := multiplayer.get_remote_sender_id()
	if role == "host" and peers.has(id):
		_live[id] = true
		_be_patient(id, LIVE_PATIENCE)


## Co-op C: a joiner did something in its copy of the world; it happens here, as that player.
@rpc("any_peer", "call_remote", "reliable")
func rpc_action(bytes: PackedByteArray) -> void:
	if role != "host" or sim == null or sync == null:
		return
	var id := multiplayer.get_remote_sender_id()
	if not _live.has(id):
		return  # stale input while the host is replacing the world
	var slot := int(peers.get(id, -1))
	var d: Variant = bytes_to_var(bytes)
	if slot > 0 and d is Dictionary:
		sync.run_action(slot, d)
		counts["actions_got"] += 1


## Dictionaries go as compressed Variant bytes (no objects in them; DEFLATE, which decompresses without a size).
static func pack(d: Dictionary) -> PackedByteArray:
	return var_to_bytes(d).compress(FileAccess.COMPRESSION_DEFLATE)


static func unpack(bytes: PackedByteArray) -> Variant:
	var raw := bytes.decompress_dynamic(-1, FileAccess.COMPRESSION_DEFLATE)
	return bytes_to_var(raw)

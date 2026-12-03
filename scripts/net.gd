extends Node
## sahur multiplayer (Godot 3, ENet over UDP).
## - host from the game (listen server) or run a headless dedicated server (--server)
## - LAN servers announce themselves on UDP 7778; anyone can also join by ip
## - lobby: names, ready flags, chat; everyone ready (or the host says so) -> 5 s countdown
## - every machine builds the same office from one shared seed; the server runs tung,
##   the calls, catches, escapes and the end of the round; each player sends its own movement
## Every RPC lives on this autoload (/root/Net), so node paths always match on all peers.

const VERSION = "sahur-mp-9"
const PORT = 7777
const DISCOVERY_PORT = 7778
const MAX_PLAYERS = 8
const COUNTDOWN = 5
const SEND_HZ = 30.0
const ENEMY_HZ = 20.0
# a peer is only given up on after this long without an answer (a slow load, a phone that
# paused, a relay that blinked must not throw anyone out); a clean quit is still seen at once
const PEER_TIMEOUT = [64, 20000, 60000]
# checkpoints: every sector's door. One operative down comes back in at the door of the deepest
# sector after a while (LevelBase.revive_after), as long as anybody still stands. The whole team
# down: hush sends everybody back to that door (the sector starts over, points go back to what
# they were there) - as often as it takes for one operative alone, TEAM_CONTINUES times for a
# team; after that the round is over.
const TEAM_CONTINUES = 2
const COLORS = [Color(1.0, 0.78, 0.25), Color(0.35, 0.8, 1.0), Color(1.0, 0.45, 0.4), Color(0.55, 1.0, 0.5),
	Color(0.85, 0.6, 1.0), Color(1.0, 0.65, 0.85), Color(0.92, 0.92, 0.92), Color(0.4, 1.0, 0.85)]

signal players_changed
signal message(text)              # lobby / connection status line
signal chat(text)                 # "name: text"
signal countdown(n)               # seconds left; 0 = go; -1 = cancelled
signal servers_changed
signal failed(reason)

enum { OFFLINE, CONNECTING, LOBBY, PLAYING }

var state = OFFLINE
var dedicated = false
var server_name = "sahur"
var players = {}                  # id -> {name, color, ready, alive, escaped, in_game, sector}
var round_seed = 0
var seed_override = -1             # recordings / tests: build this map instead of a random one
var level_id = "0"                # the sector a run starts in (always 0; --level= for testing)
var wave = 0                      # the deepest sector anyone has reached this run
var world = null                  # the running World (set by world.gd)
var found = {}                    # LAN servers: ip -> {name, players, max, playing, t}
var chat_log = []
var last_error = ""
var counting = -1                 # countdown seconds left (-1 = not counting)
var room_code = ""                # the online room's code (room.gd): anyone, any network
var room                          # room.gd

var _peer: NetworkedMultiplayerENet
var _my_name = ""
var _count_t = 0.0
var _beacon: PacketPeerUDP
var _beacon_t = 0.0
var _listen: PacketPeerUDP
var _send_t = 0.0
var _enemy_t = 0.0
var _end_t = -1.0
var ping_ms = -1                  # client: round trip to the host
var continues_left = -1           # team wipes hush can still undo this run (-1: no limit)
var pending_note = ""             # shown once the world is up (why we are back at a door)
var _cp_points = {}               # id -> points when the team got to the current door
var cp_part = 0                   # server: how far into the deepest sector (sector 4: the job)
var _run_part = 0
var _dead_since = {}
var _revive_poll = 1.0
var _cont_t = -1.0
var _run_level = "0"              # where this run began (a lost run starts there again)
var _ping_t = 0.0


func _ready() -> void:
	pause_mode = Node.PAUSE_MODE_PROCESS
	Game.trace("net")
	process_priority = 100        # after every other script: flush what they sent this frame
	room = load("res://scripts/room.gd").new()
	room.name = "Room"
	add_child(room)
	room.connect("room_open", self, "_on_room_open")
	room.connect("ready_local", self, "_on_room_ready")
	room.connect("room_failed", self, "_on_room_failed")
	get_tree().connect("network_peer_connected", self, "_on_peer_connected")
	get_tree().connect("network_peer_disconnected", self, "_on_peer_disconnected")
	get_tree().connect("connected_to_server", self, "_on_connected")
	get_tree().connect("connection_failed", self, "_on_connection_failed")
	get_tree().connect("server_disconnected", self, "_on_server_disconnected")


# ------------------------------------------------------------------ helpers
func active() -> bool:
	return state != OFFLINE and _peer != null and get_tree().network_peer != null


func is_server() -> bool:
	return active() and get_tree().is_network_server()


func my_id() -> int:
	return get_tree().get_network_unique_id() if get_tree().network_peer else 1


func pname(id: int) -> String:
	return players[id].name if players.has(id) else "operative"


func pcolor(id: int) -> Color:
	return players[id].color if players.has(id) else Color(1, 1, 1)


## The suit an operative wears (the shop's skins), and the colour of its torch.
func pskin(id: int) -> String:
	if not active():
		return Wallet.skin
	return str(players[id].get("skin", "default")) if players.has(id) else "default"


func ptorch(id: int) -> String:
	if not active():
		return Wallet.torch
	return str(players[id].get("torch", "default")) if players.has(id) else "default"


## An item this operative brought into the run and has not used yet (server's word).
func has_item(id: int, item: String) -> bool:
	if not active():
		return Wallet.has_item(item)
	return players.has(id) and int(players[id].get("run", {}).get(item, 0)) > 0


## Players taking part in the current round, in a stable order (spawn slots).
func round_ids() -> Array:
	var ids = []
	for id in players:
		if players[id].in_game:
			ids.append(id)
	ids.sort()
	return ids


func local_ips() -> Array:
	var out = []
	for a in IP.get_local_addresses():
		if a.find(":") < 0 and not a.begins_with("127.") and not a.begins_with("169.254"):
			out.append(a)
	return out


func _new_player(n: String, look := {}) -> Dictionary:
	var used = []
	for id in players:
		used.append(players[id].cidx)
	var ci = 0
	while ci in used and ci < COLORS.size() - 1:
		ci += 1
	var p = {"name": _clean(n), "cidx": ci, "color": COLORS[ci], "ready": false, "alive": true, "escaped": false, "in_game": false, "photo": 0, "photo_of": "", "sector": 0, "points": 0, "photo_best": {},
		"skin": "default", "torch": "default", "items": [], "run": {}, "lucky": {}, "wind_t": -1.0}
	_apply_look(p, look)
	return p


## What an operative wears and brings (from its wallet), checked against the catalog.
func _apply_look(p: Dictionary, look) -> void:
	if typeof(look) != TYPE_DICTIONARY:
		return
	p.skin = Wallet.valid_skin(str(look.get("skin", p.get("skin", "default"))))
	p.torch = Wallet.valid_torch(str(look.get("torch", p.get("torch", "default"))))
	var items = []
	var li = look.get("items", [])
	if typeof(li) == TYPE_ARRAY:
		for it in li:
			if not Wallet.entry("item", str(it)).empty() and not str(it) in items and items.size() < Wallet.MAX_ITEMS:
				items.append(str(it))
	p.items = items


func _clean(n: String) -> String:
	n = n.strip_edges().to_lower()
	if n.length() > 16:
		n = n.substr(0, 16)
	if n == "":
		n = "operative %02d" % (randi() % 90 + 10)
	return n


# ------------------------------------------------------------------ host / join / leave
## Open a lobby: on the LAN (udp 7777) and, online, as a room anyone can join by its code.
func host(name_: String, as_dedicated := false, online := true) -> bool:
	leave(true)
	_peer = NetworkedMultiplayerENet.new()
	if _peer.create_server(PORT, MAX_PLAYERS) != OK:
		last_error = "could not open udp port %d (is another server running?)" % PORT
		emit_signal("failed", last_error)
		_peer = null
		return false
	get_tree().network_peer = _peer
	dedicated = as_dedicated
	server_name = _clean(name_)
	players = {}
	chat_log = []
	if not dedicated:
		players[1] = _new_player(name_, Wallet.look())
	state = LOBBY
	_start_beacon()
	_log("server up · udp %d · %s" % [PORT, ", ".join(PoolStringArray(local_ips()))])
	if online:
		room.open_host(PORT)
		emit_signal("message", "opening the online room…")
	emit_signal("players_changed")
	return true


func _on_room_open(c: String) -> void:
	room_code = c
	_log("online room open · code %s · relay %s" % [c, room.mqtt.url if room.mqtt else ""])
	emit_signal("players_changed")


## Join an online room by its code (from any network).
func join_room(c: String, name_: String) -> void:
	leave(true)
	_my_name = name_
	state = CONNECTING
	emit_signal("message", "looking for room %s…" % c.strip_edges())
	room.open_player(c)


func _on_room_ready(port: int) -> void:
	room_code = room.code
	emit_signal("message", "room %s found · connecting…" % room.code)
	join("127.0.0.1", _my_name, port, true)


func _on_room_failed(reason: String) -> void:
	var was = state
	if room.mode == "" and was != OFFLINE:
		if is_server():
			# the lobby still works on the LAN; only the room is gone
			room_code = ""
			emit_signal("message", reason)
			emit_signal("players_changed")
			return
		leave(true)
		last_error = reason
		if was == PLAYING:
			Game.main_menu()
	emit_signal("failed", reason)


func join(ip: String, name_: String, port := PORT, through_room := false) -> bool:
	leave(true, through_room)
	ip = ip.strip_edges()
	if ip == "":
		emit_signal("failed", "type the host's ip address")
		return false
	_peer = NetworkedMultiplayerENet.new()
	if _peer.create_client(ip, port) != OK:
		emit_signal("failed", "could not start a connection")
		_peer = null
		return false
	get_tree().network_peer = _peer
	_my_name = name_
	dedicated = false
	players = {}
	chat_log = []
	state = CONNECTING
	if not through_room:
		emit_signal("message", "connecting to %s…" % ip)
	return true


func leave(silent := false, keep_room := false) -> void:
	_stop_beacon()
	if not keep_room:
		room.close()
		room_code = ""
	# Never free the peer here: this often runs inside one of its own signals.
	var np = get_tree().network_peer
	if np:
		call_deferred("_drop_peer", np)
	_peer = null
	state = OFFLINE
	players = {}
	counting = -1
	_end_t = -1.0
	world = null
	if not silent:
		Game.main_menu()


func _drop_peer(np) -> void:
	if np is NetworkedMultiplayerENet:
		np.close_connection()
	if get_tree().network_peer == np:
		get_tree().network_peer = null


func _on_connected() -> void:
	_patient(1)
	ping_ms = -1
	rpc_id(1, "_hello", _my_name, VERSION, Wallet.look())


## Give this peer a long time before calling it gone (see PEER_TIMEOUT).
func _patient(id: int) -> void:
	if _peer:
		_peer.set_peer_timeout(id, PEER_TIMEOUT[0], PEER_TIMEOUT[1], PEER_TIMEOUT[2])


func _on_connection_failed() -> void:
	var via_room = room.mode == "player"
	leave(true)
	emit_signal("failed", "could not connect through the online room (try again)" if via_room else "could not reach the server (wrong ip, or udp %d blocked?)" % PORT)


func _on_server_disconnected() -> void:
	var was_playing = state == PLAYING
	leave(true)
	last_error = "lost the connection to the host (it closed, or the connection dropped)"
	if was_playing:
		Game.main_menu()
	emit_signal("failed", last_error)


func _on_peer_connected(id: int) -> void:
	if is_server():
		_patient(id)


func _on_peer_disconnected(id: int) -> void:
	if not is_server() or not players.has(id):
		return
	var n = players[id].name
	players.erase(id)
	_say("%s left" % n)
	_sync()
	if state == PLAYING:
		rpc("_ev", "left", [id])
		_ev("left", [id])
		_check_round_end()
	_check_start()


# ------------------------------------------------------------------ lobby (server side)
remote func _hello(name_: String, version: String, look := {}) -> void:
	var id = get_tree().get_rpc_sender_id()
	if version != VERSION:
		rpc_id(id, "_kicked", "this server runs another version of sahur")
		return
	if players.size() >= MAX_PLAYERS:
		rpc_id(id, "_kicked", "server full")
		return
	players[id] = _new_player(name_, look)
	rpc_id(id, "_welcome", server_name, state == PLAYING, chat_log)
	_say("%s joined" % players[id].name)
	_sync()
	_check_start()


remote func _ready_req(r: bool) -> void:
	_set_ready(get_tree().get_rpc_sender_id(), r)


## A new suit, torch or items, chosen in the lobby.
remote func _look_req(look: Dictionary) -> void:
	var id = get_tree().get_rpc_sender_id()
	if players.has(id) and state == LOBBY:
		_apply_look(players[id], look)
		_sync()


## The wardrobe closed: tell the lobby what you wear now.
func send_look() -> void:
	if not active() or dedicated:
		return
	if is_server():
		if players.has(my_id()) and state == LOBBY:
			_apply_look(players[my_id()], Wallet.look())
			_sync()
	else:
		rpc_id(1, "_look_req", Wallet.look())


remote func _chat_req(t: String) -> void:
	var id = get_tree().get_rpc_sender_id()
	_chat_all("%s: %s" % [pname(id), t.substr(0, 120).to_lower()])


func _set_ready(id: int, r: bool) -> void:
	if not players.has(id) or state != LOBBY:
		return
	players[id].ready = r
	_sync()
	_check_start()


func _sync() -> void:
	if is_server():
		rpc("_players", players, state == PLAYING, level_id, cp_part)
	emit_signal("players_changed")


func level_name(l := "") -> String:
	l = level_id if l == "" else l
	return "%s · %s" % [Game.INFO.get(l, {}).get("title", "sector " + l), Game.INFO.get(l, {}).get("name", "?")]


func _say(t: String) -> void:
	_chat_all("· " + t)
	_log(t)


func _chat_all(t: String) -> void:
	chat_log.append(t)
	if chat_log.size() > 40:
		chat_log.pop_front()
	rpc("_chat", t)
	emit_signal("chat", t)


## Everyone ready -> countdown. Someone un-readies or joins -> cancel.
func _check_start() -> void:
	if not is_server() or state != LOBBY:
		return
	var all_ready = players.size() > 0
	for id in players:
		if not players[id].ready:
			all_ready = false
	if all_ready and counting < 0:
		_begin_countdown()
	elif not all_ready and counting >= 0:
		counting = -1
		rpc("_countdown", -1)
		_countdown(-1)


## Host button: start now, no matter who is ready.
func force_start() -> void:
	if is_server() and state == LOBBY and players.size() > 0 and counting < 0:
		_begin_countdown()


func _begin_countdown() -> void:
	counting = COUNTDOWN
	_count_t = 1.0
	rpc("_countdown", counting)
	_countdown(counting)


## A round: from the lobby (cont = false), or the team back at a door after a wipe (cont: the
## same map, points as they were when the team got to that door).
func _start_round(cont := false, note := "") -> void:
	randomize()
	if not cont:
		round_seed = seed_override if seed_override >= 0 else randi() % 2000000000
		continues_left = -1 if players.size() <= 1 else TEAM_CONTINUES
		_run_level = level_id
		_run_part = cp_part
	wave = int(max(0, Game.LEVELS.find(level_id)))
	for id in players:
		players[id].sector = wave
		players[id].alive = true
		players[id].escaped = false
		players[id].in_game = true
		players[id].ready = false
		if not cont:
			players[id].photo = 0
			players[id].photo_of = ""
			players[id].points = 0
			players[id].photo_best = {}
			# the items each operative brought: one use each, for the whole run
			var run = {}
			for it in players[id].get("items", []):
				run[it] = 1
			players[id].run = run
			players[id].lucky = {}
		else:
			players[id].points = int(_cp_points.get(id, players[id].get("points", 0)))
		players[id].wind_t = -1.0
	_checkpoint_points()
	_dead_since = {}
	state = PLAYING
	_end_t = -1.0
	_cont_t = -1.0
	_log("round %s · %s · seed %d · %d operatives" % ["back at the door" if cont else "start", level_name(), round_seed, players.size()])
	rpc("_round_start", round_seed, players, level_id, note, continues_left, not cont)
	_round_start(round_seed, players, level_id, note, continues_left, not cont)


func _checkpoint_points() -> void:
	_cp_points = {}
	for id in players:
		_cp_points[id] = int(players[id].get("points", 0))


# ------------------------------------------------------------------ lobby (client side)
remote func _kicked(reason: String) -> void:
	leave(true)
	emit_signal("failed", reason)


remote func _welcome(sname: String, playing: bool, log_: Array) -> void:
	server_name = sname
	state = LOBBY
	chat_log = log_
	emit_signal("message", "round in progress · you'll join the next one" if playing else "")
	emit_signal("players_changed")


remote func _players(p: Dictionary, _playing: bool, lvl := "0", part := 0) -> void:
	players = p
	level_id = lvl
	cp_part = part
	emit_signal("players_changed")


remote func _chat(t: String) -> void:
	chat_log.append(t)
	if chat_log.size() > 40:
		chat_log.pop_front()
	emit_signal("chat", t)


remote func _countdown(n: int) -> void:
	counting = n
	emit_signal("countdown", n)
	if n > 0 and not dedicated:
		Audio.play("ui_click", -4.0, 1.0 + (COUNTDOWN - n) * 0.06)


remote func _round_start(seed_: int, p: Dictionary, lvl := "0", note := "", cont_left := -1, fresh := true) -> void:
	players = p
	if fresh and not dedicated and players.has(my_id()) and players[my_id()].in_game:
		Wallet.start_run()          # a new run: the items you brought are spent now
	round_seed = seed_
	level_id = lvl
	pending_note = note
	continues_left = cont_left
	counting = -1
	state = PLAYING
	emit_signal("countdown", 0)
	var me = my_id()
	if dedicated or (players.has(me) and players[me].in_game):
		Game.forced_seed = seed_
		Game.brain_cells = 100.0
		Game.current_level = lvl if Game.INFO.has(lvl) else "0"
		get_tree().paused = false
		get_tree().change_scene("res://scenes/world.tscn")


func set_ready(r: bool) -> void:
	if is_server():
		_set_ready(my_id(), r)
	elif active():
		rpc_id(1, "_ready_req", r)


func say(t: String) -> void:
	t = t.strip_edges()
	if t == "" or not active():
		return
	if is_server():
		_chat_all("%s: %s" % [pname(my_id()) if not dedicated else "server", t.to_lower()])
	else:
		rpc_id(1, "_chat_req", t)


# ------------------------------------------------------------------ round (in game)
## Local player -> everyone: position, yaw, pitch, flags (1 crouch, 2 moving).
func send_state(pos: Vector3, yaw: float, pitch: float, flags: int) -> void:
	if active():
		rpc_unreliable("_ps", pos, yaw, pitch, flags, OS.get_ticks_msec() & 0xffff)


remote func _ps(pos: Vector3, yaw: float, pitch: float, flags: int, t: int) -> void:
	if world:
		world.net_player_state(get_tree().get_rpc_sender_id(), pos, yaw, pitch, flags, t)


remote func _es(idx: int, pos: Vector3, yaw: float, st: int, t: int) -> void:
	if world:
		world.net_enemy_state(idx, pos, yaw, st, t)


## Round trip to the host, measured once a second (shown in the hud, logged by the tests).
remote func _ping_q(t: int) -> void:
	rpc_unreliable_id(get_tree().get_rpc_sender_id(), "_ping_a", t)


remote func _ping_a(t: int) -> void:
	var r = OS.get_ticks_msec() - t
	if r >= 0 and r < 10000:
		ping_ms = r if ping_ms < 0 else int(round(lerp(ping_ms, r, 0.35)))


## Server -> everyone: a game event. Also runs locally on the server.
func event(type: String, args := []) -> void:
	if is_server():
		rpc("_ev", type, args)
		_ev(type, args)


remote func _ev(type: String, args: Array) -> void:
	match type:
		"died":
			if players.has(args[0]):
				players[args[0]].alive = false
				# second wind: back up on your own, once (the server counts it down)
				if int(players[args[0]].get("run", {}).get("wind", 0)) > 0:
					players[args[0]].run.erase("wind")
					players[args[0]].wind_t = 6.5
					if args[0] == my_id():
						Wallet.use_item("wind")
		"escaped":
			if players.has(args[0]):
				players[args[0]].escaped = true
		"advanced":
			if players.has(args[0]):
				players[args[0]].sector = args[1]
		"revived":
			if players.has(args[0]):
				players[args[0]].alive = true
				players[args[0]].sector = args[1]
				players[args[0]].wind_t = -1.0
				if args[0] == my_id() and args.size() > 2 and args[2] == "wind":
					Wallet.use_item("wind")       # (if the "died" above did not already)
		"points":
			if players.has(args[0]):
				players[args[0]].points = args[1]
		"left":
			pass
	if world:
		world.net_event(type, args)
	if is_server() and (type == "died" or type == "escaped"):
		_check_round_end()


## Server: operative id moves on into sector `to` (through its door, or the void drops them in).
func advance_to(id: int, to: int) -> void:
	if not players.has(id) or to >= Game.LEVELS.size():
		return
	if to > wave:
		# a new wave: the sector wakes up, and hush sends the dead back in
		wave = to
		_checkpoint_points()
		event("wave", [to])
		for pid in round_ids():
			if not players[pid].alive and not players[pid].escaped:
				_log("%s revived in sector %d" % [players[pid].name, to])
				event("revived", [pid, to])
	_log("%s → sector %d (wave %d)" % [players[id].name, to, wave])
	event("advanced", [id, to])


## Client -> server requests.
func request(type: String, args := []) -> void:
	if not active():
		return
	if is_server():
		_handle(my_id(), type, args)
	else:
		# where I stand, exactly, first (same reliable channel: it gets there before the
		# request), so "is it next to the tape / the key / the anchor?" is judged on where I
		# am, not where the server last drew me
		if world and world.player and not world.my_out:
			rpc_id(1, "_here", world.player.global_transform.origin)
		rpc_id(1, "_req", type, args)


remote func _here(pos: Vector3) -> void:
	if world:
		world.net_snap(get_tree().get_rpc_sender_id(), pos)


remote func _req(type: String, args: Array) -> void:
	_handle(get_tree().get_rpc_sender_id(), type, args)


func _handle(id: int, type: String, args: Array) -> void:
	if not players.has(id) or state != PLAYING:
		return
	var p = players[id]
	# every request goes to the sector that operative is in
	var lv = world.level_of(id) if world else null
	var last = Game.LEVELS.size() - 1
	match type:
		"shout":
			event("shout", [id])
			if lv and lv.has_method("on_shout"):
				lv.on_shout(id)
		"died":
			if p.alive and not p.escaped:
				event("died", [id, args[0] if args.size() > 0 else ""])
		"photo":
			if args.size() > 1 and int(args[1]) > int(p.get("photo", 0)):
				p.photo = int(args[1])
				p.photo_of = str(args[0])
			if world and args.size() > 1:
				world.photo_scored(id, str(args[0]), int(args[1]), int(args[2]) if args.size() > 2 else -1)
		"cheat_missions":
			# test servers only (started with --cheat-missions): finish this sector's missions
			if "--cheat-missions" in OS.get_cmdline_args() and lv:
				for m in lv.missions:
					lv.mission_set(m.id, m.goal, id)
		"door":
			# open the sliding door of the sector you are in (if that sector lets you)
			var s = int(args[0]) if args.size() > 0 else -1
			var locked = lv and lv.has_method("exit_locked") and lv.exit_locked()
			if p.alive and not p.escaped and s == int(p.sector) and not locked:
				event("door", [s])
		"advance":
			# through the exit door into the next sector
			var from = int(args[0]) if args.size() > 0 else -1
			var locked = lv and lv.has_method("exit_locked") and lv.exit_locked()
			if not p.alive or p.escaped or locked or from != int(p.sector) or from >= last:
				return
			advance_to(id, from + 1)
		"escaped":
			var locked = lv and lv.has_method("exit_locked") and lv.exit_locked()
			if p.alive and not p.escaped and not locked and int(p.sector) >= last:
				event("escaped", [id])
		"item":
			# flare / decoy / cell: spend it (once) and tell everybody where
			var it = str(args[0]) if args.size() > 0 else ""
			if p.alive and not p.escaped and int(p.get("run", {}).get(it, 0)) > 0:
				p.run[it] = int(p.run[it]) - 1
				event("item", [id, it, args[1] if args.size() > 1 else Vector3.ZERO, int(p.sector)])
		_:
			if lv and lv.has_method("on_request"):
				lv.on_request(id, type, args)


## Server: second winds counting down; at zero that operative gets back up at the door.
func _wind_step(delta: float) -> void:
	for id in round_ids():
		var p = players[id]
		if float(p.get("wind_t", -1.0)) > 0.0:
			p.wind_t -= delta
			if p.wind_t <= 0.0:
				p.wind_t = -1.0
				if not p.alive and not p.escaped:
					_log("%s: second wind" % p.name)
					event("revived", [id, int(p.sector), "wind"])


## Server: points for an operative (photos, missions).
func award(id: int, pts: int, why: String) -> void:
	if not is_server() or not players.has(id) or pts <= 0:
		return
	players[id].points = int(players[id].get("points", 0)) + pts
	event("points", [id, players[id].points, pts, why])


## Server: a brainrot reached a player.
func catch(id: int, msg: String, killer := "tung", enemy_idx := -1) -> void:
	if is_server() and players.has(id) and players[id].alive and not players[id].escaped:
		event("died", [id, msg, killer, enemy_idx])


## Server: an operative who has been down a while comes back in at the door of the deepest
## sector, if anybody is still standing (otherwise _check_round_end decides).
func _revive_step(delta: float) -> void:
	_revive_poll -= delta
	if _revive_poll > 0.0:
		return
	_revive_poll = 1.0
	var standing = false
	for id in players:
		var p = players[id]
		standing = standing or (p.in_game and p.alive and not p.escaped)
	var lv = world.levels[int(clamp(wave, 0, world.levels.size() - 1))] if not world.levels.empty() else null
	var after = float(lv.revive_after) if lv else 25.0
	var now = OS.get_ticks_msec() / 1000.0
	for id in round_ids():
		var p = players[id]
		if p.alive or p.escaped:
			_dead_since.erase(id)
			continue
		if not _dead_since.has(id):
			_dead_since[id] = now
		elif standing and now - _dead_since[id] >= after:
			_dead_since.erase(id)
			_log("%s back in at the door of sector %d" % [p.name, wave])
			event("revived", [id, wave])


func _check_round_end() -> void:
	if not is_server() or state != PLAYING:
		return
	for id in players:
		var p = players[id]
		if p.in_game and (p.alive or float(p.get("wind_t", -1.0)) > 0.0) and not p.escaped:
			return
	if world and world.has_method("round_hold") and world.round_hold():
		return            # the sector sends everybody back in (the boss fight)
	var anyone_out = false
	for id in players:
		anyone_out = anyone_out or (players[id].in_game and players[id].escaped)
	if not anyone_out and continues_left != 0:
		# nobody made it, but hush has another team: back to the door of the deepest sector
		if _cont_t < 0.0:
			if continues_left > 0:
				continues_left -= 1
			_cont_t = 9.0
			event("team_down", [wave, continues_left])
		return
	if _end_t < 0.0:
		_end_t = 5.0


func _end_round() -> void:
	var res = []
	var anyone_out = false
	for id in round_ids():
		var p = players[id]
		var where = "sector %d" % int(p.get("sector", 0))
		res.append([p.name, "made it out" if p.escaped else "became rot in " + where, p.cidx, p.get("photo", 0), p.get("photo_of", ""), int(p.get("points", 0))])
		anyone_out = anyone_out or p.escaped
	if anyone_out:
		# the run is over, somebody got out: the next one starts at the beginning
		level_id = "0"
		cp_part = 0
	else:
		# nobody made it: the lobby keeps the checkpoint. The next round starts at the door of the
		# deepest sector the team reached (and, in jupiter, at the job it was on)
		level_id = Game.LEVELS[int(clamp(wave, 0, Game.LEVELS.size() - 1))]
		if level_id != "4":
			cp_part = 0
	_log("round over · deepest sector %d · %s" % [wave, "someone made it out" if anyone_out else "nobody made it out"])
	for id in players:
		players[id].in_game = false
	rpc("_round_over", res)
	_round_over(res)


remote func _round_over(res: Array) -> void:
	if world:
		world.net_round_over(res)
	else:
		back_to_lobby()


func back_to_lobby() -> void:
	if not active():
		Game.main_menu()
		return
	state = LOBBY
	world = null
	for id in players:
		players[id].in_game = false
	get_tree().paused = false
	if dedicated:
		get_tree().change_scene("res://scenes/server.tscn")
	else:
		Game.main_menu()
	if is_server():
		_sync()


# ------------------------------------------------------------------ ticking
var _auto_t = 2.0


func _physics_process(delta: float) -> void:
	if not active():
		return
	if dedicated and state == LOBBY and "--autostart" in OS.get_cmdline_args():
		# debug: a pretend operative and an immediate round, no client needed
		_auto_t -= delta
		if _auto_t <= 0.0 and not players.has(99):
			players[99] = _new_player("bot")
			_start_round()
	if is_server():
		if counting > 0:
			_count_t -= delta
			if _count_t <= 0.0:
				_count_t = 1.0
				counting -= 1
				if counting <= 0:
					counting = -1
					_start_round()
				else:
					rpc("_countdown", counting)
					_countdown(counting)
		if _end_t > 0.0:
			_end_t -= delta
			if _end_t <= 0.0:
				_end_t = -1.0
				_end_round()
		if _cont_t > 0.0:
			_cont_t -= delta
			if _cont_t <= 0.0:
				_cont_t = -1.0
				level_id = Game.LEVELS[int(clamp(wave, 0, Game.LEVELS.size() - 1))]
				var t = Game.INFO.get(level_id, {}).get("title", "")
				var note = "hush sent you back to the door of %s." % t if players.size() <= 1 else ("hush sent the team back to the door of %s.   %s" % [t, "last chance." if continues_left == 0 else "%d more time%s." % [continues_left, "" if continues_left == 1 else "s"]])
				_start_round(true, note)
		if state == PLAYING and world:
			_revive_step(delta)
			_wind_step(delta)
		if state == PLAYING and world:
			_enemy_t -= delta
			if _enemy_t <= 0.0:
				_enemy_t = 1.0 / ENEMY_HZ
				var i = 0
				for e in world.net_enemies():
					rpc_unreliable("_es", i, e.global_transform.origin, e.rotation.y, e.net_state(), OS.get_ticks_msec() & 0xffff)
					i += 1
		_beacon_t -= delta
		if _beacon and _beacon_t <= 0.0:
			_beacon_t = 1.0
			var info = {"g": "sahur", "v": VERSION, "n": server_name, "p": players.size(), "m": MAX_PLAYERS, "s": state == PLAYING, "port": PORT}
			_beacon.put_packet(to_json(info).to_utf8())
	if active() and not is_server() and (state == LOBBY or state == PLAYING):
		_ping_t -= delta
		if _ping_t <= 0.0:
			_ping_t = 1.0
			rpc_unreliable_id(1, "_ping_q", OS.get_ticks_msec())
	if state == PLAYING and world and world.player:
		_send_t -= delta
		if _send_t <= 0.0:
			_send_t = 1.0 / SEND_HZ
			world.send_local_state()


func _process(_d: float) -> void:
	# a second network poll at the very end of the frame: what the game sent goes out now, not
	# next frame, and what arrived meanwhile is handled now (the room's proxy runs right after)
	var np = get_tree().network_peer
	if np and np.get_connection_status() != NetworkedMultiplayerPeer.CONNECTION_DISCONNECTED:
		get_tree().multiplayer.poll()
	if _listen:
		var changed = false
		while _listen.get_available_packet_count() > 0:
			var pkt = _listen.get_packet()
			var ip = _listen.get_packet_ip()
			var r = JSON.parse(pkt.get_string_from_utf8())
			if r.error == OK and typeof(r.result) == TYPE_DICTIONARY and r.result.get("g") == "sahur":
				var d = r.result
				found[ip] = {"name": str(d.get("n", "sahur")), "players": int(d.get("p", 0)), "max": int(d.get("m", MAX_PLAYERS)),
					"playing": bool(d.get("s", false)), "same": d.get("v") == VERSION, "t": OS.get_ticks_msec()}
				changed = true
		for ip in found.keys():
			if OS.get_ticks_msec() - found[ip].t > 4000:
				found.erase(ip)
				changed = true
		if changed:
			emit_signal("servers_changed")


# ------------------------------------------------------------------ LAN discovery
func _start_beacon() -> void:
	_beacon = PacketPeerUDP.new()
	_beacon.set_broadcast_enabled(true)
	_beacon.set_dest_address("255.255.255.255", DISCOVERY_PORT)
	_beacon_t = 0.0


func _stop_beacon() -> void:
	if _beacon:
		_beacon.close()
	_beacon = null


func start_discovery() -> void:
	stop_discovery()
	_listen = PacketPeerUDP.new()
	if _listen.listen(DISCOVERY_PORT) != OK:
		_listen = null
	found = {}


func stop_discovery() -> void:
	if _listen:
		_listen.close()
	_listen = null


func _log(t: String) -> void:
	print("[sahur-net] ", t)
	emit_signal("message", t if dedicated else "")

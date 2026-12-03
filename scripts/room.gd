extends Node
## Online rooms: play with anyone, on any network, by a 6-digit room code. No port forwarding,
## no VPN, no server of your own.
##
## The game's own multiplayer (ENet, the same as on a LAN) is carried between two little UDP
## proxies, one on each machine:
##   host:   its ENet server listens as usual; for every remote player the room opens a local UDP
##           socket to it, and ferries that player's datagrams to and from them
##   player: a local UDP port stands in for the host; its ENet client connects there, and the
##           room ferries the datagrams to and from the host
## Two ways across:
##   direct  straight from one machine to the other over UDP. Each side gathers the addresses it
##           can be reached on: its LAN ones, its IPv6 ones (no NAT there: phones on 4G/5G
##           usually have one), a port its router opened for it (UPnP), and what public STUN
##           servers see. The two swap them through the relay and both fire small probes at
##           each other until the NATs let them through ("hole punching"). One side with UPnP
##           or both with IPv6 is enough, whatever NAT the other is behind; nothing in between,
##           so the lag is the plain ping between the two machines. The host listens on udp
##           WAN_PORT when it can: forwarded by hand on a router without UPnP, it is a way in too.
##   relay   a public MQTT broker over a secure WebSocket (mqtt.gd), which crosses every router and
##           firewall that lets the web through. Always there: the way in, and the fallback
##           whenever the direct path is not (yet) working or goes quiet.
## The relay never ends a game: if the connection to it drops, the room reconnects to the same
## broker under the same code, and play goes on over the direct path meanwhile.
## The code: its first digit names the relay the room is on, the other five are random. The room
## announces itself (retained) under its code, so a code is checked (exists? same version?)
## before anyone connects.
## Relays: the public brokers below, in order; or your own (a file user://relay.txt with one
## wss:// url, or the command line --relay=wss://...). --nodirect turns the direct path off;
## --stun=host:port asks that STUN server instead of the public ones; --noupnp leaves the router.

signal room_open(code)        # host: the room is open, this is its code
signal ready_local(port)      # player: connect ENet to 127.0.0.1:port
signal room_info(info)        # player: what the code points to {n, p, m, s, v}
signal room_failed(reason)

const NS = "sahur-rot/r1/"
const BROKERS = [
	"wss://broker.emqx.io:8084/mqtt",
	"wss://broker.hivemq.com:8884/mqtt",
	"wss://test.mosquitto.org:8081/mqtt",
]
const STUN = [["stun.l.google.com", 19302], ["stun1.l.google.com", 19302], ["stun.cloudflare.com", 3478]]
const FLUSH = 0.025          # relay: datagrams are batched this long
const IDLE = 150.0           # host: a player silent this long is gone
const DIRECT_STALE = 2500    # ms without a packet on the direct path: back to the relay
const MAGIC = "s67"
const RETRY_MAX = 8.0
const WAN_PORT = 7779        # the host's direct port (udp), when free
const UPNP_LEASE = 7200      # s; renewed while the room is open

var mode = ""          # "" · "host" · "player"
var code = ""
var mqtt
var no_direct = false
var _host_port = 7777
var _cid = ""
var _token = ""
var _socks = {}        # host: player id -> {sock, out, seen, token, cands, direct, dseen, sent}
var _local: PacketPeerUDP
var _local_port = 0
var _enet_port = -1
var _out = []
var _flush_t = 0.0
var _info_t = 0.0
var _check_t = -1.0
var _got_info = false
var _joined = false    # player: ENet is on its way (from then on a lost relay is not fatal)
var _url = ""          # the relay this room lives on
var _retry_t = -1.0
var _retry_wait = 1.0
# the direct path
var _wan: PacketPeerUDP
var _wan_port = 0
var _cands = []        # my addresses ("ip:port"): LAN, and as STUN sees me
var _stun_q = []       # [resolver id, port]
var _stun_addrs = []   # [ip, port]
var _stun_t = 0.0
var _stun_tries = 0
var _txid = PoolByteArray()
var _peer_cands = []   # player: the host's addresses
var _direct = ""       # player: the host, on the direct path
var _dseen = 0
var _dsent = 0
var _probe_t = 0.0
var _cand_t = 0.0
var _cand_dirty = false
var _have_v6 = false   # this machine has a public IPv6 address (else IPv6 candidates are no use)
var _upnp_thread: Thread = null
var _upnp_gen = 0      # which opening of the socket a finished upnp job belongs to
var _upnp_port = 0     # mapped on the router right now
var _upnp_t = 0.0      # until the mapping is renewed
var _upnp_said = ""    # the router's answer, for the log
var _upnp_obj = null   # the router found by the last search (to give the port back quickly)
var _old_threads = []  # finished or finishing jobs, joined in _process


func brokers() -> Array:
	for a in OS.get_cmdline_args():
		if a.begins_with("--relay="):
			return [a.substr(8)]
	var f = File.new()
	if f.open("user://relay.txt", File.READ) == OK:
		var u = f.get_line().strip_edges()
		f.close()
		if u.begins_with("ws://") or u.begins_with("wss://"):
			return [u]
	return BROKERS


func _new_mqtt() -> void:
	mqtt = load("res://scripts/mqtt.gd").new()
	add_child(mqtt)
	mqtt.connect("connected", self, "_on_up")
	mqtt.connect("failed", self, "_on_mqtt_failed")
	mqtt.connect("message", self, "_on_msg")
	mqtt.connect("closed", self, "_on_mqtt_closed")


func close() -> void:
	if mqtt:
		if mode == "host" and code != "" and mqtt.is_up:
			mqtt.publish(NS + code + "/info", PoolByteArray(), true)     # the room is gone
		mqtt.close()
		mqtt.queue_free()
	mqtt = null
	for k in _socks:
		_socks[k].sock.close()
	_socks = {}
	if _local:
		_local.close()
	_local = null
	if _wan:
		_wan.close()
	_wan = null
	_upnp_gen += 1
	if _upnp_port > 0:
		_upnp_run("_upnp_unmap", [_upnp_port, _upnp_obj])
	_upnp_port = 0
	_upnp_t = 0.0
	_enet_port = -1
	_out = []
	mode = ""
	code = ""
	_url = ""
	_check_t = -1.0
	_retry_t = -1.0
	_got_info = false
	_joined = false
	_cands = []
	_stun_q = []
	_stun_addrs = []
	_peer_cands = []
	_direct = ""


## How this machine reaches the other side right now ("direct" / "relay"), for the hud.
func path() -> String:
	if mode == "player":
		return "direct" if _direct_alive() else "relay"
	if mode == "host":
		var d = 0
		for k in _socks:
			d += 1 if _s_direct(_socks[k]) else 0
		return "%d/%d direct" % [d, _socks.size()] if _socks.size() > 0 else ""
	return ""


# ------------------------------------------------------------------ host
func open_host(enet_port: int) -> void:
	close()
	mode = "host"
	_host_port = enet_port
	_wan_open()
	_new_mqtt()
	mqtt.open(brokers())


# ------------------------------------------------------------------ player
func open_player(c: String) -> void:
	close()
	c = c.strip_edges().replace(" ", "").replace("-", "")
	if c.length() != 6 or not c.is_valid_integer():
		emit_signal("room_failed", "a room code has 6 digits")
		return
	mode = "player"
	code = c
	randomize()
	_cid = "%08x" % (randi() & 0x7fffffff)
	_token = "%08x" % (randi() & 0x7fffffff)
	var bl = brokers()
	var i = int(c.substr(0, 1)) - 1
	_new_mqtt()
	mqtt.open([bl[i]] if bl == BROKERS and i >= 0 and i < bl.size() else bl)


# ------------------------------------------------------------------ relay events
func _on_up(url: String) -> void:
	var again = _url != ""
	_url = url
	_retry_wait = 1.0
	if mode == "host":
		if code == "":
			var i = max(0, BROKERS.find(url))
			code = str(i + 1) + "%05d" % (randi() % 100000)
		mqtt.subscribe(NS + code + "/up/+")
		_publish_info()
		if not again:
			emit_signal("room_open", code)
		else:
			print("[sahur-net] back on the online relay · room %s" % code)
	elif mode == "player":
		mqtt.subscribe(NS + code + "/info")
		mqtt.subscribe(NS + code + "/down/" + _cid)
		if not _got_info:
			_check_t = 6.0
		elif _wan:
			_send_cands()


func _on_mqtt_failed(reason: String) -> void:
	if _url != "" and (mode == "host" or _joined):
		_retry_later()        # it was up before: keep trying, the game goes on
		return
	var m = mode
	close()
	emit_signal("room_failed", "could not reach the online relay (%s). check your internet." % reason if m != "" else reason)


## The relay dropped us (it happens: public brokers cut connections, wi-fi blinks). Not the end
## of anything: come back to the same relay, under the same code.
func _on_mqtt_closed() -> void:
	if mode == "":
		return
	if mode == "player" and not _joined:
		close()
		emit_signal("room_failed", "lost the online relay")
		return
	_retry_later()


func _retry_later() -> void:
	_retry_t = _retry_wait
	_retry_wait = min(_retry_wait * 2.0, RETRY_MAX)
	print("[sahur-net] online relay lost · reconnecting in %d s" % int(_retry_t))


func _on_msg(topic: String, payload: PoolByteArray) -> void:
	if mode == "host":
		var parts = topic.split("/")
		var key = parts[parts.size() - 1]
		if not topic.begins_with(NS + code + "/up/") or key == "":
			return
		var s = _sock_for(key)
		if s == null:
			return
		s.seen = OS.get_ticks_msec()
		if payload.size() > 0 and payload[0] == 2:
			_on_control(payload, key)
			return
		for d in _unpack(payload):
			s.sock.put_packet(d)
	elif mode == "player":
		if topic == NS + code + "/info":
			if payload.size() == 0:
				if not _got_info:
					_fail("no room with that code (it may have closed)")
				return
			var r = JSON.parse(payload.get_string_from_utf8())
			if r.error != OK or typeof(r.result) != TYPE_DICTIONARY:
				return
			var info: Dictionary = r.result
			emit_signal("room_info", info)
			if _got_info:
				return
			_got_info = true
			_check_t = -1.0
			if str(info.get("v", "")) != Net.VERSION:
				_fail("that room runs another version of sahur: everyone needs the same download")
				return
			_local = PacketPeerUDP.new()
			for p in range(7790, 7840):
				if _local.listen(p, "127.0.0.1") == OK:
					_local_port = p
					break
			if _local_port == 0:
				_fail("could not open a local port")
				return
			_wan_open()
			_send_cands()
			_joined = true
			emit_signal("ready_local", _local_port)
		elif payload.size() > 0 and payload[0] == 2:
			_on_control(payload, "")
		elif _local and _enet_port > 0:
			_local.set_dest_address("127.0.0.1", _enet_port)
			for d in _unpack(payload):
				_local.put_packet(d)


## Host: the local socket that stands for player `key` in front of the ENet server.
func _sock_for(key: String):
	var s = _socks.get(key)
	if s == null:
		var sock = PacketPeerUDP.new()
		if sock.listen(0, "127.0.0.1") != OK:
			return null
		sock.set_dest_address("127.0.0.1", _host_port)
		s = {"sock": sock, "out": [], "seen": OS.get_ticks_msec(), "token": "", "cands": [], "direct": "", "dseen": 0, "sent": 0}
		_socks[key] = s
	return s


func _fail(reason: String) -> void:
	close()
	emit_signal("room_failed", reason)


func _publish_info() -> void:
	if mqtt and mqtt.is_up and code != "":
		var info = {"v": Net.VERSION, "n": Net.server_name, "p": Net.players.size(), "m": Net.MAX_PLAYERS, "s": Net.state == Net.PLAYING}
		mqtt.publish(NS + code + "/info", to_json(info).to_utf8(), true)


# ------------------------------------------------------------------ the direct path
## A UDP socket open to the internet (any port in a range: Godot 3 cannot tell which one it got).
func _wan_open() -> void:
	if no_direct or "--nodirect" in OS.get_cmdline_args() or _wan:
		return
	randomize()
	var w = PacketPeerUDP.new()
	if mode == "host" and w.listen(WAN_PORT, "*") == OK:
		_wan = w
		_wan_port = WAN_PORT
	else:
		var base = 47000 + randi() % 2000
		for k in 40:
			if w.listen(base + k * 7, "*") == OK:
				_wan = w
				_wan_port = base + k * 7
				break
	if _wan == null:
		return
	_have_v6 = false
	var v6 = 0
	for a in IP.get_local_addresses():
		if a.find(":") < 0:
			if a != "0.0.0.0" and _cands.size() < 8:
				_cands.append("%s:%d" % [a, _wan_port])
		elif _global_v6(a):
			_have_v6 = true
			if v6 < 3:
				v6 += 1
				_cands.push_front("%s:%d" % [a, _wan_port])
	_upnp_map()
	var servers = STUN
	for a in OS.get_cmdline_args():
		if a.begins_with("--stun="):          # tests: one STUN server of your own (host:port)
			var hp = a.substr(7).split(":")
			servers = [[hp[0], int(hp[1]) if hp.size() > 1 else 3478]]
	for sv in servers:
		var id = IP.resolve_hostname_queue_item(sv[0], IP.TYPE_IPV4)
		if id != IP.RESOLVER_INVALID_ID:
			_stun_q.append([id, sv[1]])
	_txid = PoolByteArray()
	for i in 12:
		_txid.append(randi() % 256)
	_stun_t = 0.2
	_stun_tries = 0


## Tell the other side where I can be reached (player -> host, or host -> one player / all).
func _send_cands(to := "") -> void:
	if mqtt == null or not mqtt.is_up or _wan == null:
		return
	var b = PoolByteArray([2])
	b.append_array(to_json({"c": _cands, "t": _token}).to_utf8())
	if mode == "player":
		mqtt.publish(NS + code + "/up/" + _cid, b)
	elif to != "":
		mqtt.publish(NS + code + "/down/" + to, b)
	else:
		for k in _socks:
			mqtt.publish(NS + code + "/down/" + k, b)


func _on_control(payload: PoolByteArray, key: String) -> void:
	var r = JSON.parse(payload.subarray(1, payload.size() - 1).get_string_from_utf8())
	if r.error != OK or typeof(r.result) != TYPE_DICTIONARY:
		return
	var cands = []
	for c in r.result.get("c", []):
		if typeof(c) == TYPE_STRING and c.find(":") > 0 and cands.size() < 12:
			cands.append(c)
	if mode == "host":
		var s = _socks.get(key)
		if s == null:
			return
		var first = s.token == ""
		s.token = str(r.result.get("t", ""))
		s.cands = cands
		if _wan == null:
			_wan_open()
		if first or not _s_direct(s):
			_send_cands(key)
	else:
		_peer_cands = cands
	_probe_t = 0.0


func _probe(kind: int, cid: String, token: String) -> PoolByteArray:
	var b = PoolByteArray([kind])
	b.append_array((MAGIC + cid + token).to_ascii())
	return b


func _send_wan(addr: String, b: PoolByteArray) -> void:
	var i = addr.find_last(":")
	if i <= 0 or _wan == null or (not _have_v6 and addr.find(":") < i):
		return
	_wan.set_dest_address(addr.substr(0, i), int(addr.substr(i + 1)))
	_wan.put_packet(b)


func _direct_alive() -> bool:
	return _direct != "" and OS.get_ticks_msec() - _dseen < DIRECT_STALE


func _s_direct(s: Dictionary) -> bool:
	return s.direct != "" and OS.get_ticks_msec() - s.dseen < DIRECT_STALE


func _wan_step(delta: float) -> void:
	if _wan == null:
		return
	var now = OS.get_ticks_msec()
	if _upnp_port > 0:
		_upnp_t -= delta
		if _upnp_t <= 0.0:
			_upnp_map()
	# what STUN says we look like from outside
	for q in _stun_q.duplicate():
		var st = IP.get_resolve_item_status(q[0])
		if st == IP.RESOLVER_STATUS_DONE:
			var a = IP.get_resolve_item_address(q[0])
			if a != "":
				_stun_addrs.append([a, q[1]])
			IP.erase_resolve_item(q[0])
			_stun_q.erase(q)
		elif st == IP.RESOLVER_STATUS_ERROR or st == IP.RESOLVER_STATUS_NONE:
			IP.erase_resolve_item(q[0])
			_stun_q.erase(q)
	_stun_t -= delta
	if _stun_t <= 0.0 and _stun_tries < 6 and not _stun_addrs.empty():
		_stun_t = 1.0
		_stun_tries += 1
		var req = PoolByteArray([0, 1, 0, 0, 0x21, 0x12, 0xA4, 0x42])
		req.append_array(_txid)
		for sa in _stun_addrs:
			_wan.set_dest_address(sa[0], sa[1])
			_wan.put_packet(req)
	# keep knocking until the other side answers; once through, a heartbeat keeps the NATs open
	_probe_t -= delta
	if _probe_t <= 0.0:
		_probe_t = 0.25
		if mode == "player" and _token != "":
			if not _direct_alive():
				for c in _peer_cands:
					_send_wan(c, _probe(0, _cid, _token))
			elif now - _dsent > 800:
				_send_wan(_direct, _probe(1, _cid, _token))
				_dsent = now
		elif mode == "host":
			for k in _socks:
				var s = _socks[k]
				if s.token == "":
					continue
				if not _s_direct(s):
					for c in s.cands:
						_send_wan(c, _probe(0, k, s.token))
				elif now - s.sent > 800:
					_send_wan(s.direct, _probe(1, k, s.token))
					s.sent = now
	if _cand_dirty:
		_cand_t -= delta
		if _cand_t <= 0.0:
			_cand_dirty = false
			_cand_t = 1.0
			_send_cands()


## What came in on the open socket: STUN answers, probes, the other side's datagrams.
func _wan_read() -> void:
	var now = OS.get_ticks_msec()
	while _wan.get_available_packet_count() > 0:
		var b = _wan.get_packet()
		var addr = "%s:%d" % [_wan.get_packet_ip(), _wan.get_packet_port()]
		if b.size() >= 20 and b[0] == 1 and b[1] == 1 and b[4] == 0x21 and b[5] == 0x12:
			_on_stun(b)
			continue
		if b.size() < 1:
			continue
		var kind = b[0]
		if kind == 2:
			_on_wan_data(addr, b)
			continue
		if (kind != 0 and kind != 1) or b.size() != 20 or b.subarray(1, 3).get_string_from_ascii() != MAGIC:
			continue
		var cid = b.subarray(4, 11).get_string_from_ascii()
		var tok = b.subarray(12, 19).get_string_from_ascii()
		if mode == "player":
			if cid != _cid or tok != _token:
				continue
			_set_direct(addr)
			_dseen = now
			if kind == 0:
				_send_wan(addr, _probe(1, _cid, _token))
				_dsent = now
		else:
			var s = _socks.get(cid)
			if s == null or s.token == "" or tok != s.token:
				continue
			_set_s_direct(s, cid, addr)
			s.dseen = now
			s.seen = now
			if kind == 0:
				_send_wan(addr, _probe(1, cid, s.token))
				s.sent = now


## A datagram on the direct path: [2] + the player's id (8) + what ENet sent. It is taken from
## whatever address it came from (a machine can be reachable on more than one: LAN, public,
## a NAT that changed its mind), and the answers go back there: both sides always talk to the
## address the other one last used, so neither can end up sending into the void.
func _on_wan_data(addr: String, b: PoolByteArray) -> void:
	if b.size() < 10:
		return
	var cid = b.subarray(1, 8).get_string_from_ascii()
	var d = b.subarray(9, b.size() - 1) if b.size() > 9 else PoolByteArray()
	if mode == "player":
		if cid != _cid or _local == null or _enet_port <= 0:
			return
		_set_direct(addr)
		_local.set_dest_address("127.0.0.1", _enet_port)
		_local.put_packet(d)
	elif mode == "host":
		var s = _socks.get(cid)
		if s == null or s.token == "":
			return
		_set_s_direct(s, cid, addr)
		s.seen = OS.get_ticks_msec()
		s.sock.put_packet(d)


func _set_direct(addr: String) -> void:
	if _direct != addr:
		if not _direct_alive():
			print("[sahur-net] direct path to the host · %s" % addr)
		_direct = addr
	_dseen = OS.get_ticks_msec()


func _set_s_direct(s: Dictionary, cid: String, addr: String) -> void:
	if s.direct != addr:
		if not _s_direct(s):
			print("[sahur-net] direct path to %s · %s" % [cid, addr])
		s.direct = addr
	s.dseen = OS.get_ticks_msec()
	s.seen = s.dseen


func _data(cid: String, d: PoolByteArray) -> PoolByteArray:
	var b = PoolByteArray([2])
	b.append_array(cid.to_ascii())
	b.append_array(d)
	return b


## A STUN answer: our address as the internet sees it, one more way in.
func _on_stun(b: PoolByteArray) -> void:
	var i = 20
	while i + 4 <= b.size():
		var t = (b[i] << 8) | b[i + 1]
		var ln = (b[i + 2] << 8) | b[i + 3]
		var v = i + 4
		if v + ln > b.size():
			break
		if (t == 0x0020 or t == 0x0001) and ln >= 8 and b[v + 1] == 1:
			var port = (b[v + 2] << 8) | b[v + 3]
			var ip = [b[v + 4], b[v + 5], b[v + 6], b[v + 7]]
			if t == 0x0020:
				port = port ^ 0x2112
				ip = [ip[0] ^ 0x21, ip[1] ^ 0x12, ip[2] ^ 0xA4, ip[3] ^ 0x42]
			var c = "%d.%d.%d.%d:%d" % [ip[0], ip[1], ip[2], ip[3], port]
			_stun_tries = 99                    # one answer is enough
			if not c in _cands:
				_cands.push_front(c)
				_cand_dirty = true
				print("[sahur-net] seen from outside as %s" % c)
			var same = "%d.%d.%d.%d:%d" % [ip[0], ip[1], ip[2], ip[3], _wan_port]
			if port != _wan_port and not same in _cands:
				_cands.append(same)
			return
		i = v + ((ln + 3) / 4) * 4


## A public IPv6 address (2000::/3): reachable from the internet, no NAT in the way.
static func _global_v6(a: String) -> bool:
	a = a.to_lower()
	return a.find("%") < 0 and (a.begins_with("2") or a.begins_with("3")) and a.find(":") in [1, 2, 3, 4]


## An address the internet can reach (not a LAN, not a carrier's shared NAT range).
static func _public_v4(a: String) -> bool:
	var p = a.split(".")
	if p.size() != 4 or not a.is_valid_ip_address():
		return false
	var x = int(p[0])
	var y = int(p[1])
	return not (x == 10 or x == 127 or x == 0 or x >= 224 or (x == 172 and y >= 16 and y < 32) or (x == 192 and y == 168)
			or (x == 100 and y >= 64 and y < 128) or (x == 169 and y == 254))


# ------------------------------------------------------------------ upnp: the router opens a port
## Ask the router (UPnP) to send udp _wan_port to this machine: then the other side gets in
## whatever NAT it is behind. Slow (it searches the LAN), so on a thread of its own.
func _upnp_map() -> void:
	_upnp_t = UPNP_LEASE * 0.75
	if _wan == null or no_direct or "--noupnp" in OS.get_cmdline_args() or not ClassDB.class_exists("UPNP"):
		return
	_upnp_run("_upnp_job", [_wan_port, _upnp_gen])


func _upnp_run(fn: String, args: Array) -> void:
	if _upnp_thread != null and fn == "_upnp_job":
		return                      # one search at a time
	var t = Thread.new()
	if t.start(self, fn, args) != OK:
		return
	if fn == "_upnp_job":
		_upnp_thread = t
	_old_threads.append(t)


func _upnp_job(args: Array) -> Dictionary:
	var out = {"port": args[0], "gen": args[1], "ip": "", "err": ""}
	var u = UPNP.new()
	var r = u.discover(1500, 2, "InternetGatewayDevice")
	var gw = u.get_gateway() if r == UPNP.UPNP_RESULT_SUCCESS else null
	if gw == null or not gw.is_valid_gateway():
		out.err = "no upnp router (%d)" % r
	else:
		var m = u.add_port_mapping(out.port, out.port, "sahur", "UDP", UPNP_LEASE)
		if m != UPNP.UPNP_RESULT_SUCCESS:
			m = u.add_port_mapping(out.port, out.port, "sahur", "UDP", 0)      # permanent leases only
		if m != UPNP.UPNP_RESULT_SUCCESS:
			out.err = "the router said no (%d)" % m
		else:
			out.ip = u.query_external_address()
			out["u"] = u
	call_deferred("_upnp_done", out)
	return out


func _upnp_unmap(args: Array) -> int:
	var u = args[1] if args.size() > 1 and args[1] != null else UPNP.new()
	if args.size() < 2 or args[1] == null:
		if u.discover(1500, 2, "InternetGatewayDevice") != UPNP.UPNP_RESULT_SUCCESS or not u.get_gateway() or not u.get_gateway().is_valid_gateway():
			return -1
	return u.delete_port_mapping(args[0], "UDP")


## Quitting with the room open: give the router its port back now (one quick call to it).
func _exit_tree() -> void:
	if _upnp_port > 0 and _upnp_obj != null:
		_upnp_obj.delete_port_mapping(_upnp_port, "UDP")
		_upnp_port = 0


func _upnp_done(out: Dictionary) -> void:
	_upnp_thread = null
	if out.gen != _upnp_gen or _wan == null or out.port != _wan_port:
		if out.err == "":
			_upnp_run("_upnp_unmap", [out.port, out.get("u")])     # the room closed meanwhile: give it back
		return
	if out.err != "":
		if out.err != _upnp_said:
			print("[sahur-net] upnp: %s" % out.err)
		_upnp_said = out.err
		return
	_upnp_port = out.port
	_upnp_obj = out.get("u")
	var c = "%s:%d" % [out.ip, out.port]
	if not _public_v4(out.ip):
		print("[sahur-net] upnp: udp %d open, but this router is behind another (%s)" % [out.port, out.ip])
	elif not c in _cands:
		_cands.push_front(c)
		_cand_dirty = true
		print("[sahur-net] the router opened udp %d (upnp) · %s" % [out.port, c])


func _reap_threads() -> void:
	for t in _old_threads.duplicate():
		if not t.is_alive():
			t.wait_to_finish()
			_old_threads.erase(t)


# ------------------------------------------------------------------ ferrying datagrams
## Datagrams cross the proxies twice a frame: in the physics step (it runs before the frame's
## network poll, so what came in is delivered this frame) and at the very end of the frame,
## right after Net has flushed what the game sent (process_priority: Net 100, the room 101).
func _ready() -> void:
	process_priority = 101


func _physics_process(_delta: float) -> void:
	if mode != "":
		_pump()


func _process(delta: float) -> void:
	if not _old_threads.empty():
		_reap_threads()
	if mode == "":
		return
	if _retry_t > 0.0:
		_retry_t -= delta
		if _retry_t <= 0.0 and mqtt:
			mqtt.open([_url] if _url != "" else brokers())
	if _check_t > 0.0:
		_check_t -= delta
		if _check_t <= 0.0 and not _got_info:
			_fail("no room with that code")
			return
	_wan_step(delta)
	_pump()
	if mode == "host":
		_info_t -= delta
		if _info_t <= 0.0:
			_info_t = 5.0
			_publish_info()
	_flush_t -= delta
	if _flush_t > 0.0 or mqtt == null or not mqtt.is_up:
		return
	_flush_t = FLUSH
	if mode == "host":
		for k in _socks:
			var s = _socks[k]
			if not s.out.empty():
				mqtt.publish(NS + code + "/down/" + k, _pack(s.out))
				s.out = []
	elif not _out.empty():
		mqtt.publish(NS + code + "/up/" + _cid, _pack(_out))
		_out = []


## Everything waiting on the sockets goes where it belongs: ENet -> the other side (direct, or
## queued for the relay), the other side (direct) -> ENet.
func _pump() -> void:
	if _wan:
		_wan_read()
	if mode == "host":
		for k in _socks.keys():
			var s = _socks[k]
			var direct = _s_direct(s)
			while s.sock.get_available_packet_count() > 0:
				var d = s.sock.get_packet()
				if direct:
					_send_wan(s.direct, _data(k, d))
					s.sent = OS.get_ticks_msec()
				else:
					s.out.append(d)
			if OS.get_ticks_msec() - s.seen > IDLE * 1000.0:
				s.sock.close()
				_socks.erase(k)
	elif _local:
		var direct = _direct_alive()
		while _local.get_available_packet_count() > 0:
			var d = _local.get_packet()
			_enet_port = _local.get_packet_port()
			if direct:
				_send_wan(_direct, _data(_cid, d))
				_dsent = OS.get_ticks_msec()
			else:
				_out.append(d)
		if _out.size() > 400:
			_out = _out.slice(_out.size() - 200, _out.size() - 1)   # the relay is away: ENet resends


func _pack(list: Array) -> PoolByteArray:
	var sp = StreamPeerBuffer.new()
	sp.put_u8(1)
	for d in list:
		sp.put_u16(d.size())
		sp.put_data(d)
	return sp.data_array


func _unpack(b: PoolByteArray) -> Array:
	var out = []
	if b.size() < 1:
		return out
	var sp = StreamPeerBuffer.new()
	sp.data_array = b
	if sp.get_u8() != 1:
		return out
	while sp.get_position() + 2 <= b.size():
		var n = sp.get_u16()
		if sp.get_position() + n > b.size():
			break
		out.append(sp.get_data(n)[1])
	return out

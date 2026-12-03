extends SceneTree
## Dev tool: a scripted multiplayer client.
## args: name=alpha ip=127.0.0.1 secs=N prefix=/path/shot_ at=second:action,...  (times in seconds)
## actions: shot, look (turn toward the nearest other operative), shout, say, walk, die
var n := 0
var frames := 900
var pname := "bot"
var ip := "127.0.0.1"
var prefix := "/tmp/mp_"
var events := {}
var joined := false
var readied := false
var walk_t := 0
var t0 := 0
var secs := 60.0
var fired := {}
var room_code := ""
var auto4 := false       # sector 4 autopilot (action "a4")
var _a4_stage := -9
var _a4_gone := 0
var _a4_photo := -1


func _initialize() -> void:
	for a in OS.get_cmdline_args():
		if a.begins_with("secs="):
			secs = float(a.split("=")[1])
		elif a.begins_with("name="):
			pname = a.split("=")[1]
		elif a.begins_with("ip="):
			ip = a.split("=")[1]
		elif a.begins_with("code="):
			room_code = a.split("=")[1]
		elif a.begins_with("prefix="):
			prefix = a.split("=")[1]
		elif a == "noblur":
			root.get_node("Game").settings.motion_blur = 0.0
		elif a.begins_with("at="):
			for e in a.substr(3).split(","):
				var kv = e.split(":", true, 1)
				events[float(kv[0])] = kv[1]


func _net():
	return root.get_node("Net")


func _idle(_d: float) -> bool:
	n += 1
	if t0 == 0:
		t0 = OS.get_ticks_msec()
	var t = (OS.get_ticks_msec() - t0) / 1000.0
	var net = _net()
	if n == 30 and not joined and "host" in OS.get_cmdline_args():
		joined = true
		net.host(pname)
		print("[", pname, "] hosting")
	elif n == 30 and not joined and room_code != "":
		# a room code, read from a file if it is one (the server writes its code there)
		joined = true
		var c = room_code
		var f = File.new()
		if f.open(c, File.READ) == OK:
			c = f.get_as_text().strip_edges()
			f.close()
		print("[", pname, "] joining room ", c)
		net.join_room(c, pname)
	elif n == 30 and ip == "auto":
		net.start_discovery()
	elif ip == "auto" and not joined and net.found.size() > 0:
		joined = true
		var first = net.found.keys()[0]
		print("[", pname, "] found on lan: ", first, " ", net.found[first])
		net.stop_discovery()
		net.join(first, pname)
	elif n == 30 and not joined and ip != "auto":
		joined = true
		net.join(ip, pname)
		print("[", pname, "] joining ", ip)
	if joined and not readied and net.state == net.LOBBY and net.players.has(net.my_id()):
		readied = true
		net.set_ready(true)
		print("[", pname, "] ready · players ", net.players.size())
	if n % 60 == 0:
		var w = net.world
		print("[", pname, "] t ", int(t), " state ", net.state, " fps ", Engine.get_frames_per_second(), " world ", w != null,
			" avatars ", (w.avatars.size() if w else 0), " alive ", _alive(net))
	if walk_t > 0 and net.world and net.world.player:
		walk_t -= 1
		Input.action_press("move_forward")
		if walk_t == 0:
			Input.action_release("move_forward")
	if auto4 and n % 20 == 0:
		_auto4()
	for et in events:
		if t >= et and not fired.has(et):
			fired[et] = true
			_event(events[et])
	return t > secs


## Sector 4 autopilot: up through the plate, then each crew member's job as soon as it is given.
func _auto4() -> void:
	var w = _net().world
	if w == null or w.player == null or w.my_out or w.dying or w.completing:
		return
	var lv = w.levels[w.my_sector]
	if not lv.has_method("_deck"):
		return
	var gone = 0
	for c in lv.crew:
		gone += 1 if c.gone else 0
	if lv.stage != _a4_stage or gone != _a4_gone:
		_a4_stage = lv.stage
		_a4_gone = gone
		print("[", pname, "] a4 stage ", lv.stage, " missions ", lv.missions.size(), " crew_gone ", gone, " where ", lv._where)
	if lv._where == "room":
		if lv._brief_t > 4.0 or lv._brief_t < -1.0:
			w.player.global_transform.origin = lv._plate_pos() + Vector3(0, 0.2, 0)
		return
	var lead = pname == "alpha"
	match lv.stage:
		1:
			if lead:
				w.player.global_transform.origin = lv._deck(Vector2(19, -22.5), 0.4)
				for i in 3:
					lv._use_relay(i)
		2:
			if lead:
				w.player.global_transform.origin = lv._deck(Vector2(-16.5, 15.0), 0.4)
		3:
			if not lead:
				_net().request("photo", ["keys", 77, w.enemies.find(lv.keys[0])])
		4:
			if lead:
				if lv._case_follow < 0 and lv._case.get_parent() == lv.geo:
					w.player.global_transform.origin = lv._case.global_transform.origin + Vector3(-1.0, 0.3, -1.0)
					lv._use_case()
				elif lv._case.get_parent() != lv.geo:
					var mp = lv.crew[4].global_transform.origin
					w.player.global_transform.origin = mp + Vector3(1.5, 0.4, 1.5)
		5:
			if lead:
				w.player.global_transform.origin = lv._deck(lv.KB_AT + Vector2(2.5, 2.5), 0.4)
		6:
			if lv._scene == "":
				var at = lv._deck(Vector2(18, -4) if lead else Vector2(16, 4), 0.4)
				if w.player.global_transform.origin.distance_to(at) > 2.0:
					w.player.global_transform.origin = at
				var to = lv._boss_face_pos() - w.player.cam.global_transform.origin
				if lv._b_open:
					w.player.set_look(atan2(-to.x, -to.z) + PI, -0.3)
				else:
					w.player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
					if _a4_photo != lv._b_shut_n:
						_a4_photo = lv._b_shut_n
						_net().request("photo", ["keyscient", 85, -1])
	if "god4" in OS.get_cmdline_args():
		root.get_node("Game").brain_cells = 100.0


func _alive(net) -> String:
	var s = ""
	for pid in net.players:
		var p = net.players[pid]
		s += "%s:%s " % [p.name, "out" if p.escaped else ("rot" if not p.alive else "in")]
	return s


func _event(act: String) -> void:
	var net = _net()
	var w = net.world
	print("[", pname, "] event ", act)
	if act == "lobbycp":
		print("[", pname, "] lobbycp state=%d level=%s part=%d name=%s" % [net.state, net.level_id, net.cp_part, net.level_name()])
		return
	if act.begins_with("shot"):
		var img := root.get_texture().get_data()
		img.flip_y()
		img.save_png(prefix + pname + "_" + str(int((OS.get_ticks_msec() - t0) / 100)) + ".png")
	elif w == null:
		return
	elif act == "look":
		var best = null
		var bd = 1e9
		for pid in w.avatars:
			var a = w.avatars[pid]
			var d = a.global_transform.origin.distance_to(w.player.global_transform.origin)
			if d < bd:
				bd = d
				best = a
		if best:
			var to = best.global_transform.origin - w.player.global_transform.origin
			# step back so the whole operative is in view
			w.player.global_transform.origin -= to.normalized() * 2.2
			to = best.global_transform.origin - w.player.global_transform.origin
			w.player.set_look(atan2(-to.x, -to.z), -0.05)
	elif act == "a4":
		auto4 = true
	elif act == "a4off":
		auto4 = false
	elif act == "j4st":
		var lv = w.levels[w.my_sector]
		var ms = PoolStringArray()
		for m in lv.missions:
			ms.append("%s=%s%s" % [m.id, str(m.progress), "+" if m.done else ""])
		var cs = PoolStringArray()
		for c in lv.crew:
			cs.append("%s%s@%s" % [c.crew_name.split(" ")[0], "(gone)" if c.gone else "", str((c.global_transform.origin - lv._deck(Vector2.ZERO)).round())])
		print("[", pname, "] j4 stage=", lv.stage, " where=", lv._where, " missions=[", ms.join(" "), "] crew=[", cs.join(" "), "] pos=", (w.player.global_transform.origin - lv._deck(Vector2.ZERO)).round(), " alive=", _alive(_net()))
	elif act == "shout":
		w.player.emit_signal("shouted")
	elif act.begins_with("chat:"):
		# open the in-game chat and type (sent by "chatsend")
		w.chat.open_chat()
		w.chat.field.text = act.substr(5).replace("_", " ")
	elif act == "chatsend":
		w.chat._on_enter(w.chat.field.text)
	elif act in ["tungnear", "rushother", "behindother", "tungstate"]:
		# server only: Tung and the first other operative in sector 0
		var lv = w.levels[0]
		var other = -1
		for pid in net.players:
			if pid != net.my_id():
				other = pid
		var t = w.target_by_id(other, 0)
		if act == "tungstate" or t == null:
			print("[", pname, "] tung state ", lv.tung.state, " at ", lv.tung.global_transform.origin.round(), " other ", other, " ", t != null)
			return
		if act == "tungnear":
			var f = Vector3(t.fwd.x, 0, t.fwd.z).normalized()
			for d in [12.0, 10.0, 14.0, 9.0, 11.0]:
				var p = t.pos + f * d
				if lv.nav.is_open(p):
					lv.tung.jump_to(Vector3(p.x, lv.tung.global_transform.origin.y, p.z))
					lv.tung.set_state(lv.TungAI.S.WANDER)
					lv.tung.rush_cd = 99.0
					break
		elif act == "rushother":
			lv.tung.start_rush(other, false)
		else:
			lv.tung._behind_id = other
			lv.tung.vanish(0.8, "behind")
	elif act == "walk":
		walk_t = 40
	elif act == "die":
		Game_kill(w)
	elif act == "door":
		# walk up to the sliding door of the sector you are in and press e
		var d = w.doors[w.my_sector]
		var o: Vector3 = d.global_transform.origin
		w.player.global_transform.origin = o + Vector3(-d.depth * 0.5 - 1.2, 0.1, 0)
		w.player.set_look(-PI * 0.5, 0.0)
		w.door_use(d)
	elif act == "cross":
		# step through the (open) door to the other side
		var d = w.doors[w.my_sector]
		w.player.global_transform.origin = d.global_transform.origin + Vector3(d.depth * 0.5 + 1.0, 0.1, 0)
	elif act == "missions":
		var lv = w.levels[w.my_sector]
		var ms = PoolStringArray()
		for m in lv.missions:
			ms.append("%s=%s%s" % [m.id, str(m.progress), "+" if m.done else ""])
		print("[", pname, "] missions s%d: %s locked=%s points=%d" % [w.my_sector, ms.join(" "), str(lv.exit_locked()), w.my_points()])
	elif act == "cheat":
		net.request("cheat_missions")
	elif act.begins_with("totape"):
		var i = int(act.substr(6))
		w.player.global_transform.origin = w.levels[0].tapes[i] + Vector3(0.8, 0.1, 0)
	elif act.begins_with("tape"):
		w.levels[0]._take_tape(int(act.substr(4)))
	elif act == "totung":
		# walk right into tung's reach (the server decides the rest)
		var tg = w.levels[0].tung
		var tp: Vector3 = tg.global_transform.origin
		var f = -tg.global_transform.basis.z
		f.y = 0
		w.player.global_transform.origin = tp + f.normalized() * 0.9 + Vector3(0, 0.1, 0)
	elif act == "watch":
		# stand a few metres from the other operative and tung, with a clear view of both
		var other = null
		for pid in w.avatars:
			other = w.avatars[pid]
		if other == null:
			return
		var tg = w.levels[0].tung
		var tf = -tg.global_transform.basis.z
		tf.y = 0
		var mid: Vector3 = tg.global_transform.origin + tf.normalized() * 0.6
		var best = null
		for i in 16:
			var ang = i * TAU / 16.0
			for dist in [7.0, 6.0, 5.0]:
				var c = mid + Vector3(cos(ang), 0, sin(ang)) * dist
				if not w.nav.is_open(c):
					continue
				var hit = w.get_world().direct_space_state.intersect_ray(c + Vector3(0, 1.5, 0), mid + Vector3(0, 1.3, 0), [w.player], 1)
				if hit.empty():
					best = c
					break
			if best != null:
				break
		if best == null:
			print("[", pname, "] no clear view")
			return
		w.player.global_transform.origin = best + Vector3(0, 0.1, 0)
		var to = mid - best
		w.player.set_look(atan2(-to.x, -to.z), -0.12)
	elif act == "aim":
		var tg = w.levels[0].tung
		var to = tg.global_transform.origin - w.player.global_transform.origin
		w.player.set_look(lerp_angle(w.player._yaw, atan2(-to.x, -to.z), 0.5), -0.12)
	elif act == "corpses":
		var cs = PoolStringArray()
		for c in w.corpses:
			if is_instance_valid(c):
				cs.append(str(c.center().round()))
		print("[", pname, "] corpses: ", cs.join(" "), "  tung kill_t=%.2f" % w.levels[0].tung.kill_t)
	elif act == "tokhaby":
		var k = w.levels[2].khaby.global_transform.origin
		w.player.global_transform.origin = k + Vector3(-3.5, 0.6, 0.8 if pname == "bravo" else -0.8)
		var to = k + Vector3(0, 2.3, 0) - w.player.global_transform.origin
		w.player.set_look(atan2(-to.x, -to.z), 0.1)
	elif act == "talk":
		w.levels[2]._talk()
	elif act == "tomaster":
		# right next to the master key, staring at it (watched, it can't run)
		var lv = w.levels[1]
		var m = lv.master.global_transform.origin
		w.player.global_transform.origin = m + Vector3(1.4, 0.1, 0)
		var to = m - w.player.global_transform.origin
		w.player.set_look(atan2(-to.x, -to.z), -0.1)
	elif act == "grab":
		w.levels[1]._grab()
	elif act == "where":
		var ss = ""
		for pid in net.players:
			var p = net.players[pid]
			ss += "%s:s%d:%s " % [p.name, int(p.get("sector", -1)), "out" if p.escaped else ("rot" if not p.alive else "in")]
		for k in w.doors:
			ss += " door%d=%.2f" % [k, w.doors[k].open_amt]
		print("[", pname, "] where my_sector=%d view=%d pos=%s out=%s dying=%s greeter=%s wave1=%s scene=%.1f players=%s" % [w.my_sector, w.view_sector, str(w.player.global_transform.origin.round()), str(w.my_out), str(w.dying), str(w._greeter != null), str(w.levels[1].wave_started), w.levels[2].scene_t, ss])
	elif act == "freeze":
		for e in w.get_tree().get_nodes_in_group("hostile"):
			e.frozen = true
	elif act == "gates":
		var lv = w.levels[3]
		var gs = PoolStringArray()
		for g in lv.gates:
			gs.append("%d:%.1f" % [g.n, g.open])
		var p67 = lv.ss.global_transform.origin.round() if is_instance_valid(lv.ss) else Vector3.ZERO
		print("[", pname, "] gates layout=%d %s 67=%s state=%d calls=%s" % [lv.layout, gs.join(" "), str(p67), lv.ss.state, str(lv.mission_progress("calls"))])
	elif act.begins_with("num"):
		# walk into a number's dead end (gates or not) and take it
		var lv = w.levels[3]
		var n = int(act.substr(3))
		w.player.global_transform.origin = lv.numerals[n].pos + Vector3(0.6, 0.1, 0.6)
		lv._take_num(n)
	elif act == "bstate":
		var lv = w.levels[w.levels.size() - 1]
		var on = 0
		for a in lv.anchors:
			on += 1 if a.on else 0
		print("[", pname, "] boss fight=%d hp=%.1f/%.1f phase=%d shield=%s anchors=%d reinf=%d my_sector=%d cells=%.0f out=%s dying=%s" % [lv.fight, lv.hp, lv.hp_max, lv.phase, str(lv.shield), on, lv._reinf, w.my_sector, root.get_node("Game").brain_cells, str(w.my_out), str(w.dying)])
	elif act.begins_with("instanch"):
		# straight up to an anchor and press e that same instant (the server must believe it)
		var lv = w.levels[w.levels.size() - 1]
		var i = int(act.substr(8))
		w.player.global_transform.origin = lv.anchors[i].pos + Vector3(1.5, 0.3, 0)
		lv._use_anchor(i)
	elif act.begins_with("goanch"):
		var lv = w.levels[w.levels.size() - 1]
		w.player.global_transform.origin = lv.anchors[int(act.substr(6))].pos + Vector3(1.5, 0.3, 0)
	elif act.begins_with("useanch"):
		w.levels[w.levels.size() - 1]._use_anchor(int(act.substr(7)))
	elif act.begins_with("ph"):
		var lv = w.levels[w.levels.size() - 1]
		net.request("photo", ["ultra", int(act.substr(2)), w.enemies.find(lv.ultra)])
	elif act.begins_with("stall"):
		# the main thread stops dead (a slow load, a hitch): nothing is polled meanwhile
		OS.delay_msec(int(act.substr(5)))
	elif act == "cp":
		var me = net.my_id()
		var ps = ""
		for pid in net.players:
			var p = net.players[pid]
			ps += "%s:%s:%dpts " % [p.name, "out" if p.escaped else ("rot" if not p.alive else "in"), int(p.get("points", 0))]
		print("[", pname, "] cp state=%d continues=%d my_sector=%d dying=%s out=%s checkpoint=%d %s" % [net.state, net.continues_left, w.my_sector, str(w.dying), str(w.my_out), root.get_node("Game").checkpoint, ps])
	elif act == "killdirect":
		# the direct path dies (a router changes its mind): the relay has to carry on
		var r = net.room
		if r._wan:
			r._wan.close()
		r._wan = null
		r._direct = ""
		r.no_direct = true
	elif act == "net":
		var r = net.room
		print("[", pname, "] net state=%d room=%s code=%s mqtt=%s players=%d ping=%d path=%s" % [net.state, r.mode, r.code, str(r.mqtt != null and r.mqtt.is_up), net.players.size(), net.ping_ms, r.path()])
	elif act == "freeze67":
		w.levels[3].ss.frozen = true


func Game_kill(w) -> void:
	w.kill("tung", "test")
	_net().request("died", ["test"])

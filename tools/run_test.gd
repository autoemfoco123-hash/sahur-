extends SceneTree
## Dev tool: run a scene for N frames, optionally save screenshots and fire game events.
## args: frames=N scene=res://... out=shot.png at=frame:action[,frame:action...]
## actions: kill, note, closenote, pause, unpause, complete, shot:<path>
var n := 0
var frames := 200
var scene := "res://scenes/world.tscn"
var out := ""
var events := {}
var auto4 := ""          # sector 4 autopilot: shots go to this folder
var rec := ""            # rec=DIR: frames (every rec_every) + every playing sound, for tools/mix_log.py
var rec_every := 2
var rec_from := 4
var rec_to := 1 << 30
var rec_wins := []           # recwin=a-b,c-d: record only inside these frame windows
var _dcam: Camera = null   # dolly: a film camera gliding between two points (player-local)
var _dolly = null
var _sweep = null          # sweep<deg>_<frames>: a smooth head turn (ease in / out), real player
var _steer = null          # steer: the real player walks the ir arrows' route, turning at corners
var _awake = []           # keysleep: the keys a wake<i> action let go
var _fear = -1.0           # fear<x>: the level's danger held at x (a frozen Tung frightens no one)
var _rec_log: File
var _rec_seen := {}
var _a4_gone := 0
var _a4_stage := -9
var _a4_shot := -1
var _a4_reinf := -1
var _a4_photo := -1


## Sector 4 autopilot: does each crew member's job as soon as it is given (the keys asleep).
func _auto4() -> void:
	var w = root.find_node("World", true, false)
	if w == null or w.player == null or w.levels.size() <= w.my_sector:
		return
	var lv = w.levels[w.my_sector]
	if not lv.has_method("_deck") or w.dying or w.completing:
		return
	if not "keys4" in OS.get_cmdline_args():
		for k in lv.keys:
			k.dormant = 1e9
	if lv._scene != "" and n % 45 == 0:
		_shot("%s/s_%s_%04.1f.png" % [auto4, lv._scene, lv._scene_t])
		return
	if _a4_shot > 0 and n >= _a4_shot:
		_a4_shot = -1
		_shot("%s/a4_%04d.png" % [auto4, n])
	var gone = 0
	for c in lv.crew:
		gone += 1 if c.gone else 0
	if gone != _a4_gone:
		_a4_gone = gone
		print("a4 %d: crew gone %d" % [n, gone])
		# look at where they stood
		var c = lv.crew[gone]
		var at = lv._deck(Vector2(lv.CREW[gone][2].x, lv.CREW[gone][2].y))
		w.player.global_transform.origin = at + Vector3(3.0, 0.4, 3.0)
		var to = at - w.player.global_transform.origin
		w.player.set_look(atan2(-to.x, -to.z), -0.35)
		_a4_shot = n + 20
		return
	if lv._reinf != _a4_reinf:
		_a4_reinf = lv._reinf
		print("a4 %d: retries left %d" % [n, lv._reinf])
	if lv.stage != _a4_stage:
		_a4_stage = lv.stage
		print("a4 %d: stage %d  missions %d  where %s" % [n, lv.stage, lv.missions.size(), lv._where])
		_a4_shot = n + 25
	if lv._where == "room":
		if lv._brief_t > 6.0 or lv._brief_t < -1.0:
			w.player.global_transform.origin = lv._plate_pos() + Vector3(0, 0.2, 0)
		return
	match lv.stage:
		1:
			w.player.global_transform.origin = lv._deck(Vector2(19, -22.5), 0.4)
			w.player.set_look(0.0, -0.2)
			for i in 3:
				lv._use_relay(i)
		2:
			w.player.global_transform.origin = lv._deck(Vector2(-16.5, 15.0), 0.4)
			w.player.set_look(deg2rad(-90.0), -0.2)
		3:
			var i = w.enemies.find(lv.keys[0])
			w.photo_scored(1, "keys", 82, i)
		4:
			if lv._case_by < 0:
				w.player.global_transform.origin = lv._case_at + Vector3(-1.0, 0.3, -1.0)
				lv._use_case()
			else:
				# carry it to mateo, facing him
				var mp = lv.crew[4].global_transform.origin
				w.player.global_transform.origin = mp + Vector3(1.5, 0.4, 1.5)
				w.player.set_look(atan2(-(-1.5), -(-1.5)), -0.2)
		5:
			w.player.global_transform.origin = lv._deck(lv.KB_AT + Vector2(2.5, 2.5), 0.4)
		6:
			# from the east side of the deck: a photo while its eyes are shut, eyes down while open
			if lv._scene == "":
				var at = lv._deck(Vector2(18, -4), 0.4)
				if w.player.global_transform.origin.distance_to(at) > 2.0:
					w.player.global_transform.origin = at
				var to = lv._boss_face_pos() - w.player.cam.global_transform.origin
				if lv._b_open:
					w.player.set_look(atan2(-to.x, -to.z) + PI, -0.3)
				else:
					w.player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
					if _a4_photo != lv._b_shut_n:
						_a4_photo = lv._b_shut_n
						w.photo_scored(1, "keyscient", 85, -1)
	if "god4" in OS.get_cmdline_args():
		root.get_node("Game").brain_cells = 100.0


func _initialize() -> void:
	for a in OS.get_cmdline_args():
		if a.begins_with("frames="):
			frames = int(a.split("=")[1])
		elif a.begins_with("scene="):
			scene = a.split("=")[1]
		elif a == "menu":
			scene = "res://scenes/menu.tscn"
		elif a.begins_with("auto4="):
			auto4 = a.substr(6)
		elif a.begins_with("rec="):
			rec = a.substr(4)
		elif a.begins_with("recevery="):
			rec_every = max(1, int(a.substr(9)))
		elif a.begins_with("recfrom="):
			rec_from = int(a.substr(8))
		elif a.begins_with("recto="):
			rec_to = int(a.substr(6))
		elif a.begins_with("recwin="):
			for wv in a.substr(7).split(","):
				var ab = wv.split("-")
				rec_wins.append([int(ab[0]), int(ab[1])])
		elif a.begins_with("out="):
			out = a.split("=")[1]
		elif a.begins_with("at="):
			for e in a.substr(3).split(","):
				var kv = e.split(":", true, 1)
				events[int(kv[0])] = kv[1]


func _idle(_d: float) -> bool:
	n += 1
	if n == 2:
		for a in OS.get_cmdline_args():
			if a.begins_with("level="):
				root.get_node("Game").current_level = a.substr(6)
			if a.begins_with("seed="):
				root.get_node("Game").forced_seed = int(a.substr(5))
		if "headless" in OS.get_cmdline_args():
			root.get_node("Net").dedicated = true
		if "fakeserver" in OS.get_cmdline_args():
			# a dedicated server with one pretend operative standing at the spawn
			var net = root.get_node("Net")
			net.host("test", true)
			net.players[2] = net._new_player("bot")
			net.players[2].in_game = true
			net.state = net.PLAYING
			if root.get_node("Game").forced_seed < 0:
				root.get_node("Game").forced_seed = 1234
		change_scene(scene)
	if n > 150 and (n % 100 == 0 or ("perf" in OS.get_cmdline_args() and n % 4 == 0)):
		print("fps ", Engine.get_frames_per_second(), " gfx ", root.get_node("Game").settings.gfx,
			" proc_ms ", stepify(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, 0.1),
			" phys_ms ", stepify(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0, 0.1),
			" draws ", Performance.get_monitor(Performance.RENDER_DRAW_CALLS_IN_FRAME),
			" verts ", Performance.get_monitor(Performance.RENDER_VERTICES_IN_FRAME),
			" objs ", Performance.get_monitor(Performance.RENDER_OBJECTS_IN_FRAME))
	if auto4 != "" and n % 15 == 0:
		_auto4()
	_dolly_step()
	if "keysleep" in OS.get_cmdline_args():
		# every key asleep except the ones a wake<i> action woke (key tests that must not end in a death)
		var wk = root.find_node("World", true, false)
		if wk and wk.player and wk.levels.size() > wk.my_sector and wk.levels[wk.my_sector].get("keys"):
			var ks = wk.levels[wk.my_sector].keys
			for i in ks.size():
				if is_instance_valid(ks[i]) and not i in _awake:
					ks[i].dormant = 1e9
	if "torchlog" in OS.get_cmdline_args() and n > 150:
		var wt = root.find_node("World", true, false)
		if wt and wt._torch_sway:
			print("torch %d yaw %.2f pitch %.2f  bob %.2f danger %.2f" % [n, rad2deg(wt._torch_sway.shown().x), rad2deg(wt._torch_sway.shown().y), wt.player._bob_amp if wt.player else 0.0, wt.danger])
	if _fear >= 0.0:
		var wf = root.find_node("World", true, false)
		if wf and wf.level:
			wf.level.danger_bonus = _fear
	if _steer != null:
		var wst = root.find_node("World", true, false)
		if wst and wst.player:
			var pl = wst.player
			var pos = pl.global_transform.origin
			var path = _steer.path
			while _steer.i < path.size() - 1 and Vector2(path[_steer.i].x - pos.x, path[_steer.i].z - pos.z).length() < 1.1:
				_steer.i += 1
			# aim a little ahead along the route so corners are rounded like a person would
			var to = path[_steer.i] - pos
			var want = atan2(-to.x, -to.z)
			var dy = wrapf(want - pl._yaw, -PI, PI)
			var rate = 3.2 / 30.0
			pl.set_look(pl._yaw + clamp(dy * 0.35, -rate, rate), pl._pitch)
	if _sweep != null:
		var wsw = root.find_node("World", true, false)
		_sweep.i += 1
		var u = clamp(float(_sweep.i) / _sweep.n, 0.0, 1.0)
		u = u * u * (3.0 - 2.0 * u)
		if wsw and wsw.player:
			wsw.player.set_look(_sweep.y0 + _sweep.d * u, wsw.player._pitch)
		if _sweep.i >= _sweep.n:
			_sweep = null
	var in_win = rec_wins.empty()
	for wv in rec_wins:
		if n >= wv[0] and n <= wv[1]:
			in_win = true
	if rec != "" and n > 3 and n >= rec_from and n <= rec_to and in_win:
		if _rec_log == null:
			Directory.new().make_dir_recursive(rec)
			_rec_log = File.new()
			_rec_log.open(rec + "/audio.jsonl", File.WRITE)
		_rec_audio()
		if n % rec_every == 0:
			var img = root.get_texture().get_data()
			img.flip_y()
			img.save_png("%s/f_%05d.png" % [rec, n])
	if events.has(n):
		_event(events[n])
	if n == frames and out != "":
		_shot(out)
	return n > frames


func _shot(path: String) -> void:
	var img := root.get_texture().get_data()
	img.flip_y()
	img.save_png(path)


func _menu_node() -> Node:
	var st = [root]
	while not st.empty():
		var c = st.pop_back()
		if c.has_method("_do_join_code"):
			return c
		st += c.get_children()
	return null


func _event(act: String) -> void:
	var w = root.find_node("World", true, false)
	print("event ", n, " ", act, " world=", w != null)
	if act.begins_with("shot:"):
		_shot(act.substr(5))
	elif act.begins_with("joy") and act.substr(3).is_valid_integer():
		# joy0 / joy13 ...: a controller button pressed and let go (0 a, 1 b, 2 x, 3 y, 12-15 d-pad)
		for down in [true, false]:
			var jb = InputEventJoypadButton.new()
			jb.device = 0
			jb.button_index = int(act.substr(3))
			jb.pressed = down
			Input.parse_input_event(jb)
		var f = null
		var st = [root]
		while not st.empty() and f == null:
			var c = st.pop_back()
			if c is Control:
				f = c.get_focus_owner()
				break
			st += c.get_children()
		print("joy focus=%s" % (("%s '%s'" % [f.get_class(), f.text]) if f and "text" in f else str(f)))
	elif act == "joinfield":
		# the join screen, the room code field focused (as if walked to with the d-pad)
		var c = _menu_node()
		if c:
				c._show("join")
				c.join_code.grab_focus()
				print("join field focused")
	elif act == "joinstate":
		var c = _menu_node()
		if c:
				print("join code='%s' name='%s' join_box=%s main=%s" % [c.join_code.text, c.join_name.text, str(c.join_box.visible), str(c.menu.visible)])
	elif act == "j4st":
		# sector 4: the story so far
		var lv = w.levels[w.my_sector]
		var ms = PoolStringArray()
		for m in lv.missions:
			ms.append("%s=%s%s" % [m.id, str(m.progress), "+" if m.done else ""])
		var cs = PoolStringArray()
		for c in lv.crew:
			cs.append("%s%s" % [c.crew_name.split(" ")[0], "(gone)" if c.gone else ""])
		var awake = 0
		for k in lv.keys:
			awake += 1 if k.dormant <= 100.0 else 0
		print("j4 stage=%d where=%s missions=[%s] crew=[%s] keys_awake=%d reinf=%d pos=%s brief=%.1f cells=%.0f dying=%s" % [lv.stage, lv._where, ms.join(" "), cs.join(" "), awake, lv._reinf, str((w.player.global_transform.origin - lv._deck(Vector2.ZERO)).round()), lv._brief_t, root.get_node("Game").brain_cells, str(w.dying)])
	elif act == "j4exit":
		# 1.6 m in front of this sector's exit door, facing it
		var d = w.doors[w.my_sector]
		w.player.global_transform.origin = d.global_transform.origin + Vector3(-1.6, 0.2, 0)
		w.player.velocity = Vector3.ZERO
		w.player.set_look(deg2rad(-90.0), 0.0)
	elif act.begins_with("pad"):
		# padfwd / padstop / padinfo: a controller's left stick, pushed up, let go
		if act == "padfwd" or act == "padstop" or act == "padsmall":
			var jm = InputEventJoypadMotion.new()
			jm.device = 0
			jm.axis = JOY_AXIS_1
			jm.axis_value = {"padfwd": -1.0, "padstop": 0.0, "padsmall": -0.12}[act]
			Input.parse_input_event(jm)
		print("pad input=%s pos=%s" % [str(Input.get_vector("move_left", "move_right", "move_forward", "move_back")), str(w.player.global_transform.origin.round())])
	elif act.begins_with("dolly:"):
		# dolly:x/y/z;x/y/z;lx/ly/lz;lx/ly/lz;secs[;fov] - from/to, look from/to, in the player's
		# frame when this fires (x right, y up, z forward, metres from the feet), eased
		var pr = act.substr(6).split(";")
		var pl = w.player
		var f = -pl.cam.global_transform.basis.z
		f.y = 0
		f = f.normalized()
		var r = f.cross(Vector3.UP)
		var o = pl.global_transform.origin
		var pts = []
		for i in 4:
			var c = pr[i].split("/")
			pts.append(o + r * float(c[0]) + Vector3.UP * float(c[1]) + f * float(c[2]))
		_dolly = {"a": pts[0], "b": pts[1], "la": pts[2], "lb": pts[3], "dur": float(pr[4]), "t": 0.0}
		if _dcam == null:
			_dcam = Camera.new()
			_dcam.near = 0.05
			_dcam.far = 900.0
			w.add_child(_dcam)
		_dcam.fov = float(pr[5]) if pr.size() > 5 else 62.0
		_dcam.make_current()
		_dolly_step()
	elif act.begins_with("walkpath"):
		# walkpath<secs>: sector 0, the operative walks the ir arrows' route (start -> exit) at a
		# walking pace, the film camera at eye height with a step bob; the player is carried along
		var lv = w.levels[w.my_sector]
		var pts = []
		for p in lv.demo_path:
			pts.append(p)
		_dolly = {"path": pts, "u": 0.0, "speed": 1.45, "dur": float(act.substr(8)), "t": 0.0, "bob": 1.0}
		if _dcam == null:
			_dcam = Camera.new()
			_dcam.near = 0.05
			_dcam.far = 900.0
			w.add_child(_dcam)
		_dcam.fov = 70.0
		_dcam.make_current()
	elif act.begins_with("tungpath"):
		# tungpath<metres>: Tung standing on the arrows' route that far ahead of the walking
		# camera, facing it; the walk slows to a stop a couple of metres short of him
		if _dolly != null and _dolly.has("path"):
			var at = _along(_dolly.path, _dolly.u + float(act.substr(8)))
			var back = _along(_dolly.path, _dolly.u + float(act.substr(8)) - 1.0)
			for e in w.get_tree().get_nodes_in_group("hostile"):
				if e.sector != w.my_sector:
					continue
				e.frozen = true
				e.global_transform.origin = at + Vector3(0, 0.05, 0)
				e.look_at(back + Vector3(0, 0.05, 0), Vector3.UP)
				e.rotation.x = 0
				e.rotation.z = 0
				_dolly["stop_at"] = _dolly.u + float(act.substr(8)) - 2.4
				break
	elif act.begins_with("tungd"):
		# tungd<metres>: Tung that far in front of you, facing you, still
		var pl = w.player
		var f = -pl.cam.global_transform.basis.z
		f.y = 0
		f = f.normalized()
		for e in w.get_tree().get_nodes_in_group("hostile"):
			if e.sector != w.my_sector:
				continue
			e.frozen = true
			e.global_transform.origin = pl.global_transform.origin + f * float(act.substr(5))
			e.look_at(pl.global_transform.origin, Vector3.UP)
			e.rotation.x = 0
			e.rotation.z = 0
	elif act == "dollyoff":
		_dolly = null
		if w.player:
			w.player.cam.make_current()
	elif act == "hideui":
		# every interface layer off (the menu's, the hud's): just the picture
		var stack = [root]
		while not stack.empty():
			var n = stack.pop_back()
			if n is CanvasLayer and n.layer >= 55:
				n.visible = false
				for c in n.get_children():
					if c is CanvasItem:
						c.visible = false
			for c in n.get_children():
				stack.append(c)
	elif act == "j4intro":
		# the keyscient's entrance, from wherever you stand up there
		w.levels[w.my_sector]._intro_scene()
	elif act == "j4lookboss":
		var lv = w.levels[w.my_sector]
		var to = lv._boss_face_pos() - w.player.cam.global_transform.origin
		w.player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	elif act == "j4plate":
		var lv = w.levels[w.my_sector]
		w.player.global_transform.origin = lv._plate_pos() + Vector3(0, 0.2, 0)
		w.player.velocity = Vector3.ZERO
	elif act.begins_with("j4deck"):
		# j4deck<x>_<z>[_<yaw deg>]: stand on the deck, relative to its middle
		var lv = w.levels[w.my_sector]
		var xz = act.substr(6).split("_")
		w.player.global_transform.origin = lv._deck(Vector2(float(xz[0]), float(xz[1])), 0.4)
		w.player.velocity = Vector3.ZERO
		if xz.size() > 2:
			w.player.set_look(deg2rad(float(xz[2])), deg2rad(float(xz[3])) if xz.size() > 3 else 0.0)
	elif act == "bolt":
		w.levels[w.my_sector]._bolt_t = 0.0      # sector 4: lightning, now
	elif act.begins_with("j4relay"):
		w.levels[w.my_sector]._use_relay(int(act.substr(7)))
	elif act == "j4case":
		w.levels[w.my_sector]._use_case()
	elif act == "j4keysleep":
		for k in w.levels[w.my_sector].keys:
			k.dormant = 1e9
	elif act == "j4fall":
		var lv = w.levels[w.my_sector]
		w.player.global_transform.origin = lv._deck(Vector2(31, 23), 0.4)
	elif act == "hostbox":
		var stack = [root]
		while not stack.empty():
			var n = stack.pop_back()
			if n.has_method("_do_host") and n.has_method("_show"):
				n._show("host")
				print("host box shown")
				break
			stack += n.get_children()
	elif act == "hostmenu":
		var m = root.get_tree().current_scene
		for n in [m] + m.get_children():
			if n.has_method("_do_host"):
				n._do_host()
				break
	elif act.begins_with("fakeplayers:"):
		# a full lobby (host only): pretend operatives in assorted suits
		var net = root.get_node("Net")
		var sk = ["tung", "masterkey", "vhs", "dummy", "crew2011", "sixseven", "storm", "brass"]
		for i in int(act.substr(12)):
			net.players[10 + i] = net._new_player("operative %d" % (i + 2), {"skin": sk[i % sk.size()]})
			net.players[10 + i].ready = i % 2 == 0
		net.emit_signal("players_changed")
	elif act.begins_with("joinip:"):
		_menu_node()._do_join(act.substr(7))
	elif act.begins_with("menushow:"):
		_menu_node()._show(act.substr(9))
	elif act.begins_with("menucall:"):
		_menu_node().call(act.substr(9))
	elif act.begins_with("ward"):
		# ward / ward:torch / ward:skin:tung / ward:act (the shop's main button)
		var wd = _menu_node().wardrobe
		print("ward ", wd, " open=", wd.is_open() if wd else null)
		var pa = act.split(":")
		wd.open()
		if pa.size() > 1 and pa[1] == "act":
			wd._act()
		elif pa.size() > 1 and pa[1] == "close":
			wd.close()
		elif pa.size() > 1 and pa[1] == "ad":
			wd._watch("coins")
		elif pa.size() > 1:
			wd._tab(pa[1])
			wd.tab_btns[pa[1]].pressed = true
			if pa.size() > 2:
				wd._select(pa[2])
	elif w == null:
		return
	elif act.begins_with("item:"):
		# use an item from the shop (given for free here)
		var id = act.substr(5)
		root.get_node("Wallet").run_items[id] = 1
		w.items.use(id)
	elif act.begins_with("torch:"):
		root.get_node("Wallet").torch = act.substr(6)
	elif act == "kill":
		w.kill("tung", "tung tung tung sahur found you.\nyou should have answered.")
	elif act == "killkeys":
		w.kill("keys", "the keys found you.\nyou looked away.")
	elif act == "note":
		w.show_note("test note. hush nv-7 field log.")
	elif act == "closenote":
		w.close_note()
	elif act == "pause":
		w.set_paused(true)
	elif act == "unpause":
		w.set_paused(false)
	elif act == "complete":
		w.complete()
	elif act == "census":
		# which visible meshes cost the most vertices (by owner: the child of World)
		var tally = {}
		var st = [w]
		while not st.empty():
			var nd = st.pop_back()
			if nd is Spatial and not nd.is_visible_in_tree():
				continue
			if nd is MeshInstance and nd.mesh:
				var c = 0
				if nd.mesh is ArrayMesh:
					for i in nd.mesh.get_surface_count():
						c += nd.mesh.surface_get_array_len(i)
				else:
					c = nd.mesh.get_faces().size()
				var top = nd
				while top.get_parent() != w and top.get_parent() != null:
					top = top.get_parent()
				var k = top.name + ":" + nd.name
				tally[k] = tally.get(k, 0) + c
			st += nd.get_children()
		var arr = []
		for k in tally:
			arr.append("%09d %s" % [tally[k], k])
		arr.sort()
		arr.invert()
		for i in min(12, arr.size()):
			print("census ", arr[i])
	elif act == "tunggo":
		for e in w.get_tree().get_nodes_in_group("hostile"):
			e.frozen = false
	elif act == "rush":
		var t = w.levels[w.my_sector].tung
		t.frozen = false
		t.start_rush(1, false)
	elif act == "shout":
		w._local_shout()
	elif act == "behind":
		var t = w.levels[w.my_sector].tung
		t.frozen = false
		t._behind_id = 1
		t.vanish(0.8, "behind")
	elif act.begins_with("turn"):
		# turn<deg>: turn the camera that far (yaw)
		var pl = w.player
		var f = -pl.cam.global_transform.basis.z
		pl.set_look(atan2(-f.x, -f.z) + deg2rad(float(act.substr(4))), 0.0)
	elif act == "freeze":
		for e in w.get_tree().get_nodes_in_group("hostile"):
			e.frozen = true
	elif act == "tung":
		# park Tung 3.2 m in front of the player, facing them
		var pl = w.player
		var f = -pl.cam.global_transform.basis.z
		f.y = 0
		f = f.normalized()
		for e in w.get_tree().get_nodes_in_group("hostile"):
			if e.sector != w.my_sector:
				continue
			e.frozen = true
			e.global_transform.origin = pl.global_transform.origin + f * 3.2
			e.look_at(pl.global_transform.origin, Vector3.UP)
			e.rotation.x = 0
	elif act.begins_with("door"):
		# stand 2 m in front of a sector's sliding door, facing it (door = sector 0, door1 = sector 1)
		var si = int(act.substr(4)) if act.length() > 4 else 0
		var d = w.doors[si]
		var o: Vector3 = d.global_transform.origin
		w.player.global_transform.origin = o + Vector3(-d.depth * 0.5 - 2.0, 0.1, 0)
		w.player.set_look(-PI * 0.5, 0.0)
		print("door %d at %s locked=%s" % [si, str(o), str(d.locked())])
	elif act.begins_with("xopen"):
		var si = int(act.substr(5)) if act.length() > 5 else 0
		w.door_use(w.doors[si])
	elif act.begins_with("fear"):
		# fear<0..1>: the danger the hud, the breath and the torch feel (held every frame)
		_fear = float(act.substr(4))
	elif act == "steer":
		var lvs = w.levels[w.my_sector]
		var best = 0
		var bd = 1e9
		var pos = w.player.global_transform.origin
		for i in lvs.demo_path.size():
			var d = lvs.demo_path[i].distance_to(pos)
			if d < bd:
				bd = d
				best = i
		_steer = {"path": lvs.demo_path, "i": min(best + 1, lvs.demo_path.size() - 1)}
		Input.action_press("move_forward")
	elif act == "steeroff":
		_steer = null
		Input.action_release("move_forward")
	elif act.begins_with("sweep"):
		var sp = act.substr(5).split("_")
		_sweep = {"y0": w.player._yaw, "d": deg2rad(float(sp[0])), "n": int(sp[1]) if sp.size() > 1 else 20, "i": 0}
	elif act == "fwdon":
		Input.action_press("move_forward")
	elif act == "fwdoff":
		Input.action_release("move_forward")
	elif act == "where":
		var pp = w.player.global_transform.origin if w.player else Vector3.ZERO
		var dd = ""
		for k in w.doors:
			dd += "%d:%.2f " % [k, w.doors[k].open_amt]
		print("where: my_sector=%d view=%d level=%d pos=%s doors=%s greeter=%s vis=%s out=%s dying=%s completing=%s" % [w.my_sector, w.view_sector, w.level.index, str(pp.round()), dd, str(w._greeter != null), str([w.levels[0].geo.visible, w.levels[1].geo.visible]), str(w.my_out), str(w.dying), str(w.completing)])
	elif act == "missions":
		var lv = w.levels[w.my_sector]
		var ms = PoolStringArray()
		for m in lv.missions:
			ms.append("%s=%s%s" % [m.id, str(m.progress), "✓" if m.done else ""])
		print("missions s%d: %s · locked=%s · points=%d" % [w.my_sector, ms.join(" "), str(lv.exit_locked()), w.my_points()])
	elif act.begins_with("taketape"):
		var lv = w.levels[0]
		var i = int(act.substr(8)) if act.length() > 8 else 0
		w.player.global_transform.origin = lv.tapes[i] + Vector3(0.8, 0.1, 0)
		lv._take_tape(i)
	elif act == "alldone":
		var lv = w.levels[w.my_sector]
		for m in lv.missions:
			lv.mission_set(m.id, m.goal, 1)
	elif act.begins_with("writing"):
		# stand 2.6 m in front of wall writing i of the sector you are in, facing it
		var lv = w.levels[w.my_sector]
		var i = int(act.substr(7))
		var l: Spatial = lv.writings[i]
		var n: Vector3 = l.global_transform.basis.z
		n.y = 0
		n = n.normalized()
		var at = l.global_transform.origin + n * 2.6
		at.y = 0.1
		w.player.global_transform.origin = at
		w.player.set_look(atan2(n.x, n.z), 0.0)
		print("writing %d visible=%s" % [i, str(l.visible)])
	elif act.begins_with("killscene"):
		# an operative in front of tung (or a key), seen from the side: watch the kill
		var keys = act.ends_with("keys")
		var pl = w.player
		var f = -pl.cam.global_transform.basis.z
		f.y = 0
		f = f.normalized()
		var right = f.cross(Vector3.UP)
		var killer = w.level.keys[1] if keys else w.levels[0].tung
		killer.frozen = true
		if keys:
			killer.dormant = 999.0
		var center = pl.global_transform.origin + f * 4.2
		center.y = pl.global_transform.origin.y
		var flip = -1.0 if act.find("flip") >= 0 else 1.0
		killer.global_transform.origin = center - right * 0.75 * flip
		var a = load("res://scripts/avatar.gd").new()
		w.add_child(a)
		a.setup(7, "operative 07", Color(0.35, 0.8, 1.0))
		var at = center + right * 0.6 * flip
		a.place(at, atan2(right.x * flip, right.z * flip))
		w.avatars[7] = a
		killer.look_at(at, Vector3.UP)
		killer.rotation.x = 0
		set_meta("victim", 7)
		set_meta("killer", w.enemies.find(killer))
	elif act == "dokill":
		w._death_show(get_meta("victim"), get_meta("killer"))
	elif act.begins_with("tokhaby"):
		# stand in front of the mechanism, looking at its face (tokhaby3 = 3 m away)
		var lv = w.levels[2]
		var k = lv.khaby.global_transform.origin
		var dist = float(act.substr(7)) if act.length() > 7 else 4.0
		var at = k + Vector3(-dist, 0.3, 0)
		w.player.global_transform.origin = at
		var to = k + Vector3(0, 2.35, 0) - (at + Vector3(0, 1.6, 0))
		w.player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	elif act == "talk":
		w.levels[2]._talk()
	elif act.begins_with("look"):
		# look: yaw degrees , pitch degrees  e.g. look30_10
		var parts = act.substr(4).split("_")
		w.player.set_look(deg2rad(float(parts[0])), deg2rad(float(parts[1])) if parts.size() > 1 else 0.0)
	elif act.begins_with("to67"):
		# 67 parked in front of you, facing you (to674 = 4 m away), frozen
		var lv = w.levels[w.my_sector]
		var pl = w.player
		var f = -pl.cam.global_transform.basis.z
		f.y = 0
		f = f.normalized()
		var dist = float(act.substr(4)) if act.length() > 4 else 5.0
		lv.ss.frozen = true
		lv.ss.dormant = 999.0
		lv.ss.relocate(pl.global_transform.origin + f * dist + Vector3(0, 0.1, 0))
		lv.ss.look_at(pl.global_transform.origin + Vector3(0, 0.1, 0), Vector3.UP)
		lv.ss.rotation.x = 0
	elif act.begins_with("call"):
		# 67 calls a number now (call6 / call7), it stays where it is
		var lv = w.levels[w.my_sector]
		lv._emit("call", [int(act.substr(4)), lv.ss.global_transform.origin])
	elif act.begins_with("togate"):
		# 3 m from gate i, facing it
		var lv = w.levels[w.my_sector]
		var g = lv.gates[int(act.substr(6))]
		var nrm = Vector3(0, 0, 1) if g.along_x else Vector3(1, 0, 0)
		w.player.global_transform.origin = g.pos + nrm * 3.0 + Vector3(0, 0.1, 0)
		w.player.set_look(atan2(nrm.x, nrm.z), 0.0)
		print("gate %d n=%d open=%.2f want=%.2f layout=%d" % [int(act.substr(6)), g.n, g.open, g.want, lv.layout])
	elif act.begins_with("ingate"):
		# standing right in gate i
		var lv = w.levels[w.my_sector]
		var g = lv.gates[int(act.substr(6))]
		w.player.global_transform.origin = g.pos + Vector3(0, 0.1, 0)
	elif act.begins_with("tonum"):
		var lv = w.levels[w.my_sector]
		var n = int(act.substr(5))
		var p: Vector3 = lv.numerals[n].pos
		var c: Vector2 = lv.numerals[n].cell
		var at = p
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			if lv._passable(c, c + d):
				at = p + Vector3(d.x, 0, d.y) * 1.6
		w.player.global_transform.origin = at + Vector3(0, 0.1, 0)
		var to = p + Vector3(0, 1.0, 0) - (at + Vector3(0, 1.6, 0))
		w.player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	elif act.begins_with("takenum"):
		w.levels[w.my_sector]._take_num(int(act.substr(7)))
	elif act == "pos":
		var lv = w.levels[w.my_sector]
		print("pos %s gate0 %s open=%.2f" % [str(w.player.global_transform.origin), str(lv.gates[0].pos) if lv.get("gates") else "", lv.gates[0].open if lv.get("gates") else -1.0])
	elif act == "visall":
		var vv = PoolStringArray()
		for lv in w.levels:
			vv.append("%d:%s" % [lv.index, str(lv.geo.visible)])
		print("visall ", vv.join(" "), " cam=", str(w.player.cam.global_transform.origin.round()))
	elif act.begins_with("hide"):
		w.levels[int(act.substr(4))].geo.visible = false
		w.set_process(false)
	elif act == "grade":
		print("grade ", w.photo._grade())
	elif act == "photo":
		w.photo.take()
	elif act.begins_with("wake") and act.substr(4).is_valid_integer():
		var lv = w.levels[w.my_sector]
		var i = int(act.substr(4))
		_awake.append(i)
		lv.keys[i].dormant = 0.0
	elif act.begins_with("keyfront"):
		# one key (keyfront1 = keys[1]) 2.6 m in front of you, facing you, held still
		var lv = w.levels[w.my_sector]
		var k = lv.keys[int(act.substr(8))]
		var pl = w.player
		var f = -pl.cam.global_transform.basis.z
		f.y = 0
		f = f.normalized()
		k.dormant = 999.0
		k.frozen = true
		k.global_transform.origin = pl.global_transform.origin + f * 2.6
		k.look_at(pl.global_transform.origin, Vector3.UP)
		k.rotation.x = 0
	elif act.begins_with("tokey"):
		# stand 3 m from key i (as it is: not moved, not frozen), aiming the camera at its face.
		# tokey<i>_<m>: m metres off, down whichever way from it is open longest
		var lv = w.levels[w.my_sector]
		var parts = act.substr(5).split("_")
		var k = lv.keys[int(parts[0])]
		var kp: Vector3 = k.global_transform.origin
		var fwd = -k.global_transform.basis.z
		fwd.y = 0
		var side = act.find("back") < 0
		var at = kp + (fwd.normalized() if side else -fwd.normalized()) * 3.0
		if parts.size() > 1 and parts[1].is_valid_float():
			var want = float(parts[1])
			var best = 0.0
			var space = w.get_world().direct_space_state
			for di in 16:
				var dv = Vector3(sin(TAU * di / 16.0), 0, cos(TAU * di / 16.0))
				var from = kp + Vector3(0, 1.3, 0)
				var hit = space.intersect_ray(from, from + dv * (want + 1.0), [k, w.player], 1)    # (1: Geo.LAYER_WORLD)
				var free = from.distance_to(hit.position) - 0.7 if not hit.empty() else want
				if min(free, want) > best + 0.3:
					best = min(free, want)
					at = kp + dv * best
			print("tokey: %.1f m" % best)
			# and it faces you down there (an edge-on key is a sliver in the dark)
			k.look_at(Vector3(at.x, kp.y, at.z), Vector3.UP)
			if k.get("_hold_xf") != null and k.model:
				k._hold_xf = k.model.global_transform
		w.player.global_transform.origin = at + Vector3(0, 0.1, 0)
		var face = k.model.global_transform.xform(Vector3(0, k.model.get_meta("face_y"), 0))
		var to = face - (at + Vector3(0, 1.6, 0))
		w.player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	elif act == "keys":
		var lv = w.levels[w.my_sector]
		var ks = PoolStringArray()
		for k in lv.keys:
			ks.append("%s obs=%s dorm=%.1f pos=%s yaw=%.2f vis=%s" % ["M" if k.master else "k", str(k.observed), k.dormant, str(k.global_transform.origin.round()), k.rotation.y, str(k.model.is_visible_in_tree())])
		print("keys ", ks.join(" | "))
	elif act.begins_with("stare"):
		# key i, awake (not frozen) but sleeping (dormant), 1.5 m in front of you
		var lv = w.levels[w.my_sector]
		var k = lv.keys[int(act.substr(5))]
		k.frozen = false
		k.dormant = 1e9
		var pl = w.player
		var f = -pl.cam.global_transform.basis.z
		f.y = 0
		f = f.normalized()
		k.global_transform.origin = pl.global_transform.origin + f * 1.5
		k.look_at(pl.global_transform.origin, Vector3.UP)
		k.rotation.x = 0
		var face = k.model.global_transform.xform(Vector3(0, k.model.get_meta("face_y"), 0))
		var to = face - pl.eye_pos()
		pl.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	elif act == "obs":
		var lv = w.levels[w.my_sector]
		var ks = PoolStringArray()
		for k in lv.keys:
			ks.append("%s obs=%s frz=%s dorm=%.0f d=%.2f" % ["M" if k.master else "k", str(k.observed), str(k.frozen), k.dormant, Vector2(k.global_transform.origin.x - w.player.global_transform.origin.x, k.global_transform.origin.z - w.player.global_transform.origin.z).length()])
		print("obs ", ks.join(" | "), " stare=", lv._stare, " wave=", lv.wave_started, " targets=", w.targets(lv.index).size())
	elif act.begins_with("revive"):
		w.revive_local(int(act.substr(6)))
	elif act == "wakeinfo":
		var pl = w.player
		print("wake: sector=%d waking=%.2f blur=%.2f eyes_visible=%s cam_h=%.2f pitch=%.2f controls=%s" % [w.my_sector, pl.waking, pl.wake_blur, str(w.hud.eyes.visible), pl.head.translation.y, pl.head.rotation.x, str(pl.controls)])
	elif act == "kill67":
		w.kill("67", "67 took you.")
	elif act == "gates":
		var lv = w.levels[w.my_sector]
		var gs = PoolStringArray()
		for g in lv.gates:
			gs.append("%d:%.1f" % [g.n, g.open])
		print("gates layout=%d %s nums=%s" % [lv.layout, gs.join(" "), str(lv.numerals.keys())])
	elif act == "grabmaster":
		var lv = w.levels[1]
		w.player.global_transform.origin = lv.master.global_transform.origin + Vector3(1.4, 0.1, 0)
		lv._grab()
	elif act.begins_with("op"):
		# an operative 2.4 m in front of the camera, facing it (args: op or opwalk)
		var pl = w.player
		var f = -pl.cam.global_transform.basis.z
		f.y = 0
		f = f.normalized()
		var a = load("res://scripts/avatar.gd").new()
		w.add_child(a)
		a.setup(7, "operative 07", Color(0.35, 0.8, 1.0))
		var at = pl.global_transform.origin + f * 2.4
		a.place(at, atan2(f.x, f.z))
		if act == "opwalk":
			a.speed = 3.0
			a._target = at + Vector3(0.001, 0, 0)
	elif act == "nohud":
		w.hud.get_child(0).visible = false
	elif act == "keytest":
		# one key 6 m ahead, awake; everything else asleep far away
		var lv = w.level
		var pl = w.player
		var f = -pl.cam.global_transform.basis.z
		f.y = 0
		f = f.normalized()
		for i in lv.keys.size():
			var k = lv.keys[i]
			k.dormant = 0.0 if i == 1 else 999.0
		var k1 = lv.keys[1]
		# a spot on the path 5-14 m away that the player can actually see
		var eye = pl.eye_pos()
		var spot = null
		for c in lv.demo_path:
			var d = Vector2(c.x - eye.x, c.z - eye.z).length()
			if d > 5.0 and d < 14.0 and pl.get_world().direct_space_state.intersect_ray(eye, c + Vector3(0, 1.4, 0), [pl], 1).empty():
				spot = c
				break
		if spot == null:
			print("no visible spot")
			return
		k1.global_transform.origin = spot + Vector3(0, 0.05, 0)
		var to = spot - pl.global_transform.origin
		pl.set_look(atan2(-to.x, -to.z), -0.05)
		k1.look_at(pl.global_transform.origin, Vector3.UP)
		k1.rotation.x = 0
	elif act == "grabtest":
		var lv = w.level
		for k in lv.keys:
			k.dormant = 999.0
		var m = lv.master
		var pl = w.player
		var to = m.global_transform.origin - pl.global_transform.origin
		print("before: exit_locked=%s master.taken=%s dist=%.1f" % [str(lv.exit_locked()), str(m.taken), to.length()])
		pl.global_transform.origin = m.global_transform.origin + Vector3(1.6, 0.1, 0)
		lv._grab()
		print("after: exit_locked=%s master.taken=%s enraged=%s visible=%s" % [str(lv.exit_locked()), str(m.taken), str(lv.keys[1].enraged), str(m.visible)])
	elif act == "keyclose":
		var pl = w.player
		var k1 = w.level.keys[1]
		var f = -pl.cam.global_transform.basis.z
		f.y = 0
		k1.global_transform.origin = pl.global_transform.origin + f.normalized() * 1.6
		k1.look_at(pl.global_transform.origin, Vector3.UP)
		k1.rotation.x = 0
	elif act == "keynear":
		var pl = w.player
		var k1 = w.level.keys[1]
		var to = k1.global_transform.origin - pl.global_transform.origin
		to.y = 0
		k1.global_transform.origin = pl.global_transform.origin + to.normalized() * 2.6
		pl.set_look(atan2(-to.x, -to.z), 0.12)
	elif act == "photo":
		w.photo.take()
	elif act == "photoinfo":
		print("photo: score=%s name=%s grade=%s evidence=%s" % [w.hud.photo_score.text, w.hud.photo_name.text, w.hud.photo_grade.text, w.hud.evidence.text])
	elif act == "keydist":
		var k1 = w.level.keys[1]
		print("key distance %.2f observed=%s" % [k1.global_transform.origin.distance_to(w.player.global_transform.origin), str(k1.observed)])
	elif act.begins_with("turn"):
		w.player.set_look(w.player._yaw + deg2rad(float(act.substr(4))), 0.0)
	elif act.begins_with("yaw"):
		w.player.set_look(deg2rad(float(act.substr(3))), 0.0)
	elif act == "boss":
		var lv = w.levels[w.my_sector]
		var on = 0
		for a in lv.anchors:
			on += 1 if a.on else 0
		print("boss fight=%d hp=%.1f/%.1f phase=%d shield=%s anchors=%d me=%s cells=%.1f dying=%s out=%s sink=%.1f act=%d" % [lv.fight, lv.hp, lv.hp_max, lv.phase, str(lv.shield), on, str((w.player.global_transform.origin - lv.center).round()), root.get_node("Game").brain_cells, str(w.dying), str(w.my_out), lv.ultra._sink, lv.ultra.body_act])
	elif act == "aimboss":
		var lv = w.levels[w.my_sector]
		var f = lv.ultra.face_world()
		var p = w.player.cam.global_transform.origin
		var to = f - p
		w.player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	elif act.begins_with("tp"):
		# tp<x>_<z>: stand there, relative to the middle of the hall (the pit)
		var lv = w.levels[w.my_sector]
		var xz = act.substr(2).split("_")
		w.player.global_transform.origin = lv.center + Vector3(float(xz[0]), 0.3, float(xz[1]))
		w.player.velocity = Vector3.ZERO
	elif act == "allanchors":
		var lv = w.levels[w.my_sector]
		for i in lv.anchors.size():
			if not lv.anchors[i].on:
				w.player.global_transform.origin = lv.anchors[i].pos + Vector3(1.5, 0.3, 0)
				lv.on_request(1, "anchor", [i])
	elif act.begins_with("uphoto"):
		w.levels[w.my_sector].on_request(1, "photo", ["ultra", int(act.substr(6))])
	elif act.begins_with("attack"):
		# attack<name>: slam / sweep / scream / call6 / call7, at you
		var lv = w.levels[w.my_sector]
		var kind = act.substr(6)
		var me = w.player.global_transform.origin
		match kind:
			"slam":
				lv._emit("slam", [0, me.x, me.z, 1.3])
			"sweep":
				var ang = atan2(me.x - lv.center.x, me.z - lv.center.z)
				lv._emit("sweep", [0, ang - 1.4, ang + 1.4, 1.2, 0.9])
			"scream":
				lv._emit("scream", [2.0])
			"call6", "call7":
				lv._emit("call", [int(kind.substr(4)), 2.2, 4.2])
		lv._next_attack = 9999.0
	elif act == "nob":
		w.levels[w.my_sector].ultra.model.visible = false
		w.set_process(false)
	elif act == "nolamps":
		for l in w.levels[w.my_sector].lamps:
			l.visible = false
	elif act == "noshield":
		w.levels[w.my_sector].ultra.model.get_node("shield").visible = false
		w.levels[w.my_sector].ultra.set_physics_process(false)
	elif act == "lightstat":
		var n = 0
		var lit = []
		for l in w.get_tree().get_nodes_in_group("__none__"):
			pass
		_lights(w, lit)
		print("lights visible: ", lit.size(), " ", lit)
	elif act == "slab6" or act == "slab7":
		# stand in the middle of a slab with that number, ~15-25 m from the pit
		var lv = w.levels[w.my_sector]
		var want = int(act.substr(4))
		for c in lv.tiles:
			var t = lv.tiles[c]
			var p = lv._tile_center(c)
			var r = Vector2(p.x - lv.center.x, p.z - lv.center.z).length()
			if t.kind == want and r > 15.0 and r < 25.0:
				w.player.global_transform.origin = p + Vector3(0, 0.3, 0)
				w.player.velocity = Vector3.ZERO
				print("on slab ", c, " kind ", t.kind)
				break
	elif act == "exitinfo":
		var lv = w.levels[w.my_sector]
		var d = w.doors.get(lv.index)
		print("exit locked=%s missions=%s door=%s" % [str(lv.exit_locked()), str(lv.missions), str(d != null)])
	elif act == "bossdie":
		var lv = w.levels[w.my_sector]
		lv._emit("die", [1])
		lv.mission_set("ultra", 1, 1)
	elif act == "stickon" or act == "stickoff":
		# a thumb on the fixed stick, pushed forward (stickoff lifts it)
		var tc = null
		for c in root.get_children():
			for c2 in [c] + c.get_children():
				if c2.has_method("_stick_center"):
					tc = c2
		if tc == null:
			print("no touch controls")
			return
		var at = tc._stick_center()
		var ev = InputEventScreenTouch.new()
		ev.index = 0
		ev.position = at + Vector2(10, 5)
		ev.pressed = act == "stickon"
		Input.parse_input_event(ev)
		if act == "stickon":
			var dr = InputEventScreenDrag.new()
			dr.index = 0
			dr.position = at + Vector2(0, -90)
			Input.parse_input_event(dr)
		print("stick ", act, " center ", at, " player ", w.player.global_transform.origin.round())
	elif act.begins_with("stk"):
		# stkglitch: a second finger lands, the stick's finger gets a false release and moves on
		# stkinfo: the stick's state · stklift: the thumb really goes
		var tc = null
		for c in root.get_children():
			for c2 in [c] + c.get_children():
				if c2.has_method("_stick_center"):
					tc = c2
		var at = tc._stick_center()
		if act == "stkglitch":
			var e1 = InputEventScreenTouch.new()
			e1.index = 1
			e1.position = Vector2(900, 200)
			e1.pressed = true
			Input.parse_input_event(e1)
			var e2 = InputEventScreenTouch.new()
			e2.index = 0
			e2.position = at + Vector2(0, -90)
			e2.pressed = false
			Input.parse_input_event(e2)
		elif act == "stkmove":
			var dr = InputEventScreenDrag.new()
			dr.index = 0
			dr.position = at + Vector2(20, -95)
			Input.parse_input_event(dr)
		elif act == "stkcorner":
			# a thumb comes down in the corner of the stick's side, off the middle, and rests
			var e4 = InputEventScreenTouch.new()
			e4.index = 0
			e4.position = at + Vector2(-80, 120)
			e4.pressed = true
			Input.parse_input_event(e4)
		elif act == "stklift":
			var e3 = InputEventScreenTouch.new()
			e3.index = 0
			e3.position = at + Vector2(20, -95)
			e3.pressed = false
			Input.parse_input_event(e3)
		print("stick id=%d vec=%s input=%s pos=%s" % [tc._stick_id, str(tc._stick_vec), str(Input.get_vector("move_left", "move_right", "move_forward", "move_back")), str(w.player.global_transform.origin.round())])
	elif act == "faceenemy":
		# stand 3.5 m in front of this sector's brainrot, held still, looking at its face
		var e = null
		for x in w.enemies:
			if is_instance_valid(x) and x.sector == w.my_sector:
				e = x
				break
		if e == null:
			print("no enemy here")
			return
		e.frozen = true
		if "dormant" in e:
			e.dormant = 999.0
		var f = -e.global_transform.basis.z
		f.y = 0
		f = f.normalized()
		var at = e.global_transform.origin + f * 3.5
		at.y = e.global_transform.origin.y + 0.1
		w.player.global_transform.origin = at
		var face = e.global_transform.origin + Vector3(0, e.height * 0.8, 0)
		var to = face - w.player.cam.global_transform.origin
		w.player.set_look(atan2(-to.x, -to.z), atan2(to.y, Vector2(to.x, to.z).length()))
	elif act == "noattack":
		if "_next_attack" in w.levels[w.my_sector]:
			w.levels[w.my_sector]._next_attack = 9999.0
	elif act == "jumpdown":
		Input.action_press("jump")
	elif act == "jumpup":
		Input.action_release("jump")
	elif act == "census":
		var counts = {}
		_census(w, counts)
		var keys = counts.keys()
		keys.sort()
		for k in keys:
			print("  ", k, ": ", counts[k])


func _lights(nd: Node, out: Array) -> void:
	if nd is Light and nd.is_visible_in_tree():
		out.append("%s@%s m%d" % [nd.get_class(), str(nd.global_transform.origin.round()), nd.light_cull_mask])
	for c in nd.get_children():
		_lights(c, out)


func _census(nd: Node, counts: Dictionary) -> void:
	if nd is GeometryInstance and nd.is_visible_in_tree():
		var k = nd.get_class()
		if nd is MeshInstance and nd.mesh:
			k += "(" + str(nd.mesh.get_faces().size() / 3) + "f)" if nd.mesh.get_faces().size() > 3000 else ""
		k += " L" + str(nd.layers)
		counts[k] = counts.get(k, 0) + 1
	if nd is Light and nd.is_visible_in_tree():
		counts["Light " + nd.get_class()] = counts.get("Light " + nd.get_class(), 0) + 1
	for c in nd.get_children():
		_census(c, counts)


# ------------------------------------------------------------------ recording (rec=DIR)
func _rec_players(nd: Node, acc: Array) -> void:
	if nd is AudioStreamPlayer or nd is AudioStreamPlayer3D:
		acc.append(nd)
	for c in nd.get_children():
		_rec_players(c, acc)


func _rec_audio() -> void:
	var au = root.get_node("Audio")
	var lst = []
	var cam = au.listener_cam
	if cam != null and is_instance_valid(cam) and cam.is_inside_tree():
		var tr = cam.global_transform
		lst = [tr.origin.x, tr.origin.y, tr.origin.z, tr.basis.x.x, tr.basis.x.y, tr.basis.x.z]
	var m = AudioServer.get_bus_index("Master")
	var buses = [AudioServer.is_bus_mute(m), AudioServer.is_bus_mute(AudioServer.get_bus_index("SFX")),
		AudioServer.is_bus_mute(AudioServer.get_bus_index("Amb")), AudioServer.get_bus_volume_db(m)]
	var fx = [au._dist.drive, au._lp.cutoff_hz, au._reverb.wet, au._reverb.room_size]
	var rows = []
	var ps = []
	_rec_players(root, ps)
	for p in ps:
		if not p.playing or p.stream == null:
			continue
		var id = p.get_instance_id()
		var row = {"id": id, "s": p.stream.resource_path, "p": p.pitch_scale, "b": p.bus}
		if p is AudioStreamPlayer3D:
			var o = p.global_transform.origin
			row["k"] = "3d"
			row["v"] = p.unit_db
			row["x"] = [o.x, o.y, o.z]
			row["md"] = p.max_distance
			row["us"] = p.unit_size
			row["c"] = p.attenuation_filter_cutoff_hz
		else:
			row["k"] = "2d"
			row["v"] = p.volume_db
		if not _rec_seen.has(id):
			_rec_seen[id] = true
			row["new"] = true
			row["off"] = p.get_playback_position()
		rows.append(row)
	_rec_log.store_line(to_json({"f": n, "L": lst, "B": buses, "fx": fx, "P": rows}))


func _dolly_step() -> void:
	if _dolly == null or _dcam == null or not is_instance_valid(_dcam):
		return
	var d = _dolly
	var pos: Vector3
	var look: Vector3
	if d.has("path"):
		var path: Array = d.path
		var p = _along(path, d.u)
		var ahead = _along(path, d.u + 2.2)
		var walk = clamp(d.t / 0.6, 0.0, 1.0)
		if d.has("stop_at"):
			walk *= clamp((d.stop_at - d.u) / 1.6, 0.0, 1.0)
		d.u += d.speed / 30.0 * walk
		var bob = sin(d.u / 0.72 * PI) 
		pos = p + Vector3(0, 1.62 + abs(bob) * 0.035 * d.bob, 0) + (ahead - p).normalized().cross(Vector3.UP) * bob * 0.02 * d.bob
		look = ahead + Vector3(0, 1.5, 0)
		var w = root.find_node("World", true, false)
		if w and w.player:
			w.player.global_transform.origin = p + Vector3(0, 0.1, 0)
			w.player.velocity = Vector3.ZERO
			var dirv = ahead - p
			w.player.set_look(atan2(-dirv.x, -dirv.z), 0.0)
	else:
		var k = smoothstep(0.0, 1.0, clamp(d.t / max(d.dur, 0.01), 0.0, 1.0))
		pos = d.a.linear_interpolate(d.b, k)
		look = d.la.linear_interpolate(d.lb, k)
	if pos.distance_to(look) > 0.01:
		_dcam.look_at_from_position(pos, look, Vector3.UP)
	if not _dcam.current:
		_dcam.make_current()
	d.t += 1.0 / 30.0


## A point `u` metres along a polyline (flat), clamped to its ends.
func _along(path: Array, u: float) -> Vector3:
	if path.empty():
		return Vector3.ZERO
	var left = max(u, 0.0)
	for i in range(path.size() - 1):
		var seg = path[i + 1] - path[i]
		var l = seg.length()
		if left <= l:
			return path[i] + seg * (left / max(l, 0.001))
		left -= l
	return path[-1]

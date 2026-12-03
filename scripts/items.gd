extends Node
## The items an operative brings into a run (bought with coins, wallet.gd). One use each.
##   flare        dropped in front of you: a red light on everything round it for 30 s
##   spare cell   the torch, stronger and wider, for the rest of the sector you are in
##   decoy tape   thrown ahead: it plays a shout, and he goes to look
##   lucky key    (always on) your first photo in each sector counts double
##   second wind  (always on) once, when you go down, you get back up at the door
## The active three are on the hud's item slots: 1 / 2 (or g / h), the d-pad, or the touch buttons.

const FLARE_TIME = 30.0
const DECOY_TIME = 11.0
const DECOY_RANGE = 14.0
const ACTIVE = ["flare", "cell", "decoy"]

var world
var cell_sector = -1          # spare cell: the sector your torch is stronger in
var _flares = []              # [{node, light, pos, t, sector}]
var _decoys = []              # [{node, led, t}]
var _lucky_off = {}           # offline: sectors where the lucky key already paid


## The usable items you still have this run, in the order the hud shows them.
func slots() -> Array:
	var out = []
	for id in Wallet.loadout + Wallet.run_items.keys():
		if id in ACTIVE and Wallet.has_item(id) and not id in out:
			out.append(id)
	return out


## Every item you brought (the hud lists the passive ones too).
func brought() -> Array:
	var out = []
	for id in Wallet.run_items.keys():
		if Wallet.has_item(id):
			out.append(id)
	return out


## Use the item in slot i (0 or 1).
func use_slot(i: int) -> void:
	var s = slots()
	if i < 0 or i >= s.size():
		return
	use(s[i])


func use(id: String) -> void:
	var p = world.player
	if p == null or world.my_out or world.dying or world.completing or not Wallet.has_item(id):
		return
	var pos = Vector3.ZERO
	match id:
		"flare":
			pos = _ahead(2.2)
		"decoy":
			pos = _ahead(DECOY_RANGE)
		"cell":
			pos = p.global_transform.origin
	Wallet.use_item(id)
	if world.hud:
		world.hud.set_items(self)
	if Net.active():
		Net.request("item", [id, pos])
	else:
		on_item(1, id, pos, world.my_sector)


## Where a thrown thing lands: along your look, short of a wall, on the floor.
func _ahead(dist: float) -> Vector3:
	var cam: Camera = world.player.cam
	var from = cam.global_transform.origin
	var dir = -cam.global_transform.basis.z
	dir.y = clamp(dir.y, -0.5, 0.25)
	dir = dir.normalized()
	var space = cam.get_world().direct_space_state
	var to = from + dir * dist
	var hit = space.intersect_ray(from, to, [world.player], Geo.LAYER_WORLD)
	if not hit.empty():
		to = hit.position - dir * 0.4
	var down = space.intersect_ray(to + Vector3(0, 0.3, 0), to + Vector3(0, -6, 0), [world.player], Geo.LAYER_WORLD)
	return down.position if not down.empty() else Vector3(to.x, world.player.global_transform.origin.y, to.z)


## Every machine: operative pid used an item (Net "item" event, or straight here offline).
func on_item(pid: int, id: String, pos: Vector3, sector: int) -> void:
	var me = Net.my_id() if Net.active() else 1
	match id:
		"flare":
			_flare(pos, sector)
			if world.hud and pid != me:
				world.hud.subtitle("%s lit a flare." % Net.pname(pid), 2.5)
		"decoy":
			_decoy(pos)
			if (not Net.active()) or Net.is_server():
				for e in world.enemies:
					if is_instance_valid(e) and e.has_method("lure") and world.sector_at(e.global_transform.origin) == sector:
						e.lure(pos, DECOY_TIME - 1.0)
			if world.hud and pid != me:
				world.hud.subtitle("%s threw a decoy tape." % Net.pname(pid), 2.5)
		"cell":
			if pid == me:
				cell_sector = sector
				Audio.play("nv_on", -2.0, 0.8)
				if world.hud:
					world.hud.subtitle("spare cell in.   the torch is stronger for this sector.", 3.5)


func _flare(pos: Vector3, sector: int) -> void:
	var n = Spatial.new()
	world.add_child(n)
	n.global_transform.origin = pos
	var stick = Models.part(n, Models.cyl(0.018, 0.018, 0.26, 8, 1), Mats.std(Color(0.7, 0.08, 0.05), 0.6), Vector3(0, 0.03, 0), Vector3(0, 0, 80))
	var tip = Models.part(n, Models.sphere(0.03, -1, 8, 4), Mats.glow(Color(1.0, 0.35, 0.25), 6.0), Vector3(-0.13, 0.05, 0))
	var light = OmniLight.new()
	light.light_color = Color(1.0, 0.25, 0.15)
	light.light_energy = 2.4
	light.omni_range = 9.0
	light.omni_attenuation = 1.6
	light.translation = Vector3(-0.13, 0.25, 0)
	n.add_child(light)
	var sparks = CPUParticles.new()
	sparks.amount = 26
	sparks.lifetime = 0.7
	sparks.direction = Vector3(0, 1, 0)
	sparks.spread = 35.0
	sparks.initial_velocity = 1.4
	sparks.gravity = Vector3(0, -3.0, 0)
	sparks.scale_amount = 0.02
	sparks.mesh = Models.sphere(1.0, -1, 4, 2)
	sparks.material_override = Mats.glow(Color(1.0, 0.55, 0.3), 5.0)
	sparks.translation = Vector3(-0.13, 0.05, 0)
	n.add_child(sparks)
	Models.set_layers(n, 1 | Geo.VIS_ACTOR)
	Audio.play_at("flash_on", pos + Vector3(0, 0.3, 0), world, -2.0, 0.55, 25.0)
	_flares.append({"node": n, "light": light, "tip": tip, "pos": pos + Vector3(0, 0.3, 0), "t": FLARE_TIME, "sector": sector})
	if _flares.size() > 3:
		_drop_flare(0)


func _drop_flare(i: int) -> void:
	var f = _flares[i]
	if is_instance_valid(f.node):
		f.node.queue_free()
	_flares.remove(i)


func _decoy(pos: Vector3) -> void:
	var n = Spatial.new()
	world.add_child(n)
	n.global_transform.origin = pos
	n.rotation.y = randf() * TAU
	Models.part(n, Models.box(Vector3(0.19, 0.03, 0.12)), Mats.std(Color(0.08, 0.08, 0.09), 0.5), Vector3(0, 0.016, 0))
	Models.part(n, Models.box(Vector3(0.15, 0.002, 0.05)), Mats.std(Color(0.85, 0.82, 0.7), 0.7), Vector3(0, 0.033, -0.02))
	var led = Models.part(n, Models.sphere(0.008, -1, 6, 3), Mats.glow(Color(1.0, 0.1, 0.05), 6.0), Vector3(0.07, 0.035, 0.04))
	Models.set_layers(n, 1 | Geo.VIS_ACTOR)
	_decoys.append({"node": n, "led": led, "t": DECOY_TIME, "next": 0.4, "pos": pos})


func _process(delta: float) -> void:
	if world == null:
		return
	var lit = {}
	for i in range(_flares.size() - 1, -1, -1):
		var f = _flares[i]
		f.t -= delta
		if f.t <= 0.0 or not is_instance_valid(f.node):
			_drop_flare(i)
			continue
		var k = clamp(f.t / 3.0, 0.0, 1.0) * (0.82 + 0.18 * sin(OS.get_ticks_msec() * 0.031 + i) * sin(OS.get_ticks_msec() * 0.017))
		f.light.light_energy = 2.4 * k
		lit[f.sector] = [f.pos, k]
	# the sectors' own shaders see the newest flare of each
	for s in world.levels.size():
		var lv = world.levels[s]
		if lv.dark:
			lv.torch_param("flare", Plane(lit[s][0].x, lit[s][0].y, lit[s][0].z, lit[s][1] * 1.2) if lit.has(s) else Plane(0, 0, 0, 0))
	for i in range(_decoys.size() - 1, -1, -1):
		var d = _decoys[i]
		d.t -= delta
		if d.t <= 0.0 or not is_instance_valid(d.node):
			if is_instance_valid(d.node):
				d.node.queue_free()
			_decoys.remove(i)
			continue
		d.led.visible = fmod(d.t, 0.6) > 0.3
		d.next -= delta
		if d.next <= 0.0 and d.t > 2.0:
			# the tape plays the shout, with the hiss of the tape under it
			d.next = rand_range(2.2, 3.2)
			Audio.play_at("shout", d.pos + Vector3(0, 0.2, 0), world, 4.0, rand_range(0.86, 0.96), 70.0)
			Audio.play_at("static", d.pos + Vector3(0, 0.2, 0), world, -10.0, 1.0, 20.0)


## Server (or offline): the lucky key doubles pid's first paying photo in its sector.
func lucky(pid: int) -> bool:
	var lv = world.level_of(pid)
	var s = str(lv.index if lv else 0)
	if Net.active():
		if not Net.players.has(pid) or int(Net.players[pid].get("run", {}).get("lucky", 0)) <= 0:
			return false
		var used: Dictionary = Net.players[pid].get("lucky", {})
		if used.has(s):
			return false
		used[s] = true
		Net.players[pid].lucky = used
		return true
	if not Wallet.has_item("lucky") or _lucky_off.has(s):
		return false
	_lucky_off[s] = true
	return true

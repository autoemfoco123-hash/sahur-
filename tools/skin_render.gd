extends SceneTree
## Every suit in a row, lit like the shop's turntable: a check (and the screenshots).
##   xvfb-run -a -s "-screen 0 1920x1080x24" godot3 --path . --resolution 1920x1080 \
##     -s tools/skin_render.gd out=/tmp/skins.png [only=dummy,tung] [yaw=20] [dist=7]
var n = 0
var out = "/tmp/skins.png"
var only = []
var yaw = 15.0
var dist = 0.0


func _initialize() -> void:
	for x in OS.get_cmdline_args():
		if x.begins_with("out="):
			out = x.substr(4)
		elif x.begins_with("only="):
			only = x.substr(5).split(",")
		elif x.begins_with("yaw="):
			yaw = float(x.substr(4))
		elif x.begins_with("dist="):
			dist = float(x.substr(5))


func _setup() -> void:
	var w = Spatial.new()
	root.add_child(w)
	var we = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.05, 0.05, 0.06)
	env.ambient_light_color = Color(0.5, 0.5, 0.55)
	env.ambient_light_energy = 0.35
	we.environment = env
	w.add_child(we)
	var OM = load("res://scripts/operative_model.gd")
	var ids = []
	for s in load("res://scripts/wallet.gd").SKINS:
		if only.empty() or s.id in only:
			ids.append(s.id)
	var cols = min(ids.size(), 7)
	var rows = int(ceil(ids.size() / float(cols)))
	for i in ids.size():
		var m = OM.build(Color(1.0, 0.78, 0.25), ids[i])
		w.add_child(m)
		m.translation = Vector3((i % cols - (cols - 1) * 0.5) * 0.95, (rows - 1 - int(i / cols)) * 2.25, 0)
		m.rotation_degrees.y = 180 + yaw
		var l = Label3D.new()
		l.text = ids[i]
		l.pixel_size = 0.004
		l.translation = m.translation + Vector3(0, -0.15, 0.3)
		w.add_child(l)
	var key = DirectionalLight.new()
	key.light_energy = 1.1
	key.rotation_degrees = Vector3(-30, 25, 0)
	w.add_child(key)
	var fill = DirectionalLight.new()
	fill.light_energy = 0.35
	fill.light_color = Color(0.6, 0.7, 1.0)
	fill.rotation_degrees = Vector3(-10, -40, 0)
	w.add_child(fill)
	var cam = Camera.new()
	w.add_child(cam)
	cam.fov = 40
	var d = dist if dist > 0.0 else max(cols * 0.95 * 0.5 / tan(deg2rad(32.0)), rows * 2.25 * 0.5 / tan(deg2rad(19.0))) + 0.4
	cam.look_at_from_position(Vector3(0, (rows - 1) * 1.12 + 1.0, d), Vector3(0, (rows - 1) * 1.12 + 0.95, 0), Vector3.UP)
	cam.current = true


func _idle(_d: float) -> bool:
	if n == 0:
		_setup()
	n += 1
	if n == 8:
		var img = root.get_texture().get_data()
		img.flip_y()
		img.save_png(out)
	return n > 8

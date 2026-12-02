extends SceneTree
## Dev tool: an astronaut of the 2011 crew, walking in place, seen from the side and the front.
##   godot3 --path . -s tools/crew_preview.gd out=/tmp/crew spd=2.2 [talk] [wave]
var n = 0
var out = "/tmp/crew"
var spd = 2.2
var a
var cam: Camera
var shots = []
var view = "side"

func _initialize() -> void:
	for x in OS.get_cmdline_args():
		if x.begins_with("out="):
			out = x.substr(4)
		elif x.begins_with("spd="):
			spd = float(x.substr(4))
		elif x.begins_with("view="):
			view = x.substr(5)

func _setup() -> void:
	var w = Spatial.new()
	root.add_child(w)
	var we = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.2, 0.22, 0.26)
	env.ambient_light_color = Color(0.9, 0.9, 0.95)
	env.ambient_light_energy = 0.5
	we.environment = env
	w.add_child(we)
	var sun = DirectionalLight.new()
	sun.rotation_degrees = Vector3(-40, 30, 0)
	w.add_child(sun)
	var floor_m = MeshInstance.new()
	var pm = PlaneMesh.new()
	pm.size = Vector2(10, 10)
	floor_m.mesh = pm
	w.add_child(floor_m)
	a = load("res://scripts/enemies/crew.gd").actor("kaseoh", Color(1.0, 0.78, 0.25))
	w.add_child(a)
	if "talk" in OS.get_cmdline_args():
		a.talking = 99.0
	if "wave" in OS.get_cmdline_args():
		a.wave = 1.0
	if "aim" in OS.get_cmdline_args():
		a.set_armed(true)
		a.aim = 999.0
	if "kneel" in OS.get_cmdline_args():
		a.kneel_to = 1.0
		a.kneel = 1.0
		a.head_down = 0.42
	cam = Camera.new()
	w.add_child(cam)
	cam.current = true
	if view == "side":
		cam.fov = 40.0
		cam.look_at_from_position(Vector3(3.0, 0.95, 0), Vector3(0, 0.95, 0), Vector3.UP)
	elif view == "front":
		cam.fov = 40.0
		cam.look_at_from_position(Vector3(0.3, 1.0, -3.0), Vector3(0, 0.95, 0), Vector3.UP)
	elif view == "3ql":
		cam.fov = 38.0
		cam.look_at_from_position(Vector3(-2.1, 1.45, -2.1), Vector3(0, 1.2, 0), Vector3.UP)
	else:
		cam.fov = 38.0
		cam.look_at_from_position(Vector3(2.1, 1.35, -2.1), Vector3(0, 0.95, 0), Vector3.UP)

func _idle(_d: float) -> bool:
	n += 1
	if n == 2:
		_setup()
	if n > 2 and "pose" in OS.get_cmdline_args():
		# a known pose: left leg +0.6 at the hip, left knee +0.8, right arm +0.8, right elbow +0.8
		a._j.legL.rotation.x = 0.6
		a._j.kneeL.rotation.x = 0.8
		a._j.armR.rotation.x = 0.8
		a._j.elbowR.rotation.x = 0.8
	elif n > 2:
		a._animate(1.0 / 30.0, spd)
	# one full stride takes (stride / spd) seconds: 8 frames spread across it, after a warm up
	if n >= 60 and (n - 60) % 3 == 0 and shots.size() < 8:
		var img = root.get_texture().get_data()
		img.flip_y()
		shots.append(img)
	if shots.size() >= 8:
		var w0 = shots[0].get_width() / 2
		var h0 = shots[0].get_height() / 2
		var sheet = Image.new()
		sheet.create(w0 * 4, h0 * 2, false, Image.FORMAT_RGB8)
		for i in shots.size():
			var im: Image = shots[i]
			im.resize(w0, h0)
			im.convert(Image.FORMAT_RGB8)
			sheet.blit_rect(im, Rect2(0, 0, w0, h0), Vector2((i % 4) * w0, (i / 4) * h0))
		sheet.save_png(out + ".png")
		return true
	return false

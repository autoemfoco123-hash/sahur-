extends SceneTree
## The app icon's picture: Tung's face caught in the goggle torch, everything else black.
## tools/app_icon.py turns it into every platform's icon.
##   xvfb-run -a -s "-screen 0 2048x2048x24" godot3 --path . --resolution 2048x2048 \
##     -s tools/icon_render.gd out=/tmp/icon_face.png
var n = 0
var out = "/tmp/icon_face.png"


func _initialize() -> void:
	for x in OS.get_cmdline_args():
		if x.begins_with("out="):
			out = x.substr(4)


func _setup() -> void:
	var w = Spatial.new()
	root.add_child(w)
	var we = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0, 0, 0)
	env.ambient_light_color = Color(0.6, 0.5, 0.42)
	env.ambient_light_energy = 0.03
	we.environment = env
	w.add_child(we)
	var TM = load("res://scripts/tung_model.gd")
	var m = TM.build()
	w.add_child(m)
	TM.set_tear(0.0)
	var cam = Camera.new()
	w.add_child(cam)
	cam.fov = 32.0
	cam.look_at_from_position(Vector3(0.0, 2.24, -1.32), Vector3(0, 2.21, 0), Vector3.UP)
	cam.current = true
	# the torch: strapped to the goggles, held low and a little right, a tight warm beam into the grin
	var torch = SpotLight.new()
	torch.light_color = Color(1.0, 0.93, 0.78)
	torch.light_energy = 4.2
	torch.spot_range = 6.0
	torch.spot_angle = 17.0
	torch.spot_angle_attenuation = 2.2
	torch.spot_attenuation = 0.6
	w.add_child(torch)
	torch.look_at_from_position(Vector3(0.1, 2.14, -1.3), Vector3(0.0, 2.2, 0), Vector3.UP)
	# a faint cold kick from below, so the jaw and the teeth separate from the black
	var under = OmniLight.new()
	under.light_color = Color(0.55, 0.62, 0.8)
	under.light_energy = 0.6
	under.omni_range = 1.2
	under.translation = Vector3(-0.15, 1.75, -0.6)
	w.add_child(under)


func _idle(_d: float) -> bool:
	if n == 0:
		_setup()
	n += 1
	if n == 6:
		var img = root.get_texture().get_data()
		img.flip_y()
		img.save_png(out)
	return n > 6

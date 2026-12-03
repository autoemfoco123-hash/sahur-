extends SceneTree
## Dev tool: the Tung model under an office lamp, from a few angles.
##   godot3 --path . -s tools/tung_preview.gd out=/tmp/tung [tear=0.5]
var n = 0
var out = "/tmp/tung"
var tear = 0.0
var m
var cam: Camera
const VIEWS = [
	["front", Vector3(0.0, 1.75, -3.6), Vector3(0, 1.4, 0), 50.0],
	["face", Vector3(0.0, 2.28, -0.95), Vector3(0, 2.2, 0), 42.0],
	["3q", Vector3(2.0, 1.9, -2.6), Vector3(0, 1.3, 0), 50.0],
	["side", Vector3(3.4, 1.5, 0.0), Vector3(0, 1.3, 0), 50.0],
	["low", Vector3(0.4, 0.9, -1.6), Vector3(0, 2.0, 0), 70.0],
]

func _initialize() -> void:
	for x in OS.get_cmdline_args():
		if x.begins_with("out="):
			out = x.substr(4)
		elif x.begins_with("tear="):
			tear = float(x.substr(5))

func _setup() -> void:
	var w = Spatial.new()
	root.add_child(w)
	var we = WorldEnvironment.new()
	var env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.52, 0.36)
	env.ambient_light_color = Color(0.92, 0.88, 0.62)
	env.ambient_light_energy = 0.45
	we.environment = env
	w.add_child(we)
	var lamp = OmniLight.new()
	lamp.light_color = Color(1.0, 0.95, 0.8)
	lamp.light_energy = 1.6
	lamp.omni_range = 7.0
	lamp.translation = Vector3(0.6, 2.7, -1.6)
	w.add_child(lamp)
	var floor_m = MeshInstance.new()
	var pm = PlaneMesh.new()
	pm.size = Vector2(12, 12)
	floor_m.mesh = pm
	var fmat = SpatialMaterial.new()
	fmat.albedo_color = Color(0.45, 0.42, 0.3)
	floor_m.material_override = fmat
	w.add_child(floor_m)
	var TM = load("res://scripts/tung_model.gd")
	m = TM.build()
	w.add_child(m)
	TM.set_tear(tear)
	cam = Camera.new()
	w.add_child(cam)
	cam.current = true

func _idle(_d: float) -> bool:
	if n == 0:
		_setup()
	n += 1
	var vi = (n - 4) / 3
	if n >= 4 and (n - 4) % 3 == 0 and vi < VIEWS.size():
		var v = VIEWS[vi]
		cam.fov = v[3]
		cam.look_at_from_position(v[1], v[2], Vector3.UP)
	if n >= 4 and (n - 4) % 3 == 2 and vi < VIEWS.size():
		var img = root.get_texture().get_data()
		img.flip_y()
		img.save_png("%s/%s.png" % [out, VIEWS[vi][0]])
	return n > 4 + VIEWS.size() * 3 + 2

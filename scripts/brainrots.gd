class_name Brainrots
## Model factory (kept apart from Models so Godot 3 sees no cyclic class references).


## Dedicated server: no body to draw, just the facts the AI needs.
static func build_headless(id: String) -> Spatial:
	var m = Spatial.new()
	m.set_meta("height", {"tung": 1.95, "keys": 2.32, "khaby": 2.86, "67": 2.46, "ultra": 22.0, "crew": 1.85}.get(id, 1.8))
	m.set_meta("display", "tung tung tung sahur" if id == "tung" else id)
	return m


static func build(id: String) -> Spatial:
	var m: Spatial
	match id:
		"tposer":
			m = Models2.tposer()
		"keys":
			m = load("res://scripts/keys_model.gd").build()
		"khaby":
			m = load("res://scripts/khaby_model.gd").build()
		"67":
			m = load("res://scripts/sixseven_model.gd").build()
		"ultra":
			m = load("res://scripts/ultra_model.gd").build()
		"crew":
			m = load("res://scripts/operative_model.gd").build(Color(0.92, 0.92, 0.9))
			m.set_meta("height", 1.85)
			m.set_meta("display", "crew")
		_:
			m = TungModel.build()
	Models.set_layers(m, Geo.VIS_ACTOR if id == "ultra" else 1 | Geo.VIS_ACTOR)
	m.set_meta("photo_id", id)
	m.set_meta("face_y", {"tung": 2.27, "keys": load("res://scripts/keys_model.gd").BOW_Y, "khaby": load("res://scripts/khaby_model.gd").EYE_Y - 0.12, "67": 1.55, "ultra": 17.9}.get(id, m.get_meta("height") * 0.85))
	m.add_to_group("photographable")
	return m

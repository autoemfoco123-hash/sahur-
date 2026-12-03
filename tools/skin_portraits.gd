extends SceneTree
## The wardrobe's suit pictures (textures/skins/<id>.png): every suit on the real turntable, for
## potato and safe graphics, where the 3d turntable is off, and while it is starting.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot3 --path . -s tools/skin_portraits.gd
## then import them: xvfb-run -a godot3 --path . -e --quit

const SCALE = 1.5             # a little sharper than the card's 300 x 290
const OUT = "res://textures/skins"

var w
var ids = []
var i = -1
var wait = 0


func _initialize() -> void:
	call_deferred("_setup")


func _setup() -> void:
	for e in root.get_node("Wallet").SKINS:
		ids.append(e.id)
	w = load("res://scripts/wardrobe.gd").new()
	root.add_child(w)
	w.start_turntable()
	var vpc = w.vp.get_parent()
	vpc.stretch = false
	w.vp.size = Vector2(300, 290) * SCALE
	w.set_process(false)          # still: no spin, no storm flash
	Directory.new().make_dir_recursive(OUT)


func _idle(_d: float) -> bool:
	if w == null or w.vp == null:
		return false
	wait -= 1
	if wait > 0:
		return false
	if i >= 0:
		var img: Image = w.vp.get_texture().get_data()
		img.flip_y()
		img.save_png("%s/%s.png" % [OUT, ids[i]])
		print("portrait ", ids[i])
	i += 1
	if i >= ids.size():
		return true
	w._show_model(ids[i])
	w.model.rotation.y = PI + 0.35
	wait = 8
	return false

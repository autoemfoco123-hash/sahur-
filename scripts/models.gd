class_name Models
## Mesh helpers for the code-built models. Every model faces -Z. (Godot 3)


static func part(parent: Spatial, mesh: Mesh, mat: Material, pos := Vector3.ZERO, rot := Vector3.ZERO, scl := Vector3.ONE) -> MeshInstance:
	var mi = MeshInstance.new()
	mi.mesh = mesh
	mi.material_override = mat
	parent.add_child(mi)
	mi.translation = pos
	mi.rotation_degrees = rot
	mi.scale = scl
	return mi


static func pivot(parent: Spatial, pname: String, pos := Vector3.ZERO) -> Spatial:
	var n = Spatial.new()
	n.name = pname
	parent.add_child(n)
	n.translation = pos
	return n


static func sphere(r: float, h := -1.0, seg := 32, rings := 16) -> SphereMesh:
	var m = SphereMesh.new()
	m.radius = r
	m.height = r * 2.0 if h < 0.0 else h
	m.radial_segments = seg
	m.rings = rings
	return m


static func cyl(top: float, bot: float, h: float, seg := 24, rings := 4) -> CylinderMesh:
	var m = CylinderMesh.new()
	m.top_radius = top
	m.bottom_radius = bot
	m.height = h
	m.radial_segments = seg
	m.rings = rings
	return m


static func box(s: Vector3) -> CubeMesh:
	var m = CubeMesh.new()
	m.size = s
	return m


## Box with a vertex every ~`step` metres (for per-vertex lighting on potato).
static func box_sub(s: Vector3, step := 0.6) -> CubeMesh:
	var m = CubeMesh.new()
	m.size = s
	m.subdivide_width = int(max(s.x / step - 1.0, 0.0))
	m.subdivide_height = int(max(s.y / step - 1.0, 0.0))
	m.subdivide_depth = int(max(s.z / step - 1.0, 0.0))
	return m


## A ring lying flat (round the y axis), built here so it also works on engines without TorusMesh
## (the xbox build is made with Godot 3.5). inner / outer: the hole's and the outside's radius.
static func torus(inner: float, outer: float, rings := 32, rseg := 16) -> ArrayMesh:
	var mid = (inner + outer) * 0.5
	var tube = (outer - inner) * 0.5
	var verts = PoolVector3Array()
	var norms = PoolVector3Array()
	var uvs = PoolVector2Array()
	var idx = PoolIntArray()
	for i in rings + 1:
		var a = TAU * i / rings
		var dir = Vector3(cos(a), 0, sin(a))
		for j in rseg + 1:
			var b = TAU * j / rseg
			var n = dir * cos(b) + Vector3(0, sin(b), 0)
			verts.append(dir * mid + n * tube)
			norms.append(n)
			uvs.append(Vector2(float(i) / rings, float(j) / rseg))
	for i in rings:
		for j in rseg:
			var p0 = i * (rseg + 1) + j
			var p1 = (i + 1) * (rseg + 1) + j
			idx.append_array([p0, p1, p0 + 1, p1, p1 + 1, p0 + 1])
	var arr = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m = ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## Upright capsule (Godot 3 capsules lie along Z, so it sits in a rotated child).
## Returns the pivot: move/rotate that.
static func capsule_y(parent: Spatial, r: float, total_h: float, mat: Material) -> Spatial:
	var p = Spatial.new()
	parent.add_child(p)
	var m = CapsuleMesh.new()
	m.radius = r
	m.mid_height = max(total_h - 2.0 * r, 0.001)
	m.radial_segments = 12
	m.rings = 4
	var mi = MeshInstance.new()
	mi.mesh = m
	mi.material_override = mat
	p.add_child(mi)
	mi.rotation_degrees = Vector3(90, 0, 0)
	return p


## Cylinder stretched between two points.
static func limb(parent: Spatial, a: Vector3, b: Vector3, r: float, mat: Material, r2 := -1.0) -> MeshInstance:
	var mi = MeshInstance.new()
	mi.mesh = cyl(r if r2 < 0 else r2, r, a.distance_to(b), 14, 2)
	mi.material_override = mat
	parent.add_child(mi)
	mi.transform = Transform(basis_y(b - a), (a + b) * 0.5)
	return mi


## Basis whose Y axis points along `dir`.
static func basis_y(dir: Vector3) -> Basis:
	var yv = dir.normalized()
	var ref = Vector3.FORWARD if abs(yv.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT
	var xv = yv.cross(ref).normalized()
	return Basis(xv, yv, xv.cross(yv).normalized())


static func finish(root: Spatial, height: float, display: String) -> Spatial:
	root.set_meta("height", height)
	root.set_meta("display", display)
	return root


static func set_layers(root: Node, layers: int) -> void:
	if root is VisualInstance and not (root is Light):
		(root as VisualInstance).layers = layers
	for c in root.get_children():
		set_layers(c, layers)

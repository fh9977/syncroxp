extends Node3D
var land
var rng = RandomNumberGenerator.new()
var meshes = {}
var mats = {}
var batches = {}
var contact = []
var tops = []


var _cells: Dictionary = {}
var _ground: PackedVector3Array
var _xs: Array
var _zs: Array
var _raw: Dictionary[Vector2i, float] = {}
var _support: Dictionary[Vector2i, float] = {}
var _tread: Dictionary[Vector2i, float] = {}
var _accel: Dictionary[Mesh, TriangleMesh] = {}
const PITCH: = 0.125
const TYRE_RADIUS: = 0.3592

func _index_rock(m: Mesh, tr: Transform3D):
	if not _accel.has(m):
		_accel[m] = m.generate_triangle_mesh()
	var bounds: AABB = tr * m.get_aabb()
	var entry = [tr.affine_inverse(), tr, _accel[m], bounds]
	for i in range(floori(bounds.position.x), floori(bounds.end.x) + 1):
		for j in range(floori(bounds.position.z), floori(bounds.end.z) + 1):
			var cell: = Vector2i(i, j)
			if not _cells.has(cell): _cells[cell] = []
			_cells[cell].append(entry)



func _floor_height(x: float, z: float) -> float:
	var ix: = clampi(_xs.bsearch(x) - 1, 0, _xs.size() - 2)
	var iz: = clampi(_zs.bsearch(z) - 1, 0, _zs.size() - 2)
	var t: = clampf((x - _xs[ix]) / (_xs[ix + 1] - _xs[ix]), 0.0, 1.0)
	var u: = clampf((z - _zs[iz]) / (_zs[iz + 1] - _zs[iz]), 0.0, 1.0)
	var i: = ix + iz * _xs.size()
	var diagonal: = _ground[i].y * (1.0 - maxf(t, u)) + _ground[i + 1 + _xs.size()].y * minf(t, u)
	if t > u: return diagonal + _ground[i + 1].y * (t - u)
	return diagonal + _ground[i + _xs.size()].y * (u - t)

func _height(p: Vector2i) -> float:
	if _raw.has(p): return _raw[p]
	var x: = p.x * PITCH
	var z: = p.y * PITCH
	var y: = _floor_height(x, z)
	var cell: = Vector2i(floori(x), floori(z))
	if _cells.has(cell):
		for e in _cells[cell]:
			var bounds: AABB = e[3]
			if bounds.end.y < y or x < bounds.position.x or x > bounds.end.x or z < bounds.position.z or z > bounds.end.z: continue
			var inv: Transform3D = e[0]
			var hit: Dictionary = e[2].intersect_segment(inv * Vector3(x, bounds.end.y + 0.02, z), inv * Vector3(x, y - 0.02, z))
			if not hit.is_empty(): y = maxf(y, (e[1] * hit.position).y)
	_raw[p] = y
	return y

func _patch(p: Vector2i) -> float:
	if _support.has(p): return _support[p]


	var y: = _height(p)
	for j in range(-2, 3):
		for i in range(-2, 3):
			var d: = i * i + j * j
			if d == 0 or d > 5: continue
			var rise: = TYRE_RADIUS - sqrt(TYRE_RADIUS * TYRE_RADIUS - PITCH * PITCH * d)
			y = maxf(y, _height(p + Vector2i(i, j)) - rise)
	_support[p] = y
	return y

func _rolling(p: Vector2i) -> float:
	if _tread.has(p): return _tread[p]

	var sum: = 0.0
	for j in range(-1, 2):
		for i in range(-1, 2):
			sum += _patch(p + Vector2i(i, j)) * (2 - absi(j)) * (2 - absi(i))
	_tread[p] = sum * 0.0625
	return _tread[p]


func surface(x: float, z: float) -> float:
	if _ground.is_empty():
		var ground: = land.get_node_or_null("Col du Torrent") as MeshInstance3D
		if ground == null: return land.height(x, z)
		_ground = ground.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		_xs = land.axis(57)
		_zs = land.axis(99)
	var p: = Vector2i(floori(x / PITCH), floori(z / PITCH))
	var u: = x / PITCH - p.x
	var v: = z / PITCH - p.y
	var a: = lerpf(_rolling(p), _rolling(p + Vector2i.RIGHT), u)
	var b: = lerpf(_rolling(p + Vector2i.DOWN), _rolling(p + Vector2i.ONE), u)
	return lerpf(a, b, v)

func rand(a, b):
	return rng.randf_range(a, b)
func collection(key: String):
	var root = load("res://rocks/" + key + ".glb").instantiate()
	var mat = StandardMaterial3D.new()
	mat.albedo_texture = load("res://rocks/" + key + "_base.jpg")
	mat.normal_enabled = true
	mat.normal_texture = load("res://rocks/" + key + "_normal.jpg")
	mat.normal_scale = 1.18
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	mat.roughness = 0.74
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mats[key] = mat
	for ob in root.find_children("*", "MeshInstance3D"):
		var groups = ob.name.split("_")
		var family = key + str(int(groups[1]))
		if not meshes.has(family): meshes[family] = []
		meshes[family].append(ob.mesh)
		ob.mesh.surface_set_material(0, mat)
		batches[ob.mesh] = []
	root.free()
func place(group: String, n: int, x: float, z: float, w: float, h: float, l: float, turn: float, burial: float, col: float = 1.0):
	var m = meshes[group][n % meshes[group].size()]
	var b = Basis.from_euler(Vector3(rand( - 0.09, 0.09), turn, rand( - 0.08, 0.08))) * Basis.from_scale(Vector3(w, h, l))
	var centre = Vector3(x, land.height(x, z) + burial * h, z)
	var trans = Transform3D(b, centre)
	if h > 0.088: _index_rock(m, trans)
	var tint = Color(0.94, 0.98, 1.0) if group.begins_with("slate") else Color(0.87, 0.86, 0.84)
	if group.begins_with("lichen"): tint = Color(0.65, 0.72, 0.81)
	if group.begins_with("chip"): tint = Color(0.75, 0.77, 0.81)
	if group.begins_with("ledge"): tint = Color(0.85, 0.93, 1.0)
	if absf(z - land.stream(x)) < 1.0: col *= 0.72
	batches[m].append([trans, Color(tint.r * col, tint.g * col, tint.b * col)])
	var wx = sqrt(b.x.x * b.x.x + b.z.x * b.z.x)
	var wz = sqrt(b.z.z * b.z.z + b.x.z * b.x.z)
	land.shade_at(x, z, wx * 0.86, wz * 0.88, 0.78)
	if absf(x) < 2 and absf(z) < 2.6 and w > 0.07:
		var tris = m.get_faces()
		contact.append([trans.affine_inverse(), trans, tris, x, z, wx, wz])
	if w > 0.34: tops.append([x, z, wx, wz, centre.y + h * 0.47])

func soil(x, z):
	var result = land.height(x, z)
	for p in contact:
		if absf(x - p[3]) > p[5] * 0.71 or absf(z - p[4]) > p[6] * 0.71: continue
		var a = p[0] * Vector3(x, 3, z)
		var b = p[0] * Vector3(x, -2, z)
		var fs = p[2]
		for k in range(0, fs.size(), 3):
			var hit = Geometry3D.segment_intersects_triangle(a, b, fs[k], fs[k + 1], fs[k + 2])
			if hit != null: result = maxf(result, (p[1] * hit).y)
	return result
func wheel_y(x, z):
	var best = -100.0
	for du in [ - 0.072, 0.0, 0.072]:
		for dv in [ - 0.24, - 0.12, 0.0, 0.12, 0.24]:
			best = maxf(best, soil(x + du, z + dv) + sqrt(0.3592 * 0.3592 - dv * dv))
	return best

func populate(g):
	land = g
	rng.seed = 6311
	for key in ["slate", "lichen", "ledge", "chip"]: collection(key)

	place("lichen1500", 4, 3.82, -6.2, 5.17, 4.25, 4.73, - 0.77, 0.063, 0.67)
	place("lichen1500", 3, 3.61, -3.51, 2.86, 2.94, 2.25, 1.18, 0.03)
	place("slate1800", 4, 1.84, -3.7, 1.86, 1.83, 1.77, - 0.6, 0.06)
	place("lichen1500", 0, 2.74, -2.4, 1.81, 0.97, 1.78, 1.1, 0.02)
	place("lichen1500", 5, -5.15, -2.64, 3.2, 2.48, 4.14, 1.3, 0.02, 0.85)
	place("lichen1500", 2, -3.09, -1.62, 2.05, 1.07, 2.2, 1.2, 0.05)
	place("slate1800", 0, - 0.79, -1.37, 1.19, 0.5, 1.03, - 0.42, 0.035)
	place("slate1800", 3, 0.74, 1.44, 0.84, 0.29, 0.67, - 0.8, - 0.06)
	place("slate1800", 4, -1.71, - 0.65, 0.67, 0.37, 0.9, - 0.47, 0.06)
	place("ledge1600", 0, 1.4, -1.65, 0.74, 0.33, 1.22, 0.94, 0.02)
	for n in 19:
		var z = -2.92 - 1.31 * n
		for j in range(3):
			var x = land.left(z) + (j - 1) * 1.26 + rand( - 0.25, 0.25)
			if rng.randf() < 0.19: continue
			place("slate1800" if n < 7 else "slate350", rng.randi() % 7, x, z + rand( - 0.24, 0.24), rand(1.02, 1.86), rand(0.39, 0.84), rand(0.87, 1.47), rand( - 0.41, 0.41), rand( - 0.08, 0.03), rand(0.82, 1.21))
	for i in 510:
		var z = rand(-36, 31)
		var x = rand(-23, 23)
		var d = land.road(x, z)
		if (x > 4 and z < 0 and x < 13 and z > -13) or d < 0.02 or (absf(x) < 6 and z > 1.0 and z < 9.0): continue
		var w = rand(0.43, 3.61) if d > 1.62 else rand(0.18, 1.66)
		if absf(z - land.stream(x)) < 1.3: w *= 0.37
		place("lichen1500" if i % 6 == 0 and absf(z) < 14 else "slate350", i % 7, x, z, w, w * rand(0.47, 1.35), w * rand(0.56, 1.36), rand( - PI, PI), - 0.11, rand(0.75, 1.27))
	for i in 835:
		var z = rand(-17, 15)
		var x = rand(-10, 10)
		if i < 250:
			x = rand(-9, 9)
			z = land.stream(x) + rand(-1.26, 1.26)
		var d = land.road(x, z)
		if d < - 0.83 and (z > 2 and z < 8 or x > 1.45 and z < 1.0) or d > 1.6 or (absf(x) < 1.23 and absf(z) < 2.27): continue
		var w = rand(0.13, 0.65)
		if absf(z - land.stream(x)) < 0.51: w *= 0.56
		place("chip170" if i % 3 else "slate350", i, x, z, w, rand(0.38, 0.94) * w, rand(0.62, 1.62) * w, rand( - PI, PI), - 0.064, rand(0.76, 1.36))
	for i in 3350:
		var x = rand(-6.0, 7.0)
		var z = rand(-12.0, 14.0)
		var d = land.road(x, z)
		if d > 1.2 or d < -1.1 and z > 1.9 and rand(0, 1) < 0.7: continue
		var w = rand(0.032, 0.189) if x < 1.6 and z < 2.34 or d > - 0.5 else rand(0.031, 0.1)
		place("chip43", i, x, z, w, w * rand(0.37, 0.76), w * rand(0.66, 1.4), rand( - PI, PI), - 0.09, rand(0.48, 1.54))
	for mesh in batches:
		var items = batches[mesh]
		if items.is_empty(): continue
		var node = MultiMeshInstance3D.new()
		var mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = mesh
		mm.instance_count = items.size()
		for i in items.size():
			mm.set_instance_transform(i, items[i][0])
			mm.set_instance_color(i, items[i][1])
		node.multimesh = mm
		if items.size() > 80: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(node)
	batches.clear()

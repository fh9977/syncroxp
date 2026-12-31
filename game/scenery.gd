extends Node3D



const FOREST = preload("res://forest.gd")
const ROCKS = preload("res://stones.gd")
enum {TRUNK, FIR, PINE, SPRUCE, SILVER, GRASS, FERN, FLOWER, CLIFF, TALUS, SHINGLE, CHIP, SLAB, LEDGE}
const LABEL = ["Trunks", "Fir", "Pine", "Spruce", "Silver", "Grass", "Bracken",
	"Flowers", "Granite", "Talus", "Shingle", "Grit", "Slate", "Ledge"]

const RANGE = [0, 0, 0, 0, 0, 86, 99, 74, 0, 230, 112, 83, 230, 230]
const CAST = [true, true, true, false, false, false, false, false, true, true, false, false, true, true]
var models: Array[Mesh] = []

func setup(_road):
	var forest = FOREST.new()
	forest.rng.seed = 287173
	var scans = ROCKS.new()
	for key in ["slate", "chip", "lichen", "ledge"]:
		scans.collection(key)
	models.assign([forest.trunk(), forest.crown(1.4), forest.crown(4.3),
		forest.far_tree(0), forest.far_tree(1), forest.herb(1), forest.herb(0),
		forest.herb(2), scans.meshes.lichen1500[4], scans.meshes.slate350[3],
		scans.meshes.chip170[2], scans.meshes.chip43[1],
		scans.meshes.slate350[4], scans.meshes.ledge1600[0]])
	forest.free()
	scans.free()

func build(chunk: Node3D, road, start: float, end: float, stone_material: ShaderMaterial = null):
	if stone_material and end > 4610.0:
		_outcrops(chunk, road, start, end, stone_material)
	var rng: = RandomNumberGenerator.new()
	rng.seed = 593171 + roundi(start * 731)
	var batch: = []
	for i in models.size():
		batch.append([])
	for side in [-1, 1]:
		rng.seed = 593171 + roundi(start * 731) + 11643 * (1 + side)
		_treeline(road, start, end, side, rng, batch)
		_verge(road, start, end, side, rng, batch)
		_talus(road, start, end, side, rng, batch)
	if start == 3450.0 or start == 3500.0:
		_slide_debris(road, start, end, rng, batch)
	if start == 3200.0 or start == 4250.0:
		_shoreline(road, road.FLOOD if start == 3200.0 else road.FORD, rng, batch)
	for rock: Vector4 in road.boulders(start, end):


		var s = rock.x
		var x = rock.y
		var point: Vector2 = road.flat(s, x)
		var p: = Vector3(point.x, road.height(s, x, false) + rock.w, point.y)
		var ds: float = (road.height(s + 0.4, x, false) - road.height(s - 0.4, x, false)) / 0.8
		var dx: float = (road.height(s, x + 0.4, false) - road.height(s, x - 0.4, false)) / 0.8
		var b: = Basis(Vector3.UP, - road.heading(s)) * Basis(Vector3.RIGHT, atan(ds)) * Basis(Vector3.BACK, atan(dx))

		var k: = TALUS if rng.randf() < 0.47 else SLAB
		var size: = Vector3(rock.z, rock.w + 0.105, rock.z * 1.1)
		var turn: = rng.randf_range( - 0.96, 0.96) + PI * rng.randi_range(0, 1)
		var basis: = b * Basis(Vector3.UP, turn) * Basis.from_scale(size)
		var shade: = rng.randf_range(0.68, 1.0)
		batch[k].append([Transform3D(basis, p - Vector3.UP * b.y.y * size.y * 0.5), Color(0.94 * shade, 0.96 * shade, shade)])
	for i in models.size():
		if batch[i].is_empty():
			continue
		var mm: = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = models[i]
		mm.instance_count = batch[i].size()
		for j in mm.instance_count:
			mm.set_instance_transform(j, batch[i][j][0])
			mm.set_instance_color(j, batch[i][j][1])
		var node: = MultiMeshInstance3D.new()
		node.name = LABEL[i]
		node.multimesh = mm
		node.visibility_range_end = RANGE[i]
		if not CAST[i]:
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		chunk.add_child(node)

func _shoreline(road, station, rng, batch):


	var elevation = road.waterline(station)
	for side in [-1, 1]:
		for i in 265:
			var s = station + rng.randf_range(-14.0, 14.0)
			var x = side * rng.randf_range(4.41, 10.83)
			var p = road.point(s, x)
			var clearance = p.y - elevation
			if clearance < 0.042: continue
			var axes = Basis(Vector3.UP, rng.randf_range( - PI, PI))
			var tint = rng.randf_range(0.62, 0.93)
			if i < 72:
				var w = minf(clearance * 4.0, 0.1 + 1.69 * pow(rng.randf(), 2.05))
				if w > 0.6 and absf(x) < 5.1: continue
				var rock = axes * Basis.from_scale(Vector3(w, w * 0.74, w * 1.17))
				batch[TALUS].append([Transform3D(rock, p - Vector3.UP * 0.15 * w), Color(tint * 0.8, tint * 0.83, tint * 0.79)])
			else:
				var herb = axes.scaled(Vector3.ONE * rng.randf_range(0.63, 1.65))
				batch[FERN if i % 7 == 0 else GRASS].append([Transform3D(herb, p), Color(tint, 0.98, tint * 0.74)])

func _slide_debris(road, start, end, rng, batch):

	for i in 102:
		var x = rng.randf_range(-9.0, 6.0)
		if absf(x) < 3.52: continue
		var s = road.SLIDE - x * 1.07 + rng.randf_range(-10.0, 10.0)
		if s < start or s >= end: continue
		var width = rng.randf_range(0.19, 0.56) * clampf(absf(x) - 2.6, 0.7, 3.0)
		var axes = Basis(Vector3.UP, rng.randf_range(0.0, TAU)) * Basis.from_scale(Vector3(width, width * 0.63, width * 1.2))
		var p = road.point(s, x) - Vector3.UP * (0.14 * width)
		batch[TALUS].append([Transform3D(axes, p), Color(0.71, 0.42, 0.28)])

func _wet_zone(s: float, x: float) -> bool:
	if absf(s - 3225.0) < 15.5 or absf(s - 4280.0) < 15.5:
		return absf(x) < 11.0
	return x >= -13.0 and x < 8.0 and absf(s - 3480.0 + x * 1.07) < 13.0

func _clear(s: float, x: float) -> bool:
	if s >= 4834.0 or (s > 4510.0 and x > 9.0): return true
	if x > 0.0 and (absf(s - 4635.0) < 27.0 or absf(s - 4750.0) < 19.0): return true
	if s < 298.0 and absf(x) < 18.0: return true
	if s > 967.0 and s < 1033.0 and absf(x) < 17.0: return true
	if s > 4915.0 and (x > 0.0 or s > 4975.0 and x > -16.0): return true
	return _wet_zone(s, x)

func _treeline(road, start: float, end: float, side: int, rng: RandomNumberGenerator, batch: Array):


	for row in 6:
		var step: = 5.5 if row < 2 else 3.85
		var count: = maxi(1, roundi((end - start) / step))
		for i in count:
			var s: = lerpf(start, end, (i + rng.randf_range(0.1, 0.9)) / count)
			var d: float = road.width(s) + 3.6 + row * 4.05 + rng.randf_range( - 0.9, 2.35)
			if d + 1.6 > road.extent(s, side) or _clear(s, d * side):
				continue
			var forest: = smoothstep(2890.0, 3150.0, s) * (1.0 - smoothstep(4330.0, 4690.0, s))
			var density: = 0.65 + 0.24 * forest + 0.22 * sin(0.046 * s + side * 2.2) + 0.11 * cos(0.108 * s + row)

			if side > 0 and s > 285.0:
				density *= lerpf(0.36, 1.0, forest)
			density *= 1.0 - smoothstep(4130.0, 4655.0, s)
			if rng.randf() > density:
				continue
			var h: = rng.randf_range(0.65, 1.25)
			h *= 1.0 - 0.54 * smoothstep(4200.0, 4640.0, s)
			if side > 0:
				h *= lerpf(0.72, 1.0, forest)
			if row == 0 and i % 4 == 1: h *= 0.48
			var p: Vector3 = road.point(s, side * d)

			if d > road.extent(s, side) - 3.6: continue
			p.y -= 0.37 * h
			var basis: = Basis(Vector3.UP, rng.randf_range( - PI, PI)) * Basis.from_scale(Vector3(h, h * rng.randf_range(0.83, 1.22), h))
			var light: = rng.randf_range(0.78, 1.0)
			var kind: = rng.randi_range(0, 1)
			if row < 2:
				var tree: = [Transform3D(basis, p), Color(light, light, light * 0.91)]
				batch[TRUNK].append(tree)
				batch[FIR + kind].append(tree)
			else:
				batch[SPRUCE + kind].append([Transform3D(basis, p - Vector3.UP * 0.16), Color(light * 0.89, light, light * 0.96)])

func _verge(road, start: float, end: float, side: int, rng: RandomNumberGenerator, batch: Array):
	var dense: = start >= 3000.0 and start < 4680.0
	var count: = roundi((end - start) * (9.0 if dense else 6.0))
	for i in count:
		var s: = rng.randf_range(start, end)
		if s >= 4660.0 or (s > 4400.0 and rng.randf() < smoothstep(4400.0, 4660.0, s)): continue
		if side == 1 and absf(s - 4635.0) < 23.0: continue
		if s > 970.0 and s < 1030.0: continue
		var margin: = 0.21 + 5.9 * pow(rng.randf(), 2.0)
		if s < 295.0 and margin > 0.78: continue
		if s > 4915.0 and (side > 0 or s > 4975.0) and margin > 1.2: continue
		var d: float = road.width(s) + margin
		if _wet_zone(s, d * side): continue
		if d + 0.2 >= road.extent(s, side): continue
		var patch: = sin(s * 1.11 + margin * 1.9) * sin(s * 0.39 + side)
		if patch < - 0.38 and rng.randf() < 0.75: continue
		if s >= 4680.0 and s < 4920.0 and rng.randf() < 0.68: continue
		var p: Vector3 = road.point(s, d * side)
		var scale_factor: = (1.0 - 0.6 * smoothstep(4390.0, 4660.0, s)) * rng.randf_range(0.65, 1.5) * minf(1.0, 0.52 + margin * 0.76)
		var b: = Basis(Vector3.UP, rng.randf_range( - PI, PI)).scaled(Vector3.ONE * scale_factor)
		var fern: = margin > 0.75 and rng.randf() < (0.24 if dense else 0.11)
		if fern:
			batch[FERN].append([Transform3D(b, p), Color(0.84, 0.96, 0.73)])
		else:
			var green: = Color(0.83, 1.0, 0.81) if patch > 0.18 else Color(1.0, 0.86, 0.52)
			batch[GRASS].append([Transform3D(b, p), green])
			if s < 4470.0 and margin < 3.0 and patch > 0.24 and rng.randf() < (0.24 if dense else 0.61):
				batch[FLOWER].append([Transform3D(b.scaled(Vector3.ONE * 1.37), p), Color(1.0, 0.98, 0.91)])

func _talus(road, start: float, end: float, side: int, rng: RandomNumberGenerator, batch: Array):
	if start >= 4920.0 or end <= 295.0: return
	var trail: = start >= 3000.0
	var climb: = start >= 4680.0
	var mountain: = start >= 1700.0 and start < 3000.0
	var big: = 0
	if climb or (mountain and side < 0): big = 6
	elif side < 0 or trail: big = 2
	var medium: = 16 if climb else (12 if trail or mountain else 5)
	var gravel: = 18 if trail else 5
	var grit: = 148 if climb else (91 if trail else 29)
	for i in big + medium + gravel + grit:
		var kind: = CLIFF if i < big else (TALUS if i < big + medium else (SHINGLE if i < big + medium + gravel else CHIP))
		var s: = rng.randf_range(start, end)
		if s >= 4834.0 or (s > 4670.0 and kind == CLIFF): continue
		if road.mud_cut(s) > 0.03 and kind == CHIP: continue
		var edge: float = road.width(s)
		var w: float
		var d: float
		var h: float
		match kind:
			CLIFF:
				w = rng.randf_range(3.6, 8.0)
				d = edge + w * 0.8 + rng.randf_range(0.65, 3.8)
				h = w * rng.randf_range(0.59, 1.29)
			TALUS:
				w = rng.randf_range(0.54, 3.0)
				d = edge + w * 0.83 + rng.randf_range(0.16, 2.8)
				h = w * rng.randf_range(0.39, 0.85)
			SHINGLE:
				w = rng.randf_range(0.19, 0.63)
				d = edge + w * 0.72 + rng.randf_range(0.04, 1.7)
				h = w * rng.randf_range(0.36, 0.74)
			CHIP:
				w = rng.randf_range(0.045, 0.185)
				d = rng.randf_range(0.0 if trail else edge + 0.1, edge + 1.2)
				h = w * rng.randf_range(0.26, 0.56)
		if d + w * 0.77 > road.extent(s, side): continue
		if _clear(s, d * side): continue
		var p: Vector3 = road.point(s, d * side)
		p.y -= 0.105 * h
		var shape: = Vector3(w, h, w * rng.randf_range(0.65, 1.24))
		var b: = Basis.from_euler(Vector3(rng.randf_range( - 0.095, 0.095), rng.randf_range( - PI, PI), rng.randf_range( - 0.09, 0.09))) * Basis.from_scale(shape)
		var light: = rng.randf_range(0.69, 1.0)
		if kind == CLIFF or absf(s - 4280.0) < 6.0: light *= 0.74
		var tint: = Color(0.95, 0.98, 1.0).lerp(Color(0.65, 0.73, 0.86), smoothstep(4480.0, 4800.0, s))
		batch[kind].append([Transform3D(b, p), tint * light])



const SPURS = [
	[4618.0, -14.0, 6.0, 11.0, 7.0], [4630.0, -12.0, 4.0, 8.0, 8.0], [4638.0, -9.0, 3.0, 7.0, 4.0],
	[4663.0, -15.0, 7.0, 8.0, 11.0], [4671.0, -9.0, 4.0, 8.0, 6.0], [4674.0, 14.0, 6.0, 8.0, 6.0],
	[4692.0, -11.0, 7.0, 8.0, 9.0], [4701.0, -12.0, 7.0, 9.0, 12.0], [4705.0, -8.0, 3.0, 6.0, 5.0],
	[4718.0, 12.0, 5.0, 9.0, 5.0], [4724.0, -13.0, 7.0, 13.0, 7.0], [4735.0, -10.0, 5.0, 8.0, 10.0],
	[4742.0, -7.9, 4.0, 7.0, 5.0], [4744.0, -14.0, 7.0, 14.0, 12.0], [4751.0, -11.0, 5.0, 9.0, 9.0],
	[4759.0, -15.0, 8.0, 13.0, 15.0], [4761.0, -7.0, 3.0, 7.0, 5.0], [4769.0, -9.0, 4.0, 8.0, 5.0],
	[4777.0, 10.0, 4.0, 6.0, 3.0], [4782.0, -13.0, 7.0, 11.0, 9.0], [4794.0, -15.0, 8.0, 14.0, 11.0],
	[4810.0, -15.0, 8.0, 15.0, 7.0], [4812.0, -6.8, 2.0, 4.0, 3.0], [4815.0, 12.0, 5.0, 10.0, 4.0],
	[4826.0, -10.0, 4.0, 8.0, 6.0], [4836.0, -14.0, 6.0, 12.0, 9.0], [4839.0, -8.0, 3.0, 5.0, 6.0],
	[4846.0, -11.0, 5.1, 7.1, 5.4], [4850.0, -7.7, 2.3, 4.4, 2.9],
	[4858.0, -15.0, 7.8, 9.2, 14.0], [4856.0, -8.4, 3.5, 5.0, 5.4],
	[4865.0, -12.0, 5.4, 7.3, 11.8], [4861.0, -6.7, 1.8, 3.2, 3.1],
	[4870.0, -10.8, 4.4, 7.3, 9.6], [4876.0, -18.0, 7.1, 12.0, 17.0],
	[4880.0, -9.7, 3.9, 6.2, 5.4], [4887.0, -14.0, 5.1, 8.4, 8.6],
	[4893.0, -7.8, 2.5, 6.8, 3.5], [4897.0, -15.2, 7.5, 11.2, 6.4],
	[4903.0, -8.0, 2.2, 5.1, 2.8], [4852.0, 9.7, 4.1, 6.0, 3.3],
	[4869.0, 11.8, 4.5, 6.0, 4.6], [4891.0, 15.2, 7.0, 7.2, 6.1],
	[4901.0, 8.9, 3.2, 5.1, 2.6], [4914.0, -13.0, 6.0, 8.0, 6.0], [4919.0, -8.0, 3.0, 6.0, 3.0],
	[4936.0, -19.0, 9.0, 12.0, 5.0], [4948.0, -13.0, 6.0, 11.0, 4.0], [4960.0, -17.0, 6.0, 12.0, 8.0],
	[4970.0, -14.0, 4.0, 9.0, 4.0], [4981.0, -18.0, 5.0, 7.0, 3.0],
	[5070.0, -15.0, 8.0, 11.0, 5.0], [5064.0, 18.0, 9.0, 13.0, 6.0], [5068.0, 2.0, 7.0, 6.0, 3.0],
	[5078.0, -3.0, 12.0, 13.0, 8.0], [5078.0, 14.0, 7.0, 8.0, 6.0], [5087.0, -19.0, 13.0, 17.0, 18.0]
]
const RINGS = 21
const ROWS = 15

func _outcrops(chunk, road, start, end, mat):
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(mat)
	var first = 0
	for fin in SPURS:
		var s: float = fin[0]
		if s < start or s >= end: continue
		var x: float = fin[1]
		var h: float = fin[4]
		var centre: Vector3 = road.point(s, x)

		if x > 9.0:
			centre.y -= smoothstep(9.0, 23.0, x) * (10.0 + 0.21 * x)
		var basis = Basis(Vector3.UP, - road.heading(s) + 0.15 * cos(s))

		for row in ROWS + 1:
			var t = float(row) / ROWS
			var y = lerpf(-4.2, h, t)
			var profile = (1.0 - 0.47 * t - 0.13 * smoothstep(0.0, 0.35, t)) * (1.0 - smoothstep(0.75, 1.0, t))
			for k in RINGS:
				var a = k * TAU / RINGS
				var q = Vector3(signf(cos(a)) * pow(absf(cos(a)), 0.72), 0.0, signf(sin(a)) * pow(absf(sin(a)), 0.72))
				var split = sin(5.0 * a + s) + 0.52 * cos(8.0 * a - s) + 0.6 * sin(11.0 * a - 0.39 * y)
				var seam = sin(y * 1.91 + 0.63 * q.x + 0.86 * q.z)
				var r = profile * (1.0 + split * 0.14 + seam * 0.11)
				q.x = q.x * r * fin[2] + t * fin[2] * (0.11 * cos(s) + 0.12 * signf(x))
				q.z = q.z * r * fin[3] - t * fin[3] * 0.25
				q.y = y - 0.34 * q.x + 0.11 * q.z + 0.52 * split * profile
				var v = centre + basis * q
				st.set_uv(Vector2(v.x + v.y * 0.45, v.z - v.y * 0.63))

				st.set_uv2(Vector2(64.0, s))
				st.add_vertex(v)
				if row == 0: continue
				var a0 = first + (row - 1) * RINGS + k
				var b0 = first + (row - 1) * RINGS + (k + 1) % RINGS
				for j in [a0, b0, b0 + RINGS, a0, b0 + RINGS, a0 + RINGS]:
					st.add_index(j)
		first += (ROWS + 1) * RINGS
	if first == 0: return
	st.generate_normals()
	st.generate_tangents()
	var spurs = MeshInstance3D.new()
	spurs.name = "Granite spurs"
	spurs.mesh = st.commit()
	chunk.add_child(spurs)




func proxy_trees(chunk, road, start, end):
	if start >= 4655: return
	var rng: = RandomNumberGenerator.new()
	rng.seed = 593171 + roundi(start * 731)
	var batch: = []
	for i in models.size(): batch.append([])
	for side in [-1, 1]:
		rng.seed = 593171 + roundi(start * 731) + 11643 * (1 + side)
		_treeline(road, start, end, side, rng, batch)
	var trees = []
	for i in [FIR, PINE, SPRUCE, SILVER]: trees.append_array(batch[i])
	if trees.is_empty(): return
	var mm: = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = models[SPRUCE]
	mm.instance_count = trees.size()
	for i in trees.size():
		mm.set_instance_transform(i, trees[i][0])
		mm.set_instance_color(i, trees[i][1])
	var node: = MultiMeshInstance3D.new()
	node.multimesh = mm
	node.visibility_range_end = 680.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	chunk.add_child(node)

extends Node3D

const Y = Vector3.UP
const SILVER = Color("a7b2b5")
const POST = Color("636668")
const FLARE = Color("ed4710")
const WHITE = Color("fff7eb")
var surface_material: = ShaderMaterial.new()
var road
var hardware

func setup(course):
	road = course
	surface_material.shader = preload("res://werk_surface.gdshader")
	surface_material.set_shader_parameter("tar", preload("res://materials/asphalt.jpg"))
	surface_material.set_shader_parameter("soil", preload("res://materials/forest_ground_04_Diffuse.jpg"))
	surface_material.set_shader_parameter("clay", preload("res://materials/brown_mud_rocks_01_Diffuse.jpg"))
	surface_material.set_shader_parameter("stone", preload("res://materials/gravel_ground_01_Diffuse.jpg"))
	surface_material.set_shader_parameter("grain", preload("res://materials/brown_mud_rocks_01_nor_gl.jpg"))
	hardware = preload("res://props.gd").new()
	hardware.road = course
	surface_material.set_shader_parameter("gates", Vector3(road.GATE_START, road.GATE_STEP, road.GATE_OFFSET))
	for strip in int(road.LENGTH / 50.0):
		var start = strip * 50
		pavement(start)
		rails(start)
		if strip == 0: cones(4.3, 2.4)
		if strip == 6:
			for s in [303.0, 308.0, 313.0, 346.0]: cones(s, road.width(s) - 0.27)
		if strip == 7: cones(381.0, road.width(381.0) - 0.16)
		if strip == 8: cones(409.0, road.width(409.0) - 0.16)
		for j in 2:
			var s: float = road.GATE_START + j * road.GATE_STEP
			if s < start or s >= start + 50.0: continue
			var mid: float = road.gate_offset(s)
			for side in [-1.0, 1.0]:
				cone(s, mid + side * road.GATE_HALF_WIDTH, 1.42)
		if start + 50 == int(road.LENGTH): cones(road.LENGTH - 4.3, 2.4)
		hardware._emit(self)
	hardware = null

func pavement(begin: int):
	var vertices: = PackedVector3Array()
	var idx: = PackedInt32Array()
	var normals: = PackedVector3Array()
	var tangents: = PackedFloat32Array()
	var uv: = PackedVector2Array()
	var local: = PackedVector2Array()
	var colors: = PackedColorArray()


	var step: = 1.0 if begin < 300 else (0.25 if begin <= 400 else 0.5)
	var xs: = [-190.0, -56.0, -49.0, -42.0, -35.0, -28.0, -20.0, -16.0, -12.0, -11.0, -10.0, -9.0, -8.0, -7.0, -6.4, -5.7, -4.8, -4.0, -3.5, -3.0, -2.5, -2.0, -1.75, -1.5, -1.15, -1.0, - 0.8, - 0.57, - 0.34, 0.0, 0.34, 0.57, 0.8, 1.0, 1.15, 1.5, 1.75, 2.0, 2.5, 3.0, 3.5, 4.0, 4.8, 5.7, 6.4, 7.0, 8.0, 9.0, 10.0, 11.0, 12.0, 16.0, 20.0, 28.0, 35.0, 42.0, 49.0, 56.0, 190.0]
	var n: = xs.size()
	for j in range(roundi(50.0 / step) + 1):
		var s: = begin + j * step
		var w: float = road.width(s)
		var o: Vector2 = road.flat(s)
		var r: = Vector2.from_angle(road.heading(s))
		for k in n:
			var i: = vertices.size()
			var x: float = xs[k]
			var p: = o + x * r
			vertices.append(Vector3(p.x, road.height(s, x), p.y))
			uv.append(p)
			local.append(Vector2(x, s))


			var grip: float = road.grip(s, x) if s >= 438.0 and s < 488.0 else 1.0
			colors.append(Color(w / 8.0, road.mud(s, x), grip))
			if k > 0 and j > 0: idx.append_array(PackedInt32Array([i - n - 1, i, i - n, i - n - 1, i - 1, i]))
	for i in vertices.size():
		var k: = i % n
		var fwd: = vertices[i + n if i + n < vertices.size() else i] - vertices[i - n if i >= n else i]
		var lat: = (vertices[i + 1 if k < n - 1 else i] - vertices[i - 1 if k > 0 else i]).normalized()
		var normal: = lat.cross(fwd).normalized()
		normals.append(normal if k != n - 1 else Y)
		tangents.append_array(PackedFloat32Array([lat.x, lat.y, lat.z, -1.0]))
	var arrays: = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_INDEX] = idx
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = local
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh: = ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, surface_material)
	var pavement_mesh: = MeshInstance3D.new()
	pavement_mesh.name = "Strecke_%03d" % begin
	pavement_mesh.mesh = mesh
	add_child(pavement_mesh)

func rails(begin: int):
	hardware.origin = Vector3.ZERO
	hardware.axes = Basis.IDENTITY
	for side in [-1.0, 1.0]:
		for j in 50:
			var s: = begin + j
			if s < 68 or s >= road.LENGTH - 2: continue

			if s >= 377 and s < 441: continue
			var start: Vector3 = road.point(s, side * (road.width(s) + 0.25))
			var end: Vector3 = road.point(s + 1.0, side * (road.width(s + 1.0) + 0.25))
			var dir: Vector3 = road.frame(s).x * side
			if s % 3 == 0 or s == 68:
				hardware._box(start + Y * 0.37 + dir * 0.14, Vector3(0.115, 0.88, 0.115), POST)
				if s % 9 == 0:
					hardware._box(start + Y * 0.92 + dir * 0.14, Vector3(0.107, 0.22, 0.1), WHITE)
					hardware._box(start + Y * 0.95 + dir * 0.14, Vector3(0.11, 0.078, 0.104), FLARE)

			hardware._stick(start + Y * 0.595, end + Y * 0.595, 0.065, 0.292, POST)
			for y in [0.52, 0.69]:
				hardware._stick(start + Y * y, end + Y * y, 0.147, 0.105, SILVER)

func cones(s: float, margin: float):
	cone(s, margin)
	cone(s, - margin)

func cone(s: float, x: float, size: float = 1.0):
	hardware._base(s, x)
	hardware.axes = road.frame(s).scaled(Vector3.ONE * size)
	hardware._box(Vector3(0.0, 0.039, 0.0), Vector3(0.43, 0.078, 0.43), Color("2b2729"))
	var heights: = [0.06, 0.22, 0.32, 0.44, 0.54, 0.666]
	for j in heights.size() - 1:
		var y0: float = heights[j]
		var y1: float = heights[j + 1]
		for k in 10:
			var a: = Vector3(cos(k * 0.1 * TAU), 0.0, sin(k * 0.1 * TAU))
			var b: = Vector3(cos((k + 1) * 0.1 * TAU), 0.0, sin((k + 1) * 0.1 * TAU))
			var r0: = 0.2 - 0.234 * y0
			var r1: = 0.2 - 0.234 * y1
			hardware._quad(a * r0 + Y * y0, a * r1 + Y * y1, b * r1 + Y * y1, b * r0 + Y * y0, FLARE if j % 2 == 0 else WHITE)

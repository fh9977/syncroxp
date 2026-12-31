extends Node3D


const STEP = 50
const ORDER = [0, 1, -1, 2, 3, -2, 4, -3, 5, 6, -4]
var ahead: = 5
const BEHIND: = 4
func inside_window(delta: int) -> bool:
	return delta >= - BEHIND and delta <= ahead
var course
var scenery = preload("res://scenery.gd").new()
var props
var surface_material: ShaderMaterial
var water = ShaderMaterial.new()
var puddle_material: ShaderMaterial
var stream_material: ShaderMaterial
var last_station = 0.0
var wake_strength = 0.0
var worker = Thread.new()
var pending = 0
var live = {}
var centre = -100
var minimal = false
var distant: = {}
var sky_range: = ShaderMaterial.new()
var far_mat: = ShaderMaterial.new()
var post_mat: = StandardMaterial3D.new()

func setup(route, test = false):
	course = route
	minimal = test
	add_child(scenery)
	var m = ShaderMaterial.new()
	surface_material = m
	m.shader = preload("res://surface.gdshader")
	var textures = {"grey": "gray_rocks", "earth": "forest_ground_04", "scree": "brown_mud_rocks_01", "gravel": "gravel_ground_01"}
	for key in textures.keys():
		var file = "res://materials/" + textures[key]
		m.set_shader_parameter(key, load(file + "_Diffuse.jpg"))
		m.set_shader_parameter(key + "_n", load(file + "_nor_gl.jpg"))
	m.set_shader_parameter("tar", preload("res://materials/asphalt.jpg"))
	if minimal: return
	water.shader = preload("res://water.gdshader")
	water.set_shader_parameter("currents", preload("res://materials/brown_mud_rocks_01_nor_gl.jpg"))
	water.set_shader_parameter("alpine", preload("res://materials/Swiss.jpg"))
	puddle_material = water.duplicate()
	puddle_material.set_shader_parameter("muddy", true)
	stream_material = water.duplicate()
	stream_material.set_shader_parameter("crossing", true)
	scenery.setup(route)
	props = preload("res://props.gd").new()
	props.scans = scenery.models
	horizon()
	long_road()
	focus(0.0)

func focus(s: float, full = false):
	if minimal: return
	if absf(s - course.FLOOD) < 40.0 or absf(s - course.FORD) < 40.0 or full:
		stream_material.set_shader_parameter("vehicle", surface_material.get_shader_parameter("vehicle"))
		var dt = clampf(get_process_delta_time(), 0.008, 0.12)
		var speed = absf(s - last_station) / dt
		wake_strength = 0.0 if speed > 50.0 else lerpf(wake_strength, smoothstep(0.2, 2.8, speed), 1.0 - exp( - dt * 5.0))
		stream_material.set_shader_parameter("wake", wake_strength)
	last_station = s
	var at = clampi(floori(s / STEP), 0, floori(course.LENGTH / STEP))
	if at == centre and live.size() == BEHIND + 1 + ahead and not worker.is_started(): return
	var jump = abs(at - centre) > 1
	centre = at
	if worker.is_started() and not worker.is_alive():
		var chunk = worker.wait_to_finish()
		if inside_window(pending - at) and not live.has(pending): mount(chunk, pending)
		else: chunk.free()
	for idx in live.keys():
		if not inside_window(idx - at):
			live[idx].queue_free()
			if distant.has(idx): distant[idx].visible = true
			live.erase(idx)
	for k in ORDER:
		if k > ahead: continue
		var idx = at + k
		if idx < -3 or idx > floori(course.LENGTH / STEP) + ahead or live.has(idx): continue
		if full or (jump and abs(k) <= 1):
			mount(build_chunk(idx), idx)
		elif not worker.is_started():
			pending = idx
			if worker.start(build_chunk.bind(idx)) != OK: mount(build_chunk(idx), idx)
			break
		else: break

func _exit_tree():
	if worker.is_started():
		var last = worker.wait_to_finish()
		if last: last.free()

func mount(chunk, idx):
	props.build(chunk, course, idx * STEP, (idx + 1) * STEP)
	live[idx] = chunk
	if distant.has(idx): distant[idx].visible = false
	add_child(chunk)

func build_chunk(idx: int) -> Node3D:
	var root = Node3D.new()
	root.name = "Road_%d" % idx
	var begin = idx * STEP
	terrain(root, begin)
	scenery.build(root, course, begin, begin + STEP, surface_material)
	if begin == 4250: stream(root, course.FORD)
	if begin == 3200: stream(root, course.FLOOD)
	if begin in [4150, 4200, 4300]: mud_pools(root, begin)
	if begin == 1000: water_quad(root, 1000.0, 0.0, 57.0, 63.0, -9.1)

	return root

func mud_pools(root, begin):


	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(puddle_material)
	for bowl in course.CRATERS if begin == 4200 else course.MUD_BOWLS:
		if bowl.x < begin or bowl.x >= begin + STEP: continue
		var centre = course.flat(bowl.x, bowl.y)
		var radius = 0.83 if begin == 4200 else 1.03
		var direction = Vector2.from_angle(course.heading(bowl.x))
		var level = course.mud_waterline(bowl)
		var along = Vector2(direction.y, - direction.x)
		for j in 24:
			for point in 3:
				var p = centre
				if point != 0:
					var angle = (j + point - 1) * TAU / 24.0
					p = centre + (direction * (bowl.z * cos(angle)) + along * (bowl.w * sin(angle))) * radius
				st.set_normal(Vector3.UP)
				st.set_uv(p)
				st.add_vertex(Vector3(p.x, level, p.y))
	var pools = MeshInstance3D.new()
	pools.name = "StandingWater"
	pools.mesh = st.commit()
	pools.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(pools)

func stream(root, station):
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(stream_material)
	var water_y = course.waterline(station)


	var nx = 39
	for i in 61:
		var s = station - 15.0 + 0.5 * i
		for ix in nx:
			var x = -9.5 + 0.5 * ix
			var p = course.flat(s, x)
			st.set_normal(Vector3.UP)
			st.set_uv(p)
			st.set_color(Color(course.water_depth(s, x), 0.0, 0.0))
			st.add_vertex(Vector3(p.x, water_y, p.y))
			if i > 0 and ix > 0:
				for index in [ - nx - 1, 0, - nx, - nx - 1, -1, 0]: st.add_index(i * nx + ix + index)
	var brook = MeshInstance3D.new()
	brook.name = "DeepFlood" if station == course.FORD else "FloodedGravel"
	brook.mesh = st.commit()
	brook.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(brook)

func water_quad(root, s, x, length, width, offset):
	var st = SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_material(water)
	var c = course.point(s, 0.0)
	c.y = course.level(s) + offset
	for j in [-1, 1]:
		for i in [-1, 1]:
			var uv = Vector2(x + i * width * 0.5, j * length * 0.5)
			st.set_normal(Vector3.UP)
			st.set_uv(uv)
			st.add_vertex(c + Vector3(uv.x, 0, uv.y).rotated(Vector3.UP, - course.heading(s)))
	for i in [0, 1, 2, 2, 1, 3]: st.add_index(i)
	var brook = MeshInstance3D.new()
	brook.mesh = st.commit()
	brook.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(brook)

func terrain(root, start: int):
	var v = PackedVector3Array()
	var uv = PackedVector2Array()
	var local = PackedVector2Array()
	var col = PackedColorArray()
	var idx = PackedInt32Array()
	var nor = PackedVector3Array()
	var tan = PackedFloat32Array()
	var rows = 50 if start < 3000 or start >= 4950 else (100 if start < 3900 else 240)
	if start in [3200, 3350, 3450, 3500, 3750, 3800]: rows = 180
	if start in [4100, 4150, 4200, 4300, 4350, 4700, 4750]: rows = 268
	if start in [4850, 4900, 4950, 5000]: rows = 157
	if start > 5000: rows = 28
	var xs = [0.0]
	for i in range(1, 26): xs.append(i * 0.18)
	xs.append_array([4.65, 4.85, 5.25, 5.85, 6.55, 7.4, 8.45, 9.5])
	var mid = xs.size() + 7
	var nx = mid * 2 + 1
	for j in rows + 1:
		var s = start + 50.0 * j / rows
		var origin = course.flat(s)
		var cross = Vector2.from_angle(course.heading(s))
		var spread = [course.extent(s, -1.0), course.extent(s, 1.0)]
		var asphalt = 1.0 - smoothstep(2998.0, 3004.0, s)
		var mud = smoothstep(3889.0, 3915.0, s) * (1.0 - smoothstep(4390.0, 4410.0, s))
		var cut = course.mud_cut(s)
		var w = course.width(s)
		var snow_centre: float = course.snow_line(s) if s >= 4904.0 else 0.0
		for ix in nx:
			var k = absi(ix - mid)
			var side = signi(ix - mid)
			var d = xs[k] if k < xs.size() else lerpf(9.5, spread[0 if side < 0 else 1], minf(1.0, (k - xs.size() + 1) / 7.0))
			var x = side * d
			var i = v.size()
			var p = origin + x * cross
			var h = course.height(s, x, false)


			if x > 8.0 and s >= 4510.0:
				var slide: = smoothstep(4510.0, 4600.0, s) * smoothstep(9.0, 23.0, x)
				var fan: = slide * smoothstep(mid - 3.0, mid, k)
				h -= slide * (10.0 + 0.21 * x) + fan * (41.0 + 8.0 * sin(p.y * 0.064) + 4.0 * sin(p.y * 0.27))
				p.x += fan * (34.0 + 5.0 * cos(p.y * 0.083) + 2.4 * sin(p.y * 0.2))
			if s > 4910.0 and d > 9.5:
				h += smoothstep(4910.0, 4940.0, s) * smoothstep(9.5, 21.0, d) * (1.2 + sin(x * 0.43 + s * 0.19) + 0.51 * cos(x * 0.6 - s * 0.35))
			if k >= mid - 1: h -= 2.0
			if k == mid: h -= 104.0
			v.append(Vector3(p.x, h, p.y))
			uv.append(p)
			local.append(Vector2(x - snow_centre, s))
			var track = 1.0 - smoothstep(0.05, 0.48, absf(d - 0.81))
			var wet = mud * (0.27 + 0.68 * track + 0.32 * sin(x * 1.64 + s * 0.83)) * (1.0 - smoothstep(w - 0.35, w + 0.5, d))
			if mud > 0.0:
				wet = maxf(wet, mud * smoothstep(0.082, 0.29, course.level(s) - h) * (1.0 - smoothstep(w - 0.3, w + 0.3, d)))
				if cut > 0.0:
					wet = lerpf(wet, smoothstep( - 0.035, 0.28, course.level(s) - h), cut * (1.0 - smoothstep(w, w + 0.8, d)))
			if s > 4430.0 and s < 4650.0 and d < 4.0:
				wet = maxf(wet, 0.85 * smoothstep(0.015, 0.17, - course.washout(s, x)))
			if absf(s - course.FLOOD) < 17.0 or absf(s - course.FORD) < 17.0:
				var rim = 1.0 - smoothstep(13.5, 17.0, minf(absf(s - course.FLOOD), absf(s - course.FORD)))
				wet = maxf(wet, smoothstep( - 0.11, 0.08, course.waterline(s) - h) * rim * (1.0 - smoothstep(9.5, 11.0, d)))
			if absf(s - course.SLIDE) < 34.0:
				wet = maxf(wet, smoothstep(0.012, 0.21, course.slide_height(s, x)) * (0.58 + 0.23 * track + 0.12 * sin(0.83 * s + x)))
			var stone = 0.34 + 0.16 * sin(x * 2.0 - s * 0.48) + 0.11 * cos(s * 1.53) + 0.46 * smoothstep(4630.0, 4710.0, s) - 0.18 * track
			var shoulder: = smoothstep(w - 0.38, w + 0.74, d)
			if absf(s - 4635.0) < 15.0 and x > 0.0:
				var along: float = 0.8 * (s - 4631.0) + 0.6 * (x - 3.0)
				var across: float = 0.6 * (s - 4631.0) - 0.8 * (x - 3.0)
				if along > -2.0:
					shoulder *= maxf(smoothstep(1.32, 1.98, absf(across)), smoothstep(8.1, 8.6, along))
					wet = minf(wet, shoulder)
			col.append(Color(shoulder, clampf(stone, 0.0, 1.0), clampf(wet, 0.0, 1.0), asphalt * (1.0 - smoothstep(4.18, 4.4, d))))
			if ix > 0 and j > 0: idx.append_array(PackedInt32Array([i - nx - 1, i, i - nx, i - nx - 1, i - 1, i]))
	var exposure = PackedByteArray()
	exposure.resize(v.size() * 4)


	var loose = start == 3750 or start == 3800
	var eroded = start == 3350 or start == 4200
	var dz = maxi(1, roundi(rows * 0.016))
	var stride = nx * dz
	var zstep = 50.0 * dz / rows
	for i in v.size():
		var a = v[i + nx if i + nx < v.size() else i] - v[i - nx if i >= nx else i]
		var b = (v[i + 1 if i % nx < nx - 1 else i] - v[i - 1 if i % nx > 0 else i]).normalized()
		var j = i % nx
		if start >= 3000 and j >= 5 and j < nx - 5:
			var y2 = v[i].y * 2.0
			var near = (v[i - 2].y + v[i + 2].y - y2) / maxf(0.28, (local[i + 2].x - local[i - 2].x) * 0.5)
			var far = (v[i - 4].y + v[i + 4].y - y2) / maxf(0.64, (local[i + 4].x - local[i - 4].x) * 0.5)
			var z0 = v[i - stride].y if i >= stride else course.height(local[i].y - zstep, local[i].x, false)
			var z1 = v[i + stride].y if i + stride < v.size() else course.height(local[i].y + zstep, local[i].x, false)
			var longitudinal = (z0 + z1 - y2) / zstep
			exposure[i * 4] = roundi(255.0 * clampf(0.48 * maxf(0.0, maxf(near, far)) + 0.43 * maxf(longitudinal, 0.0), 0.0, 1.0))

		if loose: exposure[i * 4 + 1] = roundi(course.sand(local[i].y, local[i].x) * 255.0)
		if eroded: exposure[i * 4 + 1] = roundi(course.soft(local[i].y, local[i].x) * 255.0)
		nor.append(b.cross(a).normalized())
		tan.append_array(PackedFloat32Array([b.x, b.y, b.z, -1]))
	var arrays = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = nor
	arrays[Mesh.ARRAY_TANGENT] = tan
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_CUSTOM0] = exposure
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = local
	arrays[Mesh.ARRAY_INDEX] = idx
	var ground = MeshInstance3D.new()
	ground.mesh = ArrayMesh.new()
	ground.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	ground.material_override = surface_material
	ground.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if start in [3350, 4150, 4200, 4300, 4700, 4750, 4800, 4850, 4900] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(ground)




const RIBBON = "\nshader_type spatial;\nrender_mode cull_disabled;\nvarying vec3 ws;\nvoid vertex(){ws=VERTEX;}\nvoid fragment(){\n  vec2 uv=UV;\n  float shoulder=smoothstep(3.5,5.1,abs(uv.x));\n  float a=1.-smoothstep(2998.,3004.,uv.y);\n  float snow=smoothstep(4410.,4920.,uv.y);\n  float bridge=1.-smoothstep(31.,34.,abs(uv.y-1000.));\n  float m=smoothstep(3860.,3920.,uv.y)*(1.-smoothstep(4380.,4430.,uv.y));\n  vec3 surface=mix(mix(vec3(.22,.187,.14),vec3(.082,.047,.025),m),vec3(.095,.095,.108),a);\n  vec3 dirt=mix(vec3(.111,.12,.049),vec3(.152,.139,.125),smoothstep(4310.,4510.,uv.y));\n  surface=mix(surface,dirt,shoulder);\n  float line=min(abs(abs(uv.x)-3.97),abs(uv.x)+step(2.75,mod(uv.y,8.)));\n  float aa=max(fwidth(uv.x)*.52,.07);\n  surface=mix(surface,vec3(.77,.74,.71),a*(1.-smoothstep(.10-aa,.1+aa,line))*min(1.,.23/aa));\n  float settle=mix(smoothstep(.36,.77,snow)*smoothstep(1.87,3.,abs(uv.x)),1.,smoothstep(4900.,4919.,uv.y));\n  surface=mix(surface,vec3(.691,.796,.901),settle);\n  ALBEDO=surface;ROUGHNESS=.95;\n}"





















func long_road():
	var mat: = Shader.new()
	mat.code = RIBBON
	far_mat.shader = mat
	post_mat.vertex_color_use_as_albedo = true
	post_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	post_mat.roughness = 0.83
	for n in range(-3, 105):
		var key: = Node3D.new()
		key.name = "Horizon_%d" % n
		key.visible = false
		var base: = n * STEP
		var st: = SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.set_material(far_mat)
		var xs: = [-1.0, - 0.6, - 0.25, -4.38, -3.96, -2.0, 0.0, 2.0, 3.96, 4.38, 0.25, 0.6, 1.0]
		for j in 21:
			var s: = base + 2.5 * j
			for k in xs.size():
				var x: float = xs[k]
				var side: = signf(x)
				var outer: = absf(x) == 1.0
				if k < 3 or k >= 10: x = side * lerpf(4.45, course.extent(s, side), absf(x))
				var p: Vector3 = course.point(s, x)
				if x > 8.0 and s >= 4510.0:
					var slide: = smoothstep(4510.0, 4600.0, s) * smoothstep(9.0, 23.0, x)
					p.y -= slide * (10.0 + 0.21 * x)
					if outer:
						p.y -= slide * (41.0 + 8.0 * sin(p.z * 0.064) + 4.0 * sin(p.z * 0.27))
						p.x += slide * (34.0 + 5.0 * cos(p.z * 0.083) + 2.4 * sin(p.z * 0.2))
				st.set_normal(Vector3.UP)
				st.set_uv(Vector2(x, s))
				st.add_vertex(p - Vector3.UP * (107.0 if outer else 0.0))
				if j > 0 and k > 0:
					var ix: = j * 13 + k
					for offset in [-14, 0, -13, -14, -1, 0]: st.add_index(ix + offset)
		var surface: = MeshInstance3D.new()
		surface.mesh = st.commit()
		surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		key.add_child(surface)
		distance_cues(key, base)
		scenery.proxy_trees(key, course, base, base + STEP)
		distant[n] = key
		add_child(key)

func proxy_panel(st: SurfaceTool, a: Vector3, b: Vector3, height: float, color: Color):
	st.set_color(color)
	st.set_normal(Vector3.UP)
	for p in [a, b, b + Vector3.UP * height, a, b + Vector3.UP * height, a + Vector3.UP * height]: st.add_vertex(p)

func distance_cues(key, base):
	if base < 0 or base >= 4900: return
	var mat: = SurfaceTool.new()
	mat.begin(Mesh.PRIMITIVE_TRIANGLES)
	mat.set_material(post_mat)
	var white: = Color("#edeee5")
	var black: = Color("#191d1d")
	var bronze: = Color("#79604c")
	var count: = 0
	for s in range(base, base + STEP):
		var guard: bool = (s >= 300 and s < 1700 and s % 5 == 0 and (s % 320 < 210 or abs(s - 1000) < 31))
		var marker: bool = (s >= 300 and s < 1700 and s % 24 == 0) or (s >= 1700 and s < 2950 and s % 17 == 0)
		var pole: bool = s >= 2980 and (s % 83 == 0 or (s > 3900 and s % 32 == 0))
		if not (guard or pole or marker): continue
		count += 1
		for side in [-1.0, 1.0]:
			var x: float = side * (course.width(s) + 0.4)
			var right: Vector3 = Vector3.RIGHT.rotated(Vector3.UP, - course.heading(s)) * 0.094
			var p: Vector3 = course.point(s, x)
			if guard and (side > 0.0 or abs(s - 1000) < 31):
				var k: Vector3 = course.point(s + 5.0, x)
				proxy_panel(mat, p + Vector3.UP * 0.58, k + Vector3.UP * 0.58, 0.24, Color("#9eaaac"))
			if marker or pole:
				proxy_panel(mat, p - right, p + right, 1.22, bronze if pole else white)
				proxy_panel(mat, p - right + Vector3.UP * 1.22, p + right + Vector3.UP * 1.22, 0.29, Color("#de3524") if pole else black)
	if count > 0:
		var mesh: = MeshInstance3D.new()
		mesh.mesh = mat.commit()
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mesh.visibility_range_end = 760.0
		key.add_child(mesh)




const MASSIF = "\nshader_type spatial;\nrender_mode unshaded, cull_disabled, fog_disabled;\nuniform sampler2D granite : source_color,filter_linear_mipmap,repeat_enable;\nuniform sampler2D forest : source_color,filter_linear_mipmap,repeat_enable;\nuniform sampler2D loose : source_color,filter_linear_mipmap,repeat_enable;\nvarying vec3 pos;\nvarying vec3 vs;\nvoid vertex(){pos=VERTEX;vs=NORMAL;}\nvoid fragment(){\n // Retain creases on exposed granite while smoothing the valley floor.\n vec3 facet=normalize(cross(dFdx(pos),dFdy(pos)));\n facet=facet.y<0. ? -facet : facet;\n vec3 n=normalize(mix(vs,facet,.29*smoothstep(135.,435.,pos.y)));\n vec2 p=vec2(pos.x+.68*pos.z,pos.z-.63*pos.x);\n float d=length(CAMERA_POSITION_WORLD-pos);\n float altitude=pos.y;\n vec2 uv=p*.0107+vec2(-.0029,.0051)*altitude;\n vec2 face=vec2(pos.z*.014+pos.x*.0031, altitude*.021+.0027*pos.x+.0012*pos.z);\n float steep=smoothstep(.31,.75,1.-abs(n.y));\n float scree=texture(loose,uv*.39).r;\n float crag=texture(granite,uv*.54).r;\n vec3 seam=mix(texture(granite,uv*vec2(2.2,.77)).rgb,texture(granite,face*vec2(.95,1.15)).rgb,steep);\n float grove=texture(forest,uv*.12).r;\n float needles=texture(forest,p*.131).r;\n float glacier=texture(granite,uv*.118).r;\n float ridge=clamp(.5+(crag-.245)*1.5+(seam.r-.24)*1.88+scree*.37,0.,1.);\n float strata=texture(granite,face*vec2(1.7,3.4)+.14*grove).g;\n float striation=clamp(.26+1.15*crag+.83*seam.r+grove*.33+.81*strata,0.22,1.54);\n float light=clamp(.145+dot(n,normalize(vec3(-.57,.86,.43)))*.91,0.,1.);\n float forest_edge=smoothstep(.109,.301,grove+.13*scree+.001*needles);\n vec3 fir=mix(vec3(.013,.035,.023),vec3(.051,.081,.042),ridge)*(.55+needles*3.7);\n vec3 meadow=mix(vec3(.111,.137,.061),vec3(.174,.171,.096),ridge)*(.67+needles*1.54);\n vec3 foliage=mix(fir,meadow,forest_edge);\n vec3 rock=mix(vec3(.041,.047,.062),vec3(.194,.182,.161),ridge)*striation;\n float stone=smoothstep(174.,411.,altitude+403.*(1.-n.y)+154.*(grove-.15)+118.*(scree-.17));\n // Interleave denser runs of firs and lighter grass along the lower ridges.\n float fringe=smoothstep(.08,.24,texture(forest,uv*.23+vec2(.17,.2)).r+.085*ridge);\n foliage*=mix(vec3(.56,.68,.64),vec3(1.21,1.16,1.03),fringe);\n vec3 c=mix(foliage,rock,stone);\n float f=altitude-482.+(n.y-.84)*471.+(glacier-.21)*350.+(grove-.115)*216.+(scree-.21)*63.;\n float snow=smoothstep(-23.,19.,f+(.32-crag)*215.-seam.g*231.+27.);\n vec3 ice=mix(vec3(.325,.4,.53),vec3(.755,.847,.944),light)*(.67+.8*seam.g+.34*grove);\n c=mix(c,ice,snow);\n vec3 lit=vec3(.385,.51,.71)+vec3(.923,.812,.69)*light;\n c*=lit;\n float haze=1.-exp(-d*.000178);\n vec3 fog=mix(vec3(.115,.203,.317),vec3(.254,.367,.52),smoothstep(410.,3950.,d));\n ALBEDO=mix(c,fog,haze);\n}"

















































var scars: = FastNoiseLite.new()
var hills: = FastNoiseLite.new()
func range_height(x: float, z: float) -> float:
	var h: = hills.get_noise_2d(x, z)
	var broken: = scars.get_noise_2d(x, z)
	var wind: = hills.get_noise_2d(z * 1.47, x * 1.22)
	var level: = -38.0 + minf(45.0, (1620.0 + z) * 0.027)
	var floor_high: = 117.0 + clampf(( - z - 1820.0) * 0.086, 0.0, 224.0)
	var climb: = clampf((x - 36.0) / 394.0, 0.0, 1.0)
	var trail: = lerpf(level, lerpf(-37.0, 107.0, climb), smoothstep(1460.0, 1610.0, - z))
	trail = lerpf(trail, floor_high, smoothstep(1840.0, 1970.0, - z))

	var low: = Vector2(maxf(0.0, absf(x) - 36.0), maxf(0.0, absf(z + 800.0) - 1038.0)).length()
	var bend: = Vector2(maxf(0.0, absf(x - 222.0) - 214.0), maxf(0.0, absf(z + 1720.0) - 119.0)).length()
	var high: = Vector2(maxf(0.0, absf(x - 395.0) - 42.0), maxf(0.0, absf(z + 2880.0) - 1160.0)).length()
	var edge: = minf(bend, minf(low, high))
	var variation: = smoothstep(32.0, 440.0, edge)
	var lake: = Vector2((x - 772.0) * 1.25, (z + 3913.0) * 0.87).length()
	var basin: = smoothstep(-8.0, 287.0, x - 427.0) * smoothstep(1700.0, 2190.0, - z)
	var bank: = trail - 37.0 - basin * (118.0 + 61.0 * smoothstep(2180.0, 3011.0, - z))
	bank += variation * (h * 78.0 + broken * 18.0 + wind * 16.0)


	var pass_gap: = smoothstep(150.0, 900.0, x - 370.0) * smoothstep(2980.0, 4370.0, - z)
	var distance: = edge * (1.0 - 0.27 * basin)
	var peaks: = smoothstep(89.0, 1490.0, distance)
	var crags: = clampf(0.4 + h * 0.39 + broken * 0.166 + wind * 0.108, 0.02, 1.0)
	var shoulder: = 6.0 * smoothstep(0.0, 57.0, edge) * broken
	var teeth: = scars.get_noise_2d(x * 3.8 + wind * 31.0, z * 3.8)
	var spurs: = peaks * (73.0 + 620.0 * crags + teeth * 38.0) * (1.0 - 0.61 * pass_gap)
	bank += spurs + shoulder

	bank = lerpf(bank, 23.0 + broken * 17.0 + lake * 0.25, 1.0 - smoothstep(265.0, 368.0, lake + h * 42.0))
	if lake > 321.0 and lake < 475.0: bank = maxf(bank, 89.0 + 24.0 * smoothstep(321.0, 403.0, lake))
	return bank

const GRID_SPACING: = 1000.0 / 48.0
func horizon():
	scars.noise_type = FastNoiseLite.TYPE_SIMPLEX
	scars.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	scars.fractal_gain = 0.432
	scars.fractal_octaves = 5
	scars.frequency = 0.00241
	scars.seed = 84
	hills.frequency = 0.00102
	hills.fractal_octaves = 4
	hills.seed = 930
	var mat: = Shader.new()
	mat.code = MASSIF
	sky_range.shader = mat
	sky_range.set_shader_parameter("granite", preload("res://materials/gray_rocks_Diffuse.jpg"))
	sky_range.set_shader_parameter("forest", preload("res://materials/forest_ground_04_Diffuse.jpg"))
	sky_range.set_shader_parameter("loose", preload("res://materials/brown_mud_rocks_01_Diffuse.jpg"))

	const CELLS: = 48
	const SIZE: = GRID_SPACING
	for i in range(-2, 3):
		for j in range(-6, 2):
			var points: = PackedVector3Array()
			var normals: = PackedVector3Array()
			var indices: = PackedInt32Array()
			for iz in range(-1, CELLS + 2):
				for ix in range(-1, CELLS + 2):
					var x: float = ((i * CELLS) + ix) * SIZE
					var z: float = ((j * CELLS) + iz) * SIZE
					points.append(Vector3(x, range_height(x, z), z))
			var n: = CELLS + 3
			normals.resize(points.size())
			for iz in range(1, CELLS + 2):
				for ix in range(1, CELLS + 2):
					var k: = iz * n + ix
					normals[k] = (points[k + n] - points[k - n]).cross(points[k + 1] - points[k - 1]).normalized()
					if ix > 1 and iz > 1:
						indices.append_array(PackedInt32Array([k - n - 1, k, k - n, k - n - 1, k - 1, k]))
			var arrays: = []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = points
			arrays[Mesh.ARRAY_NORMAL] = normals
			arrays[Mesh.ARRAY_INDEX] = indices
			var peaks: = MeshInstance3D.new()
			peaks.mesh = ArrayMesh.new()
			peaks.mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			peaks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			peaks.material_override = sky_range
			add_child(peaks)
	distant_lake()
	lakeside()

const LAKE = "\nshader_type spatial;\nrender_mode unshaded, fog_disabled;\nuniform sampler2D sky:source_color,filter_linear_mipmap,repeat_enable;\nuniform sampler2D waves:filter_linear_mipmap,repeat_enable;\nvoid fragment(){\n  vec2 world=UV*vec2(595.,852.);\n  vec2 ripple=texture(waves,world*vec2(.009,.042)+vec2(TIME*.022,0.)).xy-.5;\n  vec2 wind=texture(waves,world*vec2(.0021,.015)+vec2(0.,TIME*.007)).xy-.5;\n  vec3 v=normalize((INV_VIEW_MATRIX*vec4(VIEW,0.)).xyz);\n  vec2 uv=vec2(.777-.1*v.x,.475-.17*v.y)+ripple*.027+wind*.019;\n  vec3 refl=texture(sky,uv).rgb;\n  float slope=1.-smoothstep(.09,.46,abs(v.y));\n  vec3 teal=mix(vec3(.018,.137,.154),vec3(.015,.052,.085),slope);\n  ALBEDO=mix(teal, refl*vec3(.55,.85,1.), .26+slope*.45)+vec3(.039,.064,.085)+ripple.y*.056;\n}\n"
















func distant_lake():
	var mat: = ShaderMaterial.new()
	mat.shader = Shader.new()
	mat.shader.code = LAKE
	mat.set_shader_parameter("sky", preload("res://materials/Swiss.jpg"))
	mat.set_shader_parameter("waves", preload("res://materials/brown_mud_rocks_01_nor_gl.jpg"))
	var lake: = MeshInstance3D.new()
	var mesh: = PlaneMesh.new()
	mesh.size = Vector2(595.0, 852.0)
	lake.mesh = mesh
	lake.material_override = mat
	lake.position = Vector3(772.0, 90.0, -3913.0)
	lake.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lake)



func basin_height(p: Vector2) -> float:
	var corner: = (p / GRID_SPACING).floor() * GRID_SPACING
	var t: = (p - corner) / GRID_SPACING
	var a: = range_height(corner.x, corner.y)
	var d: = range_height(corner.x + GRID_SPACING, corner.y + GRID_SPACING)
	var h: = range_height(corner.x + GRID_SPACING, corner.y) if t.x > t.y else range_height(corner.x, corner.y + GRID_SPACING)
	return a * (1.0 - maxf(t.x, t.y)) + h * absf(t.x - t.y) + d * minf(t.x, t.y)

func inn(st: SurfaceTool, p: Vector3, b: Basis, roof: Color):
	var color: = Color("#aba695")
	var back: = Color("#746761")
	for side in [-1.0, 1.0]:
		var a: = p + b * Vector3(-5.0, -5.0, side * 6.0)
		var c: = p + b * Vector3(5.0, -5.0, side * 6.0)
		proxy_panel(st, a, c, 11.0, color)
		var e: = p + b * Vector3(5.0 * side, -5.0, 6.0)
		var f: = p + b * Vector3(5.0 * side, -5.0, -6.0)
		proxy_panel(st, e, f, 11.0, back)
		st.set_color(color)
		for q in [a + Vector3.UP * 11.0, c + Vector3.UP * 11.0, p + b * Vector3(0.0, 9.0, side * 6.0)]: st.add_vertex(q)
		st.set_color(roof.darkened(0.24) if side > 0.0 else roof)
		var l: = p + b * Vector3(side * 5.6, 5.8, 6.5)
		var r: = p + b * Vector3(side * 5.6, 5.8, -6.5)
		var u: = p + b * Vector3(0.0, 9.0, 6.5)
		var v: = p + b * Vector3(0.0, 9.0, -6.5)
		for q in [l, u, r, r, u, v]: st.add_vertex(q)

func lakeside():
	var rng: = RandomNumberGenerator.new()
	rng.seed = 619
	var towns: = [Vector2(725.0, -4256.0), Vector2(994.0, -4070.0), Vector2(548.0, -4093.0)]
	var roofs: = [Color("#572d21"), Color("#4d4847"), Color("#382e2b")]
	var mat: = SurfaceTool.new()
	mat.begin(Mesh.PRIMITIVE_TRIANGLES)
	var walls: StandardMaterial3D = post_mat.duplicate()
	walls.disable_fog = true
	walls.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	walls.albedo_color = Color("#acb2b4")
	walls.emission_enabled = true
	walls.emission = Color("#465769")
	mat.set_material(walls)
	var inns: = 0
	for town in towns:
		for i in 7:
			for j in 6:
				if rng.randf() < 0.38: continue
				var p: Vector2 = town + Vector2((i - 3) * 19 + rng.randf_range(-2.0, 2.0), (j - 3) * 23 + rng.randf_range(-2.0, 2.0))
				var y: = basin_height(p)
				if y < 94.0 or y > 151.0: continue
				if absf(basin_height(p + Vector2(6.0, 6.0)) - y) > 4.0: continue
				var b: = Basis(Vector3.UP, rng.randf_range( - 0.36, 0.36))
				inn(mat, Vector3(p.x, y, p.y), b, roofs[rng.randi_range(0, 2)])
				inns += 1
	if inns:
		var huts: = MeshInstance3D.new()
		huts.mesh = mat.commit()
		huts.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		huts.visibility_range_end = 1790.0
		add_child(huts)
	var trees: = []
	for j in 130:
		var grove: = Vector2(rng.randf_range(506.0, 1420.0), rng.randf_range(-4830.0, -3660.0))
		for i in 21:
			var p: = grove + Vector2(rng.randfn(0.0, 34.0), rng.randfn(0.0, 24.0))
			var y: = basin_height(p)
			if y < 94.0 or y > 242.0 or p.x < 483.0: continue
			if p.distance_to(towns[0]) < 51.0 or p.distance_to(towns[1]) < 49.0: continue
			var h: = rng.randf_range(0.45, 1.02)
			var b: = Basis(Vector3.UP, rng.randf_range(-1.0, 1.0)).scaled(Vector3(h, h, h))
			trees.append(Transform3D(b, Vector3(p.x, y - 0.78, p.y)))
	var mm: = MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = scenery.models[scenery.SPRUCE]
	mm.instance_count = trees.size()
	for k in trees.size(): mm.set_instance_transform(k, trees[k])
	var firs: = MultiMeshInstance3D.new()
	firs.multimesh = mm
	var needle: = ShaderMaterial.new()
	needle.shader = Shader.new()
	needle.shader.code = "\nshader_type spatial;\nrender_mode unshaded, cull_disabled, fog_disabled;\nuniform sampler2D canopy:source_color,filter_linear_mipmap;\nvoid fragment(){\n vec4 spruce=texture(canopy,UV);\n if(spruce.a<.435){discard;}\n float d=length(VERTEX);\n float haze=clamp((d-121.)*.00018,.0,.33);\n vec3 shade=vec3(.013,.035,.029)+spruce.rgb*.226;\n ALBEDO=mix(shade,vec3(.148,.229,.313),haze);\n}\n"












	needle.set_shader_parameter("canopy", preload("res://flora/spruce0.webp"))
	firs.material_override = needle
	firs.visibility_range_end = 1520.0
	firs.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(firs)



	for belt in 6:
		var conifers: = []
		var origin: = Vector2(95.0 if belt < 4 else 540.0, 195.0 - 429.0 * (belt % 4))
		for group in 18:
			var grove: = origin + Vector2(rng.randf_range(42.0, 380.0), rng.randf_range(-426.0, -12.0))
			for k in 26:
				var p: = grove + Vector2(rng.randfn(0.0, 29.0), rng.randfn(0.0, 36.0))
				if p.x < 104.0 or p.y < -1480.0: continue
				var y: = basin_height(p)
				if y > 242.0: continue
				var h: = rng.randf_range(0.62, 1.26)
				var b: = Basis(Vector3.UP, rng.randf_range(-1.0, 1.0)).scaled(Vector3(h, h, h))
				conifers.append(Transform3D(b, Vector3(p.x, y - 1.3, p.y)))
		if conifers.is_empty(): continue
		var patch: = MultiMesh.new()
		patch.transform_format = MultiMesh.TRANSFORM_3D
		patch.mesh = scenery.models[scenery.SPRUCE]
		patch.instance_count = conifers.size()
		for j in conifers.size(): patch.set_instance_transform(j, conifers[j])
		var grove_node: = MultiMeshInstance3D.new()
		grove_node.multimesh = patch
		grove_node.material_override = needle
		grove_node.visibility_range_end = 1380.0
		grove_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(grove_node)

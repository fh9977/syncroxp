extends Node3D



var valley
var surface_material = ShaderMaterial.new()
var course
var ahead = 5
var rng = RandomNumberGenerator.new()
var pts = PackedVector3Array()
var norms = PackedVector3Array()
var tex = PackedVector2Array()
var tint = PackedColorArray()
var ids = PackedInt32Array()
var row = []
var prior = []
const UP = Vector3.UP

func setup(route, test = false):
    course = route
    surface_material.shader = preload("res://highstreet.gdshader")
    surface_material.set_shader_parameter("salt", preload("res://salt.png"))
    surface_material.set_shader_parameter("tar", preload("res://materials/asphalt.jpg"))
    surface_material.set_shader_parameter("moraine", preload("res://materials/gravel_ground_01_Diffuse.jpg"))
    if test: return
    rng.seed = 202703

    for k in range(-90, 390, 60):
        pave(k, k + 60)
        for side in [-1, 1]:
            meadow(k, k + 60, side)
        commit("Rue_%d" % k)
    woods()
    revetment()
    preload("res://props.gd").new().village_signs(self, course)
    preload("res://village_arch.gd").new().build(self, course)
    preload("res://village_event.gd").new().build(self, course)

    valley = preload("res://valley.gd").new()
    valley.name = "Jaunpass"
    add_child(valley)
    valley.setup(course, surface_material)

func focus(s, _full = false):
    if valley: valley.focus(s, ahead)

func loc(s: float, x: float, y: float) -> Vector3:
    var v: Vector2 = course.flat(s, clampf(x, -24.0, 24.0))
    v.x += x - clampf(x, -24.0, 24.0)
    return Vector3(v.x, course.level(s) + y, v.y)

func start_row():
    prior = []
    row = []

func put(s: float, x: float, h: float, c: Color, n: Vector3 = Vector3.UP):
    row.append(pts.size())
    pts.append(loc(s, x, h))
    norms.append(n)
    tex.append(Vector2(x, s))
    tint.append(c)

func end_row():
    if not prior.is_empty():
        for i in range(1, row.size()):
            ids.append_array(PackedInt32Array([prior[i - 1], row[i - 1], row[i], prior[i - 1], row[i], prior[i]]))
    prior = row
    row = []

func commit(label):
    var arrays = []
    arrays.resize(Mesh.ARRAY_MAX)
    arrays[Mesh.ARRAY_VERTEX] = pts
    arrays[Mesh.ARRAY_NORMAL] = norms
    arrays[Mesh.ARRAY_COLOR] = tint
    arrays[Mesh.ARRAY_TEX_UV] = tex
    arrays[Mesh.ARRAY_INDEX] = ids
    var m = ArrayMesh.new()
    m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
    var part = MeshInstance3D.new()
    part.name = label
    part.mesh = m
    part.material_override = surface_material
    part.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(part)
    pts.clear()
    norms.clear()
    tint.clear()
    tex.clear()
    ids.clear()

func pave(a, b):
    start_row()
    for s in range(a, b + 1):
        for x in [-4.21, 0.0, 4.21]:
            put(s, x, -0.019 * abs(x), Color.BLACK, Vector3(0.019 * signf(x), 1.0, course.gradient(s)).normalized())
        end_row()
    for side in [-1.0, 1.0]:
        start_row()
        for s in range(a, b + 1):
            var inward = Vector3(-side, 0, 0).rotated(UP, -course.heading(s))
            var curb = Color(0.4, 0.0, 0.0)
            put(s, side * 4.2, -0.086, curb, inward)
            put(s, side * 4.2, 0.096, curb, inward)
            put(s, side * 4.23, 0.124, curb)
            put(s, side * 4.435, 0.124, curb)
            end_row()
        start_row()
        for s in range(a, b + 1):
            put(s, side * 4.43, 0.118, Color(0.2, 0.0, 0.0))
            put(s, side * 7.9, 0.154, Color(0.2, 0.0, 0.0))
            end_row()

func slope(s: float, x: float) -> float:
    var foot = lerpf(21.0, 8.0, smoothstep(213.0, 252.0, s))
    var l = maxf(abs(x) - foot, 0.0)
    var v = 0.43 if x < 0.0 else lerpf(0.23, -0.47, smoothstep(96.0, 249.0, s))
    var rise = l * (v + 0.07 * sin(s * 0.045 + x * 0.06)) + minf(l * 0.27, 2.4) * cos(x * 0.23 + s * 0.17) * 0.54
    return 0.148 + rise + smoothstep(7.91, 10.0, abs(x)) * (0.28 + 0.145 * sin(s * 0.8 + x * 0.38))

func meadow(a, b, side):
    start_row()
    for s in range(a, b + 1, 2):
        for d in [7.82, 8.5, 9.5, 11.0, 13.0, 16.0, 20.0, 24.0, 29.0, 34.0, 40.0, 46.0, 54.0, 66.0, 82.0, 110.0, 145.0]:
            var x = d * side
            var n = Vector3((slope(s, x - 0.6) - slope(s, x + 0.6)) * 0.83, 1.0, (slope(s + 0.6, x) - slope(s - 0.6, x)) * 0.83).normalized()
            var p = clampf(0.96 + 0.12 * cos(s * 0.4 + x * 0.37) + 0.23 * sin(x * 1.4 + s * 0.26) - 0.28 * smoothstep(12.0, 25.0, d), 0.09, 0.99)
            put(s, x, slope(s, x), Color(0.85, p, 0.94), n)
        end_row()

func woods():
    var f = preload("res://forest.gd").new()
    add_child(f)
    f.rng.seed = 76313
    var near = []
    var far = [[], []]
    var routes = [[-39, -22, 16, 44, 69, 103, 132, 164, 205, 226, 249, 262, 275, 293, 313, 321, 336], [-29, -14, 20, 47, 79, 114, 150, 172, 207, 229, 257, 288, 310, 339]]
    for i in 2:
        var side = -1.0 if i == 0 else 1.0
        for s in routes[i]:
            var x = side * (f.pick(8.3, 10.0) if s < 249 else f.pick(7.5, 13.0))
            var p = loc(s, x, slope(s, x) - 0.18)
            var sc = f.pick(0.72, 1.25)
            if s < 0: sc = 0.76
            if s in [16, 103, 226, 293, 114, 257]: continue
            near.append(f.spot(p.x, p.y, p.z, Vector3(sc * 0.93, sc, sc * 0.93), Color(0.83, 0.94, 0.81)))
        for j in 370:
            var s = f.pick(-75, 425)
            var x = side * f.pick(24.5 if s < 244 else 12.0, 99.0)
            var p = loc(s, x, slope(s, x) - 0.37)
            var sc = f.pick(0.44, 1.26)
            far[j % 2].append(f.spot(p.x, p.y, p.z, Vector3(sc, sc, sc), Color(0.94, 1.02, 0.86)))
    f.place(f.trunk(), near, "Sapins")
    f.place(f.crown(2.1), near, "Branches")
    for i in 2:
        var mesh = f.far_tree(i)
        var m = mesh.surface_get_material(0)
        m.albedo_color = Color(0.62, 0.72, 0.56)
        m.emission_enabled = true
        m.emission = Color(0.046, 0.064, 0.035)
        m.emission_energy_multiplier = 0.77
        f.place(mesh, far[i], "Forest", false)
    var larch = []
    for data in [[16.0, -7.55, 1.0], [103.0, -8.7, 0.87], [226.0, -9.35, 0.91], [293.0, -9.6, 1.25], [114.0, 8.7, 0.76], [257.0, 9.2, 1.14]]:
        var p = loc(data[0], data[1], slope(data[0], data[1]) - 0.19)
        larch.append(f.spot(p.x, p.y, p.z, Vector3.ONE * data[2], Color(0.33, 0.286, 0.26)))
    f.place(preload("res://event/larch.res"), larch, "Melezes", false)

func revetment():

    var st = SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    var rock = StandardMaterial3D.new()
    rock.albedo_texture = preload("res://arch/timber.jpg")
    rock.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
    rock.vertex_color_use_as_albedo = true
    rock.cull_mode = BaseMaterial3D.CULL_DISABLED
    rock.roughness = 0.91
    st.set_material(rock)
    for data in [[-23, -9, 1, 7.68, 0.97], [15, 22, -1, 7.37, 0.83], [79, 85, 1, 7.46, 0.84], [95, 105, -1, 7.38, 0.72], [131, 137, -1, 7.73, 0.96], [215, 224, 1, 7.53, 0.69], [249, 292, -1, 7.42, 1.16], [257, 287, 1, 7.4, 0.8], [307, 379, -1, 7.28, 1.26], [319, 356, 1, 7.42, 0.66]]:
        var s = float(data[0])
        var side = data[2]
        while s < data[1]:
            var t = minf(data[1], s + 3.7)
            var h = data[4] + rng.randf_range(-0.021, 0.021)
            var x = data[3] * side
            var depth = side * 0.54
            var p1 = loc(s, x, -0.02)
            var p2 = loc(t, x, -0.02)
            var p3 = loc(t, x, h)
            var p4 = loc(s, x, h)
            var p5 = loc(s, x + depth, h - 0.01)
            var p6 = loc(t, x + depth, h - 0.01)
            var p7 = loc(s, x + depth, -0.02)
            var p8 = loc(t, x + depth, -0.02)
            var n = Vector3(-side, 0, 0).rotated(UP, -course.heading(s))
            var u = Vector2(0.0, 0.13)
            var v = Vector2(0.49 * (t - s) / 3.7, 0.13)
            var r = Vector2(v.x, 0.13 + 0.119 * h)
            var l = Vector2(0.0, r.y)
            var axis = (p1 - p2).normalized()
            panel(st, [p1, p2, p3, p4], [l, r, v, u], n, 1.0)
            panel(st, [p8, p7, p5, p6], [l, r, v, u], -n, 0.92)
            panel(st, [p7, p1, p4, p5], [l, l + Vector2(0.07, 0), u + Vector2(0.07, 0), u], axis, 0.88)
            panel(st, [p2, p8, p6, p3], [l, l + Vector2(0.07, 0), u + Vector2(0.07, 0), u], -axis, 0.88)
            panel(st, [p4, p3, p6, p5], [u, v, v + Vector2(0, 0.07), u + Vector2(0, 0.07)], UP, 1.2)
            s = t
        start_row()
        for i in range(data[0] * 3, data[1] * 3 + 1):
            var station = i / 3.0
            var x = side * data[3]
            var h = data[4] + 0.1 + 0.034 * sin(0.5 * i) + 0.016 * cos(2.7 * i)
            var c = Color(0.72, 0.98, 0.97)
            put(station, x - side * 0.042, h - 0.156, c, Vector3(-side, 0.1, 0))
            put(station, x, h - 0.046, c)
            put(station, x + side * 0.263, h, c)
            put(station, x + side * 0.545, h - 0.031, c)
            put(station, x + side * 0.59, h - 0.17, c, Vector3(side, 0.1, 0))
            end_row()
    commit("Coping")
    st.index()
    var wall = MeshInstance3D.new()
    wall.mesh = st.commit()
    wall.name = "Murets"
    add_child(wall)

func panel(st, p, uv, n, gain):
    for j in [0, 1, 2, 0, 2, 3]:
        var shade = (0.43 if j < 2 else 0.78) * gain
        st.set_color(Color(shade, shade, shade * 1.03))
        st.set_normal(n)
        st.set_uv(uv[j] + Vector2(0.504, 0))
        st.add_vertex(p[j])

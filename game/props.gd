extends RefCounted

const CREAM = Color("#f4e6c6")
const INK = Color("#142e34")
const RED = Color("#bf3526")
const GREEN = Color("#255845")
const GOLD = Color("#eea332")
const IRON = Color("#323738")
const TIMBER = Color("#805131")
const BEAMS = Color("#4f3528")
const GALV = Color("#9ba2a1")
const GLASS = Color("#273437")
const SHOPS = ["HÔTEL", "LA POSTE", "CAFÉ", "PENSION", "AUBERGE"]
const Hazards = preload("res://hazards.gd")
const Scenery = preload("res://scenery.gd")
const LIMITS = {56: 30, 326: 80, 1574: 70, 1681: 50, 1722: 30, 2121: 20, 2259: 40, 2314: 30, 2850: 40, 2978: 30}
# Each percentage is the maximum sustained grade of the following ramp.
# All fixed panels stand on the driver's right, facing the approach.
const GRADES = {1663: 15, 1801: 16, 2019: 16, 2181: 32, 2399: 16, 2561: 16, 2779: 16}
const GATES = {300: "VALLEY SPRINT", 1700: "SWITCHBACKS", 3000: "FOREST ROAD", 3900: "MUD & WATER", 4400: "AXLE TRAIL", 4680: "ROCK CRAWL"}
const ROAD_RED = Color("#d51622")
const SIGN_WHITE = Color("#fdfdfc")
const SIGN_INK = Color("#111316")
const SIGN_BLUE = Color("#07539a")
const SIGNS = {
    2950: "gravel",
    3206: "0,30 m",
    3440: "slip",
    3928: "slip",
    4025: "uneven",
    4125: "uneven",
    4260: "0,85 m",
    4310: "uneven",
    4625: "park",
    4828: "60%",
}
const STOCK = preload("res://van/Syncro.glb")
var panels
var pending_panels := []
const Y = Vector3.UP
const X = Vector3.RIGHT
const Z = Vector3.BACK
var scans = []
var box_mesh: BoxMesh
var finish: ShaderMaterial
var letter_cache = {}
var origin := Vector3.ZERO
var axes := Basis.IDENTITY
var boxes = []
var verts := PackedVector3Array()
var normals := PackedVector3Array()
var colors := PackedColorArray()
var rng = RandomNumberGenerator.new()
var road

func _init():
    var shader := Shader.new()
    shader.code = "\nshader_type spatial;\nrender_mode cull_disabled, diffuse_burley;\nuniform sampler2D wear : source_color, repeat_enable,filter_linear_mipmap;\nvarying vec2 face;\nvoid vertex(){\n\tvec3 p=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;\n\tface=vec2(p.x+p.z*.73,p.y+p.z*.43);\n}\nvoid fragment(){\n\tfloat grit=texture(wear,face*.51).r;\n\tALBEDO=pow(max(COLOR.rgb,vec3(0.)),vec3(2.2))*(.79+clamp(grit*1.15,.03,.55));\n\tROUGHNESS=.81;\n\tSPECULAR=.26;\n}\n"

    finish = ShaderMaterial.new()
    finish.shader = shader
    finish.set_shader_parameter("wear", preload("res://materials/gray_rocks_Diffuse.jpg"))
    box_mesh = BoxMesh.new()
    box_mesh.material = finish

    _prepare_race_text()

func _prepare_race_text():
    for shop in SHOPS: _cache_text(shop)
    _cache_text("16")
    for word in ["START", "FINISH", "ALPINE HILL CLIMB", "ALPINE CAMP", "V I S I T O R   C E N T R E"]:
        _cache_text(word)
    for word in GATES.values(): _cache_text(word)

func _base(s: float, x: float = 0.0, turn: float = 0.0):
    var right: Vector3 = road.frame(s).x
    right.y = 0.0
    right = right.normalized()
    axes = Basis(right, Y, right.cross(Y)).rotated(Y, turn)
    origin = road.point(s, x)

func _box(center: Vector3, dim: Vector3, c: Color, rot: Basis = Basis.IDENTITY):
    boxes.append([Transform3D(axes * rot * Basis.from_scale(dim), origin + axes * center), c])

func _stick(a: Vector3, b: Vector3, w: float, h: float, c: Color):
    var d = b - a
    if d.length_squared() < 1e-06: return
    var up = X if absf(d.normalized().y) > 0.998 else Y
    _box((a + b) * 0.5, Vector3(w, h, d.length() + 0.018), c, Basis.looking_at(d, up))

func _tri(a: Vector3, b: Vector3, c: Vector3, tint: Color):
    var n = axes * ((b - a).cross(c - a)).normalized()
    for pt in [a, c, b]:
        verts.append(origin + axes * pt)
        normals.append(n)
        colors.append(tint)

func _quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, tint: Color):
    _tri(a, b, c, tint)
    _tri(a, c, d, tint)

func _cache_text(word: String):
    if not letter_cache.has(word):
        var txt = TextMesh.new()
        txt.text = word
        txt.font_size = 32
        txt.font = preload("res://hud/BarlowCondensed_700Bold.ttf") if word != "16" and word not in SHOPS and word not in ["ALPINE CAMP", "V I S I T O R   C E N T R E"] else ThemeDB.fallback_font
        txt.depth = 0.0
        txt.curve_step = 1.0
        letter_cache[word] = [txt.get_faces(), txt.get_aabb()]

func _word(word: String, pos: Vector3, h: float, wide: float, col: Color):
    var bounds: AABB = letter_cache[word][1]
    if bounds.size.y < 0.0001: return
    var k = minf(h / bounds.size.y, wide / bounds.size.x)
    var start = origin + axes * (pos - bounds.get_center() * k)
    for p in letter_cache[word][0]:
        verts.append(start + axes * (p * k))
        normals.append(axes.z)
        colors.append(col)

func _emit(root: Node3D):
    for panel in pending_panels: root.add_child(panel)
    pending_panels.clear()
    if boxes.size() > 0:
        var mm = MultiMesh.new()
        mm.transform_format = MultiMesh.TRANSFORM_3D
        mm.use_colors = true
        mm.mesh = box_mesh
        mm.instance_count = boxes.size()
        for i in boxes.size():
            mm.set_instance_transform(i, boxes[i][0])
            mm.set_instance_color(i, boxes[i][1])
        var node = MultiMeshInstance3D.new()
        node.name = "Carpentry"
        node.multimesh = mm
        root.add_child(node)
    if verts.size() > 0:
        var attr = []
        attr.resize(Mesh.ARRAY_MAX)
        attr[Mesh.ARRAY_VERTEX] = verts
        attr[Mesh.ARRAY_NORMAL] = normals
        attr[Mesh.ARRAY_COLOR] = colors
        var mesh = ArrayMesh.new()
        mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, attr)
        mesh.surface_set_material(0, finish)
        var shape = MeshInstance3D.new()
        shape.name = "RallySignage"
        shape.mesh = mesh
        root.add_child(shape)
    boxes.clear()
    verts = PackedVector3Array()
    normals = PackedVector3Array()
    colors = PackedColorArray()

func _gantry(s: float, word: String):
    _base(s)
    var w = maxf(3.6, road.width(s) + 0.42)
    var col = RED if word == "START" else GREEN
    for side in [-1, 1]:
        var x = w * side
        _box(Vector3(x, 2, 0), Vector3(0.23, 6.3, 0.23), BEAMS)
        _box(Vector3(x, 0.33, 0), Vector3(0.45, 1.25, 0.48), IRON)
        _box(Vector3(x, 2.32, 0.128), Vector3(0.145, 3.3, 0.03), CREAM)
        _stick(Vector3(x, 3.11, 0), Vector3(x - side, 4.3, 0), 0.19, 0.15, TIMBER)
        _stick(Vector3(x, 4.74, 0), Vector3(x + side * 0.86, -0.21, -2.55), 0.044, 0.044, IRON)
    _box(Vector3(0, 4.61, 0), Vector3(2.0 * w + 0.34, 1.16, 0.18), col)
    _box(Vector3(0, 5.17, 0.1), Vector3(2.0 * w + 0.34, 0.063, 0.05), CREAM)
    _box(Vector3(0, 4.03, 0.1), Vector3(2.0 * w + 0.34, 0.063, 0.05), CREAM)
    _word(word, Vector3(0, 4.5, 0.099), 0.57, 3.64, CREAM)
    _word("ALPINE HILL CLIMB", Vector3(0, 4.965, 0.1), 0.137, 2.91, CREAM)
    for side in [-1, 1]:
        for i in 4:
            for j in 4:
                _box(Vector3(side * (w - 0.053 - j * 0.264), 4.21 + i * 0.264, 0.106), Vector3(0.266, 0.266, 0.022), INK if (i + j) % 2 == 0 else CREAM)

func _window(x: float, y: float, z: float, paint: Color):
    var p = Vector3(x, y, z)
    _box(p + Z * 0.046, Vector3(1.2, 1.53, 0.12), BEAMS)
    _box(p + Z * 0.12, Vector3(1.03, 1.38, 0.046), GLASS)
    _box(p + Z * 0.157, Vector3(0.05, 1.36, 0.043), CREAM)
    _box(p + Z * 0.156, Vector3(1.03, 0.045, 0.046), CREAM)
    for d in [-1, 1]:
        var q = p + X * d * 0.9 + Z * 0.085
        _box(q, Vector3(0.545, 1.5, 0.124), paint)
        for e in [-1, 1]: _box(q + Y * e * 0.49 + Z * 0.072, Vector3(0.54, 0.088, 0.03), paint.darkened(0.24))
    _box(p - Y * 0.815 + Z * 0.137, Vector3(1.41, 0.121, 0.326), TIMBER)

func _house(s: float, side: int, n: int):
    var span = road.width(s) + 6.72 + rng.randf_range(-0.35, 1.56)
    _base(s, side * span, -side * rng.randf_range(1.17, 1.55))
    var w = rng.randf_range(3.7, 4.18)
    var h = rng.randf_range(5.65, 6.45)
    var d = rng.randf_range(3.16, 3.6)
    var lime = [Color("#e9d6af"), Color("#bbafa0"), Color("#dec798"), Color("#eadfc6")][n % 4]
    var paint = [GREEN, RED, Color("#395866"), Color("#79644c"), BEAMS][n % 5]
    var slate = Color("#504c49") if n % 3 else Color("#80432e")
    _box(Y * 0.41, Vector3(w * 2.0, 5.02, d * 2.0), lime)
    _box(Y * (-0.53), Vector3(w * 2.0 + 0.12, 1.99, d * 2.0 + 0.14), Color("#898276"))
    _box(Y * (h + 2.91) * 0.5, Vector3(w * 2.0, h - 2.91, d * 2.0), BEAMS)
    for j in 11:
        var step = (h - 2.79) / 11.0
        _box(Vector3(0, 2.79 + step * (j + 0.5), d + 0.012), Vector3(2.0 * w, step - 0.018, 0.077), TIMBER.darkened(rng.randf_range(0.0, 0.27)))
    for sign_z in [-1, 1]:
        _tri(Vector3(-w * sign_z, h, sign_z * d), Vector3(w * sign_z, h, sign_z * d), Vector3(0, h + w * 0.52, sign_z * d), TIMBER.darkened(0.24))
        _box(Vector3(0, h, sign_z * (d + 0.05)), Vector3(2 * w + 0.4, 0.2, 0.24), BEAMS)
    for sign_x in [-1, 1]:
        var e = w + 0.84
        var high = h + w * 0.52
        _box(Vector3(sign_x * e * 0.5, high - e * 0.26, 0), Vector3(e * 1.131, 0.22, d * 2.0 + 1.7), slate, Basis(Z, -sign_x * 0.47952))
        for j in 14:
            _box(Vector3(sign_x * (j + 0.5) * e / 14.0, high - (j + 0.5) * 0.52 * e / 14.0 + 0.095, 0), Vector3(e / 12.72, 0.096, d * 2.0 + 1.7), slate.darkened(0.1 if j % 3 else 0.18), Basis(Z, -sign_x * 0.47952))
        _stick(Vector3(0, high, d + 0.858), Vector3(e * sign_x, h - 0.43, d + 0.858), 0.14, 0.24, TIMBER)
        _box(Vector3((w - 0.12) * sign_x, 1.94, d + 0.095), Vector3(0.2, 5.6, 0.21), BEAMS)
        for row in [1.63, 4.28]: _window(2.47 * sign_x, row, d + 0.018, paint)
        var prev = axes
        axes = axes.rotated(Y, sign_x * PI * 0.5)
        for row in [1.65, 4.32]:
            for win in [-1.69, 1.69]: _window(win, row, w, paint)
        axes = prev
    _window(0, 4.28, d + 0.01, paint)
    _box(Vector3(0, 0.96, d + 0.068), Vector3(1.39, 2.74, 0.18), BEAMS)
    _box(Vector3(0, 0.86, d + 0.158), Vector3(1.19, 2.57, 0.07), paint)
    _box(Vector3(0, 1.8, d + 0.221), Vector3(0.8, 0.71, 0.09), GLASS)
    _box(Vector3(0.46, 1.13, d + 0.26), Vector3(0.14, 0.18, 0.097), GOLD)
    _box(Vector3(0, 0.04, d + 0.4), Vector3(1.94, 0.43, 0.94), Color("#827463"))
    _box(Vector3(0, 2.94, d + 0.53), Vector3(2.0 * w, 0.22, 1.31), BEAMS)
    _box(Vector3(0, 3.96, d + 1.13), Vector3(2.0 * w, 0.11, 0.14), TIMBER)
    for j in 31:
        _box(Vector3((j - 15) * (w - 0.11) / 15.0, 3.46, d + 1.1), Vector3(0.159, 0.93, 0.08), TIMBER.darkened(rng.randf_range(0.03, 0.26)))
    _box(Vector3(0, 3.13, d + 1.14), Vector3(2.0 * w, 0.14, 0.14), BEAMS)
    for x in [-2.3, 2.3]:
        _box(Vector3(x, 3.72, d + 1.25), Vector3(1.55, 0.21, 0.25), BEAMS)
        for j in 8:
            _box(Vector3(x - 0.67 + j * 0.19, 3.86 + rng.randf_range(-0.035, 0.04), d + 1.25), Vector3(0.19, 0.15, 0.23), Color("#ba2c27") if j % 3 else Color("#3f5b24"))
    _box(Vector3(-1.92, h + 0.88, -0.81), Vector3(0.68, 3.27, 0.65), lime)
    _box(Vector3(-1.92, h + 2.45, -0.81), Vector3(0.87, 0.19, 0.82), IRON)

    if (n + side) % 3 == 0 or n <= 1:

        var face = Vector3(0, 3.52, d + 1.284)
        _box(face, Vector3(2.67, 0.67, 0.083), CREAM)
        _box(face + Z * 0.048, Vector3(2.57, 0.573, 0.029), paint)
        _word(SHOPS[n % 5], face + Z * 0.074, 0.29, 2.24, CREAM)
        for j in 21:
            var tint = CREAM if j % 2 else paint
            var center = Vector3((j - 10) * 0.353, 2.52, d + 0.87)
            _box(center, Vector3(0.355, 0.063, 1.43), tint, Basis(X, 0.33))
            _box(center + Z * 0.66 - Y * 0.329, Vector3(0.355, 0.205, 0.053), tint.darkened(0.1))

func _street_lamp(s: float, side: int, _festival: bool):
    _base(s, side * (road.width(s) + 1.09))
    _box(Y * 1.94, Vector3(0.084, 4.46, 0.084), IRON)
    _box(Y * 0.28, Vector3(0.22, 0.95, 0.22), IRON)
    _box(Y * 0.7, Vector3(0.245, 0.106, 0.245), BEAMS)
    _box(Y * 3.98, Vector3(0.18, 0.131, 0.18), IRON)
    var bulb = Vector3(-side * 0.78, 3.72, 0.0)
    _stick(Y * 4.11, bulb + Y * 0.39, 0.095, 0.082, IRON)
    _stick(Y * 3.55, bulb + Y * 0.366 - X * side * 0.064, 0.045, 0.042, IRON)
    _box(bulb, Vector3(0.29, 0.43, 0.29), Color("#f9dd99"))
    for i in [-1, 1]:
        _box(bulb + Y * 0.228 * i, Vector3(0.392, 0.046, 0.392), IRON)
        for j in [-1, 1]:
            _box(bulb + X * i * 0.146 + Z * j * 0.146, Vector3(0.034, 0.485, 0.034), IRON)
    _box(bulb + Y * 0.305, Vector3(0.21, 0.102, 0.21), IRON)
    _box(bulb - Y * 0.31, Vector3(0.093, 0.114, 0.093), IRON)
func _fence(s: float, side: int):
    var x = (road.width(s) + 0.83) * side
    _base(s, x)
    var d = axes.transposed() * (road.point(s + 3.0, x) - origin)
    _box(Y * 0.3, Vector3(0.15, 1.51, 0.15), BEAMS)
    for y in [0.41, 0.89]:
        _stick(Y * y, Y * y + d, 0.095, 0.146, TIMBER)
    if s < 36.0 or s >= 4970.0:
        var a = Y * 0.89 - X * side * 0.061
        var b = a + d - X * side * 0.005
        var col = GREEN if int(s / 3.0) % 2 else RED
        _quad(a, b, b - Y * 0.59, a - Y * 0.59, col)
        for t in [0.09, 0.18, 0.81, 0.9]:
            var p = a.lerp(b, t) - X * side * 0.015
            _quad(p, p + d * 0.035, p + d * 0.035 - Y * 0.59, p - Y * 0.59, CREAM)

func _rail(s: float, side: int, bridge: bool = false):
    var x = side * (road.width(s) + 0.43)
    _base(s, x)
    var d = axes.transposed() * (road.point(s + 5.0, side * (road.width(s + 5.0) + 0.43)) - origin)
    _box(Y * 0.233, Vector3(0.126, 1.3, 0.162), IRON)
    for p in [Y * 0.51, Y * 0.69]:
        _stick(p - X * (0.12 * side), p - X * (0.12 * side) + d, 0.13, 0.121, GALV)
    var u = Y * 0.605 - X * (0.086 * side)
    _stick(u, u + d, 0.029, 0.25, Color("#687375"))
    _box(Y * 0.82 - X * (0.03 * side), Vector3(0.11, 0.095, 0.178), CREAM if side < 0 else RED)
    if bridge:
        _box(Y * 0.57, Vector3(0.12, 1.25, 0.14), GREEN)
        _stick(Y * 1.18, Y * 1.18 + d, 0.17, 0.118, GREEN)
        _stick(-Y * 0.34, -Y * 0.34 + d, 0.43, 0.83, Color("#857d75"))
        _stick(-Y * 0.86, -Y * 0.86 + d, 0.28, 0.33, IRON)
        for i in 10:
            _box(d * i * 0.1 + Y * 0.59, Vector3(0.047, 1.12, 0.047), GREEN)
        if s == 990.0 or s == 1010.0:
            _box(Vector3(-side * 0.79, -6.35, 0.0), Vector3(1.31, 11.3, 1.73), Color("#716e66"))
            _box(Vector3(-side * 0.79, -1.05, 0.0), Vector3(1.91, 0.73, 2.18), Color("#88837b"))

func _wall(s: float, side: int):

    var x = side * (road.width(s) + 1.21)
    _base(s, x)
    var d = axes.transposed() * (road.point(s + 4.0, x) - origin)
    _stick(Y * 0.39, Y * 0.39 + d, 0.52, 1.84, Color("#69635b"))
    _stick(Y * 1.35, Y * 1.35 + d, 0.7, 0.17, Color("#b3a696"))
    for j in 5:
        var p = Y * (j * 0.319 - 0.31) - X * (0.26 * side)
        var k = 5 + j % 2
        for i in k:
            _stick(p + d * (i + 0.025) / k, p + d * (i + 0.975) / k, 0.047, 0.295, Color("#aea495").darkened(rng.randf_range(0.01, 0.29)))

func _marker(s: float, side: int):
    _base(s, side * (road.width(s) + 0.48))
    _box(Y * 0.31, Vector3(0.119, 1.31, 0.14), SIGN_WHITE)
    _box(Y * 0.71, Vector3(0.122, 0.31, 0.151), SIGN_INK)
    if side > 0:
        _box(Y * 0.71 + Z * 0.082, Vector3(0.057, 0.159, 0.018), SIGN_WHITE)
    else:
        for cy in [0.642, 0.778]: _disc(Y * cy + Z * 0.082, 0.038, SIGN_WHITE)

func _panel(s: float, kind: String, p: Vector3, w: float):
    if not panels: panels = preload("res://road_panels.gd").new()
    pending_panels.append(panels.mount(kind, Transform3D(axes, origin + axes * p), w, s))

func _arrow(s: float, turn: int):
    _base(s, road.width(s) + 0.94, -0.24)
    _box(Y * 0.73, Vector3(0.069, 2.31, 0.085), GALV)
    _panel(s, "right" if turn == 1 else "left", Y * 1.56 + Z * 0.076, 0.96)

# The warning text and plates below belong only to the teaching circuit.
func _disc(p: Vector3, radius: float, color: Color):
    for j in 16:
        var a = Basis(Z, TAU * j / 16.0).x
        var b = Basis(Z, TAU * (j + 1) / 16.0).x
        _tri(p, p + a * radius, p + b * radius, color)

func _plate(text: String, p: Vector3):
    var w = clampf(0.181 * text.length() + 0.27, 1.38, 2.73)
    var h = 0.57
    _box(p, Vector3(w, h, 0.068), SIGN_WHITE)
    _box(p + Z * 0.036, Vector3(w - 0.05, h - 0.05, 0.022), SIGN_INK)
    _box(p + Z * 0.047, Vector3(w - 0.114, h - 0.114, 0.022), SIGN_WHITE)
    if not letter_cache.has(text): _cache_text(text)
    _word(text, p + Z * 0.069, 0.309, w - 0.19, SIGN_INK)

func _warning(s: float, kind: String, title: String = "", subtitle: String = "", side: int = 1, distance: float = 0.87):
    _base(s, side * (road.width(s) + distance), -side * 0.162)
    var h = 1.93 + (0.23 if title else 0.0) + (0.42 if subtitle else 0.0)
    if side < 0 and title: h -= 0.24

    h += clampf(float(road.level(s)) - origin.y, -0.28, 1.74)
    _box(Y * (h * 0.5 - 0.18), Vector3(0.079, h + 0.84, 0.079), GALV)
    var p = Y * h + Z * 0.099

    var loop = []
    for index in 3:
        var normal = Basis(Z, TAU * index / 3.0).y
        for j in 6:
            loop.append(normal * 0.928 + normal.rotated(Z, lerpf(-PI / 3.0, PI / 3.0, j / 5.0)) * 0.096)
    for index in loop.size():
        var a = loop[index]
        var b = loop[(index + 1) % loop.size()]
        var back = p - Z * 0.041
        _tri(back, back + b, back + a, GALV)
        _quad(back + a, back + b, p + b, p + a, IRON)
        _quad(p + a, p + b, p + b * 0.953, p + a * 0.953, SIGN_WHITE)
        _quad(p + a * 0.953, p + b * 0.953, p + b * 0.741, p + a * 0.741, ROAD_RED)
        _tri(p, p + a * 0.741, p + b * 0.741, SIGN_WHITE)
    _pictogram(kind, p + Z * 0.011)
    if title: _plate(title, p - Y * 0.87)
    if subtitle: _plate(subtitle, p - Y * 1.468)

func _ink(p, a: Vector2, b: Vector2, width: float):
    var d = Vector3(a.y - b.y, b.x - a.x, 0).normalized() * (width * 0.5)
    var v = p + X * a.x + Y * a.y
    var w = p + X * b.x + Y * b.y
    _quad(v - d, w - d, w + d, v + d, SIGN_INK)

func _pictogram(kind, p):
    if kind.begins_with("bend"):
        var turn = 1 if kind == "bendR" else -1
        var prev = Vector2(-0.099 * turn, -0.3)
        for j in 9:
            var angle = PI * 0.5 * j / 8.0
            var next = Vector2((0.096 - 0.195 * cos(angle)) * turn, -0.084 + 0.232 * sin(angle))
            _ink(p, prev, next, 0.111)
            _disc(p + X * next.x + Y * next.y, 0.0555, SIGN_INK)
            prev = next
        _tri(p + X * 0.077 * turn + Y * 0.29, p + X * 0.275 * turn + Y * 0.148, p + X * 0.077 * turn, SIGN_INK)
    elif kind.ends_with("%") or kind.ends_with("%down"):
        var side = -1.0 if kind.ends_with("%down") else 1.0
        var label = kind.trim_suffix("down")
        _tri(p + X * 0.5 * side - Y * 0.314, p - X * 0.5 * side - Y * 0.314, p + X * 0.31 * side + Y * 0.044, SIGN_INK)
        if not letter_cache.has(label): _cache_text(label)
        var old = axes
        axes = axes * Basis(Z, side * 0.41)
        _word(label, Basis(Z, -side * 0.41) * (p + Y * 0.067), 0.193, 0.464, SIGN_INK)
        axes = old
    elif kind == "uneven":
        for side in [-1, 1]:
            var m = p + X * side * 0.226 - Y * 0.244
            for i in 12:
                var a = PI * i / 12.0
                var b = PI * (i + 1) / 12.0
                _tri(m, m + X * 0.228 * cos(a) + Y * 0.225 * sin(a), m + X * 0.228 * cos(b) + Y * 0.225 * sin(b), SIGN_INK)
        _ink(p, Vector2(-0.49, -0.266), Vector2(0.49, -0.266), 0.061)
    elif kind == "snow":
        for k in 6:
            var a = Vector2.UP.rotated(k * PI / 3.0)
            _ink(p, Vector2.ZERO, a * 0.323, 0.048)
            for t in [-1, 1]:
                _ink(p, a * 0.159, a * 0.275 + a.orthogonal() * 0.104 * t, 0.039)
    elif kind == "rocks":
        _quad(p - X * 0.466 - Y * 0.294, p - X * 0.202 + Y * 0.189, p - X * 0.105 - Y * 0.097, p - X * 0.015 - Y * 0.294, SIGN_INK)
        for v in [Vector3(-0.074, 0.248, 0.075), Vector3(0.053, 0.13, 0.053), Vector3(0.06, -0.063, 0.089), Vector3(0.191, -0.176, 0.067), Vector3(0.307, -0.246, 0.039)]:
            _disc(p + X * v.x + Y * v.y, v.z, SIGN_INK)
        _ink(p, Vector2(-0.49, -0.286), Vector2(0.49, -0.286), 0.045)
    elif kind == "gravel":
        _ink(p, Vector2(-0.47, -0.285), Vector2(0.47, -0.285), 0.042)
        _disc(p + X * 0.137 - Y * 0.143, 0.104, SIGN_INK)
        _ink(p, Vector2(-0.054, 0.001), Vector2(0.269, 0.001), 0.082)
        _ink(p, Vector2(0.03, 0.002), Vector2(0.133, 0.161), 0.071)
        _ink(p, Vector2(0.13, 0.145), Vector2(0.192, 0.145), 0.066)
        for i in 4:
            _disc(p + Vector3(-0.082 - i * 0.087, -0.16 + 0.091 * sin(0.93 * i), 0.0), 0.034, SIGN_INK)
            _disc(p + Vector3(-0.062 - i * 0.054, -0.095 + 0.102 * i, 0.0), 0.024, SIGN_INK)
    elif kind == "narrow":
        for t in [-1, 1]:
            var top = 0.122 * t
            var base = (0.266 if t > 0 else 0.122) * t
            _ink(p, Vector2(base, -0.286), Vector2(base, -0.094), 0.079)
            _ink(p, Vector2(base, -0.112), Vector2(top, 0.102), 0.079)
            _ink(p, Vector2(top, 0.091), Vector2(top, 0.244), 0.079)
    else:
        _quad(p - X * 0.044 - Y * 0.11, p + X * 0.044 - Y * 0.11, p + X * 0.079 + Y * 0.326, p - X * 0.079 + Y * 0.326, SIGN_INK)
        _disc(p + Y * 0.326, 0.079, SIGN_INK)
        _disc(p - Y * 0.239, 0.071, SIGN_INK)

func _road_sign(s: float, kind: String, lookback: float = 27.0):
    var water := kind.ends_with(" m")
    var speed := kind.is_valid_int()
    var width := 1.70 if water else (1.22 if speed or kind == "park" else 1.79)
    _base(s, road.width(s) + 0.99)
    # Turn each face towards the approach instead of aligning it with a
    # tangent which may face away from the driver in the tightest corner.
    var ahead: Vector3 = road.point(s - lookback, 0.45)
    var normal := Vector3(ahead.x - origin.x, 0.0, ahead.z - origin.z).normalized()
    axes = Basis.looking_at(-normal, Y)
    var target: float = road.level(s) + (2.23 if s < 3000.0 else 2.09)
    if water: target -= 0.34
    var h: float = maxf(1.4, target - origin.y)
    _box(Y * (h * 0.5 - 0.48), Vector3(0.078, h + 1.25, 0.077), GALV)
    _panel(s, kind, Y * h + Z * 0.09, width)

func _depth_post(s: int, side: int):
    _base(s, side * (road.width(s) + 0.205))
    var top: float = road.waterline(s) + 1.323 - origin.y
    _box(Y * (top - 0.33) * 0.5, Vector3(0.142, top + 0.33, 0.138), CREAM)
    for k in 7:
        _box(Y * (top - 0.092 - 0.2 * k), Vector3(0.148, 0.102, 0.145), RED)
    _box(Y * (top + 0.035), Vector3(0.17, 0.103, 0.17), INK)
    _box(Y * (top + 0.121), Vector3(0.124, 0.084, 0.124), GOLD)

func _detour(s: float, open_side: int):
    # Keep the post outside the driveable strip, even when the clear line
    # runs along the right edge. The arrow points to the way around the rock.
    _base(s, road.width(s) + 0.72)
    var from: Vector3 = road.point(s - 14.0)
    axes = Basis.looking_at(Vector3(origin.x-from.x, 0.0, origin.z-from.z),Y)
    var h := maxf(1.63, road.level(s) + 1.7 - origin.y)
    _box(Y * (h * .5 - .24), Vector3(0.077,h+.85,0.077), GALV)
    _panel(s, "right" if open_side == 1 else "left", Y*h + Z*.078, 1.03)

func _fall_rock(batch: Dictionary, b: Vector4, kind: int, d: float, t: float, size: Vector3, rot: float):
    var p: Vector3 = road.point(b.x + t, -b.y * (b.z + d))
    var orientation: Basis = road.frame(b.x + t) * Basis(Y, rot)
    p += orientation.y * size.y * 0.355
    var shade = rng.randf_range(0.69, 0.97)
    if not batch.has(kind): batch[kind] = []
    batch[kind].append([Transform3D(orientation * Basis.from_scale(size), p), Color(shade * 0.97, shade, shade)])

func _fall(root: Node3D, b: Vector4):
    var batch = {}
    if b.w == Hazards.ROCK:
        _fall_rock(batch, b, Scenery.CLIFF, 0.93, -0.22, Vector3(1.84, 1.51, 2.26), 0.025)
        _fall_rock(batch, b, Scenery.CLIFF, 2.52, 0.13, Vector3(2.58, 2.74, 2.97), b.y * 1.14)
        _fall_rock(batch, b, Scenery.CLIFF, 4.14, 0.3, Vector3(2.1, 1.83, 2.39), 0.45)
        for i in 12:
            var w = rng.randf_range(0.32, 1.13)
            _fall_rock(batch, b, Scenery.TALUS, rng.randf_range(w * 0.67, 4.1), rng.randf_range(0.69, 1.3) * (-1.0 if i % 2 else 1.0), Vector3(w, w * 0.68, w * 0.78), rng.randf_range(0.0, TAU))
    elif b.w == Hazards.TREE:
        if not scans.is_empty():
            _fall_rock(batch, b, Scenery.TALUS, 1.37, 0.17, Vector3(1.52, 0.79, 1.38), 0.54)
            _fall_rock(batch, b, Scenery.TALUS, 3.68, -0.18, Vector3(1.37, 0.84, 1.4), 2.8)
        _fallen_fir(root, b)
    _place_rocks(root, batch, "Rockfall%d_" % int(b.x))
    _detour(b.x - Hazards.HALF_DEPTH - 0.22, int(b.y))

func _place_rocks(root: Node3D, batch: Dictionary, label: String):
    for k in batch:
        var mm = MultiMesh.new()
        mm.transform_format = MultiMesh.TRANSFORM_3D
        mm.use_colors = true
        mm.mesh = scans[k]
        mm.instance_count = batch[k].size()
        for i in mm.instance_count:
            mm.set_instance_transform(i, batch[k][i][0])
            mm.set_instance_color(i, batch[k][i][1])
        var node = MultiMeshInstance3D.new()
        node.name = label + str(k)
        node.multimesh = mm
        if label.begins_with("Crawl_"):
            node.visibility_range_end = 96.
            node.visibility_range_end_margin = 9.
            node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        root.add_child(node)

func _axle_rocks(root: Node3D):
    # Use the two original scans at the exact stations sampled by the tyres.
    # Loading at race setup keeps the first frame of the gorge fully populated.
    var library = Scenery.ROCKS.new()
    library.collection("slate")
    library.collection("lichen")
    library.collection("chip")
    scans.resize(Scenery.SLAB + 4)
    for i in 3: scans[Scenery.SLAB+1+i] = library.meshes.chip43[i+1]
    scans[Scenery.CLIFF] = library.meshes.lichen1500[4]
    scans[Scenery.TALUS] = library.meshes.slate350[3]
    scans[Scenery.SLAB] = library.meshes.slate350[4]
    library.free()
    var batch := {}
    var scatter := RandomNumberGenerator.new()
    scatter.seed = 1234550
    for rock: Vector4 in road.boulders(4400.0, 4836.0, false):
        var s := rock.x
        var x := rock.y
        var site: Vector2 = road.flat(s, x)
        var top := Vector3(site.x, road.height(s, x, false) + rock.w, site.y)
        var ds: float = (road.height(s + 0.4, x, false) - road.height(s - 0.4, x, false)) / 0.8
        var dx: float = (road.height(s, x + 0.4, false) - road.height(s, x - 0.4, false)) / 0.8
        var slope := Basis(Y, -road.heading(s)) * Basis(X, atan(ds)) * Basis(Z, atan(dx))
        var kind := Scenery.TALUS if scatter.randf() < 0.47 else Scenery.SLAB
        var size := Vector3(rock.z, rock.w + 0.105, rock.z * 1.1)
        if rock.w > 0.64:
            # Sink immovable blocks into the shelf and use the full cliff scan.
            slope = road.frame(s)
            kind = Scenery.CLIFF
            size.y = rock.w + 0.31
        var turn := scatter.randf_range(-0.96, 0.96) + PI * scatter.randi_range(0, 1)
        var basis := slope * Basis(Y, turn) * Basis.from_scale(size)
        var shade := scatter.randf_range(0.68, 1.0)
        var pose := Transform3D(basis, top - Y * slope.y.y * size.y * 0.5)
        if not batch.has(kind): batch[kind] = []
        batch[kind].append([pose, Color(0.94 * shade, 0.96 * shade, shade)])
    _place_rocks(root, batch, "AxleStones")
    _scree(root, scatter)

func _scree(root: Node3D, rng_local: RandomNumberGenerator):
    # Batch the low-poly scans by short sections so the entire slope never
    # needs to be drawn at once. Keep their crowns on the tyre contact map.
    var patches := {}
    for i in range(road.scree_begin,road.entries.size()):
        var rock: Vector4 = road.entries[i]
        var sector := floori((rock.x-road.CRAWL_START) / 25.)
        if not patches.has(sector): patches[sector] = {}
        var batch: Dictionary = patches[sector]
        var site: Vector2 = road.flat(rock.x, rock.y)
        var top := Vector3(site.x,road.height(rock.x,rock.y,false)+rock.w,site.y)
        var slope: Basis = road.frame(rock.x)
        var size := Vector3(rock.z,rock.w*1.66,rock.z*1.12)
        var kind := Scenery.SLAB+1+rng_local.randi_range(0,2)
        var turn := rng_local.randf_range(-PI,PI)
        var basis := slope * Basis(Y,turn) * Basis.from_scale(size)
        var tint := rng_local.randf_range(.59,.95)
        var pose := Transform3D(basis,top-Y*(slope.y.y*size.y*.48))
        if not batch.has(kind): batch[kind] = []
        batch[kind].append([pose,Color(tint*.91,tint*.96,tint)])
    for sector in patches: _place_rocks(root,patches[sector],"Crawl_%d_" % sector)

func _fallen_fir(root: Node3D, b: Vector4):

    _base(b.x)
    var trunk = Scenery.FOREST.new()
    trunk.begin(Scenery.FOREST.BARK, 0.0)
    var a = Vector3(-b.y * (b.z + 0.14), 1.01, 0.59)
    var d = Vector3(-b.y * (b.z + 5.87), 0.44, -0.77)
    var axis = (d - a).normalized()
    var side = axis.cross(Y).normalized()
    var up = side.cross(axis)
    var tip = 0.46
    var knots = []
    for j in 17:
        knots.append((up * cos(TAU * j / 17.0) + side * sin(TAU * j / 17.0)) * rng.randf_range(0.933, 1.06))
    for j in 17:
        var v: Vector3 = knots[j]
        var w: Vector3 = knots[(j + 1) % 17]
        var u = j / 17.0
        var z = (j + 1) / 17.0
        for k in 7:
            var t = k / 7.0
            var next = (k + 1) / 7.0
            var p = a.lerp(d, t) + Y * 0.094 * sin(PI * t)
            var q = a.lerp(d, next) + Y * 0.094 * sin(PI * next)
            var r = tip - 0.205 * t
            var r2 = tip - 0.205 * next
            for vtx in [[p + v * r, v, u, t], [p + w * r, w, z, t], [q + w * r2, w, z, next], [p + v * r, v, u, t], [q + w * r2, w, z, next], [q + v * r2, v, u, next]]:
                trunk.v(origin + axes * vtx[0], axes * vtx[1], vtx[2], vtx[3] * 2.89, Color.WHITE)
        var n = a - axis * 0.01
        for i in 7:
            var t = tip * i / 7.0
            var end = tip * (i + 1) / 7.0
            var col = BEAMS if i == 6 else Color("#deb074").darkened(0.135 if i % 2 else 0.02)
            if i == 0: _tri(n, n + v * end, n + w * end, col)
            else: _quad(n + v * t, n + v * end, n + w * end, n + w * t, col)
    var bark = MeshInstance3D.new()
    bark.name = "Fallen fir"
    bark.mesh = trunk.st.commit()
    root.add_child(bark)
    trunk.rng.seed = int(b.x)
    trunk.begin(Scenery.FOREST.LEAVES, 0.57, Color(0.8, 0.82, 0.75))
    _stick(a + Vector3(-b.y * 0.44, -0.59, -1.11), a + Vector3(-b.y * 4.05, 0.82, 0.31), 0.198, 0.2, BEAMS)
    for i in 24:
        var t = rng.randf_range(0.15, 1.0)
        var from = a.lerp(d, t)
        var out = side * rng.randf_range(-1.0, 1.0) + up * rng.randf_range(0.02, 1.0) + axis * 0.72
        var to = from + out * rng.randf_range(0.64, 1.2)
        _stick(from, to, 0.069, 0.078, BEAMS)
        if i % 3 == 0: continue
        var normal = axes * (up * 0.97 + out * 0.38).normalized()
        var wide = axes * out.cross(Y).normalized() * 0.33
        var point = origin + axes * (to + out * 0.35)
        var base = origin + axes * from.lerp(to, 0.31)
        trunk.blade(base, point, wide, normal, Rect2(0, 0, 1, 1), 0.43, 0.93)
        trunk.blade(base, point, wide.rotated(axes * out.normalized(), 1.15), normal, Rect2(0, 0, 1, 1), 0.42, 0.88)
    var leaves = MeshInstance3D.new()
    leaves.mesh = trunk.st.commit()
    leaves.name = "Broken boughs"
    root.add_child(leaves)
    trunk.free()

func _visitor_centre():
    _base(5029.1, -10.05, 0.29)
    origin.y = road.level(5029.1) - 0.07
    var d = 3.59
    var w = 5.24
    var h = 4.15
    var f = d + 0.08
    var snow = Color("#ecf2fc")
    var slate = Color("#354452")
    var pane = Color("#38566c")
    var amber = Color("#ffc369")
    var cold = Color("#77808b")

    _box(Y * 0.103, Vector3(w * 2.0 + 0.36, 0.85, d * 2.0 + 0.32), cold)
    _box(Y * (h * 0.5), Vector3(w * 2.0, h, d * 2.0), BEAMS)
    for k in 20:
        var y0 = h * (k + 0.5) / 20.0
        var grain = TIMBER.darkened(rng.randf_range(0.02, 0.29))
        _box(Y * y0 + Z * (d + 0.02), Vector3(w * 2.0, 0.188, 0.089), grain)
        for side in [-1.0, 1.0]:
            _box(Y * y0 + X * side * (w + 0.016), Vector3(0.087, 0.188, d * 2.0 + 0.25 * (k % 2)), grain)

    var top = h + w * 0.52
    var eave = w + 0.91
    for sign_z in [-1.0, 1.0]:
        _tri(Vector3(-w * sign_z, h, sign_z * d), Vector3(w * sign_z, h, sign_z * d), Vector3(0, top, d * sign_z), BEAMS)
        for i in range(-13, 14):
            var length = (w - 0.387 * abs(i)) * 0.52
            var p = Y * (h + 0.5 * length) + X * i * 0.387 + Z * sign_z * (d + 0.02)
            _box(p, Vector3(0.364, length, 0.067), TIMBER.darkened(rng.randf_range(0.05, 0.29)))
    for side in [-1.0, 1.0]:
        var rot = Basis(Z, -side * 0.47952)
        var p = Vector3(side * eave * 0.5, top - 0.26 * eave, 0)
        _box(p, Vector3(eave * 1.136, 0.244, 2.0 * d + 2.37), slate, rot)
        _box(p + Y * 0.274, Vector3(eave * 1.136, 0.344, 2.0 * d + 2.41), snow, rot)
        var rafter = Vector3(eave * side, h - 0.48, d + 1.187)
        _stick(Vector3(0, top, d + 1.187), rafter, 0.241, 0.335, TIMBER)
        _stick(Vector3(0, top - 0.255, d + 0.21), Vector3(side * (w - 0.12), h - 0.24, d + 0.21), 0.213, 0.178, TIMBER)
        for i in 9:
            var row = X * side * eave + Y * (h - 0.541) + Z * (i - 4) * 1.051
            _box(row, Vector3(0.231, 0.251, 0.16), BEAMS, rot)
        _box(X * side * eave + Y * (h - 0.57), Vector3(0.148, 0.165, d * 2.0 + 2.29), slate)
        for x0 in [1.146, 4.97]:
            var col = Vector3(side * x0, 2.16, f + 0.77)
            _box(col, Vector3(0.276, 4.287, 0.3), TIMBER)
            _box(col - Y * 1.736, Vector3(0.48, 0.88, 0.487), cold)
            _stick(col + Y * 1.03, col + Y * 1.79 - X * side * 0.77, 0.179, 0.169, TIMBER)

        var window = Vector3(3.016 * side, 1.865, f)
        _box(window, Vector3(3.32, 2.18, 0.121), BEAMS)
        _box(window + Z * 0.083, Vector3(3.12, 1.98, 0.051), pane)
        for j in range(3):
            _box(window + Z * 0.11 + X * (j - 1) * 0.786, Vector3(0.067, 1.99, 0.074), CREAM)
        _box(window + Z * 0.117 + Y * 0.376, Vector3(3.11, 0.075, 0.071), CREAM)
        _box(window + Z * 0.134 - Y * 1.131, Vector3(3.44, 0.166, 0.385), snow)
        _box(window + X * (1.87 * side), Vector3(0.335, 2.13, 0.086), GREEN)
        _box(window + Y * 1.34 + Z * 0.21, Vector3(3.64, 0.234, 0.703), BEAMS)
        _box(window + Y * 1.51 + Z * 0.31, Vector3(3.85, 0.159, 0.77), snow)
        var wall = axes
        axes = axes.rotated(Y, side * PI * 0.5)
        for px in [-1.66, 1.68]: _window(px, 1.92, w + 0.043, GREEN)
        axes = wall
        var lamp = X * side * 1.16 + Y * 2.675 + Z * (f + 1.0)
        _box(lamp, Vector3(0.157, 0.335, 0.161), amber)
        for c in [-1.0, 1.0]: _box(lamp + Y * c * 0.191, Vector3(0.223, 0.084, 0.234), IRON)
    _box(Vector3(0, 2.04, f), Vector3(1.945, 3.176, 0.122), GREEN)
    for side in [-1.0, 1.0]:
        var door = Vector3(side * 0.437, 2.122, f + 0.074)
        _box(door, Vector3(0.756, 2.365, 0.077), pane)
        _box(door - X * 0.281 * side + Z * 0.128, Vector3(0.053, 0.71, 0.085), amber)
    for step in 3:
        _box(Vector3(0, 0.08 + 0.169 * step, f + 1.678 - step * 0.48), Vector3(3.56 - step * 0.14, 0.184, 0.53), cold)
    _box(Vector3(0, 0.302, f + 0.145), Vector3(6.89, 0.435, 0.58), cold)
    _box(Vector3(0, h - 0.33, f + 0.815), Vector3(10.52, 0.267, 0.281), BEAMS)
    var sign = Vector3(0, h + 0.09, f + 1.067)
    _box(sign, Vector3(6.57, 1.574, 0.186), TIMBER)
    _box(sign + Z * 0.102, Vector3(6.422, 1.44, 0.051), INK)
    _word("ALPINE CAMP", sign + Z * 0.146 + Y * 0.206, 0.543, 5.64, CREAM)
    _word("V I S I T O R   C E N T R E", sign + Z * 0.147 - Y * 0.349, 0.254, 5.45, CREAM)
    _box(Vector3(-2.59, 5.996, -1.079), Vector3(0.937, 2.502, 0.989), cold)
    _box(Vector3(-2.59, 7.259, -1.079), Vector3(1.08, 0.148, 1.123), snow)

func _parked_syncro(root: Node3D):
    var van: Node3D = STOCK.instantiate()
    van.name = "VisitorSyncro"
    _base(Hazards.PARKED_S, Hazards.PARKED_X, PI - Hazards.PARKED_TURN)
    van.transform = Transform3D(axes, origin + Y * 0.009)
    var body: MeshInstance3D = van.get_node("Body")
    for i in body.mesh.get_surface_count():
        var base = body.mesh.surface_get_material(i)
        if base and base.resource_name in ["body_shell", "body_roof"]:
            var coat = base.duplicate()
            coat.albedo_color = Color("#0e3266") if base.resource_name == "body_shell" else Color("#d3d9dd")
            coat.metallic = 0.27
            coat.roughness = 0.291
            body.set_surface_override_material(i, coat)
    for i in 4:
        var hub: Node3D = van.get_node(["FL", "FR", "RL", "RR"][i])
        hub.position = Vector3(0.785 * (-1.0 if i % 2 == 0 else 1.0), 0.3592, 1.26 * (-1.0 if i < 2 else 1.0))
        hub.rotation.y = PI if i % 2 else 0.0
    root.add_child(van)



func _hairpin_syncro(root: Node3D):
    var van: Node3D = load("res://van/Green.scn").instantiate()
    van.name = "HairpinJagdwagen"
    # The pullout and its shelter are a flat, baked mesh in sector 374.
    # Face the approaching driver. Keep all four tyres on the pullout.
    van.position = Vector3(26.16, -31.158, -1709.82)
    van.rotation.y = PI + 0.095
    var shadow = preload("res://coachwork.gd").new(null)
    for part in van.get_children():
        shadow.shadow_proxy(part, preload("res://event/body.res") if part.name == "Body" else preload("res://event/wheel.res"))
        part.visibility_range_end = 174.0
        part.get_node("Silhouette").visibility_range_end = 88.0
    root.add_child(van)

func _bay_point(u: float, v: float, offset: float = 0.0) -> Vector3:
    var q = Hazards.bay_pos(u, v)
    return road.point(q.x, q.y) + Y * offset

func _parapet(a: Vector3, b: Vector3, mark: bool):

    var mid = (a + b) * 0.5
    var y: float = road.level(4634.0) + 0.76
    a.y = clampf(a.y + 0.76, y - 0.18, y + 0.06)
    b.y = clampf(b.y + 0.76, y - 0.18, y + 0.06)
    var d = (b - a).normalized()
    for point in [a, b]:
        _box(point - Y * 0.507, Vector3(0.158, 1.26, 0.158), BEAMS)
        _box(point + Y * 0.098, Vector3(0.185, 0.055, 0.185), IRON)
        if mark:
            _box(point + Y * 0.19, Vector3(0.135, 0.15, 0.128), CREAM)
            _box(point + Y * 0.282, Vector3(0.139, 0.073, 0.131), ROAD_RED)
    _stick(a - d * 0.065, b + d * 0.065, 0.174, 0.148, TIMBER)
    _stick(a - Y * 0.317, b - Y * 0.317, 0.117, 0.088, BEAMS)
    _stick(a - Y * 0.746, b - Y * 0.746, 0.237, 0.335, Color("#7d7b72"))

func _view_bay(root: Node3D):
    origin = Vector3.ZERO
    axes = Basis.IDENTITY


    var stop = Hazards.BAY_LENGTH + 0.077
    var w = Hazards.BAY_HALF_WIDTH + 0.077
    for side in [-1.0, 1.0]:
        var last = -2.32 if side > 0 else 2.96
        var a = _bay_point(last, side * (Hazards.bay_width(last) + 0.077))
        for t in [0.0, 1.5, 3.0, 4.61, 6.45, stop]:
            if t <= last + 0.1: continue
            var b = _bay_point(t, side * (Hazards.bay_width(t) + 0.077))
            _parapet(a, b, t == stop)
            a = b
            last = t

        for i in 5:
            var u = 2.8 + i * 1.07
            _stick(_bay_point(u, side * 1.441, 0.029), _bay_point(u + 0.817, side * 1.441, 0.029), 0.092, 0.039, CREAM)
        for i in range(5):
            var n = 8.13
            var v = 0.21 + i * 0.234
            _stick(_bay_point(n, side * v, 0.068), _bay_point(n, side * (v + 0.23), 0.068), 0.185, 0.132, CREAM if i % 2 == 0 else IRON)
    _parapet(_bay_point(stop, -w), _bay_point(stop, w), true)

    _base(Hazards.BAY_START + 5.0, 5.0, -Hazards.BAY_ANGLE)
    origin = _bay_point(7.55, -2.07)
    var brass = Color("#bf8642")
    _box(Y * 0.54, Vector3(0.224, 1.54, 0.22), IRON)
    _box(Y * 0.19, Vector3(0.54, 0.541, 0.54), Color("#8b877d"))
    _box(Y * 1.31, Vector3(0.276, 0.15, 0.28), brass)
    for side in [-1.0, 1.0]:
        var p = Y * 1.419 + X * 0.186 * side
        _box(p, Vector3(0.065, 0.31, 0.096), IRON)
        _box(p + Y * 0.092, Vector3(0.112, 0.105, 0.111), brass)
    var tilt = Basis(Y, -0.46) * Basis(X, 0.117)
    var centre = Y * 1.543
    for i in range(-1, 2):
        var p = centre + tilt.z * i * 0.219
        _box(p, Vector3(0.305 - i * 0.056, 0.255 - i * 0.052, 0.218), IRON if i else brass, tilt)
    _box(centre - tilt.z * 0.335, Vector3(0.313, 0.266, 0.036), GLASS, tilt)
    _box(centre + tilt.z * 0.343, Vector3(0.102, 0.094, 0.126), brass, tilt)

func _belfry(s: float):
    _base(s, -11.7, 0.39)
    _box(Y * 5.59, Vector3(4.8, 13.6, 4.8), CREAM)
    _box(Y * 9.0, Vector3(5.06, 0.32, 5.06), Color("#a39884"))
    _box(Y * 12.46, Vector3(5.34, 0.43, 5.34), BEAMS)
    _box(Y * 4.7 - Z * 7.35, Vector3(6.86, 11.4, 10.03), CREAM)
    for side in [-1, 1]:
        _box(Y * 11.41 - Z * 7.35 + X * side * 1.97, Vector3(4.55, 0.36, 10.43), Color("#605857"), Basis(Z, -0.5 * side))
        for i in 4:
            _box(Vector3(3.43 * side, 6.85, -4.0 - i * 2.23), Vector3(0.143, 4.89, 1.32), BEAMS)
            _box(Vector3(3.47 * side, 6.85, -4.0 - i * 2.23), Vector3(0.18, 4.68, 1.14), GLASS)
    for n in 4:
        axes = axes.rotated(Y, PI * 0.5)
        _tri(Vector3(-2.85, 12.65, 2.85), Vector3(2.85, 12.65, 2.85), Y * 22.49, Color("#3b655c"))
        _stick(Vector3(2.85, 12.65, 2.85), Y * 22.5, 0.081, 0.09, Color("#658471"))
        _box(Y * 10.82 + Z * 2.406, Vector3(1.62, 2.12, 0.08), IRON)
        for j in 9: _box(Y * (9.9 + j * 0.23) + Z * 2.452, Vector3(1.61, 0.131, 0.168), TIMBER)
        var dial = Y * 6.43 + Z * 2.417
        for j in 24:
            var a = Basis(Z, PI * j / 12.0)
            var b = Basis(Z, PI * (j + 1) / 12.0)
            _tri(dial, dial + a.x * 1.73, dial + b.x * 1.73, INK)
            if j % 2 == 0: _box(dial + a.y * 1.41 + Z * 0.025, Vector3(0.082, 0.35, 0.04), GOLD, a)
        _stick(dial + Z * 0.041, dial + Vector3(0.63, 1.11, 0.041), 0.104, 0.116, CREAM)
        _stick(dial + Z * 0.041, dial + Vector3(-0.62, 0.433, 0.041), 0.134, 0.12, CREAM)
    _box(Y * 22.68, Vector3(0.44, 0.49, 0.44), GOLD)
    _box(Y * 23.43, Vector3(0.147, 1.49, 0.153), IRON)
    _box(Y * 23.69, Vector3(0.98, 0.139, 0.139), IRON)

func _stake_clear(s: int) -> bool:

    if s >= 4400 and s <= 4920: return false
    if absi(s - 3370) <= 12 or absi(s - 3810) <= 13 or absi(s - 3900) <= 14 or absi(s - 4400) <= 19: return false
    for ds in range(-1, 6):
        if SIGNS.has(s + ds): return false
    for hazard in Hazards.ALL:
        var t = hazard.x - Hazards.warning_distance(hazard) - s
        if t >= -8.0 and t <= 5.0: return false
    return true

func build(root: Node3D, track, start: float, end: float):
    road = track
    rng.seed = 7452 + int(start) * 97
    for s in range(ceili(start), ceili(end)):
        if LIMITS.has(s): _road_sign(s, str(LIMITS[s]))
        if s >= -4 and s < 266:
            if s % 16 == 4 and (s < 92 or s > 131) and s < 245: _house(s, -1, s / 16)
            if s % 16 == 12 and s != 76 and s < 240: _house(s, 1, s / 16 + 1)
            if s == 116: _belfry(s)
            if s % 3 == 0 and (s < 51 or s % 51 < 25):
                for side in [-1, 1]: _fence(s, side)
        if s in [7, 19, 31, 111, 167, 214, 242, 4984, 4996]:
            for side in [-1, 1]: _street_lamp(s, side, s < 40 or s > 4820)
        if s >= 300 and s < 1700:
            var bridge = (s >= 970 and s < 1030)
            if s % 5 == 0:
                if bridge: _rail(s, -1, true)
                if bridge or s % 320 < 210: _rail(s, 1, bridge)
            if s % 24 == 0 and not bridge:
                _marker(s, -1)
                if s % 320 > 219: _marker(s, 1)
        if s >= 1700 and s < 2950:
            var k = clampi(roundi((s - 1825.0) / 190.0), 0, 5)
            var dir = 1 if k % 2 == 0 else -1
            var pos = s - 1800 - 190 * k
            var sweep = 30 if k == 2 else 50
            if pos >= -30 and pos < sweep + 25 and pos % 5 == 0: _rail(s, -dir)
            if pos >= -7 and pos <= sweep and pos % 8 == 0: _arrow(s, dir)
            if pos == -34: _road_sign(s, "bendR" if dir == 1 else "bendL")
            if GRADES.has(s): _road_sign(s, str(GRADES[s]) + "%", 15.0)
            if pos >= -38 and pos < sweep + 23 and pos % 4 == 0: _wall(s, dir)
            if (pos < -42 or pos > sweep + 28) and s % 17 == 0:
                for side in [-1, 1]: _marker(s, side)
        if s >= 2980 and s < 4940:
            if s in [3216, 3222, 3228, 3234, 4271, 4277, 4283, 4289]:
                for side in [-1, 1]: _depth_post(s, side)
            if _stake_clear(s) and (s % 83 == 0 or (s > 3900 and s % 32 == 0)) and minf(absf(s - road.FLOOD), absf(s - road.FORD)) > 15.0:
                for side in [-1, 1]:
                    _base(s, side * (road.width(s) + 0.4))
                    _box(Y * 0.435, Vector3(0.075, 1.73, 0.075), TIMBER)
                    _box(Y * 1.16, Vector3(0.106, 0.249, 0.11), RED)
                    _box(Y * 0.98, Vector3(0.102, 0.114, 0.108), CREAM)
        if s > 4978 and s <= 5028 and s % 3 == 0:
            for side in [-1, 1]:
                if side > 0 or s < 5007.0: _fence(s, side)
        if SIGNS.has(s): _road_sign(s, SIGNS[s])
        match s:
            13: _gantry(s, "START")
            4625: _view_bay(root)
            5006: _gantry(s, "FINISH")
            5014: _road_sign(s, "park")
            5022: _parked_syncro(root)
            5029: _visitor_centre()
    for b in Hazards.ALL:
        var warning = b.x - Hazards.warning_distance(b)
        if warning >= start and warning < end:
            var kind = ["rocks", "narrowL", "narrow", "narrow", "rocks", "uneven"][int(b.w)]
            _road_sign(warning, kind)
        if b.x >= start and b.x < end:
            if b.w < Hazards.COLLAPSE:
                _fall(root, b)
            elif b.w == Hazards.COLLAPSE:
                _detour(b.x - 8.5, -1)
            elif b.w == Hazards.GULLY:
                _detour(b.x - 8.3, -1)
    for group in Hazards.BLOCK_GROUPS:
        var block: Vector4 = group[0]
        var s := block.x - 2.1
        if s >= start and s < end: _detour(s, 1 if block.y < 0.0 else -1)
    _emit(root)

func village_signs(root: Node3D, track):
    road = track
    rng.seed = 7452
    # Keep only the race gates on the actual timing lines.
    var village_exit := Node3D.new()
    village_exit.name = "VillageExit"
    root.add_child(village_exit)
    _gantry(300,GATES[300])
    _emit(village_exit)
    for s in GATES:
        if s!=300: _gantry(s, GATES[s])
    for s in LIMITS: _road_sign(s, str(LIMITS[s]))
    for i in 6:
        _road_sign(1766 + 190 * i, "bendR" if i % 2 == 0 else "bendL")
    for s in GRADES:
        _road_sign(s, str(GRADES[s]) + "%", 18.0)
    _road_sign(2950, SIGNS[2950])
    _emit(root)
    _hairpin_syncro(root)
    _axle_rocks(root)
    build(root, track, 3000.0, 4920.0)

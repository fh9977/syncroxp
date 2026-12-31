extends Node3D
var tree_positions = []


var rng := RandomNumberGenerator.new()
var st: SurfaceTool
const BARK = preload("res://flora/bark.jpg")
const LEAVES = preload("res://flora/bough.webp")
const LOW = preload("res://flora/alpine.webp")
const TREE = [preload("res://flora/spruce0.webp"), preload("res://flora/spruce1.webp")]

static var spruce_bark: Texture2D
static func bark_map() -> Texture2D:
    if spruce_bark != null: return spruce_bark
    var bitmap := Image.new()
    if bitmap.load_png_from_buffer(FileAccess.get_file_as_bytes("res://valley/bark.bin")) != OK:
        push_error("Could not read the spruce bark map.")
        return BARK
    bitmap.convert(Image.FORMAT_RGBA8)
    bitmap.resize(1024, 1024, Image.INTERPOLATE_LANCZOS)
    bitmap.generate_mipmaps()
    spruce_bark = ImageTexture.create_from_image(bitmap)
    return spruce_bark

func pick(a: float, b: float) -> float:
    return rng.randf_range(a, b)

func begin(tex, clip: float, shade: Color = Color.WHITE):
    var m = StandardMaterial3D.new()
    m.albedo_color = shade
    m.albedo_texture = tex
    m.roughness = 0.94
    m.metallic_specular = 0.12
    m.vertex_color_use_as_albedo = true
    m.cull_mode = BaseMaterial3D.CULL_DISABLED
    if clip > 0:
        m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
        m.alpha_scissor_threshold = clip
        m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
        m.alpha_antialiasing_edge = minf(0.31, clip - 0.1)
    st = SurfaceTool.new()
    st.begin(Mesh.PRIMITIVE_TRIANGLES)
    if tex == BARK:
        var wood := ShaderMaterial.new()
        wood.shader = preload("res://valley/bark.gdshader")
        wood.set_shader_parameter("bark", bark_map())
        st.set_material(wood)
    else:
        st.set_material(m)

func v(p, n, u, b, c):
    st.set_normal(n)
    st.set_uv(Vector2(u, b))
    st.set_color(c)
    st.add_vertex(p)

func blade(base: Vector3, tip: Vector3, half: Vector3, n: Vector3, rect: Rect2, dark: float, light: float):
    var c = Color(dark, dark, dark)
    var d = Color(light, light, light)
    var p = rect.position
    var q = rect.end
    v(base - half, n, p.x, q.y, c)
    v(base + half, n, q.x, q.y, c)
    v(tip + half, n, q.x, p.y, d)
    v(base - half, n, p.x, q.y, c)
    v(tip + half, n, q.x, p.y, d)
    v(tip - half, n, p.x, p.y, d)

func place(mesh, spots: Array, label: String, shadows: bool = true):
    if spots.is_empty(): return
    var m = MultiMesh.new()
    m.transform_format = MultiMesh.TRANSFORM_3D
    m.use_colors = true
    m.mesh = mesh
    m.instance_count = spots.size()
    for i in range(spots.size()):
        m.set_instance_transform(i, spots[i][0])
        m.set_instance_color(i, spots[i][1])
    var child = MultiMeshInstance3D.new()
    child.name = label
    child.multimesh = m
    if not shadows: child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    add_child(child)

func radial(a: float) -> Vector3:
    return Vector3(sin(a), 0, cos(a))

func trunk():
    begin(BARK, 0.0)
    var rings = [[0.39, -0.85], [0.32, 0.25], [0.2, 1.5], [0.115, 7.1], [0.03, 13.8]]
    for i in range(rings.size() - 1):
        for j in range(9):
            var r1 = radial(TAU * j / 9.0)
            var r2 = radial(TAU * (j + 1) / 9.0)
            var b = rings[i]
            var t = rings[i + 1]
            var p = Vector3.UP * b[1]
            var q = Vector3.UP * t[1]
            var u = j / 9.0
            var w = (j + 1) / 9.0
            var c = Color(0.68, 0.66, 0.64) if i == 0 else Color.WHITE
            v(p + r1 * b[0], r1, u, -b[1] / 1.32, c)
            v(p + r2 * b[0], r2, w, -b[1] / 1.32, c)
            v(q + r2 * t[0], r2, w, -t[1] / 1.32, Color.WHITE)
            v(p + r1 * b[0], r1, u, -b[1] / 1.32, c)
            v(q + r2 * t[0], r2, w, -t[1] / 1.32, Color.WHITE)
            v(q + r1 * t[0], r1, u, -t[1] / 1.32, Color.WHITE)
    return st.commit()

func crown(top: float):
    begin(LEAVES, 0.46, Color(0.77, 0.81, 0.71))
    for j in range(26):
        var t = j / 26.0
        var level = lerpf(top, 13.55, t)
        var span = lerpf(2.8, 0.3, t) * pick(0.68, 1.13)
        var a = pick(-PI, PI)
        for k in range(7):
            a += TAU / 7 + pick(-0.22, 0.22)
            var r = radial(a)
            var b = radial(a + PI / 2)
            var wide = span * pick(0.24, 0.38)
            var root = Vector3.UP * (level + pick(-0.32, 0.32))
            var end = root + r * span * pick(0.76, 1.17) + Vector3.UP * span * (lerpf(-0.46, 0.38, t) + pick(-0.24, 0.31))
            var n = (r * 0.7 + Vector3.UP).normalized()
            var light = pick(0.6, 1.0)
            blade(root, end, b * wide, n, Rect2(0, 0, 1, 1), 0.5, light)
            blade(root, end, b.rotated(r, pick(0.89, 1.52)) * wide * 0.94, n, Rect2(0, 0, 1, 1), 0.51, light)
    for j in range(4):
        blade(Vector3.UP * 12, Vector3.UP * 14.3, radial(j * PI / 4) * 0.53, Vector3.UP, Rect2(0, 0, 1, 1), 0.65, 0.98)
    return st.commit()

func far_tree(i: int):
    begin(TREE[i], 0.36, Color(0.52, 0.53, 0.51))
    for j in range(2):
        blade(Vector3.DOWN * 0.34, Vector3.UP * 14.0, radial(j * PI / 2) * 3.3, Vector3.UP, Rect2(0, 0, 1, 1), 0.77, 1.0)
    return st.commit()

func herb(kind: int):
    begin(LOW, 0.565)
    match kind:
        0:
            for j in range(11):
                var a = j * 2.4
                var r = radial(a)
                var b = radial(a + PI / 2)
                var length = pick(0.35, 0.74)
                var n = (Vector3.UP + r * 0.2).normalized()
                var rect = Rect2((j % 4) * 0.125 + 0.003, 0.008, 0.119, 0.984)
                var foot = r * 0.017 + Vector3.DOWN * 0.055
                for h in range(3):
                    var t = (h + 1) / 3.0
                    var head = r * length * (0.5 * t * t + 0.34 * t) + Vector3.UP * length * (1.52 * t - 1.03 * t * t + j * 0.03 * t)
                    blade(foot, head, b * length * 0.127, n, Rect2(rect.position.x, rect.position.y + rect.size.y * (1 - t), rect.size.x, rect.size.y / 3.0), 0.55 + t * 0.35, 0.68 + t * 0.32)
                    foot = head
        1:
            for j in range(5):
                var r = radial(j * 2.4)
                var root = r * pick(0.0, 0.16) + Vector3.DOWN * 0.035
                blade(root, root + r * 0.065 + Vector3.UP * pick(0.18, 0.33), radial(j * 2.4 + PI / 2) * 0.24, (Vector3.UP + r * 0.22).normalized(), Rect2(0.501, 0.002, 0.497, 0.504), 0.56, 1)
        2:
            for j in range(8):
                var r = radial(j * 2.4)
                var root = r * pick(0.03, 0.19) + Vector3.DOWN * 0.025
                var tip = root + r * 0.07 + Vector3.UP * pick(0.18, 0.43)
                var side = radial(j * 2.4 + PI / 2)
                blade(root, tip, side * 0.002, Vector3.UP, Rect2(0.047, 0.27, 0.005, 0.17), 0.5, 0.81)
                var f = Vector3.UP * pick(0.15, 0.9)
                blade(tip - (r + f) * 0.022, tip + (r + f) * 0.022, side * 0.02, Vector3.UP, Rect2(0.501, 0.529, 0.232, 0.464), 1, 1)
    return st.commit()

func spot(x: float, y: float, z: float, scale3: Vector3, color: Color) -> Array:
    var b = Basis(Vector3.UP, pick(-PI, PI)).scaled(scale3)
    return [Transform3D(b, Vector3(x, y, z)), color]

func populate(land):
    rng.seed = 287173
    var crowns = [[], []]
    var trunks = []
    var backdrop = [[], []]
    var low = [[], [], []]
    var centres = []
    for j in range(2000):
        var x = pick(-77, 77)
        var z = pick(-80, 63)
        if j < 480:
            x = pick(-29, 29)
            z = pick(-45, 33)
        var distance = land.road(x, z)
        if land.has_method("stream") and absf(x) < 14 and absf(z - land.stream(x)) < 1.3: continue
        if distance < 1.32 or absf(x) < 6.1 and z > 0 and z < 10: continue
        if x > 3.0 and z < 3 and z > -2.3 * x - 12 and z < -x * 0.28 + 3: continue
        if x > 7.5 and z < -9.0 and pick(0, 1) < 0.93: continue
        var p = Vector2(x, z)
        var spacing = pick(3.0, 5.2)
        var free = true
        for other in centres:
            if p.distance_squared_to(other) < spacing * spacing:
                free = false
                break
        if not free: continue
        centres.append(p)
        var y = land.height(x, z)
        var h = pick(0.7, 1.44)
        if x > 7.5 and z < -9.0: h *= 0.58
        if distance < 2.5: h *= 0.57
        var tone = pick(0.85, 1.0)
        var tree = spot(x, y, z, Vector3(h, h * pick(0.83, 1.24), h), Color(tone, tone, tone * 0.94))
        if x < 0 and z > 0 and absf(x + 0.85 * z) < 4.0: continue
        tree_positions.append(p)
        if p.length() < 20 or (p.length() < 28 and distance < 3):
            trunks.append(tree)
            if land.has_method("shade_at"): land.shade_at(x, z, h * 1.2, h * 1.2, 0.6)
            crowns[j % 2].append(tree)
        else:
            tree[1] = Color(0.85, 1, 1)
            backdrop[j % 2].append(tree)
    for ix in [10, 12, 13, 15, 19, 21, 24, 28, 32, 38]:
        var zz = -ix * 0.88 + sin(ix * 21.0) * 2.5
        var s = 0.39 + 0.25 * sin(ix * 1.9)
        var fir = spot(ix, land.height(ix, zz), zz, Vector3(s, s, s), Color(0.87, 0.9, 0.87))
        trunks.append(fir)
        crowns[ix % 2].append(fir)
    var rng_before = rng.state
    for k in range(1150):
        var x = pick(11.0, 74.0)
        var z = pick(-66.0, 21.0)
        if land.road(x, z) < 1.0: continue
        var s = pick(0.27, 0.66)
        if x < 18 and z > -19: s *= 0.61
        backdrop[k % 2].append(spot(x, land.height(x, z), z, Vector3(s, s, s), Color(0.72, 0.84, 0.82)))
    rng.state = rng_before
    place(trunk(), trunks, "SilverFir")
    for k in range(2):
        place(crown(1.4 + 2.9 * k), crowns[k], "Canopy%d" % k)
        place(far_tree(k), backdrop[k], "TreeLine%d" % k, false)

    for j in range(7800):
        var x = pick(-23, 23)
        var z = pick(-39, 23)
        if j < 4500:
            x = pick(-11, 11)
            z = pick(-17, 11)
        var d = land.road(x, z)
        if land.has_method("stream") and absf(x) < 14 and absf(z - land.stream(x)) < 0.57: continue
        if d < -0.1 or d > 7 and rng.randf() < 0.72: continue
        var patch = sin(x * 1.8 + z) * sin(z * 0.86)
        if patch < -0.52 and rng.randf() < 0.55: continue
        var y = land.height(x, z)
        var scale_factor = pick(0.49, 1.32)
        if d < 0.15: scale_factor *= 0.62
        var fern = (j % 8 == 0 and d > 0.3)
        var col = Color(1, 0.85, 0.51) if patch < 0.18 and not fern else Color(0.89, 1, 0.81)
        var kind = 0 if fern else 1
        low[kind].append(spot(x, y, z, Vector3.ONE * scale_factor, col))
        if d < 2.72 and patch > 0.17 and rng.randf() < 0.47:
            low[2].append(spot(x, y, z, Vector3.ONE * scale_factor * 1.28, Color.WHITE))
    for k in range(3):
        place(herb(k), low[k], ["Bracken", "Meadow", "Flowers"][k], k == 0)

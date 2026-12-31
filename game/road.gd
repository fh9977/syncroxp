extends RefCounted

const LENGTH = 5020.0
const MARKS = [0.0, 300.0, 1700.0, 3000.0, 3900.0, 4400.0, 4680.0, 4920.0]
const NAMES = ["Village", "Valley sprint", "Switchbacks", "Forest road", "Mud & water", "Axle trail", "Rock Crawl", "Summit snow"]
const PITS = [3950.0, 4050.0, 4150.0, 4330.0, 4860.0]

const FLOOD = 3225.0
const SLIDE = 3480.0
const FORD = 4280.0


const MUD_BOWLS = [
    Vector4(4153.0, 1.04, 1.12, 1.42), Vector4(4155.79, -0.89, 1.03, 1.26),
    Vector4(4164.29, 1.03, 1.24, 1.27), Vector4(4167.0, -0.86, 0.98, 1.38),
    Vector4(4332.0, -0.94, 1.17, 1.3), Vector4(4335.0, 1.11, 1.19, 1.28),
    Vector4(4340.0, -0.99, 1.34, 1.29), Vector4(4342.85, 0.88, 1.18, 1.24),
    Vector4(4345.65, -1.07, 1.21, 1.2), Vector4(4348.25, 1.13, 1.25, 1.22)]


const CRATERS = [
    Vector4(4207.32, 0.94, 1.86, 2.21), Vector4(4210.31, 2.61, 2.0, 2.05),
    Vector4(4213.33, 0.72, 1.45, 2.41)]
const OFFSET = 150
var centres = PackedVector2Array()
var bearings = PackedFloat32Array()
var levels = PackedFloat32Array()
var rocks = {}
var entries = []
var scree_begin := 0
const CRAWL_START := 4680.
const SCREE_END := 4832.
const GRANITE_START := 4836.
const Hazards = preload("res://hazards.gd")
var fractures := FastNoiseLite.new()

func _init():
    var p = Vector2(0.0, 150.0)
    var y = 0.0
    for i in range(-OFFSET, int(LENGTH) + 252):
        var a = direction(i)
        bearings.append(a)
        centres.append(p)
        levels.append(y)
        p += Vector2.UP.rotated(direction(i + 0.5))
        y += gradient(i + 0.5)
    var rng = RandomNumberGenerator.new()
    rng.seed = 16877


    for station in [4424.0, 4451.0, 4478.0, 4517.0, 4582.0, 4608.0, 4647.0, 4661.0]:
        for i in 5:
            var side = -1.0 if i % 2 == 0 else 1.0
            var s = station + 1.45 * i + rng.randf_range(-0.29, 0.29)
            var w = rng.randf_range(0.86, 1.31)
            _stone(s, side * rng.randf_range(0.59, 1.15), w, rng.randf_range(0.13, 0.21))
            _stone(s + 0.27, -side * rng.randf_range(1.92, 2.66), w * 0.86, rng.randf_range(0.14, 0.23))



    # The preview, underside probes and tyre solver share one placement list.
    var steps := FileAccess.get_file_as_bytes("res://valley/steps.bin").to_float32_array()
    for k in range(0, steps.size(), 4):
        _stone(steps[k], steps[k+1], steps[k+2], steps[k+3])
    # Large blocks are body collisions, not tyre steps. Loose fragments at
    # their bases remain part of the rolling-contact surface.
    for group in Hazards.BLOCK_GROUPS:
        entries.append_array(group)
        var block: Vector4 = group[0]
        for i in 9:
            var ds := rng.randf_range(1.25, 4.2) * (-1.0 if i % 2 else 1.0)
            var w := rng.randf_range(0.26, 0.84)
            _stone(block.x + ds, signf(block.y) * rng.randf_range(0.89, 2.9), w, 0.31 * w)
    scree_begin = entries.size()
    _crawl_field()
    fractures.seed = 18837
    fractures.frequency = 0.32
    fractures.fractal_octaves = 3
    fractures.fractal_gain = 0.39

# Low, tilted scree fills the gaps between the existing harder steps.
# The last metres before the apron are clear so the driver can line up.
func _crawl_field():
    var seedling := RandomNumberGenerator.new()
    seedling.seed = 832045
    var station := CRAWL_START + 1.
    while station < SCREE_END - .72:
        var x := -3.48 + seedling.randf_range(0., .34)
        while x < 3.48:
            var s := station + seedling.randf_range(-.118, .118)
            var side := x + seedling.randf_range(-.122, .122)
            x += seedling.randf_range(.28, .404)
            if absf(side) > width(s) + .22: continue
            # Keep the exposed edge of the washout open.
            if absf(s-4750.) < 11. and scarp(s,side+.32) < -.18: continue
            var t := clampf((s-CRAWL_START)/126.,0.,1.)
            var density := .025 + .975 * t
            if s>4828.: density *= 1.-smoothstep(4828.,SCREE_END,s)
            if seedling.randf() > density: continue
            var w := seedling.randf_range(.395,.72) * (.84+.20*t)
            var rise := w * seedling.randf_range(.107,.171)
            _stone(s,side,w,rise)
        station += seedling.randf_range(.256,.354)

func _stone(s: float, x: float, w: float, h: float):
    var b = Vector4(s, x, w, h)
    entries.append(b)
    # A two-dimensional grid keeps tyre sampling local even at full coverage.
    for k in range(floori(s - .56*w), floori(s + .56*w) + 1):
        for j in range(floori(2.*x-w), floori(2.*x+w)+1):
            var cell := 32*k+j
            if not rocks.has(cell): rocks[cell] = []
            rocks[cell].append(b)

func boulders(a: float, b: float, small: bool=true) -> Array:
    var arr = []
    for i in (entries.size() if small else scree_begin):
        var v: Vector4 = entries[i]
        if v.x >= a and v.x < b: arr.append(v)
    return arr

func section(s: float) -> int:
    for j in range(7, 0, -1):
        if s >= MARKS[j]: return j
    return 0

func requirement(s: float) -> int:
    for i in 5:
        if s >= PITS[i] and s <= PITS[i] + 20.0: return mini(4, i + 1)
    return 0

func bedrock(s: float) -> float:
    return smoothstep(GRANITE_START, 4852.0, s) * (1.0 - smoothstep(4900.0, 4918.0, s))

func mud_cut(s: float) -> float:
    return 0.75 * (1.0 - smoothstep(10.0, 15.0, absf(s - 4160.0))) + (1.0 - smoothstep(10.0, 15.0, absf(s - 4340.0)))

func mud_waterline(bowl: Vector4) -> float:
    return level(bowl.x) - (0.465 if absf(bowl.x - 4210.0) < 10.0 else 0.186)

func waterline(s: float) -> float:


    return level(FLOOD if s < 3900.0 else FORD) - 0.075

func water_depth(s: float, x: float = 0.0) -> float:
    if absf(x) > 10.0 or minf(absf(s - FLOOD), absf(s - FORD)) > 15.0: return 0.0
    return maxf(0.0, waterline(s) - height(s, x))

func basin(s: float, x: float, base: float) -> float:
    var deep = s > 3900.0
    var t = s - (FORD if deep else FLOOD)
    var ax = absf(x)
    if absf(t) >= 17.0 or ax >= 14.0: return base
    var water = waterline(s)
    var entry = absf(t + 0.27 * sin(x * 1.57) + 0.43 * sin(x * 0.59))
    var side = absf(x + 0.68 * sin(t * 0.77) + 0.38 * sin(t * 1.84))
    var ramp = smoothstep(5.8 if deep else 8.8, 13.7, entry)
    var bank = smoothstep(4.55, 8.2, side)
    var edge = maxf(ramp, bank)
    var depth = 0.85 if deep else 0.302
    var gravel = 0.018 * sin(2.09 * x + 0.57 * t) * sin(1.11 * t - 0.7 * x)
    var crown = 0.06 + 0.18 * smoothstep(3.4, 6.6, ax)
    var shore = water + crown + 0.034 * sin(x * 0.71 + t * 0.56)
    var bed = lerpf(water - depth + gravel, shore, edge)
    var blend = (1.0 - smoothstep(14.65, 17.0, absf(t))) * (1.0 - smoothstep(10.0, 14.0, ax))
    return lerpf(base, bed, blend)

func slide_height(s: float, x: float) -> float:


    var t = s - SLIDE
    var along = absf(t + 1.07 * x + 0.48 * sin(0.91 * x))
    var fan = 1.0 - smoothstep(7.0, 14.3, along)
    var depth = (1.0 - smoothstep(3.0, 9.0, x)) * smoothstep(-17.0, -10.0, x)
    var spine = 0.42 + 0.64 * smoothstep(1.7, 4.8, -x) + 0.65 * smoothstep(5.0, 10.0, -x)
    var rib = sin(0.72 * t + 0.93 * x) * cos(x * 0.63 - 0.66 * t)
    var groove = absf(absf(x - 0.36 * sin(0.45 * t)) - 0.85)
    var rut = 1.0 - smoothstep(0.08, 0.39, groove)
    return fan * depth * (spine + 0.103 * rib + 0.042 * sin(2.27 * x + 0.85 * t) - 0.135 * rut)



# A single open scarp through the right-hand verge. Its visible lip,
# approaches and tyre contacts use the same profile as forest_bed.py.
func missing_edge(s: float, x: float = 0.0) -> float:
    var t := s - 3370.0
    if absf(t) >= 17.0 or x < -0.4: return 0.0
    var lip := -0.065 + 0.087 * t * t + 0.089 * sin(2.24 * t) + 0.041 * cos(4.18 * t)
    return smoothstep(-0.075, 0.61, x - lip) * (1.0 - smoothstep(11.0, 19.0, x))

func broken_verge(s: float, x: float) -> float:
    var t := s - 3370.0
    var cut := 1.36 + 1.93 * smoothstep(0.4, 5.5, x) + 0.103 * sin(1.63 * t + 0.85 * x) + 0.049 * cos(3.15 * x - 0.81 * t)
    return -cut * missing_edge(s, x)

func rock_fan(s: float, x: float = 0.0) -> float:
    var t := s - 3810.0
    if absf(t) >= 18.0 or absf(x) >= 12.0: return 0.0
    var spread := absf(t + 0.47 * x + 0.21 * sin(2.18 * x))
    return (1.0 - smoothstep(4.8, 8.35, spread)) * (1.0 - smoothstep(5.1, 11.6, absf(x)))

func rock_relief(s: float, x: float) -> float:
    var fan := rock_fan(s, x)
    if fan == 0.0: return 0.0
    var t := s - 3810.0
    var a := absf(x)
    var outer := smoothstep(1.24, 2.56, a)
    var seat := 0.268 + 0.13 * outer + 0.27 * smoothstep(2.65, 4.65, a) + 0.43 * smoothstep(2.9, 6.4, -x)
    var rib := sin(1.28 * t + 0.155 * sin(2.03 * x) + 0.15 * x)
    var diagonal := (2.0 * smoothstep(-0.47, 0.47, x) - 1.0) * (1.0 - smoothstep(1.65, 2.38, a))
    var crown := 0.17 * diagonal * rib
    var flank := 0.216 * outer * sin(2.27 * t + 2.2 * x + 0.57 * sin(3.08 * x))
    var chips := 0.029 * sin(3.91 * t + 1.3 * x) * cos(4.73 * x - 1.52 * t)
    return fan * (seat + crown + flank + chips)

# The previous terrain renderer requests a sand mask for loose substrate.
# Training circuit sand has its own surface model.
func sand(_s: float, _x: float = 0.0) -> float:
    return 0.0

func soft(s: float, x: float = 0.0) -> float:
    if absf(s - 3370.0) < 17.0: return missing_edge(s, x)
    if x < -1.2 or x > 5.5: return 0.0
    if absf(s - 4210.0) < 10.0:
        var distance = 1.0
        for hole in CRATERS:
            var u = (x - hole.y) / hole.z
            var v = (s - hole.x) / hole.w
            distance = minf(distance, sqrt(u * u + v * v))
        return 1.0 - smoothstep(0.24, 1.0, distance)
    return 0.0

func trail_relief(s: float, x: float) -> float:
    if absf(s - 3370.0) < 17.0: return broken_verge(s, x)
    if absf(s - 3810.0) < 18.0: return rock_relief(s, x)
    if absf(s - 4210.0) < 10.0:
        var depth := soft(s, x)
        return 0.082 * sin(5.4 * depth) - depth * 0.65
    return 0.0

func scarp(s: float, x: float) -> float:
    var t := s - 4750.0
    var lip := 0.42 + 0.068 * t * t + 0.145 * sin(2.1 * t) + 0.065 * sin(6.5 * t)
    var beyond := x - lip
    var face := smoothstep(-0.19, 0.56, beyond)
    var crumble := 0.21 * sin(t * 4.1 + x * 2.3) + 0.11 * sin(t * 1.9 - x * 5.0)
    var cut := 1.65 + 3.8 * smoothstep(0.0, 4.5, beyond) + 4.1 * smoothstep(3.0, 14.0, x)
    var camber := smoothstep(-2.2, 0.2, x) * (1.0 - smoothstep(3.8, 8.0, absf(t)))
    return -face * (cut + crumble) - 0.15 * camber

func snow_line(s: float) -> float:
    var t := s - 4918.0
    return (0.35 * sin(t * 0.105) + 0.12 * sin(t * 0.21)) * smoothstep(-10.0, 2.0, t) * (1.0 - smoothstep(61.0, 84.0, t))

func packed_snow(s: float, x: float) -> float:
    return 1.0 - smoothstep(0.25, 0.53, absf(absf(x - snow_line(s)) - 0.81))

func summit(s: float) -> float:
    return smoothstep(4904.0, 4918.0, s)

func ambient_c(s: float) -> float:
    return lerpf(14.0, -6.0, smoothstep(level(1700.0), level(4950.0), level(s)))

func viewpoint(s: float, x: float) -> float:
    if absf(s - 4634.0) > 14.0 or x < 0.45: return 0.0
    var u := 0.8 * (s - 4631.0) + 0.6 * (x - 3.0)
    var v := -0.6 * (s - 4631.0) + 0.8 * (x - 3.0)
    return smoothstep(0.45, 2.85, x) * smoothstep(-5.0, -1.0, u) * (1.0 - smoothstep(9.0, 11.5, u)) * (1.0 - smoothstep(2.0, 4.0, absf(v)))

func mud_relief(s: float, x: float, base: float) -> float:
    var strength = mud_cut(s)
    if strength <= 0.0 or absf(x) > 5.0: return base
    var bank = smoothstep(1.92, 3.22, absf(x)) * (1.0 - smoothstep(3.55, 5.0, absf(x)))
    var t = s - (4160.0 if s < 4250.0 else 4340.0)
    var sidecut = sin(t * 1.1 + 0.68 * x) * sin(1.47 * x + 0.16 * t)
    var groove = absf(absf(x - 0.24 * sin(0.63 * t)) - 0.84)
    var rut = 1.0 - smoothstep(0.08, 0.43, groove)
    var berm = 0.1 * (1.0 - smoothstep(0.01, 0.18, absf(groove - 0.53)))
    var rib = smoothstep(0.17, 0.97, sin(1.89 * t + 1.41 * x))
    var offsets = (0.11 * sidecut + berm - 0.105 * rut + 0.095 * rib) * strength
    var ground = base + offsets * (1.0 - smoothstep(2.56, 4.0, absf(x)))
    ground += strength * bank * (0.59 + 0.14 * sin(1.15 * t + x) + 0.08 * cos(x * 4.0 - t))
    if s > 4156.0 and s < 4162.0:

        var ridge = (s - 4159.24 + 1.49 * x)
        ground += 0.16 * (1.0 - smoothstep(0.26, 1.17, absf(ridge))) * (1.0 - smoothstep(1.15, 1.7, absf(x)))
    if absf(x) > 3.0: return ground
    # The tyre tracks cut into the same mud as the cross-axle bowls. A full
    # rut beneath a second full-depth dish used to hang all four wheels.
    var level_y := level(s)
    var lane := minf(1.0, strength * 1.4) * (1.0 - smoothstep(1.88, 2.9, absf(x)))
    ground = lerpf(ground, level_y - 0.036 + (ground - level_y) * 0.48, lane)
    for bowl in MUD_BOWLS:
        if absf(s - bowl.x) > bowl.w * 1.34: continue
        var u = (x - bowl.y) / bowl.z
        var v = (s - bowl.x) / bowl.w
        var r = sqrt(u * u + v * v)
        if r >= 1.33: continue

        var water = mud_waterline(bowl)
        var lip = maxf(water + 0.074, ground + 0.03 * strength)
        var floor_y = water - 0.058 - 0.046 * strength
        var basin = lerpf(floor_y, lip, smoothstep(0.18, 1.0, r))
        ground = lerpf(basin, ground, smoothstep(0.99, 1.33, r))
    return ground

func slickrock(s: float, x: float) -> float:

    var t = s - 4852.0
    var ax = absf(x)
    var shoulder = smoothstep(2.2, 8.0, ax)
    var gutter = sin(0.68 * x + 0.34 * t) * cos(0.95 * x - 0.27 * t)
    var arch = -0.014 * minf(8.0, ax) * minf(8.0, ax)
    var bank = 0.11 * sin(0.32 * t + 0.68 * x) + 0.042 * gutter
    var scallop = 0.39 * sin(0.71 * x - 0.35 * t) + 0.26 * cos(0.46 * x + 0.67 * t)

    # Weathered granite has shallow lobes, splits and broken shoulders.
    # Keep the long pitch of the face separate from the wear on its surface.
    var grain := fractures.get_noise_2d(x * 1.16, t * 0.63)
    var ledge := 0.081 * smoothstep(-0.1, 0.39, grain) - 0.032
    var fracture := -0.031 * (1.0 - smoothstep(0.018, 0.17, absf(grain + 0.26)))
    var slab: float = 0.42 * bank + 0.105 * grain + ledge + fracture
    return arch + slab + shoulder * (scallop - 0.25 * maxf(0.0, ax - 5.0))

func exposed_face(s: float) -> float:
    return smoothstep(4859.0, 4864.0, s) * (1.0 - smoothstep(4889.0, 4894.0, s))

func direction(s: float) -> float:
    if s < 1700.0:
        return smoothstep(54.0, 210.0, s) * (1.0 - smoothstep(1490.0, 1698.0, s)) * (0.32 * sin(s * 0.0095) + 0.13 * sin(s * 0.021))
    if s < 2910.0:
        var i = clampi(roundi((s - 1825.0) / 190.0), 0, 5)
        var f = clampf((s - 1800.0 - i * 190.0) / (30.0 if i == 2 else 50.0), 0.0, 1.0)
        return deg_to_rad(154.0) * (f if i % 2 == 0 else 1.0 - f)
    var bend = smoothstep(2920.0, 3020.0, s) * (1.0 - smoothstep(4850.0, 4990.0, s))


    return bend * lerpf(_trail_bend(s), _trail_bend(s + 180.0), smoothstep(4400.0, 4822.0, s))

func _trail_bend(s: float) -> float:
    return 0.49 * sin(s * 0.014) + 0.28 * sin(s * 0.031) + 0.13 * cos(s * 0.055) + smoothstep(3830.0, 4030.0, s) * 0.19 * sin(s * 0.091)

func gradient(s: float) -> float:
    if s < 300.0: return 0.022 * smoothstep(15.0, 140.0, s) - 0.05 * smoothstep(255.0, 300.0, s)
    if s < 1700.0: return -0.033 + 0.009 * sin(s * 0.013) + 0.082 * smoothstep(1580.0, 1700.0, s)
    if s < 3000.0:
        var i = clampi(roundi((s - 1825.0) / 190.0), 0, 5)
        var d = s - 1800.0 - 190.0 * i
        var ease = smoothstep(-22.0, 0.0, d) * (1.0 - smoothstep(29.0 if i == 2 else 50.0, 52.0 if i == 2 else 73.0, d))
        if i == 2 and d > 30.0: return lerpf(0.058, 0.315, smoothstep(30.0, 37.0, d)) - 0.174 * smoothstep(92.0, 108.0, d)
        return lerpf(0.142 + 0.018 * sin(s * 0.052), 0.058, ease) * (0.42 + 0.58 * smoothstep(1700.0, 1745.0, s))
    if s < 3900.0:
        var slope = 0.119 + 0.038 * sin(s * 0.026)
        var exit = smoothstep(3496.0, 3518.0, s) * (1.0 - smoothstep(3850.0, 3890.0, s))
        return lerpf(slope, 0.038 + 0.018 * sin(s * 0.036), exit) * smoothstep(17.0, 33.0, absf(s - FLOOD))
    if s < 4400.0:
        if absf(s - FORD) < 17.0: return 0.0
        return 0.057 + 0.115 * float(requirement(s) > 0)
    if s < 4680.0: return lerpf(0.018, 0.178 + 0.052 * sin(s * 0.06), smoothstep(9.0, 19.0, absf(s - 4632.0)))
    if s < 4920.0:
        var slope = 0.215 + 0.054 * sin((s + 180.0) * 0.072)
        if s < 4836.0: return slope
        var apron = lerpf(slope, 0.087, smoothstep(4836.0, 4849.0, s))
        var face = 0.531 + 0.069 * smoothstep(4860.0, 4868.0, s) + 0.008 * sin((s - 4861.0) * 0.41)
        var climb = lerpf(apron, face, smoothstep(4852.0, 4863.0, s))
        return lerpf(climb, 0.07, smoothstep(4891.0, 4903.0, s))
    return (0.07 + 0.061 * smoothstep(4920.0, 4932.0, s)) * (1.0 - smoothstep(4974.0, 4998.0, s))

func heading(s: float) -> float:
    var i = clampi(floori(s) + OFFSET, 0, bearings.size() - 2)
    return lerpf(bearings[i], bearings[i + 1], s - floorf(s))

func level(s: float) -> float:
    var i = clampi(floori(s) + OFFSET, 0, levels.size() - 2)
    return lerpf(levels[i], levels[i + 1], s - floorf(s))

func flat(s: float, x: float = 0.0) -> Vector2:
    var i = clampi(floori(s) + OFFSET, 0, centres.size() - 2)
    var u = s - floorf(s)
    return centres[i].lerp(centres[i + 1], u) + x * Vector2.from_angle(lerpf(bearings[i], bearings[i + 1], u))

func locate(pos: Vector2, guess: float) -> Vector2:
    var s = guess
    for i in 4:
        var cross = Vector2.from_angle(heading(s))
        var offset = pos - flat(s)
        var ds = offset.dot(Vector2(cross.y, -cross.x))
        if absf(ds) < 0.0003: break
        s = clampf(s + ds, -135.0, LENGTH + 245.0)
    return Vector2(s, (pos - flat(s)).dot(Vector2.from_angle(heading(s))))

func width(s: float) -> float:
    return 4.2 - 0.8 * smoothstep(2960.0, 3030.0, s) - 0.35 * smoothstep(3850.0, 3920.0, s) - 1.05 * smoothstep(4820.0, 4846.0, s) + 2.7 * smoothstep(4900.0, 4920.0, s) + 5.5 * smoothstep(4985.0, 5018.0, s)

func extent(s: float, side: float) -> float:
    if s >= 1680.0 and s < 2940.0:
        var i = clampi(roundi((s - 1825.0) / 190.0), 0, 5)
        var inside = 1 if i % 2 == 0 else -1
        var d = s - 1800.0 - 190.0 * i
        if side == inside:
            var turn = 30.0 if i == 2 else 50.0
            return minf(32.0, turn / deg_to_rad(154.0) - 0.5 + maxf(maxf(-d - 1.0, d - turn - 1.0), 0.0) * 0.19)
        return 29.0
    return 32.0 - 6.0 * smoothstep(3990.0, 4040.0, s) * (1.0 - smoothstep(4760.0, 4830.0, s))

func point(s: float, x: float = 0.0) -> Vector3:
    var p = flat(s, x)
    return Vector3(p.x, height(s, x), p.y)

func frame(s: float) -> Basis:
    return Basis(Vector3.UP, -heading(s)) * Basis(Vector3.RIGHT, atan(gradient(s)))

func washout(s: float, x: float) -> float:
    if absf(x) >= 4.0 or s < 4430.0 or s > 4650.0: return 0.0
    var channel = roundi((s - 4440.0) / 32.0)
    var side_cut = -1.0 if channel % 2 == 0 else 1.0
    var d = s - (4440.0 + 32.0 * channel) + x * 0.66 * side_cut + 0.18 * sin(3.0 * x)
    var depth = smoothstep(-1.67, 0.55, x * side_cut) * (1.0 - smoothstep(2.61, 4.0, absf(x)))
    return depth * (0.122 * (1.0 - smoothstep(0.07, 0.81, absf(d - 0.91))) - 0.186 * (1.0 - smoothstep(0.14, 0.91, absf(d))))

func height(s: float, x: float = 0.0, include_stones: bool = true) -> float:
    var y = level(s)
    var ax = absf(x)
    var dist = ax - width(s)
    var side = smoothstep(-0.12, 2.1, dist)
    var bump = sin(x * 0.73 + s * 0.23) * cos(s * 0.51 - x * 0.31)
    var rough = 0.035 * bump + 0.016 * sin(s * 2.43 + x) * sin(x * 3.1 - s * 0.82)
    if s < 3000.0:
        y -= 0.019 * minf(4.2, ax)
        y += rough * side
    else:
        var rut = 1.0 - smoothstep(0.08, 0.36, absf(ax - 0.81))
        y += (rough - 0.042 * rut) * smoothstep(3000.0, 3020.0, s) * (1.0 - smoothstep(4920.0, 4990.0, s))
        if s > 3890.0 and s < 4410.0:
            var wet = smoothstep(3890.0, 3910.0, s) * (1.0 - smoothstep(4390.0, 4410.0, s))
            var crater = sin(s * 0.87 + x * 0.47) * cos(x * 1.6 + s * 0.28)
            y += wet * (0.085 * bump - 0.095 * rut - 0.19 * smoothstep(0.35, 0.96, crater))
            if s >= 4145.0 and s <= 4355.0: y = mud_relief(s, x, y)
        if s >= 4390.0 and s <= 4690.0:
            y += smoothstep(4390.0, 4420.0, s) * (1.0 - smoothstep(4660.0, 4690.0, s)) * (0.204 * sin(x * 1.88) * sin(s * 1.19) + 0.08 * sin(0.71 * s) + 0.034 * bump)


            y += washout(s, x)
        if include_stones and s > 4410.0 and s < 4836.0 and ax < 4.0:
            var h = 0.0
            var cell := 32*floori(s)+floori(2.*x)
            if rocks.has(cell):
                for v in rocks[cell]:
                    var u = (s - v.x) * 1.82 / v.z
                    var a = (x - v.y) * 2.0 / v.z
                    h = maxf(h, v.w * maxf(0.0, 1.0 - u * u - a * a))
            y += h
    if side > 0.0:
        var landscape = smoothstep(240.0, 360.0, s) * (1.0 - smoothstep(4880.0, 4950.0, s))
        var slope = -signf(x) * (0.38 + 0.15 * sin(s * 0.032))
        slope = lerpf(slope, 0.22 * sin(s * 0.018) - 0.04, smoothstep(1630.0, 1710.0, s) * (1.0 - smoothstep(2880.0, 2940.0, s)))
        y += side * ((0.13 + 0.17 * bump + 0.17 * cos(x * 0.83 - s * 0.67)) * landscape + maxf(dist - 0.6, 0.0) * landscape * slope)
        if s > 4910.0 and x > 7.0: y -= smoothstep(4910.0, 4960.0, s) * smoothstep(8.0, 16.0, x) * 3.6
        if absf(s - 1000.0) < 46.0:
            y = lerpf(y, level(1000.0) - 10.3 + 0.18 * bump, smoothstep(4.66, 4.85, ax) * (1.0 - smoothstep(29.0, 46.0, absf(s - 1000.0))))
    if s > 4836.0 and s < 4918.0:
        y = lerpf(y, level(s) + slickrock(s, x), bedrock(s))
    if absf(s - FLOOD) < 17.0 or absf(s - FORD) < 17.0: y = basin(s, x, y)
    if absf(s - SLIDE) < 34.0 and ax < 17.0: y += slide_height(s, x)
    if s > 3353.0 and s < 4221.0 and ax < 19.0: y += trail_relief(s, x)
    if absf(s - 4750.0) < 22.0: y += scarp(s, x)
    if s > 4830.0:
        var shoulder := smoothstep(1.72, 2.65, ax + bump * 0.28)
        y += 0.27 * shoulder * smoothstep(4830.0, 4850.0, s) * (1.0 - summit(s))
        if s > 4904.0:
            var drift: float = 0.15 * bump + 0.2 * sin(x * 0.9 + s * 0.4)
            var berm := smoothstep(1.45, 4.3, absf(x - snow_line(s))) * (1.0 - smoothstep(4985.0, 5003.0, s))
            var field: float = level(s) + (0.21 + drift) * berm + rough * 0.28
            field -= 0.077 * packed_snow(s, x) * (1.0 - smoothstep(5016.0, 5024.0, s))
            field -= smoothstep(8.0, 20.0, x) * 5.2
            y = lerpf(y, field, summit(s))
    if absf(s - 4634.0) < 19.0:
        var bay_mix := viewpoint(s, x)
        var approach := 1.0 - smoothstep(9.0, 16.0, absf(s - 4631.5))
        y = lerpf(y, level(s) + 0.012 * bump, approach * (1.0 - smoothstep(3.0, 5.0, ax)))
        y = lerpf(y, level(4634.0) + 0.009 * bump, bay_mix)
    return y
